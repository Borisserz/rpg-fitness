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
 * - this uid has a FitRPG hero,
 * - has no external sibling-app collection documents (Yoga, Autora, Wardrobe, Workout, Food AI usage),
 * - has no non-FitRPG subcollections under users/{uid},
 * - and EVERY field on users/{uid} is in the strict FITRPG_DOC_KEYS allowlist.
 */
export function fitrpgAuthDeleteSafe(
  keys: string[],
  subcollections: string[],
  selectedClass: unknown,
  hasExternalSiblingData = false
): boolean {
  if (hasExternalSiblingData) return false;
  if (!isFitRPGClass(selectedClass)) return false;
  if (subcollections.some((name) => !FITRPG_ONLY_SUBS.has(name))) return false;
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
