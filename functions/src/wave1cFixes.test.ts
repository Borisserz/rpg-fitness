import * as fs from "node:fs";
import * as path from "node:path";
import {
  anonymizeBattleForDeletedUser,
  buildModerationAlertPayload,
  canAddFriend,
  fitrpgAuthDeleteSafe,
  MAX_FRIENDS_COUNT,
} from "./accountSafety";
import {
  computeDuplicateLootBonusGold,
  derivePvpWinnerId,
  isEarlyWinTradeSurrender,
  pickUnownedLootDrop,
  PVE_DUPLICATE_LOOT_GOLD_BONUS,
} from "./battleHelpers";
import {
  applyBotTick,
  applyPlayerStrike,
  simulateMissedBotTicks,
} from "./battleStrike";
import { maxClanMembers } from "./clanGuards";
import { PVE_GOLD_CAP } from "./economyHelpers";
import { canMatchTickets, hasOverlappingTeamMembers } from "./matchmakingHelpers";
import { readAuthDeleteSafe } from "./p0Handlers";
import { hasDailyClanWarAttacksRemaining } from "./rewardFacts";
import { PVE_LOOT_BY_RARITY, PVE_LOOT_POOL, SHOP_ITEM_COSTS } from "./shopCatalog";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

// ============================================================================
// 1.14 Healer 1v1 Sustain + 3v3 Lowest-Ally Heal
// ============================================================================
{
  const healer = { id: "h1", name: "Lyra", characterClass: "Healer", health: 80, maxHealth: 120, reps: 0 };
  const foe = { id: "o1", name: "Foe1", characterClass: "Swordsman", health: 100, maxHealth: 100, reps: 0 };

  const res1v1 = applyPlayerStrike({
    localTeam: [healer],
    opponentTeam: [foe],
    uid: "h1",
    damage: 20,
    eventId: "e_1v1",
    actorClass: "Healer",
  });
  assert(res1v1.ok, "1v1 healer strike succeeds");
  if (res1v1.ok) {
    assert(res1v1.localTeam[0].health === 87, `expected 1v1 healer HP 87 (+7), got ${res1v1.localTeam[0].health}`);
    assert(res1v1.healEvent?.actionType === "Heal" && res1v1.healEvent?.value === 7, "1v1 self-heal event logged");
  }

  // Tiny damage still heals at least 1 HP
  const resTiny = applyPlayerStrike({
    localTeam: [{ ...healer, health: 80 }],
    opponentTeam: [foe],
    uid: "h1",
    damage: 2,
    eventId: "e_1v1_tiny",
    actorClass: "Healer",
  });
  assert(resTiny.ok && resTiny.localTeam[0].health === 81 && resTiny.healEvent?.value === 1, "1v1 healer heals at least 1 HP");

  // Cap at maxHealth
  const resCap = applyPlayerStrike({
    localTeam: [{ ...healer, health: 118 }],
    opponentTeam: [foe],
    uid: "h1",
    damage: 20,
    eventId: "e_1v1_cap",
    actorClass: "Healer",
  });
  assert(resCap.ok && resCap.localTeam[0].health === 120 && resCap.healEvent?.value === 2, "1v1 healer caps at maxHealth");

  // No heal event when already at full HP
  const resFull = applyPlayerStrike({
    localTeam: [{ ...healer, health: 120 }],
    opponentTeam: [foe],
    uid: "h1",
    damage: 20,
    eventId: "e_1v1_full",
    actorClass: "Healer",
  });
  assert(resFull.ok && !resFull.healEvent, "1v1 healer at full HP emits no heal event");

  // 1v1 Healer bot also self-heals on applyBotTick
  const botTick1v1 = applyBotTick({
    localTeam: [foe],
    opponentTeam: [{ id: "bot_heal", name: "BotHealer", characterClass: "Healer", health: 70, maxHealth: 120, reps: 0 }],
    damage: 20,
    rng: () => 0,
    eventId: () => "ev_b",
  });
  assert(
    botTick1v1.opponentTeam[0].health === 77 && botTick1v1.events.some((e) => e.actionType === "Heal" && e.value === 7),
    `1v1 healer bot should self-heal to 77, got ${botTick1v1.opponentTeam[0].health}`
  );

  // 3v3 lowest-ally heal (45%) remains unchanged
  const allyLow = { id: "a1", name: "Tank", characterClass: "Swordsman", health: 40, maxHealth: 120, reps: 0 };
  const allyHigh = { id: "a2", name: "Mage", characterClass: "Mage", health: 100, maxHealth: 120, reps: 0 };
  const res3v3 = applyPlayerStrike({
    localTeam: [{ ...healer, health: 100 }, allyLow, allyHigh],
    opponentTeam: [foe],
    uid: "h1",
    damage: 20,
    eventId: "e_3v3",
    actorClass: "Healer",
  });
  assert(
    res3v3.ok && res3v3.localTeam[1].health === 49 && res3v3.healEvent?.value === 9,
    "3v3 healer heals lowest-HP ally for 45% (+9)"
  );
}

