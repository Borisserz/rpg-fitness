import * as admin from "firebase-admin";
import * as fs from "node:fs";
import * as path from "node:path";
import {
  canReuseMatchmakingBattle,
  computePvpMaxHealth,
  isEarlyWinTradeSurrender,
  resolveActiveClassLevel,
  sanitizeBattlePlayerFromUser,
  stripUserForPublic,
} from "./battleHelpers";
import {
  BOT_AUTO_TICK_INTERVAL_MS,
  computeModifiedStrikeDamage,
  shouldAutoTickBots,
  strikeDamage,
} from "./battleStrike";
import {
  applyPassiveEnergyRegen,
  consumeOrDeductMatchEnergy,
  PVE_BATTLE_ENERGY,
  PVE_MIN_WIN_ELAPSED_MS,
  validatePvESessionForResolve,
} from "./economyHelpers";
import {
  activityRewardFromFacts,
  checkAndIncrementDailyClanWarAttacks,
  computeWorldBossMaxHP,
  isDailyQuestInRotation,
  isWithinWorldBossGraceWindow,
  MAX_DAILY_CLAN_WAR_ATTACKS,
  MAX_DAILY_STORY_STAGES,
  readRewardBudget,
  resolveActivityTargetClass,
  WORLD_BOSS_GRACE_WINDOW_MS,
  WORLD_BOSS_ROTATION,
} from "./rewardFacts";
import {
  CLAN_DISBAND_COOLDOWN_MS,
  handleCreateClan,
  handleDisbandClan,
  handleKickClanMember,
  handleLeaveTeamMatchmaking,
  handleRecordBattleRep,
  handleSubmitFitRPGReport,
  handleUpdateFitRPGUsername,
} from "./p0Handlers";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

// --- Fake in-memory Firestore for handler transaction tests ---
function createMockDb(initialDocs: Record<string, Record<string, any>>) {
  const store = new Map<string, Record<string, any>>();
  for (const [k, v] of Object.entries(initialDocs)) {
    store.set(k, JSON.parse(JSON.stringify(v)));
  }

  function applyUpdate(existing: Record<string, any>, data: Record<string, any>) {
    const out = { ...existing };
    for (const [k, v] of Object.entries(data)) {
      if (v && typeof v === "object" && (v as any).constructor?.name === "DeleteTransform") {
        delete out[k];
      } else {
        out[k] = v;
      }
    }
    return out;
  }

  function makeRef(docPath: string): any {
    return {
      path: docPath,
      id: docPath.split("/").pop(),
      collection(sub: string) {
        return {
          doc(id: string) {
            return makeRef(`${docPath}/${sub}/${id}`);
          },
        };
      },
      async get() {
        const val = store.get(docPath);
        return {
          exists: val !== undefined,
          id: docPath.split("/").pop(),
          data: () => (val !== undefined ? { ...val } : undefined),
        };
      },
    };
  }

  const db: any = {
    store,
    collection(name: string) {
      return {
        doc(id: string) {
          return makeRef(`${name}/${id}`);
        },
        where() {
          return {
            limit() {
              return {
                async get() {
                  return { docs: [], empty: true, size: 0 };
                },
              };
            },
          };
        },
      };
    },
    async runTransaction(fn: (tx: any) => Promise<any>) {
      const pendingWrites: Array<() => void> = [];
      let hasWritten = false;
      const tx = {
        async get(ref: any) {
          if (hasWritten) {
            throw new Error("Firestore transaction read after write violation!");
          }
          if (typeof ref?.path !== "string" && typeof ref?.get === "function") {
            return ref.get();
          }
          const val = store.get(ref.path);
          return {
            exists: val !== undefined,
            id: ref.id,
            data: () => (val !== undefined ? JSON.parse(JSON.stringify(val)) : undefined),
          };
        },
        set(ref: any, data: Record<string, any>, opts?: { merge?: boolean }) {
          hasWritten = true;
          pendingWrites.push(() => {
            if (opts?.merge && store.has(ref.path)) {
              store.set(ref.path, applyUpdate(store.get(ref.path)!, data));
            } else {
              store.set(ref.path, { ...data });
            }
          });
        },
        update(ref: any, data: Record<string, any>) {
          hasWritten = true;
          pendingWrites.push(() => {
            if (!store.has(ref.path)) {
              throw new Error(`Document ${ref.path} does not exist for tx.update`);
            }
            store.set(ref.path, applyUpdate(store.get(ref.path)!, data));
          });
        },
        delete(ref: any) {
          hasWritten = true;
          pendingWrites.push(() => {
            store.delete(ref.path);
          });
        },
      };
      const res = await fn(tx);
      for (const w of pendingWrites) w();
      return res;
    },
  };
  return db;
}

