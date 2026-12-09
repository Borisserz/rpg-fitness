import { FITRPG_USER_FIELD_KEYS, isItemAllowedForClass } from "./economyHelpers";
import { isFitRPGClass, validateHeroName } from "./ugcText";

export const STARTER_OWNED_EQUIPMENT_IDS = [
  "w_arch_1",
  "a_arch_1",
  "w_mage_1",
  "a_mage_1",
  "w_swor_1",
  "a_swor_1",
  "w_heal_1",
  "a_heal_1",
] as const;

const STARTER_LOADOUT: Record<
  string,
  { weaponId: string; armorId: string; avatarName: string }
> = {
  Archer: { weaponId: "w_arch_1", armorId: "a_arch_1", avatarName: "avatar_archer" },
  Mage: { weaponId: "w_mage_1", armorId: "a_mage_1", avatarName: "avatar_mage" },
  Swordsman: { weaponId: "w_swor_1", armorId: "a_swor_1", avatarName: "avatar_knight" },
  Healer: { weaponId: "w_heal_1", armorId: "a_heal_1", avatarName: "avatar_healer" },
};

/**
 * Strict allowlist of fields FitRPG writes on the shared users/{uid} document.
 * Any field outside this set is treated as belonging to a sibling ecosystem app.
 */
export const FITRPG_DOC_KEYS = new Set<string>([
  "id",
  ...FITRPG_USER_FIELD_KEYS,
  "unlockedConstellationIds",
  "currentStreak",
  "bestStreak",
  "lastWorkoutDate",
  "fitrpgDeletedAt",
  "fitrpgReportCount",
  "fitrpgReportHourKey",
  "fitrpgReportHourCount",
  "fitrpgModerationStatus",
  "pendingWorldBossXp",
  "worldBossAttackCount",
  "worldBossAttackWindowStart",
  "pveResolveCount",
  "pveResolveWindowStart",
  "lastPvEResolveAt",
  "pvpResolveCount",
  "pvpResolveWindowStart",
  "activityRewardCount",
  "activityRewardWindowStart",
  "lastActivityRewardReason",
  "lastEnergyRegenAt",
  "pendingEnergyCharges",
  "clanRepsCount",
  "clanRepsWindowStart",
  "fitrpgHeroInitializedAt",
]);

// `blocked` is shared with WorkoutTracker — NEVER treat it as FitRPG-only.
// FitRPG uses its own isolated `fitrpg_blocked` subcollection + `notifications`.
const FITRPG_ONLY_SUBS = new Set(["notifications", "fitrpg_blocked"]);

/** Returns true only when `users/{uid}` actually contains a FitRPG hero profile. */
export function hasFitRPGHeroData(data: Record<string, unknown> | undefined | null): boolean {
  if (!data) return false;
  return (
    isFitRPGClass(data.selectedClass)
    || Boolean(data.fitrpgHeroInitializedAt)
    || (Array.isArray(data.ownedEquipmentIds) && data.ownedEquipmentIds.length > 0)
  );
}

/**
 * Auth.user.delete() is safe ONLY when:
 * - has no external sibling-app collection documents (Yoga, Autora, Wardrobe, Workout, Food AI usage),
 * - has no non-FitRPG subcollections under users/{uid},
 * - AND either:
 *   - users/{uid} exists with a FitRPG hero and EVERY field is in the strict FITRPG_DOC_KEYS allowlist, OR
 *   - users/{uid} does NOT exist (crash-retry after Firestore wipe with SIWA deferAuthDelete: true)
 *     and there are zero sibling subcollections / external sibling docs.
 */
export function fitrpgAuthDeleteSafe(
  keys: string[],
  subcollections: string[],
  selectedClass: unknown,
  hasExternalSiblingData = false,
  userDocExists = true
): boolean {
  if (hasExternalSiblingData) return false;
  if (subcollections.some((name) => !FITRPG_ONLY_SUBS.has(name))) return false;
  if (!userDocExists) {
    return keys.length === 0;
  }
  if (!isFitRPGClass(selectedClass)) return false;
  for (const key of keys) {
    if (!FITRPG_DOC_KEYS.has(key)) return false;
  }
  return true;
}

