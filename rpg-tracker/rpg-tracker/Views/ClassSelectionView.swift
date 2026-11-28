import SwiftUI

struct ClassStat {
    let name: String
    let value: Int
    let color: Color
}

struct ClassSelectionView: View {
    @StateObject private var viewModel = ClassSelectionVM()
    @Environment(\.dismiss) private var dismiss
    var onSelectionComplete: () -> Void

    private let suggestedNames = ["Kaelen", "Valen", "Aldric", "Lyra", "Soren", "Theron", "Aria", "Draven"]

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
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

                        Text("CHOOSE YOUR HERO")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .tracking(1.0)
                            .glow(color: viewModel.selectedClass.themeColor.opacity(0.35), radius: 10)

                        Text("Your real workouts power every strike and spell")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 22)
                    .padding(.horizontal)

                    // Name Input Forge Plaque
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("HERO NAME")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                                .tracking(1.4)

                            Spacer()

                            Button(action: {
                                HapticManager.selection()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    viewModel.username = suggestedNames.randomElement() ?? "Valkyrie"
                                }
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "dice.fill")
                                        .font(.system(size: 11))
                                    Text("RANDOM")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                }
                                .foregroundColor(viewModel.selectedClass.themeColor)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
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
                        .background(ObsidianSurfaceBackground(cornerRadius: 16, accentColor: viewModel.selectedClass.themeColor, opacity: 0.90))
                    }
                    .padding(.horizontal, 20)

                    // Horizontal Portrait Class Carousel
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(CharacterClass.allCases) { charClass in
                                ClassCard(
                                    charClass: charClass,
                                    isSelected: viewModel.selectedClass == charClass,
                                    action: {
                                        HapticManager.selection()
                                        withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                                            viewModel.selectedClass = charClass
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                    }

                    // Class Details Panel
                    VStack(alignment: .leading, spacing: 18) {
                        // Class Title + Active Exercise Badge
                        HStack(spacing: 10) {
                            Image(systemName: viewModel.selectedClass.iconName)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(
                                    LinearGradient(
                                        colors: viewModel.selectedClass.gradientColors,
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .glow(color: viewModel.selectedClass.themeColor.opacity(0.4), radius: 6)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(viewModel.selectedClass.rawValue.uppercased())
                                    .font(.system(.title3, design: .rounded).weight(.black))
                                    .foregroundColor(Theme.textPrimary)
                                    .tracking(0.8)

                                Text(viewModel.selectedClass.shortTitle)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(viewModel.selectedClass.themeColor)
                            }

                            Spacer()

                            HStack(spacing: 6) {
                                Image(systemName: "figure.strengthtraining.traditional")
                                    .font(.system(size: 11, weight: .bold))
                                Text(viewModel.selectedClass.primaryExercise.uppercased())
                                    .fontWeight(.black)
                            }
                            .font(.system(size: 10, design: .monospaced))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(viewModel.selectedClass.themeColor.opacity(0.16))
                            .foregroundColor(viewModel.selectedClass.themeColor)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(viewModel.selectedClass.themeColor.opacity(0.45), lineWidth: 1)
                            )
                        }

                        Text(viewModel.selectedClass.description)
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundColor(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineSpacing(4)

                        Divider()
                            .background(Theme.border)

                        // Class stats progress bars (smooth animated transitions)
                        VStack(alignment: .leading, spacing: 11) {
                            Text("CLASS ATTRIBUTES")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                                .tracking(1.2)

                            ForEach(getClassStats(for: viewModel.selectedClass), id: \.name) { stat in
                                HStack(spacing: 12) {
                                    Text(stat.name)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.textSecondary)
                                        .frame(width: 96, alignment: .leading)

                                    RPGAnimatedProgressBar(
                                        progress: Double(stat.value) / 10.0,
                                        colors: [stat.color, stat.color.opacity(0.7)],
                                        height: 7
                                    )

                                    Text("\(stat.value * 10)")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundColor(Theme.textPrimary)
                                        .frame(width: 28, alignment: .trailing)
                                }
                            }
                        }

                        Divider()
                            .background(Theme.border)

                        // Starter Gear preview with crisp artwork
                        VStack(alignment: .leading, spacing: 10) {
                            Text("STARTER EQUIPMENT")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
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
                    .obsidianCard(cornerRadius: 22, padding: 18, accentColor: viewModel.selectedClass.themeColor)
                    .dndBorder(color: viewModel.selectedClass.themeColor.opacity(0.45), length: 14, lineWidth: 1.5)
                    .padding(.horizontal, 20)

                    // Confirm selection CTA
                    let isReady = !viewModel.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.isSubmitting
                    Button(action: {
                        viewModel.confirmSelection { success in
                            if success {
                                HapticManager.success()
                                onSelectionComplete()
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
                                Text("CREATE HERO & ENTER")
                                    .tracking(1.4)
                            }
                        }
                    }
                    .buttonStyle(
                        RPGPrimaryButtonStyle(
                            colors: isReady ? viewModel.selectedClass.gradientColors : [Color.gray.opacity(0.28), Color.gray.opacity(0.18)],
                            cornerRadius: 18,
                            textColor: isReady ? .white : Theme.textMuted,
                            verticalPadding: 17
                        )
                    )
                    .disabled(!isReady)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 34)
                }
            }
        }
        .alert(isPresented: $viewModel.showError) {
            Alert(title: Text("Error"), message: Text(viewModel.errorMessage), dismissButton: .default(Text("OK")))
        }
    }

    private func getClassStats(for cls: CharacterClass) -> [ClassStat] {
        switch cls {
        case .archer:
            return [
                ClassStat(name: "STRENGTH", value: 5, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", value: 9, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", value: 4, color: Theme.mageColor),
                ClassStat(name: "VITALITY", value: 6, color: Theme.healerColor)
            ]
        case .mage:
            return [
                ClassStat(name: "STRENGTH", value: 4, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", value: 6, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", value: 10, color: Theme.mageColor),
                ClassStat(name: "VITALITY", value: 4, color: Theme.healerColor)
            ]
        case .swordsman:
            return [
                ClassStat(name: "STRENGTH", value: 10, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", value: 4, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", value: 3, color: Theme.mageColor),
                ClassStat(name: "VITALITY", value: 8, color: Theme.healerColor)
            ]
        case .healer:
            return [
                ClassStat(name: "STRENGTH", value: 5, color: Theme.swordsmanColor),
                ClassStat(name: "DEXTERITY", value: 5, color: Theme.archerColor),
                ClassStat(name: "INTELLIGENCE", value: 7, color: Theme.mageColor),
                ClassStat(name: "VITALITY", value: 10, color: Theme.healerColor)
            ]
        }
    }
}

struct ClassCard: View {
    let charClass: CharacterClass
    let isSelected: Bool
    let action: () -> Void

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
                            isSelected ? charClass.themeColor : Color.white.opacity(0.12),
                            lineWidth: isSelected ? 2.5 : 1
                        )
                )
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: charClass.iconName)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(charClass.themeColor))
                        .overlay(Circle().stroke(Theme.cardBackground, lineWidth: 2))
                }

                VStack(spacing: 3) {
                    Text(charClass.rawValue.uppercased())
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundColor(isSelected ? Theme.textPrimary : Theme.textSecondary)

                    Text(charClass.primaryExercise.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(charClass.themeColor)
                }
            }
            .frame(width: 126, height: 158)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: 18,
                    accentColor: isSelected ? charClass.themeColor : nil,
                    opacity: isSelected ? 0.94 : 0.72
                )
            )
            .scaleEffect(isSelected ? 1.05 : 0.96)
            .glow(color: isSelected ? charClass.themeColor.opacity(0.42) : .clear, radius: 10)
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
                .frame(width: 38, height: 38)
                .background(item.rarity.color.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(item.rarity.color.opacity(0.35), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.textMuted)
                    .textCase(.uppercase)

                Text(item.name)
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
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}
