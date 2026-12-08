import SwiftUI
import Vision

// MARK: – Main Dungeon Run View

struct DungeonRunView: View {
    @StateObject private var vm = DungeonVM()
    @StateObject private var cameraVM: CameraTrackingVM
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let selectedClass: CharacterClass

    @StateObject private var vfxFeed = ORFXStrikeFeed()
    @State private var screenShakeTrigger: Int = 0
    @State private var activeDebuff: CharacterClass? = nil
    @State private var debuffTask: Task<Void, Never>? = nil

    init() {
        let cls = FirebaseService.shared.currentCharacter?.selectedClass ?? .archer
        self.selectedClass = cls
        _cameraVM = StateObject(wrappedValue: CameraTrackingVM(
            selectedClass: cls,
            targetReps: nil,
            bossMaxHP: nil,
            damagePerRep: nil,
            isDungeonMode: true,
            disableAutoLiveActivityUpdate: true,
            onComplete: nil
        ))
    }

    var body: some View {
        ZStack {
            Color(hex: "080B12").ignoresSafeArea()

            switch vm.phase {
            case .intro:
                DungeonIntroView(vm: vm, characterClass: selectedClass) { dismiss() }
                    .transition(.opacity)

            case .combat(let wave):
                DungeonCombatView(vm: vm, cameraVM: cameraVM, selectedClass: selectedClass, wave: wave, activeDebuff: activeDebuff) {
                    vm.exitDungeon()
                    dismiss()
                }
                .transition(.opacity)

            case .waveClear(let wave):
                DungeonWaveClearView(wave: wave, vm: vm) {
                    vm.exitDungeon()
                    dismiss()
                }
                .transition(.opacity)

            case .settlingVictory:
                VStack(spacing: 18) {
                    ProgressView()
                        .scaleEffect(1.3)
                        .tint(Theme.kingdomGoldBright)
                    Text("CLAIMING DUNGEON REWARDS...")
                        .font(.system(.headline, design: .monospaced).weight(.black))
                        .foregroundStyle(Theme.kingdomGoldBright)
                    Text("Recording your 3-wave victory with the server.")
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(28)
                .royalCard(cornerRadius: 20, padding: 0, accentColor: Theme.kingdomGold)
                .padding(.horizontal, 24)
                .transition(.opacity)

            case .settlementFailed(let message):
                VStack(spacing: 18) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 42, weight: .bold))
                        .foregroundStyle(Theme.warning)
                    Text("REWARD SYNC FAILED")
                        .font(.system(.headline, design: .monospaced).weight(.black))
                        .foregroundStyle(Theme.textPrimary)
                    Text(LocalizedStringKey(message))
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                    VStack(spacing: 10) {
                        Button(action: {
                            HapticManager.medium()
                            vm.retryVictorySettlement()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.clockwise")
                                Text("RETRY CLAIM")
                            }
                        }
                        .buttonStyle(KingdomGoldButtonStyle())

                        Button("Exit Dungeon") {
                            vm.exitDungeon()
                            dismiss()
                        }
                        .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                    }
                }
                .padding(24)
                .royalCard(cornerRadius: 20, padding: 0, accentColor: Theme.warning)
                .padding(.horizontal, 24)
                .transition(.opacity)

            case .victory:
                DungeonVictoryView(vm: vm, selectedClass: selectedClass) {
                    vm.exitDungeon()
                    dismiss()
                }
                .transition(.opacity)

            case .defeat:
                DungeonDefeatView {
                    vm.exitDungeon()
                    dismiss()
                }
                .transition(.opacity)
            }

