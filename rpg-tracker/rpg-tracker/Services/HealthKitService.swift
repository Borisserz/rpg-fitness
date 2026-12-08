import Foundation
import HealthKit
import Combine

struct HealthSyncResult {
    let steps: Int
    let activeCalories: Int
    let workoutMinutes: Int
    /// Cumulative daily totals from UTC startOfDay..now so daily step/calorie quests accumulate accurately across multiple syncs.
    let dailyTotalSteps: Int
    let dailyTotalCalories: Int
    let utcDayKey: String
    
    let xpGained: Int
    let energyGained: Int
    let goldGained: Int
    let processedWorkoutUUIDs: [String]
    let didFailServerSync: Bool

    init(
        steps: Int,
        activeCalories: Int,
        workoutMinutes: Int,
        dailyTotalSteps: Int? = nil,
        dailyTotalCalories: Int? = nil,
        utcDayKey: String = DailyQuestProgressStore.utcDayKey(),
        xpGained: Int,
        energyGained: Int,
        goldGained: Int,
        processedWorkoutUUIDs: [String] = [],
        didFailServerSync: Bool = false
    ) {
        self.steps = steps
        self.activeCalories = activeCalories
        self.workoutMinutes = workoutMinutes
        self.dailyTotalSteps = dailyTotalSteps ?? steps
        self.dailyTotalCalories = dailyTotalCalories ?? activeCalories
        self.utcDayKey = utcDayKey
        self.xpGained = xpGained
        self.energyGained = energyGained
        self.goldGained = goldGained
        self.processedWorkoutUUIDs = processedWorkoutUUIDs
        self.didFailServerSync = didFailServerSync
    }
}

enum HealthConnectionState: Equatable {
    case unavailable
    case notConnected
    case linkedPendingData
    case connected
}

@MainActor
class HealthKitService: ObservableObject {
    static let shared = HealthKitService()
    
    @Published var isAuthorized: Bool = false
    @Published var hasRequestedAuthorization: Bool = false
    @Published var hasConfirmedHealthData: Bool = false
    @Published var lastSyncReturnedZero: Bool = false
    @Published var isSyncing: Bool = false
    @Published var lastErrorMessage: String? = nil

    var connectionState: HealthConnectionState {
        guard isAvailable else { return .unavailable }
        if hasConfirmedHealthData { return .connected }
        if hasRequestedAuthorization { return .linkedPendingData }
        return .notConnected
    }
    
    private let healthStore = HKHealthStore()

    private var readTypes: Set<HKObjectType> {
        [
            HKQuantityType(.stepCount),
            HKQuantityType(.activeEnergyBurned),
            HKObjectType.workoutType()
        ]
    }
    
    private init() {
        Task { await refreshAuthorizationStatus() }
    }
    
    var isAvailable: Bool {
        return HKHealthStore.isHealthDataAvailable()
    }

    /// HealthKit does not expose read authorization status directly. `hasRequestedAuthorization`
    /// reflects `.unnecessary` (prompt shown), while `hasConfirmedHealthData` turns green only once
    /// real non-zero data is observed (so a "Don't Allow" denial does not falsely claim CONNECTED).
    func refreshAuthorizationStatus() async {
        guard isAvailable else {
            isAuthorized = false
            hasRequestedAuthorization = false
            return
        }

        let status = await withCheckedContinuation { (continuation: CheckedContinuation<HKAuthorizationRequestStatus, Never>) in
            healthStore.getRequestStatusForAuthorization(toShare: [], read: readTypes) { status, _ in
                continuation.resume(returning: status)
            }
        }

        hasRequestedAuthorization = status == .unnecessary
        isAuthorized = hasRequestedAuthorization
    }
    