// ============================================================================
// 1.15a Early-Surrender Win-Trade Symmetric Flag
// ============================================================================
{
  const t0 = 1_750_000_000_000;
  // Once earlySurrender: true is persisted on battle, late settler (>15s) STILL gets early surrender!
  assert(
    isEarlyWinTradeSurrender(
      {
        earlySurrender: true,
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 0, u2: 0 },
      },
      t0 + 45_000
    ) === true,
    "persisted earlySurrender=true must remain early surrender symmetrically for opponent settling later"
  );
}

// ============================================================================
// 1.15b Bot-Suppression 100%-Win Exploit (simulateMissedBotTicks)
// ============================================================================
{
  const t0 = 1_750_000_000_000;
  const localTeam = [{ id: "u1", name: "Cheater", health: 250, maxHealth: 250, reps: 1 }];
  const oppTeam = [{ id: "bot_1", name: "Guard", health: 230, maxHealth: 250, reps: 0, isBot: true }];

  // Player strikes once then suppresses tickBotCombat for 60s
  const sim = simulateMissedBotTicks({
    localTeam,
    opponentTeam: oppTeam,
    lastBotTickAtMs: null,
    createdAtMs: t0,
    nowMs: t0 + 60_000,
    damage: 13,
    seed: "battle_exploit_1",
  });
  assert(sim.ticksApplied === 17, `expected 17 missed bot ticks over 60s, got ${sim.ticksApplied}`);
  assert((sim.localTeam[0].health || 0) < 250, "missed bot ticks damage suppressor");
  assert((sim.opponentTeam[0].reps || 0) === 17, `bot should gain 17 reps, got ${sim.opponentTeam[0].reps}`);
  const winner = derivePvpWinnerId({ localTeam: sim.localTeam, opponentTeam: sim.opponentTeam });
  assert(winner === "bot_1", `bot must win against 1-rep suppressor, got winner=${winner}`);

  // Deterministic: same seed produces identical outcome
  const sim2 = simulateMissedBotTicks({
    localTeam,
    opponentTeam: oppTeam,
    lastBotTickAtMs: null,
    createdAtMs: t0,
    nowMs: t0 + 60_000,
    damage: 13,
    seed: "battle_exploit_1",
  });
  assert(
    sim.localTeam[0].health === sim2.localTeam[0].health
      && sim.opponentTeam[0].reps === sim2.opponentTeam[0].reps,
    "simulateMissedBotTicks must be deterministic"
  );

  // Cap at createdAtMs + 60_000 even if settling 10 minutes later
  const simLate = simulateMissedBotTicks({
    localTeam: [{ id: "u1", name: "Hero", health: 5000, maxHealth: 5000, reps: 1 }],
    opponentTeam: [{ id: "bot_1", name: "Guard", health: 5000, maxHealth: 5000, reps: 0, isBot: true }],
    lastBotTickAtMs: null,
    createdAtMs: t0,
    nowMs: t0 + 600_000,
    damage: 10,
    seed: "battle_late",
  });
  assert(simLate.ticksApplied === 17, `must cap simulation at 60s match end (17 ticks), got ${simLate.ticksApplied}`);

  // Stops immediately when player is wiped
  const simWipe = simulateMissedBotTicks({
    localTeam: [{ id: "u1", name: "LowHp", health: 25, maxHealth: 250, reps: 1 }],
    opponentTeam: [{ id: "bot_1", name: "Guard", health: 250, maxHealth: 250, reps: 0, isBot: true }],
    lastBotTickAtMs: null,
    createdAtMs: t0,
    nowMs: t0 + 60_000,
    damage: 20,
    seed: "battle_wipe",
  });
  assert(simWipe.ticksApplied === 2 && simWipe.localTeam[0].health === 0, "stops ticking once player is wiped");

  // Skips when surrendered, already wiped, or no alive bots
  const simSurrendered = simulateMissedBotTicks({
    localTeam,
    opponentTeam: oppTeam,
    surrenderedBy: "u1",
    createdAtMs: t0,
    nowMs: t0 + 60_000,
    damage: 13,
  });
  assert(simSurrendered.ticksApplied === 0, "does not simulate bot ticks when surrendered");

  const simNoBots = simulateMissedBotTicks({
    localTeam,
    opponentTeam: [{ id: "u2", name: "Human", health: 250, maxHealth: 250, reps: 0 }],
    createdAtMs: t0,
    nowMs: t0 + 60_000,
    damage: 13,
  });
  assert(simNoBots.ticksApplied === 0, "does not simulate when no bots exist");
}

