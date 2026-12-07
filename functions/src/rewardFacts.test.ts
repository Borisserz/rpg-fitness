import { PVE_GOLD_CAP, PVE_XP_CAP } from "./economyHelpers";
import {
  activityRewardFromFacts,
  canClaimWorldBossGraceAttack,
  claimClanBossChest,
  computeWorldBossMaxHealth,
  dailyQuestIdsForUtcDay,
  isDailyQuestInRotation,
  pveBossReward,
  readClanBossClaimedCycles,
  resolveActivityTargetClass,
  worldBossDamageFromReps,
} from "./rewardFacts";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

const day = "2026-11-30";

const workout = activityRewardFromFacts({
  reason: "workout",
  reps: 10,
  clientXp: 9999,
  clientGold: 9999,
  todayKey: day,
});
assert(workout.ok === true && workout.xp === 70 && workout.gold === 18, "workout pays from reps, ignores client sums");

const split = activityRewardFromFacts({
  reason: "workout",
  reps: 10,
  todayKey: day,
  budget: workout.ok ? workout.budget : undefined,
});
assert(split.ok === true && split.xp === 70, "second session same day still pays until the daily cap");

const overCap = activityRewardFromFacts({
  reason: "workout",
  reps: 50,
  todayKey: day,
  budget: { day, workoutReps: 0, workoutXp: 200, workoutGold: 80, healthXp: 0, healthGold: 0, chestClaims: 0 },
});
assert(overCap.ok === false && overCap.reason === "daily_cap", "workout cannot exceed the daily activity cap");

const raw = activityRewardFromFacts({
  reason: "activity",
  clientXp: 200,
  clientGold: 80,
  todayKey: day,
});
assert(raw.ok === false && raw.reason === "untrusted", "bare xp/gold is not a reward fact");

const quest = activityRewardFromFacts({
  reason: "quest",
  questId: "q_shop_1",
  clientXp: 200,
  clientGold: 80,
  todayKey: "2026-12-02",
});
assert(quest.ok === true && quest.xp === 40 && quest.gold === 10, "quest table, not client amounts");

const bigQuest = activityRewardFromFacts({
  reason: "daily_quest",
  questId: "q_dungeon_3",
  todayKey: "2026-12-02",
});
assert(bigQuest.ok === true && bigQuest.xp === 280 && bigQuest.gold === 80, "verified daily quests pay full table XP without silent 200 XP clip");

const unknownQuest = activityRewardFromFacts({
  reason: "quest",
  questId: "q_free_money",
  clientXp: 200,
  todayKey: day,
});
assert(unknownQuest.ok === false && unknownQuest.reason === "unknown_quest", "unknown quest pays nothing");

const story = activityRewardFromFacts({
  reason: "story",
  stage: 2,
  currentStoryStage: 2,
  clientXp: 9999,
  todayKey: day,
});
assert(story.ok === true && story.xp === 100 && story.gold === 20 && story.advanceStoryTo === 3, "story pays stage * 50 / * 10");

const skip = activityRewardFromFacts({
  reason: "story",
  stage: 8,
  currentStoryStage: 1,
  todayKey: day,
});
assert(skip.ok === false && skip.reason === "wrong_stage", "story cannot skip ahead");

const health = activityRewardFromFacts({
  reason: "health_sync",
  steps: 1000,
  calories: 0,
  minutes: 2,
  clientXp: 9999,
  clientGold: 9999,
  todayKey: day,
});
assert(health.ok === true && health.xp === 120 && health.gold === 2, "health pays from steps, calories, minutes");

const healthAgain = activityRewardFromFacts({
  reason: "health",
  steps: 50000,
  calories: 5000,
  minutes: 400,
  todayKey: day,
  budget: health.ok ? health.budget : undefined,
});
assert(healthAgain.ok === true && healthAgain.xp === 80 && healthAgain.gold === 78, "health stops at the daily activity cap");

const goblin = pveBossReward("boss_goblin", true);
assert(goblin.ok === true && goblin.xp === 300 && goblin.gold === 50 && goblin.lootChance === 0.3, "goblin table");
const dragon = pveBossReward("boss_dragon", true);
assert(
  dragon.ok === true && dragon.xp === PVE_XP_CAP && dragon.gold === PVE_GOLD_CAP && dragon.lootChance === 0.35,
  "dragon is clamped to the pve cap"
);
const lost = pveBossReward("boss_dragon", false);
assert(lost.ok === true && lost.xp === 0 && lost.gold === 0 && lost.lootChance === 0, "loss pays nothing");
const forged = pveBossReward("boss_free", true);
assert(forged.ok === false, "unknown boss is rejected");

