import SwiftUI

struct TrainingSelectionView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @State private var selectedClassForTraining: CharacterClass? = nil
    @State private var cardsVisible: Bool = false

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .trainingRuins)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: "camera.viewfinder")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Theme.archerColor)
                            Text("AI MOTION TRACKING")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundColor(Theme.archerColor)
                                .tracking(1.6)
                        }

                        Text("TRAINING GROUNDS")
                            .font(.system(size: 25, weight: .black, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .glow(color: Theme.archerColor.opacity(0.35), radius: 10)

                        Text("Choose an exercise · Earn XP & Gold every rep")
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(Theme.textSecondary)
                    }

                    Spacer()

                    if let char = firebaseService.currentCharacter {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("ACTIVE")
                                .font(.system(size: 8, weight: .black, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                            Text(char.selectedClass.rawValue.uppercased())
                                .font(.system(size: 11, weight: .black, design: .rounded))
                                .foregroundColor(char.selectedClass.themeColor)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(ObsidianSurfaceBackground(cornerRadius: 12, accentColor: char.selectedClass.themeColor, opacity: 0.85))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 16)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        ForEach(Array(CharacterClass.allCases.enumerated()), id: \.element.id) { idx, charClass in
                            let isPrimary = firebaseService.currentCharacter?.selectedClass == charClass
                            ExerciseCard(
                                charClass: charClass,
                                isPrimary: isPrimary
                            ) {
                                HapticManager.medium()
                                selectedClassForTraining = charClass
                            }
                            .opacity(cardsVisible ? 1 : 0)
                            .offset(y: cardsVisible ? 0 : 18)
                            .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(Double(idx) * 0.06), value: cardsVisible)
                        }

                        Color.clear.frame(height: 115)
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .onAppear { cardsVisible = true }
        .fullScreenCover(item: $selectedClassForTraining) { charClass in
            CameraTrackingView(selectedClass: charClass)
        }
    }
}

struct ExerciseCard: View {
    let charClass: CharacterClass
    let isPrimary: Bool
    let action: () -> Void

    private var repMetricLabel: String {
        "+15 XP · +5 GOLD / REP"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                // Portrait + Class Emblem Badge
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
                        Image(systemName: charClass.iconName)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(charClass.themeColor)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(charClass.themeColor.opacity(isPrimary ? 0.85 : 0.35), lineWidth: isPrimary ? 2 : 1)
                )
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: charClass.iconName)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(charClass.themeColor))
                        .overlay(Circle().stroke(Theme.cardBackground, lineWidth: 2))
                        .offset(x: 4, y: 4)
                }

                // Details
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(charClass.primaryExercise.uppercased())
                            .font(.system(size: 17, weight: .black, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .lineLimit(1)

                        if isPrimary {
                            Text("ACTIVE")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(charClass.themeColor)
                                .clipShape(Capsule())
                        }
                    }

                    Text("\(charClass.rawValue) Path · \(charClass.shortTitle)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(charClass.themeColor)

                    Text(repMetricLabel)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                }

                Spacer(minLength: 4)

                Image(systemName: "play.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(
                        LinearGradient(
                            colors: charClass.gradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .glow(color: charClass.themeColor.opacity(0.45), radius: 6)
            }
            .padding(14)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: 20,
                    accentColor: charClass.themeColor,
                    opacity: isPrimary ? 0.92 : 0.82
                )
            )
            .dndBorder(color: charClass.themeColor.opacity(isPrimary ? 0.55 : 0.2), length: 12, lineWidth: 1.4)
        }
        .buttonStyle(TactileButtonStyle())
    }
}
