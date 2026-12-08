/**
 * Server-side PvP strike. Damage comes from the attacker's stored basePower,
 * never from a client-supplied HP delta.
 */

export const STRIKE_MIN_INTERVAL_MS = 450;
export const BOT_TICK_MIN_INTERVAL_MS = 2000;
export const BOT_AUTO_TICK_INTERVAL_MS = 3500;
export const MAX_SIMULATED_BOT_TICKS = 20;
export const BATTLE_MAX_DURATION_MS = 60_000;
export const MAX_STRIKE_DAMAGE = 250;
export const MAX_STRIKES_PER_BATTLE = 80;
export const MAX_COMBAT_LOG = 40;

export type StrikePlayer = {
  id?: string;
  name?: string;
  health?: number;
  maxHealth?: number;
  damageReduction?: number;
  reps?: number;
  [key: string]: unknown;
};

export function isBotId(id: unknown): boolean {
  const lower = String(id || "").toLowerCase();
  return lower.startsWith("bot") || lower.includes("_bot_");
}

export function strikeDamage(
  basePower: unknown,
  correctForm: boolean,
  targetMaxHealth?: unknown
): number {
  const power = Math.max(50, Math.floor(Number(basePower) || 100));
  let damage = Math.floor(power * 0.15);
  if (!correctForm) damage = Math.max(1, Math.floor(damage / 2));
  const rawTargetMax = Number(targetMaxHealth);
  if (Number.isFinite(rawTargetMax) && rawTargetMax > 0) {
    const pvpCap = Math.max(12, Math.floor(rawTargetMax * 0.14));
    return Math.min(pvpCap, MAX_STRIKE_DAMAGE, Math.max(1, damage));
  }
  return Math.min(MAX_STRIKE_DAMAGE, Math.max(1, damage));
}

export function computeModifiedStrikeDamage(opts: {
  basePower: unknown;
  correctForm: boolean;
  targetMaxHealth?: unknown;
  damageBonus?: number;
  critChance?: number;
  damageReduction?: number;
  rng?: () => number;
}): { damage: number; isCrit: boolean } {
  const base = strikeDamage(opts.basePower, opts.correctForm, opts.targetMaxHealth);
  const dmgBonus = Math.max(0, Math.min(0.35, Number(opts.damageBonus) || 0));
  const critChance = Math.max(0, Math.min(0.35, Number(opts.critChance) || 0));
  const dmgReduction = Math.max(0, Math.min(0.30, Number(opts.damageReduction) || 0));
  const rng = opts.rng || Math.random;
  const isCrit = critChance > 0 && rng() < critChance;

  let scaled = base * (1 + dmgBonus);
  if (isCrit) {
    scaled *= 1.45;
  }
  scaled *= 1 - dmgReduction;

  let finalDamage = Math.max(1, Math.min(MAX_STRIKE_DAMAGE, Math.round(scaled)));
  const rawTargetMax = Number(opts.targetMaxHealth);
  if (Number.isFinite(rawTargetMax) && rawTargetMax > 0) {
    const absoluteCap = Math.max(18, Math.floor(rawTargetMax * 0.28));
    finalDamage = Math.min(absoluteCap, finalDamage);
  }
  return { damage: finalDamage, isCrit };
}

