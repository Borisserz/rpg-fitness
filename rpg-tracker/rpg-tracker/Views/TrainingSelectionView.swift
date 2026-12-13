import SwiftUI

struct TrainingSelectionView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("training_rep_goal") private var targetRepsGoal: Int = 20
    @State private var selectedClassForTraining: CharacterClass? = nil
    @State private var chosenExerciseClass: CharacterClass? = nil

    private var safeGoal: Int {
        min(50, max(10, targetRepsGoal))
    }

    private var activeHeroClass: CharacterClass {
        chosenExerciseClass ?? firebaseService.currentCharacter?.selectedClass ?? .archer
    }

    var body: some View {
        ZStack {
            // MainHubView already renders AnimatedBackgroundView(.trainingRuins) behind this tab;
            // avoiding a nested animated backdrop prevents double 12fps + CoreMotion overhead.
            VStack(spacing: 0) {
                // Header
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            UbernaturalPulseBeacon(color: Theme.mossBright, size: 6)
                            Text("AI MOTION TRACKING")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.mossBright)
                                .tracking(1.4)
                        }

                        Text("TRAINING GROUNDS")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                        Text("Choose an exercise · Earn XP & Gold every rep")
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Spacer()

                    if let char = firebaseService.currentCharacter {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("ACTIVE")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                            Text(LocalizedStringKey(char.selectedClass.rawValue.uppercased()))
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(Theme.kingdomGoldBright)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .tavernCard(cornerRadius: 12, padding: 0, accentColor: char.selectedClass.themeColor, showMoss: false)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 16)
                .readableContainer()
                .uberEntrance(index: 0, offsetY: 10)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        // Tactile Detent Dial for Target Reps + Color-Matched Exercise GO Launcher
                        VStack(spacing: 12) {
                            HStack(spacing: 12) {
                                RPGDetentKnob(
                                    value: $targetRepsGoal,
                                    range: 10...50,
                                    step: 5,
                                    accentColor: activeHeroClass.themeColor,
                                    size: 50,
                                    accessibilityLabel: "Session Rep Target"
                                )

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("SESSION TARGET")
                                        .font(.system(size: 10, weight: .black, design: .monospaced))
                                        .foregroundStyle(Theme.textMuted)
                                        .tracking(1.1)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)

                                    let budget = FirebaseService.shared.remainingDailyWorkoutBudget()
                                    let localRemaining = max(0, CameraTrackingVM.freeTrainingDailyCapPublic - CameraTrackingVM.freeTrainingRepsUsedToday())
                                    let remainingRewardReps = min(localRemaining, budget.reps)
                                    let rewardableReps = min(safeGoal, remainingRewardReps)
                                    if rewardableReps > 0 && (budget.xp > 0 || budget.gold > 0) {
                                        let previewXP = min(budget.xp, 10 + rewardableReps * 6)
                                        let previewGold = min(budget.gold, 3 + Int(Double(rewardableReps) * 1.5))
                                        Text(String(format: AppLanguageManager.shared.localized("+%d XP · +%d G"), previewXP, previewGold))
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(Theme.kingdomGoldBright)
                                            .monospacedDigit()
                                            .contentTransition(.numericText())
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    } else {
                                        Text("Daily XP/Gold cap reached (50/50) — Practice Mode")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(Theme.warning)
                                            .lineLimit(2)
                                    }
                                }
                                .layoutPriority(1)

                                Spacer(minLength: 4)

                                // Redesigned Exercise-Color-Matched Sculpted GO Launch Button (NO magic wand!)
                                Button {
                                    HapticManager.medium()
                                    FitRPGAudioEngine.shared.play(.uiEquipClank)
                                    selectedClassForTraining = activeHeroClass
                                } label: {
                                    HStack(spacing: 6) {
                                        Text("GO")
                                            .font(.system(size: 15, weight: .black, design: .rounded))
                                            .tracking(1.0)
                                            .lineLimit(1)
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 11, weight: .black))
                                    }
                                    .foregroundStyle(activeHeroClass.contrastingForeground)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 13)
                                    .background(
                                        LinearGradient(
                                            colors: activeHeroClass.gradientColors,
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(
                                                LinearGradient(
                                                    colors: [Color.white.opacity(0.65), activeHeroClass.themeColor.opacity(0.2)],
                                                    startPoint: .top,
                                                    endPoint: .bottom
                                                ),
                                                lineWidth: 1.4
                                            )
                                    )
                                    .shadow(color: activeHeroClass.themeColor.opacity(0.52), radius: 10, y: 4)
                                    .frame(minHeight: 44)
                                }
                                .buttonStyle(TactileButtonStyle())
                                .fixedSize(horizontal: true, vertical: false)
                                .animation(reduceMotion ? nil : Theme.Motion.snappy, value: activeHeroClass)
                            }

                            // Accessible - / + Rep Target Stepper
                            HStack(spacing: 8) {
                                Button {
                                    let next = max(10, safeGoal - 5)
                                    if next != targetRepsGoal {
                                        targetRepsGoal = next
                                        HapticManager.selection()
                                        FitRPGAudioEngine.shared.play(.uiTap)
                                    }
                                } label: {
                                    Image(systemName: "minus")
                                        .font(.system(size: 13, weight: .black))
                                        .foregroundStyle(safeGoal <= 10 ? Theme.textMuted : Theme.textPrimary)
                                        .frame(width: 34, height: 34)
                                        .background(Theme.royalObsidian.opacity(0.85))
                                        .clipShape(Circle())
                                        .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(TactileButtonStyle(withHaptic: false))
                                .disabled(safeGoal <= 10)
                                .accessibilityLabel("Decrease rep target")

                                Spacer(minLength: 4)

                                HStack(alignment: .firstTextBaseline, spacing: 5) {
                                    Text("\(safeGoal)")
                                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Theme.textPrimary)
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                    Text("REPS")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(activeHeroClass.themeColor)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }

                                Spacer(minLength: 4)

                                Button {
                                    let next = min(50, safeGoal + 5)
                                    if next != targetRepsGoal {
                                        targetRepsGoal = next
                                        HapticManager.selection()
                                        FitRPGAudioEngine.shared.play(.uiTap)
                                    }
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 13, weight: .black))
                                        .foregroundStyle(safeGoal >= 50 ? Theme.textMuted : Theme.textPrimary)
                                        .frame(width: 34, height: 34)
                                        .background(Theme.royalObsidian.opacity(0.85))
                                        .clipShape(Circle())
                                        .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(TactileButtonStyle(withHaptic: false))
                                .disabled(safeGoal >= 50)
                                .accessibilityLabel("Increase rep target")
                            }
                            .padding(.horizontal, 6)
                            .background(Color.black.opacity(0.24))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Theme.border.opacity(0.55), lineWidth: 1))

                            // Quick Exercise Color Picker Strip (syncs GO button color & exercise live!)
                            HStack(spacing: 6) {
                                ForEach(CharacterClass.allCases) { cls in
                                    let isPicked = activeHeroClass == cls
                                    Button {
                                        HapticManager.selection()
                                        switch cls {
                                        case .archer: FitRPGAudioEngine.shared.play(.classSelectArcher)
                                        case .mage: FitRPGAudioEngine.shared.play(.classSelectMage)
                                        case .swordsman: FitRPGAudioEngine.shared.play(.classSelectSwordsman)
                                        case .healer: FitRPGAudioEngine.shared.play(.classSelectHealer)
                                        }
                                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                            chosenExerciseClass = cls
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Circle()
                                                .fill(isPicked ? cls.contrastingForeground : cls.themeColor)
                                                .frame(width: 6, height: 6)
                                            Text(LocalizedStringKey(cls.primaryExercise.uppercased()))
                                                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.75)
                                        }
                                        .foregroundStyle(isPicked ? cls.contrastingForeground : Theme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule().fill(
                                                isPicked ? cls.themeColor : Color.white.opacity(0.06)
                                            )
                                        )
                                        .overlay(
                                            Capsule().stroke(
                                                isPicked ? Color.white.opacity(0.45) : cls.themeColor.opacity(0.28),
                                                lineWidth: 1
                                            )
                                        )
                                        .frame(minHeight: 44)
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(12)
                        .tavernCard(cornerRadius: 18, padding: 0, accentColor: activeHeroClass.themeColor, showMoss: false)
                        .animation(reduceMotion ? nil : Theme.Motion.snappy, value: activeHeroClass)
                        .uberEntrance(index: 1)

                        ForEach(Array(CharacterClass.allCases.enumerated()), id: \.element.id) { idx, charClass in
                            let isPrimary = activeHeroClass == charClass
                            ExerciseCard(
                                charClass: charClass,
                                isPrimary: isPrimary
                            ) {
                                HapticManager.medium()
                                FitRPGAudioEngine.shared.play(.uiEquipClank)
                                chosenExerciseClass = charClass
                                selectedClassForTraining = charClass
                            }
                            .uberEntrance(index: idx + 2)
                            .uberScrollDepth()
                        }

                        Color.clear.frame(height: 160)
                    }
                    .padding(.horizontal, 20)
                    .readableContainer()
                }
            }
        }
        .fullScreenCover(item: $selectedClassForTraining) { charClass in
            CameraTrackingView(selectedClass: charClass, targetReps: safeGoal)
        }
    }
}

