import {
  allocateStatPointUpdate,
  applyXpToProgression,
  canResolvePvEWithCooldown,
  capTopAttackersMap,
  clampPvERewards,
  computeClanBuffActivation,
  computeClanBuffMultipliers,
  computeClanTreasuryDeposit,
  computeDailyQuestClaim,
  computeEffectiveCombatPower,
  computePassiveRegen,
  computeTrainEnergyGrant,
  computeWorkoutStreakUpdate,
  consumeEnergyChargeForRefund,
  consumeOrDeductMatchEnergy,
  isInvalidFcmTokenError,
  isItemAllowedForClass,
  isItemCompatibleWithSlot,
  PVE_RESOLVE_COOLDOWN_MS,
  pvpOutcomeForPlayer,
  registerEnergySpend,
  rewardsForPvpOutcome,
  rollClanWarWin,
  statFieldKeyForClass,
  TRAIN_ENERGY_DAILY_CAP,
  TRAIN_ENERGY_PER_SESSION,
  utcDayKey,
} from "./economyHelpers";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

assert(pvpOutcomeForPlayer("u1", "u1") === "win", "win");
assert(pvpOutcomeForPlayer("u2", "u1") === "loss", "loss");
assert(pvpOutcomeForPlayer("draw", "u1") === "draw", "draw");
assert(
  pvpOutcomeForPlayer("u1", "u1b", ["u1", "u1b"], ["u2", "u2b"]) === "win",
  "3v3 teammate win"
);
assert(
  pvpOutcomeForPlayer("u1", "u2b", ["u1", "u1b"], ["u2", "u2b"]) === "loss",
  "3v3 opposing team loss"
);
assert(rewardsForPvpOutcome("win").gold === 60, "win gold");

const capped = clampPvERewards(9999, -5);
assert(capped.xp === 500 && capped.gold === 0, "pve clamp");

assert(rollClanWarWin(100, () => 0) === true, "rng 0 wins");
assert(rollClanWarWin(100, () => 0.99) === false, "rng high loses");

const { updates } = applyXpToProgression(
  { Archer: { level: 1, xp: 140, totalReps: 0, storyStage: 1 } },
  "Archer",
  20,
  { statPoints: 0, maxEnergy: 100, basePower: 100 }
);
assert(updates.progressions.Archer.level === 2, "level up");
assert(updates.statPoints === 3, "stat points");
assert(updates.maxEnergy === 105 && updates.energy === 105, "level-up refills energy to new max");

const t0 = 1_000_000;
let charges = registerEnergySpend({}, "c1", 10, t0);
assert(charges.c1.amount === 10, "spend registered");
const refundOk = consumeEnergyChargeForRefund(charges, "c1", 10, t0 + 1000);
assert(refundOk.ok === true && refundOk.ok && refundOk.refundAmount === 10, "refund ok");
assert(!refundOk.ok || Object.keys(refundOk.remaining).length === 0, "charge cleared");
const refundDup = consumeEnergyChargeForRefund({}, "c1", 10, t0 + 1000);
assert(refundDup.ok === false, "no double refund");
charges = registerEnergySpend({}, "c2", 10, t0);
const expired = consumeEnergyChargeForRefund(charges, "c2", 10, t0 + 16 * 60 * 1000);
assert(expired.ok === false, "expired charge");

assert(TRAIN_ENERGY_PER_SESSION === 5, "train session grant");
assert(TRAIN_ENERGY_DAILY_CAP === 40, "train daily cap");
assert(utcDayKey(Date.UTC(2026, 6, 29)).startsWith("2026-07-29"), "utc day key");

const trainFresh = computeTrainEnergyGrant({
  awardedToday: 0,
  dayKey: "",
  todayKey: "2026-07-29",
});
assert(trainFresh.awarded === 5 && trainFresh.nextAwardedToday === 5, "train fresh +5");

const trainNearCap = computeTrainEnergyGrant({
  awardedToday: 38,
  dayKey: "2026-07-29",
  todayKey: "2026-07-29",
});
assert(trainNearCap.awarded === 2 && trainNearCap.nextAwardedToday === 40, "train near daily cap");

const trainCapped = computeTrainEnergyGrant({
  awardedToday: 40,
  dayKey: "2026-07-29",
  todayKey: "2026-07-29",
});
assert(trainCapped.awarded === 0, "train daily exhausted");

const trainRollover = computeTrainEnergyGrant({
  awardedToday: 40,
  dayKey: "2026-07-28",
  todayKey: "2026-07-29",
});
assert(trainRollover.awarded === 5 && trainRollover.dayRollover === true, "train day rollover");