// 1. PvP 1-shot fix: maxHealth scaling + 14% strikeDamage cap + Constellation combat modifiers
{
  const hp = computePvpMaxHealth(5, 400, 35);
  // 140 + 5*15 + floor(400*0.25) + 35 = 140 + 75 + 100 + 35 = 350
  assert(hp === 350, `expected PvP maxHealth 350, got ${hp}`);

  const player = sanitizeBattlePlayerFromUser("u1", {
    username: "Tank",
    selectedClass: "Swordsman",
    basePower: 100,
    baseStrength: 10,
    baseDexterity: 10,
    baseIntelligence: 10,
    baseVitality: 10,
    avatarName: "a".repeat(100),
    progressions: { Swordsman: { level: 3 } },
    unlockedConstellationIds: ["swordsman_1", "swordsman_2"],
  });
  // swordsman_0 (+15 HP) + swordsman_2 (+35 HP, 0.08 DR) => bonusMaxHP = 50, DR = 0.08
  assert(player.damageReduction === 0.08, `expected player DR 0.08, got ${player.damageReduction}`);
  assert(player.avatarName.length === 64, `avatarName must truncate to 64 chars, got ${player.avatarName.length}`);
  assert(player.maxHealth > 250, `scaled HP must be > 250, got ${player.maxHealth}`);

  const pub = stripUserForPublic({ username: "X", avatarName: "b".repeat(120) }, "u1");
  assert(pub.avatarName.length === 64, "stripUserForPublic truncates avatarName to 64 chars");

  // Single strikeDamage capped at Math.max(12, Math.floor(targetMaxHealth * 0.14))
  const cappedStrike = strikeDamage(5000, true, 300);
  assert(cappedStrike === 42, `expected 14% of 300 = 42, got ${cappedStrike}`);
  const minCapStrike = strikeDamage(5000, true, 50);
  assert(minCapStrike === 12, `expected floor cap 12 for tiny target, got ${minCapStrike}`);

  // Crit 1.45x + damageBonus + defender damageReduction
  const nonCrit = computeModifiedStrikeDamage({
    basePower: 200,
    correctForm: true,
    targetMaxHealth: 400,
    damageBonus: 0.10,
    critChance: 0.20,
    damageReduction: 0.10,
    rng: () => 0.99,
  });
  const crit = computeModifiedStrikeDamage({
    basePower: 200,
    correctForm: true,
    targetMaxHealth: 400,
    damageBonus: 0.10,
    critChance: 0.20,
    damageReduction: 0.10,
    rng: () => 0.01,
  });
  assert(nonCrit.isCrit === false, "high rng does not crit");
  assert(crit.isCrit === true && crit.damage > nonCrit.damage, "low rng crits with 1.45x multiplier");
  const reduced = computeModifiedStrikeDamage({
    basePower: 200,
    correctForm: true,
    targetMaxHealth: 400,
    damageBonus: 0,
    critChance: 0,
    damageReduction: 0.25,
    rng: () => 0.5,
  });
  const unreduced = computeModifiedStrikeDamage({
    basePower: 200,
    correctForm: true,
    targetMaxHealth: 400,
    damageBonus: 0,
    critChance: 0,
    damageReduction: 0,
    rng: () => 0.5,
  });
  assert(reduced.damage < unreduced.damage, "defender damageReduction lowers damage taken");
}

