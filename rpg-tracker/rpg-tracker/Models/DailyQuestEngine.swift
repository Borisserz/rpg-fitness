import Foundation
import SwiftUI
import Combine

// MARK: – Quest definition

struct DailyQuest: Identifiable {
    let id: String
    let title: String
    let description: String
    let icon: String
    let iconColor: Color
    let xpReward: Int
    let goldReward: Int
    let targetCount: Int
    let questType: QuestType

    enum QuestType: String {
        case squats, pushups, pullups, dips
        case pvpMatch, dungeonRun
        case steps, calories
        case equipItem, visitShop
        case goldEarned
        case generic
    }
}

// MARK: – Persistent Daily Quest Progress Store

struct DailyQuestProgress: Codable, Equatable {
    var dateKey: String
    var squats: Int = 0
    var pushups: Int = 0
    var pullups: Int = 0
    var dips: Int = 0
    var pvpMatches: Int = 0
    var dungeonRuns: Int = 0
    var steps: Int = 0
    var calories: Int = 0
    var equipItemCount: Int = 0
    var shopVisits: Int = 0
    var goldEarned: Int = 0
    var claimedQuestIds: [String] = []
    var bonusChestClaimed: Bool = false
}

@MainActor
final class DailyQuestStore: ObservableObject {
    static let shared = DailyQuestStore()

    private let storageKey = "fitrpg_daily_quest_progress_v1"
    @Published private(set) var todayProgress: DailyQuestProgress

    private static var currentDateKey: String {
        DailyQuestProgressStore.utcDayKey()
    }

    private init() {
        let today = Self.currentDateKey
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(DailyQuestProgress.self, from: data),
           decoded.dateKey == today {
            self.todayProgress = decoded
        } else {
            self.todayProgress = DailyQuestProgress(dateKey: today)
        }
    }

    /// Read-only view of today's progress: returns an empty struct if the stored dateKey is stale,
    /// NEVER mutating `@Published var todayProgress` during SwiftUI view evaluation.
    private var activeTodayProgress: DailyQuestProgress {
        let today = Self.currentDateKey
        return todayProgress.dateKey == today ? todayProgress : DailyQuestProgress(dateKey: today)
    }

    private func ensureToday() {
        let today = Self.currentDateKey
        if todayProgress.dateKey != today {
            todayProgress = DailyQuestProgress(dateKey: today)
            save()
        }
    }

    /// Explicit day-rollover entry point safe to call from `.onAppear`, `scenePhase == .active`, or mutations.
    func rolloverIfNeeded() {
        ensureToday()
    }

    /// Test helper to inject a progress snapshot (e.g., stale dateKey) without persisting to UserDefaults.
    func applyProgressSnapshotForTesting(_ progress: DailyQuestProgress) {
        todayProgress = progress
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(todayProgress) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }

    func resetForAccountSwitch() {
        todayProgress = DailyQuestProgress(dateKey: Self.currentDateKey)
        UserDefaults.standard.removeObject(forKey: storageKey)
        UserDefaults.standard.removeObject(forKey: "dailyQuestProgressDate")
        UserDefaults.standard.removeObject(forKey: "dailyQuestProgressCounts")
        UserDefaults.standard.removeObject(forKey: "dailyQuestClaimedIds")
    }

    func recordReps(for cls: CharacterClass, count: Int) {
        guard count > 0 else { return }
        ensureToday()
        switch cls {
        case .archer: todayProgress.squats += count
        case .mage: todayProgress.pushups += count
        case .swordsman: todayProgress.pullups += count
        case .healer: todayProgress.dips += count
        }
        save()
    }

    func recordPvPWin() {
        ensureToday()
        todayProgress.pvpMatches += 1
        save()
    }

    func recordDungeonClear() {
        ensureToday()
        todayProgress.dungeonRuns += 1
        save()
    }

    func recordShopVisit() {
        ensureToday()
        if todayProgress.shopVisits == 0 {
            todayProgress.shopVisits = 1
            save()
        }
    }

    func recordEquip() {
        ensureToday()
        todayProgress.equipItemCount += 1
        save()
    }

    func recordGoldEarned(_ amount: Int) {
        guard amount > 0 else { return }
        ensureToday()
        todayProgress.goldEarned += amount
        save()
    }

