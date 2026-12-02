import { FITRPG_USER_FIELD_KEYS } from "./economyHelpers";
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
  "fitrpgModerationStatus",
  "pendingWorldBossXp",
  "worldBossAttackCount",
  "worldBossAttackWindowStart",
  "pveResolveCount",
  "pveResolveWindowStart",
  "pvpResolveCount",
  "pvpResolveWindowStart",
  "activityRewardCount",
  "activityRewardWindowStart",
  "lastActivityRewardReason",
  "lastEnergyRegenAt",
  "pendingEnergyCharges",
  "clanRepsCount",
  "clanRepsWindowStart",
]);

const FITRPG_ONLY_SUBS = new Set(["notifications", "blocked"]);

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
  if (isFitRPGClass(existing.selectedClass)) {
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