            ORFXCombatOverlay(strikes: vfxFeed.strikes)
        }
        .hideNavigationBar()
        .rpgImpactShake(trigger: screenShakeTrigger)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            vfxFeed.warmUp(for: selectedClass, extra: [.elementEarth, .elementIce, .elementVolcanic])
        }
        .onChange(of: cameraVM.isPersonDetected) { _, detected in
            vm.notifyPersonDetected(detected)
        }
        .onChange(of: vm.boss?.currentHP) { _, _ in
            if let boss = vm.boss {
                cameraVM.syncLiveActivityBoss(
                    name: boss.name,
                    image: boss.imageName,
                    currentHP: boss.currentHP,
                    maxHP: boss.maxHP
                )
            }
        }
        .onChange(of: vm.phase) { _, newPhase in
            switch newPhase {
            case .combat:
                ASCIIBackgroundEventBus.shared.activeMood = vm.playerHPPercent < 0.25 ? .lowHealth : .idle
                if let boss = vm.boss {
                    cameraVM.syncLiveActivityBoss(
                        name: boss.name,
                        image: boss.imageName,
                        currentHP: boss.currentHP,
                        maxHP: boss.maxHP
                    )
                }
            case .victory:
                cameraVM.endWorkoutLiveActivity()
                ASCIIBackgroundEventBus.shared.activeMood = .victory
                ASCIIBackgroundEventBus.shared.triggerStrike(intensity: 1.8)
            case .defeat:
                cameraVM.endWorkoutLiveActivity()
                ASCIIBackgroundEventBus.shared.activeMood = .idle
            default:
                ASCIIBackgroundEventBus.shared.activeMood = .idle
            }
        }
        .onChange(of: vm.playerHPPercent) { _, hpPct in
            if case .combat = vm.phase {
                ASCIIBackgroundEventBus.shared.activeMood = hpPct < 0.25 ? .lowHealth : .idle
            }
        }
        .onChange(of: cameraVM.repCount) { oldVal, newVal in
            guard newVal > oldVal else { return }
            screenShakeTrigger += 1
            HapticManager.medium()

            debuffTask?.cancel()
            activeDebuff = selectedClass
            debuffTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                activeDebuff = nil
            }

            let isCrit = (newVal % 5) == 0 || cameraVM.activeCombo >= 1.5
            vfxFeed.firePlayerAttack(characterClass: selectedClass, isCritical: isCrit, seed: newVal)

            vm.onRepPerformed(combo: cameraVM.activeCombo)
        }
        .onChange(of: vm.playerFlash) { _, isFlashing in
            guard isFlashing, case .combat(let wave) = vm.phase else { return }
            vfxFeed.fire(ORFXCombatStrike(
                effectCode: ORFXEffectCode.forDungeonWave(wave),
                actorClass: nil,
                startUnit: UnitPoint(x: 0.5, y: 0.21),
                endUnit: UnitPoint(x: 0.5, y: 0.75),
                isCritical: wave >= 3,
                isIncomingToPlayer: true
            ))
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            debuffTask?.cancel()
            cameraVM.endWorkoutLiveActivity()
            ASCIIBackgroundEventBus.shared.activeMood = .idle
            ORFXAssetStore.shared.clearTransientCaches()
            vm.exitDungeon()
        }
    }
}

// MARK: – Intro Screen

private struct DungeonIntroView: View {
    @ObservedObject var vm: DungeonVM
    let characterClass: CharacterClass
    let onDismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "140507"), Theme.tavernWoodDark, Color(hex: "080B12")],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    RPGCloseButton(action: onDismiss, biome: .tavernMoss)
                    Spacer()
                    Text("DUNGEON RUN")
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .tracking(2.5)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        VStack(spacing: 10) {
                            Text("3 WAVES AWAIT")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.danger)
                                .tracking(3.5)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 14) {
                                    ForEach([1, 2, 3], id: \.self) { wave in
                                        let char = FirebaseService.shared.currentCharacter
                                        let boss = DungeonBoss.wave(wave, charLevel: char?.level ?? 1, combatPower: char?.combatPower ?? 100)
                                        ZStack(alignment: .bottom) {
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .fill(
                                                    LinearGradient(
                                                        colors: [boss.color.opacity(0.28), Color.black.opacity(0.86)],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )

                                            Image(boss.imageName)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 140, height: 180)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                                            LinearGradient(
                                                colors: [Color.clear, Color.black.opacity(0.9)],
                                                startPoint: .center,
                                                endPoint: .bottom
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                                            VStack(spacing: 3) {
                                                Text("WAVE \(wave)")
                                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                                    .foregroundStyle(boss.color)
                                                Text(LocalizedStringKey(boss.name))
                                                    .font(.system(size: 12, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.bottom, 10)
                                        }
                                        .frame(width: 140, height: 180)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(boss.color.opacity(0.55), lineWidth: 1.5)
                                        )
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                        }

                        VStack(spacing: 10) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 40, weight: .bold))
                                .foregroundStyle(Theme.danger)

                            Text("ENTER THE DUNGEON")
                                .font(.system(size: 24, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)

                            Text("Keep doing reps to attack the boss.\nStop exercising and the boss attacks YOU.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineSpacing(4)
                        }
                        .padding(.horizontal, 24)

                        ExerciseCameraSetupGuideCard(characterClass: characterClass)
                            .padding(.horizontal, 20)

                        if let startError = vm.startError {
                            Text(LocalizedStringKey(startError))
                                .font(.system(.caption, design: .rounded).weight(.semibold))
                                .foregroundStyle(Theme.danger)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                        }

                        Button(action: {
                            HapticManager.medium()
                            vm.startDungeonSession { ok, _ in
                                if !ok {
                                    HapticManager.warning()
                                }
                            }
                        }) {
                            HStack(spacing: 10) {
                                if vm.isStartingSession {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Image(systemName: "flame.fill")
                                    Text("BEGIN DUNGEON RUN · 10 EN")
                                        .tracking(0.8)
                                }
                            }
                        }
                        .disabled(vm.isStartingSession)
                        .buttonStyle(TavernMossButtonStyle(colors: [Color(hex: "9B1C1C"), Color(hex: "450A0A")], accent: Theme.kingdomGold))
                        .padding(.horizontal, 20)
                        .padding(.bottom, 32)
                    }
                    .readableContainer()
                }
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) { appear = true }
        }
    }
}