const trainOverRequest = computeTrainEnergyGrant({
  requested: 99,
  awardedToday: 0,
  dayKey: "2026-07-29",
  todayKey: "2026-07-29",
});
assert(trainOverRequest.awarded === 5, "train clamps requested to per-session");

const regenT0 = 1_000_000;
const regenNone = computePassiveRegen({
  energy: 50,
  maxEnergy: 100,
  lastRegenAtMs: regenT0,
  nowMs: regenT0 + 4 * 60 * 1000,
});
assert(regenNone.points === 0 && regenNone.energy === 50, "regen <5min grants 0");

const regenOne = computePassiveRegen({
  energy: 50,
  maxEnergy: 100,
  lastRegenAtMs: regenT0,
  nowMs: regenT0 + 5 * 60 * 1000,
});
assert(regenOne.points === 1 && regenOne.energy === 51, "regen +1 / 5min");
assert(regenOne.nextRegenAtMs === regenT0 + 5 * 60 * 1000, "regen remainder anchor");

const regenCap = computePassiveRegen({
  energy: 98,
  maxEnergy: 100,
  lastRegenAtMs: regenT0,
  nowMs: regenT0 + 30 * 60 * 1000,
});
assert(regenCap.points === 6 && regenCap.energy === 100, "regen clamps to maxEnergy");

// Stat allocation (Constellation Skill Tree)
const statOk = allocateStatPointUpdate("STR", { statPoints: 3, baseStrength: 10 });
assert(statOk.ok && statOk.updates.statPoints === 2 && statOk.updates.baseStrength === 11, "allocate STR");
const statEmpty = allocateStatPointUpdate("DEX", { statPoints: 0, baseDexterity: 10 });
assert(!statEmpty.ok && statEmpty.reason === "no_points", "reject 0 SP");
const statBad = allocateStatPointUpdate("LUCK", { statPoints: 2 });
assert(!statBad.ok && statBad.reason === "invalid_stat", "reject unknown stat");

// Daily quest idempotent claims
const q1 = computeDailyQuestClaim({ claimedDailyQuests: {}, dayKey: "2026-11-22", questId: "q_squat_15" });
assert(q1.ok && q1.nextClaimed["2026-11-22"]?.includes("q_squat_15"), "claim fresh daily quest");
const qDup = computeDailyQuestClaim({ claimedDailyQuests: q1.ok ? q1.nextClaimed : {}, dayKey: "2026-11-22", questId: "q_squat_15" });
assert(!qDup.ok && qDup.reason === "already_claimed", "reject duplicate claim same day");
const qNextDay = computeDailyQuestClaim({ claimedDailyQuests: q1.ok ? q1.nextClaimed : {}, dayKey: "2026-11-23", questId: "q_squat_15" });
assert(qNextDay.ok && !qNextDay.nextClaimed["2026-11-22"], "prune old days and allow next day claim");
const qBonusEarly = computeDailyQuestClaim({
  claimedDailyQuests: { "2026-11-22": ["q_squat_15", "q_push_10", "q_shop_1"] },
  dayKey: "2026-11-22",
  questId: "daily_bonus_chest",
});
assert(!qBonusEarly.ok && qBonusEarly.reason === "quests_incomplete", "bonus chest requires 4 claimed quests");
const qFifthRegular = computeDailyQuestClaim({
  claimedDailyQuests: { "2026-11-22": ["q_squat_15", "q_push_10", "q_shop_1", "q_pvp_1"] },
  dayKey: "2026-11-22",
  questId: "q_dips_8",
});
assert(!qFifthRegular.ok && qFifthRegular.reason === "daily_limit", "max 4 regular daily quests per UTC day");
const qBonusOk = computeDailyQuestClaim({
  claimedDailyQuests: { "2026-11-22": ["q_squat_15", "q_push_10", "q_shop_1", "q_pvp_1"] },
  dayKey: "2026-11-22",
  questId: "daily_bonus_chest",
});
assert(qBonusOk.ok && qBonusOk.nextClaimed["2026-11-22"]?.includes("daily_bonus_chest"), "bonus chest allowed after 4 quests");

// Slot compatibility
assert(isItemCompatibleWithSlot("w_arch_1", "weapon", {}), "starter weapon fits weapon");
assert(!isItemCompatibleWithSlot("w_arch_1", "armor", {}), "starter weapon rejected in armor");
assert(isItemCompatibleWithSlot("a_mage_1", "armor", {}), "starter armor fits armor");
assert(!isItemCompatibleWithSlot("a_mage_1", "ring", {}), "starter armor rejected in ring");
assert(isItemCompatibleWithSlot("item_ring_1", "ring", { item_ring_1: "ring" }), "shop ring fits ring");
assert(!isItemCompatibleWithSlot("item_ring_1", "weapon", { item_ring_1: "ring" }), "shop ring rejected in weapon");