// ============================================================================
// 1.15c 3v3 Cross-Team Duplicate UID Exploit
// ============================================================================
{
  assert(
    hasOverlappingTeamMembers(
      [{ id: "u1" }, { id: "shared_uid" }],
      [{ id: "u2" }, { id: "shared_uid" }]
    ) === true,
    "detects overlapping human UID across teams"
  );
  assert(
    hasOverlappingTeamMembers(
      [{ id: "u1" }, { id: "bot_1", isBot: true }],
      [{ id: "u2" }, { id: "bot_1", isBot: true }]
    ) === false,
    "ignores shared bot IDs across teams"
  );
  const overlapMatch = canMatchTickets(
    { status: "searchingOpponent", uid: "u1", teamType: "3v3 Team Battle", team: [{ id: "u1" }, { id: "u3" }] },
    { status: "searchingOpponent", uid: "u2", teamType: "3v3 Team Battle", team: [{ id: "u2" }, { id: "u3" }] },
    "u1"
  );
  assert(!overlapMatch.ok && overlapMatch.reason === "overlapping_team_members", "canMatchTickets rejects overlapping 3v3 teams");

  const disjointMatch = canMatchTickets(
    { status: "searchingOpponent", uid: "u1", teamType: "3v3 Team Battle", team: [{ id: "u1" }, { id: "u3" }, { id: "bot_1", isBot: true }] },
    { status: "searchingOpponent", uid: "u2", teamType: "3v3 Team Battle", team: [{ id: "u2" }, { id: "u4" }, { id: "bot_1", isBot: true }] },
    "u1"
  );
  assert(disjointMatch.ok === true, "canMatchTickets allows disjoint 3v3 teams");
}

