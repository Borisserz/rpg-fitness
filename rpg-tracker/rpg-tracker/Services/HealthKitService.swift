import Foundation
import HealthKit
import Combine

struct HealthSyncResult {
    let steps: Int
    let activeCalories: Int
    let workoutMinutes: Int
    /// Cumulative daily totals from local startOfDay..now so daily step/calorie quests accumulate accurately across multiple syncs.
    let dailyTotalSteps: Int
    let dailyTotalCalories: Int
    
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
        
        // Clamp lookback to max 24 hours to prevent unbounded multi-week accumulation.
        // Align daily quest totals (`daySteps` / `dayCalories`) to UTC midnight to match `DailyQuestProgressStore`.
        let endDate = Date()
        let maxLookback = endDate.addingTimeInterval(-86_400)
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let utcDayStart = utcCalendar.startOfDay(for: endDate)
        let defaultStart = Calendar.current.startOfDay(for: endDate)
        let startDate = max(lastSync ?? defaultStart, maxLookback)
        
        guard startDate < endDate else {
            return HealthSyncResult(steps: 0, activeCalories: 0, workoutMinutes: 0, xpGained: 0, energyGained: 0, goldGained: 0)
        }
        
        async let steps = fetchSum(for: .stepCount, unit: .count(), start: startDate, end: endDate)
        async let calories = fetchSum(for: .activeEnergyBurned, unit: .kilocalorie(), start: startDate, end: endDate)
        async let daySteps = fetchSum(for: .stepCount, unit: .count(), start: utcDayStart, end: endDate)
        async let dayCalories = fetchSum(for: .activeEnergyBurned, unit: .kilocalorie(), start: utcDayStart, end: endDate)
        async let workoutSummary = fetchWorkoutMinutes(start: startDate, end: endDate)
        
        let totalSteps = try await steps
        let totalCalories = try await calories
        let cumulativeDaySteps = (try? await daySteps) ?? 0
        let cumulativeDayCalories = (try? await dayCalories) ?? 0
        let (totalMins, newWorkoutUUIDs) = try await workoutSummary

        let receivedAnyData = totalSteps > 0 || totalCalories > 0 || cumulativeDaySteps > 0 || cumulativeDayCalories > 0 || totalMins > 0
        if receivedAnyData {
            hasConfirmedHealthData = true
            lastSyncReturnedZero = false
        } else {
            lastSyncReturnedZero = true
        }
        
        // Preview capped to match server awardActivityRewards daily cap (server response is authoritative).
        let rawXP = Int(totalSteps / 10.0) + Int(totalCalories * 5.0) + (totalMins * 10)
        let capped = FitRPGEconomyCaps.clampActivity(xp: rawXP, gold: totalMins)
        
        return HealthSyncResult(
            steps: Int(totalSteps),
            activeCalories: Int(totalCalories),
            workoutMinutes: totalMins,
            dailyTotalSteps: Int(cumulativeDaySteps),
            dailyTotalCalories: Int(cumulativeDayCalories),
            xpGained: capped.xp,
            energyGained: 0,
            goldGained: capped.gold,
            processedWorkoutUUIDs: newWorkoutUUIDs
        )
    }
    
    private static let processedWorkoutUUIDsKeyPrefix = "fitrpg_processed_hk_workouts_v1"

    static func processedWorkoutsStorageKey(for uid: String?) -> String {
        if let uid = uid?.trimmingCharacters(in: .whitespacesAndNewlines), !uid.isEmpty {
            return "\(processedWorkoutUUIDsKeyPrefix)_\(uid)"
        }
        return processedWorkoutUUIDsKeyPrefix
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
