import { strikeDamage } from "./battleStrike";
import {
  ACTIVITY_GOLD_CAP,
  ACTIVITY_XP_CAP,
  clampActivityRewards,
  clampPvERewards,
  PVE_GOLD_CAP,
  PVE_XP_CAP,
  WORLD_BOSS_MAX_DAMAGE_PER_CALL,
} from "./economyHelpers";

export const FREE_TRAIN_REPS_PER_DAY = 50;
export const WORLD_BOSS_REPS_PER_CALL = 80;
export const WORLD_BOSS_GRACE_WINDOW_MS = 65_000;
export const WORLD_BOSS_ROTATION = [
  "boss_dragon",
  "wb_malakor_crimson",
  "wb_tempestus_kraken",
  "wb_krag_forgemaster",
  "boss_abyssal",
  "wb_glacier_emperor",
  "wb_void_emperor",
  "wb_volcanic_behemoth",
  "wb_soul_harvester",
  "wb_petrifier_gorgon",
  "wb_goblin_emperor",
  "wb_blood_moon_archon",
  "wb_thunder_emperor",
  "wb_obsidian_titan",
  "wb_frost_wyrm_king",
  "wb_cinder_overlord",
  "wb_eclipse_reaper",
  "wb_omega_world_eater",
] as const;

/**
 * Deterministic 18-boss World Boss rotation matching iOS `WorldBossCatalog.nextBoss(after:)`.
 * Advances sequentially (index 0 -> 1 -> ... -> 17 -> 0); defaults to `WORLD_BOSS_ROTATION[0]`
 * when `currentTemplateId` is missing or unknown.
 */
export function nextWorldBossTemplateId(currentTemplateId?: string | null): string {
  if (!currentTemplateId) return WORLD_BOSS_ROTATION[0];
  const idx = (WORLD_BOSS_ROTATION as readonly string[]).indexOf(currentTemplateId);
  if (idx < 0) return WORLD_BOSS_ROTATION[0];
  return WORLD_BOSS_ROTATION[(idx + 1) % WORLD_BOSS_ROTATION.length];
}
export const MAX_DAILY_STORY_STAGES = 5;
export const MAX_DAILY_CLAN_WAR_ATTACKS = 3;
export const CLAN_BOSS_CYCLE_REPS = 500;
export const CLAN_BOSS_CHEST_XP = 500;
export const CLAN_BOSS_CHEST_GOLD = 150;
export const CLAN_BOSS_CHESTS_PER_DAY = 4;
export const CLAN_BOSS_MIN_MEMBER_REPS = 10;
export const REP_LOG_MAX_REPS_PER_CALL = 200;
export const REP_LOG_MAX_CALLS_PER_HOUR = 20;
export const REP_LOG_MAX_REPS_PER_HOUR = 1000;
export const REP_LOG_WINDOW_MS = 60 * 60 * 1000;

const HEALTH_STEPS_PER_CALL = 40000;
const HEALTH_CALORIES_PER_CALL = 3000;
const HEALTH_MINUTES_PER_CALL = 300;

/** Exact pool order matching Swift `DailyQuestEngine.allQuests` for deterministic SeededRNG rotation. */
export const DAILY_QUEST_POOL_ORDER: readonly string[] = [
  "q_squat_15",
  "q_squat_30",
  "q_push_10",
  "q_push_25",
  "q_pull_5",
  "q_pull_12",
  "q_dips_8",
  "q_dips_20",
  "q_dips_30",
  "q_squat_50",
  "q_push_50",
  "q_mix_20",
  "q_pvp_1",
  "q_pvp_3",
  "q_dungeon_1",
  "q_dungeon_3",
  "q_steps_5k",
  "q_steps_10k",
  "q_cal_200",
  "q_cal_500",
  "q_shop_1",
  "q_equip_1",
  "q_earn_100g",
];

function shiftUtcDayKey(dayKey: string, deltaDays: number): string | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(dayKey);
  if (!m) return null;
  const ms = Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])) + deltaDays * 86_400_000;
  const d = new Date(ms);
  const y = d.getUTCFullYear();
  const mo = String(d.getUTCMonth() + 1).padStart(2, "0");
  const da = String(d.getUTCDate()).padStart(2, "0");
  return `${y}-${mo}-${da}`;
}

