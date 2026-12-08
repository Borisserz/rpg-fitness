import { computeConstellationBonuses } from "./constellationCatalog";
import { computeEffectiveCombatPower, isItemAllowedForClass, PVE_GOLD_CAP } from "./economyHelpers";

/**
 * Pure helpers for PvP battle participation / outcome (unit-testable).
 */

export type BattleTeamPlayer = { id?: string; health?: number; reps?: number };

export function teamPlayerIds(team: BattleTeamPlayer[] | undefined | null): string[] {
  return (team || []).map((p) => p?.id).filter((id): id is string => typeof id === "string" && id.length > 0);
}

export function participantUidsFromTeams(
  localTeam: BattleTeamPlayer[] | undefined | null,
  opponentTeam: BattleTeamPlayer[] | undefined | null
): string[] {
  return Array.from(new Set([...teamPlayerIds(localTeam), ...teamPlayerIds(opponentTeam)]));
}

export function isBattleParticipant(
  battle: { localTeam?: BattleTeamPlayer[]; opponentTeam?: BattleTeamPlayer[]; participantUids?: string[] },
  uid: string
): boolean {
  if (Array.isArray(battle.participantUids) && battle.participantUids.includes(uid)) return true;
  return teamPlayerIds(battle.localTeam).includes(uid) || teamPlayerIds(battle.opponentTeam).includes(uid);
}

function teamAlive(team: BattleTeamPlayer[]): boolean {
  return team.some((p) => (p.health ?? 0) > 0);
}

function teamReps(team: BattleTeamPlayer[]): number {
  return team.reduce((sum, p) => sum + (Number(p.reps) || 0), 0);
}

function teamHp(team: BattleTeamPlayer[]): number {
  return team.reduce((sum, p) => sum + (Number(p.health) || 0), 0);
}

/**
 * Server-authoritative PvP winner. Ignores client winnerId.
 * Honors surrenderedBy when the surrendering uid is a participant.
 */
export function derivePvpWinnerId(battle: {
  localTeam?: BattleTeamPlayer[];
  opponentTeam?: BattleTeamPlayer[];
  surrenderedBy?: string | null;
}): string {
  const local = battle.localTeam || [];
  const opp = battle.opponentTeam || [];
  const localIds = teamPlayerIds(local);
  const oppIds = teamPlayerIds(opp);

  const surrenderedBy = battle.surrenderedBy;
  if (typeof surrenderedBy === "string" && surrenderedBy.length > 0) {
    if (localIds.includes(surrenderedBy)) return oppIds[0] || "draw";
    if (oppIds.includes(surrenderedBy)) return localIds[0] || "draw";
  }

  const myAlive = teamAlive(local);
  const oppAlive = teamAlive(opp);

  if (!oppAlive && myAlive) return localIds[0] || "draw";
  if (!myAlive && oppAlive) return oppIds[0] || "draw";
  if (!myAlive && !oppAlive) return "draw";

  const myReps = teamReps(local);
  const oppReps = teamReps(opp);
  if (myReps > oppReps) return localIds[0] || "draw";
  if (oppReps > myReps) return oppIds[0] || "draw";

  const myHP = teamHp(local);
  const oppHP = teamHp(opp);
  if (myHP > oppHP) return localIds[0] || "draw";
  if (oppHP > myHP) return oppIds[0] || "draw";
  return "draw";
}

/**
 * Resolves the authoritative PvP winner while locking an already-settled winnerId so a winning
 * player cannot write `surrenderedBy` after settling to flip the outcome and duplicate WIN rewards.
 */
export function resolveLockedPvpWinnerId(
  battle: {
    localTeam?: BattleTeamPlayer[];
    opponentTeam?: BattleTeamPlayer[];
    surrenderedBy?: string | null;
    winnerId?: string | null;
  },
  settled: Record<string, unknown> | undefined | null
): string {
  const hasSettled = settled != null && Object.keys(settled).length > 0;
  if (hasSettled && typeof battle.winnerId === "string" && battle.winnerId.length > 0) {
    return battle.winnerId;
  }
  return derivePvpWinnerId(battle);
}