// 2. Anti-win-trade early surrender detection (< 15s OR < 3 total strikes)
{
  const t0 = 1_700_000_000_000;
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 1, u2: 0 },
        localTeam: [{ id: "u1", reps: 1 }],
        opponentTeam: [{ id: "u2", reps: 0 }],
      },
      t0 + 5_000
    ) === true,
    "surrender < 15s with < 3 strikes is early win-trade"
  );
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 2, u2: 2 },
        localTeam: [{ id: "u1", reps: 2 }],
        opponentTeam: [{ id: "u2", reps: 2 }],
      },
      t0 + 5_000
    ) === true,
    "surrender < 15s is still early win-trade even with >= 3 strikes"
  );
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: {},
      },
      t0 + 20_000
    ) === true,
    "surrender with < 3 strikes is early win-trade even after >= 15s (blocks delayed settle bypass)"
  );
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 2, u2: 1 },
        localTeam: [{ id: "u1", reps: 2 }],
        opponentTeam: [{ id: "u2", reps: 1 }],
      },
      t0 + 20_000
    ) === false,
    "surrender >= 15s elapsed AND >= 3 total strikes is legitimate"
  );
}

// 3. Server-side bot auto-tick check
{
  assert(BOT_AUTO_TICK_INTERVAL_MS === 3500, "bot auto-tick interval is 3500ms");
  const t0 = 1_700_000_000_000;
  assert(
    shouldAutoTickBots(
      {
        localTeam: [{ id: "u1", health: 200 }],
        opponentTeam: [{ id: "bot_1", health: 200 }],
        lastBotTickAtMs: t0,
      },
      t0 + 3500
    ) === true,
    "auto-ticks bot after 3500ms"
  );
  assert(
    shouldAutoTickBots(
      {
        localTeam: [{ id: "u1", health: 200 }],
        opponentTeam: [{ id: "bot_1", health: 200 }],
        lastBotTickAtMs: t0,
      },
      t0 + 2000
    ) === false,
    "does not auto-tick before 3500ms"
  );
  assert(
    shouldAutoTickBots(
      {
        localTeam: [{ id: "u1", health: 200 }],
        opponentTeam: [{ id: "u2", health: 200 }],
        lastBotTickAtMs: t0,
      },
      t0 + 10_000
    ) === false,
    "does not auto-tick when no bots exist"
  );
}

// 4. Pre-stamp PvP matchmaking battle reuse guard & active class level
{
  assert(
    canReuseMatchmakingBattle(
      { createdByServer: false, status: "Searching...", localTeam: [{ id: "opp1" }] },
      "opp1"
    ) === true,
    "allows reusing owner's unstamped Searching... lobby battle"
  );
  assert(
    canReuseMatchmakingBattle(
      { createdByServer: true, status: "Searching...", localTeam: [{ id: "opp1" }] },
      "opp1"
    ) === false,
    "blocks reusing server-stamped battle"
  );
  assert(
    canReuseMatchmakingBattle(
      { createdByServer: false, status: "Active Combat", localTeam: [{ id: "opp1" }] },
      "opp1"
    ) === false,
    "blocks reusing non-Searching battle"
  );
  assert(
    canReuseMatchmakingBattle(
      { createdByServer: false, status: "Searching...", localTeam: [{ id: "victim" }] },
      "opp1"
    ) === false,
    "blocks hijacking another user's lobby battle"
  );
  assert(
    resolveActiveClassLevel({
      selectedClass: "Mage",
      currentLevel: 20,
      progressions: { Mage: { level: 3 }, Swordsman: { level: 20 } },
    }) === 3,
    "resolves active class level instead of max currentLevel"
  );
}