// Clan treasury deposit
const depOk = computeClanTreasuryDeposit({ userGold: 300, treasuryGold: 1000, amount: 100 });
assert(depOk.ok && depOk.nextUserGold === 200 && depOk.nextTreasuryGold === 1100, "treasury deposit");
const depLow = computeClanTreasuryDeposit({ userGold: 50, treasuryGold: 1000, amount: 100 });
assert(!depLow.ok && depLow.reason === "insufficient_gold", "reject deposit > gold");

// Clan buffs activation + multipliers
const nowMs = 1_700_000_000_000;
const buffDenied = computeClanBuffActivation({
  buffId: "xp_surge",
  role: "Member",
  treasuryGold: 2000,
  activeBuffs: {},
  nowMs,
});
assert(!buffDenied.ok && buffDenied.reason === "forbidden", "member cannot activate buff");
const buffOk = computeClanBuffActivation({
  buffId: "xp_surge",
  role: "Leader",
  treasuryGold: 2000,
  activeBuffs: {},
  nowMs,
});
assert(buffOk.ok && buffOk.nextTreasuryGold === 1500 && buffOk.nextActiveBuffs.xp_surge > nowMs, "leader activates xp_surge");
const multActive = computeClanBuffMultipliers(buffOk.ok ? buffOk.nextActiveBuffs : {}, nowMs + 1000);
assert(multActive.xpMultiplier === 1.2 && multActive.goldMultiplier === 1.0, "xp_surge active multiplier");
const multExpired = computeClanBuffMultipliers(buffOk.ok ? buffOk.nextActiveBuffs : {}, nowMs + 25 * 3600 * 1000);
assert(multExpired.xpMultiplier === 1.0, "expired buff returns 1.0");

// P0: currentLevel preserves max level across all classes (never drops when alt class levels up)
const altLvl = applyXpToProgression(
  {
    Swordsman: { level: 5, xp: 0, totalReps: 100, storyStage: 1 },
    Archer: { level: 1, xp: 140, totalReps: 0, storyStage: 1 },
  },
  "Archer",
  20,
  { statPoints: 0, maxEnergy: 120, basePower: 160 }
);
assert(altLvl.updates.progressions.Archer.level === 2, "alt class leveled to 2");
assert(altLvl.updates.currentLevel === 5, "currentLevel stays max level across classes (5)");

// P0: huge XP cannot cause unbounded level-up loop
const hugeXp = applyXpToProgression(
  { Archer: { level: 1, xp: 0, totalReps: 0, storyStage: 1 } },
  "Archer",
  1e12,
  { statPoints: 0, maxEnergy: 100, basePower: 100 }
);
assert(hugeXp.updates.progressions.Archer.level <= 51, "level gain capped per single call");

// P0: prototype keys ("toString", "constructor") rejected safely
assert(!allocateStatPointUpdate("toString", { statPoints: 5 }).ok, "reject prototype stat key");
assert(!isItemCompatibleWithSlot("toString", "weapon", {}), "reject prototype item slot key");
assert(
  !computeClanBuffActivation({
    buffId: "toString",
    role: "Leader",
    treasuryGold: 5000,
    activeBuffs: {},
    nowMs,
  }).ok,
  "reject prototype buff key"
);

// P1: server-side effective combat power includes gear & stats
const baseOnly = computeEffectiveCombatPower({
  basePower: 100,
  baseStrength: 10,
  baseDexterity: 10,
  baseIntelligence: 10,
  baseVitality: 10,
});
const geared = computeEffectiveCombatPower({
  basePower: 100,
  baseStrength: 15,
  baseDexterity: 10,
  baseIntelligence: 10,
  baseVitality: 12,
  equippedWeaponId: "wpn_leg_3",
  equippedArmorId: "arm_leg_3",
  equippedRingId: "rng_leg_1",
  equippedAmuletId: "amu_leg_1",
});
assert(geared > baseOnly + 200, "equipped gear and stat points must increase server combatPower");

// P1: classRestriction validation
assert(isItemAllowedForClass("wpn_rar_2", "Mage"), "Mage weapon allowed for Mage");
assert(!isItemAllowedForClass("wpn_rar_2", "Swordsman"), "Mage weapon rejected for Swordsman");
assert(isItemAllowedForClass("rng_com_1", "Swordsman"), "Universal ring allowed for Swordsman");
assert(!isItemAllowedForClass("w_arch_1", "Healer"), "Archer starter rejected for Healer");