// ============================================================================
// 1.16 PvE Loot Pool + Class Preference + Duplicate Gold + Clan Cap + Clan War Daily Pre-Check
// ============================================================================
{
  // Pool includes shop weapons and _2 rings/amulets
  assert(PVE_LOOT_POOL.includes("wpn_com_1"), "PVE_LOOT_POOL includes common weapons");
  assert(PVE_LOOT_POOL.includes("wpn_myt_4"), "PVE_LOOT_POOL includes mythic weapons");
  assert(PVE_LOOT_POOL.includes("rng_com_2") && PVE_LOOT_POOL.includes("amu_leg_2"), "PVE_LOOT_POOL includes _2 rings and amulets");
  assert(PVE_LOOT_POOL.length === Object.keys(SHOP_ITEM_COSTS).length, "PVE_LOOT_POOL matches SHOP_ITEM_COSTS");
  const totalByRarity = Object.values(PVE_LOOT_BY_RARITY).reduce((s, arr) => s + arr.length, 0);
  assert(totalByRarity === PVE_LOOT_POOL.length, "PVE_LOOT_BY_RARITY covers every shop item cleanly");

  // Class preference: Mage prefers Mage-compatible/universal items over Archer-only items
  const mageDrop = pickUnownedLootDrop(
    ["wpn_rar_1", "wpn_rar_2", "arm_rar_1"], // wpn_rar_1=Archer, wpn_rar_2=Mage, arm_rar_1=Archer
    "rar",
    [],
    () => 0,
    "Mage"
  );
  assert(mageDrop === "wpn_rar_2", `Mage should receive class-compatible wpn_rar_2, got ${mageDrop}`);

  // Falls back to off-class unowned item only if no compatible items remain
  const fallbackDrop = pickUnownedLootDrop(
    ["wpn_rar_1", "wpn_rar_2"],
    "rar",
    ["wpn_rar_2"],
    () => 0,
    "Mage"
  );
  assert(fallbackDrop === "wpn_rar_1", `should fall back to remaining unowned item, got ${fallbackDrop}`);

  // Duplicate-exhausted gold bonus clamped to PVE_GOLD_CAP
  assert(PVE_DUPLICATE_LOOT_GOLD_BONUS === 25, "duplicate bonus constant is 25");
  assert(computeDuplicateLootBonusGold(100) === 25, "awards +25 when well below PVE_GOLD_CAP");
  assert(computeDuplicateLootBonusGold(PVE_GOLD_CAP - 10) === 10, "clamps duplicate bonus to remaining PVE_GOLD_CAP");
  assert(computeDuplicateLootBonusGold(PVE_GOLD_CAP) === 0, "0 duplicate bonus when already at PVE_GOLD_CAP");

  // Clan member cap at 50
  assert(maxClanMembers(1) === 10, "level 1 clan cap is 10");
  assert(maxClanMembers(5) === 30, "level 5 clan cap is 30");
  assert(maxClanMembers(9) === 50, "level 9 clan cap is 50");
  assert(maxClanMembers(10) === 50, "level 10 clan cap clamped at 50");
  assert(maxClanMembers(999) === 50, "level 999 clan cap clamped at 50");

  // Clan War daily pre-check
  const today = "2026-12-07";
  assert(hasDailyClanWarAttacksRemaining({}, today) === true, "0 attacks used -> remaining");
  assert(
    hasDailyClanWarAttacksRemaining({ day: today, clanWarAttacksDayKey: today, clanWarAttacksCount: 2 }, today) === true,
    "2 attacks used -> remaining"
  );
  assert(
    hasDailyClanWarAttacksRemaining({ day: today, clanWarAttacksDayKey: today, clanWarAttacksCount: 3 }, today) === false,
    "3 attacks used -> cap reached"
  );
  assert(
    hasDailyClanWarAttacksRemaining({ day: "2026-12-06", clanWarAttacksDayKey: "2026-12-06", clanWarAttacksCount: 3 }, today) === true,
    "previous day's 3 attacks reset on new UTC day"
  );
}

// ============================================================================
// 1.17 Harden cleanupFitRPGAccount + Friend Cap + SIWA Crash-Retry
// ============================================================================
{
  const anon = anonymizeBattleForDeletedUser(
    {
      participantUids: ["u_del", "u_other"],
      winnerId: "u_del",
      surrenderedBy: "u_del",
      localTeam: [{ id: "u_del", name: "RealName", health: 50, maxHealth: 100 }],
      opponentTeam: [{ id: "u_other", name: "Rival", health: 0, maxHealth: 100 }],
    },
    "u_del"
  );
  assert(!anon.participantUids.includes("u_del") && anon.participantUids.includes("u_other"), "scrubs uid from participantUids");
  assert(anon.localTeam[0].id === "deleted_user" && anon.localTeam[0].name === "Deleted Hero", "anonymizes team entry");
  assert(anon.opponentTeam[0].id === "u_other" && anon.opponentTeam[0].name === "Rival", "preserves opponent entry");
  assert(anon.winnerId === "deleted_user", "anonymizes winnerId");
  assert(anon.surrenderedBy === "deleted_user", "anonymizes surrenderedBy");

  // 200-friend cap
  assert(MAX_FRIENDS_COUNT === 200, "friend cap is 200");
  const fullFriends = Array.from({ length: 200 }, (_, i) => `f_${i}`);
  assert(canAddFriend(["a"], ["b"], "u1", "u2").ok === true, "allows adding friend under cap");
  assert(canAddFriend(fullFriends, ["b"], "u1", "u2").ok === false, "rejects when acceptor is at 200 friends");
  assert(canAddFriend(["a"], fullFriends, "u1", "u2").ok === false, "rejects when sender is at 200 friends");
  assert(canAddFriend(fullFriends, ["b"], "u1", "f_0").ok === true, "allows idempotent accept if already friends");

  // SIWA deferAuthDelete crash-retry deadlock fix
  assert(
    fitrpgAuthDeleteSafe([], [], undefined, false, false) === true,
    "missing user doc with zero sibling subcollections and zero external data is authDeleteSafe on retry"
  );
  assert(
    fitrpgAuthDeleteSafe([], ["workouts"], undefined, false, false) === false,
    "missing user doc with sibling subcollection MUST NOT be authDeleteSafe"
  );
  assert(
    fitrpgAuthDeleteSafe([], [], undefined, true, false) === false,
    "missing user doc with external sibling data MUST NOT be authDeleteSafe"
  );
}

