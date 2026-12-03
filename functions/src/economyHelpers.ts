import * as admin from "firebase-admin";
import { SHOP_ITEM_CLASS_RESTRICTIONS, SHOP_ITEM_POWERS } from "./shopCatalog";

/**
 * Pure helpers for FitRPG economy / battle settlement (unit-testable).
 */

export const PVP_REWARDS = {
  win: { xp: 250, gold: 60, trophies: 50 },
  loss: { xp: 50, gold: 15, trophies: -50 },
  draw: { xp: 100, gold: 30, trophies: 0 },
} as const;

export const WORLD_BOSS_ATTACK_ENERGY = 15;
export const WORLD_BOSS_MAX_DAMAGE_PER_CALL = 50000;
export const WORLD_BOSS_ATTACKS_PER_HOUR = 20;

export const PVE_BATTLE_ENERGY = 10;
export const PVE_MIN_WIN_ELAPSED_MS = 8_000;
export const PVE_XP_CAP = 500;
export const PVE_GOLD_CAP = 250;
/** Tighter caps to limit App-Check farm (was 400/200 × 120/h). */
export const ACTIVITY_XP_CAP = 200;
export const ACTIVITY_GOLD_CAP = 80;
export const ACTIVITY_REWARDS_PER_HOUR = 40;

/** Free-train / camera session → energy (CF adjustEnergy op "train" only). */
export const TRAIN_ENERGY_PER_SESSION = 5;
export const TRAIN_ENERGY_DAILY_CAP = 40;

/** UTC calendar day key YYYY-MM-DD for train-energy daily cap. */
export function utcDayKey(ms: number = Date.now()): string {
  return new Date(ms).toISOString().slice(0, 10);
}

/**
 * Cap train-energy grant by daily budget. Does not apply maxEnergy clamp —
 * caller applies Math.min(maxEnergy, energy + awarded).
 */
export function computeTrainEnergyGrant(opts: {
  requested?: unknown;
  awardedToday: unknown;
  dayKey: unknown;
  todayKey: string;
  perSession?: number;
  dailyCap?: number;
}): { awarded: number; nextAwardedToday: number; dayRollover: boolean } {
  const perSession = opts.perSession ?? TRAIN_ENERGY_PER_SESSION;
  const dailyCap = opts.dailyCap ?? TRAIN_ENERGY_DAILY_CAP;
  const requested = clampInt(opts.requested, 0, perSession, perSession);
  const sameDay = String(opts.dayKey || "") === opts.todayKey;
  const used = sameDay ? clampInt(opts.awardedToday, 0, dailyCap, 0) : 0;
  const remaining = Math.max(0, dailyCap - used);
  const awarded = Math.min(requested, remaining, perSession);
  return {
    awarded,
    nextAwardedToday: used + awarded,
    dayRollover: !sameDay,
  };
}

/** Passive regen: +1 energy per `intervalMs` (default 5 min). Preserves remainder. */
export const ENERGY_REGEN_INTERVAL_MS = 5 * 60 * 1000;

export function computePassiveRegen(opts: {
  energy: number;
  maxEnergy: number;
  lastRegenAtMs: number;
  nowMs: number;
  intervalMs?: number;
}): { energy: number; points: number; nextRegenAtMs: number } {
  const intervalMs = opts.intervalMs ?? ENERGY_REGEN_INTERVAL_MS;
  const maxEnergy = Math.max(0, Math.floor(opts.maxEnergy));
  let energy = Math.floor(opts.energy);
  if (!Number.isFinite(energy)) energy = maxEnergy;
  const lastMs = Number(opts.lastRegenAtMs) || 0;
  const nowMs = Number(opts.nowMs) || Date.now();
  if (!(energy < maxEnergy) || !(lastMs > 0) || !(intervalMs > 0)) {
    return { energy, points: 0, nextRegenAtMs: lastMs > 0 ? lastMs : nowMs };
  }
  const points = Math.floor((nowMs - lastMs) / intervalMs);
  if (points <= 0) {
    return { energy, points: 0, nextRegenAtMs: lastMs };
  }
  const nextEnergy = Math.min(maxEnergy, energy + points);
  return {
    energy: nextEnergy,
    points,
    nextRegenAtMs: lastMs + points * intervalMs,
  };
}

export type PvpOutcome = "win" | "loss" | "draw";

