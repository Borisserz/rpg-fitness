import { isBotId } from "./battleStrike";

/**
 * Pure helpers for FitRPG matchmaking / team invite acceptance (unit-testable).
 */

export type TeamPlayer = { id: string; [key: string]: unknown };

export function mergeTeamGuests(
  currentTeam: TeamPlayer[],
  guests: TeamPlayer[],
  maxSize = 3
): { ok: boolean; team: TeamPlayer[]; reason?: string } {
  const team = Array.isArray(currentTeam) ? [...currentTeam] : [];
  const existingIds = new Set(team.map((p) => p?.id).filter(Boolean));
  const newGuests = (guests || []).filter((g) => g && g.id && !existingIds.has(g.id as string));
  if (team.length + newGuests.length > maxSize) {
    return { ok: false, team, reason: "team_full" };
  }
  team.push(...newGuests);
  return { ok: true, team };
}

/** Lobby invite accept: caller must be pending invitee (or already in guests payload). */
export function canAcceptLobbyInvite(params: {
  ticketStatus?: string;
  pendingInvites?: string[];
  callerUid: string;
  guests: TeamPlayer[];
}): { ok: boolean; reason?: string } {
  const { ticketStatus, pendingInvites = [], callerUid, guests } = params;
  if (ticketStatus !== "searchingTeammates") {
    return { ok: false, reason: "bad_status" };
  }
  const callerInGuests = guests.some((g) => g && g.id === callerUid);
  if (!callerInGuests) {
    return { ok: false, reason: "caller_not_guest" };
  }
  if (!pendingInvites.includes(callerUid)) {
    // Queue join (open searchingTeammates) still allowed without pending invite.
    return { ok: true };
  }
  return { ok: true };
}

/** True when acceptor should be treated as lobby invitee (must be in pendingInvites). */
export function isLobbyInviteAccept(pendingInvites: string[] | undefined, callerUid: string): boolean {
  return Array.isArray(pendingInvites) && pendingInvites.includes(callerUid);
}

export function requireMyTicketId(myTicketId: unknown, opponentTicketId: unknown): {
  ok: boolean;
  myTicketId?: string;
  opponentTicketId?: string;
  reason?: string;
} {
  if (typeof opponentTicketId !== "string" || !opponentTicketId) {
    return { ok: false, reason: "missing_opponent" };
  }
  if (typeof myTicketId !== "string" || !myTicketId) {
    return { ok: false, reason: "missing_my_ticket" };
  }
  if (opponentTicketId === myTicketId) {
    return { ok: false, reason: "same_ticket" };
  }
  return { ok: true, myTicketId, opponentTicketId };
}

/**
 * Returns true if two matchmaking/battle teams share ANY human UID (ignoring bot entries).
 */
export function hasOverlappingTeamMembers(
  teamA: ReadonlyArray<{ id?: unknown; isBot?: unknown }> | null | undefined,
  teamB: ReadonlyArray<{ id?: unknown; isBot?: unknown }> | null | undefined,
  extraIdsA: ReadonlyArray<unknown> = [],
  extraIdsB: ReadonlyArray<unknown> = []
): boolean {
  const collectHumans = (
    team: ReadonlyArray<{ id?: unknown; isBot?: unknown }> | null | undefined,
    extras: ReadonlyArray<unknown>
  ): Set<string> => {
    const ids = new Set<string>();
    for (const member of team || []) {
      if (!member || member.isBot === true) continue;
      if (typeof member.id === "string" && member.id.length > 0 && !isBotId(member.id)) {
        ids.add(member.id);
      }
    }
    for (const id of extras) {
      if (typeof id === "string" && id.length > 0 && !isBotId(id)) {
        ids.add(id);
      }
    }
    return ids;
  };

  const setA = collectHumans(teamA, extraIdsA);
  const setB = collectHumans(teamB, extraIdsB);
  for (const id of setA) {
    if (setB.has(id)) return true;
  }
  return false;
}

