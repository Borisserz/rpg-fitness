import * as admin from "firebase-admin";
import { randomUUID } from "crypto";
import * as functions from "firebase-functions";
import {
  buildFitRPGClassSwitchPayload,
  buildFitRPGHeroInitPayload,
  fitrpgAuthDeleteSafe,
  isFitRpgPlayerReport,
  moderationAfterReport,
} from "./accountSafety";
import {
  isBattleParticipant,
  isBattleWiped,
  isClanWarBattleType,
  isValidDocId,
} from "./battleHelpers";
import { computeConstellationBonuses } from "./constellationCatalog";
import {
  computeClanBuffMultipliers,
  computeEffectiveCombatPower,
  utcDayKey,
} from "./economyHelpers";
import {
  appendCombatLog,
  applyBotTick,
  applyPlayerStrike,
  BOT_AUTO_TICK_INTERVAL_MS,
  botTickDamage,
  computeModifiedStrikeDamage,
  cooldownReady,
  MAX_STRIKES_PER_BATTLE,
  BOT_TICK_MIN_INTERVAL_MS,
  shouldAutoTickBots,
  simulateMissedBotTicks,
  STRIKE_MIN_INTERVAL_MS,
} from "./battleStrike";
import { readRewardBudget } from "./rewardFacts";
import {
  addClanMember,
  addMemberReps,
  CLAN_REP_INCREMENT_MAX,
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
  const progLevel = Number(prog?.level);
  if (Number.isFinite(progLevel) && progLevel >= 1) {
    return Math.floor(progLevel);
  }
  return Math.max(1, Math.floor(Number(data.currentLevel) || 1));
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

export const CLAN_DISBAND_COOLDOWN_MS = 24 * 60 * 60 * 1000;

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
    const lastDisbandAt = Number(user.fitrpgRewardBudget?.lastClanDisbandAt || 0);
    if (Number.isFinite(lastDisbandAt) && lastDisbandAt > 0 && Date.now() - lastDisbandAt < CLAN_DISBAND_COOLDOWN_MS) {
      throw httpsError("failed-precondition", "Wait 24 hours after disbanding a clan before creating a new one.");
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
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    tx.update(userRef, { clanId });
  });

  return { clanId, name: name.value, description: description.value, emblem: emblem.value };
}