/**
 * Deletes Firebase Auth on the server only when the account is FitRPG-only AND
 * the client has not requested deferral (e.g. Sign in with Apple token revocation
 * must execute while `Auth.auth().currentUser` is still live).
 */
export function shouldDeleteAuthOnServer(
  authDeleteSafe: boolean,
  deferAuthDelete: unknown
): boolean {
  return authDeleteSafe && deferAuthDelete !== true;
}

/**
 * Fields to delete from users/{uid} during FitRPG-scoped account cleanup.
 * Preserves shared `fcmToken` whenever the account is shared with another app.
 */
export function fitrpgCleanupFieldNames(authDeleteSafe: boolean): string[] {
  const fields: string[] = [];
  for (const key of FITRPG_DOC_KEYS) {
    if (key === "fitrpgDeletedAt" || key === "id") continue;
    if (key === "fcmToken" && !authDeleteSafe) continue;
    fields.push(key);
  }
  return fields;
}

export type HeroInitResult =
  | { ok: true; payload: Record<string, any> }
  | { ok: false; reason: "invalid_name" | "invalid_class" | "already_exists" };

export function buildFitRPGHeroInitPayload(
  uid: string,
  rawUsername: unknown,
  rawClass: unknown,
  existingData: Record<string, unknown> | undefined | null
): HeroInitResult {
  const existing = existingData || {};
  if (
    isFitRPGClass(existing.selectedClass)
    || Boolean(existing.fitrpgHeroInitializedAt)
    || (Array.isArray(existing.ownedEquipmentIds) && existing.ownedEquipmentIds.length > 0)
  ) {
    return { ok: false, reason: "already_exists" };
  }
  const nameVerdict = validateHeroName(rawUsername);
  if (!nameVerdict.ok) {
    return { ok: false, reason: "invalid_name" };
  }
  const cls = String(rawClass || "");
  if (!isFitRPGClass(cls)) {
    return { ok: false, reason: "invalid_class" };
  }
  const loadout = STARTER_LOADOUT[cls];
  return {
    ok: true,
    payload: {
      id: uid,
      username: nameVerdict.value,
      usernameLower: nameVerdict.value.toLowerCase(),
      selectedClass: cls,
      energy: 100,
      maxEnergy: 100,
      basePower: 100,
      gold: 100,
      avatarName: loadout.avatarName,
      statPoints: 0,
      baseStrength: 10,
      baseDexterity: 10,
      baseIntelligence: 10,
      baseVitality: 10,
      stats: {
        totalSquats: 0,
        totalPushups: 0,
        totalPullups: 0,
        totalDips: 0,
      },
      equippedWeaponId: loadout.weaponId,
      equippedArmorId: loadout.armorId,
      ownedEquipmentIds: [...STARTER_OWNED_EQUIPMENT_IDS],
      pvpWins: 0,
      pvpTrophies: 0,
      friends: [],
      friendRequests: [],
      currentLevel: 1,
      classTrophies: {
        Archer: 0,
        Mage: 0,
        Swordsman: 0,
        Healer: 0,
      },
      unlockedConstellationIds: [],
      currentStreak: 0,
      bestStreak: 0,
      claimedClanBossCycles: 0,
      progressions: {
        [cls]: {
          level: 1,
          xp: 0,
          totalReps: 0,
          storyStage: 1,
        },
      },
    },
  };
}

export function isSearchableFitRPGPlayer(data: Record<string, unknown> | undefined | null): boolean {
  if (!data) return false;
  if (!isFitRPGClass(data.selectedClass)) return false;
  if (data.fitrpgModerationStatus === "hidden") return false;
  return true;
}

export const FITRPG_REPORT_HIDE_THRESHOLD = 3;