/**
 * Map a derived winnerId to this player's outcome.
 * Optional team id lists make 3v3 teammates share the win (winnerId is team captain / first id).
 */
export function pvpOutcomeForPlayer(
  winnerId: string | null | undefined,
  playerUid: string,
  localTeamIds?: string[],
  opponentTeamIds?: string[]
): PvpOutcome {
  if (!winnerId || winnerId === "draw") return "draw";
  if (winnerId === playerUid) return "win";
  if (localTeamIds?.length || opponentTeamIds?.length) {
    const local = localTeamIds || [];
    const opp = opponentTeamIds || [];
    const playerOnLocal = local.includes(playerUid);
    const playerOnOpp = opp.includes(playerUid);
    const winOnLocal = local.includes(winnerId);
    const winOnOpp = opp.includes(winnerId);
    if (playerOnLocal && winOnLocal) return "win";
    if (playerOnOpp && winOnOpp) return "win";
  }
  return "loss";
}

export function rewardsForPvpOutcome(
  outcome: PvpOutcome,
  opts?: { isFriendDuel?: boolean }
) {
  const base = PVP_REWARDS[outcome];
  if (opts?.isFriendDuel) {
    return { xp: base.xp, gold: base.gold, trophies: 0 };
  }
  return base;
}

export function clampInt(value: unknown, min: number, max: number, fallback = 0): number {
  const n = Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, Math.floor(n)));
}

export function clampPvERewards(xp: unknown, gold: unknown): { xp: number; gold: number } {
  return {
    xp: clampInt(xp, 0, PVE_XP_CAP),
    gold: clampInt(gold, 0, PVE_GOLD_CAP),
  };
}

export function clampActivityRewards(xp: unknown, gold: unknown): { xp: number; gold: number } {
  return {
    xp: clampInt(xp, 0, ACTIVITY_XP_CAP),
    gold: clampInt(gold, 0, ACTIVITY_GOLD_CAP),
  };
}

/** Clan war: server rolls outcome from power; client `won` is ignored. */
export function rollClanWarWin(basePower: number, rng: () => number = Math.random): boolean {
  const power = Math.max(50, Number(basePower) || 100);
  const winChance = Math.min(0.72, 0.38 + power / 1200);
  return rng() < winChance;
}

export function applyXpToProgression(
  progressions: Record<string, any>,
  selectedClass: string,
  xpGain: number,
  userData: { statPoints?: number; maxEnergy?: number; energy?: number; basePower?: number }
): { progressions: Record<string, any>; updates: Record<string, any> } {
  const updates: Record<string, any> = {};
  const next = { ...(progressions || {}) };
  let classProg = { ...(next[selectedClass] || { level: 1, xp: 0, totalReps: 0, storyStage: 1 }) };
  const safeXp = Math.max(0, Math.min(1_000_000, Math.floor(Number(xpGain) || 0)));
  classProg.xp = (classProg.xp || 0) + safeXp;

  let earnedStatPoints = 0;
  let levelsGained = 0;
  const MAX_LEVELS_PER_CALL = 50;
  while (levelsGained < MAX_LEVELS_PER_CALL && classProg.xp >= classProg.level * 150) {
    classProg.xp -= classProg.level * 150;
    classProg.level += 1;
    earnedStatPoints += 3;
    levelsGained += 1;
  }

  next[selectedClass] = classProg;
  updates.progressions = next;

  if (levelsGained > 0) {
    let maxLevel = classProg.level;
    for (const val of Object.values(next)) {
      const lv = Math.floor(Number((val as any)?.level) || 1);
      if (lv > maxLevel) maxLevel = lv;
    }
    updates.currentLevel = maxLevel;
    updates.statPoints = (userData.statPoints || 0) + earnedStatPoints;
    const newMax = (userData.maxEnergy || 100) + levelsGained * 5;
    updates.maxEnergy = newMax;
    updates.energy = newMax;
    updates.basePower = (userData.basePower || 100) + levelsGained * 15;
  }

  return { progressions: next, updates };
}

/** Pending energy spend charges — refund only against unused charge within TTL. */
export const ENERGY_REFUND_TTL_MS = 15 * 60 * 1000;

export type EnergyCharge = { amount: number; at: number };

const FORBIDDEN_RECORD_KEYS = new Set([
  "__proto__",
  "constructor",
  "prototype",
  "toString",
  "valueOf",
  "hasOwnProperty",
]);