// P1: server-side workout streaks (UTC days)
const day1 = Date.UTC(2026, 11, 1, 10, 0, 0);
const day1Later = Date.UTC(2026, 11, 1, 20, 0, 0);
const day2 = Date.UTC(2026, 11, 2, 9, 0, 0);
const day5 = Date.UTC(2026, 11, 5, 9, 0, 0);
const s1 = computeWorkoutStreakUpdate({}, day1);
assert(s1.currentStreak === 1 && s1.bestStreak === 1, "first workout sets streak to 1");
const sSame = computeWorkoutStreakUpdate({ currentStreak: 1, bestStreak: 1, lastWorkoutDateMs: day1 }, day1Later);
assert(sSame.currentStreak === 1 && sSame.bestStreak === 1, "same UTC day keeps streak unchanged");
const sNext = computeWorkoutStreakUpdate({ currentStreak: 1, bestStreak: 1, lastWorkoutDateMs: day1 }, day2);
assert(sNext.currentStreak === 2 && sNext.bestStreak === 2, "consecutive UTC day increments streak");
const sBreak = computeWorkoutStreakUpdate({ currentStreak: 2, bestStreak: 2, lastWorkoutDateMs: day2 }, day5);
assert(sBreak.currentStreak === 1 && sBreak.bestStreak === 2, "missed day resets streak and keeps bestStreak");

// P2: capTopAttackersMap prevents 1 MiB World Boss doc overflow
{
  const many: Record<string, number> = {};
  for (let i = 1; i <= 75; i++) many[`u_${i}`] = i * 10;
  const capped = capTopAttackersMap(many, 50);
  const keys = Object.keys(capped);
  assert(keys.length === 50, "caps topAttackers to 50 entries");
  assert(capped["u_75"] === 750 && capped["u_26"] === 260, "keeps top 50 highest damage attackers");
  assert(!("u_1" in capped) && !("u_25" in capped), "evicts lowest damage attackers beyond cap");
}

// P1: consumeOrDeductMatchEnergy consumes pending charge OR deducts with passive regen + lastEnergyRegenAt reset
{
  const tNow = 1_750_000_000_000;
  const fromPending = consumeOrDeductMatchEnergy(
    {
      energy: 90,
      maxEnergy: 100,
      pendingEnergyCharges: { c1: { amount: 10, at: tNow - 10_000 } },
    },
    10,
    tNow
  );
  assert(
    fromPending.ok && fromPending.consumedChargeId === "c1" && !("c1" in fromPending.updates.pendingEnergyCharges),
    "consumes matching pendingEnergyCharge without double-charging"
  );

  const fromDirect = consumeOrDeductMatchEnergy(
    {
      energy: 100,
      maxEnergy: 100,
      lastEnergyRegenAt: tNow - 3_600_000, // 1 hr stale timestamp
    },
    10,
    tNow
  );
  assert(
    fromDirect.ok
      && fromDirect.updates.energy === 90
      && typeof fromDirect.updates.lastEnergyRegenAt?.toMillis === "function"
      && fromDirect.updates.lastEnergyRegenAt.toMillis() === tNow,
    "direct deduction resets lastEnergyRegenAt (Firestore Timestamp) so next regen cannot refund 10 energy for free"
  );

  const fromLow = consumeOrDeductMatchEnergy({ energy: 5, maxEnergy: 100, lastEnergyRegenAt: tNow }, 10, tNow);
  assert(!fromLow.ok, "rejects match when regened energy < cost");
}

// Phase 0 P0-1: Prototype keys ("toString", "constructor", "__proto__") must NEVER cause NaN energy refunds
{
  const tNow = 1_750_000_000_000;
  for (const protoKey of ["toString", "constructor", "__proto__", "valueOf", "hasOwnProperty"]) {
    const res = consumeEnergyChargeForRefund({}, protoKey, 10, tNow);
    assert(!res.ok, `consumeEnergyChargeForRefund must reject prototype key ${protoKey}`);
    const reg = registerEnergySpend({}, protoKey, 10, tNow);
    assert(
      !Object.prototype.hasOwnProperty.call(reg, protoKey),
      `registerEnergySpend must ignore prototype key ${protoKey}`
    );
  }
}

