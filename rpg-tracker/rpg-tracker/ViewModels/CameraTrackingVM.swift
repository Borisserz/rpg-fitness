import Foundation
import Combine
import SwiftUI
import Vision

@MainActor
class CameraTrackingVM: ObservableObject {
    @Published var repCount: Int = 0
    @Published var isPersonDetected: Bool = false
    @Published var isCorrectForm: Bool = true
    @Published var feedbackMessage: String = "Place your device 2 meters away"
    let isDungeonMode: Bool
    
    @Published var rawJoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
    /// 0…1 movement depth for the tactical reticle. Driven by the pose engine.
    @Published var repAmplitude: Double = 0
    
    // Boss HP & Combat Metrics
    @Published var bossMaxHP: Int = 0
    @Published var bossCurrentHP: Int = 0
    @Published var damagePerRep: Int = 0
    @Published var hpBarShake: Bool = false
    @Published var hpBarBurn: Bool = false
    @Published var activeCombo: Double = 1.0
    @Published var comboCount: Int = 0
    @Published var floatingComboBadge: String? = nil
    
    let selectedClass: CharacterClass
    let targetReps: Int?
    var onComplete: ((Int) -> Void)?
    
    let engine = AITrackerEngine()
    let cameraManager = CameraManager()
    
    private let firebaseService = FirebaseService.shared
    private var cancellables = Set<AnyCancellable>()
    private var lastRepTimestamp: Date? = nil
    private var hasTriggeredCompletion = false
    
    private var bossName: String?
    private var bossImage: String?
    private var endDate: Date = Date()
    nonisolated(unsafe) private var ownedLiveActivityId: String?

    private static let freeTrainingRepsKey = "freeTrainingRepsCount"
    private static let freeTrainingDateKey = "freeTrainingDate"
    private static let freeTrainingDailyCap = 50
    static let freeTrainingDailyCapPublic = 50

    static func freeTrainingRepsUsedToday() -> Int {
        let defaults = UserDefaults.standard
        let today = Calendar.current.startOfDay(for: Date())
        let storedDay = defaults.object(forKey: freeTrainingDateKey) as? Date ?? .distantPast
        if !Calendar.current.isDate(storedDay, inSameDayAs: today) {
            return 0
        }
        return defaults.integer(forKey: freeTrainingRepsKey)
    }
    
    init(selectedClass: CharacterClass, targetReps: Int? = nil, bossMaxHP: Int? = nil, damagePerRep: Int? = nil, bossName: String? = nil, bossImage: String? = nil, isDungeonMode: Bool = false, onComplete: ((Int) -> Void)? = nil) {
        self.selectedClass = selectedClass
        self.onComplete = onComplete
        self.isDungeonMode = isDungeonMode
        self.bossName = bossName
        self.bossImage = bossImage
        
        let maxHP = bossMaxHP ?? 0
        let dmg = damagePerRep ?? 0
        self.bossMaxHP = maxHP
        self.bossCurrentHP = maxHP
        self.damagePerRep = dmg
        
        if maxHP > 0 && dmg > 0 {
            self.targetReps = Int(ceil(Double(maxHP) / Double(dmg)))
        } else {
            self.targetReps = targetReps
        }
        
        let duration = BattleEngine.shared.activeBattle?.secondsRemaining ?? 60
        self.endDate = Date().addingTimeInterval(TimeInterval(duration))
        
        engine.setExercise(selectedClass)
        
        setupBindings()
        if maxHP > 0 || BattleEngine.shared.activeBattle != nil {
            startLiveActivity()
        }
    }
    
    private func setupBindings() {
        engine.$repsCount
            .receive(on: DispatchQueue.main)
            .sink { [weak self] newCount in
                guard let self = self else { return }
                if newCount > self.repCount {
                    self.repCount = newCount
                    self.onRepetitionPerformed()
                }
            }
            .store(in: &cancellables)
            
        engine.$isPersonDetected
            .receive(on: DispatchQueue.main)
            .assign(to: &$isPersonDetected)
            
        engine.$isCorrectForm
            .receive(on: DispatchQueue.main)
            .assign(to: &$isCorrectForm)
            
        engine.$feedbackMessage
            .receive(on: DispatchQueue.main)
            .assign(to: &$feedbackMessage)

        engine.$movementAmplitude
            .receive(on: DispatchQueue.main)
            .assign(to: &$repAmplitude)
            
        cameraManager.$joints
            .receive(on: DispatchQueue.main)
            .sink { [weak self] joints in
                guard let self = self else { return }
                self.rawJoints = joints
                self.engine.processFrame(
                    joints: joints,
                    aspectRatio: Double(self.cameraManager.videoAspectRatio)
                )
            }
            .store(in: &cancellables)
            
    }
    
