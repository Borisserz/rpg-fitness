import * as admin from "firebase-admin";
import { randomUUID } from "crypto";
import * as functions from "firebase-functions";
import { fitrpgAuthDeleteSafe, moderationAfterReport } from "./accountSafety";
import {
  appendCombatLog,
  applyBotTick,
  applyPlayerStrike,
  botTickDamage,
  cooldownReady,
  MAX_STRIKES_PER_BATTLE,
  BOT_TICK_MIN_INTERVAL_MS,
  STRIKE_MIN_INTERVAL_MS,
  strikeDamage,
} from "./battleStrike";
import {
  addClanMember,
  addMemberReps,
  ClanMemberRecord,
  ClanMembership,
  kickClanMember,
  removeClanMember,
  setClanRole,
} from "./clanGuards";
import {
  isFitRPGClass,
  validateClanDescription,
  validateClanEmblem,
  validateClanName,
  validateHeroName,
} from "./ugcText";

type DB = admin.firestore.Firestore;

function httpsError(code: functions.https.FunctionsErrorCode, message: string): functions.https.HttpsError {
  return new functions.https.HttpsError(code, message);
}

function asMembership(data: admin.firestore.DocumentData): ClanMembership {
  const members = Array.isArray(data.members) ? data.members as ClanMemberRecord[] : [];
  return {
    members: members.filter((member) => member && typeof member.id === "string"),
    memberIds: Array.isArray(data.memberIds) ? data.memberIds as string[] : members.map((member) => member.id),
    leaderId: String(data.leaderId || ""),
    level: Number(data.level) || 1,
    totalReps: Number(data.totalReps) || 0,
  };
}

function heroLevel(data: admin.firestore.DocumentData): number {
  const selected = data.selectedClass;
  const prog = data.progressions?.[selected];
  return Math.max(1, Math.floor(Number(data.currentLevel) || Number(prog?.level) || 1));
}

function memberFromUser(uid: string, data: admin.firestore.DocumentData, role: string): ClanMemberRecord {
  const name = validateHeroName(data.username);
  return {
    id: uid,
    username: name.ok ? name.value : "Hero",
    level: heroLevel(data),
    characterClass: isFitRPGClass(data.selectedClass) ? String(data.selectedClass) : "Swordsman",
    role,
    repsContributed: 0,
    warAttacksUsed: 0,
    warScoreContributed: 0,
  };
}

export async function handleCreateClan(db: DB, uid: string, data: Record<string, unknown>) {
  const name = validateClanName(data.name);
  if (!name.ok) throw httpsError("invalid-argument", "Clan name is not allowed.");
  const description = validateClanDescription(data.description ?? "");
  if (!description.ok) throw httpsError("invalid-argument", "Clan description is not allowed.");
  const emblem = validateClanEmblem(data.emblem || "shield.fill");
  if (!emblem.ok) throw httpsError("invalid-argument", "Clan emblem is not allowed.");

  const userRef = db.collection("users").doc(uid);
  const clanId = `clan_${randomUUID().replace(/-/g, "").slice(0, 10)}`;
  const clanRef = db.collection("clans").doc(clanId);

  await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) throw httpsError("not-found", "User not found.");
    const user = userSnap.data() || {};
    if (!isFitRPGClass(user.selectedClass)) throw httpsError("failed-precondition", "Create a hero first.");
    if (typeof user.clanId === "string" && user.clanId.length > 0) {
      throw httpsError("already-exists", "Leave your current clan first.");
    }
    const member = memberFromUser(uid, user, "Leader");
    tx.set(clanRef, {
      id: clanId,
      name: name.value,
      description: description.value,
      emblem: emblem.value,
      leaderId: uid,
      members: [member],
      memberIds: [uid],
      trophies: 1000,
      totalReps: 0,
      level: 1,
      xp: 0,
      treasuryGold: 0,
    });
    tx.update(userRef, { clanId });
  });

  return { clanId, name: name.value, description: description.value, emblem: emblem.value };
}