export function shouldAutoTickBots(
  battle: {
    localTeam?: StrikePlayer[];
    opponentTeam?: StrikePlayer[];
    lastBotTickAtMs?: number | null;
    createdAtMs?: number | null;
  },
  nowMs: number
): boolean {
  const local = Array.isArray(battle.localTeam) ? battle.localTeam : [];
  const opp = Array.isArray(battle.opponentTeam) ? battle.opponentTeam : [];
  const localAlive = local.some((p) => (Number(p?.health) || 0) > 0);
  const oppAlive = opp.some((p) => (Number(p?.health) || 0) > 0);
  if (!localAlive || !oppAlive) return false;

  const hasAliveBot =
    opp.some((p) => isBotId(p?.id) && (Number(p?.health) || 0) > 0)
    || local.some((p) => isBotId(p?.id) && (Number(p?.health) || 0) > 0);
  if (!hasAliveBot) return false;

  const lastTick = Number(battle.lastBotTickAtMs);
  const createdAt = Number(battle.createdAtMs);
  const refMs =
    Number.isFinite(lastTick) && lastTick > 0
      ? lastTick
      : (Number.isFinite(createdAt) && createdAt > 0 ? createdAt : 0);
  return nowMs - refMs >= BOT_AUTO_TICK_INTERVAL_MS;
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

function computeHealerRawHeal(damage: number, teamSize: number): number {
  if (damage <= 0 || teamSize <= 0) return 0;
  if (teamSize === 1) {
    return Math.max(1, Math.floor(damage * 0.35));
  }
  return Math.max(4, Math.floor(damage * 0.45));
}

function tryHealLowestAlly(
  team: StrikePlayer[],
  actorName: string,
  rawHeal: number,
  eventId: string
): Record<string, unknown> | undefined {
  if (team.length === 0 || rawHeal <= 0) return undefined;
  let bestIdx = -1;
  let bestRatio = 1.0;
  for (let i = 0; i < team.length; i++) {
    const p = team[i];
    const hp = Math.floor(Number(p.health) || 0);
    const maxHp = Math.floor(Number(p.maxHealth) || 0);
    if (hp > 0 && maxHp > hp) {
      const ratio = hp / maxHp;
      if (bestIdx < 0 || ratio < bestRatio) {
        bestIdx = i;
        bestRatio = ratio;
      }
    }
  }
  if (bestIdx < 0) return undefined;
  const target = team[bestIdx];
  const before = Math.floor(Number(target.health) || 0);
  const maxHp = Math.floor(Number(target.maxHealth) || before);
  const minHeal = team.length === 1 ? 1 : 4;
  const actualHeal = Math.min(maxHp - before, Math.max(minHeal, Math.floor(rawHeal)));
  if (actualHeal <= 0) return undefined;
  target.health = before + actualHeal;
  const targetName = String(target.name || "Hero");
  return {
    id: eventId,
    actorName,
    targetName,
    actionType: "Heal",
    value: actualHeal,
    detailText: `${actorName} heals ${targetName} (+${actualHeal} HP)`,
    isCritical: false,
  };
}

export function applyPlayerStrike(opts: {
  localTeam: StrikePlayer[];
  opponentTeam: StrikePlayer[];
  uid: string;
  damage: number;
  eventId: string;
  isCrit?: boolean;
  actorClass?: unknown;
  healEventId?: string;
}):
  | {
    ok: true;
    localTeam: StrikePlayer[];
    opponentTeam: StrikePlayer[];
    event: Record<string, unknown>;
    healEvent?: Record<string, unknown>;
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

  const actorName = String(me.name || "Hero");
  const resolvedClass = String(opts.actorClass || me.characterClass || "");
  const healEvent = resolvedClass === "Healer"
    ? tryHealLowestAlly(
        mine,
        actorName,
        computeHealerRawHeal(opts.damage, mine.length),
        opts.healEventId || `${opts.eventId}_heal`
      )
    : undefined;

  const isCrit = opts.isCrit === true;
  const event = {
    id: opts.eventId,
    actorName,
    targetName: String(target.player.name || "Enemy"),
    actionType: "Attack",
    value: opts.damage,
    detailText: isCrit
      ? `${actorName} lands a CRITICAL hit! (${opts.damage} DMG)`
      : `${actorName} scores a hit! (${opts.damage} DMG)`,
    isCritical: isCrit,
  };
  return { ok: true, localTeam: local, opponentTeam: opp, event, healEvent };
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
    const botName = String(opp[bot].name || "Bot");
    events.push({
      id: opts.eventId(),
      actorName: botName,
      targetName: String(local[localTarget].name || "Hero"),
      actionType: "Attack",
      value: dmg,
      detailText: `${botName} strikes for ${dmg} DMG!`,
      isCritical: false,
    });
    if (String(opp[bot].characterClass || "") === "Healer") {
      const botHeal = tryHealLowestAlly(opp, botName, computeHealerRawHeal(dmg, opp.length), opts.eventId());
      if (botHeal) events.push(botHeal);
    }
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
    const allyName = String(local[ally].name || "Bot");
    events.push({
      id: opts.eventId(),
      actorName: allyName,
      targetName: String(opp[oppTarget].name || "Enemy"),
      actionType: "Attack",
      value: dmg,
      detailText: `${allyName} strikes for ${dmg} DMG!`,
      isCritical: false,
    });
    if (String(local[ally].characterClass || "") === "Healer") {
      const allyHeal = tryHealLowestAlly(local, allyName, computeHealerRawHeal(dmg, local.length), opts.eventId());
      if (allyHeal) events.push(allyHeal);
    }
  }

  return { localTeam: local, opponentTeam: opp, events, didHit: events.length > 0 };
}

function createSeededRng(seed: string | number): () => number {
  let state = 2166136261;
  const str = String(seed);
  for (let i = 0; i < str.length; i++) {
    state ^= str.charCodeAt(i);
    state = Math.imul(state, 16777619);
  }
  state = (state >>> 0) || 1;
  return () => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return state / 0x100000000;
  };
}

