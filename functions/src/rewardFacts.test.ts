import { PVE_GOLD_CAP, PVE_XP_CAP } from "./economyHelpers";
import {
  activityRewardFromFacts,
  claimClanBossChest,
  pveBossReward,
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
  todayKey: day,
});
assert(quest.ok === true && quest.xp === 40 && quest.gold === 10, "quest table, not client amounts");

const bigQuest = activityRewardFromFacts({
  reason: "daily_quest",
  questId: "q_dungeon_3",
  todayKey: day,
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

console.log("rewardFacts.test.ts: OK");