export async function handleJoinClan(db: DB, uid: string, clanId: string) {
  if (!clanId || clanId.length > 128) throw httpsError("invalid-argument", "Invalid clan.");
  const userRef = db.collection("users").doc(uid);
  const clanRef = db.collection("clans").doc(clanId);

  await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) throw httpsError("not-found", "User not found.");
    const user = userSnap.data() || {};
    if (!isFitRPGClass(user.selectedClass)) throw httpsError("failed-precondition", "Create a hero first.");
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) throw httpsError("not-found", "Clan not found.");
    const oldId = typeof user.clanId === "string" ? user.clanId : "";
    const oldRef = oldId && oldId !== clanId ? db.collection("clans").doc(oldId) : null;
    const oldSnap = oldRef ? await tx.get(oldRef) : null;

    if (oldSnap?.exists && oldRef) {
      const removed = removeClanMember(asMembership(oldSnap.data() || {}), uid);
      if (removed.ok && removed.empty) tx.delete(oldRef);
      else if (removed.ok) {
        tx.update(oldRef, {
          members: removed.members,
          memberIds: removed.memberIds,
          leaderId: removed.leaderId,
        });
      }
    }

    const joined = addClanMember(asMembership(clanSnap.data() || {}), memberFromUser(uid, user, "Member"));
    if (!joined.ok && joined.reason === "already_member") {
      tx.update(userRef, { clanId });
      return;
    }
    if (!joined.ok) throw httpsError("failed-precondition", joined.reason === "full" ? "That clan is full." : "Couldn't join clan.");
    tx.update(clanRef, { members: joined.members, memberIds: joined.memberIds });
    tx.update(userRef, { clanId });
  });

  return { clanId };
}

export async function handleLeaveClan(db: DB, uid: string) {
  const userRef = db.collection("users").doc(uid);
  await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    if (!userSnap.exists) return;
    const clanId = userSnap.data()?.clanId;
    if (!clanId || typeof clanId !== "string") {
      tx.update(userRef, { clanId: admin.firestore.FieldValue.delete() });
      return;
    }
    const clanRef = db.collection("clans").doc(clanId);
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) {
      tx.update(userRef, { clanId: admin.firestore.FieldValue.delete() });
      return;
    }
    const removed = removeClanMember(asMembership(clanSnap.data() || {}), uid);
    if (removed.ok && removed.empty) tx.delete(clanRef);
    else if (removed.ok) {
      tx.update(clanRef, {
        members: removed.members,
        memberIds: removed.memberIds,
        leaderId: removed.leaderId,
      });
    }
    tx.update(userRef, { clanId: admin.firestore.FieldValue.delete() });
  });
  return { success: true };
}

export async function handleKickClanMember(db: DB, uid: string, clanId: string, targetUid: string) {
  const clanRef = db.collection("clans").doc(clanId);
  const targetRef = db.collection("users").doc(targetUid);
  await db.runTransaction(async (tx) => {
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) throw httpsError("not-found", "Clan not found.");
    const kicked = kickClanMember(asMembership(clanSnap.data() || {}), uid, targetUid);
    if (!kicked.ok) throw httpsError("permission-denied", "Only the leader can remove another member.");
    if (kicked.empty) tx.delete(clanRef);
    else {
      tx.update(clanRef, {
        members: kicked.members,
        memberIds: kicked.memberIds,
        leaderId: kicked.leaderId,
      });
    }
    tx.set(targetRef, { clanId: admin.firestore.FieldValue.delete() }, { merge: true });
  });
  return { success: true };
}

export async function handleSetClanRole(
  db: DB,
  uid: string,
  clanId: string,
  targetUid: string,
  role: string
) {
  const clanRef = db.collection("clans").doc(clanId);
  await db.runTransaction(async (tx) => {
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) throw httpsError("not-found", "Clan not found.");
    const next = setClanRole(asMembership(clanSnap.data() || {}), uid, targetUid, role);
    if (!next.ok) throw httpsError("permission-denied", "Only the leader can change roles.");
    tx.update(clanRef, { members: next.members, leaderId: next.leaderId, memberIds: next.members.map((m) => m.id) });
  });
  return { success: true };
}

