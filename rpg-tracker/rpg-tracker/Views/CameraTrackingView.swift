import SwiftUI

struct CameraTrackingView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @ObservedObject private var multiplayerService = MultiplayerService.shared
    @StateObject private var viewModel: CameraTrackingVM
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isWorkoutStarted: Bool
    @State private var isSubmittingWorkout: Bool = false
    @State private var workoutCompletionRewards: (xp: Int, gold: Int, energy: Int)? = nil
    @State private var workoutSaveError: String? = nil
    @State private var sharePayload: RPGShareCardPayload? = nil

    @StateObject private var vfxFeed = ORFXStrikeFeed()
    @State private var hitShakeTrigger: Int = 0
    @State private var activeDebuff: CharacterClass? = nil
    @State private var debuffTask: Task<Void, Never>? = nil
    @State private var hitOverlayTask: Task<Void, Never>? = nil
    @State private var showHitOverlay: Bool = false
    @State private var showExitConfirm: Bool = false

    let bossName: String?
    let bossImage: String?

    init(
        selectedClass: CharacterClass,
        targetReps: Int? = nil,
        bossMaxHP: Int? = nil,
        damagePerRep: Int? = nil,
        bossName: String? = nil,
        bossImage: String? = nil,
        onComplete: ((Int) -> Void)? = nil
    ) {
        self.bossName = bossName
        self.bossImage = bossImage
        let hasMultiplayerBattle = MultiplayerService.shared.activeBattle != nil
        let hasBoss = (bossMaxHP ?? 0) > 0
        self._isWorkoutStarted = State(initialValue: hasMultiplayerBattle || hasBoss)

        _viewModel = StateObject(wrappedValue: CameraTrackingVM(
            selectedClass: selectedClass,
            targetReps: targetReps,
            bossMaxHP: bossMaxHP,
            damagePerRep: damagePerRep,
            bossName: bossName,
            bossImage: bossImage,
            onComplete: onComplete
        ))
    }

    private var isInCombatSession: Bool {
        (viewModel.bossMaxHP > 0) || (multiplayerService.activeBattle != nil)
    }

    private var remainingFreeTrainingRewardReps: Int {
        let localRemaining = max(0, CameraTrackingVM.freeTrainingDailyCapPublic - CameraTrackingVM.freeTrainingRepsUsedToday())
        let serverRemaining = firebaseService.currentCharacter?.remainingFreeTrainingRepsToday()
            ?? CameraTrackingVM.freeTrainingDailyCapPublic
        return min(localRemaining, serverRemaining)
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .trainingRuins, isAnimated: !isWorkoutStarted)
                .ignoresSafeArea()

            if !isWorkoutStarted {
                preWorkoutCampView
            } else {
                ZStack {
                    GeometryReader { geo in
                        if isInCombatSession {
                            combatLayout(geo: geo)
                        } else {
                            freeWorkoutLayout(geo: geo)
                        }
                    }

                    if isInCombatSession {
                        ORFXCombatOverlay(strikes: vfxFeed.strikes)
                    }
                }
            }

            if let rewards = workoutCompletionRewards {
                completionRewardsOverlay(rewards: rewards)
            } else if let saveErr = workoutSaveError {
                workoutSaveFailedOverlay(message: saveErr)
                    .zIndex(1000)
            }
        }
        .hideNavigationBar()
        .onAppear {
            vfxFeed.warmUp(for: viewModel.selectedClass)
            if multiplayerService.activeBattle != nil || viewModel.bossMaxHP > 0 {
                isWorkoutStarted = true
            }
            if isWorkoutStarted {
                UIApplication.shared.isIdleTimerDisabled = true
                viewModel.cameraManager.checkPermission()
            }
        }
        .onChange(of: isWorkoutStarted) { _, started in
            UIApplication.shared.isIdleTimerDisabled = started
            if started {
                viewModel.cameraManager.checkPermission()
            } else {
                viewModel.cameraManager.stopSession()
                viewModel.endWorkoutLiveActivity()
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            debuffTask?.cancel()
            hitOverlayTask?.cancel()
            viewModel.stopCompletion()
            viewModel.cameraManager.stopSession()
            ORFXAssetStore.shared.clearTransientCaches()
        }
        .onChange(of: viewModel.repCount) { oldVal, newVal in
            guard newVal > oldVal else { return }
            HapticManager.light()
            hitShakeTrigger += 1
            withAnimation(reduceMotion ? nil : .spring(response: 0.15, dampingFraction: 0.5)) {
                showHitOverlay = true
            }
            hitOverlayTask?.cancel()
            hitOverlayTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                    showHitOverlay = false
                }
            }

            debuffTask?.cancel()
            activeDebuff = viewModel.selectedClass
            debuffTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                activeDebuff = nil
            }

            let isCrit = (newVal % 5) == 0 || viewModel.activeCombo >= 1.5
            if isCrit {
                FitRPGAudioEngine.shared.play(.combatCritLayer, volumeMultiplier: 0.75)
            }
            if isInCombatSession {
                vfxFeed.firePlayerAttack(
                    characterClass: viewModel.selectedClass,
                    isCritical: isCrit,
                    seed: newVal
                )
            } else {
                // Free Training has no ORFXCombatOverlay mounted — play lightweight audio cue directly.
                ORFXAssetStore.shared.playAudio(
                    for: ORFXEffectCode.forClass(viewModel.selectedClass, isCritical: isCrit, variation: newVal),
                    volumeMultiplier: isCrit ? 0.85 : 0.65
                )
                if newVal > 0 && (newVal % 10) == 0 {
                    FitRPGAudioEngine.shared.play(.combatComboUp, volumeMultiplier: 0.85)
                }
                // Auto-complete Free Training when the user reaches their chosen TrainingSelection targetReps goal.
                if let target = viewModel.targetReps, target > 0, newVal >= target,
                   workoutCompletionRewards == nil, !isSubmittingWorkout {
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        guard workoutCompletionRewards == nil, !isSubmittingWorkout else { return }
                        finishFreeWorkout()
                    }
                }
            }
        }
        .sheet(item: $sharePayload) { payload in
            RPGShareReceiptSheet(payload: payload)
        }
        .confirmationDialog("End Training Session?", isPresented: $showExitConfirm, titleVisibility: .visible) {
            if !isInCombatSession && viewModel.repCount > 0 {
                Button("Save Rewards & Finish") {
                    finishFreeWorkout()
                }
            }
            Button(isInCombatSession ? "Retreat from Battle" : "Discard Session", role: .destructive) {
                viewModel.cameraManager.stopSession()
                dismiss()
            }
            Button("Keep Training", role: .cancel) {}
        } message: {
            Text(
                !isInCombatSession && viewModel.repCount > 0
                ? "You completed \(viewModel.repCount) reps. Save XP and Gold before leaving?"
                : "Exiting now ends this session immediately."
            )
        }
    }

    // MARK: - Pre-Workout Camp View

    private var preWorkoutCampView: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                HStack {
                    RPGCloseButton(action: { dismiss() }, biome: .tavernMoss)
                    Spacer()
                }
                .padding(.top, 12)

                Text(AppLanguageManager.shared.localizedFormat("%@ CAMP", AppLanguageManager.shared.localized(viewModel.selectedClass.rawValue).uppercased()))
                    .font(.system(.title, design: .rounded).weight(.black))
                    .foregroundStyle(Theme.textPrimary)
                    .tracking(1.6)

                ZStack {
                    Circle()
                        .fill(viewModel.selectedClass.themeColor.opacity(0.16))
                        .frame(width: 112, height: 112)
                        .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.55), lineWidth: 2))

                    Image(systemName: viewModel.selectedClass.iconName)
                        .font(.system(size: 50, weight: .bold))
                        .foregroundStyle(viewModel.selectedClass.themeColor)
                }

                VStack(spacing: 12) {
                    Text("TRAINING EXERCISE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .tracking(1.5)

                    Text(LocalizedStringKey(viewModel.selectedClass.primaryExercise.uppercased()))
                        .font(.system(.title3, design: .monospaced).weight(.black))
                        .foregroundStyle(Theme.textPrimary)

                    if let target = viewModel.targetReps {
                        HStack(spacing: 6) {
                            Image(systemName: "target")
                            Text("OBJECTIVE: \(target) REPS")
                        }
                        .font(.system(.subheadline, design: .monospaced).weight(.bold))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(Theme.kingdomGold.opacity(0.14))
                        .clipShape(Capsule())
                    } else {
                        Text("PRACTICE MODE · +6 XP & +1.5g / REP · DAILY CAP 50")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.mossBright)
                    }

                    Text(LocalizedStringKey(viewModel.selectedClass.description))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }
                .tavernCard(cornerRadius: 20, padding: 20, accentColor: viewModel.selectedClass.themeColor, showMoss: true)

                ExerciseCameraSetupGuideCard(characterClass: viewModel.selectedClass)

                Button(action: {
                    HapticManager.medium()
                    viewModel.startWorkoutLiveActivity()
                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                        isWorkoutStarted = true
                    }
                }) {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                        Text("START TRAINING")
                            .tracking(1.4)
                    }
                }
                .buttonStyle(TavernMossButtonStyle(colors: [Theme.mossBright, Theme.mossDark], accent: Theme.kingdomGold))
                .padding(.top, 6)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .readableContainer()
        }
    }

    // MARK: - Split Combat Layout

    private func combatLayout(geo: GeometryProxy) -> some View {
        let battle = multiplayerService.activeBattle
        let isLandscape = geo.size.width > geo.size.height
        let splitLength = max(0, (isLandscape ? geo.size.width : geo.size.height) - 3)

        return Group {
            if isLandscape {
                HStack(spacing: 0) {
                    opponentCombatPanel(battle: battle, geo: geo, isLandscape: true)
                        .frame(width: splitLength * 0.44, height: geo.size.height)
                    hammeredGoldCombatDivider(isLandscape: true)
                    cameraCombatPanel(geo: geo)
                        .frame(width: splitLength * 0.56, height: geo.size.height)
                        .clipped()
                }
            } else {
                VStack(spacing: 0) {
                    opponentCombatPanel(battle: battle, geo: geo, isLandscape: false)
                        .frame(height: splitLength * 0.44)
                    hammeredGoldCombatDivider(isLandscape: false)
                    cameraCombatPanel(geo: geo)
                        .frame(height: splitLength * 0.56)
                        .clipped()
                }
            }
        }
    }

    @ViewBuilder
    private func hammeredGoldCombatDivider(isLandscape: Bool) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [Theme.kingdomBronze, Theme.kingdomGoldBright, Theme.kingdomBronze],
                    startPoint: isLandscape ? .top : .leading,
                    endPoint: isLandscape ? .bottom : .trailing
                )
            )
            .frame(width: isLandscape ? 3 : nil, height: isLandscape ? nil : 3)
    }

    @ViewBuilder
    private func opponentCombatPanel(battle: Battle?, geo: GeometryProxy, isLandscape: Bool) -> some View {
        ZStack {
            LinearGradient(
                colors: [Color.black, Color(hex: "140D12"), Theme.tavernWoodDark],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 12) {
                Spacer(minLength: isLandscape ? 56 : 48)

                if let battle = battle, let opponent = battle.opponentTeam.first {
                    let stageH = max(145, min(200, min(geo.size.height, geo.size.width) * (isLandscape ? 0.38 : 0.44)))
                    BossBattleStageView(
                        bossImageName: opponent.avatarName ?? opponent.characterClass.defaultAvatarName,
                        bossName: opponent.name,
                        bossSubtitle: opponent.characterClass.rawValue.uppercased(),
                        elementColor: opponent.characterClass.themeColor,
                        currentHP: max(0, opponent.health),
                        maxHP: max(1, opponent.maxHealth),
                        attackClass: viewModel.selectedClass,
                        hitTrigger: hitShakeTrigger,
                        lastDamageDealt: max(12, Int(Double(firebaseService.currentCharacter?.combatPower ?? 100) * 0.16 * viewModel.activeCombo)),
                        lastHitWasCrit: viewModel.activeCombo >= 1.5,
                        lastCombo: viewModel.activeCombo,
                        isWeaknessHit: false,
                        bossAttackTelegraph: false,
                        bossAttackTrigger: 0,
                        passiveBadgeText: "\(opponent.characterClass.rawValue.uppercased()) RIVAL",
                        bossHeight: stageH
                    )

                    VStack(spacing: 5) {
                        HStack {
                            Text(opponent.name.uppercased())
                                .font(.system(size: 13, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer()
                            Text("\(max(0, opponent.health)) / \(max(1, opponent.maxHealth))")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.88))
                                .monospacedDigit()
                        }
                        KineticBossHPBar(
                            currentHP: max(0, opponent.health),
                            maxHP: max(1, opponent.maxHealth),
                            accentColor: opponent.characterClass.themeColor,
                            height: 12
                        )
                    }
                    .padding(.horizontal, 20)
                } else if viewModel.bossMaxHP > 0 {
                    let stageH = max(150, min(215, min(geo.size.height, geo.size.width) * (isLandscape ? 0.42 : 0.46)))
                    BossBattleStageView(
                        bossImageName: bossImage ?? "boss_gorgon_behemoth",
                        bossName: bossName ?? AppLanguageManager.shared.localized("WORLD BOSS"),
                        bossSubtitle: "BOSS ENCOUNTER",
                        elementColor: Theme.danger,
                        currentHP: viewModel.bossCurrentHP,
                        maxHP: max(1, viewModel.bossMaxHP),
                        attackClass: viewModel.selectedClass,
                        hitTrigger: hitShakeTrigger,
                        lastDamageDealt: max(12, Int(Double(firebaseService.currentCharacter?.combatPower ?? 100) * 0.18 * viewModel.activeCombo)),
                        lastHitWasCrit: viewModel.hpBarBurn || viewModel.activeCombo >= 1.5,
                        lastCombo: viewModel.activeCombo,
                        isWeaknessHit: false,
                        bossAttackTelegraph: false,
                        bossAttackTrigger: 0,
                        passiveBadgeText: nil,
                        bossHeight: stageH
                    )

                    VStack(spacing: 5) {
                        HStack {
                            Text(bossName?.uppercased() ?? AppLanguageManager.shared.localized("WORLD BOSS"))
                                .font(.system(size: 13, weight: .black, design: .monospaced))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(Theme.danger)
                            Spacer()
                            Text("\(viewModel.bossCurrentHP) / \(viewModel.bossMaxHP)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.88))
                                .monospacedDigit()
                        }
                        KineticBossHPBar(
                            currentHP: viewModel.bossCurrentHP,
                            maxHP: max(1, viewModel.bossMaxHP),
                            accentColor: viewModel.hpBarBurn ? Theme.kingdomGoldBright : Theme.danger,
                            height: 12
                        )
                    }
                    .padding(.horizontal, 20)
                }

                Spacer()
            }

            // Top Navigation Overlay
            VStack {
                HStack {
                    Button(action: { showExitConfirm = true }) {
                        Image(systemName: "arrow.left")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())
                    .accessibilityLabel("Retreat from battle")

                    Spacer()

                    if let battle = battle {
                        Text("\(battle.secondsRemaining)s")
                            .font(.system(size: 18, weight: .black, design: .monospaced))
                            .foregroundStyle(battle.secondsRemaining <= 10 ? Theme.danger : .white)
                            .monospacedDigit()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color.black.opacity(0.68))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke((battle.secondsRemaining <= 10 ? Theme.danger : Theme.kingdomGold).opacity(0.55), lineWidth: 1.2))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()
            }
        }
        .rpgImpactShake(trigger: hitShakeTrigger)
    }

    @ViewBuilder
    private func cameraCombatPanel(geo: GeometryProxy) -> some View {
        ZStack(alignment: .bottom) {
            RPGTacticalCameraSurface(
                cameraManager: viewModel.cameraManager,
                characterClass: viewModel.selectedClass,
                rawJoints: viewModel.rawJoints,
                isPersonDetected: viewModel.isPersonDetected,
                isCorrectForm: viewModel.isCorrectForm,
                repCount: viewModel.repCount,
                movementAmplitude: viewModel.repAmplitude,
                comboMultiplier: viewModel.activeCombo,
                showReticle: false,
                showReticleStatusPill: false,
                isSessionPausedForOverlay: workoutCompletionRewards != nil || workoutSaveError != nil || isSubmittingWorkout || showExitConfirm
            )

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.35), Color.black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 170)
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(viewModel.selectedClass.themeColor)
                    Text(AppLanguageManager.shared.localizedFormat("%@ = ATTACK", AppLanguageManager.shared.localized(viewModel.selectedClass.primaryExercise).uppercased()))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial.opacity(0.85))
                .background(Color.black.opacity(0.45))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(viewModel.selectedClass.themeColor.opacity(0.55), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
                .padding(.horizontal, 68)
                .padding(.top, 14)

                Spacer()

                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text("\(viewModel.repCount)")
                        .font(.system(size: 68, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .shadow(color: .black.opacity(0.85), radius: 10, y: 3)
                        .contentTransition(.numericText())
                    Text("REPS")
                        .font(.system(size: 15, weight: .black, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .shadow(color: .black.opacity(0.85), radius: 6, y: 2)
                }

                Spacer()
            }
            .allowsHitTesting(false)
        }
    }

    // MARK: - Free Training Camera Layout

    private func freeWorkoutLayout(geo: GeometryProxy) -> some View {
        ZStack {
            RPGTacticalCameraSurface(
                cameraManager: viewModel.cameraManager,
                characterClass: viewModel.selectedClass,
                rawJoints: viewModel.rawJoints,
                isPersonDetected: viewModel.isPersonDetected,
                isCorrectForm: viewModel.isCorrectForm,
                repCount: viewModel.repCount,
                movementAmplitude: viewModel.repAmplitude,
                comboMultiplier: viewModel.activeCombo,
                showSwitchCameraButton: false,
                showReticle: false,
                showReticleStatusPill: false,
                isSessionPausedForOverlay: workoutCompletionRewards != nil || workoutSaveError != nil || isSubmittingWorkout || showExitConfirm
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                VStack(spacing: 14) {
                    HStack {
                        Button(action: {
                            if viewModel.repCount > 0 {
                                showExitConfirm = true
                            } else {
                                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                    isWorkoutStarted = false
                                }
                            }
                        }) {
                            Image(systemName: "arrow.left")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(TactileButtonStyle())
                        .accessibilityLabel("End or pause session")

                        Spacer()

                    if !viewModel.cameraManager.isSimulator && viewModel.cameraManager.isAuthorized && viewModel.cameraManager.cameraError == nil {
                        Button(action: {
                            HapticManager.selection()
                            viewModel.cameraManager.switchCamera()
                        }) {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(TactileButtonStyle())
                        .accessibilityLabel("Switch Camera")
                    }

                        if viewModel.repCount > 0 {
                            let budget = firebaseService.remainingDailyWorkoutBudget()
                            let remaining = min(remainingFreeTrainingRewardReps, budget.reps)
                            let cappedPreview = min(remaining, viewModel.repCount)
                            let previewXP = cappedPreview > 0 ? min(budget.xp, 10 + cappedPreview * 6) : 0
                            let previewGold = cappedPreview > 0 ? min(budget.gold, 3 + Int(Double(cappedPreview) * 1.5)) : 0
                            HStack(spacing: 14) {
                                HStack(spacing: 4) {
                                    Image(systemName: "star.fill")
                                        .foregroundStyle(Theme.success)
                                        .font(.system(size: 12))
                                    Text("+\(previewXP)")
                                        .foregroundStyle(.white)
                                        .fontWeight(.black)
                                }

                                HStack(spacing: 4) {
                                    Image(systemName: Theme.goldCoinIcon)
                                        .foregroundStyle(Theme.kingdomGoldBright)
                                        .font(.system(size: 12))
                                    Text("+\(previewGold)")
                                        .foregroundStyle(.white)
                                        .fontWeight(.black)
                                }
                            }
                            .font(.system(size: 13, design: .monospaced))
                            .monospacedDigit()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.62))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.35), lineWidth: 1))
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 10)

                    if remainingFreeTrainingRewardReps == 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.warning)
                            Text("Daily XP/Gold cap reached (50/50) — Practice Mode")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.warning)
                                .lineLimit(1)
                                .minimumScaleFactor(0.68)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Theme.warning.opacity(0.45), lineWidth: 1))
                        .padding(.horizontal)
                    }

                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CURRENT EXERCISE")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)

                            Text(LocalizedStringKey(viewModel.selectedClass.primaryExercise))
                                .textCase(.uppercase)
                                .font(.system(size: 28, weight: .black, design: .rounded))
                                .foregroundStyle(viewModel.selectedClass.themeColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }

                        Spacer()

                        HStack(alignment: .lastTextBaseline, spacing: 5) {
                            Text("\(viewModel.repCount)")
                                .font(.system(size: 72, weight: .black, design: .rounded))
                                .foregroundStyle(
                                    (viewModel.targetReps.map { viewModel.repCount >= $0 } ?? false)
                                        ? Theme.success
                                        : .white
                                )
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .shadow(color: viewModel.selectedClass.themeColor.opacity(0.8), radius: 14)

                            if let target = viewModel.targetReps {
                                Text("/ \(target)")
                                    .font(.system(size: 28, weight: .black, design: .rounded))
                                    .foregroundStyle(viewModel.repCount >= target ? Theme.success : Theme.kingdomGoldBright.opacity(0.95))
                                    .monospacedDigit()
                                    .shadow(color: .black.opacity(0.65), radius: 6, y: 2)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                }
                .background(
                    LinearGradient(
                        colors: [Color.black.opacity(0.86), Color.black.opacity(0.58), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .top)
                )

                Spacer()

                VStack(spacing: 14) {
                    finishWorkoutCTA
                    guidanceStateInfo
                }
                .padding(.bottom, max(geo.safeAreaInsets.bottom + 8, 20))
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.82)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .bottom)
                )
            }
        }
    }

    // MARK: - Completion Rewards Overlay

    private func completionRewardsOverlay(rewards: (xp: Int, gold: Int, energy: Int)) -> some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Text("TRAINING COMPLETED!")
                        .font(.system(size: 24, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.success)

                    let exerciseTitle = AppLanguageManager.shared.localized(viewModel.selectedClass.primaryExercise).uppercased()
                    Text("You performed \(viewModel.repCount) repetitions of \(exerciseTitle) in the training camp.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                VStack(spacing: 14) {
                    Text("REWARDS EARNED")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                        .tracking(1)

                    HStack(spacing: 14) {
                        VStack(spacing: 8) {
                            Image(systemName: "star.fill")
                                .font(.title2)
                                .foregroundStyle(Theme.success)
                            Text("+\(rewards.xp) XP")
                                .font(.system(.subheadline, design: .monospaced).weight(.black))
                                .foregroundStyle(Theme.textPrimary)
                            Text("Class XP")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .tavernCard(cornerRadius: 14, padding: 0, accentColor: Theme.success, showMoss: false)

                        VStack(spacing: 8) {
                            Image(systemName: Theme.goldCoinIcon)
                                .font(.title2)
                                .foregroundStyle(Theme.kingdomGoldBright)
                            Text("+\(rewards.gold) GOLD")
                                .font(.system(.subheadline, design: .monospaced).weight(.black))
                                .foregroundStyle(Theme.textPrimary)
                            Text("Currency")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .royalCard(cornerRadius: 14, padding: 0, accentColor: Theme.kingdomGold)
                    }

                    if rewards.energy > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.fill")
                                .foregroundStyle(Theme.cyan)
                            Text("+\(rewards.energy) ENERGY")
                                .font(.system(.caption, design: .monospaced).weight(.black))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Theme.cyan.opacity(0.14))
                        .clipShape(Capsule())
                    }
                }

                Button(action: {
                    let char = firebaseService.currentCharacter
                    let estimatedKg = viewModel.repCount * 45
                    let localizedExercise = AppLanguageManager.shared.localized(viewModel.selectedClass.primaryExercise).uppercased()
                    let localizedClass = AppLanguageManager.shared.localized(viewModel.selectedClass.rawValue)
                    sharePayload = RPGShareCardPayload(
                        headline: "TRAINING RECEIPT",
                        subtitle: "\(localizedExercise) · \(localizedClass)",
                        heroName: char?.username ?? "Hero",
                        heroClass: viewModel.selectedClass,
                        level: char?.level ?? 1,
                        metricValue: "\(viewModel.repCount)",
                        metricLabel: "REPS COMPLETED",
                        funComparison: AppLanguageManager.shared.localizedFormat(
                            "%d kg of Iron Will · Enough to lift an Anvil",
                            estimatedKg
                        ),
                        xpGained: rewards.xp,
                        goldGained: rewards.gold,
                        streakDays: char?.unwrappedStreak ?? 1
                    )
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text("SHARE WORKOUT RECEIPT")
                    }
                }
                .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, biome: .royalKingdom))

                Button(action: {
                    workoutCompletionRewards = nil
                    dismiss()
                }) {
                    Text("RETURN TO HUB")
                        .tracking(1.2)
                }
                .buttonStyle(KingdomGoldButtonStyle())
            }
            .royalCard(cornerRadius: 24, padding: 24, accentColor: Theme.kingdomGoldBright)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .readableContainer(maxWidth: 500)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .transition(.opacity)
        .zIndex(1000)
    }

    // MARK: - HUD Components

    private var liveFeedbackPrompt: some View {
        let dotColor: Color = !viewModel.isPersonDetected
            ? Theme.warning
            : (viewModel.isCorrectForm ? Theme.success : .white)
        return HStack(spacing: 10) {
            Circle()
                .fill(dotColor)
                .frame(width: 10, height: 10)

            Text(LocalizedStringKey(viewModel.feedbackMessage))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(viewModel.isCorrectForm ? Color.black.opacity(0.72) : Theme.danger.opacity(0.88))
                .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.35), lineWidth: 1))
        )
        .padding(.horizontal, 16)
    }

    private var repsDisplay: some View {
        VStack(spacing: 4) {
            Text("\(viewModel.repCount)")
                .font(.system(size: 60, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .shadow(color: .black.opacity(0.85), radius: 6, y: 2)
                .contentTransition(.numericText())

            Text("REPS COMPLETED")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Color.white.opacity(0.85))
                .tracking(2.2)
                .shadow(color: .black.opacity(0.8), radius: 4, y: 1)
        }
    }

    @ViewBuilder
    private var finishWorkoutCTA: some View {
        if viewModel.bossMaxHP == 0 && multiplayerService.activeBattle == nil {
            Button(action: {
                if viewModel.repCount == 0 {
                    dismiss()
                } else {
                    finishFreeWorkout()
                }
            }) {
                HStack(spacing: 8) {
                    if isSubmittingWorkout {
                        ProgressView().tint(.white)
                        Text("SAVING...")
                            .tracking(1)
                    } else {
                        Image(systemName: viewModel.repCount > 0 ? "checkmark.circle.fill" : "xmark.circle.fill")
                        Text(LocalizedStringKey(viewModel.repCount > 0 ? "FINISH WORKOUT" : "END SESSION"))
                            .tracking(1)
                    }
                }
            }
            .buttonStyle(
                TavernMossButtonStyle(
                    colors: viewModel.repCount > 0 ? [Theme.mossBright, Theme.mossDark] : [Theme.tavernWood, Theme.tavernWoodDark],
                    accent: Theme.kingdomGold,
                    verticalPadding: 14
                )
            )
            .disabled(isSubmittingWorkout)
            .padding(.horizontal, 32)
            .readableContainer(maxWidth: 420)
        }
    }

    private func workoutSaveFailedOverlay(message: String) -> some View {
        ZStack {
            Color.black.opacity(0.88)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(Theme.danger)

                    Text("COULDN'T SAVE WORKOUT")
                        .font(.system(size: 20, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)

                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    Button(action: {
                        finishFreeWorkout()
                    }) {
                        HStack(spacing: 8) {
                            if isSubmittingWorkout {
                                ProgressView().tint(.black)
                            }
                            Text(LocalizedStringKey(isSubmittingWorkout ? "SAVING..." : "RETRY SAVE"))
                                .tracking(1)
                        }
                    }
                    .buttonStyle(KingdomGoldButtonStyle())
                    .disabled(isSubmittingWorkout)

                    Button("EXIT WITHOUT SAVING") {
                        workoutSaveError = nil
                        dismiss()
                    }
                    .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.textSecondary, biome: .tavernMoss))
                    .disabled(isSubmittingWorkout)
                }
                .padding(24)
                .tavernCard(cornerRadius: 18, padding: 0, accentColor: Theme.danger, showMoss: false)
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
                .readableContainer(maxWidth: 440)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func finishFreeWorkout() {
        guard !isSubmittingWorkout else { return }
        isSubmittingWorkout = true
        UIApplication.shared.isIdleTimerDisabled = false
        viewModel.cameraManager.stopSession()
        viewModel.endWorkoutLiveActivity()
        ASCIIBackgroundEventBus.shared.triggerBurst(.windGust, intensity: 1.5)
        FirebaseService.shared.awardWorkoutRewards(
            reps: viewModel.repCount,
            exerciseClass: viewModel.selectedClass
        ) { xp, gold, energy, succeeded in
            isSubmittingWorkout = false
            if succeeded {
                workoutSaveError = nil
                HapticManager.success()
                FitRPGAudioEngine.shared.play(.victoryFanfare)
                AppReviewManager.shared.recordPositiveMilestone()
                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                    workoutCompletionRewards = (xp: xp, gold: gold, energy: energy)
                }
            } else {
                HapticManager.warning()
                let errMsg = FirebaseService.shared.lastActionError
                    ?? AppLanguageManager.shared.localized("Couldn't save workout rewards.")
                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                    workoutSaveError = errMsg
                }
            }
        }
    }

    private var guidanceStateInfo: some View {
        VStack(spacing: 4) {
            Text("Ensure whole body is visible")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text("Avoid shadows & backlit environments")
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.52))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// Simulated skeletal canvas backdrop (lightweight, no duplicate wallpaper emitter)
struct SimulatedCameraFeed: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "0C0E14"), Color(hex: "141923"), Color(hex: "090B0E")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            GeometryReader { geo in
                Path { path in
                    let gridSpacing: CGFloat = 44
                    for x in stride(from: 0, to: geo.size.width, by: gridSpacing) {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: geo.size.height))
                    }
                    for y in stride(from: 0, to: geo.size.height, by: gridSpacing) {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                }
                .stroke(Theme.border.opacity(0.28), lineWidth: 0.6)
            }
        }
    }
}