// MARK: – Combat View

private struct DungeonCombatView: View {
    @ObservedObject var vm: DungeonVM
    @ObservedObject var cameraVM: CameraTrackingVM
    let selectedClass: CharacterClass
    let wave: Int
    let activeDebuff: CharacterClass?
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var showExitAlert = false
    @State private var bossHitTrigger = 0

    private var isCombatPausedNow: Bool {
        showExitAlert || scenePhase != .active || !cameraVM.isPersonDetected
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let splitLength = max(0, (isLandscape ? geo.size.width : geo.size.height) - 3)
            ZStack {
                Color.black.ignoresSafeArea()

                Group {
                    if isLandscape {
                        HStack(spacing: 0) {
                            dungeonBossArenaPanel(geo: geo, isLandscape: true)
                                .frame(width: splitLength * 0.46, height: geo.size.height)
                            hammeredGoldDungeonDivider(isLandscape: true)
                            dungeonCameraPanel(geo: geo)
                                .frame(width: splitLength * 0.54, height: geo.size.height)
                                .clipped()
                        }
                    } else {
                        VStack(spacing: 0) {
                            dungeonBossArenaPanel(geo: geo, isLandscape: false)
                                .frame(height: splitLength * 0.48)
                            hammeredGoldDungeonDivider(isLandscape: false)
                            dungeonCameraPanel(geo: geo)
                                .frame(height: splitLength * 0.52)
                                .clipped()
                        }
                    }
                }
                if showExitAlert {
                    DungeonFleeOverlay(
                        onStay: {
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                showExitAlert = false
                            }
                        },
                        onFlee: onExit
                    )
                    .zIndex(200)
                    .transition(.opacity)
                }
            }
            .onAppear {
                cameraVM.cameraManager.checkPermission()
                vm.setCombatPaused(isCombatPausedNow)
            }
            .onDisappear {
                vm.setCombatPaused(false)
                cameraVM.cameraManager.stopSession()
            }
            .onChange(of: showExitAlert) { _, _ in
                vm.setCombatPaused(isCombatPausedNow)
            }
            .onChange(of: scenePhase) { _, _ in
                vm.setCombatPaused(isCombatPausedNow)
            }
            .onChange(of: cameraVM.isPersonDetected) { _, _ in
                vm.setCombatPaused(isCombatPausedNow)
            }
            .onChange(of: vm.bossShake) { _, newValue in
                if newValue {
                    bossHitTrigger += 1
                }
            }
        }
    }

    @ViewBuilder
    private func hammeredGoldDungeonDivider(isLandscape: Bool) -> some View {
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
    private func dungeonBossArenaPanel(geo: GeometryProxy, isLandscape: Bool) -> some View {
        let bossArtHeight = min(geo.size.height, geo.size.width) * (isLandscape ? 0.34 : 0.25)
        ZStack {
            let bossColor = vm.boss?.color ?? Theme.danger
            LinearGradient(
                colors: [Color.black, bossColor.opacity(0.16), Color(hex: "0C0910")],
                startPoint: .top,
                endPoint: .bottom
            )

            if vm.idleWarning {
                Color.red.opacity(0.16)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if vm.playerFlash {
                Color.red.opacity(0.24)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            VStack(spacing: 0) {
                HStack {
                    Button(action: { showExitAlert = true }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.6))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.4), lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())
                    .accessibilityLabel("Leave dungeon")

                    Spacer()

                    VStack(spacing: 4) {
                        if let boss = vm.boss {
                            HStack(spacing: 5) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(boss.color)
                                Text(LocalizedStringKey(boss.name))
                                    .textCase(.uppercase)
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                    .foregroundStyle(boss.color)
                            }
                        }
                        HStack(spacing: 4) {
                            ForEach(1...3, id: \.self) { w in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(w <= wave ? Theme.kingdomGoldBright : Color.white.opacity(0.18))
                                    .frame(width: 24, height: 5)
                            }
                        }
                    }

                    Spacer()

                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 14)
                .padding(.top, max(geo.safeAreaInsets.top + 6, 14))

                Spacer(minLength: 4)

                if let boss = vm.boss {
                    ZStack {
                        ZStack {
                            if vm.idleWarning {
                                Circle()
                                    .fill(Theme.danger.opacity(0.28))
                                    .frame(width: bossArtHeight * 1.15, height: bossArtHeight * 1.15)
                                    .overlay(
                                        Circle().stroke(Theme.danger.opacity(0.72), lineWidth: 2)
                                    )
                                    .allowsHitTesting(false)
                                    .transition(.opacity)
                            }

                            Image(boss.imageName)
                                .resizable()
                                .scaledToFit()
                                .frame(height: bossArtHeight)
                                .shadow(color: (vm.idleWarning ? Theme.danger : boss.color).opacity(vm.bossHPPercent < 0.25 || vm.idleWarning ? 0.85 : 0.45), radius: 14)
                                .rpgImpactShake(trigger: bossHitTrigger)

                            BossDebuffOverlay(debuff: activeDebuff)
                                .frame(width: bossArtHeight, height: bossArtHeight)
                                .allowsHitTesting(false)
                        }
                        .animation(reduceMotion ? nil : Theme.Motion.snappy, value: vm.idleWarning)

                        ForEach(Array(vm.damageNumbers.filter(\.isBossDamage).enumerated()), id: \.element.id) { idx, dmg in
                            let offsetX = CGFloat(((idx * 37) % 70) - 35)
                            DamageFloater(value: dmg.value, color: Theme.mossBright)
                                .offset(x: offsetX)
                                .allowsHitTesting(false)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if vm.idleWarning {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 14, weight: .bold))
                                Text("MOVE!")
                                    .font(.system(size: 16, weight: .black, design: .monospaced))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7)
                            .background(Theme.danger.opacity(0.92))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1.2))
                            .shadow(color: Theme.danger.opacity(0.75), radius: 8)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                        }
                    }
                }

                if let boss = vm.boss {
                    VStack(spacing: 5) {
                        HStack {
                            Text("BOSS HP")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(boss.color)
                            Spacer()
                            Text("\(boss.currentHP) / \(boss.maxHP)")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                        }

                        CombatHealthBarView(
                            currentHP: boss.currentHP,
                            maxHP: max(1, boss.maxHP),
                            colors: vm.bossHPPercent < 0.25
                                ? [Theme.danger, Theme.kingdomGoldBright]
                                : [boss.color, boss.color.opacity(0.65)],
                            height: 11,
                            showCriticalPulse: vm.bossHPPercent < 0.25
                        )
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .tavernCard(cornerRadius: 12, padding: 0, accentColor: boss.color, showMoss: false)
                    .padding(.horizontal, 16)
                    .padding(.bottom, isLandscape ? max(geo.safeAreaInsets.bottom + 12, 18) : 10)
                }
            }
        }
    }

    @ViewBuilder
    private func dungeonCameraPanel(geo: GeometryProxy) -> some View {
        ZStack(alignment: .bottom) {
            RPGTacticalCameraSurface(
                cameraManager: cameraVM.cameraManager,
                characterClass: selectedClass,
                rawJoints: cameraVM.rawJoints,
                isPersonDetected: cameraVM.isPersonDetected,
                isCorrectForm: cameraVM.isCorrectForm,
                repCount: vm.repCount,
                movementAmplitude: cameraVM.repAmplitude,
                comboMultiplier: cameraVM.activeCombo,
                showReticleStatusPill: false,
                isSessionPausedForOverlay: showExitAlert || scenePhase != .active
            )

            // Render incoming player damage floaters visibly on camera half
            ForEach(Array(vm.damageNumbers.filter { !$0.isBossDamage }.enumerated()), id: \.element.id) { idx, dmg in
                let xOff = CGFloat(((idx * 43) % 80) - 40)
                DamageFloater(value: dmg.value, color: Theme.danger)
                    .offset(x: xOff, y: -120)
                    .allowsHitTesting(false)
            }

            VStack(spacing: 6) {
                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(selectedClass.themeColor)
                    Text(AppLanguageManager.shared.localizedFormat("%@ = ATTACK", AppLanguageManager.shared.localized(selectedClass.primaryExercise).uppercased()))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Spacer(minLength: 6)
                    Circle()
                        .fill(cameraVM.isPersonDetected ? Theme.success : Theme.danger)
                        .frame(width: 8, height: 8)
                    Text(LocalizedStringKey(cameraVM.isPersonDetected ? "TRACKING" : "POSITION IN FRAME"))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(cameraVM.isPersonDetected ? Theme.success : Theme.warning)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(hex: "111520").opacity(0.84))
                .clipShape(Capsule())
                .padding(.horizontal, 16)

                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text("\(vm.repCount)")
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .shadow(color: .black.opacity(0.85), radius: 6, y: 2)
                        .contentTransition(.numericText())
                    Text("REPS")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                        .shadow(color: .black.opacity(0.8), radius: 4, y: 1)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.45))
                .clipShape(Capsule())

                Spacer()

                VStack(spacing: 5) {
                    HStack {
                        Text("YOUR HP")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(vm.playerHPPercent < 0.25 ? Theme.danger : .white.opacity(0.85))
                        Spacer()
                        Text("\(vm.playerHP) / \(vm.playerMaxHP)")
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                    }

                    CombatHealthBarView(
                        currentHP: vm.playerHP,
                        maxHP: max(1, vm.playerMaxHP),
                        colors: vm.playerHPPercent < 0.25
                            ? [Theme.danger, Theme.warning]
                            : [selectedClass.themeColor, Theme.mossBright],
                        height: 14,
                        showCriticalPulse: vm.playerHPPercent < 0.25
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, max(geo.safeAreaInsets.bottom + 8, 14))
                .background(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.9)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: – Custom Flee Confirmation Overlay

private struct DungeonFleeOverlay: View {
    let onStay: () -> Void
    let onFlee: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()
                .onTapGesture { onStay() }

            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(Theme.danger.opacity(0.14))
                        .frame(width: 82, height: 82)
                        .overlay(Circle().stroke(Theme.danger.opacity(0.4), lineWidth: 1.5))
                    Image(systemName: "figure.run")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(Theme.danger)
                }

                VStack(spacing: 8) {
                    Text("FLEE THE DUNGEON?")
                        .font(.system(size: 20, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)

                    Text("Abandoning now forfeits your dungeon loot and wave rewards.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 12) {
                    Button(action: onStay) {
                        HStack(spacing: 8) {
                            Image(systemName: "shield.fill")
                            Text("STAY & FIGHT")
                        }
                    }
                    .buttonStyle(TavernMossButtonStyle(colors: [Theme.mossBright, Theme.mossDark], accent: Theme.kingdomGold))

                    Button("FLEE IN SHAME", action: onFlee)
                        .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                }
            }
            .tavernCard(cornerRadius: 24, padding: 26, accentColor: Theme.danger, showMoss: false)
            .padding(.horizontal, 26)
            .readableContainer(maxWidth: 460)
            .scaleEffect(appear ? 1 : 0.92)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) { appear = true }
        }
    }
}