export async function handleUpdateClanDescription(db: DB, uid: string, clanId: string, descriptionRaw: unknown) {
  const description = validateClanDescription(descriptionRaw ?? "");
  if (!description.ok) throw httpsError("invalid-argument", "Clan description is not allowed.");
  const clanRef = db.collection("clans").doc(clanId);
  await db.runTransaction(async (tx) => {
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) throw httpsError("not-found", "Clan not found.");
    if (clanSnap.data()?.leaderId !== uid) throw httpsError("permission-denied", "Only the leader can edit the clan.");
    tx.update(clanRef, { description: description.value });
  });
  return { description: description.value };
}

export async function handleAddClanReps(db: DB, uid: string, reps: unknown) {
  const userRef = db.collection("users").doc(uid);
  await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    const clanId = userSnap.data()?.clanId;
    if (!clanId || typeof clanId !== "string") return;
    const clanRef = db.collection("clans").doc(clanId);
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) return;
    const added = addMemberReps(asMembership(clanSnap.data() || {}), uid, reps);
    if (!added.ok) throw httpsError("invalid-argument", "Couldn't add clan reps.");
    tx.update(clanRef, { totalReps: added.totalReps, members: added.members });
  });
  return { success: true };
}

export async function handleDisbandClan(db: DB, uid: string) {
  const userRef = db.collection("users").doc(uid);
  const userSnap = await userRef.get();
  const clanId = userSnap.data()?.clanId;
  if (!clanId || typeof clanId !== "string") return { success: true };
  const clanRef = db.collection("clans").doc(clanId);
  const clanSnap = await clanRef.get();
  if (!clanSnap.exists) {
    await userRef.update({ clanId: admin.firestore.FieldValue.delete() });
    return { success: true };
  }
  const data = clanSnap.data() || {};
  if (data.leaderId !== uid) throw httpsError("permission-denied", "Only the leader can disband the clan.");
  const members = Array.isArray(data.members) ? data.members as ClanMemberRecord[] : [];
  const batch = db.batch();
  members.forEach((member) => {
    if (!member?.id) return;
    batch.set(db.collection("users").doc(member.id), {
      clanId: admin.firestore.FieldValue.delete(),
    }, { merge: true });
  });
  batch.delete(clanRef);
  await batch.commit();
  return { success: true };
}

function battleActive(status: unknown): boolean {
  return status === "Active Combat" || status === "active" || status === "Active";
}

export async function handleRecordBattleRep(
  db: DB,
  uid: string,
  battleId: string,
  correctForm: boolean
) {
  if (!battleId) throw httpsError("invalid-argument", "battleId required.");
  const battleRef = db.collection("battles").doc(battleId);
  const userRef = db.collection("users").doc(uid);
  return db.runTransaction(async (tx) => {
    const battleSnap = await tx.get(battleRef);
    const userSnap = await tx.get(userRef);
    if (!battleSnap.exists) throw httpsError("not-found", "Battle not found.");
    const battle = battleSnap.data() || {};
    if (battle.createdByServer !== true) return { applied: false, reason: "unstamped" };
    if (!battleActive(battle.status)) throw httpsError("failed-precondition", "Battle is not active.");
    if (typeof battle.surrenderedBy === "string" && battle.surrenderedBy.length > 0) {
      throw httpsError("failed-precondition", "Battle already surrendered.");
    }
    const participants: string[] = Array.isArray(battle.participantUids) ? battle.participantUids : [];
    const local = Array.isArray(battle.localTeam) ? battle.localTeam : [];
    const opp = Array.isArray(battle.opponentTeam) ? battle.opponentTeam : [];
    const known = participants.includes(uid) || local.some((p) => p?.id === uid) || opp.some((p) => p?.id === uid);
    if (!known) throw httpsError("permission-denied", "Not a battle participant.");

    const nowMs = Date.now();
    const lastMap = battle.lastStrikeAt || {};
    const counts = battle.strikeCounts || {};
    const used = Math.floor(Number(counts[uid]) || 0);
    if (used >= MAX_STRIKES_PER_BATTLE) throw httpsError("resource-exhausted", "Strike limit reached.");
    const lastMs = lastMap[uid]?.toMillis ? lastMap[uid].toMillis() : Number(lastMap[uid] || 0);
    if (!cooldownReady(lastMs, nowMs, STRIKE_MIN_INTERVAL_MS)) {
      return { applied: false, reason: "cooldown" };
    }

    const damage = strikeDamage(userSnap.data()?.basePower, correctForm);
    const applied = applyPlayerStrike({
      localTeam: local,
      opponentTeam: opp,
      uid,
      damage,
      eventId: randomUUID(),
    });
    if (!applied.ok) throw httpsError("failed-precondition", "No one left to hit.");
    const event = {
      ...applied.event,
      timestamp: admin.firestore.Timestamp.now(),
    };
    tx.update(battleRef, {
      localTeam: applied.localTeam,
      opponentTeam: applied.opponentTeam,
      combatLog: appendCombatLog(battle.combatLog, event),
      lastStrikeAt: { ...lastMap, [uid]: admin.firestore.Timestamp.now() },
      strikeCounts: { ...counts, [uid]: used + 1 },
    });
    return { applied: true, damage };
  });
}