// 5. PvE session validation + energy regen + Timestamp fix
{
  assert(PVE_BATTLE_ENERGY === 10, "PvE battle costs 10 energy");
  assert(PVE_MIN_WIN_ELAPSED_MS === 8_000, "PvE win requires >= 8000ms elapsed");
  const nowMs = 1_750_000_000_000;
  const regened = applyPassiveEnergyRegen(
    { energy: 5, maxEnergy: 100, lastEnergyRegenAt: admin.firestore.Timestamp.fromMillis(nowMs - 30 * 60_000) },
    nowMs
  );
  assert(regened.energy === 11 && regened.points === 6, `expected regened energy 11, got ${regened.energy}`);

  const okSession = validatePvESessionForResolve({
    session: { uid: "u1", mode: "boss_raid", bossId: "goblin_brute", settled: false, createdAtMs: nowMs - 10_000 },
    uid: "u1",
    requestedBossId: "goblin_brute",
    won: true,
    nowMs,
  });
  assert(okSession.ok, "valid PvE win after 10s succeeds");

  const tooFast = validatePvESessionForResolve({
    session: { uid: "u1", mode: "boss_raid", bossId: "goblin_brute", settled: false, createdAtMs: nowMs - 2_000 },
    uid: "u1",
    requestedBossId: "goblin_brute",
    won: true,
    nowMs,
  });
  assert(!tooFast.ok && tooFast.reason === "too_fast", "rejects PvE win under 8s");

  const fastLoss = validatePvESessionForResolve({
    session: { uid: "u1", mode: "boss_raid", bossId: "goblin_brute", settled: false, createdAtMs: nowMs - 2_000 },
    uid: "u1",
    requestedBossId: "goblin_brute",
    won: false,
    nowMs,
  });
  assert(fastLoss.ok, "loss can settle immediately without 8s wait");

  const alreadySettled = validatePvESessionForResolve({
    session: { uid: "u1", mode: "boss_raid", bossId: "goblin_brute", settled: true, createdAtMs: nowMs - 20_000 },
    uid: "u1",
    requestedBossId: "goblin_brute",
    won: true,
    nowMs,
  });
  assert(!alreadySettled.ok && alreadySettled.reason === "already_settled", "rejects already-settled PvE session");

  const wrongOwner = validatePvESessionForResolve({
    session: { uid: "other", mode: "boss_raid", bossId: "goblin_brute", settled: false, createdAtMs: nowMs - 20_000 },
    uid: "u1",
    requestedBossId: "goblin_brute",
    won: true,
    nowMs,
  });
  assert(!wrongOwner.ok && wrongOwner.reason === "wrong_owner", "rejects another user's PvE session");

  const energyCheck = consumeOrDeductMatchEnergy(
    { energy: 50, maxEnergy: 100, lastEnergyRegenAt: nowMs - 1000 },
    10,
    nowMs
  );
  assert(
    energyCheck.ok
      && typeof energyCheck.updates.lastEnergyRegenAt?.toMillis === "function"
      && energyCheck.updates.lastEnergyRegenAt.toMillis() === nowMs,
    "consumeOrDeductMatchEnergy must write Firestore Timestamp, not raw number"
  );
}