export async function handleJoinClan(db: DB, uid: string, clanId: string) {
  if (!isValidDocId(clanId)) throw httpsError("invalid-argument", "Invalid clan.");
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
    const oldRef = oldId && oldId !== clanId && isValidDocId(oldId) ? db.collection("clans").doc(oldId) : null;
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

    const clanData = clanSnap.data() || {};
    const memberRecord = {
      ...memberFromUser(uid, user, "Member"),
      joinedAtClanReps: Math.max(0, Math.floor(Number(clanData.totalReps) || 0)),
    };
    const joined = addClanMember(asMembership(clanData), memberRecord);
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
    if (!clanId || typeof clanId !== "string" || !isValidDocId(clanId)) {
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
  if (!isValidDocId(clanId) || !isValidDocId(targetUid)) {
    throw httpsError("invalid-argument", "Invalid clan or member id.");
  }
  const clanRef = db.collection("clans").doc(clanId);
  const targetRef = db.collection("users").doc(targetUid);
  await db.runTransaction(async (tx) => {
    const [clanSnap, targetSnap] = await Promise.all([
      tx.get(clanRef),
      tx.get(targetRef),
    ]);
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
    if (targetSnap.exists) {
      tx.update(targetRef, { clanId: admin.firestore.FieldValue.delete() });
    }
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
  if (!isValidDocId(clanId) || !isValidDocId(targetUid)) {
    throw httpsError("invalid-argument", "Invalid clan or member id.");
  }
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
  if (!isValidDocId(clanId)) {
    throw httpsError("invalid-argument", "Invalid clan.");
  }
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

const MAX_CLAN_REPS_PER_HOUR = 200;
const CLAN_REPS_WINDOW_MS = 60 * 60 * 1000;

export async function handleAddClanReps(db: DB, uid: string, reps: unknown) {
  const userRef = db.collection("users").doc(uid);
  const nowMs = Date.now();
  await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    const userData = userSnap.data() || {};
    const clanId = userData.clanId;
    if (!clanId || typeof clanId !== "string" || !isValidDocId(clanId)) return;

    const repsNum = Math.floor(Number(reps) || 0);
    if (repsNum <= 0) return;

    const windowStartMs = Number(userData.clanRepsWindowStart || 0);
    const prevCount = nowMs - windowStartMs < CLAN_REPS_WINDOW_MS ? Math.floor(Number(userData.clanRepsCount) || 0) : 0;
    const allowed = Math.max(0, Math.min(repsNum, CLAN_REP_INCREMENT_MAX, MAX_CLAN_REPS_PER_HOUR - prevCount));
    if (allowed <= 0) {
      throw httpsError("resource-exhausted", "Hourly clan rep contribution limit reached.");
    }

    const clanRef = db.collection("clans").doc(clanId);
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) return;
    const clanData = clanSnap.data() || {};
    const added = addMemberReps(asMembership(clanData), uid, allowed);
    if (!added.ok) throw httpsError("invalid-argument", "Couldn't add clan reps.");
    const nextXp = Math.max(0, Math.floor(Number(clanData.xp) || 0)) + allowed * 5;
    const nextLevel = Math.max(1, 1 + Math.floor(added.totalReps / 500));
    tx.update(clanRef, {
      totalReps: added.totalReps,
      members: added.members,
      xp: nextXp,
      level: nextLevel,
    });
    tx.update(userRef, {
      clanRepsWindowStart: nowMs - windowStartMs < CLAN_REPS_WINDOW_MS ? windowStartMs : nowMs,
      clanRepsCount: prevCount + allowed,
    });
  });
  return { success: true };
}

export async function handleDisbandClan(db: DB, uid: string) {
  const userRef = db.collection("users").doc(uid);
  const nowMs = Date.now();
  await db.runTransaction(async (tx) => {
    const userSnap = await tx.get(userRef);
    const leaderData = userSnap.data() || {};
    const clanId = leaderData.clanId;
    if (!clanId || typeof clanId !== "string" || !isValidDocId(clanId)) return;
    const clanRef = db.collection("clans").doc(clanId);
    const clanSnap = await tx.get(clanRef);
    if (!clanSnap.exists) {
      if (userSnap.exists) {
        tx.update(userRef, { clanId: admin.firestore.FieldValue.delete() });
      }
      return;
    }
    const data = clanSnap.data() || {};
    if (data.leaderId !== uid) throw httpsError("permission-denied", "Only the leader can disband the clan.");
    const members = Array.isArray(data.members) ? data.members as ClanMemberRecord[] : [];
    const otherMemberRefs: admin.firestore.DocumentReference[] = [];
    const seen = new Set<string>([uid]);
    for (const member of members) {
      if (!member?.id || seen.has(member.id) || !isValidDocId(member.id)) continue;
      seen.add(member.id);
      otherMemberRefs.push(db.collection("users").doc(member.id));
    }
    const otherMemberSnaps = await Promise.all(otherMemberRefs.map((ref) => tx.get(ref)));

    for (let i = 0; i < otherMemberRefs.length; i++) {
      if (otherMemberSnaps[i].exists) {
        tx.update(otherMemberRefs[i], {
          clanId: admin.firestore.FieldValue.delete(),
        });
      }
    }
    if (userSnap.exists) {
      const budget = readRewardBudget(leaderData.fitrpgRewardBudget, utcDayKey(nowMs));
      budget.lastClanDisbandAt = nowMs;
      tx.update(userRef, {
        clanId: admin.firestore.FieldValue.delete(),
        fitrpgRewardBudget: budget,
      });
    }
    tx.delete(clanRef);
  });
  return { success: true };
}

function battleActive(status: unknown): boolean {
  return status === "Active Combat" || status === "active" || status === "Active";
}

function readTimestampMs(raw: unknown): number {
  if (raw == null) return 0;
  if (typeof (raw as any)?.toMillis === "function") return Number((raw as any).toMillis()) || 0;
  if (typeof raw === "number") return Number.isFinite(raw) ? raw : 0;
  if (typeof raw === "object") {
    const secs = Number((raw as any)._seconds ?? (raw as any).seconds);
    const nanos = Number((raw as any)._nanoseconds ?? (raw as any).nanoseconds ?? 0);
    if (Number.isFinite(secs) && secs > 0) {
      return secs * 1000 + Math.floor((Number.isFinite(nanos) ? nanos : 0) / 1e6);
    }
  }
  return 0;
}

export async function handleRecordBattleRep(
  db: DB,
  uid: string,
  battleId: string,
  correctForm: boolean
) {
  if (!isValidDocId(battleId)) throw httpsError("invalid-argument", "Invalid battleId.");
  const battleRef = db.collection("battles").doc(battleId);
  const userRef = db.collection("users").doc(uid);
  return db.runTransaction(async (tx) => {
    const [battleSnap, userSnap] = await Promise.all([
      tx.get(battleRef),
      tx.get(userRef),
    ]);
    if (!battleSnap.exists) throw httpsError("not-found", "Battle not found.");
    const battle = battleSnap.data() || {};
    const userData = userSnap.data() || {};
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

    // Wire `war_valor` (+15% WAR PWR) clan buff for Clan War battles before any writes
    let effectivePower = computeEffectiveCombatPower(userData);
    if (
      isClanWarBattleType(battle.type)
      && typeof userData.clanId === "string"
      && isValidDocId(userData.clanId)
    ) {
      const clanSnap = await tx.get(db.collection("clans").doc(userData.clanId));
      if (clanSnap.exists) {
        const cData = clanSnap.data() || {};
        const buffs = computeClanBuffMultipliers(cData.activeBuffs, nowMs, Number(cData.level) || 1);
        if (buffs.warPowerBonus > 0) {
          effectivePower = Math.round(effectivePower * (1 + buffs.warPowerBonus));
        }
      }
    }

    const onLocal = local.some((p) => p?.id === uid);
    const enemyTeam = onLocal ? opp : local;
    const targetPlayer = enemyTeam.find((p) => (Number(p?.health) || 0) > 0);
    const targetMaxHealth = Number(targetPlayer?.maxHealth) || Number(targetPlayer?.health) || 140;
    const targetDamageReduction = Math.max(0, Math.min(0.30, Number(targetPlayer?.damageReduction) || 0));

    const bonuses = computeConstellationBonuses(
      userData.selectedClass,
      userData.unlockedConstellationIds
    );
    const { damage, isCrit } = computeModifiedStrikeDamage({
      basePower: effectivePower,
      correctForm,
      targetMaxHealth,
      damageBonus: bonuses.damageBonus,
      critChance: bonuses.critChance,
      damageReduction: targetDamageReduction,
    });

    const applied = applyPlayerStrike({
      localTeam: local,
      opponentTeam: opp,
      uid,
      damage,
      eventId: randomUUID(),
      isCrit,
      actorClass: userData.selectedClass,
      healEventId: randomUUID(),
    });
    if (!applied.ok) {
      throw httpsError(
        "failed-precondition",
        applied.reason === "dead" ? "Fallen hero cannot strike." : "No one left to hit."
      );
    }

    const nowTs = admin.firestore.Timestamp.now();
    let nextLocalTeam = applied.localTeam;
    let nextOppTeam = applied.opponentTeam;
    let nextCombatLog = appendCombatLog(battle.combatLog, {
      ...applied.event,
      timestamp: nowTs,
    });
    if (applied.healEvent) {
      nextCombatLog = appendCombatLog(nextCombatLog, {
        ...applied.healEvent,
        timestamp: nowTs,
      });
    }

    const updatePayload: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
      localTeam: nextLocalTeam,
      opponentTeam: nextOppTeam,
      combatLog: nextCombatLog,
      lastStrikeAt: { ...lastMap, [uid]: nowTs },
      strikeCounts: { ...counts, [uid]: used + 1 },
    };

    // Server-side bot auto-tick: suppressing client tickBotCombat cannot freeze bots.
    if (!isBattleWiped(nextLocalTeam, nextOppTeam)) {
      const lastBotTickAtMs = readTimestampMs(battle.lastBotTickAt);
      const createdAtMs = readTimestampMs(battle.createdAt);
      if (
        shouldAutoTickBots(
          {
            localTeam: nextLocalTeam,
            opponentTeam: nextOppTeam,
            lastBotTickAtMs,
            createdAtMs,
          },
          nowMs
        )
      ) {
        const sim = simulateMissedBotTicks({
          localTeam: nextLocalTeam,
          opponentTeam: nextOppTeam,
          surrenderedBy: battle.surrenderedBy,
          lastBotTickAtMs: lastBotTickAtMs || (createdAtMs ? 0 : nowMs - BOT_AUTO_TICK_INTERVAL_MS),
          createdAtMs,
          nowMs,
          damage: botTickDamage(heroLevel(userData)),
          seed: `${battleId}_${nowMs}`,
          eventId: () => randomUUID(),
        });
        if (sim.ticksApplied > 0) {
          nextLocalTeam = sim.localTeam;
          nextOppTeam = sim.opponentTeam;
          for (const botEvent of sim.events) {
            nextCombatLog = appendCombatLog(nextCombatLog, { ...botEvent, timestamp: nowTs });
          }
          updatePayload.localTeam = nextLocalTeam;
          updatePayload.opponentTeam = nextOppTeam;
          updatePayload.combatLog = nextCombatLog;
          updatePayload.lastBotTickAt = nowTs;
        }
      }
    }

    if (isBattleWiped(nextLocalTeam, nextOppTeam)) {
      updatePayload.status = "Finished";
    }
    tx.update(battleRef, updatePayload);
    return { applied: true, damage, isCrit };
  });
}