export function isSafeChargeId(chargeId: unknown): chargeId is string {
  return typeof chargeId === "string"
    && chargeId.length > 0
    && chargeId.length <= 64
    && !FORBIDDEN_RECORD_KEYS.has(chargeId);
}

export function pruneEnergyCharges(
  charges: Record<string, EnergyCharge> | undefined | null,
  nowMs: number,
  ttlMs: number = ENERGY_REFUND_TTL_MS
): Record<string, EnergyCharge> {
  const next: Record<string, EnergyCharge> = {};
  for (const [id, c] of Object.entries(charges || {})) {
    if (!isSafeChargeId(id)) continue;
    if (!c || !Number.isFinite(c.amount) || !Number.isFinite(c.at)) continue;
    if (nowMs - c.at <= ttlMs && c.amount > 0) next[id] = { amount: c.amount, at: c.at };
  }
  return next;
}

export function registerEnergySpend(
  charges: Record<string, EnergyCharge> | undefined | null,
  chargeId: string,
  amount: number,
  nowMs: number
): Record<string, EnergyCharge> {
  const next = pruneEnergyCharges(charges, nowMs);
  if (!isSafeChargeId(chargeId) || !Number.isFinite(amount) || amount <= 0 || !Number.isFinite(nowMs)) {
    return next;
  }
  next[chargeId] = { amount: Math.floor(amount), at: nowMs };
  return next;
}

export function consumeEnergyChargeForRefund(
  charges: Record<string, EnergyCharge> | undefined | null,
  chargeId: string,
  requestedAmount: number,
  nowMs: number,
  ttlMs: number = ENERGY_REFUND_TTL_MS
): { ok: true; refundAmount: number; remaining: Record<string, EnergyCharge> } | { ok: false; reason: string } {
  if (!isSafeChargeId(chargeId)) return { ok: false, reason: "invalid_charge_id" };
  const next = pruneEnergyCharges(charges, nowMs, ttlMs);
  if (!Object.prototype.hasOwnProperty.call(next, chargeId)) {
    return { ok: false, reason: "no_charge" };
  }
  const charge = next[chargeId];
  if (!charge || !Number.isFinite(charge.amount) || !Number.isFinite(charge.at)) {
    delete next[chargeId];
    return { ok: false, reason: "no_charge" };
  }
  if (nowMs - charge.at > ttlMs) {
    delete next[chargeId];
    return { ok: false, reason: "expired" };
  }
  const req = Math.floor(Number(requestedAmount));
  if (!Number.isFinite(req) || req <= 0) return { ok: false, reason: "bad_amount" };
  const refundAmount = Math.min(req, Math.floor(charge.amount));
  if (!Number.isFinite(refundAmount) || refundAmount <= 0) return { ok: false, reason: "bad_amount" };
  delete next[chargeId];
  return { ok: true, refundAmount, remaining: next };
}

export const FITRPG_USER_FIELD_KEYS = [
  "username",
  "usernameLower",
  "selectedClass",
  "energy",
  "maxEnergy",
  "basePower",
  "gold",
  "avatarName",
  "statPoints",
  "baseStrength",
  "baseDexterity",
  "baseIntelligence",
  "baseVitality",
  "stats",
  "equippedWeaponId",
  "equippedArmorId",
  "equippedRingId",
  "equippedAmuletId",
  "ownedEquipmentIds",
  "clanId",
  "pvpWins",
  "pvpTrophies",
  "friends",
  "friendRequests",
  "currentLevel",
  "classTrophies",
  "lastActive",
  "lastHealthSyncDate",
  "lastTrainEnergyDay",
  "trainEnergyAwardedToday",
  "claimedDailyQuests",
  "claimedClanBossCycles",
  "fitrpgRewardBudget",
  "progressions",
  "fcmToken",
] as const;

const STAT_FIELD_BY_CODE: Record<string, "baseStrength" | "baseDexterity" | "baseIntelligence" | "baseVitality"> = {
  STR: "baseStrength",
  DEX: "baseDexterity",
  INT: "baseIntelligence",
  VIT: "baseVitality",
};