// 6. Story mode daily cap (5/day) + story reps + tightened daily quest window + Clan War daily cap + budget persistence
{
  assert(MAX_DAILY_STORY_STAGES === 5, "max 5 story stages per day");
  assert(MAX_DAILY_CLAN_WAR_ATTACKS === 3, "max 3 clan war attacks per UTC day across all clans");

  const day = "2026-12-03";
  let budget: any = {
    day,
    workoutReps: 0,
    workoutXp: 0,
    workoutGold: 0,
    healthXp: 0,
    healthGold: 0,
    chestClaims: 0,
    lastClanDisbandAt: 1_700_000_000_000,
    clanWarAttacksDayKey: day,
    clanWarAttacksCount: 2,
  };
  // readRewardBudget preserves lastClanDisbandAt across UTC day rollover!
  const nextDayBudget = readRewardBudget(budget, "2026-12-04");
  assert(nextDayBudget.lastClanDisbandAt === 1_700_000_000_000, "lastClanDisbandAt survives UTC day rollover");
  assert((nextDayBudget.clanWarAttacksCount || 0) === 0, "clanWarAttacksCount resets on UTC day rollover");

  for (let s = 1; s <= 5; s++) {
    const res = activityRewardFromFacts({
      reason: "story",
      stage: s,
      currentStoryStage: s,
      reps: 15,
      todayKey: day,
      budget,
    });
    assert(res.ok && res.creditedReps === 15 && res.advanceStoryTo === s + 1, `story stage ${s} succeeds and credits reps`);
    if (res.ok) budget = res.budget;
  }
  const sixth = activityRewardFromFacts({
    reason: "story",
    stage: 6,
    currentStoryStage: 6,
    reps: 15,
    todayKey: day,
    budget,
  });
  assert(sixth && !sixth.ok && sixth.reason === "daily_cap", "6th story stage on same UTC day is blocked");
  assert(
    resolveActivityTargetClass("Mage", "story", "Archer") === "Archer",
    "story reason honors valid exerciseClass override"
  );
  assert(
    resolveActivityTargetClass("Mage", "story", "InvalidClass") === "Mage",
    "story reason ignores invalid exerciseClass override"
  );

  // Clan war daily cap across clans
  const cw3 = checkAndIncrementDailyClanWarAttacks(budget, day);
  assert(cw3.ok && cw3.count === 3, "3rd daily clan war attack succeeds");
  const cw4 = checkAndIncrementDailyClanWarAttacks(cw3.ok ? cw3.budget : budget, day);
  assert(!cw4.ok && cw4.reason === "daily_cap", "4th daily clan war attack blocked even in new clan");

  // Tightened daily quest rotation: today allowed; yesterday allowed ONLY < 30 min after midnight; tomorrow NEVER allowed
  // 2026-12-01 has q_earn_100g (not in 2026-12-02)
  // 2026-12-03 has q_dips_30 (not in 2026-12-02)
  assert(isDailyQuestInRotation("q_shop_1", "2026-12-02", 600) === true, "today's quest allowed");
  assert(isDailyQuestInRotation("q_earn_100g", "2026-12-02", 15) === true, "yesterday's quest allowed within 30m after UTC midnight");
  assert(isDailyQuestInRotation("q_earn_100g", "2026-12-02", 31) === false, "yesterday's quest rejected >= 30m after UTC midnight");
  assert(isDailyQuestInRotation("q_dips_30", "2026-12-02", 15) === false, "tomorrow's quest NEVER allowed");
}

// 7. World Boss dynamic HP + rotation + 65s grace window
{
  assert(WORLD_BOSS_ROTATION.includes("boss_abyssal"), "boss_abyssal included in rotation");
  assert(computeWorldBossMaxHP(0) === 75_000, "0 raiders -> 75,000 HP");
  assert(computeWorldBossMaxHP(5) === 75_000, "5 raiders -> 75,000 HP");
  assert(computeWorldBossMaxHP(10) === 150_000, "10 raiders -> 150,000 HP");
  assert(computeWorldBossMaxHP(1000) === 5_000_000, "1000 raiders capped at 5,000,000 HP");

  assert(WORLD_BOSS_GRACE_WINDOW_MS === 65_000, "grace window is 65s");
  const nowMs = 1_750_000_000_000;
  assert(
    isWithinWorldBossGraceWindow(
      { isActive: false, currentHealth: 0, defeatedAt: admin.firestore.Timestamp.fromMillis(nowMs - 30_000), rewardsSettled: false },
      nowMs
    ) === true,
    "30s after defeat is within 65s grace window"
  );
  assert(
    isWithinWorldBossGraceWindow(
      { isActive: false, currentHealth: 0, defeatedAt: admin.firestore.Timestamp.fromMillis(nowMs - 70_000), rewardsSettled: false },
      nowMs
    ) === false,
    "70s after defeat is outside 65s grace window"
  );
  assert(
    isWithinWorldBossGraceWindow(
      { isActive: false, currentHealth: 0, defeatedAt: admin.firestore.Timestamp.fromMillis(nowMs - 10_000), rewardsSettled: true },
      nowMs
    ) === false,
    "settled boss is outside grace window"
  );
}