export async function handleTickBotCombat(db: DB, uid: string, battleId: string) {
  if (!isValidDocId(battleId)) throw httpsError("invalid-argument", "Invalid battleId.");
  const battleRef = db.collection("battles").doc(battleId);
  const userRef = db.collection("users").doc(uid);
  return db.runTransaction(async (tx) => {
    const battleSnap = await tx.get(battleRef);
    const userSnap = await tx.get(userRef);
    if (!battleSnap.exists) throw httpsError("not-found", "Battle not found.");
    const battle = battleSnap.data() || {};
    if (battle.createdByServer !== true) return { applied: false, reason: "unstamped" };
    if (!battleActive(battle.status)) return { applied: false, reason: "inactive" };
    if (typeof battle.surrenderedBy === "string" && battle.surrenderedBy.length > 0) {
      return { applied: false, reason: "surrendered" };
    }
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
    const updatePayload: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
      localTeam: ticked.localTeam,
      opponentTeam: ticked.opponentTeam,
      combatLog: log,
      lastBotTickAt: now,
    };
    if (isBattleWiped(ticked.localTeam, ticked.opponentTeam)) {
      updatePayload.status = "Finished";
    }
    tx.update(battleRef, updatePayload);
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
    const clanId = typeof data.clanId === "string" && isValidDocId(data.clanId) ? data.clanId : null;
    const clanRef = clanId ? db.collection("clans").doc(clanId) : null;
    const clanSnap = clanRef ? await tx.get(clanRef) : null;

    const next = moderationAfterReport(data.fitrpgReportCount);
    const updates: Record<string, admin.firestore.FieldValue | string | number> = {
      fitrpgReportCount: next.fitrpgReportCount,
    };
    if (next.hideProfile) {
      const held = `Held${targetUid.slice(0, 4)}`;
      updates.fitrpgModerationStatus = "hidden";
      updates.username = held;
      updates.usernameLower = held.toLowerCase();
      if (clanRef && clanSnap?.exists) {
        const clanData = clanSnap.data() || {};
        const members = Array.isArray(clanData.members) ? clanData.members : [];
        const updatedMembers = members.map((m: ClanMemberRecord) =>
          m?.id === targetUid ? { ...m, username: held } : m
        );
        tx.update(clanRef, { members: updatedMembers });
      }
    }
    tx.update(userRef, updates);
  });
}

