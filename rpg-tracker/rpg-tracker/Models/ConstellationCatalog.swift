import Foundation
import CoreGraphics

/// Aggregated passive combat & progression bonuses granted by unlocked Constellation stars.
/// Mirrors `AggregatedConstellationBonuses` and `CONSTELLATION_BONUS_CAPS` in `functions/src/constellationCatalog.ts`.
struct ConstellationPerkBonuses: Equatable, Hashable {
    var damageBonus: Double = 0
    var critChance: Double = 0
    var bossDamageBonus: Double = 0
    var bonusMaxHP: Int = 0
    var damageReduction: Double = 0
    var xpBonus: Double = 0
    var goldBonus: Double = 0

    static let zero = ConstellationPerkBonuses()

    var hasAnyBonus: Bool {
        damageBonus > 0
            || critChance > 0
            || bossDamageBonus > 0
            || bonusMaxHP > 0
            || damageReduction > 0
            || xpBonus > 0
            || goldBonus > 0
    }
}

/// Complete specification of a single star in a hero class's Constellation Skill Tree.
struct ConstellationNodeSpec: Identifiable, Equatable {
    let id: String
    let characterClass: CharacterClass
    let name: String
    let stat: String // "STR", "DEX", "INT", "VIT"
    let prerequisiteId: String?
    let x: CGFloat
    let y: CGFloat
    let index: Int
    let isCapstone: Bool
    let description: String
    let perkSummary: String
    let bonuses: ConstellationPerkBonuses
}

/// Client mirror of `functions/src/constellationCatalog.ts`.
/// Every node ID, class, stat, prerequisite, perk value, and cap matches the server 100%.
enum ConstellationCatalog {
    enum Caps {
        static let damageReduction: Double = 0.30
        static let critChance: Double = 0.35
        static let xpBonus: Double = 0.25
        static let goldBonus: Double = 0.25
        static let damageBonus: Double = 0.35
        static let bossDamageBonus: Double = 0.35
        static let bonusMaxHP: Int = 150
    }