    func syncHealthMetrics(steps: Int, calories: Double) {
        ensureToday()
        var changed = false
        if steps > todayProgress.steps {
            todayProgress.steps = steps
            changed = true
        }
        let intCalories = Int(calories)
        if intCalories > todayProgress.calories {
            todayProgress.calories = intCalories
            changed = true
        }
        if changed { save() }
    }

    func count(for type: DailyQuest.QuestType) -> Int {
        let p = activeTodayProgress
        switch type {
        case .squats:     return p.squats
        case .pushups:    return p.pushups
        case .pullups:    return p.pullups
        case .dips:       return p.dips
        case .pvpMatch:   return p.pvpMatches
        case .dungeonRun: return p.dungeonRuns
        case .steps:      return p.steps
        case .calories:   return p.calories
        case .visitShop:  return p.shopVisits
        case .equipItem:  return p.equipItemCount
        case .goldEarned: return p.goldEarned
        case .generic:    return 0
        }
    }

    func currentValue(for quest: DailyQuest) -> Int {
        let p = activeTodayProgress
        switch quest.questType {
        case .squats:     return p.squats
        case .pushups:    return p.pushups
        case .pullups:    return p.pullups
        case .dips:       return p.dips
        case .pvpMatch:   return p.pvpMatches
        case .dungeonRun: return p.dungeonRuns
        case .steps:      return p.steps
        case .calories:   return p.calories
        case .visitShop:  return p.shopVisits
        case .equipItem:  return p.equipItemCount
        case .goldEarned: return p.goldEarned
        case .generic:
            if quest.id == "q_mix_20" {
                return min(p.pushups, 10) + min(p.squats, 10)
            } else if quest.id == "q_earn_100g" {
                return p.goldEarned
            }
            return 0
        }
    }

    func progress(for quest: DailyQuest) -> Double {
        guard quest.targetCount > 0 else { return 0 }
        return min(Double(currentValue(for: quest)) / Double(quest.targetCount), 1.0)
    }

    func isClaimed(_ questId: String, character: Character? = nil) -> Bool {
        let sourceChar = character ?? FirebaseService.shared.currentCharacter
        if let serverIds = sourceChar?.claimedDailyQuests?[Self.currentDateKey],
           serverIds.contains(questId) {
            return true
        }
        let p = activeTodayProgress
        if questId == "daily_bonus_chest" && p.bonusChestClaimed {
            return true
        }
        return p.claimedQuestIds.contains(questId)
    }

    func markClaimed(_ questId: String) {
        ensureToday()
        if !todayProgress.claimedQuestIds.contains(questId) {
            todayProgress.claimedQuestIds.append(questId)
        }
        if questId == "daily_bonus_chest" {
            todayProgress.bonusChestClaimed = true
        }
        save()
    }

    func unmarkClaimed(_ questId: String) {
        ensureToday()
        todayProgress.claimedQuestIds.removeAll { $0 == questId }
        if questId == "daily_bonus_chest" {
            todayProgress.bonusChestClaimed = false
        }
        save()
    }

    func record(_ type: DailyQuest.QuestType, amount: Int = 1) {
        guard amount > 0 else { return }
        ensureToday()
        switch type {
        case .squats:     todayProgress.squats += amount
        case .pushups:    todayProgress.pushups += amount
        case .pullups:    todayProgress.pullups += amount
        case .dips:       todayProgress.dips += amount
        case .pvpMatch:   todayProgress.pvpMatches += amount
        case .dungeonRun: todayProgress.dungeonRuns += amount
        case .steps:      todayProgress.steps = max(todayProgress.steps, amount)
        case .calories:   todayProgress.calories = max(todayProgress.calories, amount)
        case .equipItem:  todayProgress.equipItemCount += amount
        case .visitShop:  todayProgress.shopVisits = max(todayProgress.shopVisits, amount)
        case .goldEarned: todayProgress.goldEarned += amount
        case .generic:    break
        }
        save()
    }

    func canClaim(_ quest: DailyQuest) -> Bool {
        !isClaimed(quest.id) && progress(for: quest) >= 1.0
    }