/**
 * Deterministic 4-quest rotation for a UTC day (`YYYY-MM-DD`), matching Swift `DailyQuestEngine.dailyQuests(for:)`.
 */
export function dailyQuestIdsForUtcDay(dayKey: string): string[] {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(dayKey);
  const year = m ? Number(m[1]) : 2026;
  const month = m ? Number(m[2]) : 1;
  const day = m ? Number(m[3]) : 1;
  let state = (year * 10000 + month * 100 + day) | 0;
  const pool = [...DAILY_QUEST_POOL_ORDER];
  for (let i = pool.length - 1; i >= 1; i -= 1) {
    state = (Math.imul(state, 1664525) + 1013904223) & 0x7fffffff;
    const j = state % (i + 1);
    const tmp = pool[i];
    pool[i] = pool[j];
    pool[j] = tmp;
  }
  return pool.slice(0, 4);
}

/**
 * Checks whether a questId is eligible on `todayKey`.
 * Allows `daily_bonus_chest`, today's 4 UTC quests, and yesterday's quests ONLY within the first
 * 30 minutes after UTC midnight (`utcMinutesSinceMidnight < 30`) so clients completing a quest
 * right at midnight don't fail, while blocking tomorrow's quests and arbitrary cherry-picking.
 */
export function isDailyQuestInRotation(
  questId: string,
  todayKey: string,
  utcMinutesSinceMidnight?: number
): boolean {
  if (questId === "daily_bonus_chest") return true;
  if (dailyQuestIdsForUtcDay(todayKey).includes(questId)) return true;
  if (
    utcMinutesSinceMidnight !== undefined
    && Number.isFinite(utcMinutesSinceMidnight)
    && utcMinutesSinceMidnight >= 0
    && utcMinutesSinceMidnight < 30
  ) {
    const prev = shiftUtcDayKey(todayKey, -1);
    if (prev && dailyQuestIdsForUtcDay(prev).includes(questId)) return true;
  }
  return false;
}

/** Same amounts as DailyQuestEngine, then clamped to the activity caps. */
const DAILY_QUEST_REWARDS: Record<string, { xp: number; gold: number }> = {
  q_squat_15: { xp: 80, gold: 20 },
  q_squat_30: { xp: 140, gold: 35 },
  q_push_10: { xp: 70, gold: 18 },
  q_push_25: { xp: 130, gold: 30 },
  q_pull_5: { xp: 90, gold: 22 },
  q_pull_12: { xp: 160, gold: 40 },
  q_dips_8: { xp: 75, gold: 18 },
  q_dips_20: { xp: 150, gold: 38 },
  q_dips_30: { xp: 200, gold: 50 },
  q_squat_50: { xp: 220, gold: 55 },
  q_push_50: { xp: 250, gold: 65 },
  q_mix_20: { xp: 180, gold: 45 },
  q_pvp_1: { xp: 100, gold: 30 },
  q_pvp_3: { xp: 250, gold: 75 },
  q_dungeon_1: { xp: 120, gold: 35 },
  q_dungeon_3: { xp: 280, gold: 80 },
  q_steps_5k: { xp: 90, gold: 22 },
  q_steps_10k: { xp: 200, gold: 50 },
  q_cal_200: { xp: 110, gold: 28 },
  q_cal_500: { xp: 240, gold: 60 },
  q_shop_1: { xp: 40, gold: 10 },
  q_equip_1: { xp: 60, gold: 15 },
  q_earn_100g: { xp: 80, gold: 0 },
  daily_bonus_chest: { xp: 250, gold: 100 },
};