export async function handleSwitchFitRPGClass(db: DB, uid: string, rawClass: unknown) {
  const userRef = db.collection("users").doc(uid);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) throw httpsError("not-found", "User not found.");
    const data = snap.data() || {};
    const built = buildFitRPGClassSwitchPayload(rawClass, data);
    if (!built.ok) {
      if (built.reason === "no_hero") {
        throw httpsError("failed-precondition", "Create a hero first.");
      }
      throw httpsError("invalid-argument", "Invalid character class.");
    }
    const clanId = typeof data.clanId === "string" && isValidDocId(data.clanId) ? data.clanId : null;
    const clanRef = clanId ? db.collection("clans").doc(clanId) : null;
    const clanSnap = clanRef ? await tx.get(clanRef) : null;

    const updates: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
      selectedClass: built.selectedClass,
      progressions: built.progressions,
      pvpTrophies: built.pvpTrophies,
      equippedWeaponId: built.equippedWeaponId ?? admin.firestore.FieldValue.delete(),
      equippedArmorId: built.equippedArmorId ?? admin.firestore.FieldValue.delete(),
      lastActive: admin.firestore.FieldValue.serverTimestamp(),
    };
    tx.update(userRef, updates);

    if (clanRef && clanSnap?.exists) {
      const clanData = clanSnap.data() || {};
      const members = Array.isArray(clanData.members) ? clanData.members : [];
      const updatedMembers = members.map((m: ClanMemberRecord) =>
        m?.id === uid
          ? { ...m, characterClass: built.selectedClass, level: built.activeClassLevel }
          : m
      );
      tx.update(clanRef, { members: updatedMembers });
    }

    return {
      success: true,
      selectedClass: built.selectedClass,
      equippedWeaponId: built.equippedWeaponId,
      equippedArmorId: built.equippedArmorId,
    };
  });
}