    @discardableResult
    func claimReward(for quest: DailyQuest) -> Bool {
        ensureToday()
        guard !isClaimed(quest.id), progress(for: quest) >= 1.0 else {
            return false
        }
        markClaimed(quest.id)
        FirebaseService.shared.claimDailyQuest(quest)
        return true
    }

    func canClaimAllQuestsBonusChest(quests: [DailyQuest]) -> Bool {
        guard !isAllQuestsBonusClaimed() else { return false }
        return !quests.isEmpty && quests.allSatisfy { isClaimed($0.id) }
    }

    func isAllQuestsBonusClaimed() -> Bool {
        if let serverIds = FirebaseService.shared.currentCharacter?.claimedDailyQuests?[Self.currentDateKey],
           serverIds.contains("daily_bonus_chest") {
            return true
        }
        let p = activeTodayProgress
        return p.bonusChestClaimed || p.claimedQuestIds.contains("daily_bonus_chest")
    }

    @discardableResult
    func claimAllQuestsBonusChest(quests: [DailyQuest]) -> Bool {
        ensureToday()
        guard canClaimAllQuestsBonusChest(quests: quests) else { return false }
        markClaimed("daily_bonus_chest")
        FirebaseService.shared.claimDailyBonusChest()
        return true
    }
}

// MARK: – Engine

struct DailyQuestEngine {

