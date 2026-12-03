/**
 * Server-authoritative Constellation Skill Tree catalog & bonus aggregator.
 * Matches all 4 FitRPG hero classes and their exact client node IDs.
 */

export type ConstellationClass = "Archer" | "Mage" | "Swordsman" | "Healer";
export type ConstellationStat = "STR" | "DEX" | "INT" | "VIT";

export interface ConstellationNodeBonuses {
  critChance?: number;
  damageBonus?: number;
  bossDamageBonus?: number;
  bonusMaxHP?: number;
  damageReduction?: number;
  xpBonus?: number;
  goldBonus?: number;
}

export interface ConstellationNode {
  id: string;
  characterClass: ConstellationClass;
  stat: ConstellationStat;
  prerequisiteId: string | null;
  bonuses: ConstellationNodeBonuses;
}

export interface AggregatedConstellationBonuses {
  critChance: number;
  damageBonus: number;
  bossDamageBonus: number;
  bonusMaxHP: number;
  damageReduction: number;
  xpBonus: number;
  goldBonus: number;
}

export const CONSTELLATION_BONUS_CAPS = {
  damageReduction: 0.30,
  critChance: 0.35,
  xpBonus: 0.25,
  goldBonus: 0.25,
  damageBonus: 0.35,
  bossDamageBonus: 0.35,
  bonusMaxHP: 150,
} as const;

export const CONSTELLATION_NODES: Readonly<Record<string, ConstellationNode>> = {
  // Archer
  archer_0: { id: "archer_0", characterClass: "Archer", stat: "DEX", prerequisiteId: null, bonuses: { critChance: 0.02 } },
  archer_1: { id: "archer_1", characterClass: "Archer", stat: "DEX", prerequisiteId: "archer_0", bonuses: { damageBonus: 0.04 } },
  archer_2: { id: "archer_2", characterClass: "Archer", stat: "DEX", prerequisiteId: "archer_1", bonuses: { critChance: 0.08 } },
  archer_3: { id: "archer_3", characterClass: "Archer", stat: "STR", prerequisiteId: "archer_0", bonuses: { bossDamageBonus: 0.05 } },
  archer_4: { id: "archer_4", characterClass: "Archer", stat: "STR", prerequisiteId: "archer_3", bonuses: { bossDamageBonus: 0.12 } },
  archer_5: { id: "archer_5", characterClass: "Archer", stat: "VIT", prerequisiteId: "archer_0", bonuses: { bonusMaxHP: 25 } },
  archer_6: {
    id: "archer_6",
    characterClass: "Archer",
    stat: "INT",
    prerequisiteId: "archer_5",
    bonuses: { xpBonus: 0.10, goldBonus: 0.10, damageBonus: 0.06 },
  },

  // Mage
  mage_0: { id: "mage_0", characterClass: "Mage", stat: "INT", prerequisiteId: null, bonuses: { damageBonus: 0.03 } },
  mage_1: { id: "mage_1", characterClass: "Mage", stat: "INT", prerequisiteId: "mage_0", bonuses: { damageBonus: 0.05 } },
  mage_2: { id: "mage_2", characterClass: "Mage", stat: "INT", prerequisiteId: "mage_1", bonuses: { xpBonus: 0.10, goldBonus: 0.10 } },
  mage_3: { id: "mage_3", characterClass: "Mage", stat: "VIT", prerequisiteId: "mage_1", bonuses: { bonusMaxHP: 35, damageReduction: 0.10 } },
  mage_4: { id: "mage_4", characterClass: "Mage", stat: "DEX", prerequisiteId: "mage_1", bonuses: { critChance: 0.08 } },
  mage_5: { id: "mage_5", characterClass: "Mage", stat: "INT", prerequisiteId: "mage_2", bonuses: { damageBonus: 0.12, critChance: 0.08 } },

  // Swordsman
  swordsman_0: { id: "swordsman_0", characterClass: "Swordsman", stat: "STR", prerequisiteId: null, bonuses: { bonusMaxHP: 15 } },
  swordsman_1: { id: "swordsman_1", characterClass: "Swordsman", stat: "STR", prerequisiteId: "swordsman_0", bonuses: { damageBonus: 0.06 } },
  swordsman_2: {
    id: "swordsman_2",
    characterClass: "Swordsman",
    stat: "VIT",
    prerequisiteId: "swordsman_1",
    bonuses: { bonusMaxHP: 35, damageReduction: 0.08 },
  },
  swordsman_3: {
    id: "swordsman_3",
    characterClass: "Swordsman",
    stat: "VIT",
    prerequisiteId: "swordsman_1",
    bonuses: { xpBonus: 0.10, goldBonus: 0.10, bonusMaxHP: 20 },
  },
  swordsman_4: { id: "swordsman_4", characterClass: "Swordsman", stat: "INT", prerequisiteId: "swordsman_1", bonuses: { bossDamageBonus: 0.10 } },
  swordsman_5: {
    id: "swordsman_5",
    characterClass: "Swordsman",
    stat: "STR",
    prerequisiteId: "swordsman_4",
    bonuses: { damageBonus: 0.12, critChance: 0.06 },
  },

  // Healer
  healer_0: { id: "healer_0", characterClass: "Healer", stat: "VIT", prerequisiteId: null, bonuses: { bonusMaxHP: 20 } },
  healer_1: { id: "healer_1", characterClass: "Healer", stat: "VIT", prerequisiteId: "healer_0", bonuses: { bonusMaxHP: 35 } },
  healer_2: { id: "healer_2", characterClass: "Healer", stat: "INT", prerequisiteId: "healer_1", bonuses: { damageReduction: 0.12 } },
  healer_3: { id: "healer_3", characterClass: "Healer", stat: "INT", prerequisiteId: "healer_1", bonuses: { bossDamageBonus: 0.15 } },
  healer_4: { id: "healer_4", characterClass: "Healer", stat: "DEX", prerequisiteId: "healer_1", bonuses: { xpBonus: 0.12, goldBonus: 0.12 } },
  healer_5: { id: "healer_5", characterClass: "Healer", stat: "VIT", prerequisiteId: "healer_4", bonuses: { bonusMaxHP: 50, damageBonus: 0.10 } },
};

