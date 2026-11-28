import SwiftUI

struct ConstellationNode: Identifiable, Hashable {
    let id: String
    let name: String
    let stat: String // "STR", "DEX", "INT", "VIT"
    let x: CGFloat
    let y: CGFloat
    let description: String
    let index: Int
}

struct TwinklingStar: Identifiable {
    let id = UUID()
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let speed: Double
}

struct ConstellationSkillTreeView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Environment(\.dismiss) private var dismiss

    @State private var selectedNode: ConstellationNode? = nil
    @State private var pulseScale: CGFloat = 1.0
    @State private var dashPhase: CGFloat = 0.0
    @State private var twinkle = false
    @State private var isUpgrading = false
    @State private var backgroundStars: [TwinklingStar] = []

    private var character: Character {
        firebaseService.currentCharacter ?? Character(id: "local", username: "Hero", selectedClass: .swordsman)
    }

    private var activeClassColor: Color {
        character.selectedClass.themeColor
    }

    private var nodes: [ConstellationNode] {
        let prefix = character.selectedClass.rawValue
        switch character.selectedClass {
        case .archer:
            return [
                ConstellationNode(id: "\(prefix)_0", name: "Root Core", stat: "DEX", x: 0, y: 100, description: "Celestial core of the Archer's Path. Unlocks initial attributes.", index: 0),
                ConstellationNode(id: "\(prefix)_1", name: "Flex String", stat: "DEX", x: -60, y: 40, description: "Increases Dexterity for higher accuracy and speed. +1 DEX.", index: 1),
                ConstellationNode(id: "\(prefix)_2", name: "Wind Shear", stat: "DEX", x: -110, y: -20, description: "Ultimate velocity. Arrows cut through wind resistance. +1 DEX.", index: 2),
                ConstellationNode(id: "\(prefix)_3", name: "Iron Grip", stat: "STR", x: 60, y: 40, description: "Strengthens draw weight for armor penetration. +1 STR.", index: 3),
                ConstellationNode(id: "\(prefix)_4", name: "Heavy Arrow", stat: "STR", x: 110, y: -20, description: "Devastating kinetic impact. Explodes on target shield. +1 STR.", index: 4),
                ConstellationNode(id: "\(prefix)_5", name: "Starlight Sight", stat: "VIT", x: 0, y: -20, description: "Sharpened focus and health. Grants permanent vitality. +1 VIT.", index: 5),
                ConstellationNode(id: "\(prefix)_6", name: "Phoenix Arrow", stat: "INT", x: 0, y: -100, description: "Enchant arrows with holy fire. Grants bonus magic intelligence. +1 INT.", index: 6)
            ]
        case .mage:
            return [
                ConstellationNode(id: "\(prefix)_0", name: "Staff Base", stat: "INT", x: 0, y: 110, description: "The base of magical alignment. Anchor for celestial power.", index: 0),
                ConstellationNode(id: "\(prefix)_1", name: "Focus Gem", stat: "INT", x: 0, y: 40, description: "Amplifies magical focus and spell power. +1 INT.", index: 1),
                ConstellationNode(id: "\(prefix)_2", name: "Mana Ring", stat: "INT", x: 0, y: -30, description: "Deep reserve of celestial energy for quick castings. +1 INT.", index: 2),
                ConstellationNode(id: "\(prefix)_3", name: "Runic Shield", stat: "VIT", x: -50, y: 10, description: "Enchanted defensive ward that absorbs incoming physical hits. +1 VIT.", index: 3),
                ConstellationNode(id: "\(prefix)_4", name: "Swift Cast", stat: "DEX", x: 50, y: 10, description: "Speeds up elemental execution and staff swings. +1 DEX.", index: 4),
                ConstellationNode(id: "\(prefix)_5", name: "Cosmic Sigil", stat: "INT", x: 0, y: -100, description: "Channels stellar space magic to double basic spells. +1 INT.", index: 5)
            ]
        case .swordsman:
            return [
                ConstellationNode(id: "\(prefix)_0", name: "Blade Hilt", stat: "STR", x: 0, y: 110, description: "The core anchor of physical power. Base sword node.", index: 0),
                ConstellationNode(id: "\(prefix)_1", name: "Heavy Strike", stat: "STR", x: 0, y: 40, description: "Adds weight to broadsword blows, bypassing armor. +1 STR.", index: 1),
                ConstellationNode(id: "\(prefix)_2", name: "Starlight Guard", stat: "VIT", x: -55, y: 20, description: "Shield wall from falling stardust, raising health. +1 VIT.", index: 2),
                ConstellationNode(id: "\(prefix)_3", name: "Sun Crest", stat: "VIT", x: 55, y: 20, description: "Sunlight warmth heals your soul. Permanently raises vitality. +1 VIT.", index: 3),
                ConstellationNode(id: "\(prefix)_4", name: "Engraved Runes", stat: "INT", x: 0, y: -30, description: "Runes carved on the blade, adding elemental magic damage. +1 INT.", index: 4),
                ConstellationNode(id: "\(prefix)_5", name: "Vortex Slash", stat: "STR", x: 0, y: -100, description: "Strikedown with double heavy swings, creating a whirlwind. +1 STR.", index: 5)
            ]
        case .healer:
            return [
                ConstellationNode(id: "\(prefix)_0", name: "Ankh Core", stat: "VIT", x: 0, y: 100, description: "Holy alignment for self recovery. Foundation of life.", index: 0),
                ConstellationNode(id: "\(prefix)_1", name: "Solar Flare", stat: "VIT", x: 0, y: 30, description: "Light warmth increases health and aura pool. +1 VIT.", index: 1),
                ConstellationNode(id: "\(prefix)_2", name: "Aura Wing L", stat: "INT", x: -60, y: -10, description: "Divine light heals companions continuously. +1 INT.", index: 2),
                ConstellationNode(id: "\(prefix)_3", name: "Aura Wing R", stat: "INT", x: 60, y: -10, description: "Stellar pulse targets raid boss vulnerabilities. +1 INT.", index: 3),
                ConstellationNode(id: "\(prefix)_4", name: "Sacred Relic", stat: "DEX", x: 0, y: -45, description: "Relic increases agility and movement speeds. +1 DEX.", index: 4),
                ConstellationNode(id: "\(prefix)_5", name: "Divine Arch", stat: "VIT", x: 0, y: -110, description: "Ultimate celestial armor, shielding entire party. +1 VIT.", index: 5)
            ]
        }
    }

    private var lineConnections: [(Int, Int)] {
        switch character.selectedClass {
        case .archer:    return [(0, 1), (1, 2), (0, 3), (3, 4), (0, 5), (5, 6)]
        case .mage:      return [(0, 1), (1, 2), (1, 3), (1, 4), (2, 5)]
        case .swordsman: return [(0, 1), (1, 2), (1, 3), (1, 4), (4, 5)]
        case .healer:    return [(0, 1), (1, 2), (1, 3), (1, 4), (4, 5)]
        }
    }

    var body: some View {
        ZStack {
            // Cosmic Starfield Backdrop
            RadialGradient(
                colors: [Color(hex: "0C1328"), Color(hex: "03040A")],
                center: .center,
                startRadius: 0,
                endRadius: 520
            )
            .ignoresSafeArea()

            ZStack {
                ForEach(backgroundStars) { star in
                    Circle()
                        .fill(Color.white)
                        .frame(width: star.size, height: star.size)
                        .offset(x: star.x, y: star.y)
                        .opacity(twinkle ? 0.65 : 0.25)
                }
            }
            .onAppear {
                generateStars()
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                    twinkle.toggle()
                }
            }

            RadialGradient(
                colors: [activeClassColor.opacity(0.14), Color.clear],
                center: .center,
                startRadius: 0,
                endRadius: 280
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Header Navigation Bar
                HStack(spacing: 10) {
                    Button(action: {
                        HapticManager.light()
                        dismiss()
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                            Text("BACK")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                        }
                        .foregroundColor(Theme.textPrimary)
                        .padding(.vertical, 9)
                        .padding(.horizontal, 12)
                        .background(ObsidianSurfaceBackground(cornerRadius: 12, opacity: 0.88))
                    }
                    .buttonStyle(TactileButtonStyle())

                    Spacer()

                    Text("CONSTELLATIONS")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundColor(activeClassColor)
                        .glow(color: activeClassColor.opacity(0.45), radius: 8)
                        .lineLimit(1)

                    Spacer()

                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .foregroundColor(Theme.goldBright)
                        Text("\(character.statPoints) SP")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(ObsidianSurfaceBackground(cornerRadius: 12, accentColor: Theme.gold, opacity: 0.90))
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                // Stat Status HUD
                HStack(spacing: 10) {
                    hudStatCard(title: "STR", value: character.baseStrength, color: Theme.swordsmanColor, systemIcon: "figure.strengthtraining.traditional")
                    hudStatCard(title: "DEX", value: character.baseDexterity, color: Theme.archerColor, systemIcon: "figure.run")
                    hudStatCard(title: "INT", value: character.baseIntelligence, color: Theme.mageColor, systemIcon: "sparkles")
                    hudStatCard(title: "VIT", value: character.baseVitality, color: Theme.healerColor, systemIcon: "heart.fill")
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()

                // Constellation Graph Map
                ZStack {
                    Image(systemName: character.selectedClass.iconName)
                        .font(.system(size: 150))
                        .foregroundColor(activeClassColor.opacity(0.05))
                        .glow(color: activeClassColor.opacity(0.14), radius: 16)
                        .blur(radius: 1.5)

                    ForEach(Array(lineConnections.enumerated()), id: \.offset) { _, connection in
                        let start = nodes.first(where: { $0.index == connection.0 })!
                        let end = nodes.first(where: { $0.index == connection.1 })!
                        let isUnlocked = isNodeUnlocked(start) && isNodeUnlocked(end)

                        LineView(from: CGPoint(x: start.x, y: start.y), to: CGPoint(x: end.x, y: end.y))
                            .stroke(
                                isUnlocked ? activeClassColor.opacity(0.45) : Color.white.opacity(0.10),
                                style: StrokeStyle(lineWidth: isUnlocked ? 2.2 : 1.0, lineCap: .round)
                            )

                        if isUnlocked {
                            LineView(from: CGPoint(x: start.x, y: start.y), to: CGPoint(x: end.x, y: end.y))
                                .stroke(
                                    activeClassColor,
                                    style: StrokeStyle(lineWidth: 2.0, lineCap: .round, dash: [10, 22], dashPhase: dashPhase)
                                )
                                .glow(color: activeClassColor.opacity(0.7), radius: 4)
                        }
                    }

                    ForEach(nodes) { node in
                        let isUnlocked = isNodeUnlocked(node)
                        let isSelected = selectedNode?.id == node.id

                        Button(action: {
                            HapticManager.selection()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                selectedNode = node
                            }
                        }) {
                            ZStack {
                                if isUnlocked || isSelected {
                                    Circle()
                                        .fill(activeClassColor.opacity(isSelected ? 0.28 : 0.16))
                                        .frame(width: isSelected ? 52 : 40, height: isSelected ? 52 : 40)
                                        .scaleEffect(pulseScale)
                                }

                                Circle()
                                    .stroke(
                                        isSelected ? activeClassColor : (isUnlocked ? activeClassColor.opacity(0.75) : Color.white.opacity(0.28)),
                                        lineWidth: isSelected ? 2.5 : 1.5
                                    )
                                    .frame(width: isSelected ? 32 : 24, height: isSelected ? 32 : 24)
                                    .glow(color: isUnlocked ? activeClassColor.opacity(0.7) : .clear, radius: 5)

                                Circle()
                                    .fill(isUnlocked ? activeClassColor : Color(hex: "4B5563"))
                                    .frame(width: isSelected ? 12 : 9, height: isSelected ? 12 : 9)
                                    .glow(color: isUnlocked ? .white.opacity(0.85) : .clear, radius: 3)
                            }
                        }
                        .offset(x: node.x, y: node.y)
                    }
                }
                .frame(width: 320, height: 310)

                Spacer()

                // Bottom Node Details Panel
                if let node = selectedNode {
                    let unlocked = isNodeUnlocked(node)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(node.name.uppercased())
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundColor(Theme.textPrimary)
                                Text("STAR SIGN: \(node.stat)")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundColor(activeClassColor)
                            }
                            Spacer()

                            Text(unlocked ? "ACTIVATED" : "LOCKED")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundColor(unlocked ? Theme.success : Theme.textMuted)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(unlocked ? Theme.success.opacity(0.15) : Theme.secondaryCard)
                                .clipShape(Capsule())
                        }

                        Text(node.description)
                            .font(.caption)
                            .foregroundColor(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if !unlocked {
                            Button(action: { allocatePoint(for: node) }) {
                                HStack(spacing: 8) {
                                    if isUpgrading {
                                        ProgressView().tint(.black)
                                    } else {
                                        Image(systemName: "sparkles")
                                        Text(character.statPoints > 0 ? "UNLOCK NODE (1 SP)" : "NEED STAT POINTS")
                                    }
                                }
                            }
                            .buttonStyle(
                                RPGPrimaryButtonStyle(
                                    colors: character.statPoints > 0 ? [Theme.goldBright, Theme.gold] : [Color.gray.opacity(0.3), Color.gray.opacity(0.2)],
                                    textColor: character.statPoints > 0 ? .black : Theme.textMuted,
                                    verticalPadding: 13
                                )
                            )
                            .disabled(character.statPoints == 0 || isUpgrading)
                        }
                    }
                    .obsidianCard(cornerRadius: 20, padding: 18, accentColor: activeClassColor)
                    .dndBorder(color: activeClassColor.opacity(0.5), length: 14, lineWidth: 1.4)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    Text("Tap a star node to inspect & unlock attributes")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                        .padding(.bottom, 36)
                }
            }
        }
        .onAppear {
            if selectedNode == nil {
                selectedNode = nodes.first
            }
            withAnimation(.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                dashPhase = -32.0
            }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                pulseScale = 1.3
            }
        }
    }

    private func generateStars() {
        var temp: [TwinklingStar] = []
        for _ in 0..<45 {
            temp.append(TwinklingStar(
                x: CGFloat.random(in: -200...200),
                y: CGFloat.random(in: -350...350),
                size: CGFloat.random(in: 1.0...2.4),
                speed: Double.random(in: 1.5...3.0)
            ))
        }
        backgroundStars = temp
    }

    private func hudStatCard(title: String, value: Int, color: Color, systemIcon: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: systemIcon)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(Theme.textMuted)
            Text("\(value)")
                .font(.system(size: 15, weight: .black, design: .monospaced))
                .foregroundColor(.white)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(ObsidianSurfaceBackground(cornerRadius: 12, accentColor: color, opacity: 0.85))
    }

    private func isNodeUnlocked(_ node: ConstellationNode) -> Bool {
        if node.index == 0 { return true }
        if character.unwrappedConstellations.contains(node.id) { return true }
        // Legacy fallback threshold before persistent IDs
        let threshold = 10 + (node.index / 2)
        switch node.stat {
        case "STR": return character.baseStrength > threshold
        case "DEX": return character.baseDexterity > threshold
        case "INT": return character.baseIntelligence > threshold
        case "VIT": return character.baseVitality > threshold
        default: return false
        }
    }

    private func allocatePoint(for node: ConstellationNode) {
        guard character.statPoints > 0 else { return }
        HapticManager.success()
        isUpgrading = true
        firebaseService.unlockConstellationNode(id: node.id, stat: node.stat)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            isUpgrading = false
            selectedNode = node
        }
    }
}

struct LineView: Shape {
    var from: CGPoint
    var to: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midX = rect.midX
        let midY = rect.midY
        path.move(to: CGPoint(x: midX + from.x, y: midY + from.y))
        path.addLine(to: CGPoint(x: midX + to.x, y: midY + to.y))
        return path
    }
}

struct Blur: UIViewRepresentable {
    var style: UIBlurEffect.Style = .systemMaterial

    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
        uiView.effect = UIBlurEffect(style: style)
    }
}