export async function handleUpdateFitRPGUsername(db: DB, uid: string, rawUsername: unknown) {
  const nameVerdict = validateHeroName(rawUsername);
  if (!nameVerdict.ok) {
    throw httpsError("invalid-argument", "Use 2–18 letters or numbers. No links or slurs.");
  }
  const lower = nameVerdict.value.toLowerCase();
  const userRef = db.collection("users").doc(uid);
  const lowerQuery = db.collection("users").where("usernameLower", "==", lower).limit(2);
  const exactQuery = db.collection("users").where("username", "==", nameVerdict.value).limit(2);

  await db.runTransaction(async (tx) => {
    const [snap, byLower, byExact] = await Promise.all([
      tx.get(userRef),
      tx.get(lowerQuery),
      tx.get(exactQuery),
    ]);
    const taken = [...byLower.docs, ...byExact.docs].some((doc) => doc.id !== uid);
    if (taken) {
      throw httpsError("already-exists", "This name is already taken. Please choose another.");
    }
    if (!snap.exists) throw httpsError("not-found", "User not found.");
    const data = snap.data() || {};
    if (!isFitRPGClass(data.selectedClass)) {
      throw httpsError("failed-precondition", "Create a hero first.");
    }
    if (data.fitrpgModerationStatus === "hidden") {
      throw httpsError("permission-denied", "Profile is under moderation review.");
    }
    const clanId = typeof data.clanId === "string" && isValidDocId(data.clanId) ? data.clanId : null;
    const clanRef = clanId ? db.collection("clans").doc(clanId) : null;
    const clanSnap = clanRef ? await tx.get(clanRef) : null;

    tx.update(userRef, {
      username: nameVerdict.value,
      usernameLower: lower,
      lastActive: admin.firestore.FieldValue.serverTimestamp(),
    });
    if (clanRef && clanSnap?.exists) {
      const clanData = clanSnap.data() || {};
      const members = Array.isArray(clanData.members) ? clanData.members : [];
      const updatedMembers = members.map((m: ClanMemberRecord) =>
        m?.id === uid ? { ...m, username: nameVerdict.value } : m
      );
      tx.update(clanRef, { members: updatedMembers });
    }
  });

  return { success: true, username: nameVerdict.value };
}

