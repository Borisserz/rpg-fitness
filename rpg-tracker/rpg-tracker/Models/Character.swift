import Foundation
import SwiftUI

enum CharacterClass: String, Codable, CaseIterable, Identifiable {
    case archer = "Archer"
    case mage = "Mage"
    case swordsman = "Swordsman"
    case healer = "Healer"
    
    var id: String { self.rawValue }

    /// Localized display name for this class (uses `Localizable.xcstrings` via `AppLanguageManager`).
    var localizedName: String {
        AppLanguageManager.shared.localized(rawValue)
    }
    
    var primaryExercise: String {
        switch self {
        case .archer: return "Squats"
        case .mage: return "Push-ups"
        case .swordsman: return "Pull-ups"
        case .healer: return "Dips"
        }
    }
    
    var themeColor: Color {
        switch self {
        case .archer: return Theme.archerColor
        case .mage: return Theme.mageColor
        case .swordsman: return Theme.swordsmanColor
        case .healer: return Theme.healerColor
        }
    }
    
    var description: String {
        switch self {
        case .archer:
            return "Uses squats to power arrows. Excels in ranged physical damage, buffs agility and increases team defense."
        case .mage:
            return "Harnesses the energy of push-ups for area destruction. Deals high magic damage and debuffs enemy resistances."
        case .swordsman:
            return "Performs pull-ups to slam blades. Extreme single-target melee damage, massive health pool, acts as team tank."
        case .healer:
            return "Performs chest/tricep dips to restore vitality. Heals injured allies and keeps the team standing in battle."
        }
    }
    
    var baseCombatPower: Int {
        switch self {
        case .archer: return 120
        case .mage: return 140
        case .swordsman: return 150
        case .healer: return 100
        }
    }

    /// Primary Assets.xcassets avatar for this class (bots + HUD fallback).
    var defaultAvatarName: String {
        switch self {
        case .archer: return "avatar_archer"
        case .mage: return "avatar_mage"
        case .swordsman: return "avatar_knight"
        case .healer: return "avatar_healer"
        }
    }

    var fallbackAvatarNames: [String] {
        switch self {
        case .archer: return ["avatar_goblin", "avatar_orc"]
        case .mage: return ["avatar_phoenix", "avatar_dragon"]
        case .swordsman: return ["avatar_shield", "avatar_dumbbell", "avatar_crown"]
        case .healer: return ["avatar_potion", "avatar_crown"]
        }
    }

    /// Fantasy emblem when an image asset is unavailable — never `person.fill`.
    var emblemSymbol: String {
        switch self {
        case .archer: return "scope"
        case .mage: return "flame.fill"
        case .swordsman: return "shield.lefthalf.filled"
        case .healer: return "cross.case.fill"
        }
    }
}

struct CharacterStats: Codable {
    var totalSquats: Int = 0
    var totalPushups: Int = 0
    var totalPullups: Int = 0
    var totalDips: Int = 0

    var totalReps: Int {
        totalSquats + totalPushups + totalPullups + totalDips
    }

    init(totalSquats: Int = 0, totalPushups: Int = 0, totalPullups: Int = 0, totalDips: Int = 0) {
        self.totalSquats = totalSquats
        self.totalPushups = totalPushups
        self.totalPullups = totalPullups
        self.totalDips = totalDips
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalSquats = (try? c.decodeIfPresent(Int.self, forKey: .totalSquats)) ?? 0
        totalPushups = (try? c.decodeIfPresent(Int.self, forKey: .totalPushups)) ?? 0
        totalPullups = (try? c.decodeIfPresent(Int.self, forKey: .totalPullups)) ?? 0
        totalDips = (try? c.decodeIfPresent(Int.self, forKey: .totalDips)) ?? 0
    }
}

struct ClassProgression: Codable {
    var level: Int = 1
    var xp: Int = 0
    var totalReps: Int = 0
    var storyStage: Int = 1