export function isFitRpgPlayerReport(data: Record<string, unknown> | undefined | null): boolean {
  if (!data) return false;
  return data.app === "fitrpg"
    && typeof data.targetUid === "string"
    && data.targetUid.length > 0
    && data.targetUid !== data.reporterUid;
}

export function moderationAfterReport(previousCount: unknown): {
  fitrpgReportCount: number;
  hideProfile: boolean;
} {
  const fitrpgReportCount = Math.max(0, Math.floor(Number(previousCount) || 0)) + 1;
  return {
    fitrpgReportCount,
    hideProfile: fitrpgReportCount >= FITRPG_REPORT_HIDE_THRESHOLD,
  };
}

export type ClassSwitchResult =
  | {
    ok: true;
    selectedClass: string;
    equippedWeaponId: string | null;
    equippedArmorId: string | null;
    progressions: Record<string, any>;
    pvpTrophies: number;
    activeClassLevel: number;
  }
  | { ok: false; reason: "invalid_class" | "no_hero" };

/**
 * Atomically builds the state updates for switching a FitRPG hero's primary class.
 * Auto-equips the owned starter weapon/armor for the new class when current gear is incompatible,
 * preventing cross-class gear exploits and client equip races.
 */
export function buildFitRPGClassSwitchPayload(
  rawClass: unknown,
  existingData: Record<string, any> | undefined | null
): ClassSwitchResult {
  const existing = existingData || {};
  if (!isFitRPGClass(existing.selectedClass)) {
    return { ok: false, reason: "no_hero" };
  }
  const nextClass = String(rawClass || "");
  if (!isFitRPGClass(nextClass)) {
    return { ok: false, reason: "invalid_class" };
  }
  const owned = new Set<string>(
    Array.isArray(existing.ownedEquipmentIds)
      ? existing.ownedEquipmentIds.filter((id: unknown): id is string => typeof id === "string")
      : []
  );
  const loadout = STARTER_LOADOUT[nextClass];

  const currentWeapon = typeof existing.equippedWeaponId === "string" ? existing.equippedWeaponId : null;
  let nextWeapon: string | null = currentWeapon && isItemAllowedForClass(currentWeapon, nextClass)
    ? currentWeapon
    : null;
  if (!nextWeapon && owned.has(loadout.weaponId)) {
    nextWeapon = loadout.weaponId;
  }

  const currentArmor = typeof existing.equippedArmorId === "string" ? existing.equippedArmorId : null;
  let nextArmor: string | null = currentArmor && isItemAllowedForClass(currentArmor, nextClass)
    ? currentArmor
    : null;
  if (!nextArmor && owned.has(loadout.armorId)) {
    nextArmor = loadout.armorId;
  }

  const progressions: Record<string, any> = { ...(existing.progressions || {}) };
  if (!progressions[nextClass]) {
    progressions[nextClass] = { level: 1, xp: 0, totalReps: 0, storyStage: 1 };
  }
  const classTrophies = (existing.classTrophies && typeof existing.classTrophies === "object")
    ? (existing.classTrophies as Record<string, unknown>)
    : {};
  const nextTrophies = Math.max(0, Math.floor(Number(classTrophies[nextClass]) || 0));
  const activeClassLevel = Math.max(1, Math.floor(Number(progressions[nextClass]?.level) || 1));

  return {
    ok: true,
    selectedClass: nextClass,
    equippedWeaponId: nextWeapon,
    equippedArmorId: nextArmor,
    progressions,
    pvpTrophies: nextTrophies,
    activeClassLevel,
  };
}

/**
 * Prevents the PvP match-freeze exploit via `declineFriendDuel`:
 * only an unstarted, client-created `waitingForFriend` duel battle in `"Searching..."` state
 * can be closed as `"declined"`. Server-stamped active ranked PvP battles can NEVER be closed here.
 */