    func requestAuthorization() async throws {
        guard isAvailable else {
            lastErrorMessage = "Apple Health is unavailable on this device."
            throw NSError(domain: "HealthKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "HealthKit is not available on this device"])
        }
        
        try await healthStore.requestAuthorization(toShare: [], read: readTypes)
        lastErrorMessage = nil
        await refreshAuthorizationStatus()
    }
    
    static func isAuthorizationError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == "HealthKit" && nsError.code == 2 {
            return true
        }
        if nsError.domain == HKErrorDomain {
            return nsError.code == HKError.errorAuthorizationDenied.rawValue
                || nsError.code == HKError.errorAuthorizationNotDetermined.rawValue
        }
        return false
    }

    /// 15-minute lookback buffer so late-synced Apple Watch workouts are never permanently dropped.
    static let lookbackBufferSeconds: TimeInterval = 15 * 60

    static func computeUTCDayStart(for date: Date) -> Date {
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return utcCalendar.startOfDay(for: date)
    }

    /// Computes the workout sync window start aligned to UTC midnight on first sync of the day,
    /// and applying a 15-minute lookback buffer on subsequent syncs (clamped to max 24 hours).
    static func computeSyncWindowStart(lastSync: Date?, now: Date) -> Date {
        let maxLookback = now.addingTimeInterval(-86_400)
        let utcDayStart = computeUTCDayStart(for: now)
        guard let lastSync else {
            return max(utcDayStart, maxLookback)
        }
        let buffered = lastSync.addingTimeInterval(-lookbackBufferSeconds)
        return max(min(buffered, now), maxLookback)
    }

    /// Pure cumulative UTC-day delta calculation: subtracts already-rewarded UTC-day totals
    /// from fresh `utcDayStart...now` HealthKit sums so late-synced Apple Watch samples are captured
    /// without ever double-rewarding across repeated syncs.
    static func computeCumulativeDayDelta(
        freshDaySteps: Int,
        freshDayCalories: Int,
        previouslyRewardedDayKey: String?,
        previouslyRewardedSteps: Int,
        previouslyRewardedCalories: Int,
        currentUTCDayKey: String
    ) -> (deltaSteps: Int, deltaCalories: Int) {
        let clampedFreshSteps = max(0, freshDaySteps)
        let clampedFreshCalories = max(0, freshDayCalories)
        guard previouslyRewardedDayKey == currentUTCDayKey else {
            return (clampedFreshSteps, clampedFreshCalories)
        }
        let deltaSteps = max(0, clampedFreshSteps - max(0, previouslyRewardedSteps))
        let deltaCalories = max(0, clampedFreshCalories - max(0, previouslyRewardedCalories))
        return (deltaSteps, deltaCalories)
    }