for (const raidBossId of [
  "ancient_dragon",
  "ice_colossus",
  "shadow_reaper",
  "gorgon_behemoth",
  "dark_lord",
  "volcanic_peak",
  "goblin_brute",
]) {
  const rb = pveBossReward(raidBossId, true);
  assert(rb.ok === true && rb.xp > 0 && rb.gold > 0, `raid boss ${raidBossId} resolves`);
}

const bonusChest = activityRewardFromFacts({
  reason: "daily_quest",
  questId: "daily_bonus_chest",
  todayKey: day,
});
assert(bonusChest.ok === true && bonusChest.xp === 250 && bonusChest.gold === 100, "daily bonus chest pays 250 XP / 100 Gold");

const strike = worldBossDamageFromReps(100, 10000, true);
assert(strike === 1200, "world boss damage is reps times stored power, capped at 80 reps");
assert(worldBossDamageFromReps(10000, 1, true) === 250, "one strike cannot exceed the strike cap");
assert(worldBossDamageFromReps(100, 0, true) === 0, "zero reps deal no damage");

const chest = claimClanBossChest({
  totalReps: 500,
  claimedCycles: 0,
  claimsToday: 0,
  claimDay: "",
  todayKey: day,
  isMember: true,
  memberRepsContributed: 15,
});
assert(chest.ok === true && chest.xp === 500 && chest.gold === 150 && chest.xp <= PVE_XP_CAP && chest.gold <= PVE_GOLD_CAP, "chest uses the pve ceiling");
const freeloader = claimClanBossChest({
  totalReps: 500,
  claimedCycles: 0,
  claimsToday: 0,
  claimDay: "",
  todayKey: day,
  isMember: true,
  memberRepsContributed: 0,
});
assert(freeloader.ok === false && freeloader.reason === "insufficient_contribution", "clan hoppers with 0 reps cannot farm clan boss chests");
const again = claimClanBossChest({
  totalReps: 500,
  claimedCycles: chest.ok ? chest.claimedCycles : 0,
  claimsToday: 0,
  claimDay: day,
  todayKey: day,
  isMember: true,
  memberRepsContributed: 15,
});
assert(again.ok === false && again.reason === "nothing_to_claim", "a cycle is claimed once");
const outsider = claimClanBossChest({
  totalReps: 5000,
  claimedCycles: 0,
  claimsToday: 0,
  claimDay: "",
  todayKey: day,
  isMember: false,
  memberRepsContributed: 100,
});
assert(outsider.ok === false && outsider.reason === "not_member", "only members claim the chest");

// P0: prototype keys ("toString", "constructor") rejected safely
const protoQuest = activityRewardFromFacts({
  reason: "quest",
  questId: "toString",
  todayKey: day,
});
assert(protoQuest.ok === false && protoQuest.reason === "unknown_quest", "prototype questId rejected");
const protoBoss = pveBossReward("toString", true);
assert(protoBoss.ok === false && protoBoss.reason === "unknown_boss", "prototype bossId rejected");

// P1: clan boss claimed cycles are scoped per clanId inside fitrpgRewardBudget
assert(
  readClanBossClaimedCycles({ clanBossClaimedByClan: { clan_a: 3 } }, "clan_b", 3) === 0,
  "switching to a different clan starts claimed cycles at 0 instead of inheriting old clan count"
);
assert(
  readClanBossClaimedCycles({ clanBossClaimedByClan: { clan_a: 3 } }, "clan_a", 1) === 3,
  "reads per-clan claimed cycles when recorded"
);
assert(
  readClanBossClaimedCycles({}, "clan_legacy", 2) === 2,
  "falls back to legacy claimedClanBossCycles only when per-clan map is empty"
);