    // Pool of ALL possible quests (using valid iOS 16+ SF Symbols)
    private static let allQuests: [DailyQuest] = [
        // ── TRAINING ───────────────────────────────────────────────────
        DailyQuest(id: "q_squat_15",    title: "Leg Day Warrior",       description: "Perform 15 squats",          icon: "figure.run",                         iconColor: Color(hex: "34D399"), xpReward: 80,  goldReward: 20, targetCount: 15, questType: .squats),
        DailyQuest(id: "q_squat_30",    title: "Iron Legs",             description: "Perform 30 squats",          icon: "figure.run",                         iconColor: Color(hex: "34D399"), xpReward: 140, goldReward: 35, targetCount: 30, questType: .squats),
        DailyQuest(id: "q_push_10",     title: "Push-Up Initiate",      description: "Complete 10 push-ups",       icon: "figure.strengthtraining.traditional", iconColor: Color(hex: "818CF8"), xpReward: 70,  goldReward: 18, targetCount: 10, questType: .pushups),
        DailyQuest(id: "q_push_25",     title: "Upper Body Dominator",  description: "Complete 25 push-ups",       icon: "figure.strengthtraining.traditional", iconColor: Color(hex: "818CF8"), xpReward: 130, goldReward: 30, targetCount: 25, questType: .pushups),
        DailyQuest(id: "q_pull_5",      title: "Bar Climber",           description: "Complete 5 pull-ups",        icon: "figure.climbing",                    iconColor: Color(hex: "FB923C"), xpReward: 90,  goldReward: 22, targetCount: 5,  questType: .pullups),
        DailyQuest(id: "q_pull_12",     title: "Vertical Force",        description: "Complete 12 pull-ups",       icon: "figure.climbing",                    iconColor: Color(hex: "FB923C"), xpReward: 160, goldReward: 40, targetCount: 12, questType: .pullups),
        DailyQuest(id: "q_dips_8",      title: "Tricep Crusher",        description: "Perform 8 dips",             icon: "figure.gymnastics",                  iconColor: Color(hex: "F472B6"), xpReward: 75,  goldReward: 18, targetCount: 8,  questType: .dips),
        DailyQuest(id: "q_dips_20",     title: "The Dipper King",       description: "Perform 20 dips",            icon: "figure.gymnastics",                  iconColor: Color(hex: "F472B6"), xpReward: 150, goldReward: 38, targetCount: 20, questType: .dips),
        DailyQuest(id: "q_dips_30",     title: "Throne of Dips",        description: "Perform 30 dips",            icon: "figure.gymnastics",                  iconColor: Color(hex: "F472B6"), xpReward: 200, goldReward: 50, targetCount: 30, questType: .dips),
        DailyQuest(id: "q_squat_50",    title: "50 Squat Challenge",    description: "Perform 50 squats",          icon: "figure.run.circle.fill",             iconColor: Color(hex: "34D399"), xpReward: 220, goldReward: 55, targetCount: 50, questType: .squats),
        DailyQuest(id: "q_push_50",     title: "Push-Up Legend",        description: "Complete 50 push-ups",       icon: "flame.fill",                         iconColor: Color(hex: "818CF8"), xpReward: 250, goldReward: 65, targetCount: 50, questType: .pushups),
        DailyQuest(id: "q_mix_20",      title: "Combo Warrior",         description: "Do 10 pushups + 10 squats",  icon: "bolt.fill",                          iconColor: Color(hex: "FBBF24"), xpReward: 180, goldReward: 45, targetCount: 20, questType: .generic),

        // ── COMBAT ─────────────────────────────────────────────────────
        DailyQuest(id: "q_pvp_1",       title: "First Blood",           description: "Win 1 PvP arena match",      icon: "bolt.shield.fill",                   iconColor: Color(hex: "EF4444"), xpReward: 100, goldReward: 30, targetCount: 1,  questType: .pvpMatch),
        DailyQuest(id: "q_pvp_3",       title: "Arena Conqueror",       description: "Win 3 PvP arena matches",    icon: "crown.fill",                         iconColor: Color(hex: "FBBF24"), xpReward: 250, goldReward: 75, targetCount: 3,  questType: .pvpMatch),
        DailyQuest(id: "q_dungeon_1",   title: "Dungeon Diver",         description: "Complete a dungeon run",     icon: "flame.fill",                         iconColor: Color(hex: "EF4444"), xpReward: 120, goldReward: 35, targetCount: 1,  questType: .dungeonRun),
        DailyQuest(id: "q_dungeon_3",   title: "Dungeon Master",        description: "Complete 3 dungeon runs",    icon: "flame.circle.fill",                  iconColor: Color(hex: "EF4444"), xpReward: 280, goldReward: 80, targetCount: 3,  questType: .dungeonRun),

        // ── HEALTH ─────────────────────────────────────────────────────
        DailyQuest(id: "q_steps_5k",    title: "Step Seeker",           description: "Walk 5,000 steps",           icon: "figure.walk",                        iconColor: Color(hex: "22D3EE"), xpReward: 90,  goldReward: 22, targetCount: 5000, questType: .steps),
        DailyQuest(id: "q_steps_10k",   title: "Walker of Worlds",      description: "Walk 10,000 steps",          icon: "figure.walk.circle.fill",            iconColor: Color(hex: "22D3EE"), xpReward: 200, goldReward: 50, targetCount: 10000, questType: .steps),
        DailyQuest(id: "q_cal_200",     title: "Calorie Burner",        description: "Burn 200 active calories",   icon: "flame.fill",                         iconColor: Color(hex: "F97316"), xpReward: 110, goldReward: 28, targetCount: 200, questType: .calories),
        DailyQuest(id: "q_cal_500",     title: "Inferno Mode",          description: "Burn 500 active calories",   icon: "flame.circle.fill",                  iconColor: Color(hex: "F97316"), xpReward: 240, goldReward: 60, targetCount: 500, questType: .calories),

        // ── RPG ────────────────────────────────────────────────────────
        DailyQuest(id: "q_shop_1",      title: "Window Shopping",       description: "Visit the Armory Shop",      icon: "bag.fill",                           iconColor: Color(hex: "FBBF24"), xpReward: 40,  goldReward: 10, targetCount: 1, questType: .visitShop),
        DailyQuest(id: "q_equip_1",     title: "Gear Up",               description: "Equip a new item",           icon: "shield.fill",                        iconColor: Color(hex: "6366F1"), xpReward: 60,  goldReward: 15, targetCount: 1, questType: .equipItem),
        DailyQuest(id: "q_earn_100g",   title: "Gold Digger",           description: "Earn 100 gold today",        icon: "centsign.circle.fill",               iconColor: Color(hex: "FBBF24"), xpReward: 80,  goldReward: 0,  targetCount: 100, questType: .generic),
    ]