    func syncHealthData(since lastSync: Date?) async throws -> HealthSyncResult {
        guard isAuthorized else {
            lastErrorMessage = "Grant Health permissions in Settings to sync workouts."
            throw NSError(domain: "HealthKit", code: 2, userInfo: [NSLocalizedDescriptionKey: "Not authorized"])
        }
        guard !isSyncing else {
            throw NSError(domain: "HealthKit", code: 3, userInfo: [NSLocalizedDescriptionKey: "Sync already in progress"])
        }
        lastErrorMessage = nil
        
        self.isSyncing = true
        defer { self.isSyncing = false }
        
        // Align both daily quest totals and first-sync window to UTC midnight to match `DailyQuestProgressStore`.
        let endDate = Date()
        let utcDayStart = Self.computeUTCDayStart(for: endDate)
        let utcDayKey = DailyQuestProgressStore.utcDayKey(for: endDate)
        let workoutStartDate = Self.computeSyncWindowStart(lastSync: lastSync, now: endDate)
        
        guard utcDayStart < endDate, workoutStartDate < endDate else {
            return HealthSyncResult(steps: 0, activeCalories: 0, workoutMinutes: 0, utcDayKey: utcDayKey, xpGained: 0, energyGained: 0, goldGained: 0)
        }
        
        async let daySteps = fetchSum(for: .stepCount, unit: .count(), start: utcDayStart, end: endDate)
        async let dayCalories = fetchSum(for: .activeEnergyBurned, unit: .kilocalorie(), start: utcDayStart, end: endDate)
        async let workoutSummary = fetchWorkoutMinutes(start: workoutStartDate, end: endDate)
        
        let cumulativeDaySteps = Int(try await daySteps)
        let cumulativeDayCalories = Int(try await dayCalories)
        let (totalMins, newWorkoutUUIDs) = try await workoutSummary

        let uid = FirebaseService.shared.currentCharacter?.id
        let rewarded = Self.loadRewardedDayTotals(for: uid)
        let (deltaSteps, deltaCalories) = Self.computeCumulativeDayDelta(
            freshDaySteps: cumulativeDaySteps,
            freshDayCalories: cumulativeDayCalories,
            previouslyRewardedDayKey: rewarded.dayKey,
            previouslyRewardedSteps: rewarded.steps,
            previouslyRewardedCalories: rewarded.calories,
            currentUTCDayKey: utcDayKey
        )

        let receivedAnyData = deltaSteps > 0 || deltaCalories > 0 || cumulativeDaySteps > 0 || cumulativeDayCalories > 0 || totalMins > 0
        if receivedAnyData {
            hasConfirmedHealthData = true
            lastSyncReturnedZero = false
        } else {
            lastSyncReturnedZero = true
        }
        
        // Preview capped to match server awardActivityRewards daily cap (server response is authoritative).
        let rawXP = Int(Double(deltaSteps) / 10.0) + Int(Double(deltaCalories) * 5.0) + (totalMins * 10)
        let capped = FitRPGEconomyCaps.clampActivity(xp: rawXP, gold: totalMins)
        
        return HealthSyncResult(
            steps: deltaSteps,
            activeCalories: deltaCalories,
            workoutMinutes: totalMins,
            dailyTotalSteps: cumulativeDaySteps,
            dailyTotalCalories: cumulativeDayCalories,
            utcDayKey: utcDayKey,
            xpGained: capped.xp,
            energyGained: 0,
            goldGained: capped.gold,
            processedWorkoutUUIDs: newWorkoutUUIDs
        )
    }
    
    private static let processedWorkoutUUIDsKeyPrefix = "fitrpg_processed_hk_workouts_v1"
    private static let rewardedDayTotalsKeyPrefix = "fitrpg_hk_rewarded_day_v1"

    static func processedWorkoutsStorageKey(for uid: String?) -> String {
        if let uid = uid?.trimmingCharacters(in: .whitespacesAndNewlines), !uid.isEmpty {
            return "\(processedWorkoutUUIDsKeyPrefix)_\(uid)"
        }
        return processedWorkoutUUIDsKeyPrefix
    }

    static func rewardedDayTotalsStorageKey(for uid: String?) -> String {
        if let uid = uid?.trimmingCharacters(in: .whitespacesAndNewlines), !uid.isEmpty {
            return "\(rewardedDayTotalsKeyPrefix)_\(uid)"
        }
        return rewardedDayTotalsKeyPrefix
    }

    static func loadRewardedDayTotals(
        for uid: String?,
        defaults: UserDefaults = .standard
    ) -> (dayKey: String?, steps: Int, calories: Int) {
        let storageKey = rewardedDayTotalsStorageKey(for: uid)
        guard let dict = defaults.dictionary(forKey: storageKey),
              let dayKey = dict["dayKey"] as? String else {
            return (nil, 0, 0)
        }
        let steps = max(0, dict["steps"] as? Int ?? 0)
        let calories = max(0, dict["calories"] as? Int ?? 0)
        return (dayKey, steps, calories)
    }