export function allocateStatPointUpdate(
  stat: unknown,
  userData: {
    statPoints?: unknown;
    baseStrength?: unknown;
    baseDexterity?: unknown;
    baseIntelligence?: unknown;
    baseVitality?: unknown;
  }
):
  | { ok: true; stat: string; field: string; newValue: number; updates: Record<string, number> }
  | { ok: false; reason: "invalid_stat" | "no_points" } {
  const code = String(stat || "").trim().toUpperCase();
  const field = Object.prototype.hasOwnProperty.call(STAT_FIELD_BY_CODE, code)
    ? STAT_FIELD_BY_CODE[code]
    : undefined;
  if (!field) {
    return { ok: false, reason: "invalid_stat" };
  }
  const currentPoints = Math.max(0, Math.floor(Number(userData.statPoints) || 0));
  if (currentPoints <= 0) {
    return { ok: false, reason: "no_points" };
  }
  const currentStat = Math.max(10, Math.floor(Number((userData as any)[field]) || 10));
  const newValue = currentStat + 1;
  return {
    ok: true,
    stat: code,
    field,
    newValue,
    updates: {
      statPoints: currentPoints - 1,
      [field]: newValue,
    },
  };
}

export const DAILY_QUEST_BONUS_CHEST_ID = "daily_bonus_chest";
export const MAX_REGULAR_DAILY_QUESTS_PER_DAY = 4;

export function isItemCompatibleWithSlot(
  itemId: string,
  normalizedSlot: string,
  shopItemSlots: Record<string, string>
): boolean {
  const slot = normalizedSlot.toLowerCase();
  if (["w_arch_1", "w_mage_1", "w_swor_1", "w_heal_1"].includes(itemId)) {
    return slot === "weapon";
  }
  if (["a_arch_1", "a_mage_1", "a_swor_1", "a_heal_1"].includes(itemId)) {
    return slot === "armor";
  }
  const expected = Object.prototype.hasOwnProperty.call(shopItemSlots, itemId)
    ? shopItemSlots[itemId]
    : undefined;
  return typeof expected === "string" && expected.toLowerCase() === slot;
}

export function computeDailyQuestClaim(opts: {
  claimedDailyQuests: Record<string, unknown> | undefined | null;
  dayKey: string;
  questId: unknown;
}):
  | { ok: true; nextClaimed: Record<string, string[]> }
  | { ok: false; reason: "invalid_quest" | "already_claimed" | "daily_limit" | "quests_incomplete" } {
  const questId = String(opts.questId || "").trim().slice(0, 64);
  if (!questId) {
    return { ok: false, reason: "invalid_quest" };
  }
  const rawList = opts.claimedDailyQuests?.[opts.dayKey];
  const existing = Array.isArray(rawList)
    ? rawList.map((id) => String(id)).filter(Boolean)
    : [];
  if (existing.includes(questId)) {
    return { ok: false, reason: "already_claimed" };
  }
  const regularClaimed = existing.filter((id) => id !== DAILY_QUEST_BONUS_CHEST_ID);
  if (questId === DAILY_QUEST_BONUS_CHEST_ID) {
    if (regularClaimed.length < MAX_REGULAR_DAILY_QUESTS_PER_DAY) {
      return { ok: false, reason: "quests_incomplete" };
    }
  } else if (regularClaimed.length >= MAX_REGULAR_DAILY_QUESTS_PER_DAY) {
    return { ok: false, reason: "daily_limit" };
  }
  return {
    ok: true,
    nextClaimed: {
      [opts.dayKey]: [...existing, questId],
    },
  };
}

export function computeClanTreasuryDeposit(opts: {
  userGold: unknown;
  treasuryGold: unknown;
  amount: unknown;
}):
  | { ok: true; amount: number; nextUserGold: number; nextTreasuryGold: number }
  | { ok: false; reason: "invalid_amount" | "insufficient_gold" } {
  const amount = Math.floor(Number(opts.amount));
  if (!Number.isFinite(amount) || amount <= 0 || amount > 50000) {
    return { ok: false, reason: "invalid_amount" };
  }
  const userGold = Math.max(0, Math.floor(Number(opts.userGold) || 0));
  if (userGold < amount) {
    return { ok: false, reason: "insufficient_gold" };
  }
  const treasuryGold = Math.max(0, Math.floor(Number(opts.treasuryGold) || 0));
  return {
    ok: true,
    amount,
    nextUserGold: userGold - amount,
    nextTreasuryGold: treasuryGold + amount,
  };
}