    private func onRepetitionPerformed() {
        // Compute speed cadence for combo multipliers
        let now = Date()
        if let last = lastRepTimestamp {
            let diff = now.timeIntervalSince(last)
            if diff < 2.2 {
                comboCount += 1
                let multiplier = 1.0 + Double(min(10, comboCount)) * 0.1 // Max 2.0x multiplier
                activeCombo = multiplier
                hpBarBurn = true
                
                // Trigger shake on combo hits
                if comboCount % 2 == 0 {
                    hpBarShake = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                        guard let self = self else { return }
                        // Keep shaking only if boss is low HP (guard bossMaxHP > 0 against NaN)
                        if self.bossMaxHP == 0 || Double(self.bossCurrentHP) / Double(self.bossMaxHP) > 0.25 {
                            self.hpBarShake = false
                        }
                    }
                }
                
                floatingComboBadge = String(format: "COMBO x%.1f!", activeCombo)
                
                // Auto-clear floating badge
                let currentCombo = multiplier
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                    if self?.activeCombo == currentCombo {
                        self?.floatingComboBadge = nil
                    }
                }
            } else {
                comboCount = 0
                activeCombo = 1.0
                if bossMaxHP == 0 || Double(bossCurrentHP) / Double(bossMaxHP) > 0.25 {
                    hpBarBurn = false
                    hpBarShake = false
                }
            }
        } else {
            // First rep starts combo chain
            comboCount = 1
            activeCombo = 1.0
        }
        lastRepTimestamp = now
        
        // Apply damage if combat details are configured
        if bossMaxHP > 0 {
            let actualDmg = Int(Double(damagePerRep) * activeCombo)
            bossCurrentHP = max(0, bossCurrentHP - actualDmg)
            
            // Check if boss HP falls below threshold (25% left)
            if Double(bossCurrentHP) / Double(bossMaxHP) <= 0.25 {
                hpBarBurn = true
                hpBarShake = true
            }
        }
        
        // Record reps to character profile — skip PvP logic in dungeon mode
        if !isDungeonMode {
            if BattleEngine.shared.activeBattle != nil || MultiplayerService.shared.activeBattle != nil {
                let isCritical = activeCombo >= 1.5
                BattleEngine.shared.registerPlayerRepetition(isCorrectForm: self.isCorrectForm, isCritical: isCritical)
                MultiplayerService.shared.registerRepetition(isCorrectForm: self.isCorrectForm, isCritical: isCritical)
            }
            // Free-train: quests + daily cap advanced once on FINISH via awardWorkoutRewards.
        }
        
        // Check complete conditions
        if !hasTriggeredCompletion {
            if bossMaxHP > 0 {
                if bossCurrentHP <= 0 {
                    hasTriggeredCompletion = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                        guard let self = self else { return }
                        self.onComplete?(self.repCount)
                    }
                }
            } else if let target = targetReps, repCount >= target {
                hasTriggeredCompletion = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                    guard let self = self else { return }
                    self.onComplete?(self.repCount)
                }
            }
        }
        
        updateLiveActivity()
    }
    
    private func canAwardFreeTrainingReward() -> Bool {
        let defaults = UserDefaults.standard
        let today = Calendar.current.startOfDay(for: Date())
        let storedDay = defaults.object(forKey: Self.freeTrainingDateKey) as? Date ?? .distantPast
        if !Calendar.current.isDate(storedDay, inSameDayAs: today) {
            defaults.set(today, forKey: Self.freeTrainingDateKey)
            defaults.set(0, forKey: Self.freeTrainingRepsKey)
        }
        return defaults.integer(forKey: Self.freeTrainingRepsKey) < Self.freeTrainingDailyCap
    }

    /// Advance daily free-train counter once at FINISH (not mid-session).
    static func recordFreeTrainingRepsAwarded(_ count: Int) {
        guard count > 0 else { return }
        let defaults = UserDefaults.standard
        let today = Calendar.current.startOfDay(for: Date())
        let storedDay = defaults.object(forKey: freeTrainingDateKey) as? Date ?? .distantPast
        if !Calendar.current.isDate(storedDay, inSameDayAs: today) {
            defaults.set(today, forKey: freeTrainingDateKey)
            defaults.set(0, forKey: freeTrainingRepsKey)
        }
        let used = defaults.integer(forKey: freeTrainingRepsKey)
        defaults.set(min(freeTrainingDailyCap, used + count), forKey: freeTrainingRepsKey)
    }

    private func recordFreeTrainingRep() {
        Self.recordFreeTrainingRepsAwarded(1)
    }

    func syncLiveActivityBoss(name: String, image: String?, currentHP: Int, maxHP: Int) {
        let bossChanged = (bossName != name)
        bossName = name
        bossImage = image
        bossMaxHP = maxHP
        bossCurrentHP = currentHP
        if bossChanged || ownedLiveActivityId == nil {
            endDate = Date().addingTimeInterval(180)
            startLiveActivity()
        } else {
            updateLiveActivity()
        }
    }

    private func startLiveActivity() {
        let bName = bossName ?? BattleEngine.shared.activeBoss?.name
        let bImg = bossImage ?? BattleEngine.shared.activeBoss?.avatarName
        let exercise = selectedClass.primaryExercise
        
        ownedLiveActivityId = LiveActivityManager.shared.startLiveActivity(
            bossName: bName,
            bossImage: bImg,
            exerciseName: exercise,
            initialReps: repCount,
            bossCurrentHP: bossCurrentHP,
            bossMaxHP: bossMaxHP,
            endDate: endDate
        )
    }
    
    private func updateLiveActivity() {
        LiveActivityManager.shared.updateLiveActivity(
            repCount: repCount,
            bossCurrentHP: bossCurrentHP,
            bossMaxHP: bossMaxHP,
            endDate: endDate
        )
    }
    
    nonisolated deinit {
        let activityId = ownedLiveActivityId
        guard activityId != nil else { return }
        Task { @MainActor in
            await LiveActivityManager.shared.endLiveActivity(activityId: activityId)
        }
    }
}
