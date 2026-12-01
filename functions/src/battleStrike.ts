/**
 * Server-side PvP strike. Damage comes from the attacker's stored basePower,
 * never from a client-supplied HP delta.
 */

export const STRIKE_MIN_INTERVAL_MS = 450;
export const BOT_TICK_MIN_INTERVAL_MS = 2000;
export const MAX_STRIKE_DAMAGE = 250;
export const MAX_STRIKES_PER_BATTLE = 80;
export const MAX_COMBAT_LOG = 40;

export type StrikePlayer = {
  id?: string;
  name?: string;
  health?: number;
  reps?: number;
  [key: string]: unknown;
};

export function isBotId(id: unknown): boolean {
  const lower = String(id || "").toLowerCase();
  return lower.startsWith("bot") || lower.includes("_bot_");
}

export function strikeDamage(basePower: unknown, correctForm: boolean): number {
  const power = Math.max(50, Math.floor(Number(basePower) || 100));
  let damage = Math.floor(power * 0.15);
  if (!correctForm) damage = Math.max(1, Math.floor(damage / 2));
  return Math.min(MAX_STRIKE_DAMAGE, Math.max(1, damage));
}

export function botTickDamage(level: unknown): number {
  const lv = Math.max(1, Math.floor(Number(level) || 1));
  return Math.min(80, Math.max(6, Math.floor((100 + lv * 10) * 0.12)));
}

export function cooldownReady(lastMs: unknown, nowMs: number, minMs: number): boolean {
  const last = Number(lastMs);
  if (!Number.isFinite(last) || last <= 0) return true;
  return nowMs - last >= minMs;
}

function cloneTeam(team: StrikePlayer[]): StrikePlayer[] {
  return team.map((player) => ({ ...player }));
}

function pushLog(
  log: Record<string, unknown>[],
  event: Record<string, unknown>
): Record<string, unknown>[] {
  const next = [...log, event];
  return next.slice(-MAX_COMBAT_LOG);
}

export function applyPlayerStrike(opts: {
  localTeam: StrikePlayer[];
  opponentTeam: StrikePlayer[];
  uid: string;
  damage: number;
  eventId: string;
}):
  | {
    ok: true;
    localTeam: StrikePlayer[];
    opponentTeam: StrikePlayer[];
    event: Record<string, unknown>;
  }
  | { ok: false; reason: "not_in_battle" | "no_target" | "dead" } {
  const local = cloneTeam(opts.localTeam);
  const opp = cloneTeam(opts.opponentTeam);
  const onLocal = local.findIndex((p) => p.id === opts.uid);
  const onOpp = opp.findIndex((p) => p.id === opts.uid);
  if (onLocal < 0 && onOpp < 0) return { ok: false, reason: "not_in_battle" };

  const mine = onLocal >= 0 ? local : opp;
  const theirs = onLocal >= 0 ? opp : local;
  const me = mine[onLocal >= 0 ? onLocal : onOpp];
  if ((Number(me.health) || 0) <= 0) return { ok: false, reason: "dead" };
  me.reps = Math.max(0, Math.floor(Number(me.reps) || 0)) + 1;

  const alive = theirs
    .map((player, index) => ({ player, index }))
    .filter(({ player }) => (Number(player.health) || 0) > 0);
  if (alive.length === 0) return { ok: false, reason: "no_target" };
  const target = alive[0];
  const before = Math.floor(Number(target.player.health) || 0);
  target.player.health = Math.max(0, before - opts.damage);

  const event = {
    id: opts.eventId,
    actorName: String(me.name || "Hero"),
    targetName: String(target.player.name || "Enemy"),
    actionType: "Attack",
    value: opts.damage,
    detailText: `${String(me.name || "Hero")} scores a hit! (${opts.damage} DMG)`,
    isCritical: false,
  };
  return { ok: true, localTeam: local, opponentTeam: opp, event };
}

export function appendCombatLog(
  log: Record<string, unknown>[] | undefined,
  event: Record<string, unknown>
): Record<string, unknown>[] {
  return pushLog(Array.isArray(log) ? log : [], event);
}

export function applyBotTick(opts: {
  localTeam: StrikePlayer[];
  opponentTeam: StrikePlayer[];
  damage: number;
  rng: () => number;
  eventId: () => string;
}): {
  localTeam: StrikePlayer[];
  opponentTeam: StrikePlayer[];
  events: Record<string, unknown>[];
  didHit: boolean;
} {
  const local = cloneTeam(opts.localTeam);
  const opp = cloneTeam(opts.opponentTeam);
  const events: Record<string, unknown>[] = [];
  const dmg = Math.max(1, Math.floor(opts.damage));

  const pick = (indexes: number[]): number => {
    if (indexes.length === 0) return -1;
    const roll = Math.min(indexes.length - 1, Math.floor(opts.rng() * indexes.length));
    return indexes[roll];
  };

  const oppBots = opp
    .map((player, index) => ({ player, index }))
    .filter(({ player }) => !isBotId(player.id) ? false : (Number(player.health) || 0) > 0)
    .map(({ index }) => index);
  const aliveLocals = local
    .map((player, index) => ({ player, index }))
    .filter(({ player }) => (Number(player.health) || 0) > 0)
    .map(({ index }) => index);
  const bot = pick(oppBots);
  const localTarget = pick(aliveLocals);
  if (bot >= 0 && localTarget >= 0) {
    const before = Math.floor(Number(local[localTarget].health) || 0);
    local[localTarget].health = Math.max(0, before - dmg);
    opp[bot].reps = Math.max(0, Math.floor(Number(opp[bot].reps) || 0)) + 1;
    events.push({
      id: opts.eventId(),
      actorName: String(opp[bot].name || "Bot"),
      targetName: String(local[localTarget].name || "Hero"),
      actionType: "Attack",
      value: dmg,
      detailText: `${String(opp[bot].name || "Bot")} strikes for ${dmg} DMG!`,
      isCritical: false,
    });
  }

  const allyBots = local
    .map((player, index) => ({ player, index }))
    .filter(({ player }) => isBotId(player.id) && (Number(player.health) || 0) > 0)
    .map(({ index }) => index);
  const aliveOpps = opp
    .map((player, index) => ({ player, index }))
    .filter(({ player }) => (Number(player.health) || 0) > 0)
    .map(({ index }) => index);
  const ally = pick(allyBots);
  const oppTarget = pick(aliveOpps);
  if (ally >= 0 && oppTarget >= 0) {
    const before = Math.floor(Number(opp[oppTarget].health) || 0);
    opp[oppTarget].health = Math.max(0, before - dmg);
    local[ally].reps = Math.max(0, Math.floor(Number(local[ally].reps) || 0)) + 1;
    events.push({
      id: opts.eventId(),
      actorName: String(local[ally].name || "Bot"),
      targetName: String(opp[oppTarget].name || "Enemy"),
      actionType: "Attack",
      value: dmg,
      detailText: `${String(local[ally].name || "Bot")} strikes for ${dmg} DMG!`,
      isCritical: false,
    });
  }

  return { localTeam: local, opponentTeam: opp, events, didHit: events.length > 0 };
}