export const CLAN_BUFF_DURATION_MS = 24 * 60 * 60 * 1000;

export const CLAN_BUFF_CATALOG = {
  xp_surge: { cost: 500, durationMs: CLAN_BUFF_DURATION_MS },
  gold_rush: { cost: 500, durationMs: CLAN_BUFF_DURATION_MS },
  war_valor: { cost: 800, durationMs: CLAN_BUFF_DURATION_MS },
} as const;

export type ClanBuffId = keyof typeof CLAN_BUFF_CATALOG;

export function computeClanBuffActivation(opts: {
  buffId: unknown;
  role: unknown;
  treasuryGold: unknown;
  activeBuffs: Record<string, unknown> | undefined | null;
  nowMs: number;
}):
  | { ok: true; buffId: ClanBuffId; cost: number; expiresAt: number; nextTreasuryGold: number; nextActiveBuffs: Record<string, number> }
  | { ok: false; reason: "invalid_buff" | "forbidden" | "insufficient_treasury" | "already_active" } {
  const role = String(opts.role || "");
  if (role !== "Leader" && role !== "Officer") {
    return { ok: false, reason: "forbidden" };
  }
  const rawBuffId = String(opts.buffId || "");
  if (!Object.prototype.hasOwnProperty.call(CLAN_BUFF_CATALOG, rawBuffId)) {
    return { ok: false, reason: "invalid_buff" };
  }
  const buffId = rawBuffId as ClanBuffId;
  const spec = CLAN_BUFF_CATALOG[buffId];
  const treasury = Math.max(0, Math.floor(Number(opts.treasuryGold) || 0));
  if (treasury < spec.cost) {
    return { ok: false, reason: "insufficient_treasury" };
  }
  const nextActiveBuffs: Record<string, number> = {};
  for (const [k, v] of Object.entries(opts.activeBuffs || {})) {
    const exp = Number(v);
    if (Number.isFinite(exp) && exp > opts.nowMs && k in CLAN_BUFF_CATALOG) {
      nextActiveBuffs[k] = exp;
    }
  }
  if ((nextActiveBuffs[buffId] || 0) > opts.nowMs) {
    return { ok: false, reason: "already_active" };
  }
  const expiresAt = opts.nowMs + spec.durationMs;
  nextActiveBuffs[buffId] = expiresAt;
  return {
    ok: true,
    buffId,
    cost: spec.cost,
    expiresAt,
    nextTreasuryGold: treasury - spec.cost,
    nextActiveBuffs,
  };
}

export function computeClanBuffMultipliers(
  activeBuffs: Record<string, unknown> | undefined | null,
  nowMs: number,
  clanLevel = 0
): { xpMultiplier: number; goldMultiplier: number; warPowerBonus: number } {
  const isActive = (key: ClanBuffId): boolean => {
    const exp = Number(activeBuffs?.[key]);
    return Number.isFinite(exp) && exp > nowMs;
  };
  // Passive Lv. 1+ Tavern's Blessing (+10% XP) stacks additively with active XP Surge (+20% XP)
  const passiveXpBonus = Number(clanLevel) >= 1 ? 0.1 : 0.0;
  const activeXpBonus = isActive("xp_surge") ? 0.2 : 0.0;
  return {
    xpMultiplier: Math.round((1.0 + passiveXpBonus + activeXpBonus) * 100) / 100,
    goldMultiplier: isActive("gold_rush") ? 1.2 : 1.0,
    warPowerBonus: isActive("war_valor") ? 0.15 : 0.0,
  };
}

function itemPowerBonus(itemId: unknown, selectedClass?: unknown): number {
  if (typeof itemId !== "string" || !itemId) return 0;
  if (selectedClass && !isItemAllowedForClass(itemId, selectedClass)) return 0;
  return Object.prototype.hasOwnProperty.call(SHOP_ITEM_POWERS, itemId)
    ? SHOP_ITEM_POWERS[itemId]
    : 0;
}

const CLASS_BASE_COMBAT_POWER: Record<string, number> = {
  Archer: 120,
  Mage: 140,
  Swordsman: 150,
  Healer: 100,
};