/** Public player fields safe to return from search / leaderboards. */
export const PUBLIC_PLAYER_FIELDS = [
  "username",
  "selectedClass",
  "avatarName",
  "currentLevel",
  "pvpTrophies",
  "classTrophies",
  "pvpWins",
  "stats",
  "progressions",
] as const;

export function stripUserForPublic(
  data: Record<string, any> | undefined | null,
  canonicalId?: string
): Record<string, any> {
  if (!data) return {};
  const out: Record<string, any> = {};
  for (const key of PUBLIC_PLAYER_FIELDS) {
    if (key in data) out[key] = data[key];
  }
  if (typeof out.avatarName === "string") {
    out.avatarName = out.avatarName.slice(0, 64);
  }
  if (canonicalId) {
    out.id = canonicalId;
  } else if (data.id) {
    out.id = data.id;
  }
  const lastActiveMs = typeof data.lastActive?.toMillis === "function"
    ? data.lastActive.toMillis()
    : (typeof data.lastActive === "number" && Number.isFinite(data.lastActive) ? data.lastActive : null);
  if (lastActiveMs && lastActiveMs > 0) {
    out.lastActiveMs = lastActiveMs;
  }
  return out;
}

export const ACTIVITY_REASON_ALLOWLIST = new Set([
  "training",
  "workout",
  "free_training",
  "quest",
  "daily_quest",
  "health",
  "health_sync",
  "dungeon",
  "story",
  "practice",
  "activity",
  "rep_log",
]);

export function isAllowedActivityReason(reason: unknown): boolean {
  const r = String(reason || "activity").toLowerCase().slice(0, 40);
  return ACTIVITY_REASON_ALLOWLIST.has(r) || r.startsWith("quest_");
}

export const PVP_MIN_SETTLE_ELAPSED_MS = 55_000;

/** Canonical battle `type` matching Swift `BattleType.clanWar.rawValue`. */
export const CLAN_WAR_BATTLE_TYPE = "Clan War Battle";

export function isClanWarBattleType(type: unknown): boolean {
  return type === CLAN_WAR_BATTLE_TYPE || type === "Clan War";
}

const DOC_ID_RE = /^[A-Za-z0-9_-]{1,128}$/;

export function isValidDocId(raw: unknown): raw is string {
  return typeof raw === "string" && DOC_ID_RE.test(raw);
}

export function isBattleWiped(
  localTeam: BattleTeamPlayer[] | undefined | null,
  opponentTeam: BattleTeamPlayer[] | undefined | null
): boolean {
  const local = localTeam || [];
  const opp = opponentTeam || [];
  return local.length > 0 && opp.length > 0 && (!teamAlive(local) || !teamAlive(opp));
}

export function resolveActiveClassLevel(userData: Record<string, any> | undefined | null): number {
  const rawClass = typeof userData?.selectedClass === "string" ? userData.selectedClass : "";
  const progLevel = rawClass ? Number(userData?.progressions?.[rawClass]?.level) : NaN;
  const rawLevel = Number.isFinite(progLevel) && progLevel >= 1
    ? progLevel
    : Number(userData?.currentLevel);
  return Number.isFinite(rawLevel) && rawLevel >= 1 ? Math.min(999, Math.floor(rawLevel)) : 1;
}

export function computePvpMaxHealth(level: unknown, combatPower: unknown, bonusMaxHP: unknown = 0): number {
  const lv = Number.isFinite(Number(level)) && Number(level) >= 1 ? Math.min(999, Math.floor(Number(level))) : 1;
  const cp = Number.isFinite(Number(combatPower)) && Number(combatPower) > 0 ? Math.floor(Number(combatPower)) : 100;
  const bonus = Number.isFinite(Number(bonusMaxHP)) && Number(bonusMaxHP) > 0 ? Math.min(150, Math.floor(Number(bonusMaxHP))) : 0;
  return Math.round(140 + lv * 15 + Math.floor(cp * 0.25) + bonus);
}

