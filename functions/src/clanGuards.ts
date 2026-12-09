/** Clan membership mutations. Clients do not write member lists. */

export type ClanMemberRecord = {
  id: string;
  username?: string;
  level?: number;
  characterClass?: string;
  role?: string;
  repsContributed?: number;
  joinedAtClanReps?: number;
  warAttacksUsed?: number;
  warScoreContributed?: number;
};

export type ClanMembership = {
  members: ClanMemberRecord[];
  memberIds: string[];
  leaderId: string;
  level?: number;
  totalReps?: number;
};

export const CLAN_REP_INCREMENT_MAX = 50;
export const MAX_CLAN_MEMBERS_CAP = 50;

export function maxClanMembers(level: unknown): number {
  const lv = Math.max(1, Math.floor(Number(level) || 1));
  return Math.min(MAX_CLAN_MEMBERS_CAP, 10 + (lv - 1) * 5);
}

function ids(members: ClanMemberRecord[]): string[] {
  return members.map((member) => member.id).filter((id) => id.length > 0);
}

export function addClanMember(
  clan: ClanMembership,
  member: ClanMemberRecord
):
  | { ok: true; members: ClanMemberRecord[]; memberIds: string[] }
  | { ok: false; reason: "full" | "already_member" | "bad_member" } {
  if (!member.id) return { ok: false, reason: "bad_member" };
  if (clan.members.some((existing) => existing.id === member.id)) {
    return { ok: false, reason: "already_member" };
  }
  if (clan.members.length >= maxClanMembers(clan.level)) {
    return { ok: false, reason: "full" };
  }
  const members = [...clan.members, { ...member, role: member.role || "Member" }];
  return { ok: true, members, memberIds: ids(members) };
}

export function removeClanMember(
  clan: ClanMembership,
  uid: string
):
  | { ok: true; empty: true }
  | { ok: true; empty: false; members: ClanMemberRecord[]; memberIds: string[]; leaderId: string }
  | { ok: false; reason: "not_member" } {
  if (!clan.members.some((member) => member.id === uid)) {
    return { ok: false, reason: "not_member" };
  }
  const members = clan.members.filter((member) => member.id !== uid);
  if (members.length === 0) return { ok: true, empty: true };
  let leaderId = clan.leaderId;
  if (leaderId === uid || !members.some((member) => member.id === leaderId)) {
    leaderId = members[0].id;
    members[0] = { ...members[0], role: "Leader" };
  }
  return { ok: true, empty: false, members, memberIds: ids(members), leaderId };
}

export function kickClanMember(
  clan: ClanMembership,
  leaderUid: string,
  targetUid: string
): ReturnType<typeof removeClanMember> | { ok: false; reason: "not_leader" | "not_target" | "cannot_kick_leader" } {
  if (clan.leaderId !== leaderUid) return { ok: false, reason: "not_leader" };
  if (!targetUid || targetUid === leaderUid) return { ok: false, reason: "cannot_kick_leader" };
  if (!clan.members.some((member) => member.id === targetUid)) {
    return { ok: false, reason: "not_target" };
  }
  return removeClanMember(clan, targetUid);
}

export function setClanRole(
  clan: ClanMembership,
  leaderUid: string,
  targetUid: string,
  role: string
):
  | { ok: true; members: ClanMemberRecord[]; leaderId: string }
  | { ok: false; reason: "not_leader" | "not_target" | "bad_role" } {
  if (clan.leaderId !== leaderUid) return { ok: false, reason: "not_leader" };
  if (!["Leader", "Officer", "Member"].includes(role)) return { ok: false, reason: "bad_role" };
  if (targetUid === leaderUid && role !== "Leader") return { ok: false, reason: "bad_role" };
  const index = clan.members.findIndex((member) => member.id === targetUid);
  if (index < 0) return { ok: false, reason: "not_target" };
  const members = clan.members.map((member) => ({ ...member }));
  if (role === "Leader") {
    members.forEach((member, i) => {
      if (member.role === "Leader") members[i] = { ...member, role: "Member" };
    });
    members[index] = { ...members[index], role: "Leader" };
    return { ok: true, members, leaderId: targetUid };
  }
  members[index] = { ...members[index], role };
  return { ok: true, members, leaderId: clan.leaderId };
}

export function addMemberReps(
  clan: ClanMembership,
  uid: string,
  reps: unknown
):
  | { ok: true; totalReps: number; members: ClanMemberRecord[] }
  | { ok: false; reason: "not_member" | "bad_reps" } {
  const amount = Math.floor(Number(reps));
  if (!Number.isFinite(amount) || amount < 1 || amount > CLAN_REP_INCREMENT_MAX) {
    return { ok: false, reason: "bad_reps" };
  }
  const index = clan.members.findIndex((member) => member.id === uid);
  if (index < 0) return { ok: false, reason: "not_member" };
  const members = clan.members.map((member) => ({ ...member }));
  members[index] = {
    ...members[index],
    repsContributed: Math.max(0, Math.floor(Number(members[index].repsContributed) || 0)) + amount,
  };
  return {
    ok: true,
    totalReps: Math.max(0, Math.floor(Number(clan.totalReps) || 0)) + amount,
    members,
  };
}
