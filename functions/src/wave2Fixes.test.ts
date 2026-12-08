import * as fs from "node:fs";
import * as path from "node:path";
import {
  ACTIVITY_REASON_ALLOWLIST,
  isAllowedActivityReason,
} from "./battleHelpers";
import { statFieldKeyForClass } from "./economyHelpers";
import {
  activityRewardFromFacts,
  FREE_TRAIN_REPS_PER_DAY,
  normalizeRepLogExercise,
  readRewardBudget,
  REP_LOG_MAX_CALLS_PER_HOUR,
  REP_LOG_MAX_REPS_PER_CALL,
  REP_LOG_MAX_REPS_PER_HOUR,
  REP_LOG_WINDOW_MS,
} from "./rewardFacts";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

// ============================================================================
// 2B.1 ACTIVITY_REASON_ALLOWLIST allows "rep_log"
// ============================================================================
{
  assert(
    ACTIVITY_REASON_ALLOWLIST.has("rep_log"),
    "ACTIVITY_REASON_ALLOWLIST must include rep_log"
  );
  assert(
    isAllowedActivityReason("rep_log"),
    "isAllowedActivityReason('rep_log') must return true"
  );
  assert(
    isAllowedActivityReason("REP_LOG"),
    "isAllowedActivityReason('REP_LOG') must be case-insensitive"
  );
}

// ============================================================================
// 2B.2 normalizeRepLogExercise maps all valid aliases & rejects invalid inputs
// ============================================================================
{
  const cases: Array<[unknown, string | null]> = [
    ["squat", "Archer"],
    ["squats", "Archer"],
    ["archer", "Archer"],
    ["Archer", "Archer"],
    ["  SQUATS  ", "Archer"],
    ["pushup", "Mage"],
    ["pushups", "Mage"],
    ["mage", "Mage"],
    ["Mage", "Mage"],
    ["pullup", "Swordsman"],
    ["pullups", "Swordsman"],
    ["swordsman", "Swordsman"],
    ["Swordsman", "Swordsman"],
    ["dip", "Healer"],
    ["dips", "Healer"],
    ["healer", "Healer"],
    ["Healer", "Healer"],
    ["", null],
    ["benchpress", null],
    ["burpees", null],
    [null, null],
    [undefined, null],
    [42, null],
  ];
  for (const [input, expected] of cases) {
    const actual = normalizeRepLogExercise(input);
    assert(
      actual === expected,
      `normalizeRepLogExercise(${JSON.stringify(input)}) expected ${expected}, got ${actual}`
    );
  }

  // Verify every normalized class maps to a valid Firestore stat field key
  for (const cls of ["Archer", "Mage", "Swordsman", "Healer"]) {
    assert(
      statFieldKeyForClass(cls) !== null,
      `statFieldKeyForClass(${cls}) must be non-null`
    );
  }
}