/**
 * Computes server-authoritative combat power matching Swift `Character.combatPower`:
 *   floor((basePower + classBasePower + statBonus + gearBonus) * (1 + (level - 1) * 0.1))
 * Class-specific primary (2x), secondary (1x), and off-stat (0.5x) weights match the client 1:1
 * while enforcing class restrictions on equipped gear and a safety ceiling.
 */
export function computeEffectiveCombatPower(userData: Record<string, any> | undefined | null): number {
  if (!userData) return 100;
  const cls = typeof userData.selectedClass === "string" ? userData.selectedClass : "";
  const basePower = Math.max(50, Math.floor(Number(userData.basePower) || 100));
  const classBasePower = Object.prototype.hasOwnProperty.call(CLASS_BASE_COMBAT_POWER, cls)
    ? CLASS_BASE_COMBAT_POWER[cls]
    : 100;

  const str = Math.max(1, Math.floor(Number(userData.baseStrength) || 10));
  const dex = Math.max(1, Math.floor(Number(userData.baseDexterity) || 10));
  const intel = Math.max(1, Math.floor(Number(userData.baseIntelligence) || 10));
  const vit = Math.max(1, Math.floor(Number(userData.baseVitality) || 10));

  let statBonus: number;
  switch (cls) {
    case "Swordsman":
      statBonus = str * 2 + vit + Math.floor((dex + intel) / 2);
      break;
    case "Archer":
      statBonus = dex * 2 + str + Math.floor((vit + intel) / 2);
      break;
    case "Mage":
      statBonus = intel * 2 + vit + Math.floor((dex + str) / 2);
      break;
    case "Healer":
      statBonus = vit * 2 + intel + Math.floor((str + dex) / 2);
      break;
    default:
      statBonus = str * 2 + vit + Math.floor((dex + intel) / 2);
      break;
  }

  const progLevel = cls && userData.progressions?.[cls]?.level != null
    ? Number(userData.progressions[cls].level)
    : Number(userData.currentLevel);
  const level = Math.max(1, Math.min(999, Math.floor(Number.isFinite(progLevel) ? progLevel : 1)));
  const levelMultiplier = 1.0 + (level - 1) * 0.1;

  const gearBonus =
    itemPowerBonus(userData.equippedWeaponId, cls || undefined) +
    itemPowerBonus(userData.equippedArmorId, cls || undefined) +
    itemPowerBonus(userData.equippedRingId, cls || undefined) +
    itemPowerBonus(userData.equippedAmuletId, cls || undefined);

  const raw = Math.floor((basePower + classBasePower + statBonus + gearBonus) * levelMultiplier);
  return Math.min(10_000, Math.max(50, raw));
}

/** Validates whether an item can be equipped by the given class. */
export function isItemAllowedForClass(itemId: string, selectedClass: unknown): boolean {
  if (!Object.prototype.hasOwnProperty.call(SHOP_ITEM_CLASS_RESTRICTIONS, itemId)) {
    return true;
  }
  const required = SHOP_ITEM_CLASS_RESTRICTIONS[itemId];
  return String(selectedClass || "") === required;
}

/**
 * Computes server-side UTC daily workout streak update.
 * Same UTC day keeps streak unchanged; consecutive UTC day increments; 2+ day gap resets to 1.
 */
export function computeWorkoutStreakUpdate(
  userData: { currentStreak?: unknown; bestStreak?: unknown; lastWorkoutDateMs?: unknown },
  nowMs: number
): { currentStreak: number; bestStreak: number; lastWorkoutDateMs: number } {
  const prevStreak = Math.max(0, Math.floor(Number(userData.currentStreak) || 0));
  const prevBest = Math.max(prevStreak, Math.floor(Number(userData.bestStreak) || 0));
  const lastMs = Number(userData.lastWorkoutDateMs);
  const todayKey = utcDayKey(nowMs);

  if (!Number.isFinite(lastMs) || lastMs <= 0) {
    const next = Math.max(1, prevStreak);
    return { currentStreak: next, bestStreak: Math.max(prevBest, next), lastWorkoutDateMs: nowMs };
  }

  const lastKey = utcDayKey(lastMs);
  if (lastKey === todayKey) {
    const next = Math.max(1, prevStreak);
    return { currentStreak: next, bestStreak: Math.max(prevBest, next), lastWorkoutDateMs: nowMs };
  }

  const yesterdayKey = utcDayKey(nowMs - 24 * 60 * 60 * 1000);
  const nextStreak = lastKey === yesterdayKey ? prevStreak + 1 : 1;
  return {
    currentStreak: nextStreak,
    bestStreak: Math.max(prevBest, nextStreak),
    lastWorkoutDateMs: nowMs,
  };
}