export function computeServerBotHealth(hostLevel: unknown, hostCombatPower?: unknown): number {
  const raw = Number(hostLevel);
  const lv = Number.isFinite(raw) && raw >= 1 ? Math.floor(raw) : 1;
  const cp = Number(hostCombatPower);
  if (Number.isFinite(cp) && cp > 0) {
    return Math.min(3000, Math.max(180, computePvpMaxHealth(lv, cp, 0)));
  }
  return Math.min(500, Math.max(110, 100 + lv * 10));
}

export const EARLY_SURRENDER_MIN_ELAPSED_MS = 15_000;
export const EARLY_SURRENDER_MIN_STRIKES = 3;

/**
 * Anti-win-trade guard: detects instant/early surrenders (< 15s OR < 3 total strikes)
 * so players cannot farm free XP/Gold/Trophies via 1-second surrenders or by surrendering
 * immediately and waiting >= 15s before calling resolvePvPBattle.
 * Once `battle.earlySurrender === true` is persisted, returns true symmetrically for all participants.
 */
export function isEarlyWinTradeSurrender(
  battle: {
    earlySurrender?: boolean | null;
    surrenderedBy?: string | null;
    createdAtMs?: number | null;
    strikeCounts?: Record<string, unknown> | null;
    localTeam?: BattleTeamPlayer[];
    opponentTeam?: BattleTeamPlayer[];
  },
  nowMs: number = Date.now()
): boolean {
  if (battle.earlySurrender === true) {
    return true;
  }
  if (typeof battle.surrenderedBy !== "string" || battle.surrenderedBy.length === 0) {
    return false;
  }
  let strikeCountSum = 0;
  if (battle.strikeCounts && typeof battle.strikeCounts === "object") {
    for (const val of Object.values(battle.strikeCounts)) {
      const n = Math.floor(Number(val) || 0);
      if (n > 0) strikeCountSum += n;
    }
  }
  const totalReps = teamReps(battle.localTeam || []) + teamReps(battle.opponentTeam || []);
  const totalStrikes = Math.max(strikeCountSum, totalReps);
  if (totalStrikes < EARLY_SURRENDER_MIN_STRIKES) {
    return true;
  }
  if (battle.createdAtMs != null && Number.isFinite(battle.createdAtMs)) {
    const elapsed = nowMs - battle.createdAtMs;
    if (elapsed < EARLY_SURRENDER_MIN_ELAPSED_MS) {
      return true;
    }
  }
  return false;
}

/**
 * Validates whether `matchWithOpponent` may reuse an existing battle doc referenced by a ticket.
 * Only an unstamped `"Searching..."` lobby battle owned by `ownerUid` may be reused; otherwise
 * a fresh UUID battle ID must be allocated.
 */
export function canReuseMatchmakingBattle(
  existingBattle: Record<string, any> | undefined | null,
  ownerUid: string
): boolean {
  if (!existingBattle) return false;
  if (existingBattle.createdByServer === true) return false;
  if (String(existingBattle.status || "") !== "Searching...") return false;
  return isBattleParticipant(existingBattle, ownerUid);
}

/**
 * Anti-cheat gate for PvP battle settlement.
 * Prevents clients from patching status='Finished' 2 seconds into a match to farm wins.
 * Settlement is allowed when:
 * - a player surrendered, OR
 * - one side has been wiped (0 HP), OR
 * - at least 55s have elapsed since battle creation (even while status is still Active Combat,
 *   because server-stamped battles disallow client status writes), OR
 * - legacy unstamped battle without createdAtMs has status Finished/completed.
 */
