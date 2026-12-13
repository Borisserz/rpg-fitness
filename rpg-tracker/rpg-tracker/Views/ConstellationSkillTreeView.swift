import SwiftUI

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

    @State private var selectedNode: ConstellationNodeSpec? = nil
    @State private var isUpgrading: Bool = false
    @State private var dashPhase: CGFloat = 0.0
    @State private var twinkle = false
    @State private var readyPulse = false
    @State private var backgroundStars: [ConstellationStarSeed] = []
    @State private var unlockedBurstNodeId: String? = nil
    @State private var nodeBurstScale: CGFloat = 0.7
    @State private var nodeBurstOpacity: Double = 0.0
    @State private var edgeFlashTrim: CGFloat = 1.0
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackDismissTask: Task<Void, Never>? = nil

    private var character: Character {
        firebaseService.currentCharacter ?? Character(id: "local", username: "Hero", selectedClass: .archer)
    }

    private var activeClassColor: Color {
        character.selectedClass.themeColor
    }

    private var nodes: [ConstellationNodeSpec] {
        ConstellationCatalog.nodes(for: character.selectedClass)
    }

    private var edges: [(from: ConstellationNodeSpec, to: ConstellationNodeSpec)] {
        ConstellationCatalog.edges(for: character.selectedClass)
    }

    private var activeBonuses: ConstellationPerkBonuses {
        character.constellationBonuses
    }

    private var unlockedCount: Int {
        nodes.filter { isNodeUnlocked($0) }.count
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
                colors: [Theme.kingdomGold.opacity(0.11), activeClassColor.opacity(0.13), Color.clear],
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

                    VStack(spacing: 2) {
                        Text("CONSTELLATIONS")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundColor(Theme.kingdomGoldBright)
                            .lineLimit(1)
                        Text(character.selectedClass.localizedName.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(activeClassColor)
                            .tracking(1.4)
                    }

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
                    VStack(spacing: 16) {
                        // Top Active Constellation Bonuses HUD + Stars Awakened Progress
                        activeBonusesHUD
                            .padding(.horizontal, 16)
                            .padding(.top, 10)

                        // Stat Status HUD
                        HStack(spacing: 10) {
                            hudStatCard(title: "STR", value: character.baseStrength, color: Theme.swordsmanColor, systemIcon: "figure.strengthtraining.traditional")
                            hudStatCard(title: "DEX", value: character.baseDexterity, color: Theme.archerColor, systemIcon: "figure.run")
                            hudStatCard(title: "INT", value: character.baseIntelligence, color: Theme.mageColor, systemIcon: "sparkles")
                            hudStatCard(title: "VIT", value: character.baseVitality, color: Theme.healerColor, systemIcon: "heart.fill")
                        }
                        .padding(.horizontal, 16)

                        // Inline Server Feedback Toast (if any)
                        if let feedbackMessage {
                            HStack(spacing: 8) {
                                Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "sparkles")
                                    .foregroundColor(feedbackIsError ? Theme.danger : Theme.kingdomGoldBright)
                                Text(LocalizedStringKey(feedbackMessage))
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill((feedbackIsError ? Theme.danger : Theme.kingdomGold).opacity(0.18))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke((feedbackIsError ? Theme.danger : Theme.kingdomGold).opacity(0.45), lineWidth: 1)
                                    )
                            )
                            .padding(.horizontal, 18)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        // Constellation Graph Map
                        ZStack {
                            Image(systemName: character.selectedClass.iconName)
                                .font(.system(size: 145))
                                .foregroundColor(activeClassColor.opacity(0.06))

                            // Star edges
                            ForEach(Array(edges.enumerated()), id: \.offset) { _, edge in
                                let start = edge.from
                                let end = edge.to
                                let bothUnlocked = isNodeUnlocked(start) && isNodeUnlocked(end)
                                let nextUnlockable = isNodeUnlocked(start) && canUnlockNode(end) && character.statPoints > 0

                                LineView(from: CGPoint(x: start.x, y: start.y), to: CGPoint(x: end.x, y: end.y))
                                    .stroke(
                                        bothUnlocked
                                            ? Theme.kingdomGold.opacity(0.62)
                                            : (nextUnlockable ? activeClassColor.opacity(0.42) : Color.white.opacity(0.14)),
                                        style: StrokeStyle(
                                            lineWidth: bothUnlocked ? 2.5 : (nextUnlockable ? 1.8 : 1.0),
                                            lineCap: .round,
                                            dash: nextUnlockable ? [4, 4] : []
                                        )
                                    )

                                if bothUnlocked && !reduceMotion {
                                    let isNewlyLitEdge = (end.id == unlockedBurstNodeId || start.id == unlockedBurstNodeId)
                                    LineView(from: CGPoint(x: start.x, y: start.y), to: CGPoint(x: end.x, y: end.y))
                                        .trim(from: 0, to: isNewlyLitEdge ? edgeFlashTrim : 1.0)
                                        .stroke(
                                            Theme.kingdomGoldBright,
                                            style: StrokeStyle(
                                                lineWidth: isNewlyLitEdge ? 3.4 : 2.0,
                                                lineCap: .round,
                                                dash: isNewlyLitEdge ? [] : [10, 22],
                                                dashPhase: dashPhase
                                            )
                                        )
                                }
                            }

                            // Star nodes
                            ForEach(nodes) { node in
                                constellationStarNode(node)
                                    .offset(x: node.x, y: node.y)
                            }
                        }
                        .frame(width: 320, height: 300)

                        // Node Details Panel
                        if let node = selectedNode {
                            selectedNodeCard(node)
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
                    .padding(.bottom, 96)
                    .readableContainer()
                }
            }

            SubscreenPixelCompanionView(kind: .constellationWisp, bottomPadding: 22)
                .zIndex(80)
        }
        .onAppear {
            generateStarsIfNeeded()
            if selectedNode == nil || selectedNode?.characterClass != character.selectedClass {
                // Default to first ready-to-unlock star if player has SP, otherwise root star
                selectedNode = nodes.first(where: { canUnlockNode($0) }) ?? nodes.first
            }
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                dashPhase = -32.0
            }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                twinkle = true
            }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                readyPulse = true
            }
        }
        .onChange(of: character.selectedClass) { _, _ in
            selectedNode = nodes.first(where: { canUnlockNode($0) }) ?? nodes.first
        }
    }

    // MARK: - Active Bonuses HUD

    private var activeBonusesHUD: some View {
        let total = max(1, nodes.count)
        let progress = Double(unlockedCount) / Double(total)
        let isComplete = unlockedCount >= nodes.count

        let dmgPct = Int((activeBonuses.damageBonus * 100).rounded())
        let critPct = Int((activeBonuses.critChance * 100).rounded())
        let bossPct = Int((activeBonuses.bossDamageBonus * 100).rounded())
        let hpBonus = activeBonuses.bonusMaxHP
        let defPct = Int((activeBonuses.damageReduction * 100).rounded())
        let xpGoldPct = Int((max(activeBonuses.xpBonus, activeBonuses.goldBonus) * 100).rounded())

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: isComplete ? "crown.fill" : "star.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.kingdomGoldBright)

                Text(AppLanguageManager.shared.localizedFormat("%d / %d STARS AWAKENED", unlockedCount, nodes.count))
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(Theme.kingdomGoldBright)
                    .tracking(0.8)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer()

                if isComplete {
                    Text("MASTERED")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundColor(.black)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Theme.kingdomGoldBright)
                        .clipShape(Capsule())
                }
            }

            // Stars Awakened Progress Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.10))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [activeClassColor, Theme.kingdomGoldBright],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geo.size.width * progress))
                }
            }
            .frame(height: 6)

            // 2-row compact bonus pills
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                bonusPill(icon: "flame.fill", label: "DMG", value: "+\(dmgPct)%", active: dmgPct > 0, accent: activeClassColor)
                bonusPill(icon: "bolt.fill", label: "CRIT", value: "+\(critPct)%", active: critPct > 0, accent: Theme.kingdomGoldBright)
                bonusPill(icon: "crown.fill", label: "BOSS", value: "+\(bossPct)%", active: bossPct > 0, accent: Color(hex: "FB923C"))
                bonusPill(icon: "heart.fill", label: "HP", value: "+\(hpBonus)", active: hpBonus > 0, accent: Theme.healerColor)
                bonusPill(icon: "shield.fill", label: "DEF", value: "-\(defPct)%", active: defPct > 0, accent: Color(hex: "38BDF8"))
                bonusPill(icon: "sparkles", label: "XP/G", value: "+\(xpGoldPct)%", active: xpGoldPct > 0, accent: Theme.kingdomGold)
            }
        }
        .padding(12)
        .background(
            ObsidianSurfaceBackground(cornerRadius: 16, accentColor: Theme.kingdomGold, opacity: 0.90, biome: .royalKingdom)
        )
    }

    private func bonusPill(icon: String, label: String, value: String, active: Bool, accent: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(active ? accent : Theme.textMuted.opacity(0.55))
            Text(LocalizedStringKey(label))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(active ? Theme.textSecondary : Theme.textMuted.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 2)
            Text(value)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(active ? .white : Theme.textMuted.opacity(0.50))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(active ? accent.opacity(0.16) : Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(active ? accent.opacity(0.50) : Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Star Node Rendering

    private func constellationStarNode(_ node: ConstellationNodeSpec) -> some View {
        let isUnlocked = isNodeUnlocked(node)
        let isReady = canUnlockNode(node) && character.statPoints > 0
        let isSelected = selectedNode?.id == node.id
        let showLabel = isSelected || node.isCapstone

        return Button(action: {
            HapticManager.selection()
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                selectedNode = node
            }
        }) {
            ZStack {
                // Unlock burst ring
                if unlockedBurstNodeId == node.id {
                    Circle()
                        .stroke(Theme.kingdomGoldBright, lineWidth: 2.6)
                        .frame(width: node.isCapstone ? 46 : 36, height: node.isCapstone ? 46 : 36)
                        .scaleEffect(nodeBurstScale)
                        .opacity(nodeBurstOpacity)
                }

                // Ready-to-awaken pulsing beacon ring
                if isReady {
                    Circle()
                        .stroke(Theme.kingdomGoldBright.opacity(readyPulse && !reduceMotion ? 0.85 : 0.35), lineWidth: 2.0)
                        .frame(width: node.isCapstone ? 52 : 42, height: node.isCapstone ? 52 : 42)
                        .scaleEffect(readyPulse && !reduceMotion ? 1.14 : 0.96)
                }

                // Unlocked class aura glow
                if isUnlocked {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Theme.kingdomGoldBright.opacity(0.32), activeClassColor.opacity(0.18), .clear],
                                center: .center,
                                startRadius: 2,
                                endRadius: node.isCapstone ? 28 : 22
                            )
                        )
                        .frame(width: node.isCapstone ? 54 : 44, height: node.isCapstone ? 54 : 44)
                }

                // Selection halo
                if isSelected {
                    Circle()
                        .fill(Theme.kingdomGold.opacity(0.24))
                        .frame(width: node.isCapstone ? 52 : 46, height: node.isCapstone ? 52 : 46)
                }

                // Capstone diamond frame vs standard star ring
                if node.isCapstone {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isUnlocked ? Color(hex: "1E1B2E") : Color(hex: "111827"))
                        .frame(width: 34, height: 34)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(
                                    isSelected
                                        ? Theme.kingdomGoldBright
                                        : (isUnlocked ? Theme.kingdomGold : (isReady ? activeClassColor : Color.white.opacity(0.34))),
                                    lineWidth: isSelected ? 2.6 : 1.8
                                )
                        )
                        .rotationEffect(.degrees(45))

                    Image(systemName: isUnlocked ? "crown.fill" : "star.fill")
                        .font(.system(size: 14, weight: .black))
                        .foregroundColor(isUnlocked ? Theme.kingdomGoldBright : (isReady ? activeClassColor : Color(hex: "6B7280")))
                } else {
                    Circle()
                        .fill(isUnlocked ? Color(hex: "1C1A2B") : Color(hex: "111827"))
                        .frame(width: 32, height: 32)
                        .overlay(
                            Circle()
                                .stroke(
                                    isSelected
                                        ? Theme.kingdomGoldBright
                                        : (isUnlocked ? Theme.kingdomGold.opacity(0.85) : (isReady ? activeClassColor.opacity(0.85) : Color.white.opacity(0.32))),
                                    lineWidth: isSelected ? 2.5 : 1.6
                                )
                        )

                    if isUnlocked {
                        Image(systemName: "star.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Theme.kingdomGoldBright)
                    } else {
                        Circle()
                            .fill(isReady ? activeClassColor : Color(hex: "4B5563"))
                            .frame(width: isSelected ? 12 : 9, height: isSelected ? 12 : 9)
                    }
                }

                // Short floating label under selected / capstone stars
                if showLabel {
                    Text(LocalizedStringKey(node.name))
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundColor(isSelected ? Theme.kingdomGoldBright : Color.white.opacity(0.88))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(hex: "090C1A").opacity(0.85))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke((isSelected ? Theme.kingdomGold : activeClassColor).opacity(0.45), lineWidth: 0.8)
                        )
                        .fixedSize()
                        .offset(y: node.isCapstone ? -34 : 28)
                }
            }
            .frame(width: 54, height: 54)
            .contentShape(Circle())
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel("\(node.name), \(node.stat), \(node.perkSummary)")
    }

    // MARK: - Selected Node Details Panel

    private func selectedNodeCard(_ node: ConstellationNodeSpec) -> some View {
        let unlocked = isNodeUnlocked(node)
        let prereqMet = canUnlockNode(node)
        let isReady = !unlocked && prereqMet && character.statPoints > 0

        let statusText: String = {
            if unlocked { return "ACTIVATED" }
            if isReady { return "READY" }
            return "LOCKED"
        }()

        let statusColor: Color = {
            if unlocked { return Theme.success }
            if isReady { return Theme.kingdomGoldBright }
            return Theme.textMuted
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if node.isCapstone {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Theme.kingdomGoldBright)
                        }
                        Text(LocalizedStringKey(node.name))
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .textCase(.uppercase)
                    }
                    Text(AppLanguageManager.shared.localizedFormat("STAR SIGN: +1 %@", AppLanguageManager.shared.localized(node.stat)))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.kingdomGold)
                }
                Spacer()

                Text(LocalizedStringKey(statusText))
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(statusColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(statusColor.opacity(0.15))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(statusColor.opacity(0.35), lineWidth: 1)
                    )
            }

            // Prominent Active Perk Chip
            HStack(spacing: 8) {
                Image(systemName: node.isCapstone ? "sparkles" : "bolt.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(unlocked ? Theme.kingdomGoldBright : activeClassColor)

                Text(LocalizedStringKey(node.perkSummary))
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
                    .tracking(0.4)

                Spacer()

                if unlocked {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.success)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill((unlocked ? Theme.kingdomGold : activeClassColor).opacity(0.16))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke((unlocked ? Theme.kingdomGoldBright : activeClassColor).opacity(0.45), lineWidth: 1)
            )

            Text(LocalizedStringKey(node.description))
                .font(.system(.subheadline, design: .rounded))
                .foregroundColor(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !unlocked {
                let buttonTitle: String = {
                    if !prereqMet { return "UNLOCK PREVIOUS STAR FIRST" }
                    return character.statPoints > 0 ? "AWAKEN STAR (1 SP)" : "EARN SP BY LEVELING UP"
                }()
                Button(action: { allocatePoint(for: node) }) {
                    HStack(spacing: 8) {
                        if isUpgrading {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: prereqMet ? "sparkles" : "lock.fill")
                            Text(LocalizedStringKey(buttonTitle))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                }
                .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 13))
                .disabled(character.statPoints == 0 || !prereqMet || isUpgrading)
            }
        }
        .royalCard(cornerRadius: 20, padding: 18, accentColor: node.isCapstone ? Theme.kingdomGoldBright : Theme.kingdomGold)
    }

    // MARK: - Helpers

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
            Text(LocalizedStringKey(title))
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

    private func isNodeUnlocked(_ node: ConstellationNodeSpec) -> Bool {
        ConstellationCatalog.isUnlocked(node, unlockedIds: character.unwrappedConstellations)
    }

    private func canUnlockNode(_ node: ConstellationNodeSpec) -> Bool {
        ConstellationCatalog.canUnlock(node, unlockedIds: character.unwrappedConstellations)
    }

    private func showFeedback(_ message: String, isError: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            feedbackMessage = message
            feedbackIsError = isError
        }
        feedbackDismissTask?.cancel()
        feedbackDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            if feedbackMessage == message {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    feedbackMessage = nil
                }
            }
        }
    }

    private func directStatButton(stat: String, color: Color) -> some View {
        Button(action: { allocateDirectStat(stat) }) {
            VStack(spacing: 3) {
                Text("+1")
                    .font(.system(size: 13, weight: .black, design: .monospaced))
                    .foregroundColor(color)
                Text(LocalizedStringKey(stat))
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .padding(.vertical, 6)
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
        firebaseService.allocateStatPoint(stat: stat) { ok, message in
            isUpgrading = false
            if ok {
                HapticManager.success()
                FitRPGAudioEngine.shared.play(.uiQuestClaim)
                showFeedback(AppLanguageManager.shared.localizedFormat("+1 %@ trained!", AppLanguageManager.shared.localized(stat)), isError: false)
            } else {
                HapticManager.warning()
                FitRPGAudioEngine.shared.play(.uiErrorSoft)
                showFeedback(message ?? AppLanguageManager.shared.localized("Couldn't allocate stat point."), isError: true)
            }
        }
    }

    private func allocatePoint(for node: ConstellationNodeSpec) {
        guard character.statPoints > 0, canUnlockNode(node), !isUpgrading else { return }
        isUpgrading = true
        firebaseService.unlockConstellationNode(id: node.id, stat: node.stat) { ok, message in
            isUpgrading = false
            if ok {
                HapticManager.success()
                FitRPGAudioEngine.shared.play(
                    .uiConstellationStar,
                    pitchCentsOffset: Float(min(unlockedCount, 12)) * 85.0
                )
                selectedNode = node
                showFeedback(
                    AppLanguageManager.shared.localizedFormat(
                        "%@ awakened · %@",
                        AppLanguageManager.shared.localized(node.name),
                        AppLanguageManager.shared.localized(node.perkSummary)
                    ),
                    isError: false
                )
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
                FitRPGAudioEngine.shared.play(.uiErrorSoft)
                showFeedback(message ?? AppLanguageManager.shared.localized("Couldn't awaken star. Check your connection."), isError: true)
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