/**
 * Caps `world_bosses/current.topAttackers` to the top N highest-damage players so
 * the document never grows past Firestore's 1 MiB limit, while full history lives
 * in `world_bosses/current/attackers/{uid}`.
 */
export function capTopAttackersMap(
  rawMap: Record<string, unknown> | null | undefined,
  maxEntries = 50
): Record<string, number> {
  const entries: Array<[string, number]> = [];
  if (rawMap && typeof rawMap === "object") {
    for (const [k, v] of Object.entries(rawMap)) {
      const dmg = Math.floor(Number(v) || 0);
      if (k && dmg > 0) {
        entries.push([k, dmg]);
      }
    }
  }
  entries.sort((a, b) => b[1] - a[1]);
  const out: Record<string, number> = {};
  for (const [k, dmg] of entries.slice(0, Math.max(1, maxEntries))) {
    out[k] = dmg;
  }
  return out;
}

/**
 * Enforces PvP match energy spend: consumes a matching recent `pendingEnergyCharges` entry
 * (preventing post-match refund exploits) OR deducts `cost` after passive regen and resets
 * `lastEnergyRegenAt` so subsequent `regen` cannot refund the energy for free.
 */
export function consumeOrDeductMatchEnergy(
  userData: Record<string, any> | undefined | null,
  cost: number,
  nowMs: number,
  chargeTtlMs = 15 * 60_000,
  regenIntervalSec = 5 * 60
):
  | { ok: true; consumedChargeId: string | null; updates: Record<string, any> }
  | { ok: false; reason: "insufficient_energy" } {
  const data = userData || {};
  const pendingCharges = (data.pendingEnergyCharges || {}) as Record<
    string,
    { amount?: number; at?: number }
  >;
  let matchedChargeId: string | null = null;
  for (const [cid, c] of Object.entries(pendingCharges)) {
    if (
      c
      && Number(c.amount) >= cost
      && Number(c.at) > 0
      && nowMs - Number(c.at) <= chargeTtlMs
    ) {
      matchedChargeId = cid;
      break;
    }
  }
  if (matchedChargeId) {
    const remaining = { ...pendingCharges };
    delete remaining[matchedChargeId];
    return {
      ok: true,
      consumedChargeId: matchedChargeId,
      updates: { pendingEnergyCharges: remaining },
    };
  }

  const maxEnergy = Math.max(1, Math.floor(Number(data.maxEnergy) || 100));
  const rawEnergy = Math.max(0, Math.floor(Number(data.energy) || 0));
  const lastRegenMs =
    typeof data.lastEnergyRegenAt?.toMillis === "function"
      ? data.lastEnergyRegenAt.toMillis()
      : Number(data.lastEnergyRegenAt || nowMs);
  const regened = computePassiveRegen({
    energy: rawEnergy,
    maxEnergy,
    lastRegenAtMs: Number.isFinite(lastRegenMs) && lastRegenMs > 0 ? lastRegenMs : nowMs,
    nowMs,
    intervalMs: regenIntervalSec * 1000,
  });
  if (regened.energy < cost) {
    return { ok: false, reason: "insufficient_energy" };
  }
  const nextEnergy = regened.energy - cost;
  return {
    ok: true,
    consumedChargeId: null,
    updates: {
      energy: nextEnergy,
      lastEnergyRegenAt: admin.firestore.Timestamp.fromMillis(nowMs),
    },
  };
}

export function applyPassiveEnergyRegen(
  userData: Record<string, any> | undefined | null,
  nowMs: number,
  intervalMs: number = ENERGY_REGEN_INTERVAL_MS
): { energy: number; maxEnergy: number; points: number; nextRegenAtMs: number } {
  const data = userData || {};
  const maxEnergy = Math.max(1, Math.floor(Number(data.maxEnergy) || 100));
  const rawEnergy = Number(data.energy);
  const currentEnergy = Number.isFinite(rawEnergy) ? Math.max(0, Math.floor(rawEnergy)) : maxEnergy;
  const lastRegenMs =
    typeof data.lastEnergyRegenAt?.toMillis === "function"
      ? data.lastEnergyRegenAt.toMillis()
      : Number(data.lastEnergyRegenAt || 0);
  const regen = computePassiveRegen({
    energy: currentEnergy,
    maxEnergy,
    lastRegenAtMs: Number.isFinite(lastRegenMs) && lastRegenMs > 0 ? lastRegenMs : nowMs,
    nowMs,
    intervalMs,
  });
  return {
    energy: regen.energy,
    maxEnergy,
    points: regen.points,
    nextRegenAtMs: regen.nextRegenAtMs,
  };
}