/**
 * Validates that two matchmaking tickets can legally pair in `matchWithOpponent`:
 * - both must be `searchingOpponent`
 * - caller must own `myTicket` and cannot match against themselves
 * - `teamType` must match when both tickets declare one (prevents 1v1 vs 3v3 mismatch)
 * - teams must not share any human UID (prevents 3v3 cross-team duplicate UID exploit)
 */
export function canMatchTickets(
  myTicket: { status?: unknown; uid?: unknown; teamType?: unknown; team?: ReadonlyArray<{ id?: unknown; isBot?: unknown }> } | null | undefined,
  oppTicket: { status?: unknown; uid?: unknown; teamType?: unknown; team?: ReadonlyArray<{ id?: unknown; isBot?: unknown }> } | null | undefined,
  callerUid: string
): { ok: boolean; reason?: string } {
  if (!myTicket || !oppTicket) return { ok: false, reason: "missing_ticket" };
  if (myTicket.status !== "searchingOpponent" || oppTicket.status !== "searchingOpponent") {
    return { ok: false, reason: "not_searching" };
  }
  if (myTicket.uid !== callerUid) return { ok: false, reason: "not_ticket_owner" };
  if (typeof oppTicket.uid !== "string" || !oppTicket.uid || oppTicket.uid === callerUid) {
    return { ok: false, reason: "self_match" };
  }
  if (myTicket.teamType && oppTicket.teamType && myTicket.teamType !== oppTicket.teamType) {
    return { ok: false, reason: "team_type_mismatch" };
  }
  if (
    hasOverlappingTeamMembers(
      Array.isArray(myTicket.team) ? myTicket.team : [],
      Array.isArray(oppTicket.team) ? oppTicket.team : [],
      [myTicket.uid],
      [oppTicket.uid]
    )
  ) {
    return { ok: false, reason: "overlapping_team_members" };
  }
  return { ok: true };
}

const VALID_MEMBER_ID_RE = /^[A-Za-z0-9_-]{1,128}$/;

/**
 * Enforces team-size caps and membership rules on raw matchmaking ticket `team` arrays:
 * - 1v1 tickets are strictly capped to the ticket owner (1 entry; no foreign UIDs or extra bots)
 * - 3v3 tickets always place `ownerUid` first, drop synthetic `friend_*` stubs, deduplicate, and cap at 3
 */
export function sanitizeMatchmakingTeamEntries(
  rawTeam: unknown,
  ownerUid: string,
  teamType: unknown
): TeamPlayer[] {
  const typeStr = String(teamType || "1v1 Duel").toLowerCase();
  const is3v3 = typeStr.includes("3v3");
  const maxSize = is3v3 ? 3 : 1;
  const entries = Array.isArray(rawTeam) ? (rawTeam as TeamPlayer[]) : [];

  const ownerEntry = entries.find((m) => m && m.id === ownerUid) || { id: ownerUid };
  if (!is3v3) {
    return [ownerEntry];
  }

  const out: TeamPlayer[] = [ownerEntry];
  const seen = new Set<string>([ownerUid]);
  for (const member of entries) {
    if (out.length >= maxSize) break;
    if (!member || typeof member.id !== "string") continue;
    const id = member.id;
    if (seen.has(id) || id.startsWith("friend_") || !VALID_MEMBER_ID_RE.test(id)) continue;
    seen.add(id);
    out.push(member);
  }
  return out;
}

export const MATCHMAKING_PUSH_COOLDOWN_MS = 60_000;

/**
 * Per-creator cooldown guard for `onMatchmakingTicketCreated` push/in-app fanout.
 * Blocks rapid create/delete matchmaking ticket loops from spamming friends or clan members.
 */
export function isMatchmakingPushAllowed(
  lastPushAtMs: unknown,
  nowMs: number = Date.now(),
  cooldownMs: number = MATCHMAKING_PUSH_COOLDOWN_MS
): boolean {
  const prev = Number(lastPushAtMs);
  if (!Number.isFinite(prev) || prev <= 0) return true;
  const elapsed = nowMs - prev;
  if (elapsed < 0) return false;
  return elapsed >= cooldownMs;
}