// ============================================================================
// 1.18 Moderation 24h SLA Trigger + 1.19 Ecosystem Deploy Safety
// ============================================================================
{
  const alert = buildModerationAlertPayload("rep_123", {
    targetType: "player",
    targetUid: "bad_user",
    reason: "harassment",
    reporterIsAnonymous: true,
    createdAt: "2026-12-07T10:00:00.000Z",
  });
  assert(
    alert.reportId === "rep_123"
      && alert.targetType === "player"
      && alert.targetId === "bad_user"
      && alert.reason === "harassment"
      && alert.isAnonymous === true
      && alert.createdAt === "2026-12-07T10:00:00.000Z",
    "moderation alert payload captures all required 24h SLA fields"
  );

  const firebaseJson = JSON.parse(fs.readFileSync(path.resolve(__dirname, "../../firebase.json"), "utf8"));
  assert(
    Array.isArray(firebaseJson.firestore?.predeploy)
      && firebaseJson.firestore.predeploy.includes("node scripts/check-safe-deploy.js"),
    "firebase.json firestore block must include predeploy check-safe-deploy.js"
  );

  const deployScript = fs.readFileSync(path.resolve(__dirname, "../../scripts/deploy-fitrpg-safe.sh"), "utf8");
  assert(deployScript.includes('"onFitRPGReportCreated"'), "deploy-fitrpg-safe.sh must register onFitRPGReportCreated");
  assert(deployScript.includes("--hotfix"), "deploy-fitrpg-safe.sh must support --hotfix");

  const deployDoc = fs.readFileSync(path.resolve(__dirname, "../../docs/DEPLOY_ECOSYSTEM.md"), "utf8");
  assert(
    deployDoc.includes("./scripts/deploy-fitrpg-safe.sh --hotfix"),
    "DEPLOY_ECOSYSTEM.md must document ./scripts/deploy-fitrpg-safe.sh --hotfix"
  );
}

// Async readAuthDeleteSafe retry tests
async function runAsyncTests() {
  const makeFakeDb = (opts: { userExists: boolean; userData?: Record<string, any>; subcollections?: string[]; hasYoga?: boolean }) => {
    return {
      collection(name: string) {
        return {
          doc(id: string) {
            return {
              async get() {
                if (name === "users") {
                  return { exists: opts.userExists, id, data: () => opts.userData };
                }
                if (name === "yoga_users" && opts.hasYoga) {
                  return { exists: true, id, data: () => ({ xp: 10 }) };
                }
                return { exists: false, id, data: () => undefined };
              },
              async listCollections() {
                return (opts.subcollections || []).map((sub) => ({ id: sub }));
              },
            };
          },
          where() {
            return {
              limit() {
                return {
                  async get() {
                    return { empty: true, docs: [] };
                  },
                };
              },
            };
          },
        };
      },
    } as any;
  };

  assert(
    (await readAuthDeleteSafe(makeFakeDb({ userExists: false, subcollections: [] }), "u_retry")) === true,
    "readAuthDeleteSafe returns true for post-wipe SIWA crash retry"
  );
  assert(
    (await readAuthDeleteSafe(makeFakeDb({ userExists: false, subcollections: ["workouts"] }), "u_sibling_sub")) === false,
    "readAuthDeleteSafe returns false when phantom user doc has sibling subcollection"
  );
  assert(
    (await readAuthDeleteSafe(makeFakeDb({ userExists: false, subcollections: [], hasYoga: true }), "u_yoga")) === false,
    "readAuthDeleteSafe returns false when external yoga_users doc exists"
  );
}

runAsyncTests().then(() => {
  console.log("wave1cFixes.test.ts: OK");
}).catch((err) => {
  console.error(err);
  process.exit(1);
});
