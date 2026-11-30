import { FITRPG_USER_FIELD_KEYS } from "./economyHelpers";

/** Fields this game writes on the shared users/{uid} document. */
export const FITRPG_DOC_KEYS = new Set<string>([
  ...FITRPG_USER_FIELD_KEYS,
  "fitrpgDeletedAt",
  "fitrpgReportCount",
  "fitrpgModerationStatus",
  "pendingWorldBossXp",
  "worldBossAttackCount",
  "worldBossAttackWindowStart",
  "pveResolveCount",
  "pveResolveWindowStart",
  "activityRewardCount",
  "activityRewardWindowStart",
  "lastActivityRewardReason",
  "lastEnergyRegenAt",
  "pendingEnergyCharges",
]);

const SIBLING_KEY_HINTS = [
  "meal",
  "food",
  "calorie",
  "diet",
  "fasting",
  "workout",
  "yoga",
  "routine",
  "barcode",
  "macro",
  "nutri",
  "recipe",
  "water",
];

const FITRPG_ONLY_SUBS = new Set(["notifications", "blocked"]);

/**
 * Auth.user.delete() is safe only when this uid does not carry another app.
 * Unknown FitRPG profile fields (streaks and the like) stay allowed.
 * A sibling hint in a field name, or any other subcollection, keeps the login.
 */
export function fitrpgAuthDeleteSafe(
  keys: string[],
  subcollections: string[],
  selectedClass: unknown
): boolean {
  const hero = ["Archer", "Mage", "Swordsman", "Healer"].includes(String(selectedClass || ""));
  if (!hero) return false;
  if (subcollections.some((name) => !FITRPG_ONLY_SUBS.has(name))) return false;
  for (const key of keys) {
    if (FITRPG_DOC_KEYS.has(key)) continue;
    const lower = key.toLowerCase();
    if (SIBLING_KEY_HINTS.some((hint) => lower.includes(hint))) return false;
  }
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
