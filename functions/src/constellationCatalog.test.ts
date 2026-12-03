import {
  CONSTELLATION_NODES,
  computeConstellationBonuses,
  validateConstellationUnlock,
} from "./constellationCatalog";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

// All 4 classes & exact node counts (Archer: 7, Mage: 6, Swordsman: 6, Healer: 6 -> 25 total)
assert(Object.keys(CONSTELLATION_NODES).length === 25, "expected 25 constellation nodes");
for (let i = 0; i <= 6; i++) assert(Boolean(CONSTELLATION_NODES[`archer_${i}`]), `archer_${i} exists`);
for (let i = 0; i <= 5; i++) assert(Boolean(CONSTELLATION_NODES[`mage_${i}`]), `mage_${i} exists`);
for (let i = 0; i <= 5; i++) assert(Boolean(CONSTELLATION_NODES[`swordsman_${i}`]), `swordsman_${i} exists`);
for (let i = 0; i <= 5; i++) assert(Boolean(CONSTELLATION_NODES[`healer_${i}`]), `healer_${i} exists`);

// Root nodes are implicitly included in computeConstellationBonuses even with empty unlockedIds
{
  const archerBase = computeConstellationBonuses("Archer", []);
  assert(archerBase.critChance === 0.02, `expected Archer root critChance 0.02, got ${archerBase.critChance}`);
  assert(archerBase.damageBonus === 0, "Archer root damageBonus 0");

  const mageBase = computeConstellationBonuses("Mage", []);
  assert(mageBase.damageBonus === 0.03, `expected Mage root damageBonus 0.03, got ${mageBase.damageBonus}`);

  const sworBase = computeConstellationBonuses("Swordsman", []);
  assert(sworBase.bonusMaxHP === 15, `expected Swordsman root bonusMaxHP 15, got ${sworBase.bonusMaxHP}`);

  const healBase = computeConstellationBonuses("Healer", []);
  assert(healBase.bonusMaxHP === 20, `expected Healer root bonusMaxHP 20, got ${healBase.bonusMaxHP}`);
}

// Duplicate root in unlockedIds must NOT double-count
{
  const dupRoot = computeConstellationBonuses("Archer", ["archer_0", "archer_0"]);
  assert(dupRoot.critChance === 0.02, "root node must not double-count");
}

// Cross-class unlocked nodes are ignored for active class bonuses
{
  const archerWithMage = computeConstellationBonuses("Archer", ["mage_1", "mage_5", "healer_5"]);
  assert(archerWithMage.critChance === 0.02 && archerWithMage.damageBonus === 0 && archerWithMage.bonusMaxHP === 0,
    "cross-class nodes do not contribute to active class bonuses");
}