    init(level: Int = 1, xp: Int = 0, totalReps: Int = 0, storyStage: Int = 1) {
        self.level = level
        self.xp = xp
        self.totalReps = totalReps
        self.storyStage = storyStage
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = max(1, (try? c.decodeIfPresent(Int.self, forKey: .level)) ?? 1)
        xp = max(0, (try? c.decodeIfPresent(Int.self, forKey: .xp)) ?? 0)
        totalReps = max(0, (try? c.decodeIfPresent(Int.self, forKey: .totalReps)) ?? 0)
        storyStage = max(1, (try? c.decodeIfPresent(Int.self, forKey: .storyStage)) ?? 1)
    }
}

/// Subset of server-managed `fitrpgRewardBudget` decoded on the client for daily cap & per-clan boss chest tracking.
struct FitRPGRewardBudget: Codable, Equatable {
    var day: String? = nil
    var workoutReps: Int? = nil
    var workoutXp: Int? = nil
    var workoutGold: Int? = nil
    var clanBossClaimedByClan: [String: Int]? = nil
}

struct Character: Codable, Identifiable {
    var id: String // Matches FirebaseAuth UID
    var username: String
    var selectedClass: CharacterClass
    var energy: Int = 100
    var maxEnergy: Int = 100
    var basePower: Int = 100
    var gold: Int = 0
    var avatarName: String? = "avatar_knight"
    
    var statPoints: Int = 0
    var baseStrength: Int = 10
    var baseDexterity: Int = 10
    var baseIntelligence: Int = 10
    var baseVitality: Int = 10
    
    var stats: CharacterStats = CharacterStats()
    var equippedWeaponId: String? = nil
    var equippedArmorId: String? = nil
    var equippedRingId: String? = nil
    var equippedAmuletId: String? = nil
    var ownedEquipmentIds: [String] = ["w_arch_1", "a_arch_1", "w_mage_1", "a_mage_1", "w_swor_1", "a_swor_1", "w_heal_1", "a_heal_1"]
    var clanId: String? = nil
    var pvpWins: Int? = 0
    var pvpTrophies: Int? = 0
    
    var friends: [String]? = []
    var friendRequests: [String]? = []
    
    var currentLevel: Int? = 1
    
    /// Per-class trophies: key = CharacterClass.rawValue, value = trophy count
    /// Archer earns trophies from squats PvP, Mage from push-ups PvP, etc.
    var classTrophies: [String: Int]? = nil
    
    var fcmToken: String? = nil
    var lastActive: Date? = nil
    var lastHealthSyncDate: Date? = nil
    var unlockedConstellationIds: [String]? = []
    var currentStreak: Int? = 0
    var bestStreak: Int? = 0
    var lastWorkoutDate: Date? = nil
    var claimedClanBossCycles: Int? = 0
    /// Server-managed reward budget containing per-clan boss chest claim counts.
    var fitrpgRewardBudget: FitRPGRewardBudget? = nil
    /// Server-managed UTC day map of claimed daily quest IDs.
    var claimedDailyQuests: [String: [String]]? = nil
    /// Server-managed hourly World Boss raid attempt counter & window start.
    var worldBossAttackCount: Int? = nil
    var worldBossAttackWindowStart: Date? = nil
    
    var unwrappedPvPWins: Int { pvpWins ?? 0 }
    var unwrappedPvPTrophies: Int { pvpTrophies ?? 0 }
    var unwrappedFriends: [String] { friends ?? [] }
    var unwrappedFriendRequests: [String] { friendRequests ?? [] }
    var unwrappedConstellations: [String] { unlockedConstellationIds ?? [] }
    /// Aggregated passive bonuses from the active class's unlocked Constellation stars (matches server catalog).
    var constellationBonuses: ConstellationPerkBonuses {
        ConstellationCatalog.computeBonuses(for: selectedClass, unlockedIds: unwrappedConstellations)
    }
    var unwrappedStreak: Int { currentStreak ?? 0 }
    var unwrappedBestStreak: Int { max(bestStreak ?? 0, unwrappedStreak) }
    var unwrappedClaimedClanCycles: Int { claimedClanBossCycles ?? 0 }

