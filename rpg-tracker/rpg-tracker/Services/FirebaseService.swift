import Foundation
import Combine
import FirebaseFunctions
import FirebaseFirestore
import FirebaseAuth
import WidgetKit

struct StoryStageRewardOutcome: Equatable {
    let xp: Int
    let gold: Int
    let reachedDailyCap: Bool
}

struct WorldBossAttackOutcome: Equatable {
    let damage: Int
    let graceWindow: Bool
    let consolationXp: Int
    let consolationGold: Int
}

class FirebaseService: ObservableObject {
    @Published var currentCharacter: Character?
    @Published var activeBattle: Battle?
    @Published var userClan: Clan?
    @Published var leaderboards: [String: [Character]] = [:]
    @Published var leaderboardClans: [Clan] = []
    @Published var leaderboardLoadingTypes: Set<String> = []
    @Published var leaderboardErrors: [String: String] = [:]
    @Published var activeWorldBoss: WorldBoss?
    /// Distinguishes first load vs confirmed empty vs listener error.
    @Published var worldBossStatus: WorldBossLoadStatus = .loading
    /// Surfaced to UI toasts for clan/war CF failures (no silent print-only fails).
    @Published var lastActionError: String? = nil
    /// Last online PvP settle result for honest DuelResultOverlay (not hardcoded +250/+60).
    @Published var lastPvPSettlement: PvPSettlementResult? = nil
    /// Last Clan War battle settlement (XP/Gold/Score) so DuelResultOverlay shows real war rewards instead of stale PvP data.
    @Published var lastClanWarSettlement: ClanWarSettlementResult? = nil
    /// Last server-authoritative World Boss damage dealt via `attackWorldBoss` CF.
    @Published var lastWorldBossDamage: Int? = nil

    struct ClanWarSettlementResult: Equatable {
        let battleId: String
        let won: Bool
        let xp: Int
        let gold: Int
        let scoreAdded: Int
    }
    /// Bumped when local block list changes so FriendsVM can refresh.
    @Published var blockedUsersRevision: Int = 0
    /// True until the first character snapshot arrives. The tavern hub uses this for its loading plaque.
    @Published var isLoadingCharacter: Bool = true
    /// Set when the character listener errors on cold launch (prevents mistakenly showing ClassSelectionView).
    @Published var characterLoadError: String? = nil
    /// Set when a local action levels the hero, so the hub can show the level-up banner.
    @Published var recentLevelUpEvent: Int? = nil
    /// Profiles for the active world boss damage board.
    @Published var worldBossAttackers: [String: Character] = [:]

    enum WorldBossLoadStatus: Equatable {
        case loading
        case ready
        case empty
        case error(String)
    }
    
    private var cancellables = Set<AnyCancellable>()
    private var battleTimer: Timer?
    private var energyRegenTimer: Timer?
    private var isRegenInFlight: Bool = false
    private var pendingFCMToken: String?
    private var lastWidgetSignature: String = ""
    private var lastWidgetReloadAt: Date = .distantPast
    private var pendingWidgetReloadTask: Task<Void, Never>?
    
    /// One energy point every 5 minutes, up to maxEnergy.
    private static let energyRegenInterval: TimeInterval = 300
    /// Server-authoritative PvE battle (Boss Raid & Dungeon) energy cost.
    static let pveBattleEnergyCost = 10
    
    static let shared = FirebaseService()

    /// Remaining free-training daily budget (50 reps, 200 XP, 80 Gold) for today's UTC day.
    static func remainingDailyWorkoutBudget(
        for character: Character?,
        utcDayKey: String = DailyQuestProgressStore.utcDayKey()
    ) -> (reps: Int, xp: Int, gold: Int) {
        let maxReps = 50
        let maxXP = FitRPGEconomyCaps.activityXP
        let maxGold = FitRPGEconomyCaps.activityGold
        guard let budget = character?.fitrpgRewardBudget, budget.day == utcDayKey else {
            return (reps: maxReps, xp: maxXP, gold: maxGold)
        }
        let remReps = max(0, maxReps - max(0, budget.workoutReps ?? 0))
        let remXP = max(0, maxXP - max(0, budget.workoutXp ?? 0))
        let remGold = max(0, maxGold - max(0, budget.workoutGold ?? 0))
        if remReps == 0 || (remXP == 0 && remGold == 0) {
            return (reps: 0, xp: 0, gold: 0)
        }
        return (reps: remReps, xp: remXP, gold: remGold)
    }

    func remainingDailyWorkoutBudget(utcDayKey: String = DailyQuestProgressStore.utcDayKey()) -> (reps: Int, xp: Int, gold: Int) {
        Self.remainingDailyWorkoutBudget(for: currentCharacter, utcDayKey: utcDayKey)
    }
    
    /// True only when a `users/{uid}` doc contains a live FitRPG hero (rejects sibling-app docs & deleted FitRPG profiles).
    static func isFitRPGHeroDocument(_ rawData: [String: Any]) -> Bool {
        guard let rawClass = rawData["selectedClass"] as? String else { return false }
        return CharacterClass(rawValue: rawClass) != nil
    }

    private var activeSessionUid: String? = nil