    private static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return cal
    }

    /// Returns a stable set of 4 quests for the given UTC date (resets at 00:00 UTC to match the server)
    static func dailyQuests(for date: Date = Date()) -> [DailyQuest] {
        let components = utcCalendar.dateComponents([.year, .month, .day], from: date)
        let seed = (components.year ?? 2026) * 10000 + (components.month ?? 1) * 100 + (components.day ?? 1)
        var rng = SeededRNG(seed: seed)

        var pool = allQuests
        for i in stride(from: pool.count - 1, through: 1, by: -1) {
            let j = rng.next() % (i + 1)
            pool.swapAt(i, j)
        }
        return Array(pool.prefix(4))
    }

    /// How many seconds until next 00:00 UTC refresh (aligned with server claimedDailyQuests)
    static var secondsUntilReset: TimeInterval {
        let now = Date()
        let calendar = utcCalendar
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else {
            return 86400
        }
        return max(0, tomorrow.timeIntervalSince(now))
    }

    /// Returns real daily progress 0…1 tracked in `DailyQuestStore`.
    @MainActor
    static func progress(for quest: DailyQuest, character: Character) -> Double {
        DailyQuestStore.shared.progress(for: quest)
    }

    @MainActor
    static func currentCount(for quest: DailyQuest) -> Int {
        DailyQuestStore.shared.currentValue(for: quest)
    }

    @MainActor
    static func isComplete(_ quest: DailyQuest, character: Character) -> Bool {
        progress(for: quest, character: character) >= 1.0
    }

    @MainActor
    static func canClaim(_ quest: DailyQuest, character: Character) -> Bool {
        isComplete(quest, character: character) && !DailyQuestProgressStore.isClaimed(questId: quest.id, character: character)
    }

    @MainActor
    static func claim(_ quest: DailyQuest) {
        guard let character = FirebaseService.shared.currentCharacter else { return }
        guard canClaim(quest, character: character) else { return }
        FirebaseService.shared.claimDailyQuest(quest)
    }
}

// MARK: – Daily progress persistence (unified facade delegating to DailyQuestStore.shared)

enum DailyQuestProgressStore {
    static let progressChangedNotification = Notification.Name("DailyQuestProgressChanged")

    static func record(_ type: DailyQuest.QuestType, amount: Int = 1) {
        guard amount > 0 else { return }
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                DailyQuestStore.shared.record(type, amount: amount)
            }
            notifyChange()
        } else {
            Task { @MainActor in
                DailyQuestStore.shared.record(type, amount: amount)
                notifyChange()
            }
        }
    }

    static func recordExercise(for characterClass: CharacterClass, amount: Int = 1) {
        let type: DailyQuest.QuestType
        switch characterClass {
        case .archer: type = .squats
        case .mage: type = .pushups
        case .swordsman: type = .pullups
        case .healer: type = .dips
        }
        record(type, amount: amount)
    }

    @MainActor
    static func count(for type: DailyQuest.QuestType) -> Int {
        DailyQuestStore.shared.count(for: type)
    }

    static func resetForAccountSwitch() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                DailyQuestStore.shared.resetForAccountSwitch()
            }
            notifyChange()
        } else {
            Task { @MainActor in
                DailyQuestStore.shared.resetForAccountSwitch()
                notifyChange()
            }
        }
    }

    private static let utcCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return cal
    }()

    static func utcDayKey(for date: Date = Date()) -> String {
        let comps = utcCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
    }

    @MainActor
    static func isClaimed(questId: String, character: Character? = nil) -> Bool {
        DailyQuestStore.shared.isClaimed(questId, character: character)
    }

    static func markClaimed(questId: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { DailyQuestStore.shared.markClaimed(questId) }
            notifyChange()
        } else {
            Task { @MainActor in
                DailyQuestStore.shared.markClaimed(questId)
                notifyChange()
            }
        }
    }

    static func unmarkClaimed(questId: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { DailyQuestStore.shared.unmarkClaimed(questId) }
            notifyChange()
        } else {
            Task { @MainActor in
                DailyQuestStore.shared.unmarkClaimed(questId)
                notifyChange()
            }
        }
    }

    private static func notifyChange() {
        NotificationCenter.default.post(name: progressChangedNotification, object: nil)
    }
}

// MARK: – Seeded RNG (Linear Congruential)

private struct SeededRNG {
    var state: Int
    init(seed: Int) { state = seed }
    mutating func next() -> Int {
        state = (state &* 1664525 &+ 1013904223) & 0x7fffffff
        return state
    }
}
