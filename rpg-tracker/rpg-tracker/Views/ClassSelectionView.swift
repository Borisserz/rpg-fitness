import SwiftUI

struct ClassStat {
    let name: String
    let baseValue: Int
    let scalingWeight: Double
    let color: Color

    var total: Int { baseValue }
    var weightTag: String {
        if scalingWeight >= 2.0 { return "×2" }
        if scalingWeight >= 1.0 { return "×1" }
        return "×0.5"
    }
}

struct ClassSelectionView: View {
    @StateObject private var viewModel = ClassSelectionVM()
    @ObservedObject private var authManager = AuthManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nameShakeTrigger: Int = 0
    @State private var isSigningOut = false
    @State private var showReturningSignIn = false
    var onSelectionComplete: () -> Void

    private let suggestedNames = ["Kaelen", "Valen", "Aldric", "Lyra", "Soren", "Theron", "Aria", "Draven"]

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if viewModel.isSwitchingExistingCharacter {
                        HStack {
                            Spacer()
                            RPGCloseButton(action: { dismiss() }, biome: .tavernMoss)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    } else if !authManager.isAnonymous {
                        HStack {
                            Spacer()
                            Button {
                                guard !isSigningOut else { return }
                                isSigningOut = true
                                HapticManager.selection()
                                Task {
                                    defer { isSigningOut = false }
                                    try? await SocialAuthService.shared.signOut()
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if isSigningOut {
                                        ProgressView()
                                            .controlSize(.mini)
                                            .tint(Theme.textSecondary)
                                    } else {
                                        Image(systemName: "rectangle.portrait.and.arrow.right")
                                            .font(.system(size: 11, weight: .bold))
                                    }
                                    Text("Switch Account")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                }
                                .foregroundStyle(Theme.textSecondary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(Theme.cardBackground.opacity(0.75))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                            }
                            .buttonStyle(TactileButtonStyle())
                            .disabled(isSigningOut)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    } else if authManager.isAnonymous {
                        HStack {
                            Spacer()
                            Button {
                                HapticManager.selection()
                                showReturningSignIn = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "person.crop.circle.badge.checkmark")
                                        .font(.system(size: 12, weight: .bold))
                                    Text("Sign In")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                }
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(Theme.cardBackground.opacity(0.82))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                            }
                            .buttonStyle(TactileButtonStyle())
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    }

                    // Header
                    VStack(spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.caption2)
                                .foregroundColor(viewModel.selectedClass.themeColor)
                            Text("GUILD REGISTRY")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .tracking(2.0)
                                .foregroundColor(viewModel.selectedClass.themeColor)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(viewModel.selectedClass.themeColor.opacity(0.14))
                        .clipShape(Capsule())

                        Text(LocalizedStringKey(viewModel.isSwitchingExistingCharacter ? "SWITCH HERO CLASS" : "CHOOSE YOUR HERO"))
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .tracking(0.8)

                        Text("Your real workouts power every strike and spell")
                            .font(.system(.caption, design: .rounded).weight(.medium))
                            .foregroundColor(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, viewModel.isSwitchingExistingCharacter ? 2 : 10)
                    .padding(.horizontal)

                    // Name Input Forge Plaque (only for brand-new hero creation)
                    if !viewModel.isSwitchingExistingCharacter {
                        let isReducedMotion = reduceMotion
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("HERO NAME")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(Theme.textSecondary)
                                    .tracking(1.4)

                                Spacer()

                                Button(action: {
                                    HapticManager.selection()
                                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                        viewModel.username = suggestedNames.randomElement() ?? "Valkyrie"
                                    }
                                }) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "dice.fill")
                                            .font(.system(size: 11))
                                        Text("RANDOM")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    }
                                    .foregroundColor(viewModel.selectedClass.themeColor)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 44)
                                    .background(viewModel.selectedClass.themeColor.opacity(0.14))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(TactileButtonStyle())
                            }

                            HStack(spacing: 10) {
                                Image(systemName: "person.text.rectangle.fill")
                                    .foregroundColor(viewModel.selectedClass.themeColor)
                                    .font(.system(size: 15))

                                TextField("Enter hero name...", text: Binding(
                                    get: { viewModel.username },
                                    set: {
                                        if $0.count <= 18 { viewModel.username = $0 }
                                        if viewModel.showError { viewModel.showError = false }
                                    }
                                ))
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    .foregroundColor(Theme.textPrimary)
                                    .tint(viewModel.selectedClass.themeColor)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                                    .submitLabel(.done)

                                Text("\(viewModel.username.count)/18")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundColor(Theme.textMuted)
                                    .monospacedDigit()

                                if !viewModel.username.isEmpty {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(Theme.success)
                                        .font(.system(size: 15))
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(
                                ObsidianSurfaceBackground(cornerRadius: 14, accentColor: viewModel.selectedClass.themeColor, opacity: 0.90, biome: .combatObsidian, showMoss: false)
                            )
                        }
                        .padding(.horizontal, 20)
                        .keyframeAnimator(initialValue: CGFloat(0), trigger: nameShakeTrigger) { content, offset in
                            content.offset(x: isReducedMotion ? 0 : offset)
                        } keyframes: { _ in
                            KeyframeTrack {
                                LinearKeyframe(-8, duration: 0.05)
                                LinearKeyframe(8, duration: 0.05)
                                LinearKeyframe(-5, duration: 0.05)
                                LinearKeyframe(3, duration: 0.05)
                                LinearKeyframe(0, duration: 0.04)
                            }
                        }
                    }

                    // 4-Up Class Selector Grid (all 4 classes visible & reachable in 1 tap)
                    HStack(spacing: 8) {
                        ForEach(CharacterClass.allCases) { charClass in
                            ClassCard(
                                charClass: charClass,
                                isSelected: viewModel.selectedClass == charClass,
                                action: {
                                    HapticManager.selection()
                                    switch charClass {
                                    case .archer: FitRPGAudioEngine.shared.play(.classSelectArcher)
                                    case .mage: FitRPGAudioEngine.shared.play(.classSelectMage)
                                    case .swordsman: FitRPGAudioEngine.shared.play(.classSelectSwordsman)
                                    case .healer: FitRPGAudioEngine.shared.play(.classSelectHealer)
                                    }
                                    withAnimation(reduceMotion ? nil : Theme.Motion.card) {
                                        viewModel.selectedClass = charClass
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 20)

                    // Class Details Plaque
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            Image(systemName: viewModel.selectedClass.iconName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 34, height: 34)
                                .background(
                                    LinearGradient(
                                        colors: viewModel.selectedClass.gradientColors,
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(LocalizedStringKey(viewModel.selectedClass.rawValue))
                                    .font(.system(.headline, design: .rounded).weight(.black))
                                    .foregroundColor(Theme.textPrimary)
                                    .textCase(.uppercase)

                                Text(LocalizedStringKey(viewModel.selectedClass.shortTitle))
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(viewModel.selectedClass.themeColor)
                            }

                            Spacer()

                            HStack(spacing: 5) {
                                Image(systemName: "figure.strengthtraining.traditional")
                                    .font(.system(size: 10, weight: .bold))
                                Text(LocalizedStringKey(viewModel.selectedClass.primaryExercise))
                                    .fontWeight(.black)
                                    .textCase(.uppercase)
                            }
                            .font(.system(size: 10, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(viewModel.selectedClass.themeColor.opacity(0.16))
                            .foregroundColor(viewModel.selectedClass.themeColor)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(viewModel.selectedClass.themeColor.opacity(0.45), lineWidth: 1)
                            )
                        }

                        Text(LocalizedStringKey(viewModel.selectedClass.description))
                            .font(.system(.footnote, design: .rounded))
                            .foregroundColor(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineSpacing(2)

                        Divider().background(Theme.border)

                        // Unified base attribute profile matching Profile values
                        VStack(alignment: .leading, spacing: 7) {
                            Text("STARTING STATS · \(viewModel.selectedClass.baseCombatPower) BASE PWR")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                                .tracking(1.1)

                            ForEach(getClassStats(for: viewModel.selectedClass), id: \.name) { stat in
                                HStack(spacing: 10) {
                                    Text(LocalizedStringKey(stat.name))
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.textSecondary)
                                        .frame(width: 96, alignment: .leading)

                                    RPGAnimatedProgressBar(
                                        progress: min(1.0, stat.scalingWeight / 2.0),
                                        colors: [stat.color, stat.color.opacity(0.7)],
                                        height: 6
                                    )

                                    Text("\(stat.total) · \(stat.weightTag)")
                                        .font(.system(size: 10, weight: .black, design: .monospaced))
                                        .foregroundColor(stat.scalingWeight >= 2.0 ? stat.color : Theme.textPrimary)
                                        .frame(width: 56, alignment: .trailing)
                                }
                            }
                        }

                        Divider().background(Theme.border)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("STARTER EQUIPMENT")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                                .tracking(1.2)

                            HStack(spacing: 10) {
                                if let weapon = viewModel.selectedWeapon {
                                    GearPreviewItem(title: "Weapon", item: weapon, fallbackIcon: viewModel.selectedClass.iconName)
                                }
                                if let armor = viewModel.selectedArmor {
                                    GearPreviewItem(title: "Armor", item: armor, fallbackIcon: "shield.fill")
                                }
                            }
                        }
                    }
                    .modifier(GlassmorphicCard(cornerRadius: 20, padding: 14, accentColor: viewModel.selectedClass.themeColor, biome: .combatObsidian, showMoss: false))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(viewModel.selectedClass.themeColor.opacity(0.32), lineWidth: 1)
                    )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
                .readableContainer()
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                let isReady = viewModel.isSwitchingExistingCharacter || (!viewModel.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.isSubmitting)
                VStack(spacing: 8) {
                    if viewModel.showError, !viewModel.errorMessage.isEmpty {
                        Text(viewModel.errorMessage)
                            .font(.system(.caption, design: .rounded).weight(.semibold))
                            .foregroundColor(Theme.danger)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.danger.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Button(action: {
                        if !isReady {
                            if !viewModel.isSubmitting {
                                viewModel.errorMessage = AppLanguageManager.shared.localized("Please enter a hero name")
                                viewModel.showError = true
                            }
                            HapticManager.error()
                            FitRPGAudioEngine.shared.play(.uiErrorSoft)
                            nameShakeTrigger += 1
                            return
                        }
                        viewModel.confirmSelection { success in
                            if success {
                                HapticManager.success()
                                FitRPGAudioEngine.shared.play(.levelUpFanfare)
                                onSelectionComplete()
                                if viewModel.isSwitchingExistingCharacter {
                                    dismiss()
                                }
                            }
                        }
                    }) {
                        HStack(spacing: 10) {
                            if viewModel.isSubmitting {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                Image(systemName: viewModel.selectedClass.iconName)
                                    .font(.system(size: 16, weight: .bold))
                                Text(LocalizedStringKey(viewModel.isSwitchingExistingCharacter ? "CONFIRM CLASS" : "CREATE HERO & ENTER"))
                                    .tracking(1.3)
                            }
                        }
                    }
                    .buttonStyle(
                        RPGPrimaryButtonStyle(
                            colors: viewModel.selectedClass.gradientColors,
                            cornerRadius: 16,
                            textColor: viewModel.selectedClass.contrastingForeground,
                            verticalPadding: 15,
                            biome: .tavernMoss,
                            withMoss: false
                        )
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Theme.background)
                    )
                    .disabled(viewModel.isSubmitting)
                    .opacity(isReady ? 1.0 : 0.78)
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 12)
                .background(
                    LinearGradient(
                        colors: [
                            Theme.background.opacity(0.0),
                            Theme.background.opacity(0.95),
                            Theme.background
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea(edges: .bottom)
                )
                .readableContainer()
            }
        }
        .sheet(isPresented: $showReturningSignIn) {
            ReturningHeroSignInSheet {
                showReturningSignIn = false
                onSelectionComplete()
            }
        }
    }

    /// Honest starting attributes (10/10/10/10) paired with each class's real `Character.combatPower` scaling weights.
    private func getClassStats(for cls: CharacterClass) -> [ClassStat] {
        switch cls {
        case .archer:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, scalingWeight: 1.0, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, scalingWeight: 2.0, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, scalingWeight: 0.5, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, scalingWeight: 0.5, color: Theme.healerColor)
            ]
        case .mage:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, scalingWeight: 0.5, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, scalingWeight: 0.5, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, scalingWeight: 2.0, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, scalingWeight: 1.0, color: Theme.healerColor)
            ]
        case .swordsman:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, scalingWeight: 2.0, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, scalingWeight: 0.5, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, scalingWeight: 0.5, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, scalingWeight: 1.0, color: Theme.healerColor)
            ]
        case .healer:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, scalingWeight: 0.5, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, scalingWeight: 0.5, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, scalingWeight: 1.0, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, scalingWeight: 2.0, color: Theme.healerColor)
            ]
        }
    }
}