const PVE_BOSSES: Record<string, { xp: number; gold: number; loot: number }> = {
  boss_goblin: { xp: 300, gold: 50, loot: 0.3 },
  boss_orc: { xp: 800, gold: 150, loot: 0.6 },
  boss_dragon: { xp: 2500, gold: 1000, loot: 1 },
  boss_abyssal: { xp: 10000, gold: 5000, loot: 1 },
  dungeon: { xp: 1000, gold: 500, loot: 1 },
  // Solo Boss Raid roster (BossRaidView.swift RaidBoss.all — 23 total bosses!)
  goblin_brute: { xp: 300, gold: 100, loot: 0.25 },
  gorgon_behemoth: { xp: 350, gold: 140, loot: 0.3 },
  ice_colossus: { xp: 400, gold: 160, loot: 0.3 },
  volcanic_peak: { xp: 420, gold: 170, loot: 0.3 },
  shadow_reaper: { xp: 450, gold: 185, loot: 0.35 },
  ancient_dragon: { xp: 500, gold: 220, loot: 0.35 },
  dark_lord: { xp: 500, gold: 250, loot: 0.35 },
  // 16 New Handcrafted Dungeon Raid Bosses
  crimson_vampire: { xp: 540, gold: 260, loot: 0.4 },
  storm_leviathan: { xp: 580, gold: 280, loot: 0.4 },
  iron_juggernaut: { xp: 600, gold: 295, loot: 0.42 },
  cinder_hound: { xp: 340, gold: 125, loot: 0.28 },
  frost_valkyrie: { xp: 490, gold: 215, loot: 0.36 },
  venom_hydra: { xp: 520, gold: 240, loot: 0.38 },
  bone_sovereign: { xp: 560, gold: 270, loot: 0.4 },
  ember_warden: { xp: 460, gold: 195, loot: 0.34 },
  void_architect: { xp: 640, gold: 320, loot: 0.45 },
  obsidian_sentinel: { xp: 480, gold: 210, loot: 0.35 },
  blight_colossus: { xp: 440, gold: 180, loot: 0.32 },
  thunder_drake: { xp: 590, gold: 285, loot: 0.42 },
  blood_baron: { xp: 550, gold: 265, loot: 0.4 },
  glacier_wyrm: { xp: 620, gold: 310, loot: 0.45 },
  forge_colossus: { xp: 660, gold: 340, loot: 0.48 },
  abyssal_emperor: { xp: 750, gold: 400, loot: 0.55 },
};

export type RewardBudget = {
  day: string;
  workoutReps: number;
  workoutXp: number;
  workoutGold: number;
  healthXp: number;
  healthGold: number;
  chestClaims: number;
  storyStagesToday?: number;
  lastClanDisbandAt?: number;
  clanWarAttacksDayKey?: string;
  clanWarAttacksCount?: number;
  clanBossClaimedByClan?: Record<string, number>;
  repLogWindowStartMs?: number;
  repLogCallsInWindow?: number;
  repLogRepsInWindow?: number;
};

export function emptyRewardBudget(
  day: string,
  clanBossClaimedByClan?: Record<string, number>,
  lastClanDisbandAt?: number
): RewardBudget {
  const base: RewardBudget = {
    day,
    workoutReps: 0,
    workoutXp: 0,
    workoutGold: 0,
    healthXp: 0,
    healthGold: 0,
    chestClaims: 0,
    storyStagesToday: 0,
  };
  if (clanBossClaimedByClan && Object.keys(clanBossClaimedByClan).length > 0) {
    base.clanBossClaimedByClan = { ...clanBossClaimedByClan };
  }
  if (typeof lastClanDisbandAt === "number" && Number.isFinite(lastClanDisbandAt) && lastClanDisbandAt > 0) {
    base.lastClanDisbandAt = Math.floor(lastClanDisbandAt);
  }
  return base;
}

