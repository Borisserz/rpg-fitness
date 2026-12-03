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
 * Validates that two matchmaking tickets can legally pair in `matchWithOpponent`:
 * - both must be `searchingOpponent`
 * - caller must own `myTicket` and cannot match against themselves
 * - `teamType` must match when both tickets declare one (prevents 1v1 vs 3v3 mismatch)
 */
export function canMatchTickets(
  myTicket: { status?: unknown; uid?: unknown; teamType?: unknown } | null | undefined,
  oppTicket: { status?: unknown; uid?: unknown; teamType?: unknown } | null | undefined,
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