// Custom button style toggle setup
struct ButtonToggleStyle: ToggleStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        Button {
            HapticManager.selection()
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                .foregroundStyle(configuration.isOn ? .white : Theme.textSecondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(configuration.isOn ? color.opacity(0.8) : Theme.cardSurface.opacity(0.8))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(configuration.isOn ? color : Theme.border, lineWidth: 1.5)
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Spell Combat Animation Shapes

struct ArrowProjectileShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.35))
        path.addLine(to: CGPoint(x: rect.midX + rect.width * 0.15, y: rect.minY + rect.height * 0.35))
        path.addLine(to: CGPoint(x: rect.midX + rect.width * 0.15, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX - rect.width * 0.15, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX - rect.width * 0.15, y: rect.minY + rect.height * 0.35))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.35))
        path.closeSubpath()
        return path
    }
}

struct SlashEffectShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height * 0.8))
        path.addQuadCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.2),
            control: CGPoint(x: rect.width * 0.4, y: 0)
        )
        return path
    }
}

// MARK: - Boss Status Effect Debuff Overlay

struct BossDebuffOverlay: View {
    let debuff: CharacterClass?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var isPaused: Bool {
        reduceMotion || scenePhase != .active
    }

    var body: some View {
        ZStack {
            if let debuff = debuff {
                switch debuff {
                case .mage:
                    TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: isPaused)) { timeline in
                        Canvas { context, size in
                            let t = timeline.date.timeIntervalSinceReferenceDate
                            for i in 0..<6 {
                                let xPercent = sin(t * 3.0 + Double(i)) * 0.15 + 0.5
                                let yPercent = 1.0 - (t * 0.4 + Double(i) * 0.15).truncatingRemainder(dividingBy: 1.0)
                                let currentSize = CGFloat(4 + (i % 3) * 2)

                                let rect = CGRect(
                                    x: xPercent * size.width - currentSize / 2,
                                    y: yPercent * size.height,
                                    width: currentSize,
                                    height: currentSize
                                )
                                context.opacity = 0.85
                                context.fill(Path(ellipseIn: rect), with: .color(.orange))
                            }
                        }
                    }
                    .transition(.opacity)

                case .archer:
                    TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: isPaused)) { timeline in
                        Canvas { context, size in
                            let t = timeline.date.timeIntervalSinceReferenceDate
                            for i in 0..<6 {
                                let xPercent = cos(t * 2.0 + Double(i)) * 0.2 + 0.5
                                let yPercent = 1.0 - (t * 0.3 + Double(i) * 0.2).truncatingRemainder(dividingBy: 1.0)
                                let currentSize = CGFloat(5 + (i % 3) * 2)

                                let rect = CGRect(
                                    x: xPercent * size.width - currentSize / 2,
                                    y: yPercent * size.height,
                                    width: currentSize,
                                    height: currentSize
                                )
                                context.opacity = 0.75
                                context.stroke(Path(ellipseIn: rect), with: .color(.green), lineWidth: 1.2)
                            }
                        }
                    }
                    .transition(.opacity)

                case .healer:
                    TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: isPaused)) { timeline in
                        ZStack {
                            ForEach(0..<4, id: \.self) { i in
                                let angle = Double(i) * (.pi / 2.0) + timeline.date.timeIntervalSinceReferenceDate * 3.0
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.yellow)
                                    .offset(x: cos(angle) * 16, y: -28 + sin(angle) * 5)
                            }
                        }
                    }
                    .transition(.opacity)

                case .swordsman:
                    Path { path in
                        path.move(to: CGPoint(x: 10, y: 10))
                        path.addLine(to: CGPoint(x: 40, y: 40))
                        path.move(to: CGPoint(x: 40, y: 10))
                        path.addLine(to: CGPoint(x: 10, y: 40))
                    }
                    .stroke(Color.red, lineWidth: 2.2)
                    .frame(width: 50, height: 50)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
    }
}