    static let archerNodes: [ConstellationNodeSpec] = [
        ConstellationNodeSpec(
            id: "archer_0",
            characterClass: .archer,
            name: "Root Core",
            stat: "DEX",
            prerequisiteId: nil,
            x: 0,
            y: 100,
            index: 0,
            isCapstone: false,
            description: "Celestial core of the Archer's Path. Sharpens your aim with innate critical precision.",
            perkSummary: "+2% CRIT",
            bonuses: ConstellationPerkBonuses(critChance: 0.02)
        ),
        ConstellationNodeSpec(
            id: "archer_1",
            characterClass: .archer,
            name: "Flex String",
            stat: "DEX",
            prerequisiteId: "archer_0",
            x: -60,
            y: 40,
            index: 1,
            isCapstone: false,
            description: "Increases Dexterity and draw snap for stronger shots across every mode. +1 DEX.",
            perkSummary: "+4% DMG",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.04)
        ),
        ConstellationNodeSpec(
            id: "archer_2",
            characterClass: .archer,
            name: "Wind Shear",
            stat: "DEX",
            prerequisiteId: "archer_1",
            x: -110,
            y: -20,
            index: 2,
            isCapstone: false,
            description: "Ultimate velocity. Arrows slice cleanly through weak points for lethal crits. +1 DEX.",
            perkSummary: "+8% CRIT",
            bonuses: ConstellationPerkBonuses(critChance: 0.08)
        ),
        ConstellationNodeSpec(
            id: "archer_3",
            characterClass: .archer,
            name: "Iron Grip",
            stat: "STR",
            prerequisiteId: "archer_0",
            x: 60,
            y: 40,
            index: 3,
            isCapstone: false,
            description: "Strengthens draw weight to pierce thick raid boss armor. +1 STR.",
            perkSummary: "+5% BOSS DMG",
            bonuses: ConstellationPerkBonuses(bossDamageBonus: 0.05)
        ),
        ConstellationNodeSpec(
            id: "archer_4",
            characterClass: .archer,
            name: "Heavy Arrow",
            stat: "STR",
            prerequisiteId: "archer_3",
            x: 110,
            y: -20,
            index: 4,
            isCapstone: false,
            description: "Devastating kinetic impact built specifically to shatter boss shields. +1 STR.",
            perkSummary: "+12% BOSS DMG",
            bonuses: ConstellationPerkBonuses(bossDamageBonus: 0.12)
        ),
        ConstellationNodeSpec(
            id: "archer_5",
            characterClass: .archer,
            name: "Starlight Sight",
            stat: "VIT",
            prerequisiteId: "archer_0",
            x: 0,
            y: -20,
            index: 5,
            isCapstone: false,
            description: "Calm celestial focus that reinforces stamina and maximum health. +1 VIT.",
            perkSummary: "+25 MAX HP",
            bonuses: ConstellationPerkBonuses(bonusMaxHP: 25)
        ),
        ConstellationNodeSpec(
            id: "archer_6",
            characterClass: .archer,
            name: "Phoenix Arrow",
            stat: "INT",
            prerequisiteId: "archer_5",
            x: 0,
            y: -100,
            index: 6,
            isCapstone: true,
            description: "Capstone Star. Enchants arrows with phoenix fire, amplifying damage and battle spoils. +1 INT.",
            perkSummary: "+6% DMG · +10% XP & GOLD",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.06, xpBonus: 0.10, goldBonus: 0.10)
        ),
    ]

    static let mageNodes: [ConstellationNodeSpec] = [
        ConstellationNodeSpec(
            id: "mage_0",
            characterClass: .mage,
            name: "Staff Base",
            stat: "INT",
            prerequisiteId: nil,
            x: 0,
            y: 110,
            index: 0,
            isCapstone: false,
            description: "The foundation of arcane alignment. Channels ambient starlight into every spell.",
            perkSummary: "+3% DMG",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.03)
        ),
        ConstellationNodeSpec(
            id: "mage_1",
            characterClass: .mage,
            name: "Focus Gem",
            stat: "INT",
            prerequisiteId: "mage_0",
            x: 0,
            y: 40,
            index: 1,
            isCapstone: false,
            description: "Amplifies arcane focus and spell potency across dungeons and arenas. +1 INT.",
            perkSummary: "+5% DMG",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.05)
        ),
        ConstellationNodeSpec(
            id: "mage_2",
            characterClass: .mage,
            name: "Mana Ring",
            stat: "INT",
            prerequisiteId: "mage_1",
            x: 0,
            y: -30,
            index: 2,
            isCapstone: false,
            description: "Deep reservoir of celestial wisdom that enriches XP and Gold from victories. +1 INT.",
            perkSummary: "+10% XP & GOLD",
            bonuses: ConstellationPerkBonuses(xpBonus: 0.10, goldBonus: 0.10)
        ),
        ConstellationNodeSpec(
            id: "mage_3",
            characterClass: .mage,
            name: "Runic Shield",
            stat: "VIT",
            prerequisiteId: "mage_1",
            x: -58,
            y: 10,
            index: 3,
            isCapstone: false,
            description: "Enchanted ward that bolsters health and absorbs incoming enemy strikes. +1 VIT.",
            perkSummary: "+35 HP · -10% DMG TAKEN",
            bonuses: ConstellationPerkBonuses(bonusMaxHP: 35, damageReduction: 0.10)
        ),
        ConstellationNodeSpec(
            id: "mage_4",
            characterClass: .mage,
            name: "Swift Cast",
            stat: "DEX",
            prerequisiteId: "mage_1",
            x: 58,
            y: 10,
            index: 4,
            isCapstone: false,
            description: "Accelerates elemental execution to trigger devastating critical surges. +1 DEX.",
            perkSummary: "+8% CRIT",
            bonuses: ConstellationPerkBonuses(critChance: 0.08)
        ),
        ConstellationNodeSpec(
            id: "mage_5",
            characterClass: .mage,
            name: "Cosmic Sigil",
            stat: "INT",
            prerequisiteId: "mage_2",
            x: 0,
            y: -100,
            index: 5,
            isCapstone: true,
            description: "Capstone Star. Channels stellar collapse magic for massive spell damage and crit rate. +1 INT.",
            perkSummary: "+12% DMG · +8% CRIT",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.12, critChance: 0.08)
        ),
    ]

    static let swordsmanNodes: [ConstellationNodeSpec] = [
        ConstellationNodeSpec(
            id: "swordsman_0",
            characterClass: .swordsman,
            name: "Blade Hilt",
            stat: "STR",
            prerequisiteId: nil,
            x: 0,
            y: 110,
            index: 0,
            isCapstone: false,
            description: "The iron anchor of physical mastery. Hardens your vanguard stance from day one.",
            perkSummary: "+15 MAX HP",
            bonuses: ConstellationPerkBonuses(bonusMaxHP: 15)
        ),
        ConstellationNodeSpec(
            id: "swordsman_1",
            characterClass: .swordsman,
            name: "Heavy Strike",
            stat: "STR",
            prerequisiteId: "swordsman_0",
            x: 0,
            y: 40,
            index: 1,
            isCapstone: false,
            description: "Adds crushing momentum to every blade swing, cleaving through guards. +1 STR.",
            perkSummary: "+6% DMG",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.06)
        ),
        ConstellationNodeSpec(
            id: "swordsman_2",
            characterClass: .swordsman,
            name: "Starlight Guard",
            stat: "VIT",
            prerequisiteId: "swordsman_1",
            x: -60,
            y: 20,
            index: 2,
            isCapstone: false,
            description: "Shield wall forged from stardust, expanding HP and blunting boss blows. +1 VIT.",
            perkSummary: "+35 HP · -8% DMG TAKEN",
            bonuses: ConstellationPerkBonuses(bonusMaxHP: 35, damageReduction: 0.08)
        ),
        ConstellationNodeSpec(
            id: "swordsman_3",
            characterClass: .swordsman,
            name: "Sun Crest",
            stat: "VIT",
            prerequisiteId: "swordsman_1",
            x: 60,
            y: 20,
            index: 3,
            isCapstone: false,
            description: "Radiant crest that fortifies vitality and multiplies battle XP and Gold. +1 VIT.",
            perkSummary: "+20 HP · +10% XP & GOLD",
            bonuses: ConstellationPerkBonuses(bonusMaxHP: 20, xpBonus: 0.10, goldBonus: 0.10)
        ),
        ConstellationNodeSpec(
            id: "swordsman_4",
            characterClass: .swordsman,
            name: "Engraved Runes",
            stat: "INT",
            prerequisiteId: "swordsman_1",
            x: 0,
            y: -30,
            index: 4,
            isCapstone: false,
            description: "Ancient dragon-slayer runes etched along the steel to punish colossal bosses. +1 INT.",
            perkSummary: "+10% BOSS DMG",
            bonuses: ConstellationPerkBonuses(bossDamageBonus: 0.10)
        ),
        ConstellationNodeSpec(
            id: "swordsman_5",
            characterClass: .swordsman,
            name: "Vortex Slash",
            stat: "STR",
            prerequisiteId: "swordsman_4",
            x: 0,
            y: -100,
            index: 5,
            isCapstone: true,
            description: "Capstone Star. Unleashes a twin-blade tempest with ferocious damage and critical strikes. +1 STR.",
            perkSummary: "+12% DMG · +6% CRIT",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.12, critChance: 0.06)
        ),
    ]

    static let healerNodes: [ConstellationNodeSpec] = [
        ConstellationNodeSpec(
            id: "healer_0",
            characterClass: .healer,
            name: "Ankh Core",
            stat: "VIT",
            prerequisiteId: nil,
            x: 0,
            y: 100,
            index: 0,
            isCapstone: false,
            description: "Sacred alignment of enduring life. Expands your vitality from the very first star.",
            perkSummary: "+20 MAX HP",
            bonuses: ConstellationPerkBonuses(bonusMaxHP: 20)
        ),
        ConstellationNodeSpec(
            id: "healer_1",
            characterClass: .healer,
            name: "Solar Flare",
            stat: "VIT",
            prerequisiteId: "healer_0",
            x: 0,
            y: 30,
            index: 1,
            isCapstone: false,
            description: "Warm solar blessing that deepens your health pool for long raids. +1 VIT.",
            perkSummary: "+35 MAX HP",
            bonuses: ConstellationPerkBonuses(bonusMaxHP: 35)
        ),
        ConstellationNodeSpec(
            id: "healer_2",
            characterClass: .healer,
            name: "Aura Wing L",
            stat: "INT",
            prerequisiteId: "healer_1",
            x: -64,
            y: -10,
            index: 2,
            isCapstone: false,
            description: "Divine sanctuary barrier that dampens incoming boss and arena damage. +1 INT.",
            perkSummary: "-12% DMG TAKEN",
            bonuses: ConstellationPerkBonuses(damageReduction: 0.12)
        ),
        ConstellationNodeSpec(
            id: "healer_3",
            characterClass: .healer,
            name: "Aura Wing R",
            stat: "INT",
            prerequisiteId: "healer_1",
            x: 64,
            y: -10,
            index: 3,
            isCapstone: false,
            description: "Focused stellar pulse that sears raid boss weak spots for heavy damage. +1 INT.",
            perkSummary: "+15% BOSS DMG",
            bonuses: ConstellationPerkBonuses(bossDamageBonus: 0.15)
        ),
        ConstellationNodeSpec(
            id: "healer_4",
            characterClass: .healer,
            name: "Sacred Relic",
            stat: "DEX",
            prerequisiteId: "healer_1",
            x: 0,
            y: -45,
            index: 4,
            isCapstone: false,
            description: "Blessed relic that enriches every victory with bonus XP and Gold. +1 DEX.",
            perkSummary: "+12% XP & GOLD",
            bonuses: ConstellationPerkBonuses(xpBonus: 0.12, goldBonus: 0.12)
        ),
        ConstellationNodeSpec(
            id: "healer_5",
            characterClass: .healer,
            name: "Divine Arch",
            stat: "VIT",
            prerequisiteId: "healer_4",
            x: 0,
            y: -110,
            index: 5,
            isCapstone: true,
            description: "Capstone Star. Ultimate celestial bastion granting immense health and radiant strike power. +1 VIT.",
            perkSummary: "+50 MAX HP · +10% DMG",
            bonuses: ConstellationPerkBonuses(damageBonus: 0.10, bonusMaxHP: 50)
        ),
    ]

    static let allNodes: [ConstellationNodeSpec] = archerNodes + mageNodes + swordsmanNodes + healerNodes

    private static let nodesById: [String: ConstellationNodeSpec] = {
        Dictionary(uniqueKeysWithValues: allNodes.map { ($0.id, $0) })
    }()

    static func nodes(for characterClass: CharacterClass) -> [ConstellationNodeSpec] {
        switch characterClass {
        case .archer: return archerNodes
        case .mage: return mageNodes
        case .swordsman: return swordsmanNodes
        case .healer: return healerNodes
        }
    }

    static func node(byId id: String) -> ConstellationNodeSpec? {
        nodesById[id]
    }

    static func rootNode(for characterClass: CharacterClass) -> ConstellationNodeSpec {
        nodes(for: characterClass).first(where: { $0.prerequisiteId == nil }) ?? archerNodes[0]
    }

    static func edges(for characterClass: CharacterClass) -> [(from: ConstellationNodeSpec, to: ConstellationNodeSpec)] {
        let classNodes = nodes(for: characterClass)
        let map = Dictionary(uniqueKeysWithValues: classNodes.map { ($0.id, $0) })
        return classNodes.compactMap { node in
            guard let prereqId = node.prerequisiteId, let parent = map[prereqId] else { return nil }
            return (from: parent, to: node)
        }
    }

    static func isUnlocked(_ node: ConstellationNodeSpec, unlockedIds: [String]) -> Bool {
        if node.prerequisiteId == nil { return true }
        return unlockedIds.contains(node.id)
    }

    static func canUnlock(_ node: ConstellationNodeSpec, unlockedIds: [String]) -> Bool {
        guard !isUnlocked(node, unlockedIds: unlockedIds) else { return false }
        guard let prereqId = node.prerequisiteId, let prereq = nodesById[prereqId] else { return false }
        return isUnlocked(prereq, unlockedIds: unlockedIds)
    }

    /// Aggregates all bonuses for the class's implicitly unlocked root star plus any unlocked stars for that class,
    /// rounding and clamping identically to `computeConstellationBonuses` in `functions/src/constellationCatalog.ts`.
    static func computeBonuses(for characterClass: CharacterClass, unlockedIds: [String]) -> ConstellationPerkBonuses {
        var activeIds = Set<String>([rootNode(for: characterClass).id])
        for rawId in unlockedIds {
            if let spec = nodesById[rawId], spec.characterClass == characterClass {
                activeIds.insert(spec.id)
            }
        }

        var critChance = 0.0
        var damageBonus = 0.0
        var bossDamageBonus = 0.0
        var bonusMaxHP = 0
        var damageReduction = 0.0
        var xpBonus = 0.0
        var goldBonus = 0.0

        for id in activeIds {
            guard let spec = nodesById[id] else { continue }
            critChance += spec.bonuses.critChance
            damageBonus += spec.bonuses.damageBonus
            bossDamageBonus += spec.bonuses.bossDamageBonus
            bonusMaxHP += spec.bonuses.bonusMaxHP
            damageReduction += spec.bonuses.damageReduction
            xpBonus += spec.bonuses.xpBonus
            goldBonus += spec.bonuses.goldBonus
        }

        func round4(_ value: Double) -> Double {
            (value * 10_000.0).rounded() / 10_000.0
        }

        return ConstellationPerkBonuses(
            damageBonus: min(Caps.damageBonus, round4(damageBonus)),
            critChance: min(Caps.critChance, round4(critChance)),
            bossDamageBonus: min(Caps.bossDamageBonus, round4(bossDamageBonus)),
            bonusMaxHP: min(Caps.bonusMaxHP, bonusMaxHP),
            damageReduction: min(Caps.damageReduction, round4(damageReduction)),
            xpBonus: min(Caps.xpBonus, round4(xpBonus)),
            goldBonus: min(Caps.goldBonus, round4(goldBonus))
        )
    }
}
