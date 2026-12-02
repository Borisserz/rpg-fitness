import SwiftUI

struct ConstellationNode: Identifiable {
    let id: String
    let name: String
    let stat: String // "STR", "DEX", "INT", "VIT"
    let x: CGFloat
    let y: CGFloat
    let description: String
    let index: Int
}

struct ConstellationStarSeed: Identifiable {
    let id = UUID()
    let normX: CGFloat
    let normY: CGFloat
    let size: CGFloat
}

struct ConstellationSkillTreeView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedNode: ConstellationNode? = nil
    @State private var isUpgrading: Bool = false
    @State private var dashPhase: CGFloat = 0.0
    @State private var twinkle = false
    @State private var backgroundStars: [ConstellationStarSeed] = []
    @State private var unlockedBurstNodeId: String? = nil
    @State private var nodeBurstScale: CGFloat = 0.7
    @State private var nodeBurstOpacity: Double = 0.0
    @State private var edgeFlashTrim: CGFloat = 1.0

    private var character: Character {
        firebaseService.currentCharacter ?? Character(id: "local", username: "Hero", selectedClass: .archer)
    }

    private var activeClassColor: Color {
        character.selectedClass.themeColor
    }

    private var nodes: [ConstellationNode] {
        let prefix = character.selectedClass.rawValue.lowercased()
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
                ConstellationNode(id: "\(prefix)_5", name: "Vortex Slash", stat: "STR", x: 0, y: -100, description: "Strike down with double heavy swings, creating a whirlwind. +1 STR.", index: 5)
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
            // Royal Velvet-Starry Sky
            LinearGradient(
                colors: [Color(hex: "0C1022"), Color(hex: "06070F")],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Viewport-scaled starfield (fills iPhone SE through iPad Pro evenly)
            GeometryReader { bgGeo in
                Canvas { ctx, _ in
                    for star in backgroundStars {
                        let pt = CGPoint(x: star.normX * bgGeo.size.width, y: star.normY * bgGeo.size.height)
                        let alpha = reduceMotion ? 0.45 : (twinkle ? 0.65 : 0.30)
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: pt.x, y: pt.y, width: star.size, height: star.size)),
                            with: .color(Color.white.opacity(alpha))
                        )
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            RadialGradient(
                colors: [Theme.kingdomGold.opacity(0.10), activeClassColor.opacity(0.12), Color.clear],
                center: .center,
                startRadius: 0,
                endRadius: 340
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack(spacing: 10) {
                    RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)

                    Spacer()

                    Text("CONSTELLATIONS")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundColor(Theme.kingdomGoldBright)
                        .lineLimit(1)

                    Spacer()

                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .foregroundColor(Theme.kingdomGoldBright)
                        Text("\(character.statPoints) SP")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                            .contentTransition(.numericText())
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(
                        ObsidianSurfaceBackground(cornerRadius: 12, accentColor: Theme.kingdomGold, opacity: 0.90, biome: .royalKingdom)
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // Stat Status HUD
                        HStack(spacing: 10) {
                            hudStatCard(title: "STR", value: character.baseStrength, color: Theme.swordsmanColor, systemIcon: "figure.strengthtraining.traditional")
                            hudStatCard(title: "DEX", value: character.baseDexterity, color: Theme.archerColor, systemIcon: "figure.run")
                            hudStatCard(title: "INT", value: character.baseIntelligence, color: Theme.mageColor, systemIcon: "sparkles")
                            hudStatCard(title: "VIT", value: character.baseVitality, color: Theme.healerColor, systemIcon: "heart.fill")
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)

                        // Constellation Graph Map
                        ZStack {
                            Image(systemName: character.selectedClass.iconName)
                                .font(.system(size: 140))
                                .foregroundColor(activeClassColor.opacity(0.06))

                            ForEach(Array(lineConnections.enumerated()), id: \.offset) { _, connection in
                                if let start = nodes.first(where: { $0.index == connection.0 }),
                                   let end = nodes.first(where: { $0.index == connection.1 }) {
                                    let isUnlocked = isNodeUnlocked(start) && isNodeUnlocked(end)

                                    LineView(from: CGPoint(x: start.x, y: start.y), to: CGPoint(x: end.x, y: end.y))
                                        .stroke(
                                            isUnlocked ? Theme.kingdomGold.opacity(0.55) : Color.white.opacity(0.14),
                                            style: StrokeStyle(lineWidth: isUnlocked ? 2.4 : 1.0, lineCap: .round)
                                        )

                                    if isUnlocked && !reduceMotion {
                                        let isNewlyLitEdge = (end.id == unlockedBurstNodeId || start.id == unlockedBurstNodeId)
                                        LineView(from: CGPoint(x: start.x, y: start.y), to: CGPoint(x: end.x, y: end.y))
                                            .trim(from: 0, to: isNewlyLitEdge ? edgeFlashTrim : 1.0)
                                            .stroke(
                                                Theme.kingdomGoldBright,
                                                style: StrokeStyle(lineWidth: isNewlyLitEdge ? 3.2 : 2.0, lineCap: .round, dash: isNewlyLitEdge ? [] : [10, 22], dashPhase: dashPhase)
                                            )
                                    }
                                }
                            }

                            ForEach(nodes) { node in
                                let isUnlocked = isNodeUnlocked(node)
                                let isSelected = selectedNode?.id == node.id

                                Button(action: {
                                    HapticManager.selection()
                                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                        selectedNode = node
                                    }
                                }) {
                                    ZStack {
                                        if unlockedBurstNodeId == node.id {
                                            Circle()
                                                .stroke(Theme.kingdomGoldBright, lineWidth: 2.4)
                                                .frame(width: 34, height: 34)
                                                .scaleEffect(nodeBurstScale)
                                                .opacity(nodeBurstOpacity)
                                        }

                                        if isSelected {
                                            Circle()
                                                .fill(Theme.kingdomGold.opacity(0.24))
                                                .frame(width: 44, height: 44)
                                        }

                                        Circle()
                                            .stroke(
                                                isSelected ? Theme.kingdomGoldBright : (isUnlocked ? Theme.kingdomGold.opacity(0.8) : Color.white.opacity(0.32)),
                                                lineWidth: isSelected ? 2.5 : 1.5
                                            )
                                            .frame(width: 30, height: 30)

                                        Circle()
                                            .fill(isUnlocked ? Theme.kingdomGoldBright : Color(hex: "4B5563"))
                                            .frame(width: isSelected ? 13 : 10, height: isSelected ? 13 : 10)
                                    }
                                    .frame(width: 46, height: 46)
                                    .contentShape(Circle())
                                }
                                .buttonStyle(TactileButtonStyle())
                                .accessibilityLabel("\(node.name), \(node.stat)")
                                .offset(x: node.x, y: node.y)
                            }
                        }
                        .frame(width: 320, height: 300)

                        // Node Details Panel
                        if let node = selectedNode {
                            let unlocked = isNodeUnlocked(node)
                            let prereqMet = canUnlockNode(node)
                            VStack(alignment: .leading, spacing: 14) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(LocalizedStringKey(node.name))
                                            .font(.system(size: 15, weight: .black, design: .rounded))
                                            .foregroundColor(Theme.textPrimary)
                                            .textCase(.uppercase)
                                        Text("STAR SIGN: \(node.stat)")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundColor(Theme.kingdomGold)
                                    }
                                    Spacer()

                                    Text(LocalizedStringKey(unlocked ? "ACTIVATED" : "LOCKED"))
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundColor(unlocked ? Theme.success : Theme.textMuted)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(unlocked ? Theme.success.opacity(0.15) : Theme.secondaryCard)
                                        .clipShape(Capsule())
                                }

                                Text(LocalizedStringKey(node.description))
                                    .font(.system(.subheadline, design: .rounded))
                                    .foregroundColor(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)

                                if !unlocked {
                                    let buttonTitle: String = {
                                        if !prereqMet { return "UNLOCK PREVIOUS STAR FIRST" }
                                        return character.statPoints > 0 ? "UNLOCK NODE (1 SP)" : "EARN SP BY LEVELING UP"
                                    }()
                                    Button(action: { allocatePoint(for: node) }) {
                                        HStack(spacing: 8) {
                                            if isUpgrading {
                                                ProgressView().tint(.black)
                                            } else {
                                                Image(systemName: prereqMet ? "sparkles" : "lock.fill")
                                                Text(LocalizedStringKey(buttonTitle))
                                            }
                                        }
                                    }
                                    .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 13))
                                    .disabled(character.statPoints == 0 || !prereqMet || isUpgrading)
                                }
                            }
                            .royalCard(cornerRadius: 20, padding: 18, accentColor: Theme.kingdomGold)
                            .padding(.horizontal, 18)
                        }

                        // Direct Stat Training (lets Lv 4+ heroes spend SP even after completing constellations)
                        if character.statPoints > 0 {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("DIRECT STAT TRAINING")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundColor(Theme.kingdomGoldBright)
                                        .tracking(1.2)
                                    Spacer()
                                    Text("1 SP → +1 STAT")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.textMuted)
                                }

                                HStack(spacing: 8) {
                                    directStatButton(stat: "STR", color: Theme.swordsmanColor)
                                    directStatButton(stat: "DEX", color: Theme.archerColor)
                                    directStatButton(stat: "INT", color: Theme.mageColor)
                                    directStatButton(stat: "VIT", color: Theme.healerColor)
                                }
                            }
                            .royalCard(cornerRadius: 18, padding: 14, accentColor: Theme.kingdomGold)
                            .padding(.horizontal, 18)
                        }
                    }
                    .padding(.bottom, 28)
                    .readableContainer()
                }
            }
        }
        .onAppear {
            generateStarsIfNeeded()
            if selectedNode == nil {
                selectedNode = nodes.first
            }
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                dashPhase = -32.0
            }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                twinkle = true
            }
        }
    }

    private func generateStarsIfNeeded() {
        guard backgroundStars.isEmpty else { return }
        backgroundStars = (0..<48).map { _ in
            ConstellationStarSeed(
                normX: CGFloat.random(in: 0.02...0.98),
                normY: CGFloat.random(in: 0.02...0.95),
                size: CGFloat.random(in: 1.2...2.5)
            )
        }
    }

    private func hudStatCard(title: String, value: Int, color: Color, systemIcon: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: systemIcon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(Theme.textMuted)
            Text("\(value)")
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundColor(.white)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(ObsidianSurfaceBackground(cornerRadius: 12, accentColor: color, opacity: 0.88, biome: .royalKingdom))
    }

    private func isNodeUnlocked(_ node: ConstellationNode) -> Bool {
        if node.index == 0 { return true }
        return character.unwrappedConstellations.contains(node.id)
    }

    private func canUnlockNode(_ node: ConstellationNode) -> Bool {
        guard !isNodeUnlocked(node) else { return false }
        if node.index == 0 { return true }
        let parentIndices = lineConnections.filter { $0.1 == node.index }.map(\.0)
        return parentIndices.contains { parentIdx in
            guard let parent = nodes.first(where: { $0.index == parentIdx }) else { return false }
            return isNodeUnlocked(parent)
        }
    }

    private func directStatButton(stat: String, color: Color) -> some View {
        Button(action: { allocateDirectStat(stat) }) {
            VStack(spacing: 3) {
                Text("+1")
                    .font(.system(size: 13, weight: .black, design: .monospaced))
                    .foregroundColor(color)
                Text(stat)
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(color.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(TactileButtonStyle())
        .disabled(character.statPoints == 0 || isUpgrading)
    }

    private func allocateDirectStat(_ stat: String) {
        guard character.statPoints > 0, !isUpgrading else { return }
        isUpgrading = true
        firebaseService.allocateStatPoint(stat: stat) { ok, _ in
            isUpgrading = false
            if ok {
                HapticManager.success()
            } else {
                HapticManager.warning()
            }
        }
    }

    private func allocatePoint(for node: ConstellationNode) {
        guard character.statPoints > 0, canUnlockNode(node), !isUpgrading else { return }
        isUpgrading = true
        firebaseService.unlockConstellationNode(id: node.id, stat: node.stat) { ok, _ in
            isUpgrading = false
            if ok {
                HapticManager.success()
                selectedNode = node
                if !reduceMotion {
                    unlockedBurstNodeId = node.id
                    edgeFlashTrim = 0.0
                    nodeBurstScale = 0.72
                    nodeBurstOpacity = 0.92
                    withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.42)) {
                        edgeFlashTrim = 1.0
                    }
                    withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.55).delay(0.14)) {
                        nodeBurstScale = 1.95
                        nodeBurstOpacity = 0.0
                    }
                }
            } else {
                HapticManager.warning()
            }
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