// MARK: – Wave Clear View

private struct DungeonWaveClearView: View {
    let wave: Int
    @ObservedObject var vm: DungeonVM
    let onFlee: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var nextBoss: DungeonBoss {
        let char = FirebaseService.shared.currentCharacter
        return DungeonBoss.wave(wave + 1, charLevel: char?.level ?? 1, combatPower: char?.combatPower ?? 100)
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .trainingRuins, isAnimated: false)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(Theme.success)

                        Text("WAVE \(wave) CLEARED!")
                            .font(.system(size: 24, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.success)

                        Text("You performed \(vm.repCount) reps this wave · \(vm.totalSessionReps) total")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.top, 36)

                    VStack(spacing: 8) {
                        Text("HP REMAINING")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)
                        CombatHealthBarView(
                            currentHP: vm.playerHP,
                            maxHP: max(1, vm.playerMaxHP),
                            colors: [Theme.success, Theme.mossBright],
                            height: 10
                        )
                        Text("\(vm.playerHP) / \(vm.playerMaxHP) HP (+25% heal next wave)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.success)
                            .monospacedDigit()
                    }
                    .tavernCard(cornerRadius: 16, padding: 14, accentColor: Theme.success, showMoss: false)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("NEXT WAVE")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)

                        HStack(spacing: 14) {
                            Image(nextBoss.imageName)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 70, height: 70)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(nextBoss.color.opacity(0.6), lineWidth: 1.5))

                            VStack(alignment: .leading, spacing: 5) {
                                Text(LocalizedStringKey(nextBoss.name))
                                    .textCase(.uppercase)
                                    .font(.system(size: 15, weight: .black, design: .monospaced))
                                    .foregroundStyle(nextBoss.color)
                                Text(LocalizedStringKey(nextBoss.subtitle))
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.textSecondary)
                                Text("\(nextBoss.maxHP) HP")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.danger)
                            }
                            Spacer()
                        }
                        .tavernCard(cornerRadius: 16, padding: 14, accentColor: nextBoss.color, showMoss: false)
                    }

                    VStack(spacing: 12) {
                        Button(action: {
                            HapticManager.medium()
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) { vm.advanceWave() }
                        }) {
                            HStack(spacing: 8) {
                                Text("CONTINUE TO WAVE \(wave + 1)")
                                Image(systemName: "chevron.right")
                            }
                        }
                        .buttonStyle(KingdomGoldButtonStyle())

                        Button("Flee Dungeon", action: onFlee)
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                    }
                    .padding(.bottom, 36)
                }
                .padding(.horizontal, 20)
                .readableContainer()
                .opacity(appear ? 1 : 0)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) { appear = true }
        }
    }
}