    /// Remaining free-training reps eligible for XP/Gold today according to the server reward budget.
    func remainingFreeTrainingRepsToday(utcDayKey: String = DailyQuestProgressStore.utcDayKey()) -> Int {
        guard let budget = fitrpgRewardBudget, budget.day == utcDayKey else {
            return 50
        }
        let repsRoom = max(0, 50 - max(0, budget.workoutReps ?? 0))
        let xpRoom = max(0, FitRPGEconomyCaps.activityXP - max(0, budget.workoutXp ?? 0))
        let goldRoom = max(0, FitRPGEconomyCaps.activityGold - max(0, budget.workoutGold ?? 0))
        if xpRoom <= 0 && goldRoom <= 0 {
            return 0
        }
        return repsRoom
    }

    static let worldBossAttacksPerHour = 20

    /// Remaining World Boss attacks in the current 1-hour server rolling window.
    func worldBossAttacksRemaining(now: Date = Date()) -> Int {
        guard let windowStart = worldBossAttackWindowStart,
              now.timeIntervalSince(windowStart) <= 3600 else {
            return Self.worldBossAttacksPerHour
        }
        let used = max(0, worldBossAttackCount ?? 0)
        return max(0, Self.worldBossAttacksPerHour - used)
    }

    /// Matches server `readClanBossClaimedCycles`: uses per-clan claim counts when present so switching clans stays accurate.
    func claimedClanBossCycles(for clanId: String) -> Int {
        if let perClan = fitrpgRewardBudget?.clanBossClaimedByClan, !perClan.isEmpty {
            return max(0, perClan[clanId] ?? 0)
        }
        return max(0, claimedClanBossCycles ?? 0)
    }
    
    /// Returns trophies for the specified class. Falls back to the single pvpTrophies
    /// value if the per-class dict hasn't been populated yet (migration).
    func trophies(for cls: CharacterClass) -> Int {
        if let dict = classTrophies, let val = dict[cls.rawValue] {
            return val
        }
        // Fallback: only return the old pvpTrophies value for the currently selected class
        if cls == selectedClass {
            return pvpTrophies ?? 0
        }
        return 0
    }
    
    /// Returns trophies for the currently selected class.
    var currentClassTrophies: Int { trophies(for: selectedClass) }
    
    var isOnline: Bool {
        guard let lastActive = lastActive else { return false }
        // Online if active in the last 15 minutes
        return Date().timeIntervalSince(lastActive) < 900
    }
    