export function canSettlePvPBattle(
  battle: {
    status?: string | null;
    localTeam?: BattleTeamPlayer[];
    opponentTeam?: BattleTeamPlayer[];
    surrenderedBy?: string | null;
    createdAtMs?: number | null;
  },
  nowMs: number = Date.now()
): boolean {
  if (typeof battle.surrenderedBy === "string" && battle.surrenderedBy.length > 0) {
    return true;
  }
  const local = battle.localTeam || [];
  const opp = battle.opponentTeam || [];
  if (local.length > 0 && opp.length > 0 && (!teamAlive(local) || !teamAlive(opp))) {
    return true;
  }
  const status = String(battle.status || "").toLowerCase();
  const statusDone = status === "finished" || status === "completed";
  if (battle.createdAtMs != null && Number.isFinite(battle.createdAtMs)) {
    return nowMs - battle.createdAtMs >= PVP_MIN_SETTLE_ELAPSED_MS;
  }
  return statusDone;
}

export function normalizePvpBattleType(isTeam3v3: boolean): "3v3 Team Battle" | "1v1 Duel" {
  return isTeam3v3 ? "3v3 Team Battle" : "1v1 Duel";
}

/**
 * Decides whether `triggerOpponentBotFallback` may reuse an existing battle doc referenced by
 * `ticket.battleId` (e.g. a host's unstamped 3v3 Searching lobby) or MUST allocate a fresh battle ID.
 * Blocks loss-dodging/re-settlement overwrites of active/finished server-stamped battles and cross-player hijacks.
 */
export function resolveBotFallbackBattleTarget(
  existingBattle: Record<string, any> | undefined | null,
  uid: string
): { reuseExisting: boolean } {
  if (!existingBattle) return { reuseExisting: true };
  if (existingBattle.createdByServer === true) return { reuseExisting: false };
  const status = String(existingBattle.status || "");
  if (status !== "Searching...") return { reuseExisting: false };
  if (!isBattleParticipant(existingBattle, uid)) return { reuseExisting: false };
  return { reuseExisting: true };
}

/**
 * Build a server-authoritative battle participant entry from the user's Firestore doc.
 * Ignores client-supplied HP/maxHealth/reps to block 999999-HP and pre-filled-reps exploits.
 * Uses active `progressions[selectedClass].level` first so switching to a lower-level alt class
 * doesn't spawn higher-level HP or bots.
 */
export function sanitizeBattlePlayerFromUser(
  uid: string,
  userData: Record<string, any> | undefined | null,
  fallback?: Record<string, any> | null
): {
  id: string;
  name: string;
  characterClass: string;
  avatarName: string;
  health: number;
  maxHealth: number;
  damageReduction: number;
  reps: number;
  isBot: boolean;
  [key: string]: any;
} {
  const rawClass = String(userData?.selectedClass || fallback?.characterClass || "Swordsman");
  const validClasses = new Set(["Archer", "Mage", "Swordsman", "Healer"]);
  const characterClass = validClasses.has(rawClass) ? rawClass : "Swordsman";
  const progLevel = Number(userData?.progressions?.[characterClass]?.level);
  const rawLevel = Number.isFinite(progLevel) && progLevel >= 1
    ? progLevel
    : Number(userData?.currentLevel);
  const level = Number.isFinite(rawLevel) && rawLevel >= 1 ? Math.min(999, Math.floor(rawLevel)) : 1;
  const combatPower = computeEffectiveCombatPower({
    ...(userData || {}),
    selectedClass: characterClass,
    currentLevel: level,
  });
  const constellationBonuses = computeConstellationBonuses(
    characterClass,
    userData?.unlockedConstellationIds
  );
  const maxHealth = computePvpMaxHealth(level, combatPower, constellationBonuses.bonusMaxHP);
  const rawName = String(userData?.username || fallback?.name || "Hero").trim().slice(0, 32);
  const name = rawName.length > 0 ? rawName : "Hero";
  const avatarName = String(userData?.avatarName || fallback?.avatarName || "").slice(0, 64);

  return {
    ...(fallback || {}),
    id: uid,
    name,
    characterClass,
    avatarName,
    health: maxHealth,
    maxHealth,
    damageReduction: constellationBonuses.damageReduction,
    reps: 0,
    isBot: false,
  };
}

