import SwiftUI

struct ClassStat {
    let name: String
    let baseValue: Int
    let bonus: Int
    let color: Color

    var total: Int { baseValue + bonus }
}

struct ClassSelectionView: View {
    @StateObject private var viewModel = ClassSelectionVM()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nameShakeTrigger: Int = 0
    var onSelectionComplete: () -> Void

    private let suggestedNames = ["Kaelen", "Valen", "Aldric", "Lyra", "Soren", "Theron", "Aria", "Draven"]

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    if viewModel.isSwitchingExistingCharacter {
                        HStack {
                            Spacer()
                            RPGCloseButton(action: { dismiss() }, biome: .tavernMoss)
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                    }

                    // Header
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.caption)
                                .foregroundColor(viewModel.selectedClass.themeColor)
                            Text("GUILD REGISTRY")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .tracking(2.0)
                                .foregroundColor(viewModel.selectedClass.themeColor)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(viewModel.selectedClass.themeColor.opacity(0.14))
                        .clipShape(Capsule())

                        Text(LocalizedStringKey(viewModel.isSwitchingExistingCharacter ? "SWITCH HERO CLASS" : "CHOOSE YOUR HERO"))
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .tracking(1.0)
                            .glow(color: viewModel.selectedClass.themeColor.opacity(0.35), radius: 10)