export function validatePvESessionForResolve(opts: {
  session: {
    uid?: unknown;
    mode?: unknown;
    bossId?: unknown;
    settled?: unknown;
    createdAtMs?: number | null;
  } | null | undefined;
  uid: string;
  requestedBossId?: unknown;
  won: boolean;
  nowMs: number;
  minWinElapsedMs?: number;
}):
  | { ok: true; bossId: string }
  | { ok: false; reason: "missing_session" | "wrong_owner" | "already_settled" | "boss_mismatch" | "too_fast" } {
  const session = opts.session;
  if (!session) return { ok: false, reason: "missing_session" };
  if (String(session.uid || "") !== opts.uid) return { ok: false, reason: "wrong_owner" };
  if (session.settled === true) return { ok: false, reason: "already_settled" };

  const sessionMode = String(session.mode || "");
  const sessionBoss = typeof session.bossId === "string" && session.bossId.length > 0 ? session.bossId : "";
  const requestedBoss = typeof opts.requestedBossId === "string" && opts.requestedBossId.length > 0
    ? opts.requestedBossId
    : "";

  if (sessionMode === "dungeon") {
    if (requestedBoss && requestedBoss !== "dungeon") {
      return { ok: false, reason: "boss_mismatch" };
    }
  } else if (sessionBoss && requestedBoss && requestedBoss !== sessionBoss) {
    return { ok: false, reason: "boss_mismatch" };
  }

  const resolvedBossId = requestedBoss || sessionBoss || (sessionMode === "dungeon" ? "dungeon" : "");
  if (opts.won) {
    const minMs = opts.minWinElapsedMs ?? PVE_MIN_WIN_ELAPSED_MS;
    const createdAtMs = session.createdAtMs;
    if (createdAtMs == null || !Number.isFinite(createdAtMs) || opts.nowMs - createdAtMs < minMs) {
      return { ok: false, reason: "too_fast" };
    }
  }
  return { ok: true, bossId: resolvedBossId };
}

export const PVE_RESOLVE_COOLDOWN_MS = 20_000;

/**
 * Enforces a minimum cooldown between PvE battle resolutions per user so scripted
 * rapid-fire calls cannot farm 30 bosses in 3 seconds.
 */
export function canResolvePvEWithCooldown(
  lastResolveMs: number | null | undefined,
  nowMs: number,
  cooldownMs = PVE_RESOLVE_COOLDOWN_MS
): boolean {
  if (lastResolveMs == null || !Number.isFinite(lastResolveMs) || lastResolveMs <= 0) {
    return true;
  }
  const elapsed = nowMs - lastResolveMs;
  if (!Number.isFinite(elapsed)) return true;
  return elapsed >= cooldownMs;
}

/**
 * Identifies terminal FCM token errors where the stored `fcmToken` should be pruned.
 */
export function isInvalidFcmTokenError(err: unknown): boolean {
  if (!err || typeof err !== "object") return false;
  const anyErr = err as { code?: unknown; errorInfo?: { code?: unknown } };
  const code = typeof anyErr.code === "string"
    ? anyErr.code
    : (typeof anyErr.errorInfo?.code === "string" ? anyErr.errorInfo.code : "");
  return (
    code === "messaging/registration-token-not-registered"
    || code === "messaging/invalid-registration-token"
  );
}

/**
 * Maps a FitRPG hero class to the dotted Firestore `stats.total*` field path
 * so server callables can atomically increment lifetime exercise totals.
 */
export function statFieldKeyForClass(cls: unknown): string | null {
  switch (cls) {
    case "Archer":
      return "stats.totalSquats";
    case "Mage":
      return "stats.totalPushups";
    case "Swordsman":
      return "stats.totalPullups";
    case "Healer":
      return "stats.totalDips";
    default:
      return null;
  }
}