export const PVE_DUPLICATE_LOOT_GOLD_BONUS = 25;

/**
 * Computes a small capped gold bonus when a PvE loot chest rolls an item but the player
 * already owns every item in the loot pool, clamped to `PVE_GOLD_CAP`.
 */
export function computeDuplicateLootBonusGold(
  baseGold: number,
  goldCap: number = PVE_GOLD_CAP,
  bonus: number = PVE_DUPLICATE_LOOT_GOLD_BONUS
): number {
  const safeBase = Math.max(0, Math.floor(Number(baseGold) || 0));
  const safeCap = Math.max(0, Math.floor(Number(goldCap) || 0));
  const safeBonus = Math.max(0, Math.floor(Number(bonus) || 0));
  return Math.max(0, Math.min(safeBonus, safeCap - safeBase));
}

/**
 * Picks an unowned PvE loot item matching the rolled rarity filter, preferring
 * class-compatible unowned items (`isItemAllowedForClass`) when `selectedClass` is provided
 * before falling back to other unowned items, or returning null when all pool items are owned.
 */
export function pickUnownedLootDrop(
  possibleLoot: readonly string[],
  rarityFilter: string,
  ownedIds: readonly string[] | undefined | null,
  rng: () => number = Math.random,
  selectedClass?: string | null
): string | null {
  const owned = new Set((ownedIds || []).filter((id): id is string => typeof id === "string" && id.length > 0));
  const unownedAll = possibleLoot.filter((id) => !owned.has(id));
  if (unownedAll.length === 0) return null;

  const unownedInRarity = unownedAll.filter((id) => id.includes(rarityFilter));
  let candidates: string[];
  if (selectedClass && selectedClass.length > 0) {
    const classInRarity = unownedInRarity.filter((id) => isItemAllowedForClass(id, selectedClass));
    if (classInRarity.length > 0) {
      candidates = classInRarity;
    } else if (unownedInRarity.length > 0) {
      candidates = unownedInRarity;
    } else {
      const classAny = unownedAll.filter((id) => isItemAllowedForClass(id, selectedClass));
      candidates = classAny.length > 0 ? classAny : unownedAll;
    }
  } else {
    candidates = unownedInRarity.length > 0 ? unownedInRarity : unownedAll;
  }

  const raw = rng();
  const normalized = Number.isFinite(raw) ? Math.min(0.999999999, Math.max(0, raw)) : 0;
  return candidates[Math.floor(normalized * candidates.length)];
}

/** Total exercise reps summed across all 4 exercise counters. */
export function totalPlayerReps(player: Record<string, any> | undefined | null): number {
  const s = player?.stats;
  if (!s || typeof s !== "object") return 0;
  return (
    Math.max(0, Math.floor(Number(s.totalSquats) || 0)) +
    Math.max(0, Math.floor(Number(s.totalPushups) || 0)) +
    Math.max(0, Math.floor(Number(s.totalPullups) || 0)) +
    Math.max(0, Math.floor(Number(s.totalDips) || 0))
  );
}

/** Maximum level across `currentLevel` and all class progressions (matches Global display). */
export function effectiveGlobalLevel(player: Record<string, any> | undefined | null): number {
  let maxLvl = Math.max(1, Math.floor(Number(player?.currentLevel) || 1));
  const progs = player?.progressions;
  if (progs && typeof progs === "object") {
    for (const val of Object.values(progs)) {
      const lvl = Math.floor(Number((val as any)?.level) || 0);
      if (lvl > maxLvl) maxLvl = lvl;
    }
  }
  return maxLvl;
}