// MARK: – Victory View

private struct DungeonVictoryView: View {
    @ObservedObject var vm: DungeonVM
    let selectedClass: CharacterClass
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var chestAnimStart: TimeInterval = 0
    @State private var chestAnimPhase: BossChestPhase = .dropping
    @State private var chestOpen: Bool = false
    @State private var showLootCard: Bool = false
    @State private var sharePayload: RPGShareCardPayload? = nil
    @State private var chestSparkToken: Int = 0
    @State private var chestSparkTier: ChestSparkTier = .tapCrack

    private func dungeonChestPose(at now: TimeInterval) -> ClashChestPose {
        guard !reduceMotion else { return .rest }
        let elapsed = max(0, now - chestAnimStart)
        switch chestAnimPhase {
        case .dropping:      return ClashChestMotionCurve.dropTransform(progress: elapsed / 0.65)
        case .chargingOpen:  return ClashChestMotionCurve.chargeRumbleTransform(progress: elapsed / 0.38)
        case .revealingCard: return ClashChestMotionCurve.openPopTransform(progress: elapsed / 0.45)
        default:             return .rest
        }
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .clanHall, isAnimated: false)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    VStack(spacing: 6) {
                        Text("DUNGEON CONQUERED!")
                            .font(.system(size: 24, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright)
                        Text("All 3 waves defeated · \(vm.totalSessionReps) total reps")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.top, 26)
                    .opacity(showLootCard ? 1 : 0)

                    TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion || chestAnimPhase == .revealed)) { timeline in
                        let pose = dungeonChestPose(at: timeline.date.timeIntervalSinceReferenceDate)
                        let seamGlow: Double = chestOpen ? 0.42 : (chestAnimPhase == .chargingOpen ? 0.78 : 0.0)

                        ZStack {
                            RarityPixelChestView(
                                rarity: vm.droppedLoot?.rarity ?? .common,
                                stage: chestOpen ? .open : (chestSparkToken > 0 ? .cracked : .closed),
                                size: 146,
                                shakeAngle: pose.angleDegrees,
                                scaleX: pose.scaleX,
                                scaleY: pose.scaleY,
                                offsetX: pose.offsetX,
                                offsetY: pose.offsetY,
                                seamGlowIntensity: seamGlow
                            )

                            ChestTapSparkBurstView(
                                rarity: vm.droppedLoot?.rarity ?? .common,
                                burstToken: chestSparkToken,
                                burstTier: chestSparkTier
                            )
                            .frame(width: 290, height: 290)

                            if chestOpen && !reduceMotion {
                                GoldCoinParticleEmitter(count: 14)
                                    .frame(width: 140, height: 140)
                            }
                        }
                    }
                    .frame(height: 196)

                    if showLootCard {
                        Image(BossLootChestSpec.catPresenterAsset(rarity: vm.droppedLoot?.rarity ?? .common))
                            .resizable()
                            .scaledToFit()
                            .frame(height: 132)
                            .shadow(color: Color.black.opacity(0.55), radius: 8, y: 5)
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }

                    HStack(spacing: 14) {
                        rewardCard(value: "+\(vm.xpEarned)", label: "XP", icon: "star.fill", color: Theme.success)
                        rewardCard(value: "+\(vm.goldEarned)", label: "GOLD", icon: Theme.goldCoinIcon, color: Theme.kingdomGoldBright)
                    }
                    .opacity(showLootCard ? 1 : 0)

                    if let loot = vm.droppedLoot {
                        VStack(spacing: 8) {
                            Text("LOOT SECURED")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .tracking(2)

                            HolographicLootCard(loot: loot)
                        }
                        .opacity(showLootCard ? 1 : 0)
                    }

                    VStack(spacing: 12) {
                        Button(action: {
                            let char = FirebaseService.shared.currentCharacter
                            let localizedClass = AppLanguageManager.shared.localized(selectedClass.rawValue)
                            sharePayload = RPGShareCardPayload(
                                headline: "DUNGEON CONQUEROR",
                                subtitle: AppLanguageManager.shared.localizedFormat("3 Waves Cleared · %@", localizedClass),
                                heroName: char?.username ?? "Hero",
                                heroClass: selectedClass,
                                level: char?.level ?? 1,
                                metricValue: "\(vm.totalSessionReps)",
                                metricLabel: "TOTAL DUNGEON REPS",
                                funComparison: vm.droppedLoot.map {
                                    AppLanguageManager.shared.localizedFormat("Looted %@!", AppLanguageManager.shared.localized($0.name))
                                } ?? AppLanguageManager.shared.localized("Cleared all 3 Guardian Waves"),
                                xpGained: vm.xpEarned,
                                goldGained: vm.goldEarned,
                                streakDays: char?.unwrappedStreak ?? 1
                            )
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                Text("SHARE VICTORY CARD")
                            }
                        }
                        .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, biome: .royalKingdom))

                        Button("CLAIM REWARDS & EXIT", action: onExit)
                            .buttonStyle(KingdomGoldButtonStyle())
                    }
                    .padding(.bottom, 32)
                    .opacity(showLootCard ? 1 : 0)
                    .allowsHitTesting(showLootCard)
                    .disabled(!showLootCard)
                }
                .padding(.horizontal, 22)
                .readableContainer(maxWidth: 500)
            }
        }
        .task {
            HapticManager.success()
            if reduceMotion {
                chestAnimPhase = .revealed
                chestOpen = true
                showLootCard = true
                return
            }

            // 1. Parabolic Clash-style drop & heavy landing slam
            chestAnimStart = Date().timeIntervalSinceReferenceDate
            chestAnimPhase = .dropping
            try? await Task.sleep(for: .milliseconds(360))
            guard !Task.isCancelled else { return }
            HapticManager.heavy()
            try? await Task.sleep(for: .milliseconds(290))
            guard !Task.isCancelled else { return }

            // 2. Escalating high-frequency charge rumble + first rarity spark crack
            chestAnimStart = Date().timeIntervalSinceReferenceDate
            chestAnimPhase = .chargingOpen
            chestSparkTier = .tapCrack
            chestSparkToken += 1
            HapticManager.medium()
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled else { return }

            // 3. Explosive lid pop + 34 rarity sparks
            chestAnimStart = Date().timeIntervalSinceReferenceDate
            chestAnimPhase = .revealingCard
            chestSparkTier = .finalOpen
            chestSparkToken += 1
            HapticManager.heavy()
            withAnimation(Theme.Motion.celebration) {
                chestOpen = true
            }
            try? await Task.sleep(for: .milliseconds(460))
            guard !Task.isCancelled else { return }
            chestAnimPhase = .revealed
            withAnimation(Theme.Motion.snappy) {
                showLootCard = true
            }
        }
        .sheet(item: $sharePayload) { payload in
            RPGShareReceiptSheet(payload: payload)
        }
    }

    @ViewBuilder
    private func rewardCard(value: String, label: String, icon: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 20, weight: .black, design: .monospaced))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text(LocalizedStringKey(label))
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .royalCard(cornerRadius: 16, padding: 18, accentColor: color)
    }
}