// ============================================================================
// 2B.3 activityRewardFromFacts for rep_log: stats-only (0 XP, 0 Gold), validation, clamping
// ============================================================================
{
  const nowMs = Date.UTC(2026, 11, 8, 12, 0, 0);
  const todayKey = "2026-12-08";

  // Valid rep_log awards 0 XP and 0 Gold even if client tries to smuggle xp/gold
  const res = activityRewardFromFacts({
    reason: "rep_log",
    exercise: "squats",
    reps: 25,
    clientXp: 9999,
    clientGold: 9999,
    todayKey,
    nowMs,
  });
  assert(res.ok, `valid rep_log should succeed, got ${JSON.stringify(res)}`);
  if (res.ok) {
    assert(res.xp === 0, `rep_log must award 0 XP, got ${res.xp}`);
    assert(res.gold === 0, `rep_log must award 0 Gold, got ${res.gold}`);
    assert(res.creditedReps === 25, `expected creditedReps=25, got ${res.creditedReps}`);
    assert(res.targetClass === "Archer", `expected targetClass=Archer, got ${res.targetClass}`);
    assert(res.budget.workoutReps === 0, "rep_log must NOT consume workoutReps daily cap");
    assert(res.budget.workoutXp === 0, "rep_log must NOT consume workoutXp daily cap");
    assert(res.budget.workoutGold === 0, "rep_log must NOT consume workoutGold daily cap");
  }

  // Clamps reps > 200 to REP_LOG_MAX_REPS_PER_CALL (200)
  const clamped = activityRewardFromFacts({
    reason: "rep_log",
    exercise: "pushup",
    reps: 500,
    todayKey,
    nowMs,
  });
  assert(clamped.ok, "rep_log with reps > 200 should clamp and succeed");
  if (clamped.ok) {
    assert(
      clamped.creditedReps === REP_LOG_MAX_REPS_PER_CALL && clamped.creditedReps === 200,
      `expected clamped reps=200, got ${clamped.creditedReps}`
    );
    assert(clamped.xp === 0 && clamped.gold === 0, "clamped rep_log must award 0 XP / 0 Gold");
    assert(clamped.targetClass === "Mage", `expected Mage, got ${clamped.targetClass}`);
  }

  // Rejects reps <= 0, NaN, undefined
  for (const badReps of [0, -1, -100, NaN, undefined, "abc"]) {
    const r = activityRewardFromFacts({
      reason: "rep_log",
      exercise: "pullups",
      reps: badReps,
      todayKey,
      nowMs,
    });
    assert(!r.ok, `rep_log with reps=${String(badReps)} must be rejected`);
  }

  // Rejects invalid or missing exercise
  for (const badExercise of ["", "jumping_jacks", null, undefined, 123]) {
    const r = activityRewardFromFacts({
      reason: "rep_log",
      exercise: badExercise,
      reps: 10,
      todayKey,
      nowMs,
    });
    assert(!r.ok, `rep_log with exercise=${String(badExercise)} must be rejected`);
  }

  // Works even when daily workout/practice cap (50 reps) is already exhausted
  const maxedWorkout = activityRewardFromFacts({
    reason: "practice",
    reps: FREE_TRAIN_REPS_PER_DAY,
    todayKey,
    nowMs,
  });
  assert(maxedWorkout.ok, "practice up to daily cap succeeds");
  if (maxedWorkout.ok) {
    const repAfterCap = activityRewardFromFacts({
      reason: "rep_log",
      exercise: "dips",
      reps: 30,
      todayKey,
      nowMs,
      budget: maxedWorkout.budget,
    });
    assert(repAfterCap.ok, "rep_log must succeed even after daily workout/practice cap is full");
    if (repAfterCap.ok) {
      assert(repAfterCap.xp === 0 && repAfterCap.gold === 0, "rep_log still awards 0 XP / 0 Gold");
      assert(repAfterCap.creditedReps === 30, `expected 30 reps, got ${repAfterCap.creditedReps}`);
      assert(repAfterCap.targetClass === "Healer", `expected Healer, got ${repAfterCap.targetClass}`);
    }
  }
}