export function canDeclineFriendDuelBattle(
  ticket: Record<string, any> | undefined | null,
  battle: Record<string, any> | undefined | null,
  isParticipant: boolean
): boolean {
  if (!ticket || !battle || !isParticipant) return false;
  if (ticket.status !== "waitingForFriend") return false;
  if (battle.createdByServer === true) return false;
  return battle.status === "Searching...";
}

export const DELETED_HERO_NAME = "Deleted Hero";
export const DELETED_USER_ID = "deleted_user";
export const MAX_FRIENDS_COUNT = 200;

/**
 * Anonymizes a historical battle document for a deleted account so opponent history
 * stays intact while removing PII (`name` and `uid`).
 */
export function anonymizeBattleForDeletedUser(
  battle: Record<string, any> | undefined | null,
  uid: string
): {
  localTeam: Record<string, any>[];
  opponentTeam: Record<string, any>[];
  participantUids: string[];
  winnerId?: string;
  surrenderedBy?: string;
} {
  const src = battle || {};
  const scrubTeam = (team: unknown): Record<string, any>[] => {
    if (!Array.isArray(team)) return [];
    return team.map((entry: any) => {
      if (entry && typeof entry === "object" && entry.id === uid) {
        return {
          ...entry,
          id: DELETED_USER_ID,
          name: DELETED_HERO_NAME,
        };
      }
      return entry;
    });
  };

  const localTeam = scrubTeam(src.localTeam);
  const opponentTeam = scrubTeam(src.opponentTeam);
  const rawParticipants = Array.isArray(src.participantUids) ? src.participantUids : [];
  const participantUids = rawParticipants.filter(
    (id: unknown): id is string => typeof id === "string" && id.length > 0 && id !== uid
  );

  const out: {
    localTeam: Record<string, any>[];
    opponentTeam: Record<string, any>[];
    participantUids: string[];
    winnerId?: string;
    surrenderedBy?: string;
  } = {
    localTeam,
    opponentTeam,
    participantUids,
  };
  if (src.winnerId === uid) {
    out.winnerId = DELETED_USER_ID;
  }
  if (src.surrenderedBy === uid) {
    out.surrenderedBy = DELETED_USER_ID;
  }
  return out;
}

/**
 * Enforces the 200-friend cap on both acceptor and sender in `acceptFriendRequest`.
 */
export function canAddFriend(
  myFriends: readonly unknown[] | undefined | null,
  senderFriends: readonly unknown[] | undefined | null,
  myUid: string,
  senderUid: string,
  maxFriends: number = MAX_FRIENDS_COUNT
): { ok: true } | { ok: false; reason: "my_list_full" | "sender_list_full" } {
  const mine = Array.isArray(myFriends) ? myFriends : [];
  const theirs = Array.isArray(senderFriends) ? senderFriends : [];
  if (!mine.includes(senderUid) && mine.length >= maxFriends) {
    return { ok: false, reason: "my_list_full" };
  }
  if (!theirs.includes(myUid) && theirs.length >= maxFriends) {
    return { ok: false, reason: "sender_list_full" };
  }
  return { ok: true };
}

/**
 * Builds structured 24h SLA moderation alert payload for `onFitRPGReportCreated`.
 */
export function buildModerationAlertPayload(
  reportId: string,
  data: Record<string, any> | undefined | null
): {
  reportId: string;
  targetType: string;
  targetId: string;
  reason: string;
  isAnonymous: boolean;
  createdAt: string;
} {
  const src = data || {};
  const targetType = src.targetType === "clan" ? "clan" : "player";
  const targetId = targetType === "clan"
    ? String(src.targetClanId || src.targetUid || "")
    : String(src.targetUid || "");
  const createdAt = typeof src.createdAt?.toDate === "function"
    ? src.createdAt.toDate().toISOString()
    : (typeof src.createdAt === "string" && src.createdAt.length > 0
      ? src.createdAt
      : new Date().toISOString());
  return {
    reportId: String(reportId || ""),
    targetType,
    targetId,
    reason: String(src.reason || ""),
    isAnonymous: src.reporterIsAnonymous === true,
    createdAt,
  };
}