// Phase 0 P0-2: computeEffectiveCombatPower must ignore class-incompatible equipped weapon/armor
{
  const mageBase = computeEffectiveCombatPower({
    selectedClass: "Mage",
    basePower: 100,
    baseStrength: 10,
    baseDexterity: 10,
    baseIntelligence: 10,
    baseVitality: 10,
  });
  const mageWithSwordsmanWeapon = computeEffectiveCombatPower({
    selectedClass: "Mage",
    basePower: 100,
    baseStrength: 10,
    baseDexterity: 10,
    baseIntelligence: 10,
    baseVitality: 10,
    equippedWeaponId: "wpn_myt_1", // Swordsman-only mythical weapon
    equippedArmorId: "arm_myt_2",  // Swordsman-only mythical armor
  });
  assert(
    mageWithSwordsmanWeapon === mageBase,
    `Mage wearing Swordsman gear must not get Swordsman gear power (${mageWithSwordsmanWeapon} vs ${mageBase})`
  );
}

// Sprint 1: computeEffectiveCombatPower matches Swift Character.combatPower formula 1:1
{
  const lv10Swordsman = computeEffectiveCombatPower({
    selectedClass: "Swordsman",
    currentLevel: 10,
    basePower: 235,
    baseStrength: 25,
    baseDexterity: 10,
    baseIntelligence: 10,
    baseVitality: 15,
    equippedWeaponId: "w_swor_1", // +22
    equippedArmorId: "a_swor_1",  // +15
  });
  // (235 + 150 + (25*2 + 15 + (10+10)/2) + 37) * (1 + 9*0.1) = 497 * 1.9 = 944.3 -> 944
  assert(lv10Swordsman === 944, `expected Lv10 Swordsman CP 944, got ${lv10Swordsman}`);

  const lv10Healer = computeEffectiveCombatPower({
    selectedClass: "Healer",
    currentLevel: 10,
    basePower: 235,
    baseStrength: 10,
    baseDexterity: 10,
    baseIntelligence: 15,
    baseVitality: 25,
    equippedWeaponId: "w_heal_1", // +12
    equippedArmorId: "a_heal_1",  // +12
  });
  // (235 + 100 + (25*2 + 15 + (10+10)/2) + 24) * 1.9 = 434 * 1.9 = 824.6 -> 824
  assert(lv10Healer === 824, `expected Lv10 Healer CP 824, got ${lv10Healer}`);

  const lv1Archer = computeEffectiveCombatPower({
    selectedClass: "Archer",
    currentLevel: 1,
    basePower: 100,
    baseStrength: 10,
    baseDexterity: 10,
    baseIntelligence: 10,
    baseVitality: 10,
  });
  // (100 + 120 + (20 + 10 + 10) + 0) * 1.0 = 260
  assert(lv1Archer === 260, `expected Lv1 Archer CP 260, got ${lv1Archer}`);
}

// Sprint 2: PvE resolve cooldown & stale FCM token detection
{
  const now = 1_700_000_000_000;
  assert(PVE_RESOLVE_COOLDOWN_MS === 20_000, "20s PvE resolve cooldown");
  assert(canResolvePvEWithCooldown(null, now) === true, "first PvE resolve allowed");
  assert(canResolvePvEWithCooldown(0, now) === true, "zero timestamp allowed");
  assert(canResolvePvEWithCooldown(now - 5_000, now) === false, "blocked within 20s cooldown");
  assert(canResolvePvEWithCooldown(now - 19_999, now) === false, "blocked at 19.999s");
  assert(canResolvePvEWithCooldown(now - 20_000, now) === true, "allowed at exact 20s");
  assert(canResolvePvEWithCooldown(now + 10_000, now) === false, "future timestamp blocked");

  assert(isInvalidFcmTokenError({ code: "messaging/registration-token-not-registered" }) === true, "unregistered token");
  assert(isInvalidFcmTokenError({ errorInfo: { code: "messaging/invalid-registration-token" } }) === true, "invalid token");
  assert(isInvalidFcmTokenError({ code: "messaging/internal-error" }) === false, "transient error does not prune token");
  assert(isInvalidFcmTokenError(null) === false, "null error safe");
}

// P1-3: Server-authoritative stats.total* field key mapping by FitRPG class
{
  assert(statFieldKeyForClass("Archer") === "stats.totalSquats", "Archer maps to stats.totalSquats");
  assert(statFieldKeyForClass("Mage") === "stats.totalPushups", "Mage maps to stats.totalPushups");
  assert(statFieldKeyForClass("Swordsman") === "stats.totalPullups", "Swordsman maps to stats.totalPullups");
  assert(statFieldKeyForClass("Healer") === "stats.totalDips", "Healer maps to stats.totalDips");
  assert(statFieldKeyForClass("Rogue") === null, "unknown class returns null");
  assert(statFieldKeyForClass(undefined) === null, "undefined class returns null");
}

console.log("economyHelpers.test.ts: OK");