struct ClassCard: View {
    let charClass: CharacterClass
    let isSelected: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(charClass.themeColor.opacity(isSelected ? 0.24 : 0.10))
                        .frame(width: 54, height: 54)

                    if let img = loadLocalAvatar(named: charClass.defaultAvatarName) {
                        Image(platformImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 50, height: 50)
                            .clipShape(Circle())
                    } else {
                        CharacterClassGlyph(charClass: charClass, size: 20)
                    }
                }
                .overlay(
                    Circle()
                        .stroke(
                            isSelected ? charClass.themeColor : Color.white.opacity(0.16),
                            lineWidth: isSelected ? 2.0 : 1
                        )
                )
                .overlay(alignment: .bottomTrailing) {
                    CharacterClassGlyph(charClass: charClass, size: 10, tint: .white)
                        .frame(width: 19, height: 19)
                        .background(Circle().fill(charClass.themeColor))
                        .overlay(Circle().stroke(Theme.cardBackground, lineWidth: 1.5))
                }

                VStack(spacing: 2) {
                    Text(LocalizedStringKey(charClass.rawValue))
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundColor(isSelected ? Theme.textPrimary : Theme.textSecondary)
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text(LocalizedStringKey(charClass.primaryExercise))
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(charClass.themeColor)
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: 16,
                    accentColor: isSelected ? charClass.themeColor : nil,
                    opacity: isSelected ? 0.94 : 0.78,
                    biome: .combatObsidian,
                    showMoss: false
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        isSelected ? charClass.themeColor.opacity(0.75) : Color.white.opacity(0.10),
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(reduceMotion ? 1.0 : (isSelected ? 1.03 : 0.98))
            .glow(color: isSelected ? charClass.themeColor.opacity(0.32) : .clear, radius: 8)
        }
        .buttonStyle(TactileButtonStyle())
    }
}

struct GearPreviewItem: View {
    let title: String
    let item: EquipmentItem
    let fallbackIcon: String

    var body: some View {
        HStack(spacing: 10) {
            ItemIconView(item: item, fallbackIcon: fallbackIcon)
                .frame(width: 40, height: 40)
                .background(item.rarity.color.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(item.rarity.color.opacity(0.35), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(title))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.textMuted)
                    .textCase(.uppercase)

                Text(LocalizedStringKey(item.name))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }
}