function sanitizeClanClaimedMap(raw: unknown): Record<string, number> | undefined {
  if (!raw || typeof raw !== "object") return undefined;
  const out: Record<string, number> = {};
  for (const [k, v] of Object.entries(raw as Record<string, unknown>)) {
    if (!k || k === "__proto__" || k === "constructor" || k === "prototype") continue;
    const n = nonNeg(v);
    if (n > 0) out[k] = n;
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

export function readRewardBudget(raw: unknown, todayKey: string): RewardBudget {
  const src = raw && typeof raw === "object" ? (raw as Partial<RewardBudget>) : {};
  const perClan = sanitizeClanClaimedMap(src.clanBossClaimedByClan);
  const rawDisband = Number(src.lastClanDisbandAt);
  const lastClanDisbandAt = Number.isFinite(rawDisband) && rawDisband > 0 ? Math.floor(rawDisband) : undefined;
  const sameWarDay = String(src.clanWarAttacksDayKey || "") === todayKey;
  const rawRepLogStart = Number(src.repLogWindowStartMs);
  const repLogWindowStartMs = Number.isFinite(rawRepLogStart) && rawRepLogStart > 0
    ? Math.floor(rawRepLogStart)
    : undefined;
  const repLogCallsInWindow = repLogWindowStartMs !== undefined ? nonNeg(src.repLogCallsInWindow) : 0;
  const repLogRepsInWindow = repLogWindowStartMs !== undefined ? nonNeg(src.repLogRepsInWindow) : 0;

  if (src.day !== todayKey) {
    const rolled = emptyRewardBudget(todayKey, perClan, lastClanDisbandAt);
    if (sameWarDay) {
      rolled.clanWarAttacksDayKey = todayKey;
      rolled.clanWarAttacksCount = nonNeg(src.clanWarAttacksCount);
    }
    if (repLogWindowStartMs !== undefined) {
      rolled.repLogWindowStartMs = repLogWindowStartMs;
      rolled.repLogCallsInWindow = repLogCallsInWindow;
      rolled.repLogRepsInWindow = repLogRepsInWindow;
    }
    return rolled;
  }
  const budget: RewardBudget = {
    day: todayKey,
    workoutReps: nonNeg(src.workoutReps),
    workoutXp: nonNeg(src.workoutXp),
    workoutGold: nonNeg(src.workoutGold),
    healthXp: nonNeg(src.healthXp),
    healthGold: nonNeg(src.healthGold),
    chestClaims: nonNeg(src.chestClaims),
    storyStagesToday: nonNeg(src.storyStagesToday),
  };
  if (perClan) budget.clanBossClaimedByClan = perClan;
  if (lastClanDisbandAt !== undefined) budget.lastClanDisbandAt = lastClanDisbandAt;
  if (sameWarDay) {
    budget.clanWarAttacksDayKey = todayKey;
    budget.clanWarAttacksCount = nonNeg(src.clanWarAttacksCount);
  }
  if (repLogWindowStartMs !== undefined) {
    budget.repLogWindowStartMs = repLogWindowStartMs;
    budget.repLogCallsInWindow = repLogCallsInWindow;
    budget.repLogRepsInWindow = repLogRepsInWindow;
  }
  return budget;
}

export function hasDailyClanWarAttacksRemaining(
  rawBudget: unknown,
  todayKey: string,
  maxDaily: number = MAX_DAILY_CLAN_WAR_ATTACKS
): boolean {
  const budget = readRewardBudget(rawBudget, todayKey);
  const sameWarDay = budget.clanWarAttacksDayKey === todayKey;
  const used = sameWarDay ? nonNeg(budget.clanWarAttacksCount) : 0;
  return used < maxDaily;
}

export function checkAndIncrementDailyClanWarAttacks(
  rawBudget: unknown,
  todayKey: string,
  maxDaily: number = MAX_DAILY_CLAN_WAR_ATTACKS
): { ok: true; count: number; budget: RewardBudget } | { ok: false; reason: "daily_cap" } {
  const budget = readRewardBudget(rawBudget, todayKey);
  const sameWarDay = budget.clanWarAttacksDayKey === todayKey;
  const used = sameWarDay ? nonNeg(budget.clanWarAttacksCount) : 0;
  if (used >= maxDaily) {
    return { ok: false, reason: "daily_cap" };
  }
  const nextCount = used + 1;
  budget.clanWarAttacksDayKey = todayKey;
  budget.clanWarAttacksCount = nextCount;
  return { ok: true, count: nextCount, budget };
}

export function readClanBossClaimedCycles(
  rawBudget: unknown,
  clanId: string,
  legacyClaimedCycles: unknown
): number {
  const perClan = rawBudget && typeof rawBudget === "object"
    ? sanitizeClanClaimedMap((rawBudget as Partial<RewardBudget>).clanBossClaimedByClan)
    : undefined;
  if (perClan && Object.keys(perClan).length > 0) {
    return Object.prototype.hasOwnProperty.call(perClan, clanId) ? perClan[clanId] : 0;
  }
  return nonNeg(legacyClaimedCycles);
}

function nonNeg(value: unknown): number {
  const n = Math.floor(Number(value));
  if (!Number.isFinite(n) || n < 0) return 0;
  return n;
}

function workoutRaw(reps: number): { xp: number; gold: number } {
  if (reps <= 0) return { xp: 0, gold: 0 };
  return clampActivityRewards(10 + reps * 6, 3 + Math.floor(reps * 1.5));
}

export function normalizeRepLogExercise(
  raw: unknown
): "Archer" | "Mage" | "Swordsman" | "Healer" | null {
  if (typeof raw !== "string") return null;
  const key = raw.trim().toLowerCase();
  switch (key) {
    case "squat":
    case "squats":
    case "archer":
      return "Archer";
    case "pushup":
    case "pushups":
    case "push-up":
    case "push-ups":
    case "push_up":
    case "push_ups":
    case "mage":
      return "Mage";
    case "pullup":
    case "pullups":
    case "pull-up":
    case "pull-ups":
    case "pull_up":
    case "pull_ups":
    case "swordsman":
      return "Swordsman";
    case "dip":
    case "dips":
    case "healer":
      return "Healer";
    default:
      return null;
  }
}

export type ActivityFactInput = {
  reason: string;
  reps?: unknown;
  exercise?: unknown;
  nowMs?: number;
  questId?: unknown;
  stage?: unknown;
  currentStoryStage?: unknown;
  steps?: unknown;
  calories?: unknown;
  minutes?: unknown;
  clientXp?: unknown;
  clientGold?: unknown;
  todayKey: string;
  utcMinutesSinceMidnight?: number;
  budget?: RewardBudget;
};

export type ActivityFactResult =
  | {
    ok: true;
    xp: number;
    gold: number;
    budget: RewardBudget;
    capped?: boolean;
    advanceStoryTo?: number;
    questId?: string;
    creditedReps?: number;
    targetClass?: "Archer" | "Mage" | "Swordsman" | "Healer";
  }
  | { ok: false; reason: string };

export function activityRewardFromFacts(input: ActivityFactInput): ActivityFactResult {
  const reason = String(input.reason || "").toLowerCase();
  const budget = readRewardBudget(input.budget, input.todayKey);
  // Client sums are never an input. The unused fields keep call sites honest.
  void input.clientXp;
  void input.clientGold;

  if (reason === "rep_log") {
    const targetClass = normalizeRepLogExercise(input.exercise);
    if (!targetClass) return { ok: false, reason: "invalid_exercise" };
    const rawReps = Math.floor(Number(input.reps));
    if (!Number.isFinite(rawReps) || rawReps <= 0) {
      return { ok: false, reason: "invalid_reps" };
    }
    const clampedReps = Math.min(REP_LOG_MAX_REPS_PER_CALL, rawReps);
    const nowMs = typeof input.nowMs === "number" && Number.isFinite(input.nowMs) && input.nowMs > 0
      ? Math.floor(input.nowMs)
      : Date.now();
    const winStart = budget.repLogWindowStartMs;
    const inWindow = winStart !== undefined && nowMs >= winStart && (nowMs - winStart) < REP_LOG_WINDOW_MS;
    const usedCalls = inWindow ? nonNeg(budget.repLogCallsInWindow) : 0;
    const usedReps = inWindow ? nonNeg(budget.repLogRepsInWindow) : 0;
    if (usedCalls >= REP_LOG_MAX_CALLS_PER_HOUR || usedReps >= REP_LOG_MAX_REPS_PER_HOUR) {
      return { ok: false, reason: "rep_log_rate_limit" };
    }
    const repsRemaining = REP_LOG_MAX_REPS_PER_HOUR - usedReps;
    const creditedReps = Math.min(clampedReps, repsRemaining);
    if (creditedReps <= 0) {
      return { ok: false, reason: "rep_log_rate_limit" };
    }
    budget.repLogWindowStartMs = inWindow ? winStart : nowMs;
    budget.repLogCallsInWindow = usedCalls + 1;
    budget.repLogRepsInWindow = usedReps + creditedReps;
    return {
      ok: true,
      xp: 0,
      gold: 0,
      budget,
      creditedReps,
      targetClass,
    };
  }

  if (reason === "workout" || reason === "free_training" || reason === "training" || reason === "practice") {
    const requested = nonNeg(input.reps);
    if (requested <= 0) return { ok: false, reason: "no_reps" };
    const room = Math.max(0, FREE_TRAIN_REPS_PER_DAY - budget.workoutReps);
    if (room <= 0) return { ok: false, reason: "daily_cap" };
    const reps = Math.min(requested, room, FREE_TRAIN_REPS_PER_DAY);
    const raw = workoutRaw(reps);
    const xp = Math.min(raw.xp, Math.max(0, ACTIVITY_XP_CAP - budget.workoutXp));
    const gold = Math.min(raw.gold, Math.max(0, ACTIVITY_GOLD_CAP - budget.workoutGold));
    if (xp <= 0 && gold <= 0) return { ok: false, reason: "daily_cap" };
    budget.workoutReps += reps;
    budget.workoutXp += xp;
    budget.workoutGold += gold;
    return { ok: true, xp, gold, budget, creditedReps: reps };
  }

  if (reason === "quest" || reason === "daily_quest" || reason.startsWith("quest_")) {
    const questId = String(input.questId || "").trim().slice(0, 64);
    const row = Object.prototype.hasOwnProperty.call(DAILY_QUEST_REWARDS, questId)
      ? DAILY_QUEST_REWARDS[questId]
      : undefined;
    if (!row) return { ok: false, reason: "unknown_quest" };
    if (questId === "daily_bonus_chest") {
      return { ok: true, xp: row.xp, gold: row.gold, budget, questId };
    }
    if (!isDailyQuestInRotation(questId, input.todayKey, input.utcMinutesSinceMidnight)) {
      return { ok: false, reason: "quest_not_in_rotation" };
    }
    // Verified quest rows from DAILY_QUEST_REWARDS pay their full table reward (bounded <= 300 XP / 100 Gold).
    return {
      ok: true,
      xp: Math.min(300, Math.max(0, row.xp)),
      gold: Math.min(100, Math.max(0, row.gold)),
      budget,
      questId,
    };
  }

  if (reason === "story") {
    const stage = Math.floor(Number(input.stage));
    if (!Number.isFinite(stage) || stage < 1 || stage > 40) return { ok: false, reason: "bad_stage" };
    const current = Math.max(1, nonNeg(input.currentStoryStage) || 1);
    if (stage !== current) return { ok: false, reason: "wrong_stage" };
    const stagesUsed = nonNeg(budget.storyStagesToday);
    if (stagesUsed >= MAX_DAILY_STORY_STAGES) {
      return { ok: false, reason: "daily_cap" };
    }
    budget.storyStagesToday = stagesUsed + 1;
    const creditedReps = Math.min(120, nonNeg(input.reps));
    const capped = clampActivityRewards(stage * 50, stage * 10);
    return {
      ok: true,
      xp: capped.xp,
      gold: capped.gold,
      budget,
      advanceStoryTo: stage + 1,
      creditedReps,
    };
  }

  if (reason === "health" || reason === "health_sync") {
    const steps = Math.min(HEALTH_STEPS_PER_CALL, nonNeg(input.steps));
    const calories = Math.min(HEALTH_CALORIES_PER_CALL, nonNeg(input.calories));
    const minutes = Math.min(HEALTH_MINUTES_PER_CALL, nonNeg(input.minutes));
    if (steps <= 0 && calories <= 0 && minutes <= 0) return { ok: false, reason: "no_activity" };
    const raw = clampActivityRewards(
      Math.floor(steps / 10) + Math.floor(calories * 5) + minutes * 10,
      minutes
    );
    const xp = Math.min(raw.xp, Math.max(0, ACTIVITY_XP_CAP - budget.healthXp));
    const gold = Math.min(raw.gold, Math.max(0, ACTIVITY_GOLD_CAP - budget.healthGold));
    if (xp <= 0 && gold <= 0) {
      return { ok: true, xp: 0, gold: 0, capped: true, budget };
    }
    budget.healthXp += xp;
    budget.healthGold += gold;
    return { ok: true, xp, gold, budget };
  }

  return { ok: false, reason: "untrusted" };
}

export function pveBossReward(
  bossId: unknown,
  won: boolean
):
  | { ok: true; xp: number; gold: number; lootChance: number }
  | { ok: false; reason: "unknown_boss" } {
  const key = String(bossId || "");
  const row = Object.prototype.hasOwnProperty.call(PVE_BOSSES, key)
    ? PVE_BOSSES[key]
    : undefined;
  if (!row) return { ok: false, reason: "unknown_boss" };
  if (!won) return { ok: true, xp: 0, gold: 0, lootChance: 0 };
  const capped = clampPvERewards(row.xp, row.gold);
  return {
    ok: true,
    xp: capped.xp,
    gold: capped.gold,
    lootChance: Math.min(0.35, Math.max(0, row.loot)),
  };
}

/** Damage from stored power and rep count. Client damage is not an argument. */
export function worldBossDamageFromReps(basePower: unknown, reps: unknown, correctForm: boolean): number {
  const n = Math.min(WORLD_BOSS_REPS_PER_CALL, nonNeg(reps));
  if (n <= 0) return 0;
  const perStrike = strikeDamage(basePower, correctForm);
  return Math.min(WORLD_BOSS_MAX_DAMAGE_PER_CALL, perStrike * n);
}

const VALID_FITRPG_CLASSES = new Set(["Archer", "Mage", "Swordsman", "Healer"]);
const WORKOUT_ACTIVITY_REASONS = new Set(["workout", "free_training", "training", "practice", "story"]);

/**
 * Resolves which class receives XP and rep progression for an activity reward.
 * Solo workouts may target a specific `exerciseClass` (e.g., Squats -> Archer) even while
 * another class is selected as primary; all other reasons stay on `selectedClass`.
 */
export function resolveActivityTargetClass(
  selectedClass: string,
  reason: string,
  requestedExerciseClass?: unknown
): string {
  const normalizedReason = String(reason || "").toLowerCase();
  if (
    WORKOUT_ACTIVITY_REASONS.has(normalizedReason) &&
    typeof requestedExerciseClass === "string" &&
    VALID_FITRPG_CLASSES.has(requestedExerciseClass)
  ) {
    return requestedExerciseClass;
  }
  return selectedClass;
}

const WORLD_BOSS_HP_PROFILES: Record<string, { min: number; max: number; perPlayer: number }> = {
  boss_goblin: { min: 50_000, max: 5_000_000, perPlayer: 12_000 },
  boss_orc: { min: 90_000, max: 15_000_000, perPlayer: 20_000 },
  boss_dragon: { min: 150_000, max: 30_000_000, perPlayer: 30_000 },
  boss_abyssal: { min: 200_000, max: 30_000_000, perPlayer: 35_000 },
};

/**
 * Dynamic launch-friendly World Boss HP scaling:
 * base 75,000 HP for <= 5 raiders, scaling smoothly (`raiders * 15,000`) up to 5,000,000 HP.
 */
export function computeWorldBossMaxHP(previousActiveRaiders: number): number {
  const raiders = Math.max(0, Math.floor(Number(previousActiveRaiders) || 0));
  return Math.min(5_000_000, Math.max(75_000, raiders * 15_000));
}

/**
 * Returns true if the world boss was defeated within the grace window (default 65s)
 * and has not yet had rewards settled, allowing in-flight raiders to finish their set.
 */
export function isWithinWorldBossGraceWindow(
  bossData: {
    isActive?: unknown;
    currentHealth?: unknown;
    defeatedAt?: { toMillis?: () => number } | number | null;
    rewardsSettled?: unknown;
  } | null | undefined,
  nowMs: number,
  graceMs: number = WORLD_BOSS_GRACE_WINDOW_MS
): boolean {
  if (!bossData || bossData.rewardsSettled === true) return false;
  const rawDefeated = bossData.defeatedAt;
  const defeatedAtMs =
    rawDefeated && typeof (rawDefeated as any).toMillis === "function"
      ? (rawDefeated as any).toMillis()
      : Number(rawDefeated || 0);
  if (!Number.isFinite(defeatedAtMs) || defeatedAtMs <= 0) return false;
  const elapsed = nowMs - defeatedAtMs;
  return elapsed >= 0 && elapsed <= graceMs;
}

/**
 * Prevents repeated consolation-loot farming and post-death rank sniping during
 * the 65-second world boss grace window: at most one grace attack per user per boss cycle.
 */
export function canClaimWorldBossGraceAttack(
  attackerData: {
    bossStartedAtMs?: unknown;
    graceAttackClaimed?: unknown;
  } | null | undefined,
  bossStartedAtMs: number
): boolean {
  if (!attackerData) return true;
  const sameCycle = Number(attackerData.bossStartedAtMs || 0) === bossStartedAtMs;
  if (sameCycle && attackerData.graceAttackClaimed === true) {
    return false;
  }
  return true;
}

/**
 * Dynamically scales World Boss HP based on recent active attacker count so solo/early
 * communities can defeat bosses within a 7-day cycle while large communities scale up to 30M HP.
 */
export function computeWorldBossMaxHealth(templateId: string, activeAttackerCount: number): number {
  const profile = Object.prototype.hasOwnProperty.call(WORLD_BOSS_HP_PROFILES, templateId)
    ? WORLD_BOSS_HP_PROFILES[templateId]
    : WORLD_BOSS_HP_PROFILES.boss_dragon;
  const attackers = Math.max(1, Math.floor(Number(activeAttackerCount) || 1));
  const scaled = attackers * profile.perPlayer;
  return Math.min(profile.max, Math.max(profile.min, scaled));
}

export function claimClanBossChest(opts: {
  totalReps: unknown;
  claimedCycles: unknown;
  claimsToday: unknown;
  claimDay: unknown;
  todayKey: string;
  isMember: boolean;
  memberRepsContributed?: unknown;
  joinedAtClanReps?: unknown;
}):
  | { ok: true; xp: number; gold: number; claimedCycles: number; claimsToday: number; day: string }
  | { ok: false; reason: "not_member" | "nothing_to_claim" | "daily_cap" | "insufficient_contribution" } {
  if (!opts.isMember) return { ok: false, reason: "not_member" };
  if (opts.memberRepsContributed !== undefined && nonNeg(opts.memberRepsContributed) < CLAN_BOSS_MIN_MEMBER_REPS) {
    return { ok: false, reason: "insufficient_contribution" };
  }
  const completed = Math.floor(nonNeg(opts.totalReps) / CLAN_BOSS_CYCLE_REPS);
  const joinBaselineCycles = opts.joinedAtClanReps !== undefined
    ? Math.floor(nonNeg(opts.joinedAtClanReps) / CLAN_BOSS_CYCLE_REPS)
    : 0;
  const effectiveClaimed = Math.max(nonNeg(opts.claimedCycles), joinBaselineCycles);
  if (effectiveClaimed >= completed) return { ok: false, reason: "nothing_to_claim" };
  const sameDay = String(opts.claimDay || "") === opts.todayKey;
  const used = sameDay ? nonNeg(opts.claimsToday) : 0;
  if (used >= CLAN_BOSS_CHESTS_PER_DAY) return { ok: false, reason: "daily_cap" };
  return {
    ok: true,
    xp: Math.min(PVE_XP_CAP, CLAN_BOSS_CHEST_XP),
    gold: Math.min(PVE_GOLD_CAP, CLAN_BOSS_CHEST_GOLD),
    claimedCycles: effectiveClaimed + 1,
    claimsToday: used + 1,
    day: opts.todayKey,
  };
}