/**
 * Deterministically catches up missed bot ticks up to `Math.min(nowMs, createdAtMs + 60_000)`
 * so suppressing client `tickBotCombat` cannot freeze bots for a 100%-win exploit.
 */
export function simulateMissedBotTicks(opts: {
  localTeam: StrikePlayer[];
  opponentTeam: StrikePlayer[];
  surrenderedBy?: string | null;
  lastBotTickAtMs?: number | null;
  createdAtMs?: number | null;
  nowMs: number;
  damage: number;
  seed?: string | number;
  rng?: () => number;
  eventId?: (tickIndex: number, seq: number) => string;
  tickIntervalMs?: number;
  maxTicks?: number;
}): {
  localTeam: StrikePlayer[];
  opponentTeam: StrikePlayer[];
  events: Record<string, unknown>[];
  ticksApplied: number;
  lastTickAtMs: number | null;
} {
  let local = cloneTeam(Array.isArray(opts.localTeam) ? opts.localTeam : []);
  let opp = cloneTeam(Array.isArray(opts.opponentTeam) ? opts.opponentTeam : []);

  if (typeof opts.surrenderedBy === "string" && opts.surrenderedBy.length > 0) {
    return { localTeam: local, opponentTeam: opp, events: [], ticksApplied: 0, lastTickAtMs: null };
  }

  const hasAliveOn = (team: StrikePlayer[]) => team.some((p) => (Number(p?.health) || 0) > 0);
  const hasAliveBot = (a: StrikePlayer[], b: StrikePlayer[]) =>
    a.some((p) => isBotId(p?.id) && (Number(p?.health) || 0) > 0)
    || b.some((p) => isBotId(p?.id) && (Number(p?.health) || 0) > 0);

  if (!hasAliveOn(local) || !hasAliveOn(opp) || !hasAliveBot(local, opp)) {
    return { localTeam: local, opponentTeam: opp, events: [], ticksApplied: 0, lastTickAtMs: null };
  }

  const hasLastTick =
    opts.lastBotTickAtMs != null && Number.isFinite(opts.lastBotTickAtMs) && opts.lastBotTickAtMs > 0;
  const hasCreatedAt =
    opts.createdAtMs != null && Number.isFinite(opts.createdAtMs) && opts.createdAtMs > 0;
  if (!hasLastTick && !hasCreatedAt) {
    return { localTeam: local, opponentTeam: opp, events: [], ticksApplied: 0, lastTickAtMs: null };
  }

  const startMs = hasLastTick ? Number(opts.lastBotTickAtMs) : Number(opts.createdAtMs);
  const endMs = hasCreatedAt
    ? Math.min(opts.nowMs, Number(opts.createdAtMs) + BATTLE_MAX_DURATION_MS)
    : opts.nowMs;
  const interval = opts.tickIntervalMs && opts.tickIntervalMs > 0
    ? opts.tickIntervalMs
    : BOT_AUTO_TICK_INTERVAL_MS;
  const maxTicks = Math.max(0, Math.min(MAX_SIMULATED_BOT_TICKS, opts.maxTicks ?? MAX_SIMULATED_BOT_TICKS));

  if (endMs <= startMs || maxTicks <= 0) {
    return { localTeam: local, opponentTeam: opp, events: [], ticksApplied: 0, lastTickAtMs: null };
  }

  const missedCount = Math.min(maxTicks, Math.floor((endMs - startMs) / interval));
  if (missedCount <= 0) {
    return { localTeam: local, opponentTeam: opp, events: [], ticksApplied: 0, lastTickAtMs: null };
  }

  const rng = opts.rng || createSeededRng(opts.seed ?? `${startMs}_${local.length}_${opp.length}`);
  const allEvents: Record<string, unknown>[] = [];
  let ticksApplied = 0;

  for (let i = 0; i < missedCount; i++) {
    if (!hasAliveOn(local) || !hasAliveOn(opp) || !hasAliveBot(local, opp)) break;
    let seq = 0;
    const ticked = applyBotTick({
      localTeam: local,
      opponentTeam: opp,
      damage: opts.damage,
      rng,
      eventId: () => (opts.eventId ? opts.eventId(i, seq++) : `sim_bot_${i}_${seq++}`),
    });
    if (!ticked.didHit) break;
    local = ticked.localTeam;
    opp = ticked.opponentTeam;
    allEvents.push(...ticked.events);
    ticksApplied++;
  }

  return {
    localTeam: local,
    opponentTeam: opp,
    events: allEvents,
    ticksApplied,
    lastTickAtMs: ticksApplied > 0 ? startMs + ticksApplied * interval : null,
  };
}