const ROOT_NODE_BY_CLASS: Readonly<Record<string, string>> = {
  Archer: "archer_0",
  Mage: "mage_0",
  Swordsman: "swordsman_0",
  Healer: "healer_0",
};

function getNode(nodeId: unknown): ConstellationNode | null {
  if (typeof nodeId !== "string" || nodeId.length === 0) return null;
  if (!Object.prototype.hasOwnProperty.call(CONSTELLATION_NODES, nodeId)) return null;
  return CONSTELLATION_NODES[nodeId];
}

function round4(value: number): number {
  return Math.round(value * 10000) / 10000;
}

export type ConstellationUnlockResult =
  | { ok: true; node: ConstellationNode }
  | {
    ok: false;
    reason:
      | "unknown_node"
      | "wrong_class"
      | "already_unlocked"
      | "stat_mismatch"
      | "missing_prerequisite";
  };

export function validateConstellationUnlock(
  selectedClass: unknown,
  unlockedIds: unknown,
  nodeId: unknown,
  requestedStat: unknown
): ConstellationUnlockResult {
  const node = getNode(typeof nodeId === "string" ? nodeId.trim() : "");
  if (!node) {
    return { ok: false, reason: "unknown_node" };
  }
  const cls = typeof selectedClass === "string" ? selectedClass : "";
  if (node.characterClass !== cls) {
    return { ok: false, reason: "wrong_class" };
  }
  const unlockedSet = new Set<string>(
    Array.isArray(unlockedIds)
      ? unlockedIds.filter((id): id is string => typeof id === "string")
      : []
  );
  if (node.prerequisiteId === null || unlockedSet.has(node.id)) {
    return { ok: false, reason: "already_unlocked" };
  }
  const statCode = String(requestedStat || "").trim().toUpperCase();
  if (statCode !== node.stat) {
    return { ok: false, reason: "stat_mismatch" };
  }
  const prereq = getNode(node.prerequisiteId);
  if (!prereq) {
    return { ok: false, reason: "missing_prerequisite" };
  }
  // Root nodes are implicitly unlocked for the class.
  const prereqSatisfied = prereq.prerequisiteId === null || unlockedSet.has(prereq.id);
  if (!prereqSatisfied) {
    return { ok: false, reason: "missing_prerequisite" };
  }
  return { ok: true, node };
}

export function computeConstellationBonuses(
  selectedClass: unknown,
  unlockedIds: unknown
): AggregatedConstellationBonuses {
  const totals: AggregatedConstellationBonuses = {
    critChance: 0,
    damageBonus: 0,
    bossDamageBonus: 0,
    bonusMaxHP: 0,
    damageReduction: 0,
    xpBonus: 0,
    goldBonus: 0,
  };
  const cls = typeof selectedClass === "string" ? selectedClass : "";
  if (!Object.prototype.hasOwnProperty.call(ROOT_NODE_BY_CLASS, cls)) {
    return totals;
  }

  const activeNodeIds = new Set<string>([ROOT_NODE_BY_CLASS[cls]]);
  if (Array.isArray(unlockedIds)) {
    for (const rawId of unlockedIds) {
      const node = getNode(rawId);
      if (node && node.characterClass === cls) {
        activeNodeIds.add(node.id);
      }
    }
  }

  for (const id of activeNodeIds) {
    const node = CONSTELLATION_NODES[id];
    if (!node) continue;
    totals.critChance += node.bonuses.critChance || 0;
    totals.damageBonus += node.bonuses.damageBonus || 0;
    totals.bossDamageBonus += node.bonuses.bossDamageBonus || 0;
    totals.bonusMaxHP += node.bonuses.bonusMaxHP || 0;
    totals.damageReduction += node.bonuses.damageReduction || 0;
    totals.xpBonus += node.bonuses.xpBonus || 0;
    totals.goldBonus += node.bonuses.goldBonus || 0;
  }

  return {
    critChance: Math.min(CONSTELLATION_BONUS_CAPS.critChance, round4(totals.critChance)),
    damageBonus: Math.min(CONSTELLATION_BONUS_CAPS.damageBonus, round4(totals.damageBonus)),
    bossDamageBonus: Math.min(CONSTELLATION_BONUS_CAPS.bossDamageBonus, round4(totals.bossDamageBonus)),
    bonusMaxHP: Math.min(CONSTELLATION_BONUS_CAPS.bonusMaxHP, Math.round(totals.bonusMaxHP)),
    damageReduction: Math.min(CONSTELLATION_BONUS_CAPS.damageReduction, round4(totals.damageReduction)),
    xpBonus: Math.min(CONSTELLATION_BONUS_CAPS.xpBonus, round4(totals.xpBonus)),
    goldBonus: Math.min(CONSTELLATION_BONUS_CAPS.goldBonus, round4(totals.goldBonus)),
  };
}