// MARK: – Defeat View

private struct DungeonDefeatView: View {
    let onExit: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var body: some View {
        ZStack {
            Color(hex: "110305").ignoresSafeArea()
            RadialGradient(colors: [Theme.danger.opacity(0.2), Color.clear], center: .center, startRadius: 0, endRadius: 250)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "xmark.shield.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Theme.danger)
                    .scaleEffect(appear ? 1 : 0.85)

                VStack(spacing: 8) {
                    Text("YOU DIED")
                        .font(.system(size: 32, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.danger)
                    Text("The dungeon has claimed your life.\nTrain harder and return when ready.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }

                Spacer()

                Button("RETREAT & RECOVER", action: onExit)
                    .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 44)
            }
            .opacity(appear ? 1 : 0)
            .readableContainer(maxWidth: 460)
        }
        .onAppear {
            HapticManager.warning()
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) { appear = true }
        }
    }
}

// MARK: - Interactive Treasure Chest & Loot Helpers

struct InteractiveTreasureChest: View {
    let isOpen: Bool
    let rotation: Double
    var rarity: ItemRarity = .legendary

    var body: some View {
        RarityPixelChestView(
            rarity: rarity,
            stage: isOpen ? .open : .closed,
            size: 140,
            shakeAngle: rotation
        )
    }
}