export async function handleTickBotCombat(db: DB, uid: string, battleId: string) {
  if (!battleId) throw httpsError("invalid-argument", "battleId required.");
  const battleRef = db.collection("battles").doc(battleId);
  const userRef = db.collection("users").doc(uid);
  return db.runTransaction(async (tx) => {
    const battleSnap = await tx.get(battleRef);
    const userSnap = await tx.get(userRef);
    if (!battleSnap.exists) throw httpsError("not-found", "Battle not found.");
    const battle = battleSnap.data() || {};
    if (battle.createdByServer !== true) return { applied: false, reason: "unstamped" };
    if (!battleActive(battle.status)) return { applied: false, reason: "inactive" };
    const local = Array.isArray(battle.localTeam) ? battle.localTeam : [];
    if (!local.some((player) => player?.id === uid)) {
      throw httpsError("permission-denied", "Only the host ticks bots.");
    }
    const nowMs = Date.now();
    const lastMs = battle.lastBotTickAt?.toMillis
      ? battle.lastBotTickAt.toMillis()
      : Number(battle.lastBotTickAt || 0);
    if (!cooldownReady(lastMs, nowMs, BOT_TICK_MIN_INTERVAL_MS)) {
      return { applied: false, reason: "cooldown" };
    }
    const ticked = applyBotTick({
      localTeam: local,
      opponentTeam: Array.isArray(battle.opponentTeam) ? battle.opponentTeam : [],
      damage: botTickDamage(heroLevel(userSnap.data() || {})),
      rng: Math.random,
      eventId: () => randomUUID(),
    });
    if (!ticked.didHit) return { applied: false, reason: "idle" };
    let log = Array.isArray(battle.combatLog) ? battle.combatLog : [];
    const now = admin.firestore.Timestamp.now();
    for (const event of ticked.events) {
      log = appendCombatLog(log, { ...event, timestamp: now });
    }
    tx.update(battleRef, {
      localTeam: ticked.localTeam,
      opponentTeam: ticked.opponentTeam,
      combatLog: log,
      lastBotTickAt: now,
    });
    return { applied: true };
  });
}

export async function handleFitRpgReport(db: DB, targetUid: string) {
  const userRef = db.collection("users").doc(targetUid);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) return;
    const data = snap.data() || {};
    if (!isFitRPGClass(data.selectedClass)) return;
    const next = moderationAfterReport(data.fitrpgReportCount);
    const updates: Record<string, admin.firestore.FieldValue | string | number> = {
      fitrpgReportCount: next.fitrpgReportCount,
    };
    if (next.hideProfile) {
      const held = `Held${targetUid.slice(0, 4)}`;
      updates.fitrpgModerationStatus = "hidden";
      updates.username = held;
      updates.usernameLower = held.toLowerCase();
    }
    tx.update(userRef, updates);
  });
}

export async function readAuthDeleteSafe(db: DB, uid: string): Promise<boolean> {
  const userRef = db.collection("users").doc(uid);
  const snap = await userRef.get();
  const data = snap.data() || {};
  const subs = snap.exists ? (await userRef.listCollections()).map((col) => col.id) : [];
  return fitrpgAuthDeleteSafe(Object.keys(data), subs, data.selectedClass);
}