    static func commitRewardedDayTotals(
        steps: Int,
        calories: Int,
        dayKey: String,
        uid: String?,
        defaults: UserDefaults = .standard
    ) {
        let storageKey = rewardedDayTotalsStorageKey(for: uid)
        let existing = loadRewardedDayTotals(for: uid, defaults: defaults)
        let nextSteps: Int
        let nextCalories: Int
        if existing.dayKey == dayKey {
            nextSteps = max(existing.steps, max(0, steps))
            nextCalories = max(existing.calories, max(0, calories))
        } else {
            nextSteps = max(0, steps)
            nextCalories = max(0, calories)
        }
        defaults.set([
            "dayKey": dayKey,
            "steps": nextSteps,
            "calories": nextCalories
        ], forKey: storageKey)
    }

    func commitRewardedDayTotals(steps: Int, calories: Int, dayKey: String) {
        Self.commitRewardedDayTotals(
            steps: steps,
            calories: calories,
            dayKey: dayKey,
            uid: FirebaseService.shared.currentCharacter?.id
        )
    }

    private func currentProcessedWorkoutsKey() -> String {
        Self.processedWorkoutsStorageKey(for: FirebaseService.shared.currentCharacter?.id)
    }

    /// Marks workout UUIDs as processed ONLY after server `awardActivityRewards` confirms receipt,
    /// preventing permanent workout loss on transient network or App Check errors.
    func commitProcessedWorkoutUUIDs(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        let storageKey = currentProcessedWorkoutsKey()
        var seenIds = UserDefaults.standard.stringArray(forKey: storageKey) ?? []
        var seenSet = Set(seenIds)
        for id in ids where !seenSet.contains(id) {
            seenSet.insert(id)
            seenIds.append(id)
        }
        let trimmed = Array(seenIds.suffix(200))
        UserDefaults.standard.set(trimmed, forKey: storageKey)
    }

    private func fetchSum(for identifier: HKQuantityTypeIdentifier, unit: HKUnit, start: Date, end: Date) async throws -> Double {
        let datePredicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let notManualPredicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeyWasUserEntered,
            operatorType: .notEqualTo,
            value: true
        )
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [datePredicate, notManualPredicate])
        let quantityType = HKQuantityType(identifier)
        let samplePredicate = HKSamplePredicate.quantitySample(type: quantityType, predicate: predicate)
        
        let query = HKStatisticsQueryDescriptor(predicate: samplePredicate, options: .cumulativeSum)
        let result = try await query.result(for: healthStore)
        return result?.sumQuantity()?.doubleValue(for: unit) ?? 0.0
    }
    
    private func fetchWorkoutMinutes(start: Date, end: Date) async throws -> (minutes: Int, newIds: [String]) {
        // Use overlapping sample query (not .strictStartDate) so workouts that started before lastSync
        // and finished afterward are not permanently lost; deduplicate by workout UUID and ignore manual entries.
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)]
        )
        
        let workouts = try await descriptor.result(for: healthStore)
        let storageKey = currentProcessedWorkoutsKey()
        var seenIds = Set(UserDefaults.standard.stringArray(forKey: storageKey) ?? [])
        var newIds: [String] = []
        var intervals: [(Date, Date)] = []
        for w in workouts {
            if (w.metadata?[HKMetadataKeyWasUserEntered] as? Bool) == true { continue }
            guard w.endDate > start, w.endDate <= end else { continue }
            let idStr = w.uuid.uuidString
            guard !seenIds.contains(idStr) else { continue }
            seenIds.insert(idStr)
            newIds.append(idStr)
            intervals.append((w.startDate, w.endDate))
        }
        // Merge overlapping workout intervals (e.g., Apple Watch + Strava) so duration is never double-counted.
        let sorted = intervals.sorted { $0.0 < $1.0 }
        var merged: [(Date, Date)] = []
        for iv in sorted {
            if let last = merged.last, iv.0 <= last.1 {
                merged[merged.count - 1] = (last.0, max(last.1, iv.1))
            } else {
                merged.append(iv)
            }
        }
        let totalDuration = merged.reduce(0.0) { $0 + max(0, $1.1.timeIntervalSince($1.0)) }
        return (Int(totalDuration / 60.0), newIds)
    }
}