                        Text("Your real workouts power every strike and spell")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, viewModel.isSwitchingExistingCharacter ? 4 : 22)
                    .padding(.horizontal)

                    // Name Input Forge Plaque (only for brand-new hero creation)
                    if !viewModel.isSwitchingExistingCharacter {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("HERO NAME")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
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
                                            .font(.system(size: 12))
                                        Text("RANDOM")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    }
                                    .foregroundColor(viewModel.selectedClass.themeColor)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .frame(minHeight: 44)
                                    .background(viewModel.selectedClass.themeColor.opacity(0.14))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(TactileButtonStyle())
                            }

                            HStack(spacing: 12) {
                                Image(systemName: "person.text.rectangle.fill")
                                    .foregroundColor(viewModel.selectedClass.themeColor)
                                    .font(.system(size: 16))

                                TextField("Enter hero name...", text: $viewModel.username)
                                    .font(.system(.body, design: .rounded).weight(.semibold))
                                    .foregroundColor(Theme.textPrimary)
                                    .tint(viewModel.selectedClass.themeColor)
                                    .submitLabel(.done)

                                if !viewModel.username.isEmpty {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(Theme.success)
                                        .font(.system(size: 16))
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 14)
                            .background(
                                ObsidianSurfaceBackground(cornerRadius: 16, accentColor: viewModel.selectedClass.themeColor, opacity: 0.90, biome: .tavernMoss)
                            )
                        }
                        .padding(.horizontal, 20)
                        .keyframeAnimator(initialValue: CGFloat(0), trigger: nameShakeTrigger) { content, offset in
                            content.offset(x: reduceMotion ? 0 : offset)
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

                    // Horizontal Portrait Class Carousel
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(CharacterClass.allCases) { charClass in
                                ClassCard(
                                    charClass: charClass,
                                    isSelected: viewModel.selectedClass == charClass,
                                    action: {
                                        HapticManager.selection()
                                        withAnimation(reduceMotion ? nil : Theme.Motion.card) {
                                            viewModel.selectedClass = charClass
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                    }

                    // Class Details Plaque
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 10) {
                            Image(systemName: viewModel.selectedClass.iconName)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 38, height: 38)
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
                                    .font(.system(.title3, design: .rounded).weight(.black))
                                    .foregroundColor(Theme.textPrimary)
                                    .textCase(.uppercase)

                                Text(LocalizedStringKey(viewModel.selectedClass.shortTitle))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(viewModel.selectedClass.themeColor)
                            }

                            Spacer()

                            HStack(spacing: 6) {
                                Image(systemName: "figure.strengthtraining.traditional")
                                    .font(.system(size: 11, weight: .bold))
                                Text(LocalizedStringKey(viewModel.selectedClass.primaryExercise))
                                    .fontWeight(.black)
                                    .textCase(.uppercase)
                            }
                            .font(.system(size: 11, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(viewModel.selectedClass.themeColor.opacity(0.16))
                            .foregroundColor(viewModel.selectedClass.themeColor)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(viewModel.selectedClass.themeColor.opacity(0.45), lineWidth: 1)
                            )
                        }

                        Text(LocalizedStringKey(viewModel.selectedClass.description))
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineSpacing(4)

                        Divider().background(Theme.border)

                        // Unified base attribute profile matching Profile values
                        VStack(alignment: .leading, spacing: 11) {
                            Text("STARTING STATS · \(viewModel.selectedClass.baseCombatPower) BASE PWR")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                                .tracking(1.1)

                            ForEach(getClassStats(for: viewModel.selectedClass), id: \.name) { stat in
                                HStack(spacing: 12) {
                                    Text(LocalizedStringKey(stat.name))
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.textSecondary)
                                        .frame(width: 102, alignment: .leading)

                                    RPGAnimatedProgressBar(
                                        progress: Double(stat.bonus) / 10.0,
                                        colors: [stat.color, stat.color.opacity(0.7)],
                                        height: 7
                                    )

                                    Text("\(stat.total)")
                                        .font(.system(size: 12, weight: .black, design: .monospaced))
                                        .foregroundColor(Theme.textPrimary)
                                        .frame(width: 34, alignment: .trailing)
                                }
                            }
                        }

                        Divider().background(Theme.border)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("STARTER EQUIPMENT")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                                .tracking(1.2)

                            HStack(spacing: 12) {
                                if let weapon = viewModel.selectedWeapon {
                                    GearPreviewItem(title: "Weapon", item: weapon, fallbackIcon: viewModel.selectedClass.iconName)
                                }
                                if let armor = viewModel.selectedArmor {
                                    GearPreviewItem(title: "Armor", item: armor, fallbackIcon: "shield.fill")
                                }
                            }
                        }
                    }
                    .tavernCard(cornerRadius: 22, padding: 18, accentColor: viewModel.selectedClass.themeColor, showMoss: true)
                    .dndBorder(color: viewModel.selectedClass.themeColor.opacity(0.55), length: 14, lineWidth: 1.5, cornerRadius: 22)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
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
                            HapticManager.error()
                            nameShakeTrigger += 1
                            return
                        }
                        viewModel.confirmSelection { success in
                            if success {
                                HapticManager.success()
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
                            cornerRadius: 18,
                            textColor: .white,
                            verticalPadding: 17,
                            biome: .tavernMoss
                        )
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Theme.background)
                    )
                    .disabled(!viewModel.isSwitchingExistingCharacter && viewModel.isSubmitting)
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
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage)
        }
    }

    private func getClassStats(for cls: CharacterClass) -> [ClassStat] {
        switch cls {
        case .archer:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, bonus: 5, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, bonus: 9, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, bonus: 4, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, bonus: 6, color: Theme.healerColor)
            ]
        case .mage:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, bonus: 4, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, bonus: 6, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, bonus: 10, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, bonus: 4, color: Theme.healerColor)
            ]
        case .swordsman:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, bonus: 10, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, bonus: 4, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, bonus: 3, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, bonus: 8, color: Theme.healerColor)
            ]
        case .healer:
            return [
                ClassStat(name: "STRENGTH", baseValue: 10, bonus: 5, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", baseValue: 10, bonus: 5, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", baseValue: 10, bonus: 7, color: Theme.mageColor),
                ClassStat(name: "VITALITY", baseValue: 10, bonus: 10, color: Theme.healerColor)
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
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(charClass.themeColor.opacity(isSelected ? 0.25 : 0.12))
                        .frame(width: 82, height: 82)

                    if let img = loadLocalAvatar(named: charClass.defaultAvatarName) {
                        Image(platformImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 76, height: 76)
                            .clipShape(Circle())
                    } else {
                        Image(systemName: charClass.iconName)
                            .font(.title2)
                            .foregroundColor(charClass.themeColor)
                    }
                }
                .overlay(
                    Circle()
                        .stroke(
                            isSelected ? charClass.themeColor : Color.white.opacity(0.16),
                            lineWidth: isSelected ? 2.5 : 1
                        )
                )
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: charClass.iconName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(charClass.themeColor))
                        .overlay(Circle().stroke(Theme.cardBackground, lineWidth: 2))
                }

                VStack(spacing: 3) {
                    Text(LocalizedStringKey(charClass.rawValue))
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundColor(isSelected ? Theme.textPrimary : Theme.textSecondary)
                        .textCase(.uppercase)

                    Text(LocalizedStringKey(charClass.primaryExercise))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(charClass.themeColor)
                        .textCase(.uppercase)
                }
            }
            .frame(minWidth: 126, minHeight: 158)
            .padding(.horizontal, 4)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: 18,
                    accentColor: isSelected ? charClass.themeColor : nil,
                    opacity: isSelected ? 0.94 : 0.76,
                    biome: .tavernMoss,
                    showMoss: isSelected
                )
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .scaleEffect(reduceMotion ? 1.0 : (isSelected ? 1.04 : 0.97))
            .glow(color: isSelected ? charClass.themeColor.opacity(0.38) : .clear, radius: 10)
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