struct ExerciseCard: View {
    let charClass: CharacterClass
    let isPrimary: Bool
    let action: () -> Void

    private var repMetricLabel: LocalizedStringKey {
        "+6 XP · +1.5 GOLD / REP (DAILY CAP 50)"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(charClass.themeColor.opacity(0.16))
                        .frame(width: 68, height: 68)

                    if let img = loadLocalAvatar(named: charClass.defaultAvatarName) {
                        Image(platformImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        CharacterClassGlyph(charClass: charClass, size: 26)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(
                            isPrimary ? Theme.kingdomGoldBright : charClass.themeColor.opacity(0.4),
                            lineWidth: isPrimary ? 2 : 1
                        )
                )
                .overlay(alignment: .bottomTrailing) {
                    CharacterClassGlyph(charClass: charClass, size: 12, tint: .white)
                        .frame(width: 25, height: 25)
                        .background(Circle().fill(charClass.themeColor))
                        .overlay(Circle().stroke(Theme.tavernWoodDark, lineWidth: 2))
                        .offset(x: 4, y: 4)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(LocalizedStringKey(charClass.primaryExercise.uppercased()))
                            .font(.system(size: 17, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                        if isPrimary {
                            Text("ACTIVE")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(Color(hex: "1B1206"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Theme.kingdomGoldBright)
                                .clipShape(Capsule())
                        }
                    }

                    Text(String(format: AppLanguageManager.shared.localized("%@ Path · %@"), AppLanguageManager.shared.localized(charClass.rawValue), AppLanguageManager.shared.localized(charClass.shortTitle)))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(charClass.themeColor)

                    Text(repMetricLabel)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }

                Spacer(minLength: 4)

                Image(systemName: "play.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.kingdomGoldBright)
            }
            .tavernCard(
                cornerRadius: 20,
                padding: 14,
                accentColor: isPrimary ? Theme.kingdomGold : charClass.themeColor,
                showMoss: true
            )
            .uberSheen(
                cornerRadius: 20,
                color: isPrimary ? Theme.kingdomGoldBright : charClass.themeColor,
                period: isPrimary ? 4.8 : 0
            )
        }
        .buttonStyle(TactileButtonStyle(shedMossOnPress: true))
    }
}