struct MagicRuneCircle: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotationAngle: Double = 0.0

    var body: some View {
        ZStack {
            Circle()
                .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round, dash: [8, 12]))
                .foregroundStyle(Theme.kingdomGold.opacity(0.45))
                .frame(width: 185, height: 185)
                .rotationEffect(.degrees(rotationAngle))

            Circle()
                .stroke(style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round, dash: [4, 6]))
                .foregroundStyle(Theme.kingdomGoldBright.opacity(0.32))
                .frame(width: 145, height: 145)
                .rotationEffect(.degrees(-rotationAngle * 1.4))
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 8.0).repeatForever(autoreverses: false)) {
                rotationAngle = 360.0
            }
        }
    }
}

struct GoldCoinParticleEmitter: View {
    let count: Int
    @State private var particles: [CoinParticle] = []

    struct CoinParticle: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var scale: CGFloat
        var opacity: Double
        var rotation: Double
    }

    var body: some View {
        ZStack {
            ForEach(particles) { p in
                Image(systemName: Theme.goldCoinIcon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.kingdomGoldBright)
                    .scaleEffect(p.scale)
                    .opacity(p.opacity)
                    .rotationEffect(.degrees(p.rotation))
                    .offset(x: p.x, y: p.y)
            }
        }
        .onAppear {
            triggerExplosion()
        }
    }

    private func triggerExplosion() {
        particles = (0..<count).map { _ in
            CoinParticle(x: 0, y: 0, scale: 0.4, opacity: 1.0, rotation: Double.random(in: 0...360))
        }

        for i in particles.indices {
            let angle = Double(i) / Double(max(1, count)) * (2 * .pi) + Double.random(in: -0.25...0.25)
            let speed = Double.random(in: 45...120)
            let targetX = CGFloat(cos(angle) * speed)
            let targetY = CGFloat(sin(angle) * speed - Double.random(in: 20...65))

            withAnimation(.easeOut(duration: 1.0)) {
                particles[i].x = targetX
                particles[i].y = targetY
                particles[i].scale = CGFloat.random(in: 0.85...1.25)
                particles[i].rotation += Double.random(in: 180...540)
            }
            withAnimation(.easeOut(duration: 0.5).delay(0.5)) {
                particles[i].opacity = 0.0
            }
        }
    }
}

