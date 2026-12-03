/** Pure helpers for FitRPG clan war matchmaking / cron (testable). */

export const CLAN_WAR_SEARCH_SECONDS = 45;
export const CLAN_WAR_ACTIVE_SECONDS = 24 * 3600;
export const CLAN_WAR_BOT_CLAN_ID = "bot_shadowfiend";
export const CLAN_WAR_BOT_CLAN_NAME = "ShadowFiend (Bot)";

export type ClanWarPhase = "searching" | "preparation" | "active" | "finished";

export interface ClanWarState {
  phase: ClanWarPhase;
  /** Unix seconds (Firestore Timestamp.seconds). */
  phaseEndsAtSeconds: number;
  opponentClanId: string | null;
  opponentClanName: string | null;
  myClanScore: number;
  opponentClanScore: number;
}

export function isBotClanId(id: string | null | undefined): boolean {
  return typeof id === "string" && id.startsWith("bot_");
}

export function buildSearchingWar(nowSeconds: number): ClanWarState {
  return {
    phase: "searching",
    phaseEndsAtSeconds: nowSeconds + CLAN_WAR_SEARCH_SECONDS,
    opponentClanId: null,
    opponentClanName: null,
    myClanScore: 0,
    opponentClanScore: 0,
  };
}

export function buildActiveWarVsOpponent(
  nowSeconds: number,
  opponentClanId: string,
  opponentClanName: string
): ClanWarState {
  return {
    phase: "active",
    phaseEndsAtSeconds: nowSeconds + CLAN_WAR_ACTIVE_SECONDS,
    opponentClanId,
    opponentClanName,
    myClanScore: 0,
    opponentClanScore: 0,
  };
}

export function buildActiveWarVsBot(nowSeconds: number): ClanWarState {
  return buildActiveWarVsOpponent(nowSeconds, CLAN_WAR_BOT_CLAN_ID, CLAN_WAR_BOT_CLAN_NAME);
}

export function shouldAssignBotAfterSearch(
  war: { phase?: string; phaseEndsAtMs?: number | null } | null | undefined,
  nowMs: number
): boolean {
  if (!war || war.phase !== "searching") return false;
  const ends = war.phaseEndsAtMs;
  if (ends == null || !Number.isFinite(ends)) return false;
  return ends <= nowMs;
}

/** Ending wars are written in the same cron batch — skip bot score increments for those docs. */
export function shouldSkipBotScoreUpdate(clanId: string, endingClanIds: Set<string>): boolean {
  return endingClanIds.has(clanId);
}

/** Convert helper state → Firestore map (caller supplies Timestamp). */
export function clanWarToFirestoreFields(
  war: ClanWarState,
  toTimestamp: (seconds: number) => unknown
): Record<string, unknown> {
  return {
    phase: war.phase,
    phaseEndsAt: toTimestamp(war.phaseEndsAtSeconds),
    opponentClanId: war.opponentClanId,
    opponentClanName: war.opponentClanName,
    myClanScore: war.myClanScore,
    opponentClanScore: war.opponentClanScore,
  };
}

/**
 * Compute bot clan score increment on a 5-minute cron tick.
 * Scales realistically with player clan size and caps so a bot war is always beatable.
 */
export function computeBotWarScoreIncrement(
  memberCount: number,
  currentBotScore: number,
  rng: () => number = Math.random
): number {
  const safeMembers = Math.max(1, Math.floor(Number(memberCount) || 1));
  const cap = Math.max(150, safeMembers * 220);
  const current = Math.max(0, Math.floor(Number(currentBotScore) || 0));
  if (current >= cap) return 0;
  if (rng() >= 0.15) return 0;
  const raw = 10 + Math.floor(rng() * 26); // 10..35
  return Math.min(raw, cap - current);
}

/**
 * Update clan trophies after a war ends, clamping at 0 so trophies never go negative.
 */
export function clampClanTrophiesAfterWar(
  currentTrophies: number,
  won: boolean,
  tied: boolean
): number {
  const base = Math.max(0, Math.floor(Number(currentTrophies) || 0));
  if (tied) return base;
  if (won) return base + 50;
  return Math.max(0, base - 25);
}

/**
 * Guards opponent `activeWar.opponentClanScore` writes so a late attack never resurrects
 * a partial `activeWar` map on a clan whose war has already been ended by `processClanWarPhases`.
 */
export function canUpdateOpponentClanWarScore(
  oppActiveWar: { phase?: unknown; opponentClanId?: unknown } | null | undefined,
  attackerClanId: string,
  scoreToAdd: number
): boolean {
  if (!Number.isFinite(scoreToAdd) || scoreToAdd <= 0) return false;
  if (!oppActiveWar || oppActiveWar.phase !== "active") return false;
  return typeof oppActiveWar.opponentClanId === "string" && oppActiveWar.opponentClanId === attackerClanId;
}

export const CLAN_WAR_ACTIVE_BATTLE_TTL_MS = 90_000;

/**
 * Determines whether an existing Clan War battle doc can be reused for `uid`
 * instead of spawning parallel active Clan War battles.
 */
export function canReuseActiveClanWarBattle(
  battle: Record<string, any> | null | undefined,
  uid: string,
  clanId: string,
  createdAtMs: number | null | undefined,
  nowMs: number,
  ttlMs = CLAN_WAR_ACTIVE_BATTLE_TTL_MS
): boolean {
  if (!battle || battle.createdByServer !== true) return false;
  if (battle.status !== "Active Combat") return false;
  if (typeof battle.clanId === "string" && battle.clanId.length > 0 && battle.clanId !== clanId) {
    return false;
  }
  const participants = Array.isArray(battle.participantUids) ? battle.participantUids : [];
  if (!participants.includes(uid)) return false;
  const claimed = (battle.clanWarAttackClaimedBy || {}) as Record<string, unknown>;
  if (claimed[uid] === true) return false;
  if (createdAtMs == null || !Number.isFinite(createdAtMs) || createdAtMs <= 0) return false;
  const age = nowMs - createdAtMs;
  return age >= 0 && age < ttlMs;
}