/** Per-class trophy count with legacy `pvpTrophies` fallback when `classTrophies[cls]` is absent on the active class. */
export function effectiveClassTrophies(
  player: Record<string, any> | undefined | null,
  cls: string
): number {
  const map = player?.classTrophies;
  if (map && typeof map === "object" && cls in map && Number.isFinite(Number(map[cls]))) {
    return Math.max(0, Math.floor(Number(map[cls])));
  }
  if (player?.selectedClass === cls) {
    return Math.max(0, Math.floor(Number(player?.pvpTrophies) || 0));
  }
  return 0;
}

/** Deterministic global leaderboard sort: max level -> total reps -> pvpTrophies -> id. */
export function sortGlobalLeaderboard<T extends Record<string, any>>(players: readonly T[]): T[] {
  return [...players].sort((a, b) => {
    const lvlDiff = effectiveGlobalLevel(b) - effectiveGlobalLevel(a);
    if (lvlDiff !== 0) return lvlDiff;
    const repsDiff = totalPlayerReps(b) - totalPlayerReps(a);
    if (repsDiff !== 0) return repsDiff;
    const trophyDiff = (Number(b.pvpTrophies) || 0) - (Number(a.pvpTrophies) || 0);
    if (trophyDiff !== 0) return trophyDiff;
    return String(a.id || "").localeCompare(String(b.id || ""));
  });
}

/** Deterministic PvP 1v1 leaderboard sort: pvpTrophies -> pvpWins -> max level -> id. */
export function sortPvpLeaderboard<T extends Record<string, any>>(players: readonly T[]): T[] {
  return [...players].sort((a, b) => {
    const trophyDiff = (Number(b.pvpTrophies) || 0) - (Number(a.pvpTrophies) || 0);
    if (trophyDiff !== 0) return trophyDiff;
    const winsDiff = (Number(b.pvpWins) || 0) - (Number(a.pvpWins) || 0);
    if (winsDiff !== 0) return winsDiff;
    const lvlDiff = effectiveGlobalLevel(b) - effectiveGlobalLevel(a);
    if (lvlDiff !== 0) return lvlDiff;
    return String(a.id || "").localeCompare(String(b.id || ""));
  });
}

/** Deterministic per-class leaderboard sort: classTrophies -> class level -> class reps -> id. */
export function sortClassLeaderboard<T extends Record<string, any>>(
  players: readonly T[],
  cls: string
): T[] {
  return [...players].sort((a, b) => {
    const trophyDiff = effectiveClassTrophies(b, cls) - effectiveClassTrophies(a, cls);
    if (trophyDiff !== 0) return trophyDiff;
    const aProg = a?.progressions?.[cls] || {};
    const bProg = b?.progressions?.[cls] || {};
    const lvlDiff = (Number(bProg.level) || 1) - (Number(aProg.level) || 1);
    if (lvlDiff !== 0) return lvlDiff;
    const repsDiff = (Number(bProg.totalReps) || 0) - (Number(aProg.totalReps) || 0);
    if (repsDiff !== 0) return repsDiff;
    return String(a.id || "").localeCompare(String(b.id || ""));
  });
}

/**
 * Merges and deduplicates multiple leaderboard candidate scans by player UID (`id`),
 * preserving first-seen entries and skipping records without a valid string `id`.
 */
export function mergeLeaderboardPlayers<T extends Record<string, any>>(
  ...scans: Array<readonly T[] | null | undefined>
): T[] {
  const seen = new Set<string>();
  const merged: T[] = [];
  for (const scan of scans) {
    if (!Array.isArray(scan)) continue;
    for (const player of scan) {
      const id = typeof player?.id === "string" ? player.id : "";
      if (!id || seen.has(id)) continue;
      seen.add(id);
      merged.push(player);
    }
  }
  return merged;
}