struct HolographicLootCard: View {
    let loot: EquipmentItem

    var body: some View {
        HStack(spacing: 14) {
            ItemIconView(item: loot, fallbackIcon: "shield.fill")
                .frame(width: 54, height: 54)
                .foregroundStyle(loot.rarity.color)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(loot.rarity.color.opacity(0.65), lineWidth: 1.5)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(loot.name))
                    .textCase(.uppercase)
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(loot.rarity.color)
                Text("\(AppLanguageManager.shared.localized(loot.rarity.rawValue).uppercased()) · \(AppLanguageManager.shared.localized(loot.slot.rawValue).uppercased())")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
        .royalCard(cornerRadius: 16, padding: 14, accentColor: loot.rarity.color)
        .overlay {
            RoyalSheenOverlay(cornerRadius: 16, ambientPeriodSeconds: 3.2)
        }
    }
}

private struct DamageFloater: View {
    let value: Int
    let color: Color
    @State private var offset: CGFloat = 0
    @State private var opacity: Double = 1

    var body: some View {
        Text(value < 0 ? "\(value)" : "+\(value)")
            .font(.system(size: 22, weight: .black, design: .monospaced))
            .foregroundStyle(color)
            .offset(y: offset)
            .opacity(opacity)
            .onAppear {
                withAnimation(.easeOut(duration: 1.1)) {
                    offset = -56
                    opacity = 0
                }
            }
    }
}