// Full tree bonuses per class match exact catalog values & respect caps
{
  const fullArcher = computeConstellationBonuses("Archer", [
    "archer_1", "archer_2", "archer_3", "archer_4", "archer_5", "archer_6",
  ]);
  assert(fullArcher.critChance === 0.10, `full Archer critChance 0.10, got ${fullArcher.critChance}`);
  assert(fullArcher.damageBonus === 0.10, `full Archer damageBonus 0.10, got ${fullArcher.damageBonus}`);
  assert(fullArcher.bossDamageBonus === 0.17, `full Archer bossDamageBonus 0.17, got ${fullArcher.bossDamageBonus}`);
  assert(fullArcher.bonusMaxHP === 25, `full Archer bonusMaxHP 25, got ${fullArcher.bonusMaxHP}`);
  assert(fullArcher.xpBonus === 0.10 && fullArcher.goldBonus === 0.10, "full Archer xp/gold bonus 0.10");

  const fullMage = computeConstellationBonuses("Mage", [
    "mage_1", "mage_2", "mage_3", "mage_4", "mage_5",
  ]);
  assert(fullMage.damageBonus === 0.20, `full Mage damageBonus 0.20, got ${fullMage.damageBonus}`);
  assert(fullMage.critChance === 0.16, `full Mage critChance 0.16, got ${fullMage.critChance}`);
  assert(fullMage.bonusMaxHP === 35, `full Mage bonusMaxHP 35, got ${fullMage.bonusMaxHP}`);
  assert(fullMage.damageReduction === 0.10, `full Mage DR 0.10, got ${fullMage.damageReduction}`);
  assert(fullMage.xpBonus === 0.10 && fullMage.goldBonus === 0.10, "full Mage xp/gold bonus 0.10");

  const fullSwor = computeConstellationBonuses("Swordsman", [
    "swordsman_1", "swordsman_2", "swordsman_3", "swordsman_4", "swordsman_5",
  ]);
  assert(fullSwor.bonusMaxHP === 70, `full Swordsman bonusMaxHP 70, got ${fullSwor.bonusMaxHP}`);
  assert(fullSwor.damageBonus === 0.18, `full Swordsman damageBonus 0.18, got ${fullSwor.damageBonus}`);
  assert(fullSwor.damageReduction === 0.08, `full Swordsman DR 0.08, got ${fullSwor.damageReduction}`);
  assert(fullSwor.bossDamageBonus === 0.10, `full Swordsman bossDamageBonus 0.10, got ${fullSwor.bossDamageBonus}`);
  assert(fullSwor.critChance === 0.06, `full Swordsman critChance 0.06, got ${fullSwor.critChance}`);
  assert(fullSwor.xpBonus === 0.10 && fullSwor.goldBonus === 0.10, "full Swordsman xp/gold bonus 0.10");

  const fullHealer = computeConstellationBonuses("Healer", [
    "healer_1", "healer_2", "healer_3", "healer_4", "healer_5",
  ]);
  assert(fullHealer.bonusMaxHP === 105, `full Healer bonusMaxHP 105, got ${fullHealer.bonusMaxHP}`);
  assert(fullHealer.damageReduction === 0.12, `full Healer DR 0.12, got ${fullHealer.damageReduction}`);
  assert(fullHealer.bossDamageBonus === 0.15, `full Healer bossDamageBonus 0.15, got ${fullHealer.bossDamageBonus}`);
  assert(fullHealer.xpBonus === 0.12 && fullHealer.goldBonus === 0.12, "full Healer xp/gold bonus 0.12");
  assert(fullHealer.damageBonus === 0.10, `full Healer damageBonus 0.10, got ${fullHealer.damageBonus}`);
}

// Validation tests: unknown node, prototype key, wrong class, missing prereq, mismatched stat, root/already unlocked
{
  const unknown = validateConstellationUnlock("Archer", [], "archer_99", "DEX");
  assert(!unknown.ok && unknown.reason === "unknown_node", "rejects unknown node");

  const proto = validateConstellationUnlock("Archer", [], "constructor", "DEX");
  assert(!proto.ok && proto.reason === "unknown_node", "rejects prototype key");

  const wrongClass = validateConstellationUnlock("Mage", [], "archer_1", "DEX");
  assert(!wrongClass.ok && wrongClass.reason === "wrong_class", "rejects wrong class node");

  const rootAgain = validateConstellationUnlock("Archer", [], "archer_0", "DEX");
  assert(!rootAgain.ok && rootAgain.reason === "already_unlocked", "root node is already free/unlocked");

  const firstTierOk = validateConstellationUnlock("Archer", [], "archer_1", "DEX");
  assert(firstTierOk.ok, "tier-1 node whose prereq is root succeeds even with empty unlockedIds");

  const dupUnlock = validateConstellationUnlock("Archer", ["archer_1"], "archer_1", "DEX");
  assert(!dupUnlock.ok && dupUnlock.reason === "already_unlocked", "rejects already unlocked node");

  const statMismatch = validateConstellationUnlock("Archer", [], "archer_1", "STR");
  assert(!statMismatch.ok && statMismatch.reason === "stat_mismatch", "rejects mismatched stat");

  const missingPrereq = validateConstellationUnlock("Archer", [], "archer_2", "DEX");
  assert(!missingPrereq.ok && missingPrereq.reason === "missing_prerequisite", "rejects unmet prerequisite");

  const prereqMet = validateConstellationUnlock("Archer", ["archer_1"], "archer_2", "DEX");
  assert(prereqMet.ok, "allows tier-2 node once tier-1 prerequisite is unlocked");

  const mageBranch = validateConstellationUnlock("Mage", ["mage_1"], "mage_3", "VIT");
  assert(mageBranch.ok, "allows Mage VIT branch after mage_1");

  const healerCapstoneMissing = validateConstellationUnlock("Healer", ["healer_1"], "healer_5", "VIT");
  assert(!healerCapstoneMissing.ok && healerCapstoneMissing.reason === "missing_prerequisite", "healer_5 requires healer_4");

  const healerCapstoneOk = validateConstellationUnlock("Healer", ["healer_1", "healer_4"], "healer_5", "VIT");
  assert(healerCapstoneOk.ok, "healer_5 allowed once healer_4 unlocked");
}

console.log("constellationCatalog.test.ts: OK");
