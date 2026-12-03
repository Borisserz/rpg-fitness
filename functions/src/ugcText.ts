/**
 * FitRPG display-name and clan-text checks.
 * Blocks contact drops, control characters, and a short slur list.
 * The live backstop is the Firestore trigger; callables reject before write.
 */

const BLOCKED_TERMS = [
  "fuck",
  "shit",
  "bitch",
  "cunt",
  "nigger",
  "nigga",
  "faggot",
  "retard",
  "porn",
  "xxx",
  "hitler",
  "nazi",
  "хуй",
  "пизд",
  "ебан",
  "бляд",
  "сука",
];

const HERO_NAME = /^[\p{L}0-9][\p{L}0-9 ._-]{1,17}$/u;
const CLAN_NAME = /^[\p{L}0-9][\p{L}0-9 ._-]{1,23}$/u;
const EMBLEM = /^[A-Za-z0-9.]{1,40}$/;

export type UgcOk = { ok: true; value: string };
export type UgcBad = { ok: false; reason: "length" | "charset" | "blocked" | "contact" };
export type UgcResult = UgcOk | UgcBad;

export function normalizeUgc(input: unknown): string {
  return String(input ?? "").replace(/\s+/g, " ").trim();
}

function normalizeForProfanityCheck(text: string): string {
  const leet: Record<string, string> = {
    "0": "o",
    "1": "i",
    "3": "e",
    "4": "a",
    "5": "s",
    "7": "t",
    "@": "a",
    "$": "s",
  };
  const cyrillicToLatin: Record<string, string> = {
    "а": "a",
    "е": "e",
    "о": "o",
    "р": "p",
    "с": "c",
    "у": "y",
    "х": "x",
    "к": "k",
    "м": "m",
    "т": "t",
    "і": "i",
    "ѕ": "s",
  };
  return text
    .toLowerCase()
    .replace(/[013457@$]/g, (ch) => leet[ch] || ch)
    .replace(/[аеорсухкмтіѕ]/g, (ch) => cyrillicToLatin[ch] || ch)
    .replace(/[\s._-]+/g, "");
}

export function findBlockedTerm(text: string): string | null {
  const lower = text.toLowerCase();
  const compact = normalizeForProfanityCheck(text);
  const compactRaw = lower.replace(/[\s._-]+/g, "");
  for (const term of BLOCKED_TERMS) {
    if (lower.includes(term) || compactRaw.includes(term) || compact.includes(term)) return term;
  }
  return null;
}

function screen(value: string, pattern: RegExp, min: number, max: number): UgcResult {
  if (value.length < min || value.length > max) return { ok: false, reason: "length" };
  if (!pattern.test(value)) return { ok: false, reason: "charset" };
  if (/https?:|www\.|@/i.test(value)) return { ok: false, reason: "contact" };
  if (findBlockedTerm(value)) return { ok: false, reason: "blocked" };
  return { ok: true, value };
}

export function validateHeroName(raw: unknown): UgcResult {
  return screen(normalizeUgc(raw), HERO_NAME, 2, 18);
}

export function validateClanName(raw: unknown): UgcResult {
  return screen(normalizeUgc(raw), CLAN_NAME, 2, 24);
}

export function validateClanDescription(raw: unknown): UgcResult {
  const value = normalizeUgc(raw);
  if (value.length === 0) return { ok: true, value: "" };
  if (value.length > 200) return { ok: false, reason: "length" };
  if (/https?:|www\.|@/i.test(value)) return { ok: false, reason: "contact" };
  if (findBlockedTerm(value)) return { ok: false, reason: "blocked" };
  return { ok: true, value };
}

export function validateClanEmblem(raw: unknown): UgcResult {
  const value = normalizeUgc(raw);
  if (!EMBLEM.test(value)) return { ok: false, reason: "charset" };
  return { ok: true, value };
}

export const FITRPG_CLASSES = ["Archer", "Mage", "Swordsman", "Healer"] as const;

export function isFitRPGClass(value: unknown): boolean {
  return FITRPG_CLASSES.includes(String(value || "") as (typeof FITRPG_CLASSES)[number]);
}