    init() {
        AuthManager.shared.$currentUser
            .sink { [weak self] user in
                guard let self else { return }
                if let user {
                    // Synchronously keep loading state true before the async Task runs so MainHubView
                    // never flashes ClassSelectionView during cold-launch session restoration.
                    if self.currentCharacter?.id != user.uid {
                        self.isLoadingCharacter = true
                        self.characterLoadError = nil
                    }
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if let prevUid = self.activeSessionUid, prevUid != user.uid {
                            self.resetSessionForSignOut(preserveLoadingState: true)
                        }
                        self.activeSessionUid = user.uid
                        self.listenToWorldBoss()
                        self.startListeningToCharacter(uid: user.uid)
                        self.fetchLeaderboards()
                        await BlockedUsersStore.syncWithServer(ownerUid: user.uid)
                        self.blockedUsersRevision += 1
                    }
                } else {
                    let keepLoading = AuthManager.shared.isConnecting
                    Task { @MainActor [weak self] in
                        self?.activeSessionUid = nil
                        self?.resetSessionForSignOut(preserveLoadingState: keepLoading)
                    }
                }
            }
            .store(in: &cancellables)
    }

    /// Restores all Firestore listeners, notifications, duels, and block list for a signed-in UID.
    /// Used after failed account switches so the previous session never stays half-dead.
    @MainActor
    func resumeSession(for uid: String) {
        guard !uid.isEmpty else {
            isLoadingCharacter = false
            return
        }
        activeSessionUid = uid
        listenToWorldBoss()
        startListeningToCharacter(uid: uid)
        fetchLeaderboards()
        NotificationManager.shared.listenForInAppNotifications(userId: uid)
        MultiplayerService.shared.listenForIncomingDuels()
        Task { @MainActor [weak self] in
            guard let self else { return }
            await BlockedUsersStore.syncWithServer(ownerUid: uid)
            self.blockedUsersRevision += 1
        }
    }

    func retryCharacterLoad() {
        guard let uid = Auth.auth().currentUser?.uid ?? AuthManager.shared.currentUser?.uid else { return }
        characterLoadError = nil
        isLoadingCharacter = true
        startListeningToCharacter(uid: uid)
    }
    
    static func shouldEmitLevelUpEvent(previous: Character?, updated: Character) -> Bool {
        guard let previous,
              previous.id == updated.id,
              previous.selectedClass == updated.selectedClass else {
            return false
        }
        return updated.level > previous.level
    }
    private var worldBossListener: ListenerRegistration?
    
    private func listenToWorldBoss() {
        worldBossListener?.remove()
        worldBossStatus = .loading
        // Listen directly to world_bosses/current so defeated bosses (isActive == false) render defeatedBossView
        // instead of returning 0 docs and showing a false connection error during the hourly respawn window.
        worldBossListener = Firestore.firestore().collection("world_bosses").document("current")
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                if let error {
                    DispatchQueue.main.async {
                        self.activeWorldBoss = nil
                        self.worldBossStatus = .error(error.localizedDescription)
                    }
                    return
                }
                if let snapshot, snapshot.exists,
                   let boss = try? snapshot.data(as: WorldBoss.self) {
                    DispatchQueue.main.async {
                        self.activeWorldBoss = boss
                        self.worldBossStatus = .ready
                        self.resolveWorldBossAttackers(boss.topAttackers)
                    }
                } else {
                    // No active world boss — wait for server cron; do not fabricate client-side
                    DispatchQueue.main.async {
                        self.activeWorldBoss = nil
                        self.worldBossStatus = .empty
                    }
                }
            }
    }

    func retryWorldBossListener() {
        listenToWorldBoss()
    }
    
    private var characterListener: ListenerRegistration?
    private var clanListener: ListenerRegistration?
    private var currentListenedClanId: String?
    
    func startListeningToCharacter(uid: String) {
        characterListener?.remove()
        characterLoadError = nil
        if currentCharacter?.id != uid {
            isLoadingCharacter = true
        }
        characterListener = Firestore.firestore().collection("users").document(uid)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                if let error {
                    #if DEBUG
                    print("Error listening to character \(uid): \(error.localizedDescription)")
                    #endif
                    DispatchQueue.main.async {
                        if self.currentCharacter == nil {
                            self.characterLoadError = error.localizedDescription
                        }
                        self.isLoadingCharacter = false
                    }
                    return
                }
                guard let snapshot = snapshot else { return }

                if snapshot.exists {
                    let rawData = snapshot.data() ?? [:]
                    guard Self.isFitRPGHeroDocument(rawData) else {
                        // Shared ecosystem account (FoodTracker/Workout/Stepper) or post-cleanup deleted FitRPG profile:
                        // clear loading state so ClassSelectionView -> createFitRPGHero runs cleanly.
                        DispatchQueue.main.async {
                            self.characterLoadError = nil
                            self.isLoadingCharacter = false
                            self.currentCharacter = nil
                            self.clanListener?.remove()
                            self.currentListenedClanId = nil
                            self.userClan = nil
                        }
                        return
                    }
                    do {
                        var char = try snapshot.data(as: Character.self)
                        if char.id.isEmpty {
                            char.id = snapshot.documentID
                        }
                        DispatchQueue.main.async {
                            let shouldLevelUp = Self.shouldEmitLevelUpEvent(previous: self.currentCharacter, updated: char)
                            self.characterLoadError = nil
                            self.isLoadingCharacter = false
                            self.currentCharacter = char
                            self.writeWidgetSnapshot(from: char)
                            if shouldLevelUp {
                                self.recentLevelUpEvent = char.level
                            }
                            self.applyEnergyRegenIfNeeded()
                            self.startEnergyRegenTimerIfNeeded()
                            if let pendingToken = self.pendingFCMToken {
                                self.pendingFCMToken = nil
                                self.updateFCMToken(pendingToken)
                            } else if let deviceToken = self.latestDeviceFCMToken,
                                      !deviceToken.isEmpty,
                                      char.fcmToken != deviceToken {
                                self.updateFCMToken(deviceToken)
                            }
                            TrackingManager.shared.setUserProperty(name: "hero_class", value: char.selectedClass.rawValue)
                            TrackingManager.shared.setUserProperty(name: "hero_level", value: "\(char.level)")
                            
                            // Manage Clan Listener
                            if let clanId = char.clanId {
                                if self.currentListenedClanId != clanId {
                                    self.startListeningToClan(clanId: clanId)
                                }
                            } else {
                                self.clanListener?.remove()
                                self.currentListenedClanId = nil
                                self.userClan = nil
                            }
                        }
                    } catch {
                        #if DEBUG
                        print("Error decoding character from Firestore: \(error)")
                        #endif
                        // Document EXISTS and passed isFitRPGHeroDocument — never route an existing hero
                        // back to ClassSelectionView; surface a retryable load error instead.
                        DispatchQueue.main.async {
                            self.isLoadingCharacter = false
                            self.characterLoadError = AppLanguageManager.shared.localized("Could not load your hero profile. Tap Retry.")
                        }
                    }
                } else {
                    // New user — no character in Firestore yet.
                    // Set to nil so MainHubView shows ClassSelectionView for class setup.
                    DispatchQueue.main.async {
                        self.characterLoadError = nil
                        self.isLoadingCharacter = false
                        self.currentCharacter = nil
                        self.clanListener?.remove()
                        self.currentListenedClanId = nil
                        self.userClan = nil
                    }
                }
            }
    }
    
    private func startListeningToClan(clanId: String) {
        clanListener?.remove()
        currentListenedClanId = clanId
        
        clanListener = Firestore.firestore().collection("clans").document(clanId)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self, let snapshot = snapshot else { return }
                
                if snapshot.exists {
                    do {
                        let clan = try snapshot.data(as: Clan.self)
                        DispatchQueue.main.async {
                            // Check if user is still in the clan (self-healing if kicked/left offline)
                            if let char = self.currentCharacter, !clan.members.contains(where: { $0.id == char.id }) {
                                // User was kicked or clan was bugged — clear server-owned clanId via leaveClan CF
                                self.clanListener?.remove()
                                self.currentListenedClanId = nil
                                self.userClan = nil
                                
                                var updatedChar = char
                                updatedChar.clanId = nil
                                self.currentCharacter = updatedChar
                                Task {
                                    _ = try? await Functions.functions().httpsCallable("leaveClan").call([:])
                                }
                            } else {
                                self.userClan = clan
                            }
                        }
                    } catch {
                        #if DEBUG
                        print("Error decoding clan from Firestore: \(error)")
                        #endif
                    }
                } else {
                    // Clan was disbanded or deleted — clear server-owned clanId via leaveClan CF
                    DispatchQueue.main.async {
                        self.clanListener?.remove()
                        self.currentListenedClanId = nil
                        self.userClan = nil
                        
                        if var char = self.currentCharacter {
                            char.clanId = nil
                            self.currentCharacter = char
                            Task {
                                _ = try? await Functions.functions().httpsCallable("leaveClan").call([:])
                            }
                        }
                    }
                }
            }
    }
    
    // MARK: - Character & Clan Sync
    /// Client-safe profile sync. Protected economy/level/progression/selectedClass/clanId/username/stats fields are server-only on deployed rules.
    static let clientWritableUserKeys: Set<String> = [
        "id", "avatarName", "lastActive", "lastHealthSyncDate", "fcmToken"
    ]

    static func clampedRepLogCount(_ reps: Int) -> Int {
        guard reps > 0 else { return 0 }
        return min(200, reps)
    }

    /// Logs exercise reps via server-authoritative `awardActivityRewards` (`reason: "rep_log"`),
    /// updating local `currentCharacter?.stats` optimistically without writing `stats` directly to Firestore.
    func logExerciseReps(exercise: CharacterClass, reps: Int) async {
        let clampedReps = Self.clampedRepLogCount(reps)
        guard clampedReps > 0 else { return }
        let originalUid: String? = await MainActor.run {
            guard let live = self.currentCharacter, !live.id.isEmpty else { return nil }
            return live.id
        }
        guard let uid = originalUid, Auth.auth().currentUser != nil else { return }

        await MainActor.run {
            if var live = self.currentCharacter, live.id == uid {
                switch exercise {
                case .archer:    live.stats.totalSquats += clampedReps
                case .mage:      live.stats.totalPushups += clampedReps
                case .swordsman: live.stats.totalPullups += clampedReps
                case .healer:    live.stats.totalDips += clampedReps
                }
                self.currentCharacter = live
            }
        }

        do {
            _ = try await Functions.functions().httpsCallable("awardActivityRewards").call([
                "reason": "rep_log",
                "exercise": exercise.rawValue,
                "exerciseClass": exercise.rawValue,
                "reps": clampedReps
            ])
        } catch {
            await MainActor.run {
                if var live = self.currentCharacter, live.id == uid {
                    switch exercise {
                    case .archer:    live.stats.totalSquats = max(0, live.stats.totalSquats - clampedReps)
                    case .mage:      live.stats.totalPushups = max(0, live.stats.totalPushups - clampedReps)
                    case .swordsman: live.stats.totalPullups = max(0, live.stats.totalPullups - clampedReps)
                    case .healer:    live.stats.totalDips = max(0, live.stats.totalDips - clampedReps)
                    }
                    self.currentCharacter = live
                }
            }
            #if DEBUG
            print("logExerciseReps failed: \(error)")
            #endif
        }
    }

    /// Builds the client-writable Firestore merge payload.
    /// Never includes server-managed `clanId`, `username`, `usernameLower`, `gold`, or `energy`.
    static func buildSyncCharacterPayload(for character: Character) -> [String: Any]? {
        guard var data = try? Firestore.Encoder().encode(character) else { return nil }
        data = data.filter { Self.clientWritableUserKeys.contains($0.key) }
        return data
    }

    /// Builds the minimal avatar-only merge payload so changing avatar never resends `stats`
    /// and never risks triggering Firestore `stats` delta `PERMISSION_DENIED`.
    static func buildUpdateAvatarPayload(_ avatarName: String) -> [String: Any] {
        ["avatarName": avatarName]
    }

    func updateAvatar(_ avatarName: String) async {
        let trimmed = avatarName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let targetUid: String? = await MainActor.run {
            guard var char = self.currentCharacter else { return nil }
            char.avatarName = trimmed
            self.currentCharacter = char
            self.writeWidgetSnapshot(from: char)
            return char.id
        }
        guard let uid = targetUid, !uid.isEmpty else { return }

        let payload = Self.buildUpdateAvatarPayload(trimmed)
        do {
            try await Firestore.firestore().collection("users").document(uid).setData(payload, merge: true)
        } catch {
            #if DEBUG
            print("⚠️ updateAvatar failed: \(error.localizedDescription)")
            #endif
        }
    }

    func syncCharacter(_ character: Character) {
        let updated = character
        if Thread.isMainThread {
            self.currentCharacter = updated
            self.writeWidgetSnapshot(from: updated)
        } else {
            DispatchQueue.main.async {
                self.currentCharacter = updated
                self.writeWidgetSnapshot(from: updated)
            }
        }

        guard let data = Self.buildSyncCharacterPayload(for: updated) else { return }
        // Merge so we never wipe sibling-app or server-owned economy fields.
        Firestore.firestore().collection("users").document(updated.id).setData(data, merge: true) { error in
            if let error {
                #if DEBUG
                print("⚠️ syncCharacter failed: \(error.localizedDescription)")
                #endif
            }
        }
    }

    /// Atomic server-authoritative class switch via `switchFitRPGClass` CF.
    /// Prevents cross-class gear exploits and client equip races.
    func switchPrimaryClass(_ newClass: CharacterClass, completion: ((Bool, String?) -> Void)? = nil) {
        guard var char = currentCharacter else {
            completion?(false, nil)
            return
        }
        let previous = char
        let previousWeaponFits = char.equippedWeapon?.classRestriction == newClass || char.equippedWeapon?.classRestriction == nil
        let previousArmorFits = char.equippedArmor?.classRestriction == newClass || char.equippedArmor?.classRestriction == nil
        char.selectedClass = newClass
        if !previousWeaponFits, let starterWeapon = EquipmentItem.starterWeapons[newClass], char.ownedEquipmentIds.contains(starterWeapon.id) {
            char.equippedWeaponId = starterWeapon.id
        } else if !previousWeaponFits {
            char.equippedWeaponId = nil
        }
        if !previousArmorFits, let starterArmor = EquipmentItem.starterArmors[newClass], char.ownedEquipmentIds.contains(starterArmor.id) {
            char.equippedArmorId = starterArmor.id
        } else if !previousArmorFits {
            char.equippedArmorId = nil
        }
        currentCharacter = char
        writeWidgetSnapshot(from: char)

        Task {
            do {
                let res = try await Functions.functions().httpsCallable("switchFitRPGClass").call([
                    "selectedClass": newClass.rawValue
                ])
                let dict = res.data as? [String: Any]
                await MainActor.run {
                    if var live = self.currentCharacter {
                        live.selectedClass = newClass
                        if let dict, dict.keys.contains("equippedWeaponId") {
                            live.equippedWeaponId = dict["equippedWeaponId"] as? String
                        }
                        if let dict, dict.keys.contains("equippedArmorId") {
                            live.equippedArmorId = dict["equippedArmorId"] as? String
                        }
                        self.currentCharacter = live
                        self.writeWidgetSnapshot(from: live)
                    }
                    TrackingManager.shared.track(.classSwitched(toClass: newClass.rawValue))
                    completion?(true, nil)
                }
            } catch {
                await MainActor.run {
                    if self.currentCharacter?.id == previous.id {
                        self.currentCharacter = previous
                        self.writeWidgetSnapshot(from: previous)
                    }
                    let msg = Self.userFacingCallableError(error, fallback: AppLanguageManager.shared.localized("Couldn't switch class. Try again."))
                    self.lastActionError = msg
                    completion?(false, msg)
                }
            }
        }
    }

    /// Server-authoritative hero rename via `updateFitRPGUsername` CF (enforces uniqueness & syncs clan member list).
    func updateUsername(_ newName: String, completion: @escaping (Bool, String?) -> Void) {
        guard currentCharacter != nil else {
            completion(false, nil)
            return
        }
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("updateFitRPGUsername").call([
                    "username": newName
                ])
                await MainActor.run {
                    if var live = self.currentCharacter {
                        live.username = newName
                        self.currentCharacter = live
                        self.writeWidgetSnapshot(from: live)
                    }
                    completion(true, nil)
                }
            } catch {
                let fallback = AppLanguageManager.shared.localized("Could not update hero name.")
                let nsErr = error as NSError
                let msg = (nsErr.domain == FunctionsErrorDomain && nsErr.code == FunctionsErrorCode.alreadyExists.rawValue)
                    ? AppLanguageManager.shared.localized("This name is already taken. Please choose another.")
                    : Self.userFacingCallableError(error, fallback: fallback)
                await MainActor.run {
                    completion(false, msg)
                }
            }
        }
    }

    private func writeWidgetSnapshot(from character: Character) {
        let signature = "\(character.username)|\(character.selectedClass.rawValue)|\(character.level)|\(character.xp)|\(character.gold)|\(character.unwrappedStreak)"
        let now = Date()
        guard signature != lastWidgetSignature || now.timeIntervalSince(lastWidgetReloadAt) >= 30 else {
            return
        }
        lastWidgetSignature = signature
        SharedWidgetStore.save(
            WidgetHeroSnapshot(
                username: character.username,
                className: character.selectedClass.rawValue.uppercased(),
                level: character.level,
                xp: character.xp,
                nextLevelXP: character.xpForNextLevel,
                gold: character.gold,
                streakDays: character.unwrappedStreak,
                updatedAt: now
            )
        )
        // Throttle WidgetKit timeline reloads (max once every 15s) with a trailing reload so the widget never stays stale.
        let elapsed = now.timeIntervalSince(lastWidgetReloadAt)
        if elapsed >= 15 {
            pendingWidgetReloadTask?.cancel()
            pendingWidgetReloadTask = nil
            lastWidgetReloadAt = now
            WidgetCenter.shared.reloadAllTimelines()
        } else if pendingWidgetReloadTask == nil {
            let remaining = max(1.0, 15.0 - elapsed)
            pendingWidgetReloadTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(remaining))
                guard let self, !Task.isCancelled else { return }
                self.pendingWidgetReloadTask = nil
                self.lastWidgetReloadAt = Date()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
    
    /// Local/offline PvP does not mint. Ranked rewards go through `resolvePvPBattle`.
    /// A bare xp/gold sum is not a reward fact, so this no longer writes economy.
    func awardBattleRewards(xp: Int, gold: Int, isPvP: Bool = false, isPvPWinner: Bool? = nil, reason: String = "activity") {
        _ = (xp, gold, isPvPWinner, reason)
        if isPvP {
            #if DEBUG
            print("Skipping server mint for local/offline PvP — use resolvePvPBattle for ranked rewards.")
            #endif
            return
        }
        if Thread.isMainThread {
            lastActionError = "Couldn't save rewards. Check your connection."
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.lastActionError = "Couldn't save rewards. Check your connection."
            }
        }
    }

    static func isNetworkOrUnavailableError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            return true
        }
        if ns.domain == FunctionsErrorDomain,
           let code = FunctionsErrorCode(rawValue: ns.code) {
            return code == .unavailable || code == .deadlineExceeded || code == .internal
        }
        return false
    }

    func resolvePvPBattle(battleId: String) {
        let markSettling = {
            self.lastPvPSettlement = PvPSettlementResult(status: .settling)
        }
        if Thread.isMainThread {
            markSettling()
        } else {
            DispatchQueue.main.async(execute: markSettling)
        }
        Task {
            func callResolve() async throws -> [String: Any]? {
                let result = try await Functions.functions().httpsCallable("resolvePvPBattle").call([
                    "battleId": battleId
                ])
                return result.data as? [String: Any]
            }

            do {
                var data: [String: Any]?
                do {
                    data = try await callResolve()
                } catch {
                    let ns = error as NSError
                    let isEarlyPrecondition = ns.domain == FunctionsErrorDomain
                        && FunctionsErrorCode(rawValue: ns.code) == .failedPrecondition
                        && ns.localizedDescription.lowercased().contains("not completed")
                    if isEarlyPrecondition {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        data = try await callResolve()
                    } else {
                        throw error
                    }
                }
                let outcome = (data?["outcome"] as? String) ?? "draw"
                var xp = 0
                var gold = 0
                if let rewards = data?["rewards"] as? [String: Any] {
                    xp = rewards["xp"] as? Int ?? Int(rewards["xp"] as? Double ?? 0)
                    gold = rewards["gold"] as? Int ?? Int(rewards["gold"] as? Double ?? 0)
                } else {
                    // alreadySettled path returns outcome only — use known server table
                    let mapped = FitRPGEconomyCaps.pvpRewards(outcome: outcome)
                    xp = mapped.xp
                    gold = mapped.gold
                }
                await MainActor.run {
                    self.lastPvPSettlement = PvPSettlementResult(
                        status: .settled(outcome: outcome, xp: xp, gold: gold)
                    )
                    if gold > 0 {
                        DailyQuestProgressStore.record(.goldEarned, amount: gold)
                    }
                    if outcome == "win" {
                        DailyQuestProgressStore.record(.pvpMatch)
                        AppReviewManager.shared.recordPositiveMilestone()
                    }
                    TrackingManager.shared.track(.pvpMatchCompleted(mode: "pvp", outcome: outcome, surrendered: false))
                }
            } catch {
                let shouldRetryOnReconnect = Self.isNetworkOrUnavailableError(error)
                await MainActor.run {
                    if shouldRetryOnReconnect || !NetworkMonitor.shared.isConnected {
                        MultiplayerService.shared.markPendingOfflineSettlement(battleId: battleId)
                    }
                    self.lastPvPSettlement = PvPSettlementResult(status: .failed)
                    self.lastActionError = AppLanguageManager.shared.localized("Couldn't settle PvP rewards.")
                }
                TrackingManager.shared.recordError(error, context: "resolvePvPBattle")
                #if DEBUG
                print("resolvePvPBattle failed: \(error)")
                #endif
            }
        }
    }

    /// Story stage clear: CF mints capped XP/gold and advances storyStage server-side.
    /// Replaying an already-cleared stage awards practice XP/Gold without failing `wrong_stage`.
    func awardStoryStageRewards(
        stage: Int,
        repsCompleted: Int = 0,
        exerciseClass: CharacterClass? = nil,
        completion: @escaping (StoryStageRewardOutcome?) -> Void = { _ in }
    ) {
        guard let currentChar = currentCharacter else {
            completion(nil)
            return
        }
        let isReplay = stage < currentChar.storyStage
        let performedClass = exerciseClass ?? currentChar.selectedClass
        let safeReps = min(200, max(0, repsCompleted))

        Task {
            do {
                var payload: [String: Any] = isReplay
                    ? [
                        "reason": "practice",
                        "reps": max(5, min(25, safeReps > 0 ? safeReps : stage)),
                        "exerciseClass": performedClass.rawValue
                    ]
                    : ["reason": "story", "completedStoryStage": stage]
                if !isReplay && safeReps > 0 {
                    payload["reps"] = safeReps
                    payload["exerciseClass"] = performedClass.rawValue
                }
                let result = try await Functions.functions().httpsCallable("awardActivityRewards").call(payload)
                let data = result.data as? [String: Any]
                let awardedXP = Self.intValue(data?["xp"])
                let awardedGold = Self.intValue(data?["gold"])
                let serverCreditedReps = Self.intValue(data?["creditedReps"])
                let isCapped = (data?["capped"] as? Bool == true)
                    || (data?["reason"] as? String == "daily_cap")
                await MainActor.run {
                    if safeReps > 0 {
                        // Server atomically credits `stats.total*` and `progressions[cls]` when `creditedReps > 0`
                        // (including first-time story completion with `reps > 0`). Only log via `rep_log` if server credited 0 reps.
                        if serverCreditedReps == 0, self.currentCharacter?.id == currentChar.id {
                            Task {
                                await self.logExerciseReps(exercise: performedClass, reps: safeReps)
                            }
                        }
                        DailyQuestProgressStore.recordExercise(for: performedClass, amount: safeReps)
                        if self.userClan != nil {
                            self.addClanReps(safeReps)
                        }
                    }
                    if awardedGold > 0 {
                        DailyQuestProgressStore.record(.goldEarned, amount: awardedGold)
                    }
                    TrackingManager.shared.track(.pveBattleCompleted(mode: "story", bossId: "stage_\(stage)", won: true))
                    completion(StoryStageRewardOutcome(xp: awardedXP, gold: awardedGold, reachedDailyCap: isCapped))
                }
            } catch {
                if Self.isDailyCapError(error) {
                    await MainActor.run {
                        if safeReps > 0 {
                            DailyQuestProgressStore.recordExercise(for: performedClass, amount: safeReps)
                            if self.currentCharacter?.clanId != nil {
                                self.addClanReps(min(safeReps, 50))
                            }
                        }
                        TrackingManager.shared.track(.pveBattleCompleted(mode: "story", bossId: "stage_\(stage)", won: true))
                        completion(StoryStageRewardOutcome(xp: 0, gold: 0, reachedDailyCap: true))
                    }
                    return
                }
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Couldn't save story rewards. Check your connection.")
                    )
                    completion(nil)
                }
                #if DEBUG
                print("awardStoryStageRewards failed: \(error)")
                #endif
            }
        }
    }
    
    /// Free-train session complete rewards. Energy via CF `adjustEnergy` op `train` only (+5, +40/day).
    /// Completion reports `(xp, gold, energy, succeeded)`. Does NOT mutate Firestore `stats` before CF confirms.
    func awardWorkoutRewards(
        reps: Int,
        exerciseClass: CharacterClass? = nil,
        completion: @escaping (_ xp: Int, _ gold: Int, _ energy: Int, _ succeeded: Bool) -> Void
    ) {
        guard let char = currentCharacter, reps > 0 else {
            completion(0, 0, 0, true)
            return
        }

        let originalUid = char.id
        let performedClass = exerciseClass ?? char.selectedClass
        let localRemaining = max(0, CameraTrackingVM.freeTrainingDailyCapPublic - CameraTrackingVM.freeTrainingRepsUsedToday())
        let serverRemaining = char.remainingFreeTrainingRepsToday()
        let remaining = min(localRemaining, serverRemaining)
        let cappedReps = min(reps, remaining, 50)
        if cappedReps <= 0 {
            // Practice mode: daily XP/Gold cap already reached — still record lifetime exercise stats via server `rep_log`, daily quests, and guild reps.
            let statReps = min(reps, 200)
            if self.currentCharacter?.id == originalUid {
                Task {
                    await self.logExerciseReps(exercise: performedClass, reps: statReps)
                }
            }
            DailyQuestProgressStore.recordExercise(for: performedClass, amount: statReps)
            if self.currentCharacter?.clanId != nil {
                self.addClanReps(min(statReps, 50))
            }
            TrackingManager.shared.track(.workoutCompleted(exerciseClass: performedClass.rawValue, reps: reps, capped: true))
            completion(0, 0, 0, true)
            return
        }

        Task {
            var confirmedXP = 0
            var confirmedGold = 0
            var confirmedEnergy = 0
            var serverCreditedReps = 0
            var activitySucceeded = false

            do {
                let rewardResult = try await Functions.functions().httpsCallable("awardActivityRewards").call([
                    "reps": cappedReps,
                    "reason": "workout",
                    "exerciseClass": performedClass.rawValue
                ])
                if let data = rewardResult.data as? [String: Any] {
                    confirmedXP = Self.intValue(data["xp"])
                    confirmedGold = Self.intValue(data["gold"])
                    serverCreditedReps = Self.intValue(data["creditedReps"])
                }
                activitySucceeded = true
            } catch {
                let errMsg = error.localizedDescription.lowercased()
                if errMsg.contains("daily_cap") || errMsg.contains("daily practice") {
                    // Server cap already reached on another device or via Story replay — treat as graceful Practice Mode.
                    activitySucceeded = true
                } else {
                    await MainActor.run {
                        self.lastActionError = Self.userFacingCallableError(
                            error,
                            fallback: AppLanguageManager.shared.localized("Couldn't save workout rewards.")
                        )
                    }
                    TrackingManager.shared.recordError(error, context: "awardWorkoutRewards")
                    #if DEBUG
                    print("awardWorkoutRewards CF failed: \(error)")
                    #endif
                }
            }

            if activitySucceeded {
                TrackingManager.shared.track(
                    .workoutCompleted(
                        exerciseClass: performedClass.rawValue,
                        reps: cappedReps,
                        capped: confirmedXP == 0 && confirmedGold == 0
                    )
                )
                // Server atomically increments `stats.total*` for `serverCreditedReps`.
                // Log any extra reps above the daily reward cap (or all reps if server hit daily cap) via `rep_log`.
                let totalRecordedReps = min(reps, 200)
                let extraLocalStatReps = max(0, totalRecordedReps - serverCreditedReps)
                if extraLocalStatReps > 0 {
                    await self.logExerciseReps(exercise: performedClass, reps: extraLocalStatReps)
                }
                do {
                    let result = try await Functions.functions().httpsCallable("adjustEnergy").call([
                        "op": "train"
                    ])
                    if let data = result.data as? [String: Any] {
                        confirmedEnergy = Self.intValue(data["trainAwarded"])
                        if let serverEnergy = data["energy"] as? Int {
                            await MainActor.run {
                                if var c = self.currentCharacter, c.id == originalUid {
                                    c.energy = serverEnergy
                                    self.currentCharacter = c
                                }
                            }
                        }
                    }
                } catch {
                    #if DEBUG
                    print("awardWorkoutRewards train energy CF failed: \(error)")
                    #endif
                    confirmedEnergy = 0
                }

                await MainActor.run {
                    CameraTrackingVM.recordFreeTrainingRepsAwarded(cappedReps)
                    DailyQuestProgressStore.recordExercise(for: performedClass, amount: totalRecordedReps)
                    if confirmedGold > 0 {
                        DailyQuestProgressStore.record(.goldEarned, amount: confirmedGold)
                    }
                    if self.userClan != nil {
                        self.addClanReps(min(totalRecordedReps, 50))
                    }
                    if let c = self.currentCharacter, c.id == originalUid {
                        self.writeWidgetSnapshot(from: c)
                    }
                    completion(confirmedXP, confirmedGold, confirmedEnergy, true)
                }
            } else {
                await MainActor.run {
                    completion(0, 0, 0, false)
                }
            }
        }
    }
    
    // MARK: - Matchmaking & Real-Time PvP
    // MARK: - Game Loop
    // Real combat execution is now handled by MultiplayerService and BattleEngine
    

    // MARK: - Server Integrations
    /// Result of PvE settle: success with server-capped rewards, or failure (no celebration).
    struct PvEResolveResult {
        let success: Bool
        let droppedItemId: String?
        let xp: Int
        let gold: Int
    }

    /// Server-stamped PvE session start (`boss_raid` or `dungeon`). Deducts 10 Energy atomically on server.
    func startPvEBattle(
        mode: String,
        bossId: String? = nil,
        exerciseClass: CharacterClass? = nil,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        var payload: [String: Any] = ["mode": mode]
        if let bossId, !bossId.isEmpty {
            payload["bossId"] = bossId
        }
        if let exerciseClass {
            payload["exerciseClass"] = exerciseClass.rawValue
        }

        Task { [weak self] in
            do {
                let result = try await Functions.functions().httpsCallable("startPvEBattle").call(payload)
                let data = result.data as? [String: Any]
                guard let sessionId = data?["sessionId"] as? String, !sessionId.isEmpty else {
                    let err = NSError(
                        domain: "FitRPG.PvE",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: AppLanguageManager.shared.localized("Couldn't start PvE battle. Try again.")]
                    )
                    await MainActor.run {
                        self?.lastActionError = err.localizedDescription
                        completion(.failure(err))
                    }
                    return
                }
                let serverEnergy = data?["energy"] as? Int
                await MainActor.run {
                    if let self, let serverEnergy, var live = self.currentCharacter {
                        live.energy = serverEnergy
                        self.currentCharacter = live
                        self.scheduleEnergyRestoredNotification(for: live.energy, maxEnergy: live.maxEnergy)
                    }
                    completion(.success(sessionId))
                }
            } catch {
                let ns = error as NSError
                let serverMsg = ns.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                let message: String
                if ns.domain == FunctionsErrorDomain,
                   let code = FunctionsErrorCode(rawValue: ns.code),
                   (code == .failedPrecondition || code == .resourceExhausted || code == .invalidArgument),
                   !serverMsg.isEmpty {
                    message = AppLanguageManager.localizedString(serverMsg)
                } else {
                    message = Self.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Couldn't start PvE battle. Check your connection.")
                    )
                }
                let wrapped = NSError(
                    domain: "FitRPG.PvE",
                    code: ns.code,
                    userInfo: [NSLocalizedDescriptionKey: message]
                )
                await MainActor.run {
                    self?.lastActionError = message
                    completion(.failure(wrapped))
                }
                #if DEBUG
                print("startPvEBattle failed: \(error)")
                #endif
            }
        }
    }

    func resolvePvEBattle(
        won: Bool,
        bossId: String,
        sessionId: String? = nil,
        reps: Int = 0,
        exerciseClass: CharacterClass? = nil,
        completion: @escaping (PvEResolveResult) -> Void
    ) {
        guard let sessionId, !sessionId.isEmpty else {
            DispatchQueue.main.async {
                self.lastActionError = "Missing raid session. Please start a new raid."
                completion(PvEResolveResult(success: false, droppedItemId: nil, xp: 0, gold: 0))
            }
            return
        }
        let functions = Functions.functions()
        var payload: [String: Any] = [
            "won": won,
            "bossId": bossId,
            "sessionId": sessionId
        ]
        let safeReps = min(120, max(0, reps))
        if safeReps > 0 {
            payload["reps"] = safeReps
        }
        if let exerciseClass {
            payload["exerciseClass"] = exerciseClass.rawValue
        }

        functions.httpsCallable("resolvePvEBattle").call(payload) { [weak self] result, error in
            if let error = error {
                #if DEBUG
                print("Error resolving PvE battle on server: \(error)")
                #endif
                let message = Self.userFacingCallableError(
                    error,
                    fallback: "Couldn't save raid rewards. Check your connection."
                )
                DispatchQueue.main.async {
                    self?.lastActionError = message
                    completion(PvEResolveResult(success: false, droppedItemId: nil, xp: 0, gold: 0))
                }
                return
            }
            let data = result?.data as? [String: Any]
            let droppedItemId = data?["droppedItemId"] as? String
            let serverXP = data?["xp"] as? Int ?? Self.intValue(data?["xp"])
            let serverGold = data?["gold"] as? Int ?? Self.intValue(data?["gold"])
            DispatchQueue.main.async {
                completion(PvEResolveResult(
                    success: true,
                    droppedItemId: droppedItemId,
                    xp: serverXP,
                    gold: serverGold
                ))
            }
        }
    }

    func blockUser(uid: String) {
        guard !uid.isEmpty, uid != currentCharacter?.id else { return }
        BlockedUsersStore.block(uid)
        blockedUsersRevision += 1
        TrackingManager.shared.track(.ugcBlocked)
        // Remove friendship server-side via removeFriend CF if currently friends
        if var char = currentCharacter, char.unwrappedFriends.contains(uid) {
            char.friends = char.unwrappedFriends.filter { $0 != uid }
            currentCharacter = char
            Task {
                _ = try? await Functions.functions().httpsCallable("removeFriend").call(["targetUid": uid])
            }
        }
    }

    func unblockUser(uid: String) {
        BlockedUsersStore.unblock(uid)
        blockedUsersRevision += 1
    }
    
    static func parseWorldBossAttackOutcome(_ dict: [String: Any]?) -> WorldBossAttackOutcome? {
        let serverDamage = Self.intValue(dict?["damage"])
        guard serverDamage > 0 else { return nil }
        let graceWindow = dict?["graceWindow"] as? Bool ?? false
        let consolationXp = Self.intValue(dict?["consolationXp"])
        let consolationGold = Self.intValue(dict?["consolationGold"])
        return WorldBossAttackOutcome(
            damage: serverDamage,
            graceWindow: graceWindow,
            consolationXp: consolationXp,
            consolationGold: consolationGold
        )
    }

    func attackWorldBoss(reps: Int, correctForm: Bool = true, completion: ((WorldBossAttackOutcome?) -> Void)? = nil) {
        guard reps > 0 else {
            completion?(nil)
            return
        }
        let functions = Functions.functions()
        let clampedReps = min(reps, 80)
        Task {
            do {
                let res = try await functions.httpsCallable("attackWorldBoss").call([
                    "reps": clampedReps,
                    "correctForm": correctForm
                ])
                let dict = res.data as? [String: Any]
                let outcome = Self.parseWorldBossAttackOutcome(dict)
                await MainActor.run {
                    if let outcome {
                        self.lastWorldBossDamage = outcome.damage
                    }
                    // Server atomically increments `stats.total*` and `progressions[cls].totalReps`;
                    // only update local daily quest progress and clan reps here.
                    if let live = self.currentCharacter {
                        DailyQuestProgressStore.recordExercise(for: live.selectedClass, amount: clampedReps)
                    }
                    if self.currentCharacter?.clanId != nil {
                        self.addClanReps(clampedReps)
                    }
                    if let outcome {
                        TrackingManager.shared.track(.worldBossAttacked(reps: clampedReps, damage: outcome.damage))
                    }
                    completion?(outcome)
                }
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("World Boss attack failed. Energy may not have been charged.")
                    )
                    completion?(nil)
                }
                #if DEBUG
                print("Error attacking world boss: \(error)")
                #endif
            }
        }
    }
    // MARK: - Clan Operations
    func createClan(name: String, description: String, emblem: String, completion: ((Result<String, Error>) -> Void)? = nil) {
        guard currentCharacter != nil else {
            let err = NSError(domain: "FitRPG", code: -1, userInfo: [NSLocalizedDescriptionKey: AppLanguageManager.shared.localized("No active hero found.")])
            completion?(.failure(err))
            return
        }
        guard let cleanName = UGCText.clanName(name) else {
            let msg = AppLanguageManager.shared.localized("Clan name is not allowed.")
            lastActionError = msg
            completion?(.failure(NSError(domain: "FitRPG", code: -2, userInfo: [NSLocalizedDescriptionKey: msg])))
            return
        }
        guard let cleanDescription = UGCText.clanDescription(description) else {
            let msg = AppLanguageManager.shared.localized("Clan description is not allowed.")
            lastActionError = msg
            completion?(.failure(NSError(domain: "FitRPG", code: -3, userInfo: [NSLocalizedDescriptionKey: msg])))
            return
        }
        let cleanEmblem = UGCText.clanEmblem(emblem) ?? "shield.fill"
        Task {
            do {
                let result = try await Functions.functions().httpsCallable("createClan").call([
                    "name": cleanName,
                    "description": cleanDescription,
                    "emblem": cleanEmblem
                ])
                let clanId = (result.data as? [String: Any])?["clanId"] as? String
                await MainActor.run {
                    guard let clanId else {
                        let msg = AppLanguageManager.shared.localized("Couldn't create clan. Try again.")
                        self.lastActionError = msg
                        completion?(.failure(NSError(domain: "FitRPG", code: -4, userInfo: [NSLocalizedDescriptionKey: msg])))
                        return
                    }
                    self.currentCharacter?.clanId = clanId
                    self.startListeningToClan(clanId: clanId)
                    TrackingManager.shared.track(.clanAction(action: "create"))
                    completion?(.success(clanId))
                }
            } catch {
                await MainActor.run {
                    let msg = Self.userFacingCallableError(error, fallback: AppLanguageManager.shared.localized("Couldn't create clan. Try again."))
                    self.lastActionError = msg
                    completion?(.failure(NSError(domain: "FitRPG", code: -5, userInfo: [NSLocalizedDescriptionKey: msg])))
                }
            }
        }
    }
    
    @discardableResult
    func sendFriendRequest(to targetUid: String, completion: ((Bool) -> Void)? = nil) async -> Bool {
        let hasChar = await MainActor.run { self.currentCharacter != nil }
        guard hasChar else {
            await MainActor.run { completion?(false) }
            return false
        }
        if BlockedUsersStore.isBlocked(targetUid) {
            await MainActor.run {
                self.lastActionError = "You've blocked this player."
                completion?(false)
            }
            return false
        }
        let functions = Functions.functions()
        do {
            // Server `sendFriendRequest` CF writes the in-app notification via Admin SDK.
            _ = try await functions.httpsCallable("sendFriendRequest").call(["targetUid": targetUid])
            await MainActor.run { completion?(true) }
            return true
        } catch {
            await MainActor.run {
                self.lastActionError = Self.userFacingCallableError(
                    error,
                    fallback: "Couldn't send friend request. Try again."
                )
                completion?(false)
            }
            #if DEBUG
            print("Failed to send friend request: \(error)")
            #endif
            return false
        }
    }
    
    /// Parses player dictionaries from the `searchPlayers` callable payload (`players` canonical, `results` legacy fallback).
    static func extractSearchPlayerDictionaries(from payload: Any?) -> [[String: Any]]? {
        guard let dict = payload as? [String: Any] else { return nil }
        return (dict["players"] as? [[String: Any]]) ?? (dict["results"] as? [[String: Any]])
    }

    /// Search players via server `searchPlayers` CF (users/{uid} is strictly owner-read-only in rules).
    func searchPlayers(query: String) async -> [Character] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }
        let blocked = BlockedUsersStore.blockedUIDs

        do {
            let res = try await Functions.functions().httpsCallable("searchPlayers").call(["query": trimmed])
            if let rawList = Self.extractSearchPlayerDictionaries(from: res.data) {
                let decoded: [Character] = rawList.compactMap { entry in
                    guard let jsonData = try? JSONSerialization.data(withJSONObject: entry),
                          let char = try? JSONDecoder().decode(Character.self, from: jsonData) else {
                        return nil
                    }
                    return char
                }
                return decoded.filter { $0.id != self.currentCharacter?.id && !blocked.contains($0.id) }
            }
        } catch {
            #if DEBUG
            print("searchPlayers CF failed: \(error)")
            #endif
        }
        return []
    }
    
    /// Remove a friend by UID from both users (server-authoritative CF)
    func removeFriendByUid(_ uid: String) async {
        guard var char = currentCharacter else { return }
        let previousFriends = char.friends
        char.friends = char.unwrappedFriends.filter { $0 != uid }
        await MainActor.run {
            self.currentCharacter = char
        }
        do {
            _ = try await Functions.functions().httpsCallable("removeFriend").call(["targetUid": uid])
        } catch {
            await MainActor.run {
                if var rolled = self.currentCharacter {
                    rolled.friends = previousFriends
                    self.currentCharacter = rolled
                }
                self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't remove friend.")
            }
            #if DEBUG
            print("removeFriend CF failed: \(error)")
            #endif
        }
    }
    
    func fetchCharacters(byUids uids: [String]) async -> [Character] {
        let unique = Array(Set(uids.filter { !$0.isEmpty }))
        guard !unique.isEmpty else { return [] }
        var characters: [Character] = []

        // Always fetch via server getPublicProfiles CF (users/{uid} is owner-read-only in rules).
        do {
            for i in stride(from: 0, to: unique.count, by: 25) {
                let chunk = Array(unique[i..<min(i + 25, unique.count)])
                let res = try await Functions.functions().httpsCallable("getPublicProfiles").call(["uids": chunk])
                if let dict = res.data as? [String: Any],
                   let profiles = dict["profiles"] as? [String: [String: Any]] {
                    for (_, entry) in profiles {
                        if let jsonData = try? JSONSerialization.data(withJSONObject: entry),
                           let char = try? JSONDecoder().decode(Character.self, from: jsonData) {
                            characters.append(char)
                        }
                    }
                }
            }
        } catch {
            #if DEBUG
            print("getPublicProfiles CF failed: \(error)")
            #endif
        }
        return characters
    }
    
    @discardableResult
    func acceptFriendRequest(from uid: String) async -> Bool {
        let functions = Functions.functions()
        do {
            _ = try await functions.httpsCallable("acceptFriendRequest").call(["senderUid": uid])
            return true
        } catch {
            await MainActor.run {
                self.lastActionError = Self.userFacingCallableError(
                    error,
                    fallback: AppLanguageManager.shared.localized("Couldn't accept friend request. Try again.")
                )
            }
            #if DEBUG
            print("Failed to accept friend request: \(error)")
            #endif
            return false
        }
    }
    
    func declineFriendRequest(from uid: String, completion: ((Bool) -> Void)? = nil) {
        let functions = Functions.functions()
        functions.httpsCallable("declineFriendRequest").call(["senderUid": uid]) { [weak self] _, error in
            DispatchQueue.main.async {
                if let error = error {
                    self?.lastActionError = Self.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Couldn't decline friend request. Try again.")
                    )
                    #if DEBUG
                    print("Failed to decline friend request: \(error)")
                    #endif
                    completion?(false)
                } else {
                    completion?(true)
                }
            }
        }
    }
    
    /// Pending spend charge IDs for matchmaking refunds (FIFO queue so concurrent calls never clobber each other).
    private var pendingEnergyChargeIds: [String] = []
    var lastEnergyChargeId: String? { pendingEnergyChargeIds.last }

    /// Awaits server `adjustEnergy(op: "spend")` before returning so `pendingEnergyCharges`
    /// is committed before matchmaking CFs run (prevents 20-energy double-charge race).
    func consumeEnergyAsync(amount: Int) async -> Bool {
        guard amount > 0 else { return false }
        let chargeId = UUID().uuidString
        let previousEnergy: Int? = await MainActor.run {
            self.applyEnergyRegenIfNeeded()
            guard var char = self.currentCharacter, char.energy >= amount else { return nil }
            let prev = char.energy
            self.pendingEnergyChargeIds.append(chargeId)
            char.energy -= amount
            self.currentCharacter = char
            self.scheduleEnergyRestoredNotification(for: char.energy, maxEnergy: char.maxEnergy)
            return prev
        }
        guard let previousEnergy else { return false }

        do {
            let result = try await Functions.functions().httpsCallable("adjustEnergy").call([
                "op": "spend", "amount": amount, "chargeId": chargeId
            ])
            if let data = result.data as? [String: Any], let energy = data["energy"] as? Int {
                await MainActor.run {
                    if var live = self.currentCharacter {
                        live.energy = energy
                        self.currentCharacter = live
                    }
                    if let serverCharge = data["chargeId"] as? String,
                       let idx = self.pendingEnergyChargeIds.lastIndex(of: chargeId) {
                        self.pendingEnergyChargeIds[idx] = serverCharge
                    }
                }
            }
            return true
        } catch {
            await MainActor.run {
                if var live = self.currentCharacter, live.energy == previousEnergy - amount {
                    live.energy = previousEnergy
                    self.currentCharacter = live
                }
                if let idx = self.pendingEnergyChargeIds.lastIndex(of: chargeId) {
                    self.pendingEnergyChargeIds.remove(at: idx)
                }
                self.lastActionError = Self.userFacingCallableError(
                    error,
                    fallback: AppLanguageManager.shared.localized("Not enough energy (need 10)")
                )
            }
            return false
        }
    }

    func consumeEnergy(amount: Int) -> Bool {
        guard amount > 0 else { return false }
        applyEnergyRegenIfNeeded()
        guard var char = currentCharacter else { return false }
        guard char.energy >= amount else { return false }
        
        let chargeId = UUID().uuidString
        pendingEnergyChargeIds.append(chargeId)
        char.energy -= amount
        self.currentCharacter = char
        scheduleEnergyRestoredNotification(for: char.energy, maxEnergy: char.maxEnergy)
        Task {
            do {
                let result = try await Functions.functions().httpsCallable("adjustEnergy").call([
                    "op": "spend", "amount": amount, "chargeId": chargeId
                ])
                if let data = result.data as? [String: Any], let energy = data["energy"] as? Int {
                    await MainActor.run {
                        self.currentCharacter?.energy = energy
                        if let serverCharge = data["chargeId"] as? String,
                           let idx = self.pendingEnergyChargeIds.lastIndex(of: chargeId) {
                            self.pendingEnergyChargeIds[idx] = serverCharge
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    // Roll back optimistic spend
                    if var c = self.currentCharacter {
                        c.energy = min(c.maxEnergy, c.energy + amount)
                        self.currentCharacter = c
                    }
                    if let idx = self.pendingEnergyChargeIds.lastIndex(of: chargeId) {
                        self.pendingEnergyChargeIds.remove(at: idx)
                    }
                    self.lastActionError = "Not enough energy (server)."
                }
            }
        }
        return true
    }

    func refundEnergy(amount: Int) {
        guard amount > 0 else { return }
        guard var char = currentCharacter else { return }
        guard !pendingEnergyChargeIds.isEmpty else {
            lastActionError = "Couldn't refund energy (no spend charge)."
            return
        }
        let chargeId = pendingEnergyChargeIds.removeLast()
        let preview = min(amount, max(0, char.maxEnergy - char.energy))
        char.energy = min(char.maxEnergy, char.energy + preview)
        self.currentCharacter = char
        Task {
            do {
                let payload: [String: Any] = ["op": "refund", "amount": amount, "chargeId": chargeId]
                let result = try await Functions.functions().httpsCallable("adjustEnergy").call(payload)
                if let data = result.data as? [String: Any], let energy = data["energy"] as? Int {
                    await MainActor.run { self.currentCharacter?.energy = energy }
                }
            } catch {
                await MainActor.run {
                    if preview > 0, var c = self.currentCharacter {
                        // Roll back optimistic refund; restore charge id for a retry if needed.
                        c.energy = max(0, c.energy - preview)
                        self.currentCharacter = c
                    }
                    self.pendingEnergyChargeIds.append(chargeId)
                    self.lastActionError = "Couldn't refund energy."
                }
            }
        }
    }

    // MARK: - Energy Regeneration
    
    private func energyRegenDefaultsKey(for uid: String) -> String {
        "lastEnergyRegenAt_\(uid)"
    }
    
    func applyEnergyRegenIfNeeded() {
        guard !isRegenInFlight else { return }
        guard var char = currentCharacter else { return }
        let key = energyRegenDefaultsKey(for: char.id)
        let now = Date()
        
        if char.energy >= char.maxEnergy {
            UserDefaults.standard.set(now, forKey: key)
            return
        }
        
        let storedLast = UserDefaults.standard.object(forKey: key) as? Date
        // Missing local clock → still ask CF (Firestore `lastEnergyRegenAt` is source of truth).
        let forceServerSync = storedLast == nil
        let lastTick = storedLast ?? now
        let elapsed = now.timeIntervalSince(lastTick)
        let pointsToAdd = Int(elapsed / Self.energyRegenInterval)
        guard pointsToAdd > 0 || forceServerSync else { return }
        
        let previewAmount = pointsToAdd > 0
            ? min(pointsToAdd, max(0, char.maxEnergy - char.energy))
            : 0
        let advancedLastTick = pointsToAdd > 0
            ? lastTick.addingTimeInterval(Double(pointsToAdd) * Self.energyRegenInterval)
            : lastTick
        
        // Local preview only — must roll back if adjustEnergy regen fails.
        if previewAmount > 0 {
            char.energy = min(char.maxEnergy, char.energy + previewAmount)
            UserDefaults.standard.set(advancedLastTick, forKey: key)
            self.currentCharacter = char
        }
        
        isRegenInFlight = true
        Task {
            do {
                let result = try await Functions.functions().httpsCallable("adjustEnergy").call(["op": "regen"])
                if let data = result.data as? [String: Any], let energy = data["energy"] as? Int {
                    await MainActor.run {
                        self.isRegenInFlight = false
                        if var c = self.currentCharacter {
                            c.energy = energy
                            self.currentCharacter = c
                            // Align local throttle with server stamp (CF sets lastEnergyRegenAt).
                            UserDefaults.standard.set(Date(), forKey: key)
                            if c.energy < c.maxEnergy {
                                let remaining = c.maxEnergy - c.energy
                                NotificationManager.shared.scheduleEnergyRestored(
                                    inSeconds: TimeInterval(remaining) * Self.energyRegenInterval
                                )
                            }
                        }
                    }
                } else {
                    await MainActor.run { self.isRegenInFlight = false }
                }
            } catch {
                await MainActor.run {
                    self.isRegenInFlight = false
                    if previewAmount > 0, var c = self.currentCharacter {
                        c.energy = max(0, c.energy - previewAmount)
                        self.currentCharacter = c
                    }
                    if let storedLast {
                        UserDefaults.standard.set(storedLast, forKey: key)
                    } else {
                        UserDefaults.standard.removeObject(forKey: key)
                    }
                    #if DEBUG
                    print("adjustEnergy regen failed: \(error)")
                    #endif
                }
            }
        }
    }
    
    private func startEnergyRegenTimerIfNeeded() {
        guard energyRegenTimer == nil else { return }
        energyRegenTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.applyEnergyRegenIfNeeded()
        }
    }
    
    private func scheduleEnergyRestoredNotification(for energy: Int, maxEnergy: Int) {
        guard energy < maxEnergy else { return }
        let remaining = maxEnergy - energy
        NotificationManager.shared.scheduleEnergyRestored(inSeconds: TimeInterval(remaining) * Self.energyRegenInterval)
    }
    
    /// Submits HealthKit activity to server `awardActivityRewards` and returns the server-confirmed result.
    /// Does NOT advance `lastHealthSyncDate` or mutate hero XP/Gold before CF confirms (prevents data loss on error).
    @discardableResult
    func handleHealthSync(result: HealthSyncResult) async -> HealthSyncResult {
        guard currentCharacter != nil else { return result }

        // Always update daily step/calorie quest progress with today's cumulative HealthKit totals
        // even when delta is 0 or the server's daily Health Sync XP cap was already reached.
        if result.dailyTotalSteps > 0 {
            DailyQuestProgressStore.record(.steps, amount: result.dailyTotalSteps)
        }
        if result.dailyTotalCalories > 0 {
            DailyQuestProgressStore.record(.calories, amount: result.dailyTotalCalories)
        }

        guard result.steps > 0 || result.activeCalories > 0 || result.workoutMinutes > 0 else {
            return HealthSyncResult(
                steps: 0,
                activeCalories: 0,
                workoutMinutes: 0,
                dailyTotalSteps: result.dailyTotalSteps,
                dailyTotalCalories: result.dailyTotalCalories,
                xpGained: 0,
                energyGained: 0,
                goldGained: 0
            )
        }

        var confirmedXP = 0
        var confirmedGold = 0
        var didFail = false
        do {
            let cfResult = try await Functions.functions().httpsCallable("awardActivityRewards").call([
                "steps": result.steps,
                "activeCalories": result.activeCalories,
                "workoutMinutes": result.workoutMinutes,
                "reason": "health_sync"
            ])
            if let data = cfResult.data as? [String: Any] {
                confirmedXP = Self.intValue(data["xp"])
                confirmedGold = Self.intValue(data["gold"])
            }
            await MainActor.run {
                if !result.processedWorkoutUUIDs.isEmpty {
                    HealthKitService.shared.commitProcessedWorkoutUUIDs(result.processedWorkoutUUIDs)
                }
                HealthKitService.shared.commitRewardedDayTotals(
                    steps: result.dailyTotalSteps,
                    calories: result.dailyTotalCalories,
                    dayKey: result.utcDayKey
                )
            }
            if confirmedGold > 0 {
                DailyQuestProgressStore.record(.goldEarned, amount: confirmedGold)
            }
        } catch {
            didFail = true
            let msg = Self.userFacingCallableError(error, fallback: AppLanguageManager.shared.localized("Couldn't save Health Sync rewards."))
            await MainActor.run {
                self.lastActionError = msg
            }
            #if DEBUG
            print("health sync rewards failed: \(error)")
            #endif
        }

        await MainActor.run {
            TrackingManager.shared.track(.healthSyncCompleted(succeeded: !didFail))
        }

        return HealthSyncResult(
            steps: result.steps,
            activeCalories: result.activeCalories,
            workoutMinutes: result.workoutMinutes,
            dailyTotalSteps: result.dailyTotalSteps,
            dailyTotalCalories: result.dailyTotalCalories,
            xpGained: confirmedXP,
            energyGained: 0,
            goldGained: confirmedGold,
            didFailServerSync: didFail
        )
    }
    
    func updateClanDescription(description: String) {
        guard let clan = userClan else { return }
        guard let clean = UGCText.clanDescription(description) else {
            lastActionError = "Clan description is not allowed."
            return
        }
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("updateClanDescription").call([
                    "clanId": clan.id,
                    "description": clean
                ])
                await MainActor.run {
                    if var live = self.userClan, live.id == clan.id {
                        live.description = clean
                        self.userClan = live
                    }
                }
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't update the clan.")
                }
            }
        }
    }
    
    func depositClanGold(amount: Int) {
        guard amount > 0, var char = currentCharacter, var clan = userClan else { return }
        guard char.gold >= amount else {
            lastActionError = "Not enough gold!"
            return
        }

        let prevUserGold = char.gold
        let prevTreasury = clan.treasuryGold ?? 0
        char.gold -= amount
        self.currentCharacter = char
        clan.treasuryGold = prevTreasury + amount
        self.userClan = clan

        Task {
            do {
                let result = try await Functions.functions().httpsCallable("depositClanGold").call(["amount": amount])
                if let data = result.data as? [String: Any] {
                    await MainActor.run {
                        if let serverGold = data["gold"] as? Int {
                            self.currentCharacter?.gold = serverGold
                        }
                        if let serverTreasury = data["treasuryGold"] as? Int {
                            self.userClan?.treasuryGold = serverTreasury
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    self.currentCharacter?.gold = prevUserGold
                    self.userClan?.treasuryGold = prevTreasury
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't deposit gold.")
                }
                #if DEBUG
                print("depositClanGold CF failed: \(error)")
                #endif
            }
        }
    }

    func activateClanBuff(_ buff: ClanBuffType, completion: @escaping (Bool, String?) -> Void) {
        guard let clan = userClan else {
            completion(false, "Join a clan first.")
            return
        }
        guard (clan.treasuryGold ?? 0) >= buff.cost else {
            let msg = "Need \(buff.cost) gold in Castle Treasury."
            lastActionError = msg
            completion(false, msg)
            return
        }

        Task {
            do {
                let result = try await Functions.functions().httpsCallable("activateClanBuff").call([
                    "buffId": buff.rawValue
                ])
                if let data = result.data as? [String: Any] {
                    await MainActor.run {
                        if let treasury = data["treasuryGold"] as? Int {
                            self.userClan?.treasuryGold = treasury
                        }
                        if let buffs = data["activeBuffs"] as? [String: Double] {
                            self.userClan?.activeBuffs = buffs
                        }
                        completion(true, "\(buff.title) activated!")
                    }
                } else {
                    await MainActor.run { completion(true, "\(buff.title) activated!") }
                }
            } catch {
                let friendly = Self.userFacingCallableError(error, fallback: "Couldn't activate blessing.")
                await MainActor.run {
                    self.lastActionError = friendly
                    completion(false, friendly)
                }
                #if DEBUG
                print("activateClanBuff CF failed: \(error)")
                #endif
            }
        }
    }
    
    func joinClan(_ clan: Clan) {
        guard let char = currentCharacter else { return }
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("joinClan").call(["clanId": clan.id])
                await MainActor.run {
                    var updated = self.currentCharacter ?? char
                    updated.clanId = clan.id
                    self.currentCharacter = updated
                    self.startListeningToClan(clanId: clan.id)
                    TrackingManager.shared.track(.clanAction(action: "join"))
                }
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Couldn't join that clan.")
                    )
                }
            }
        }
    }
    
    func changeMemberRole(memberId: String, newRole: ClanRole) {
        guard let clan = userClan else { return }
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("setClanMemberRole").call([
                    "clanId": clan.id,
                    "memberId": memberId,
                    "role": newRole.rawValue
                ])
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't change that role.")
                }
            }
        }
    }

    func kickMember(memberId: String) {
        guard let clan = userClan, memberId != currentCharacter?.id else { return }
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("kickClanMember").call([
                    "clanId": clan.id,
                    "memberId": memberId
                ])
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't remove that member.")
                }
            }
        }
    }
    
    func disbandClan() {
        guard let char = currentCharacter, let clan = userClan, clan.leaderId == char.id else { return }
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("disbandClan").call([:])
                await MainActor.run {
                    self.userClan = nil
                    self.clanListener?.remove()
                    self.currentListenedClanId = nil
                    if var updated = self.currentCharacter {
                        updated.clanId = nil
                        self.currentCharacter = updated
                    }
                    TrackingManager.shared.track(.clanAction(action: "disband"))
                }
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't disband the clan.")
                }
            }
        }
    }
    
    func leaveClan() {
        guard currentCharacter != nil, userClan != nil else { return }
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("leaveClan").call([:])
                await MainActor.run {
                    self.userClan = nil
                    self.clanListener?.remove()
                    self.currentListenedClanId = nil
                    if var updated = self.currentCharacter {
                        updated.clanId = nil
                        self.currentCharacter = updated
                    }
                    TrackingManager.shared.track(.clanAction(action: "leave"))
                }
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't leave the clan.")
                }
            }
        }
    }

    func addClanReps(_ reps: Int) {
        let amount = min(50, max(0, reps))
        guard amount > 0, let clan = userClan, let char = currentCharacter else { return }
        let previousClan = clan
        var updated = clan
        updated.totalReps += amount
        if let index = updated.members.firstIndex(where: { $0.id == char.id }) {
            updated.members[index].repsContributed += amount
        }
        userClan = updated
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("addClanReps").call(["reps": amount])
            } catch {
                await MainActor.run {
                    if self.userClan?.id == previousClan.id {
                        self.userClan = previousClan
                    }
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't save guild reps.")
                }
            }
        }
    }
    
    func startClanWar(acceptBot: Bool = false, immediateBot: Bool = false, completion: ((Bool) -> Void)? = nil) {
        guard userClan != nil else {
            completion?(false)
            return
        }
        let isPreparation = userClan?.activeWar?.phase == .preparation

        Task {
            do {
                let functions = Functions.functions()
                var payload: [String: Any] = [:]
                if acceptBot { payload["acceptBot"] = true }
                if immediateBot { payload["immediateBot"] = true }
                // Unstick legacy 24h preparation wars
                if isPreparation {
                    payload["forceActive"] = true
                    payload["acceptBot"] = true
                }
                let result = try await functions.httpsCallable("matchmakeClanWar").call(payload.isEmpty ? nil : payload)
                if let data = result.data as? [String: Any] {
                    let opponent = data["opponentName"] as? String ?? "Unknown"
                    let isBot = data["isBot"] as? Bool ?? false
                    let searching = data["searching"] as? Bool ?? false
                    #if DEBUG
                    print("Clan war: opponent=\(opponent) bot=\(isBot) searching=\(searching)")
                    #endif
                }
                // Clan listener picks up server-written activeWar state
                await MainActor.run {
                    completion?(true)
                }
            } catch {
                #if DEBUG
                print("Error starting clan war: \(error.localizedDescription)")
                #endif
                let message: String
                let ns = error as NSError
                if ns.domain == FunctionsErrorDomain {
                    switch FunctionsErrorCode(rawValue: ns.code) {
                    case .alreadyExists:
                        message = "Your clan is already in a war or searching."
                    case .permissionDenied:
                        message = "Only the clan leader can start or cancel a war."
                    case .failedPrecondition:
                        message = "Join or create a clan before starting a war."
                    default:
                        message = "Couldn't start clan war. Try again in a moment."
                    }
                } else {
                    message = "Couldn't start clan war. Try again in a moment."
                }
                await MainActor.run {
                    self.lastActionError = message
                    completion?(false)
                }
            }
        }
    }

    /// After search timeout, claim ShadowFiend bot so war becomes active without waiting for cron.
    func claimClanWarBotOpponent(completion: ((Bool) -> Void)? = nil) {
        guard userClan?.activeWar?.phase == .searching else {
            completion?(false)
            return
        }
        startClanWar(acceptBot: true, completion: completion)
    }

    func cancelClanWarSearch(completion: ((Bool) -> Void)? = nil) {
        guard userClan?.activeWar?.phase == .searching else {
            completion?(false)
            return
        }
        Task {
            do {
                let functions = Functions.functions()
                _ = try await functions.httpsCallable("cancelClanWarSearch").call()
                // Clan listener clears activeWar from server write
                await MainActor.run {
                    completion?(true)
                }
            } catch {
                #if DEBUG
                print("Error canceling clan war search: \(error.localizedDescription)")
                #endif
                await MainActor.run {
                    self.lastActionError = "Couldn't cancel war search. Try again."
                    completion?(false)
                }
            }
        }
    }

    func recordClanWarAttack(won: Bool, battleId: String? = nil) {
        Task {
            do {
                let functions = Functions.functions()
                var payload: [String: Any] = ["won": won]
                if let battleId, !battleId.isEmpty {
                    payload["battleId"] = battleId
                }
                let result = try await functions.httpsCallable("recordClanWarAttack").call(payload)
                let dict = result.data as? [String: Any]
                let serverWon = dict?["won"] as? Bool ?? won
                let xp = Self.intValue(dict?["xp"])
                let gold = Self.intValue(dict?["gold"])
                let scoreAdded = Self.intValue(dict?["scoreAdded"])
                await MainActor.run {
                    MultiplayerService.shared.clanWarSettlementFailed = false
                    self.lastClanWarSettlement = ClanWarSettlementResult(
                        battleId: battleId ?? "",
                        won: serverWon,
                        xp: xp,
                        gold: gold,
                        scoreAdded: scoreAdded
                    )
                    if gold > 0 {
                        DailyQuestProgressStore.record(.goldEarned, amount: gold)
                    }
                    TrackingManager.shared.track(.clanAction(action: serverWon ? "war_win" : "war_loss"))
                }
            } catch {
                #if DEBUG
                print("Error recording clan war attack: \(error.localizedDescription)")
                #endif
                TrackingManager.shared.recordError(error, context: "recordClanWarAttack")
                await MainActor.run {
                    MultiplayerService.shared.clanWarSettlementFailed = true
                    self.lastActionError = Self.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("War attack failed. No score was recorded — try again.")
                    )
                }
            }
        }
    }

    func recordClanWarBattle(won: Bool, battleId: String? = nil) {
        recordClanWarAttack(won: won, battleId: battleId)
    }
    
    // MARK: - Leaderboard Fetch
    func fetchLeaderboards() {
        fetchLeaderboards(for: ["global", "pvp_1v1", "Archer", "Mage", "Swordsman", "Healer"])
    }

    func fetchLeaderboards(for types: [String]) {
        Task {
            await fetchLeaderboardsAsync(for: types)
        }
    }

    func fetchLeaderboardsAsync(for types: [String]) async {
        guard Auth.auth().currentUser != nil else { return }
        let uniqueTypes = Array(Set(types))
        guard !uniqueTypes.isEmpty else { return }
        let wantsFriends = uniqueTypes.contains("friends")
        let requestedTypes = uniqueTypes.filter { $0 != "friends" }
        let blocked = BlockedUsersStore.blockedUIDs

        await MainActor.run {
            for t in uniqueTypes {
                self.leaderboardLoadingTypes.insert(t)
                self.leaderboardErrors.removeValue(forKey: t)
            }
        }

        if !requestedTypes.isEmpty {
            do {
                let result = try await Functions.functions().httpsCallable("getLeaderboards").call([
                    "types": requestedTypes
                ])
                if let payload = result.data as? [String: Any] {
                    var decodedPlayers: [String: [Character]] = [:]
                    var decodedClans: [Clan]? = nil

                    for type in requestedTypes {
                        guard let rawList = payload[type] as? [[String: Any]] else { continue }
                        if type == "clans" {
                            decodedClans = rawList.compactMap { dict -> Clan? in
                                guard JSONSerialization.isValidJSONObject(dict),
                                      let data = try? JSONSerialization.data(withJSONObject: dict) else { return nil }
                                return try? JSONDecoder().decode(Clan.self, from: data)
                            }
                        } else {
                            let players = rawList.compactMap { dict -> Character? in
                                guard JSONSerialization.isValidJSONObject(dict),
                                      let data = try? JSONSerialization.data(withJSONObject: dict) else { return nil }
                                return try? JSONDecoder().decode(Character.self, from: data)
                            }.filter { !blocked.contains($0.id) }
                            decodedPlayers[type] = players
                        }
                    }

                    await MainActor.run {
                        for (k, v) in decodedPlayers {
                            self.leaderboards[k] = v
                        }
                        if let decodedClans {
                            self.leaderboardClans = decodedClans
                        }
                        for t in requestedTypes {
                            self.leaderboardLoadingTypes.remove(t)
                        }
                    }
                } else {
                    await MainActor.run {
                        for t in requestedTypes {
                            self.leaderboardLoadingTypes.remove(t)
                        }
                    }
                }
            } catch {
                #if DEBUG
                print("getLeaderboards CF failed: \(error)")
                #endif
                let message = Self.userFacingCallableError(
                    error,
                    fallback: AppLanguageManager.shared.localized("Could not load rankings. Pull to refresh.")
                )
                await MainActor.run {
                    for t in requestedTypes {
                        self.leaderboardLoadingTypes.remove(t)
                        self.leaderboardErrors[t] = message
                    }
                    self.fetchLeaderboardsFallback(for: requestedTypes)
                }
            }
        }

        // Populate friends leaderboard only when explicitly requested (avoid redundant reads on other tabs)
        if wantsFriends {
            if let char = await MainActor.run(body: { self.currentCharacter }) {
                let friendUids = char.unwrappedFriends.filter { !blocked.contains($0) }
                if friendUids.isEmpty {
                    await MainActor.run {
                        self.leaderboards["friends"] = [char]
                        self.leaderboardLoadingTypes.remove("friends")
                    }
                } else {
                    let fetchedFriends = await self.fetchCharacters(byUids: friendUids)
                    var combined = fetchedFriends.filter { !blocked.contains($0.id) }
                    if !combined.contains(where: { $0.id == char.id }) {
                        combined.append(char)
                    }
                    combined.sort {
                        if $0.maxClassLevel != $1.maxClassLevel { return $0.maxClassLevel > $1.maxClassLevel }
                        if $0.stats.totalReps != $1.stats.totalReps { return $0.stats.totalReps > $1.stats.totalReps }
                        return $0.unwrappedPvPTrophies > $1.unwrappedPvPTrophies
                    }
                    await MainActor.run {
                        self.leaderboards["friends"] = combined
                        self.leaderboardLoadingTypes.remove("friends")
                    }
                }
            } else {
                await MainActor.run {
                    self.leaderboardLoadingTypes.remove("friends")
                }
            }
        }
    }

    private func fetchLeaderboardsFallback(for types: [String]) {
        // users/{uid} is strictly owner-read-only in firestore.rules to prevent cross-app PII exposure.
        // Leaderboards are served exclusively through the getLeaderboards Cloud Function.
        _ = types
    }

    // MARK: - Server-Authoritative Stat Points & Daily Quests

    func allocateStatPoint(stat: String, nodeId: String? = nil, completion: @escaping (Bool, String?) -> Void) {
        guard var char = currentCharacter else {
            completion(false, "No hero loaded.")
            return
        }
        guard char.statPoints > 0 else {
            completion(false, "No SP available.")
            return
        }

        char.allocateStatPoint(stat: stat)
        self.currentCharacter = char
        writeWidgetSnapshot(from: char)

        Task {
            do {
                var payload: [String: Any] = ["stat": stat]
                if let nodeId, !nodeId.isEmpty {
                    payload["nodeId"] = nodeId
                }
                let result = try await Functions.functions().httpsCallable("allocateStatPoint").call(payload)
                if let data = result.data as? [String: Any],
                   let remainingSP = data["statPoints"] as? Int {
                    await MainActor.run {
                        self.currentCharacter?.statPoints = remainingSP
                        completion(true, nil)
                    }
                } else {
                    await MainActor.run { completion(true, nil) }
                }
            } catch {
                await MainActor.run {
                    if var rolled = self.currentCharacter {
                        rolled.rollbackStatPoint(stat: stat)
                        self.currentCharacter = rolled
                        self.writeWidgetSnapshot(from: rolled)
                    }
                    let friendly = Self.userFacingCallableError(error, fallback: "Couldn't allocate stat point.")
                    self.lastActionError = friendly
                    completion(false, friendly)
                }
                #if DEBUG
                print("allocateStatPoint CF failed: \(error)")
                #endif
            }
        }
    }

    @MainActor
    func claimDailyQuest(_ quest: DailyQuest, completion: ((Bool) -> Void)? = nil) {
        guard var char = currentCharacter else {
            completion?(false)
            return
        }
        let dayKey = DailyQuestProgressStore.utcDayKey()
        let prevClaimedMap = char.claimedDailyQuests
        DailyQuestProgressStore.markClaimed(questId: quest.id)

        // Only mark claimed locally; Firestore listener delivers authoritative XP (with clan buffs), Gold, and Level-Up event.
        var claimedMap = char.claimedDailyQuests ?? [:]
        var todayIds = claimedMap[dayKey] ?? []
        if !todayIds.contains(quest.id) {
            todayIds.append(quest.id)
        }
        claimedMap[dayKey] = todayIds
        char.claimedDailyQuests = claimedMap
        self.currentCharacter = char

        Task {
            do {
                let res = try await Functions.functions().httpsCallable("awardActivityRewards").call([
                    "reason": "quest",
                    "questId": quest.id
                ])
                let awardedGold = Self.intValue((res.data as? [String: Any])?["gold"])
                let goldForQuest = awardedGold > 0 ? awardedGold : quest.goldReward
                if goldForQuest > 0 {
                    DailyQuestProgressStore.record(.goldEarned, amount: goldForQuest)
                }
                await MainActor.run {
                    TrackingManager.shared.track(.dailyQuestClaimed(questId: quest.id))
                    completion?(true)
                }
            } catch {
                await MainActor.run {
                    if var live = self.currentCharacter {
                        live.claimedDailyQuests = prevClaimedMap
                        self.currentCharacter = live
                    }
                    DailyQuestProgressStore.unmarkClaimed(questId: quest.id)
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't claim quest reward.")
                    completion?(false)
                }
                #if DEBUG
                print("claimDailyQuest CF failed: \(error)")
                #endif
            }
        }
    }
    
    @MainActor
    func claimDailyBonusChest(completion: ((Bool) -> Void)? = nil) {
        guard var char = currentCharacter else {
            completion?(false)
            return
        }
        let dayKey = DailyQuestProgressStore.utcDayKey()
        let prevClaimedMap = char.claimedDailyQuests
        let bonusGold = 100

        // Only mark claimed locally; Firestore listener delivers authoritative XP (with clan buffs), Gold, and Level-Up event.
        var claimedMap = char.claimedDailyQuests ?? [:]
        var todayIds = claimedMap[dayKey] ?? []
        if !todayIds.contains("daily_bonus_chest") {
            todayIds.append("daily_bonus_chest")
        }
        claimedMap[dayKey] = todayIds
        char.claimedDailyQuests = claimedMap
        self.currentCharacter = char

        Task {
            do {
                let res = try await Functions.functions().httpsCallable("awardActivityRewards").call([
                    "reason": "daily_quest",
                    "questId": "daily_bonus_chest"
                ])
                let awardedGold = Self.intValue((res.data as? [String: Any])?["gold"])
                DailyQuestProgressStore.record(.goldEarned, amount: awardedGold > 0 ? awardedGold : bonusGold)
                await MainActor.run {
                    TrackingManager.shared.track(.dailyQuestClaimed(questId: "daily_bonus_chest"))
                    completion?(true)
                }
            } catch {
                await MainActor.run {
                    if var live = self.currentCharacter {
                        live.claimedDailyQuests = prevClaimedMap
                        self.currentCharacter = live
                    }
                    DailyQuestStore.shared.unmarkClaimed("daily_bonus_chest")
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't open Royal Bounty Chest.")
                    completion?(false)
                }
                #if DEBUG
                print("claimDailyBonusChest CF failed: \(error)")
                #endif
            }
        }
    }

    /// Pre-validates item ownership, slot compatibility, and class restriction before optimistic equip.
    static func validateEquipEligibility(itemId: String, slot: EquipmentSlot, for char: Character) -> String? {
        guard char.ownedEquipmentIds.contains(itemId) else {
            return AppLanguageManager.shared.localized("You don't own this item.")
        }
        guard let item = EquipmentItem.findItem(by: itemId) else {
            return AppLanguageManager.shared.localized("Item not found.")
        }
        guard item.slot == slot else {
            return AppLanguageManager.shared.localized("Item does not fit this equipment slot.")
        }
        if let restricted = item.classRestriction, restricted != char.selectedClass {
            return AppLanguageManager.shared.localizedFormat(
                "This item is restricted to %@.",
                AppLanguageManager.shared.localized(restricted.rawValue)
            )
        }
        return nil
    }

    func equipItem(itemId: String, slot: EquipmentSlot, completion: ((Bool, String?) -> Void)? = nil) {
        guard var char = currentCharacter else {
            completion?(false, "No hero loaded.")
            return
        }
        if let validationError = Self.validateEquipEligibility(itemId: itemId, slot: slot, for: char) {
            self.lastActionError = validationError
            completion?(false, validationError)
            return
        }
        let previous = equippedSnapshot(from: char)
        applyEquippedId(itemId, slot: slot, on: &char)
        currentCharacter = char
        writeWidgetSnapshot(from: char)

        Task {
            do {
                _ = try await Functions.functions().httpsCallable("equipItem").call([
                    "itemId": itemId,
                    "slot": slot.rawValue
                ])
                await MainActor.run {
                    DailyQuestProgressStore.record(.equipItem)
                    TrackingManager.shared.track(.itemEquipped(itemId: itemId, unequip: false))
                    completion?(true, nil)
                }
            } catch {
                await MainActor.run {
                    if var rolled = self.currentCharacter {
                        restoreEquipped(previous, on: &rolled)
                        self.currentCharacter = rolled
                    }
                    let friendly = Self.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Couldn't equip. Try again.")
                    )
                    self.lastActionError = friendly
                    #if DEBUG
                    print("Error equipping item: \(error.localizedDescription)")
                    #endif
                    completion?(false, friendly)
                }
            }
        }
    }

    func unequipItem(slot: EquipmentSlot, completion: ((Bool, String?) -> Void)? = nil) {
        guard var char = currentCharacter else {
            completion?(false, "No hero loaded.")
            return
        }
        let previous = equippedSnapshot(from: char)
        applyEquippedId(nil, slot: slot, on: &char)
        currentCharacter = char
        writeWidgetSnapshot(from: char)

        Task {
            do {
                _ = try await Functions.functions().httpsCallable("equipItem").call([
                    "slot": slot.rawValue,
                    "unequip": true
                ])
                await MainActor.run {
                    TrackingManager.shared.track(.itemEquipped(itemId: slot.rawValue, unequip: true))
                    completion?(true, nil)
                }
            } catch {
                await MainActor.run {
                    if var rolled = self.currentCharacter {
                        restoreEquipped(previous, on: &rolled)
                        self.currentCharacter = rolled
                    }
                    let friendly = "Couldn't unequip. Try again."
                    self.lastActionError = friendly
                    #if DEBUG
                    print("Error unequipping item: \(error.localizedDescription)")
                    #endif
                    completion?(false, friendly)
                }
            }
        }
    }

    private struct EquippedSnapshot {
        var weapon: String?
        var armor: String?
        var ring: String?
        var amulet: String?
    }

    private func equippedSnapshot(from char: Character) -> EquippedSnapshot {
        EquippedSnapshot(
            weapon: char.equippedWeaponId,
            armor: char.equippedArmorId,
            ring: char.equippedRingId,
            amulet: char.equippedAmuletId
        )
    }

    private func restoreEquipped(_ snap: EquippedSnapshot, on char: inout Character) {
        char.equippedWeaponId = snap.weapon
        char.equippedArmorId = snap.armor
        char.equippedRingId = snap.ring
        char.equippedAmuletId = snap.amulet
    }

    private func applyEquippedId(_ itemId: String?, slot: EquipmentSlot, on char: inout Character) {
        switch slot {
        case .weapon: char.equippedWeaponId = itemId
        case .armor: char.equippedArmorId = itemId
        case .ring: char.equippedRingId = itemId
        case .amulet: char.equippedAmuletId = itemId
        }
    }

    func purchaseItem(itemId: String, completion: @escaping (Bool, String?) -> Void) {
        Task {
            do {
                let functions = Functions.functions()
                let result = try await functions.httpsCallable("purchaseItem").call(["itemId": itemId])
                let data = result.data as? [String: Any]
                let already = data?["alreadyOwned"] as? Bool ?? false
                await MainActor.run {
                    if !already {
                        let cost = EquipmentItem.findItem(by: itemId)?.cost ?? 0
                        TrackingManager.shared.track(.itemPurchased(itemId: itemId, cost: cost))
                    }
                    completion(true, already ? "Already owned" : "Purchase complete!")
                }
            } catch {
                let msg = Self.userFacingCallableError(error, fallback: "Purchase failed. Try again.")
                await MainActor.run {
                    self.lastActionError = msg
                    completion(false, msg)
                }
            }
        }
    }

    static func isMissingCallable(_ error: Error) -> Bool {
        let ns = error as NSError
        guard ns.domain == FunctionsErrorDomain,
              let code = FunctionsErrorCode(rawValue: ns.code) else { return false }
        return code == .notFound || code == .unimplemented
    }

    /// Returns true when Cloud Functions rejected a progression call solely due to reaching a daily limit.
    static func isDailyCapError(_ error: Error) -> Bool {
        let ns = error as NSError
        let desc = ns.localizedDescription.lowercased()
        guard ns.domain == FunctionsErrorDomain else { return false }
        let code = FunctionsErrorCode(rawValue: ns.code)
        if code == .resourceExhausted && (desc.contains("daily") || desc.contains("limit") || desc.contains("cap")) {
            return true
        }
        return desc.contains("daily_cap") || desc.contains("daily story")
    }

    /// Maps Cloud Functions / App Check failures to a clear user-facing string without swallowing server reasons.
    static func userFacingCallableError(_ error: Error, fallback: String) -> String {
        let ns = error as NSError
        let rawMessage = ns.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let desc = rawMessage.lowercased()

        if desc.contains("app check") || desc.contains("appcheck") || desc.contains("401") {
            #if DEBUG
            return "App Check blocked this action. Register the Simulator debug token in Firebase Console."
            #else
            return AppLanguageManager.localizedString("Secure connection failed. Try again.")
            #endif
        }

        if ns.domain == FunctionsErrorDomain {
            let code = FunctionsErrorCode(rawValue: ns.code)
            if code == .unauthenticated {
                #if DEBUG
                return "App Check blocked this action. Register the Simulator debug token in Firebase Console."
                #else
                return AppLanguageManager.localizedString("Secure connection failed. Try again.")
                #endif
            }
            if desc.contains("gold") {
                return AppLanguageManager.localizedString("Not enough gold!")
            }
            let preservesServerMessage = (
                code == .failedPrecondition
                || code == .resourceExhausted
                || code == .alreadyExists
                || code == .permissionDenied
                || code == .invalidArgument
            )
            if preservesServerMessage,
               !rawMessage.isEmpty,
               rawMessage.uppercased() != "INTERNAL",
               !desc.hasPrefix("the operation couldn"),
               desc != "permission denied" {
                return AppLanguageManager.localizedString(rawMessage)
            }
        }

        if desc.contains("gold") {
            return AppLanguageManager.localizedString("Not enough gold!")
        }
        return AppLanguageManager.localizedString(fallback)
    }

    /// FitRPG UGC report via `submitFitRPGReport` CF (isolated `fitrpg_reports`, supports players & clans, idempotent).
    func submitUserReport(
        targetUid: String,
        reason: String,
        targetType: String = "player",
        completion: @escaping (Bool, String?) -> Void
    ) {
        guard let reporterUid = Auth.auth().currentUser?.uid else {
            completion(false, AppLanguageManager.shared.localized("Sign in to submit a report."))
            return
        }
        if targetType == "player", reporterUid == targetUid {
            completion(false, AppLanguageManager.shared.localized("You cannot report yourself."))
            return
        }
        let cleanReason = String(reason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !cleanReason.isEmpty else {
            completion(false, AppLanguageManager.shared.localized("Please enter a reason."))
            return
        }

        Task {
            do {
                let res = try await Functions.functions().httpsCallable("submitFitRPGReport").call([
                    "targetType": targetType,
                    "targetId": targetUid,
                    "reason": cleanReason
                ])
                let already = (res.data as? [String: Any])?["alreadyReported"] as? Bool ?? false
                await MainActor.run {
                    TrackingManager.shared.track(.ugcReported(targetType: targetType))
                    if already {
                        completion(true, AppLanguageManager.shared.localized("You already reported this."))
                    } else {
                        completion(true, AppLanguageManager.shared.localized("Report submitted. Thank you."))
                    }
                }
            } catch {
                let msg = Self.userFacingCallableError(error, fallback: AppLanguageManager.shared.localized("Could not submit report."))
                await MainActor.run {
                    completion(false, msg)
                }
            }
        }
    }
    
    // MARK: - UI bridges for the tavern client

    /// Profiles behind the world-boss damage list. Uses getPublicProfiles CF so anonymous users see names too.
    private func resolveWorldBossAttackers(_ attackers: [String: Int]) {
        let topIds = attackers.sorted { $0.value > $1.value }.prefix(15).map(\.key)
        let known = leaderboards["global"] ?? []
        let missingIds = topIds.filter { uid in
            !known.contains(where: { $0.id == uid }) && worldBossAttackers[uid] == nil
        }
        guard !missingIds.isEmpty else { return }
        Task { [weak self] in
            guard let self else { return }
            let fetched = await self.fetchCharacters(byUids: missingIds)
            await MainActor.run {
                for char in fetched {
                    self.worldBossAttackers[char.id] = char
                }
            }
        }
    }

    /// Skill-tree tap. The stat point is server-authoritative; the node id is shown locally.
    func unlockConstellationNode(id: String, stat: String, completion: ((Bool, String?) -> Void)? = nil) {
        guard var char = currentCharacter, char.statPoints > 0 else {
            completion?(false, "No skill points available.")
            return
        }
        var unlocked = char.unwrappedConstellations
        guard !unlocked.contains(id) else {
            completion?(false, "Already unlocked.")
            return
        }
        unlocked.append(id)
        char.unlockedConstellationIds = unlocked
        currentCharacter = char
        allocateStatPoint(stat: stat, nodeId: id) { [weak self] ok, message in
            guard let self else {
                completion?(ok, message)
                return
            }
            if !ok, var rolled = self.currentCharacter {
                rolled.unlockedConstellationIds = rolled.unwrappedConstellations.filter { $0 != id }
                self.currentCharacter = rolled
            }
            completion?(ok, message)
        }
    }

    /// One guild-boss cycle. The server checks clan reps and pays inside the PvE cap.
    func claimClanBossCycleReward(completion: @escaping (Bool) -> Void = { _ in }) {
        guard currentCharacter != nil else {
            completion(false)
            return
        }
        Task {
            do {
                let result = try await Functions.functions().httpsCallable("claimClanBossCycleReward").call([:])
                let data = result.data as? [String: Any]
                let gold = Self.intValue(data?["gold"])
                let claimed = Self.intValue(data?["claimedCycles"])
                await MainActor.run {
                    // Firestore listener delivers authoritative XP/Gold — only update claimedCycles locally so we never double-add.
                    if var char = self.currentCharacter, claimed > 0 {
                        char.claimedClanBossCycles = claimed
                        if let clanId = char.clanId, !clanId.isEmpty {
                            var budget = char.fitrpgRewardBudget ?? FitRPGRewardBudget()
                            var perClan = budget.clanBossClaimedByClan ?? [:]
                            perClan[clanId] = claimed
                            budget.clanBossClaimedByClan = perClan
                            char.fitrpgRewardBudget = budget
                        }
                        self.currentCharacter = char
                    }
                    if gold > 0 {
                        DailyQuestProgressStore.record(.goldEarned, amount: gold)
                    }
                    completion(true)
                }
            } catch {
                await MainActor.run {
                    self.lastActionError = Self.userFacingCallableError(error, fallback: "Couldn't claim the boss chest.")
                    completion(false)
                }
            }
        }
    }

    private static func intValue(_ raw: Any?) -> Int {
        if let value = raw as? Int { return value }
        if let value = raw as? Double { return Int(value) }
        if let value = raw as? NSNumber { return value.intValue }
        return 0
    }

    /// Defers server-side `auth.deleteUser` whenever Sign in with Apple revocation must run first
    /// while `Auth.auth().currentUser` is still live (FoodTracker pattern).
    static func shouldDeferServerAuthDelete(appleAuthCode: String?) -> Bool {
        guard let code = appleAuthCode?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !code.isEmpty
    }

    /// Orchestrates FitRPG account deletion in strict safety order (FoodTracker pattern):
    /// 1. Run server cleanup first (with `deferAuthDelete` when Apple revocation is needed).
    /// 2. Only when `authDeleteSafe == true`, revoke Apple token (best effort), delete/sign out Auth, and THEN clear local session (so if Auth.delete throws, the error surfaces cleanly before onboarding dismisses the profile screen).
    /// 3. When `authDeleteSafe == false` (shared ecosystem account: FoodTracker / WorkoutTracker / Yoga), NEVER revoke Apple token or delete Firebase Auth — only sign out locally.
    static func runAccountDeletionPipeline(
        appleAuthCode: String?,
        cleanup: (_ deferAuthDelete: Bool) async throws -> (authDeleteSafe: Bool, authDeletedOnServer: Bool),
        revokeAppleToken: (_ appleAuthCode: String?) async -> String?,
        clearLocalSession: (_ revocationWarning: String?) async -> Void,
        deleteOrSignOutAuth: (_ authDeletedOnServer: Bool) async throws -> Void,
        signOutSharedAccount: () async throws -> Void
    ) async throws -> String? {
        let deferAuthDelete = shouldDeferServerAuthDelete(appleAuthCode: appleAuthCode)
        let cleanupResult = try await cleanup(deferAuthDelete)
        if cleanupResult.authDeleteSafe {
            let revocationWarning = await revokeAppleToken(appleAuthCode)
            try await deleteOrSignOutAuth(cleanupResult.authDeletedOnServer)
            await clearLocalSession(revocationWarning)
            return revocationWarning
        } else {
            try await signOutSharedAccount()
            return nil
        }
    }

    /// Reauthenticate, run scoped FitRPG cleanup, then (if non-shared) revoke Apple token while Auth is still live and delete Auth.
    /// Returns an optional non-fatal warning (e.g., if Apple revocation endpoint was unreachable) so deletion still finishes cleanly.
    func deleteAccountAndData() async throws -> String? {
        let leaseID = await MainActor.run { AuthManager.shared.beginInteractiveSignInLease() }
        defer {
            Task { @MainActor in
                AuthManager.shared.endInteractiveSignInLease(leaseID)
                AuthManager.shared.ensureAnonymousSessionIfNeeded()
            }
        }

        let appleAuthCode = try await SocialAuthService.shared.reauthenticateForDeletion()
        let uid = await MainActor.run { self.currentCharacter?.id ?? Auth.auth().currentUser?.uid ?? "" }
        return try await Self.runAccountDeletionPipeline(
            appleAuthCode: appleAuthCode,
            cleanup: { deferAuthDelete in
                let result = try await self.deleteFitRPGAccountData(uid: uid, deferAuthDelete: deferAuthDelete)
                await MainActor.run {
                    TrackingManager.shared.track(.accountDeleted(sharedAccount: !result.authDeleteSafe))
                }
                return result
            },
            revokeAppleToken: { code in
                await SocialAuthService.shared.revokeAppleTokenBestEffort(code)
            },
            clearLocalSession: { revocationWarning in
                await MainActor.run {
                    UserDefaults.standard.set(true, forKey: Self.pendingLocalDataWipeKey)
                    SocialAuthService.shared.clearLocalProvidersForAccountChange(for: uid)
                    self.resetSessionForSignOut(clearDeviceCaches: true)
                    UserDefaults.standard.removeObject(forKey: Self.pendingLocalDataWipeKey)
                    if let revocationWarning, !revocationWarning.isEmpty {
                        AuthManager.shared.pendingAccountNotice = revocationWarning
                    }
                }
            },
            deleteOrSignOutAuth: { authDeletedOnServer in
                if authDeletedOnServer {
                    // Server already deleted Firebase Auth atomically; clear local Auth session cache.
                    try? Auth.auth().signOut()
                } else {
                    do {
                        try await AuthManager.shared.deleteCurrentUser()
                    } catch {
                        // Retry once on transient network hiccup before surfacing error (App Store 5.1.1(v)).
                        try? await Task.sleep(for: .milliseconds(500))
                        try await AuthManager.shared.deleteCurrentUser()
                    }
                    try? Auth.auth().signOut()
                }
                await MainActor.run {
                    AuthManager.shared.refreshCurrentUserState()
                }
            },
            signOutSharedAccount: {
                // Shared ecosystem account (FoodTracker / WorkoutTracker / etc.):
                // NEVER revoke Apple token or delete shared `users/{uid}.fcmToken` so sibling app logins & notifications stay intact.
                try await SocialAuthService.shared.signOut(clearRemoteFCMToken: false, clearDeviceCaches: true)
            }
        )
    }

    private static let pendingLocalDataWipeKey = "pendingLocalDataWipeAfterAccountDeletion_v1"

    /// Completes any local cache/session wipe that was interrupted by force-quit mid-deletion (FoodTracker pattern).
    @MainActor
    func completePendingAccountDeletionWipeIfNeeded() {
        guard UserDefaults.standard.bool(forKey: Self.pendingLocalDataWipeKey) else { return }
        let uid = Auth.auth().currentUser?.uid
        SocialAuthService.shared.clearLocalProvidersForAccountChange(for: uid)
        resetSessionForSignOut(clearDeviceCaches: true)
        UserDefaults.standard.removeObject(forKey: Self.pendingLocalDataWipeKey)
    }

    /// Removes this device's FCM token from the current user document before signing out so push notifications never leak to the next user.
    func clearFCMTokenForSignOut() async {
        pendingFCMToken = nil
        guard let uid = currentCharacter?.id ?? Auth.auth().currentUser?.uid, !uid.isEmpty else { return }
        _ = try? await Firestore.firestore().collection("users").document(uid).updateData([
            "fcmToken": FieldValue.delete()
        ])
    }

    /// Cleans up all Firestore listeners, timers, in-memory state, notifications, Live Activities, and widget cache on sign-out / delete / switch.
    @MainActor
    func resetSessionForSignOut(preserveLoadingState: Bool = false, clearDeviceCaches: Bool = false) {
        let prevUid = currentCharacter?.id ?? Auth.auth().currentUser?.uid
        characterListener?.remove()
        characterListener = nil
        clanListener?.remove()
        clanListener = nil
        worldBossListener?.remove()
        worldBossListener = nil
        currentListenedClanId = nil
        pendingFCMToken = nil

        energyRegenTimer?.invalidate()
        energyRegenTimer = nil
        isRegenInFlight = false
        pendingWidgetReloadTask?.cancel()
        pendingWidgetReloadTask = nil
        lastWidgetSignature = ""
        lastWidgetReloadAt = .distantPast

        currentCharacter = nil
        activeBattle = nil
        userClan = nil
        activeWorldBoss = nil
        worldBossStatus = .loading
        worldBossAttackers = [:]
        leaderboards["friends"] = []
        leaderboardLoadingTypes = []
        leaderboardErrors = [:]
        lastActionError = nil
        pendingEnergyChargeIds.removeAll()
        lastPvPSettlement = nil
        lastClanWarSettlement = nil
        lastWorldBossDamage = nil
        recentLevelUpEvent = nil
        characterLoadError = nil
        isLoadingCharacter = preserveLoadingState

        BattleEngine.shared.endBattle()
        NotificationManager.shared.stopListening()
        NotificationManager.shared.clearAllLocalNotificationsAndBadge()
        Task { await LiveActivityManager.shared.endLiveActivity() }
        MultiplayerService.shared.stopAllListenersForSignOut()
        DailyQuestProgressStore.resetForAccountSwitch()
        CameraTrackingVM.resetFreeTrainingForAccountSwitch()
        SharedWidgetStore.clear()
        UserDefaults.standard.removeObject(forKey: "saved_character")
        UserDefaults.standard.removeObject(forKey: "fitrpg_processed_hk_workouts_v1")
        if let prevUid, !prevUid.isEmpty {
            UserDefaults.standard.removeObject(forKey: HealthKitService.processedWorkoutsStorageKey(for: prevUid))
            UserDefaults.standard.removeObject(forKey: "lastEnergyRegenAt_\(prevUid)")
        }
        if clearDeviceCaches {
            let defaults = UserDefaults.standard
            defaults.removeObject(forKey: "preferred_starter_class")
            defaults.removeObject(forKey: "hasCompletedOnboarding")
            defaults.removeObject(forKey: "training_rep_goal")
            defaults.removeObject(forKey: "fitrpg_completed_milestones_count")
            defaults.removeObject(forKey: "fitrpg_last_review_prompt_version")
        }
    }

    // MARK: - FCM Token
    private var latestDeviceFCMToken: String? = nil

    func updateFCMToken(_ token: String) {
        guard !token.isEmpty else { return }
        latestDeviceFCMToken = token
        guard var char = currentCharacter else {
            pendingFCMToken = token
            return
        }
        char.fcmToken = token
        currentCharacter = char
        // Persist to Firestore without triggering full character sync overhead
        Firestore.firestore().collection("users").document(char.id).setData(["fcmToken": token], merge: true)
    }

    // MARK: - Account deletion (FitRPG data only — preserves shared users/{uid} fields for other apps)

    /// Removes FitRPG game data via CF (scoped). Does not wipe sibling-app fields or Auth when shared.
    /// Pass `deferAuthDelete = true` when Apple token revocation must run before `Auth.delete()`.
    /// Returns whether this uid has no sibling-app data and whether Auth was already deleted on server.
    func deleteFitRPGAccountData(
        uid: String,
        deferAuthDelete: Bool = false
    ) async throws -> (authDeleteSafe: Bool, authDeletedOnServer: Bool) {
        let result = try await Functions.functions().httpsCallable("cleanupFitRPGAccount").call([
            "deferAuthDelete": deferAuthDelete
        ])
        let dict = result.data as? [String: Any]
        let authDeleteSafe = dict?["authDeleteSafe"] as? Bool ?? false
        let authDeletedOnServer = dict?["authDeletedOnServer"] as? Bool ?? false
        _ = uid
        return (authDeleteSafe, authDeletedOnServer)
    }
}