export async function handleSubmitFitRPGReport(
  db: DB,
  reporterUid: string,
  data: Record<string, unknown>,
  opts?: { isAnonymous?: boolean }
) {
  const isAnonymous = opts?.isAnonymous === true;
  const targetType = String(data?.targetType || "player").toLowerCase();
  if (targetType !== "player" && targetType !== "clan") {
    throw httpsError("invalid-argument", "Invalid report target type.");
  }
  const targetId = String(data?.targetId || data?.targetUid || "").trim();
  if (!isValidDocId(targetId)) {
    throw httpsError("invalid-argument", "Invalid target id.");
  }
  if (targetType === "player" && targetId === reporterUid) {
    throw httpsError("invalid-argument", "Cannot report yourself.");
  }
  const cleanReason = String(data?.reason || "Inappropriate content").trim().slice(0, 200);
  if (!cleanReason) {
    throw httpsError("invalid-argument", "Report reason required.");
  }

  const reportDocId = targetType === "clan"
    ? `fitrpg_clan_${targetId}_${reporterUid}`
    : `fitrpg_${targetId}_${reporterUid}`;
  const reportRef = db.collection("fitrpg_reports").doc(reportDocId);
  const reporterRef = db.collection("users").doc(reporterUid);

  const outcome = await db.runTransaction(async (tx) => {
    const [reporterSnap, existingReport] = await Promise.all([
      tx.get(reporterRef),
      tx.get(reportRef),
    ]);
    const reporterData = reporterSnap.data() || {};
    if (!isFitRPGClass(reporterData.selectedClass)) {
      throw httpsError("failed-precondition", "Create a hero before submitting reports.");
    }
    if (existingReport.exists) {
      return { alreadyReported: true };
    }

    // Per-user hourly report rate limit (max 10 distinct reports/hour)
    const MAX_REPORTS_PER_HOUR = 10;
    const currentHourKey = Math.floor(Date.now() / 3_600_000);
    const prevHourKey = Number(reporterData.fitrpgReportHourKey || 0);
    const prevHourCount = prevHourKey === currentHourKey ? Number(reporterData.fitrpgReportHourCount || 0) : 0;
    if (prevHourCount >= MAX_REPORTS_PER_HOUR) {
      throw httpsError("resource-exhausted", "Too many reports submitted recently. Please try again later.");
    }
    const reporterRateUpdate = {
      fitrpgReportHourKey: currentHourKey,
      fitrpgReportHourCount: prevHourCount + 1,
    };

    if (targetType === "clan") {
      const clanRef = db.collection("clans").doc(targetId);
      const clanSnap = await tx.get(clanRef);
      if (!clanSnap.exists) {
        throw httpsError("not-found", "Clan not found.");
      }
      const clanData = clanSnap.data() || {};
      if (!isAnonymous) {
        const next = moderationAfterReport(clanData.fitrpgReportCount);
        const clanUpdates: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
          fitrpgReportCount: next.fitrpgReportCount,
        };
        if (next.hideProfile) {
          clanUpdates.fitrpgModerationStatus = "hidden";
          clanUpdates.name = `Guild ${targetId.slice(-4)}`;
          clanUpdates.description = "";
        }
        tx.update(clanRef, clanUpdates);
      }
      tx.update(reporterRef, reporterRateUpdate);
      tx.set(reportRef, {
        app: "fitrpg",
        targetType: "clan",
        targetClanId: targetId,
        targetUid: String(clanData.leaderId || targetId),
        reporterUid,
        reporterIsAnonymous: isAnonymous,
        reason: cleanReason,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        handledByCallable: true,
      });
      return { alreadyReported: false };
    }

    const targetRef = db.collection("users").doc(targetId);
    const targetSnap = await tx.get(targetRef);
    if (!targetSnap.exists) {
      throw httpsError("not-found", "Player not found.");
    }
    const targetData = targetSnap.data() || {};
    if (!isFitRPGClass(targetData.selectedClass)) {
      throw httpsError("not-found", "Player not found.");
    }
    const clanId = typeof targetData.clanId === "string" && isValidDocId(targetData.clanId)
      ? targetData.clanId
      : null;
    const clanRef = !isAnonymous && clanId ? db.collection("clans").doc(clanId) : null;
    const clanSnap = clanRef ? await tx.get(clanRef) : null;

    if (!isAnonymous) {
      const next = moderationAfterReport(targetData.fitrpgReportCount);
      const userUpdates: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
        fitrpgReportCount: next.fitrpgReportCount,
      };
      if (next.hideProfile) {
        const held = `Held${targetId.slice(0, 4)}`;
        userUpdates.fitrpgModerationStatus = "hidden";
        userUpdates.username = held;
        userUpdates.usernameLower = held.toLowerCase();
        if (clanRef && clanSnap?.exists) {
          const clanData = clanSnap.data() || {};
          const members = Array.isArray(clanData.members) ? clanData.members : [];
          const updatedMembers = members.map((m: ClanMemberRecord) =>
            m?.id === targetId ? { ...m, username: held } : m
          );
          tx.update(clanRef, { members: updatedMembers });
        }
      }
      tx.update(targetRef, userUpdates);
    }
    tx.update(reporterRef, reporterRateUpdate);
    tx.set(reportRef, {
      app: "fitrpg",
      targetType: "player",
      targetUid: targetId,
      reporterUid,
      reporterIsAnonymous: isAnonymous,
      reason: cleanReason,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      handledByCallable: true,
    });
    return { alreadyReported: false };
  });

  if (!outcome.alreadyReported) {
    console.warn(
      "[FITRPG_MODERATION_ALERT_24H_SLA]",
      JSON.stringify({ reportDocId, targetType, targetId, reporterUid, isAnonymous, reason: cleanReason })
    );
  }

  return { success: true, alreadyReported: outcome.alreadyReported };
}

