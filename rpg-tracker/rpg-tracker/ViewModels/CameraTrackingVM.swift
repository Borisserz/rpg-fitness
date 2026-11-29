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
    @Published var repAmplitude: Double = 0.0
    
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
    private var badgeResetTask: Task<Void, Never>? = nil
    private var hasTriggeredCompletion = false
    
    private var bossName: String?
    private var bossImage: String?
    private var endDate: Date = Date()
    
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
        startLiveActivity()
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
                self.engine.processFrame(joints: joints)
            }
            .store(in: &cancellables)
            
    }
    
    private func onRepetitionPerformed() {
        // Compute speed cadence for combo multipliers
        let now = Date()
        let hpRatio = bossMaxHP > 0 ? Double(bossCurrentHP) / Double(bossMaxHP) : 1.0

        if let last = lastRepTimestamp {
            let diff = now.timeIntervalSince(last)
            if diff < 2.2 {
                comboCount += 1
                let multiplier = 1.0 + Double(min(10, comboCount)) * 0.1 // Max 2.0x multiplier
                activeCombo = multiplier
                hpBarBurn = true
                
                if comboCount % 2 == 0 {
                    hpBarShake.toggle()
                }
                
                floatingComboBadge = String(format: "COMBO x%.1f!", activeCombo)
                
                badgeResetTask?.cancel()
                badgeResetTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(1.2))
                    guard !Task.isCancelled else { return }
                    self?.floatingComboBadge = nil
                }
            } else {
                comboCount = 0
                activeCombo = 1.0
                if hpRatio > 0.25 {
                    hpBarBurn = false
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
            let clanMult = firebaseService.userClan?.damageMultiplier ?? 1.0
            let actualDmg = Int(Double(damagePerRep) * activeCombo * clanMult)
            bossCurrentHP = max(0, bossCurrentHP - max(1, actualDmg))
            
            if Double(bossCurrentHP) / Double(max(1, bossMaxHP)) <= 0.25 {
                hpBarBurn = true
            }
        }
        
        // Record daily quest reps across ALL workout & combat modes
        DailyQuestStore.shared.recordReps(for: selectedClass, count: 1)

        // Record reps cleanly: combat modes register damage, free training accumulates session reps (awarded once via awardWorkoutRewards)
        if !isDungeonMode {
            let isCritical = activeCombo >= 1.5
            if MultiplayerService.shared.activeBattle != nil {
                MultiplayerService.shared.registerRepetition(isCorrectForm: self.isCorrectForm, isCritical: isCritical)
                firebaseService.recordClassRepOnly(for: selectedClass, count: 1)
            } else if BattleEngine.shared.activeBattle != nil {
                BattleEngine.shared.registerPlayerRepetition(isCorrectForm: self.isCorrectForm, isCritical: isCritical)
                firebaseService.recordClassRepOnly(for: selectedClass, count: 1)
            } else {
                firebaseService.recordClassRepOnly(for: selectedClass, count: 1)
            }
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
    
    private func startLiveActivity() {
        let bName = bossName ?? BattleEngine.shared.activeBoss?.name
        let bImg = bossImage ?? BattleEngine.shared.activeBoss?.avatarName
        let exercise = selectedClass.primaryExercise
        
        LiveActivityManager.shared.startLiveActivity(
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
    
    deinit {
        Task { @MainActor in
            await LiveActivityManager.shared.endLiveActivity()
        }
    }
}