// ============================================================================
// 2B.4 Hourly cap on rep_log blocks spam (reps/hour + calls/hour + window reset)
// ============================================================================
{
  const baseMs = Date.UTC(2026, 11, 8, 14, 0, 0);
  const todayKey = "2026-12-08";

  // 1) Reps-per-hour cap (1,000 reps/hour): 5 x 200 succeeds, 6th is blocked
  let budget = undefined;
  for (let i = 0; i < 5; i += 1) {
    const r = activityRewardFromFacts({
      reason: "rep_log",
      exercise: "squat",
      reps: 200,
      todayKey,
      nowMs: baseMs + i * 1000,
      budget,
    });
    assert(r.ok, `rep_log call ${i + 1}/5 (200 reps) should succeed`);
    if (r.ok) {
      assert(r.creditedReps === 200, `call ${i + 1} expected 200 reps, got ${r.creditedReps}`);
      budget = r.budget;
    }
  }
  const sixth = activityRewardFromFacts({
    reason: "rep_log",
    exercise: "squat",
    reps: 10,
    todayKey,
    nowMs: baseMs + 10_000,
    budget,
  });
  assert(
    !sixth.ok && sixth.reason === "rep_log_rate_limit",
    `6th call after ${REP_LOG_MAX_REPS_PER_HOUR} reps/hour must be blocked, got ${JSON.stringify(sixth)}`
  );

  // Window resets after REP_LOG_WINDOW_MS (1 hour)
  const afterWindow = activityRewardFromFacts({
    reason: "rep_log",
    exercise: "squat",
    reps: 50,
    todayKey,
    nowMs: baseMs + REP_LOG_WINDOW_MS + 1000,
    budget,
  });
  assert(afterWindow.ok, "rep_log should succeed again after 1-hour window elapses");
  if (afterWindow.ok) {
    assert(afterWindow.creditedReps === 50, `expected 50 reps after reset, got ${afterWindow.creditedReps}`);
  }

  // 2) Calls-per-hour cap (20 calls/hour): 20 x 10 reps succeeds, 21st is blocked
  let callsBudget = undefined;
  for (let i = 0; i < REP_LOG_MAX_CALLS_PER_HOUR; i += 1) {
    const r = activityRewardFromFacts({
      reason: "rep_log",
      exercise: "pushups",
      reps: 10,
      todayKey,
      nowMs: baseMs + i * 1000,
      budget: callsBudget,
    });
    assert(r.ok, `rep_log call ${i + 1}/${REP_LOG_MAX_CALLS_PER_HOUR} should succeed`);
    if (r.ok) callsBudget = r.budget;
  }
  const blockedByCalls = activityRewardFromFacts({
    reason: "rep_log",
    exercise: "pushups",
    reps: 10,
    todayKey,
    nowMs: baseMs + 60_000,
    budget: callsBudget,
  });
  assert(
    !blockedByCalls.ok && blockedByCalls.reason === "rep_log_rate_limit",
    `21st call within an hour must be blocked, got ${JSON.stringify(blockedByCalls)}`
  );

  // 3) Partial clamp at the 1,000-rep hourly boundary
  let partialBudget = undefined;
  for (let i = 0; i < 4; i += 1) {
    const r = activityRewardFromFacts({
      reason: "rep_log",
      exercise: "pullup",
      reps: 200,
      todayKey,
      nowMs: baseMs + i * 1000,
      budget: partialBudget,
    });
    assert(r.ok, "setup 200-rep call succeeds");
    if (r.ok) partialBudget = r.budget;
  }
  const r950 = activityRewardFromFacts({
    reason: "rep_log",
    exercise: "pullup",
    reps: 150,
    todayKey,
    nowMs: baseMs + 5000,
    budget: partialBudget,
  });
  assert(r950.ok && r950.creditedReps === 150, "call bringing total to 950 succeeds");
  if (r950.ok) {
    const rTail = activityRewardFromFacts({
      reason: "rep_log",
      exercise: "pullup",
      reps: 100,
      todayKey,
      nowMs: baseMs + 6000,
      budget: r950.budget,
    });
    assert(rTail.ok && rTail.creditedReps === 50, `expected remaining 50 reps, got ${JSON.stringify(rTail)}`);
    if (rTail.ok) {
      const rOver = activityRewardFromFacts({
        reason: "rep_log",
        exercise: "pullup",
        reps: 1,
        todayKey,
        nowMs: baseMs + 7000,
        budget: rTail.budget,
      });
      assert(!rOver.ok && rOver.reason === "rep_log_rate_limit", "call after 1,000 total reps must be blocked");
    }
  }

  // 4) Midnight UTC day rollover preserves active 1-hour rep_log window
  const beforeMidnight = Date.UTC(2026, 11, 8, 23, 59, 0);
  const afterMidnight = Date.UTC(2026, 11, 9, 0, 1, 0);
  const rolledBudget = readRewardBudget(
    {
      day: "2026-12-08",
      workoutReps: 50,
      workoutXp: 300,
      workoutGold: 75,
      healthXp: 0,
      healthGold: 0,
      chestClaims: 0,
      repLogWindowStartMs: beforeMidnight,
      repLogCallsInWindow: 5,
      repLogRepsInWindow: REP_LOG_MAX_REPS_PER_HOUR,
    },
    "2026-12-09"
  );
  assert(
    rolledBudget.repLogRepsInWindow === REP_LOG_MAX_REPS_PER_HOUR,
    "readRewardBudget must preserve repLogRepsInWindow across UTC day rollover"
  );
  const crossMidnightAttempt = activityRewardFromFacts({
    reason: "rep_log",
    exercise: "squats",
    reps: 10,
    todayKey: "2026-12-09",
    nowMs: afterMidnight,
    budget: rolledBudget,
  });
  assert(
    !crossMidnightAttempt.ok && crossMidnightAttempt.reason === "rep_log_rate_limit",
    "rep_log hourly cap must not reset at UTC midnight"
  );
}

// ============================================================================
// 2B.5 Source wiring check in index.ts for awardActivityRewards rep_log path
// ============================================================================
{
  const indexSrc = fs.readFileSync(path.join(__dirname, "../src/index.ts"), "utf8");
  const fnIdx = indexSrc.indexOf("export const awardActivityRewards =");
  assert(fnIdx >= 0, "awardActivityRewards must exist in index.ts");
  const nextFnIdx = indexSrc.indexOf("export const getPublicProfiles =", fnIdx);
  const fnSlice = nextFnIdx > fnIdx ? indexSrc.slice(fnIdx, nextFnIdx) : indexSrc.slice(fnIdx, fnIdx + 12000);
  assert(
    fnSlice.includes("payload.exercise"),
    "awardActivityRewards must pass payload.exercise to activityRewardFromFacts"
  );
  assert(
    fnSlice.includes("rep_log_rate_limit"),
    "awardActivityRewards must map rep_log_rate_limit to resource-exhausted"
  );
  assert(
    fnSlice.includes("repsLogged"),
    "awardActivityRewards must return repsLogged for rep_log"
  );
}

console.log("wave2Fixes.test.ts: ALL PASSED");