// 8. Async handler transaction tests (Clan cooldown, zombie user doc fix, war_valor, bot auto-tick, moderation guards)
async function runAsyncHandlerTests() {
  assert(CLAN_DISBAND_COOLDOWN_MS === 24 * 60 * 60 * 1000, "clan disband cooldown is 24h");

  // 8a. Disband clan stamps lastClanDisbandAt, skips missing zombie member, and blocks immediate recreate
  const db1 = createMockDb({
    "users/leader1": {
      selectedClass: "Swordsman",
      username: "Boss",
      clanId: "clan_1",
      fitrpgRewardBudget: { day: "2026-12-03", workoutReps: 10 },
    },
    "clans/clan_1": {
      id: "clan_1",
      leaderId: "leader1",
      members: [
        { id: "leader1", role: "Leader" },
        { id: "deleted_ghost_user", role: "Member" },
      ],
      memberIds: ["leader1", "deleted_ghost_user"],
    },
  });
  await handleDisbandClan(db1, "leader1");
  assert(!db1.store.has("users/deleted_ghost_user"), "disbandClan must NEVER create zombie doc for missing user");
  assert(
    typeof db1.store.get("users/leader1")?.fitrpgRewardBudget?.lastClanDisbandAt === "number",
    "disbandClan stamps lastClanDisbandAt on leader"
  );
  let recreateBlocked = false;
  try {
    await handleCreateClan(db1, "leader1", { name: "LoopGuild", description: "", emblem: "shield.fill" });
  } catch (err: any) {
    recreateBlocked = err?.code === "failed-precondition";
  }
  assert(recreateBlocked, "createClan must reject within 24h after disbanding");

  // 8b. handleKickClanMember must NOT create zombie user doc for missing member
  const db2 = createMockDb({
    "clans/clan_2": {
      id: "clan_2",
      leaderId: "lead2",
      members: [
        { id: "lead2", role: "Leader" },
        { id: "ghost2", role: "Member" },
      ],
      memberIds: ["lead2", "ghost2"],
    },
  });
  await handleKickClanMember(db2, "lead2", "clan_2", "ghost2");
  assert(!db2.store.has("users/ghost2"), "kickClanMember must NEVER create zombie doc for missing user");

  // 8c. handleRecordBattleRep: war_valor (+15% WAR PWR) + Constellation crit/DR + server-side bot auto-tick
  const nowMs = Date.now();
  const db3 = createMockDb({
    "users/hero1": {
      selectedClass: "Archer",
      username: "Robin",
      clanId: "clan_war_1",
      basePower: 100,
      baseStrength: 10,
      baseDexterity: 10,
      baseIntelligence: 10,
      baseVitality: 10,
      progressions: { Archer: { level: 1 } },
      unlockedConstellationIds: ["archer_1"], // +4% damageBonus
    },
    "clans/clan_war_1": {
      id: "clan_war_1",
      level: 1,
      activeBuffs: { war_valor: nowMs + 3600_000 },
    },
    "battles/cwar_test": {
      id: "cwar_test",
      type: "Clan War Battle",
      status: "Active Combat",
      createdByServer: true,
      participantUids: ["hero1", "bot_guard"],
      localTeam: [{ id: "hero1", name: "Robin", health: 300, maxHealth: 300, reps: 0 }],
      opponentTeam: [{ id: "bot_guard", name: "Guard", health: 300, maxHealth: 300, reps: 0, isBot: true }],
      combatLog: [],
      strikeCounts: {},
      lastStrikeAt: {},
      lastBotTickAt: admin.firestore.Timestamp.fromMillis(nowMs - 5000),
    },
  });
  const strikeRes: any = await handleRecordBattleRep(db3, "hero1", "cwar_test", true);
  assert(strikeRes.applied === true && typeof strikeRes.isCrit === "boolean", "handleRecordBattleRep returns isCrit boolean");
  const updatedBattle = db3.store.get("battles/cwar_test");
  assert(
    updatedBattle.localTeam[0].health < 300,
    `server-side bot auto-tick should have damaged hero1 after 5s, HP=${updatedBattle.localTeam[0].health}`
  );

  // 8c-ii. war_valor (+15% WAR PWR) directly increases Clan War strike damage vs non-buffed clan
  const makeWarDb = (withWarValor: boolean) => createMockDb({
    "users/h_wv": {
      selectedClass: "Swordsman",
      username: "Paladin",
      clanId: "clan_wv",
      basePower: 100,
      baseStrength: 10,
      baseDexterity: 10,
      baseIntelligence: 10,
      baseVitality: 10,
      progressions: { Swordsman: { level: 1 } },
      unlockedConstellationIds: [], // 0% critChance so deterministic
    },
    "clans/clan_wv": {
      id: "clan_wv",
      level: 1,
      activeBuffs: withWarValor ? { war_valor: nowMs + 3600_000 } : {},
    },
    "battles/cwar_wv": {
      id: "cwar_wv",
      type: "Clan War Battle",
      status: "Active Combat",
      createdByServer: true,
      participantUids: ["h_wv", "bot_wv"],
      localTeam: [{ id: "h_wv", name: "Paladin", health: 1000, maxHealth: 1000, reps: 0 }],
      opponentTeam: [{ id: "bot_wv", name: "Guard", health: 1000, maxHealth: 1000, reps: 0, isBot: true }],
      combatLog: [],
      strikeCounts: {},
      lastStrikeAt: {},
      lastBotTickAt: admin.firestore.Timestamp.fromMillis(nowMs),
    },
  });
  const baseWarRes: any = await handleRecordBattleRep(makeWarDb(false), "h_wv", "cwar_wv", true);
  const buffedWarRes: any = await handleRecordBattleRep(makeWarDb(true), "h_wv", "cwar_wv", true);
  assert(
    buffedWarRes.applied && baseWarRes.applied && buffedWarRes.damage > baseWarRes.damage,
    `war_valor must increase Clan War strike damage (${buffedWarRes.damage} vs ${baseWarRes.damage})`
  );

  // 8d. Hidden user cannot rename via handleUpdateFitRPGUsername
  const db4 = createMockDb({
    "users/hidden1": {
      selectedClass: "Mage",
      username: "Held1234",
      fitrpgModerationStatus: "hidden",
    },
  });
  let hiddenRenameBlocked = false;
  try {
    await handleUpdateFitRPGUsername(db4, "hidden1", "NewCleanName");
  } catch (err: any) {
    hiddenRenameBlocked = err?.code === "permission-denied";
  }
  assert(hiddenRenameBlocked, "hidden user cannot rename around moderation");

  // 8e. Anonymous user CAN submit FitRPG report (Guideline 1.2) without triggering auto-hide griefing
  const db5 = createMockDb({
    "users/anon1": { selectedClass: "Archer", username: "AnonHero" },
    "users/anon2": { selectedClass: "Swordsman", username: "AnonTwo" },
    "users/anon3": { selectedClass: "Healer", username: "AnonThree" },
    "users/target1": { selectedClass: "Mage", username: "TargetHero" },
  });
  const anon1Res = await handleSubmitFitRPGReport(
    db5,
    "anon1",
    { targetUid: "target1", reason: "spam" },
    { isAnonymous: true }
  );
  assert(anon1Res.success && !anon1Res.alreadyReported, "anonymous user can submit report");
  const anonReportDoc = db5.store.get("fitrpg_reports/fitrpg_target1_anon1");
  assert(anonReportDoc?.reporterIsAnonymous === true && anonReportDoc?.handledByCallable === true, "anonymous report stored cleanly");

  const anon1Dup = await handleSubmitFitRPGReport(
    db5,
    "anon1",
    { targetUid: "target1", reason: "spam" },
    { isAnonymous: true }
  );
  assert(anon1Dup.alreadyReported === true, "duplicate anonymous report returns alreadyReported");

  await handleSubmitFitRPGReport(db5, "anon2", { targetUid: "target1", reason: "spam" }, { isAnonymous: true });
  await handleSubmitFitRPGReport(db5, "anon3", { targetUid: "target1", reason: "spam" }, { isAnonymous: true });
  const targetAfterAnon = db5.store.get("users/target1");
  assert(
    targetAfterAnon?.fitrpgModerationStatus !== "hidden" && (targetAfterAnon?.fitrpgReportCount || 0) === 0,
    "anonymous reports must not increment auto-hide threshold"
  );

  // 8f. Guest can cleanly leave a 3v3 team matchmaking lobby
  const db6 = createMockDb({
    "matchmaking/ticket1": {
      uid: "host1",
      status: "searchingTeammates",
      battleId: "battle1",
      pendingInvites: ["guest1", "guest2"],
      team: [
        { id: "host1", name: "Host" },
        { id: "guest1", name: "Guest" },
      ],
    },
    "battles/battle1": {
      status: "Searching...",
      createdByServer: false,
      participantUids: ["host1", "guest1"],
      localTeam: [
        { id: "host1", name: "Host" },
        { id: "guest1", name: "Guest" },
      ],
    },
  });
  const leaveRes = await handleLeaveTeamMatchmaking(db6, "guest1", "ticket1");
  assert(leaveRes.success && leaveRes.removed, "guest leaves team lobby via callable");
  const ticketAfterLeave = db6.store.get("matchmaking/ticket1");
  const battleAfterLeave = db6.store.get("battles/battle1");
  assert(
    Array.isArray(ticketAfterLeave?.team) && ticketAfterLeave.team.length === 1 && ticketAfterLeave.team[0].id === "host1",
    "guest removed from ticket.team"
  );
  assert(
    Array.isArray(battleAfterLeave?.localTeam) && battleAfterLeave.localTeam.length === 1 && !battleAfterLeave.participantUids.includes("guest1"),
    "guest removed from lobby battle localTeam and participantUids"
  );
  // Wave 2: submitFitRPGReport hourly rate limit (max 10 reports/hour across distinct targets)
  const rateLimitDocs: Record<string, Record<string, any>> = {
    "users/spammer": { selectedClass: "Archer", username: "Spammer" },
  };
  for (let i = 1; i <= 11; i++) {
    rateLimitDocs[`users/victim${i}`] = { selectedClass: "Mage", username: `Victim${i}` };
  }
  const db7 = createMockDb(rateLimitDocs);
  for (let i = 1; i <= 10; i++) {
    const r = await handleSubmitFitRPGReport(db7, "spammer", { targetType: "player", targetId: `victim${i}`, reason: "spam" });
    assert(r.success && !r.alreadyReported, `report #${i} should succeed`);
  }
  let rateLimited = false;
  try {
    await handleSubmitFitRPGReport(db7, "spammer", { targetType: "player", targetId: "victim11", reason: "spam" });
  } catch (err: any) {
    rateLimited = err?.code === "resource-exhausted";
  }
  assert(rateLimited, "11th distinct report within 1 hour must throw resource-exhausted");
}