// P2-4: Daily quest rotation mirrors Swift DailyQuestEngine.dailyQuests(for:)
const rotQuests = dailyQuestIdsForUtcDay("2026-11-30");
assert(rotQuests.length === 4 && new Set(rotQuests).size === 4, "returns 4 unique daily quests for UTC day");
assert(
  dailyQuestIdsForUtcDay("2026-11-30").join(",") === rotQuests.join(","),
  "daily quest rotation is deterministic for a given UTC day"
);
assert(isDailyQuestInRotation(rotQuests[0], "2026-11-30"), "today's rotated quest is allowed");
assert(isDailyQuestInRotation("daily_bonus_chest", "2026-11-30"), "daily_bonus_chest is always allowed");
// Pick a quest guaranteed outside the ±1 day rotation window for 2026-11-30
const windowSet = new Set([
  ...dailyQuestIdsForUtcDay("2026-11-29"),
  ...dailyQuestIdsForUtcDay("2026-11-30"),
  ...dailyQuestIdsForUtcDay("2026-12-01"),
]);
const outsideQuest = [
  "q_squat_15", "q_squat_30", "q_push_10", "q_push_25", "q_pull_5", "q_pull_12",
  "q_dips_8", "q_dips_20", "q_dips_30", "q_squat_50", "q_push_50", "q_mix_20",
  "q_pvp_1", "q_pvp_3", "q_dungeon_1", "q_dungeon_3",
  "q_steps_5k", "q_steps_10k", "q_cal_200", "q_cal_500",
  "q_shop_1", "q_equip_1", "q_earn_100g",
].find((id) => !windowSet.has(id));
assert(Boolean(outsideQuest), "there are quests outside the 3-day window");
assert(!isDailyQuestInRotation(outsideQuest!, "2026-11-30"), "quest outside rotation window is rejected");
const offRotation = activityRewardFromFacts({
  reason: "daily_quest",
  questId: outsideQuest!,
  todayKey: "2026-11-30",
});
assert(
  offRotation.ok === false && offRotation.reason === "quest_not_in_rotation",
  "off-rotation daily quest claim is rejected"
);

// Sprint 1: HealthKit daily_cap returns soft capped=true so client advances lastHealthSyncDate without errors or double-claiming
const healthCapped = activityRewardFromFacts({
  reason: "health_sync",
  steps: 4000,
  calories: 200,
  minutes: 20,
  todayKey: day,
  budget: { day, workoutReps: 0, workoutXp: 0, workoutGold: 0, healthXp: 200, healthGold: 80, chestClaims: 0 },
});
assert(
  healthCapped.ok === true && healthCapped.capped === true && healthCapped.xp === 0 && healthCapped.gold === 0,
  "health_sync at daily cap succeeds softly with capped=true and 0 rewards"
);

// Sprint 1: Solo training routes rewards to optional valid exerciseClass
assert(
  resolveActivityTargetClass("Swordsman", "workout", "Archer") === "Archer",
  "solo workout credits XP/reps to the trained exercise class"
);
assert(
  resolveActivityTargetClass("Swordsman", "story", "Archer") === "Archer",
  "story honors valid exerciseClass so trained reps credit the right class"
);
assert(
  resolveActivityTargetClass("Swordsman", "workout", "InvalidClass") === "Swordsman",
  "invalid exerciseClass falls back to selectedClass"
);

// Sprint 1: World Boss HP scales dynamically with active attackers instead of static 30M HP
assert(
  computeWorldBossMaxHealth("boss_dragon", 1) >= 75_000 && computeWorldBossMaxHealth("boss_dragon", 1) <= 250_000,
  "solo/small playerbase world boss has achievable HP"
);
assert(
  computeWorldBossMaxHealth("boss_dragon", 5000) === 30_000_000,
  "large playerbase world boss caps at 30M HP"
);
assert(
  computeWorldBossMaxHealth("boss_goblin", 1) < computeWorldBossMaxHealth("boss_dragon", 1),
  "goblin scales lighter than dragon"
);

// BE-P1-2: World Boss 65s grace window allows at most one consolation attack per user per cycle
assert(
  canClaimWorldBossGraceAttack(null, 1000) === true,
  "first grace attack with no prior attacker doc is allowed"
);
assert(
  canClaimWorldBossGraceAttack({ bossStartedAtMs: 1000, graceAttackClaimed: false }, 1000) === true,
  "grace attack allowed when prior live attack has not claimed grace"
);
assert(
  canClaimWorldBossGraceAttack({ bossStartedAtMs: 1000, graceAttackClaimed: true }, 1000) === false,
  "second grace attack in same boss cycle is rejected"
);
assert(
  canClaimWorldBossGraceAttack({ bossStartedAtMs: 1000, graceAttackClaimed: true }, 2000) === true,
  "grace attack is allowed again in a new boss cycle"
);

console.log("rewardFacts.test.ts: OK");