export async function handleLeaveTeamMatchmaking(
  db: DB,
  uid: string,
  rawTicketId: unknown
) {
  const ticketId = typeof rawTicketId === "string" ? rawTicketId.trim() : "";
  if (!isValidDocId(ticketId)) {
    throw httpsError("invalid-argument", "Invalid ticketId.");
  }

  const ticketRef = db.collection("matchmaking").doc(ticketId);
  const outcome = await db.runTransaction(async (tx) => {
    const ticketSnap = await tx.get(ticketRef);
    if (!ticketSnap.exists) {
      return { removed: false };
    }
    const ticket = ticketSnap.data() || {};
    if (ticket.status !== "searchingTeammates") {
      return { removed: false };
    }

    const battleId = typeof ticket.battleId === "string" && isValidDocId(ticket.battleId)
      ? ticket.battleId
      : null;
    const battleRef = battleId ? db.collection("battles").doc(battleId) : null;
    const battleSnap = battleRef ? await tx.get(battleRef) : null;

    const isOpenLobbyBattle = Boolean(
      battleRef &&
      battleSnap?.exists &&
      battleSnap.data()?.createdByServer !== true &&
      battleSnap.data()?.status === "Searching..." &&
      isBattleParticipant(battleSnap.data() || {}, String(ticket.uid || ""))
    );

    if (ticket.uid === uid) {
      if (isOpenLobbyBattle && battleRef) {
        tx.delete(battleRef);
      }
      tx.delete(ticketRef);
      return { removed: true };
    }

    const rawTeam = Array.isArray(ticket.team) ? ticket.team : [];
    const nextTeam = rawTeam.filter((p: any) => p?.id !== uid);
    const rawPending = Array.isArray(ticket.pendingInvites) ? ticket.pendingInvites : [];
    const nextPending = rawPending.filter((id: unknown) => id !== uid);

    const bData = isOpenLobbyBattle && battleSnap ? (battleSnap.data() || {}) : null;
    const rawLocalTeam = bData && Array.isArray(bData.localTeam) ? bData.localTeam : [];
    const nextLocalTeam = rawLocalTeam.filter((p: any) => p?.id !== uid);
    const rawParticipantUids = bData && Array.isArray(bData.participantUids) ? bData.participantUids : [];
    const nextParticipantUids = rawParticipantUids.filter((id: unknown) => id !== uid);

    const changedTicket = nextTeam.length !== rawTeam.length || nextPending.length !== rawPending.length;
    const changedBattle = nextLocalTeam.length !== rawLocalTeam.length || nextParticipantUids.length !== rawParticipantUids.length;
    if (!changedTicket && !changedBattle) {
      return { removed: false };
    }

    if (changedTicket) {
      const ticketUpdates: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
        team: nextTeam,
      };
      if (Array.isArray(ticket.pendingInvites)) {
        ticketUpdates.pendingInvites = nextPending;
      }
      tx.update(ticketRef, ticketUpdates);
    }

    if (isOpenLobbyBattle && battleRef && changedBattle) {
      const battleUpdates: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
        localTeam: nextLocalTeam,
      };
      if (Array.isArray(bData?.participantUids)) {
        battleUpdates.participantUids = nextParticipantUids;
      }
      tx.update(battleRef, battleUpdates);
    }

    return { removed: true };
  });

  return { success: true, removed: outcome.removed };
}

export async function handleCreateFitRPGHero(
  db: DB,
  uid: string,
  data: Record<string, unknown>
) {
  const nameVerdict = validateHeroName(data.username);
  if (!nameVerdict.ok) {
    throw httpsError("invalid-argument", "Use 2–18 letters or numbers. No links or slurs.");
  }
  const lower = nameVerdict.value.toLowerCase();

  const userRef = db.collection("users").doc(uid);
  const lowerQuery = db.collection("users").where("usernameLower", "==", lower).limit(2);
  const exactQuery = db.collection("users").where("username", "==", nameVerdict.value).limit(2);

  const created = await db.runTransaction(async (tx) => {
    const [snap, byLower, byExact] = await Promise.all([
      tx.get(userRef),
      tx.get(lowerQuery),
      tx.get(exactQuery),
    ]);
    const existing = snap.exists ? (snap.data() as Record<string, unknown>) : {};
    const built = buildFitRPGHeroInitPayload(uid, nameVerdict.value, data.selectedClass, existing);
    if (!built.ok) {
      if (built.reason === "already_exists") {
        return { alreadyExists: true, payload: existing };
      }
      if (built.reason === "invalid_class") {
        throw httpsError("invalid-argument", "Invalid character class.");
      }
      throw httpsError("invalid-argument", "Use 2–18 letters or numbers. No links or slurs.");
    }
    const taken = [...byLower.docs, ...byExact.docs].some((doc) => doc.id !== uid);
    if (taken) {
      throw httpsError("already-exists", "This name is already taken. Please choose another.");
    }
    const now = admin.firestore.FieldValue.serverTimestamp();
    tx.set(
      userRef,
      {
        ...built.payload,
        lastActive: now,
        fitrpgHeroInitializedAt: now,
        lastEnergyRegenAt: admin.firestore.Timestamp.now(),
        fitrpgDeletedAt: admin.firestore.FieldValue.delete(),
      },
      { merge: true }
    );
    return { alreadyExists: false, payload: built.payload };
  });

  return {
    success: true,
    alreadyExists: created.alreadyExists,
    username: created.payload.username || nameVerdict.value,
    selectedClass: created.payload.selectedClass,
  };
}