// 9. Config guards: deploy script includes startPvEBattle & leaveTeamMatchmaking & firestore.indexes.json keeps all sibling + FitRPG indexes
{
  const deployScript = fs.readFileSync(path.resolve(__dirname, "../../scripts/deploy-fitrpg-safe.sh"), "utf8");
  assert(deployScript.includes('"startPvEBattle"'), "deploy-fitrpg-safe.sh must include startPvEBattle");
  assert(deployScript.includes('"leaveTeamMatchmaking"'), "deploy-fitrpg-safe.sh must include leaveTeamMatchmaking");

  const indexesJson = JSON.parse(fs.readFileSync(path.resolve(__dirname, "../../firestore.indexes.json"), "utf8"));
  const indexes: any[] = indexesJson.indexes || [];
  assert(indexes.length >= 13, `expected >= 13 indexes (12 existing + attackers index), got ${indexes.length}`);
  assert(indexes.some((i) => i.collectionGroup === "autora_listings"), "autora_listings index preserved");
  assert(indexes.some((i) => i.collectionGroup === "autora_messages"), "autora_messages index preserved");
  assert(
    indexes.some(
      (i) =>
        i.collectionGroup === "attackers"
        && i.fields?.length === 2
        && i.fields[0].fieldPath === "bossStartedAtMs"
        && i.fields[1].fieldPath === "damage"
        && i.fields[1].order === "DESCENDING"
    ),
    "attackers(bossStartedAtMs ASC, damage DESC) index present"
  );
  assert(
    indexes.some(
      (i) =>
        i.collectionGroup === "users"
        && i.fields?.length === 2
        && i.fields[0].fieldPath === "selectedClass"
        && i.fields[1].fieldPath === "currentLevel"
        && i.fields[1].order === "DESCENDING"
    ),
    "users(selectedClass ASC, currentLevel DESC) index present"
  );
}

runAsyncHandlerTests()
  .then(() => {
    console.log("wave1Fixes.test.ts: OK");
  })
  .catch((err) => {
    console.error(err);
    process.exit(1);
  });