    // Track stats and progression for each class independently
    var progressions: [String: ClassProgression] = [
        CharacterClass.archer.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1),
        CharacterClass.mage.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1),
        CharacterClass.swordsman.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1),
        CharacterClass.healer.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
    ]
    
    enum CodingKeys: String, CodingKey {
        case id, username, selectedClass, energy, maxEnergy, basePower, gold, avatarName
        case statPoints, baseStrength, baseDexterity, baseIntelligence, baseVitality
        case stats, equippedWeaponId, equippedArmorId, equippedRingId, equippedAmuletId
        case ownedEquipmentIds, clanId, pvpWins, pvpTrophies, friends, friendRequests
        case currentLevel, classTrophies, fcmToken, lastActive, lastHealthSyncDate
        case unlockedConstellationIds, currentStreak, bestStreak, lastWorkoutDate
        case progressions, claimedDailyQuests, claimedClanBossCycles, fitrpgRewardBudget
        case worldBossAttackCount, worldBossAttackWindowStart
    }

    private enum PublicMetadataKeys: String, CodingKey {
        case lastActiveMs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        username = (try? c.decodeIfPresent(String.self, forKey: .username)) ?? "Hero"
        selectedClass = (try? c.decodeIfPresent(CharacterClass.self, forKey: .selectedClass)) ?? .archer
        energy = (try? c.decodeIfPresent(Int.self, forKey: .energy)) ?? 100
        maxEnergy = (try? c.decodeIfPresent(Int.self, forKey: .maxEnergy)) ?? 100
        basePower = (try? c.decodeIfPresent(Int.self, forKey: .basePower)) ?? 100
        gold = (try? c.decodeIfPresent(Int.self, forKey: .gold)) ?? 0
        avatarName = (try? c.decodeIfPresent(String.self, forKey: .avatarName)) ?? selectedClass.defaultAvatarName
        statPoints = (try? c.decodeIfPresent(Int.self, forKey: .statPoints)) ?? 0
        baseStrength = (try? c.decodeIfPresent(Int.self, forKey: .baseStrength)) ?? 10
        baseDexterity = (try? c.decodeIfPresent(Int.self, forKey: .baseDexterity)) ?? 10
        baseIntelligence = (try? c.decodeIfPresent(Int.self, forKey: .baseIntelligence)) ?? 10
        baseVitality = (try? c.decodeIfPresent(Int.self, forKey: .baseVitality)) ?? 10
        stats = (try? c.decodeIfPresent(CharacterStats.self, forKey: .stats)) ?? CharacterStats()
        equippedWeaponId = try? c.decodeIfPresent(String.self, forKey: .equippedWeaponId)
        equippedArmorId = try? c.decodeIfPresent(String.self, forKey: .equippedArmorId)
        equippedRingId = try? c.decodeIfPresent(String.self, forKey: .equippedRingId)
        equippedAmuletId = try? c.decodeIfPresent(String.self, forKey: .equippedAmuletId)
        ownedEquipmentIds = (try? c.decodeIfPresent([String].self, forKey: .ownedEquipmentIds)) ?? ["w_arch_1", "a_arch_1", "w_mage_1", "a_mage_1", "w_swor_1", "a_swor_1", "w_heal_1", "a_heal_1"]
        clanId = try? c.decodeIfPresent(String.self, forKey: .clanId)
        pvpWins = (try? c.decodeIfPresent(Int.self, forKey: .pvpWins)) ?? 0
        pvpTrophies = (try? c.decodeIfPresent(Int.self, forKey: .pvpTrophies)) ?? 0
        friends = (try? c.decodeIfPresent([String].self, forKey: .friends)) ?? []
        friendRequests = (try? c.decodeIfPresent([String].self, forKey: .friendRequests)) ?? []
        currentLevel = try? c.decodeIfPresent(Int.self, forKey: .currentLevel)
        classTrophies = try? c.decodeIfPresent([String: Int].self, forKey: .classTrophies)
        fcmToken = try? c.decodeIfPresent(String.self, forKey: .fcmToken)
        if let decodedDate = try? c.decodeIfPresent(Date.self, forKey: .lastActive) {
            lastActive = decodedDate
        } else if let pubContainer = try? decoder.container(keyedBy: PublicMetadataKeys.self),
                  let ms = try? pubContainer.decodeIfPresent(Double.self, forKey: .lastActiveMs),
                  ms > 0 {
            lastActive = Date(timeIntervalSince1970: ms / 1000.0)
        } else {
            lastActive = nil
        }
        lastHealthSyncDate = try? c.decodeIfPresent(Date.self, forKey: .lastHealthSyncDate)
        unlockedConstellationIds = (try? c.decodeIfPresent([String].self, forKey: .unlockedConstellationIds)) ?? []
        currentStreak = (try? c.decodeIfPresent(Int.self, forKey: .currentStreak)) ?? 0
        bestStreak = (try? c.decodeIfPresent(Int.self, forKey: .bestStreak)) ?? 0
        lastWorkoutDate = try? c.decodeIfPresent(Date.self, forKey: .lastWorkoutDate)
        claimedDailyQuests = try? c.decodeIfPresent([String: [String]].self, forKey: .claimedDailyQuests)
        claimedClanBossCycles = (try? c.decodeIfPresent(Int.self, forKey: .claimedClanBossCycles)) ?? 0
        fitrpgRewardBudget = try? c.decodeIfPresent(FitRPGRewardBudget.self, forKey: .fitrpgRewardBudget)
        worldBossAttackCount = try? c.decodeIfPresent(Int.self, forKey: .worldBossAttackCount)
        worldBossAttackWindowStart = try? c.decodeIfPresent(Date.self, forKey: .worldBossAttackWindowStart)

        let rawDecodedProg = (try? c.decodeIfPresent([String: ClassProgression].self, forKey: .progressions)) ?? [:]
        var decodedProg = rawDecodedProg
        for cls in CharacterClass.allCases where decodedProg[cls.rawValue] == nil {
            decodedProg[cls.rawValue] = ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
        }
        // Only migrate legacy currentLevel when progressions map was completely absent.
        if rawDecodedProg.isEmpty, let lvl = currentLevel, (decodedProg[selectedClass.rawValue]?.level ?? 1) < lvl {
            var p = decodedProg[selectedClass.rawValue] ?? ClassProgression()
            p.level = lvl
            decodedProg[selectedClass.rawValue] = p
        }
        progressions = decodedProg
    }

    // Custom initializer to match mock initialization calls in services & viewmodels
    init(
        id: String,
        username: String,
        selectedClass: CharacterClass,
        level: Int = 1,
        xp: Int = 0,
        gold: Int = 0,
        energy: Int = 100,
        maxEnergy: Int = 100,
        basePower: Int = 100,
        statPoints: Int = 0,
        baseStrength: Int = 10,
        baseDexterity: Int = 10,
        baseIntelligence: Int = 10,
        baseVitality: Int = 10,
        stats: CharacterStats = CharacterStats(),
        equippedWeaponId: String? = nil,
        equippedArmorId: String? = nil,
        equippedRingId: String? = nil,
        equippedAmuletId: String? = nil,
        ownedEquipmentIds: [String]? = nil,
        clanId: String? = nil,
        pvpWins: Int = 0,
        pvpTrophies: Int = 0,
        friends: [String] = [],
        friendRequests: [String] = [],
        fcmToken: String? = nil,
        lastActive: Date? = nil,
        lastHealthSyncDate: Date? = nil,
        progressions: [String: ClassProgression]? = nil,
        avatarName: String? = "avatar_knight",
        claimedDailyQuests: [String: [String]]? = nil
    ) {
        self.id = id
        self.username = username
        self.selectedClass = selectedClass
        self.energy = energy
        self.maxEnergy = maxEnergy
        self.basePower = basePower
        self.statPoints = statPoints
        self.lastActive = lastActive
        self.baseStrength = baseStrength
        self.baseDexterity = baseDexterity
        self.baseIntelligence = baseIntelligence
        self.baseVitality = baseVitality
        self.gold = gold
        self.avatarName = avatarName ?? "avatar_knight"
        self.stats = stats
        self.equippedWeaponId = equippedWeaponId
        self.equippedArmorId = equippedArmorId
        self.equippedRingId = equippedRingId
        self.equippedAmuletId = equippedAmuletId
        self.ownedEquipmentIds = ownedEquipmentIds ?? ["w_arch_1", "a_arch_1", "w_mage_1", "a_mage_1", "w_swor_1", "a_swor_1", "w_heal_1", "a_heal_1"]
        self.clanId = clanId
        self.pvpWins = pvpWins
        self.pvpTrophies = pvpTrophies
        self.friends = friends
        self.friendRequests = friendRequests
        self.fcmToken = fcmToken
        self.lastHealthSyncDate = lastHealthSyncDate
        self.claimedDailyQuests = claimedDailyQuests
        
        var baseProgressions = progressions ?? [
            CharacterClass.archer.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1),
            CharacterClass.mage.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1),
            CharacterClass.swordsman.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1),
            CharacterClass.healer.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
        ]
        
        if progressions == nil {
            baseProgressions[selectedClass.rawValue] = ClassProgression(level: level, xp: xp, totalReps: stats.totalReps, storyStage: 1)
        }
        self.progressions = baseProgressions
    }
    
    mutating func buyArmor(_ armor: EquipmentItem) {
        guard !ownedEquipmentIds.contains(armor.id), gold >= armor.cost else { return }
        gold -= armor.cost
        ownedEquipmentIds.append(armor.id)
    }

    /// Universal buy: deducts gold and adds to owned list regardless of slot.
    mutating func buyItem(_ item: EquipmentItem) {
        guard !ownedEquipmentIds.contains(item.id), gold >= item.cost else { return }
        gold -= item.cost
        ownedEquipmentIds.append(item.id)
    }
    
    mutating func equipArmor(itemId: String) {
        if ownedEquipmentIds.contains(itemId) {
            equippedArmorId = itemId
        }
    }
    
    mutating func equipWeapon(itemId: String) {
        if ownedEquipmentIds.contains(itemId) {
            equippedWeaponId = itemId
        }
    }
    
    mutating func equipRing(itemId: String) {
        if ownedEquipmentIds.contains(itemId) {
            equippedRingId = itemId
        }
    }
    
    mutating func equipAmulet(itemId: String) {
        if ownedEquipmentIds.contains(itemId) {
            equippedAmuletId = itemId
        }
    }
    
    // Helper to get actual Equipment objects
    var equippedWeapon: EquipmentItem? {
        guard let id = equippedWeaponId else { return nil }
        return EquipmentItem.findWeapon(by: id) ?? EquipmentItem.allShopArmors.first(where: { $0.id == id && $0.slot == .weapon })
    }
    
    var equippedArmor: EquipmentItem? {
        guard let id = equippedArmorId else { return nil }
        return EquipmentItem.findArmor(by: id)
    }
    
    var equippedRing: EquipmentItem? {
        guard let id = equippedRingId else { return nil }
        return EquipmentItem.findRing(by: id)
    }
    
    var equippedAmulet: EquipmentItem? {
        guard let id = equippedAmuletId else { return nil }
        return EquipmentItem.findAmulet(by: id)
    }
    
    var totalDefense: Int {
        let gearDef = (equippedArmor?.defense ?? 0) + (equippedWeapon?.defense ?? 0) + (equippedRing?.defense ?? 0) + (equippedAmulet?.defense ?? 0)
        return gearDef + (baseVitality * 2)
    }
    
    // Computed Properties mapped to the currently active class
    var level: Int {
        progressions[selectedClass.rawValue]?.level ?? 1
    }

    /// Highest level achieved across `currentLevel` and all 4 class progressions (matches Global leaderboard sort).
    var maxClassLevel: Int {
        let progMax = progressions.values.map(\.level).max() ?? 1
        return max(1, max(currentLevel ?? 1, progMax))
    }

    /// Level for a specific class tab (used by per-class leaderboards).
    func level(for cls: CharacterClass) -> Int {
        max(1, progressions[cls.rawValue]?.level ?? 1)
    }

    /// Total reps recorded for a specific class progression.
    func reps(for cls: CharacterClass) -> Int {
        max(0, progressions[cls.rawValue]?.totalReps ?? 0)
    }
    
    var xp: Int {
        progressions[selectedClass.rawValue]?.xp ?? 0
    }
    
    var xpForNextLevel: Int {
        level * 150 // Linear difficulty scale
    }
    
    var storyStage: Int {
        progressions[selectedClass.rawValue]?.storyStage ?? 1
    }
    
    var combatPower: Int {
        let levelMultiplier = 1.0 + (Double(level - 1) * 0.1)
        let equippedSlots: [EquipmentItem?] = [equippedWeapon, equippedArmor, equippedRing, equippedAmulet]
        var gearBonus = 0
        for item in equippedSlots {
            if let item, item.classRestriction == nil || item.classRestriction == selectedClass {
                gearBonus += item.combatPowerBonus
            }
        }
        
        // All 4 attributes contribute to Combat Power (primary 2x, secondary 1x, off-stats 0.5x)
        let statBonus: Int
        switch selectedClass {
        case .swordsman:
            statBonus = baseStrength * 2 + baseVitality + (baseDexterity + baseIntelligence) / 2
        case .archer:
            statBonus = baseDexterity * 2 + baseStrength + (baseVitality + baseIntelligence) / 2
        case .mage:
            statBonus = baseIntelligence * 2 + baseVitality + (baseDexterity + baseStrength) / 2
        case .healer:
            statBonus = baseVitality * 2 + baseIntelligence + (baseStrength + baseDexterity) / 2
        }
        
        let raw = Int(Double(basePower + selectedClass.baseCombatPower + statBonus + gearBonus) * levelMultiplier)
        return min(10_000, max(50, raw))
    }

    mutating func recordWorkoutStreak(on date: Date = Date()) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        if let last = lastWorkoutDate {
            let lastDay = calendar.startOfDay(for: last)
            let daysBetween = calendar.dateComponents([.day], from: lastDay, to: today).day ?? 0
            if daysBetween == 0 {
                currentStreak = max(1, currentStreak ?? 1)
            } else if daysBetween == 1 {
                currentStreak = (currentStreak ?? 0) + 1
            } else {
                currentStreak = 1
            }
        } else {
            currentStreak = 1
        }
        bestStreak = max(bestStreak ?? 0, currentStreak ?? 1)
        lastWorkoutDate = date
    }
    
    mutating func allocateStatPoint(stat: String) {
        guard statPoints > 0 else { return }
        switch stat {
        case "STR": baseStrength += 1
        case "DEX": baseDexterity += 1
        case "INT": baseIntelligence += 1
        case "VIT": baseVitality += 1
        default: return
        }
        statPoints -= 1
    }

    mutating func rollbackStatPoint(stat: String) {
        switch stat {
        case "STR": baseStrength = max(10, baseStrength - 1)
        case "DEX": baseDexterity = max(10, baseDexterity - 1)
        case "INT": baseIntelligence = max(10, baseIntelligence - 1)
        case "VIT": baseVitality = max(10, baseVitality - 1)
        default: return
        }
        statPoints += 1
    }
    
    mutating func normalizeProgression() -> Bool {
        var prog = progressions[selectedClass.rawValue] ?? ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
        var leveledUp = false
        while prog.xp >= max(150, prog.level * 150) {
            prog.xp -= max(150, prog.level * 150)
            prog.level += 1
            maxEnergy += 5
            energy = maxEnergy // Restore energy on level up
            basePower += 15
            statPoints += 3
            leveledUp = true
        }
        progressions[selectedClass.rawValue] = prog
        currentLevel = maxClassLevel
        return leveledUp
    }

    mutating func addXP(_ amount: Int) -> Bool {
        guard amount > 0 else { return false }
        var prog = progressions[selectedClass.rawValue] ?? ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
        prog.xp += amount
        progressions[selectedClass.rawValue] = prog
        return normalizeProgression()
    }
    
    mutating func recordReps(for cls: CharacterClass, count: Int) {
        var prog = progressions[cls.rawValue] ?? ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
        prog.totalReps += count
        progressions[cls.rawValue] = prog
        
        // Sync to retro-compatible stats struct
        switch cls {
        case .archer: stats.totalSquats += count
        case .mage: stats.totalPushups += count
        case .swordsman: stats.totalPullups += count
        case .healer: stats.totalDips += count
        }
    }
    
    mutating func advanceStoryStage(completedStage: Int) {
        var prog = progressions[selectedClass.rawValue] ?? ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
        if completedStage >= prog.storyStage {
            prog.storyStage = completedStage + 1
            progressions[selectedClass.rawValue] = prog
        }
    }
}