async function hasExternalSiblingCollectionData(db: DB, uid: string): Promise<boolean> {
  try {
    const docChecks = await Promise.all([
      db.collection("yoga_users").doc(uid).get(),
      db.collection("yoga_leaderboard").doc(uid).get(),
      db.collection("autora_users").doc(uid).get(),
      db.collection("ai_usage").doc(uid).get(),
      db.collection("food_ai_usage").doc(uid).get(),
      db.collection("food_search_usage").doc(uid).get(),
    ]);
    if (docChecks.some((snap) => snap.exists)) return true;

    const queryChecks = await Promise.all([
      db.collection("shared_workouts").where("creatorUid", "==", uid).limit(1).get(),
      db.collection("autora_listings").where("sellerId", "==", uid).limit(1).get(),
      db.collection("autora_favorites").where("userId", "==", uid).limit(1).get(),
      db.collection("autora_blocks").where("userId", "==", uid).limit(1).get(),
      db.collection("autora_deferred").where("userId", "==", uid).limit(1).get(),
      db.collection("autora_owned").where("userId", "==", uid).limit(1).get(),
      db.collection("autora_saved_searches").where("userId", "==", uid).limit(1).get(),
      db.collection("autora_chats").where("participantIds", "array-contains", uid).limit(1).get(),
      db.collection("autora_messages").where("senderId", "==", uid).limit(1).get(),
      db.collection("autora_reports").where("reporterId", "==", uid).limit(1).get(),
      db.collection("autora_search_hits").where("userId", "==", uid).limit(1).get(),
      db.collection("garments").where("userId", "==", uid).limit(1).get(),
      db.collection("garments").where("ownerUid", "==", uid).limit(1).get(),
      db.collection("tryon_jobs").where("userId", "==", uid).limit(1).get(),
      db.collection("tryon_jobs").where("uid", "==", uid).limit(1).get(),
    ]);
    if (queryChecks.some((snap) => !snap.empty)) return true;

    // Check non-FitRPG reports (e.g. WorkoutTracker) so shared Auth isn't deleted
    const reportsSnap = await db.collection("reports").where("reporterUid", "==", uid).limit(5).get();
    if (reportsSnap.docs.some((doc) => !isFitRpgPlayerReport(doc.data()))) return true;

    return false;
  } catch (err) {
    // Fail-closed: if we cannot prove no sibling data exists, preserve Firebase Auth.
    console.warn("hasExternalSiblingCollectionData check failed; preserving Auth:", err);
    return true;
  }
}

export async function readAuthDeleteSafe(db: DB, uid: string): Promise<boolean> {
  const userRef = db.collection("users").doc(uid);
  const [snap, hasExternalSiblingData] = await Promise.all([
    userRef.get(),
    hasExternalSiblingCollectionData(db, uid),
  ]);
  if (hasExternalSiblingData) return false;
  // Always inspect subcollections even if users/{uid} is missing (phantom parent docs can still
  // host sibling subcollections like WorkoutTracker's `workouts`).
  const subs = (await userRef.listCollections()).map((col) => col.id);
  if (!snap.exists) {
    return fitrpgAuthDeleteSafe([], subs, undefined, false, false);
  }
  const data = snap.data() || {};
  return fitrpgAuthDeleteSafe(Object.keys(data), subs, data.selectedClass, false, true);
}
