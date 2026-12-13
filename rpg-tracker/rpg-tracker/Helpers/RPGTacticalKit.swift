import SwiftUI
import Vision
import AVFoundation
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Weathered Tavern Moss & Filigree Crafts

/// Organic layered hanging moss tendrils for Tavern, Ruins, and Wilderness buttons/plaques.
struct HangingMossShape: Shape {
    var seedOffset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 12, rect.height > 4 else { return path }

        let w = rect.width
        let h = rect.height

        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: w, y: 0))

        // Right-to-left organic hanging clusters so top edge seals cleanly
        let lobes = 6
        let step = w / CGFloat(lobes)
        for i in stride(from: lobes - 1, through: 0, by: -1) {
            let xEnd = CGFloat(i) * step
            let xMid = xEnd + step * 0.5
            let depthFactor: CGFloat = ((i + Int(seedOffset)) % 3 == 0) ? 0.92 : (((i + Int(seedOffset)) % 2 == 0) ? 0.62 : 0.42)
            let dropY = h * depthFactor

            path.addQuadCurve(
                to: CGPoint(x: xMid, y: dropY),
                control: CGPoint(x: xEnd + step * 0.82, y: dropY * 0.88)
            )
            path.addQuadCurve(
                to: CGPoint(x: xEnd, y: h * 0.25),
                control: CGPoint(x: xEnd + step * 0.18, y: dropY * 0.86)
            )
        }
        path.closeSubpath()
        return path
    }
}

/// Draped moss cap attached to upper-left & upper-right corners of weathered tavern controls.
/// Compresses on press and sheds falling moss shreds/spores when tapped.
struct TavernMossDrapeOverlay: View {
    var cornerRadius: CGFloat = 14
    var density: CGFloat = 1.0
    var isPressed: Bool = false
    var shedTrigger: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reboundOffset: CGFloat = 0
    @State private var shakeX: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .top) {
                // Left lush moss drape
                ZStack(alignment: .topLeading) {
                    HangingMossShape(seedOffset: 1)
                        .fill(Theme.mossDark.opacity(0.94))
                        .frame(width: min(86, w * 0.35) * density, height: 15)

                    HangingMossShape(seedOffset: 2)
                        .fill(
                            LinearGradient(
                                colors: [Theme.mossMid, Theme.mossDark],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: min(76, w * 0.30) * density, height: 11.5)

                    HangingMossShape(seedOffset: 3)
                        .fill(Theme.mossBright.opacity(0.72))
                        .frame(width: min(48, w * 0.19) * density, height: 6.5)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.leading, max(8, cornerRadius * 0.55))

                // Right smaller sprout
                ZStack(alignment: .topTrailing) {
                    HangingMossShape(seedOffset: 4)
                        .fill(Theme.mossDark.opacity(0.92))
                        .frame(width: min(64, w * 0.25) * density, height: 13)

                    HangingMossShape(seedOffset: 5)
                        .fill(Theme.mossMid.opacity(0.95))
                        .frame(width: min(52, w * 0.21) * density, height: 8.5)
                }
                .frame(maxWidth: .infinity, alignment: .topTrailing)
                .padding(.trailing, max(8, cornerRadius * 0.55))
            }
            .scaleEffect(x: 1.0, y: (!reduceMotion && isPressed) ? 0.72 : 1.0, anchor: .top)
            .offset(x: shakeX, y: (!reduceMotion && isPressed) ? 2.0 : reboundOffset)
            .animation(reduceMotion ? nil : .spring(duration: 0.26, bounce: 0.36), value: isPressed)
            .overlay(alignment: .top) {
                if !reduceMotion {
                    MossShedBurstLayer(trigger: shedTrigger, cornerRadius: cornerRadius, density: density)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: shedTrigger) { _, newVal in
            guard !reduceMotion, newVal > 0 else { return }
            reboundOffset = -2.0
            shakeX = -3.0
            withAnimation(.spring(duration: 0.12, bounce: 0.5)) {
                shakeX = 2.5
            }
            withAnimation(.spring(duration: 0.28, bounce: 0.45).delay(0.08)) {
                shakeX = 0
                reboundOffset = 0
            }
        }
    }
}

private struct MossBurstWave: Identifiable {
    let id: Int
    let startTime: TimeInterval
}

/// Unified GPU particle burst supporting all 3 RPG biomes:
/// - `.tavernMoss`: tumbling emerald moss tufts and golden forest spores falling off pressed wood/stone edges.
/// - `.royalKingdom`: shimmering gold-leaf foil flakes and crown sparkles for Armory purchases & bounty chests.
/// - `.combatObsidian`: forged-steel ember sparks flaring diagonally outward on Arena/Boss strikes.
struct BiomeBurstLayer: View {
    let biome: RPGBiome
    let trigger: Int
    var cornerRadius: CGFloat = 14
    var density: CGFloat = 1.0
    var accentColor: Color? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var waves: [MossBurstWave] = []
    @State private var isAnimating: Bool = false

    private var particleLifetime: TimeInterval {
        biome == .combatObsidian ? 0.58 : 0.85
    }

    var body: some View {
        Group {
            if !reduceMotion && isAnimating && !waves.isEmpty {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { timeline in
                    let now = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { ctx, size in
                        drawParticles(ctx: &ctx, size: size, now: now)
                    }
                    .task(id: waves.last?.id) {
                        try? await Task.sleep(for: .milliseconds(900))
                        let cutoff = Date().timeIntervalSinceReferenceDate - particleLifetime
                        waves.removeAll { $0.startTime < cutoff }
                        if waves.isEmpty {
                            isAnimating = false
                        }
                    }
                }
            }
        }
        .frame(height: 112)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger, initial: true) { _, newVal in
            guard !reduceMotion, newVal > 0 else { return }
            let now = Date().timeIntervalSinceReferenceDate
            let cutoff = now - particleLifetime
            waves.removeAll { $0.startTime < cutoff }
            waves.append(MossBurstWave(id: newVal, startTime: now))
            if waves.count > 4 {
                waves.removeFirst(waves.count - 4)
            }
            isAnimating = true
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                waves.removeAll()
                isAnimating = false
            }
        }
    }

    private func drawParticles(ctx: inout GraphicsContext, size: CGSize, now: TimeInterval) {
        let count = max(12, Int(round(18 * density)))
        let leftZone = max(10, cornerRadius * 0.5)
        let rightZoneStart = max(leftZone + 30, size.width - leftZone - min(68, size.width * 0.28))

        for wave in waves {
            let age = now - wave.startTime
            guard age >= 0 && age <= particleLifetime else { continue }
            let t = age / particleLifetime
            let alpha = (1.0 - t * t)

            for i in 0..<count {
                let hash = ((wave.id &* 73) &+ (i &* 31))
                let fromLeft = (i % 3 != 2)
                let frac = CGFloat(abs(hash % 100)) / 100.0

                let px: CGFloat
                let py: CGFloat
                let rect: CGRect
                let rotAngle: Double
                let color: Color

                switch biome {
                case .tavernMoss:
                    let originX = fromLeft ? leftZone + frac * min(88, size.width * 0.36) : rightZoneStart + frac * min(64, size.width * 0.26)
                    let originY: CGFloat = 6 + CGFloat(i % 4) * 2.5
                    let sway = sin(CGFloat(t) * 6.5 + CGFloat(i) * 1.4) * (6.0 + CGFloat(i % 3) * 2.5)
                    let drift = CGFloat(((abs(hash / 11) % 16) - 8)) * CGFloat(t)
                    let dropDist = CGFloat(42 + (abs(hash / 7) % 42)) * CGFloat(t * (0.45 + 0.55 * t))
                    px = originX + sway + drift
                    py = originY + dropDist
                    let isSpore = (i % 4 == 3)
                    let sz = isSpore ? CGFloat(3.8) : CGFloat(5.6 + CGFloat(i % 3) * 1.8) * CGFloat(max(0.55, 1.0 - t * 0.35))
                    rect = CGRect(x: -sz * 0.65, y: -sz * 0.45, width: sz * 1.3, height: sz * 0.90)
                    rotAngle = Double(t) * Double((i.isMultiple(of: 2) ? 1 : -1)) * 3.2 + Double(i)
                    color = (isSpore ? Theme.kingdomGoldBright : (i.isMultiple(of: 2) ? Theme.mossBright : Theme.mossMid)).opacity(alpha)

                case .royalKingdom:
                    let originX = max(12, size.width * (0.12 + frac * 0.76))
                    let originY: CGFloat = 10 + CGFloat(i % 5) * 4.0
                    let flutter = sin(CGFloat(t) * 8.0 + CGFloat(i) * 1.7) * 9.0
                    let dropDist = CGFloat(28 + (abs(hash / 5) % 44)) * CGFloat(t * (0.35 + 0.65 * t))
                    px = originX + flutter
                    py = originY + dropDist
                    let sz = CGFloat(4.2 + CGFloat(i % 3) * 1.6) * CGFloat(max(0.45, 1.0 - t * 0.4))
                    rect = CGRect(x: -sz * 0.6, y: -sz * 0.35, width: sz * 1.2, height: sz * 0.70)
                    rotAngle = Double(t) * 5.2 + Double(i) * 0.9
                    color = (i % 5 == 0 ? Theme.success : (i.isMultiple(of: 2) ? Theme.kingdomGoldBright : Theme.kingdomGold)).opacity(alpha * 0.92)

                case .combatObsidian:
                    let spreadAngle = (Double(i) / Double(count)) * .pi + Double(abs(hash % 40)) * 0.02 - 0.4
                    let dist = CGFloat(14 + (abs(hash / 9) % 34)) * CGFloat(sqrt(t))
                    px = size.width * 0.5 + CGFloat(cos(spreadAngle)) * min(size.width * 0.42, dist * 2.1)
                    py = 22 - CGFloat(sin(spreadAngle)) * dist + CGFloat(t * t * 18.0)
                    let sz = CGFloat(3.4 + CGFloat(i % 3) * 1.1) * CGFloat(max(0.35, 1.0 - t * 0.6))
                    rect = CGRect(x: -sz * 0.85, y: -sz * 0.3, width: sz * 1.7, height: sz * 0.6)
                    rotAngle = spreadAngle
                    let baseSpark = accentColor ?? Theme.warning
                    color = (i.isMultiple(of: 2) ? baseSpark : Theme.goldBright).opacity(alpha)
                }

                var subCtx = ctx
                subCtx.translateBy(x: px, y: py)
                subCtx.rotate(by: .radians(rotAngle))
                let path = Path(roundedRect: rect, cornerRadius: max(1.0, rect.height * 0.35))
                subCtx.fill(path, with: .color(color))
            }
        }
    }
}

/// Self-halting GPU particle burst of tumbling moss tufts and forest spores falling off pressed tavern buttons.
struct MossShedBurstLayer: View {
    let trigger: Int
    var cornerRadius: CGFloat = 14
    var density: CGFloat = 1.0

    var body: some View {
        BiomeBurstLayer(
            biome: .tavernMoss,
            trigger: trigger,
            cornerRadius: cornerRadius,
            density: density
        )
    }
}

/// Diagonal specular gold glint sweep + fluttering gold-leaf burst on tap for Royal Kingdom elements.
struct RoyalSheenOverlay: View {
    var cornerRadius: CGFloat = 16
    var trigger: Int = 0
    var ambientPeriodSeconds: Double = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweepProgress: CGFloat = -0.35
    @State private var flashOpacity: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(
                    colors: [
                        Color.clear,
                        Theme.kingdomGoldBright.opacity(0.42),
                        Color.white.opacity(0.55),
                        Theme.kingdomGoldBright.opacity(0.42),
                        Color.clear
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: 68, height: geo.size.height * 2.2)
                .rotationEffect(.degrees(22))
                .offset(x: (sweepProgress * (geo.size.width + 140)) - geo.size.width * 0.5 - 30)
                .opacity(flashOpacity)

                // Corner gold flare on tap
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Theme.kingdomGoldBright, lineWidth: 1.8)
                    .opacity(flashOpacity * 0.65)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(alignment: .top) {
                if !reduceMotion && trigger > 0 {
                    BiomeBurstLayer(biome: .royalKingdom, trigger: trigger, cornerRadius: cornerRadius, density: 0.85)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in
            runSweep()
        }
        .task(id: ambientPeriodSeconds) {
            guard ambientPeriodSeconds > 0, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(ambientPeriodSeconds))
                guard !Task.isCancelled else { return }
                runSweep(subtle: true)
            }
        }
    }

    private func runSweep(subtle: Bool = false) {
        guard !reduceMotion else { return }
        sweepProgress = -0.35
        flashOpacity = subtle ? 0.55 : 1.0
        withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: subtle ? 0.55 : 0.40)) {
            sweepProgress = 1.25
        }
        withAnimation(.easeOut(duration: subtle ? 0.50 : 0.38).delay(0.08)) {
            flashOpacity = 0.0
        }
    }
}

/// Shockwave ring + forged-steel spark burst for Arena (.combatObsidian) and World Boss interactions.
struct ArenaSparkOverlay: View {
    var cornerRadius: CGFloat = 15
    var accentColor: Color = Theme.warning
    var trigger: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringScale: CGFloat = 0.96
    @State private var ringOpacity: Double = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(accentColor, lineWidth: 2.0)
                .scaleEffect(ringScale)
                .opacity(ringOpacity)

            if !reduceMotion && trigger > 0 {
                BiomeBurstLayer(
                    biome: .combatObsidian,
                    trigger: trigger,
                    cornerRadius: cornerRadius,
                    density: 0.85,
                    accentColor: accentColor
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in
            guard !reduceMotion else { return }
            ringScale = 0.96
            ringOpacity = 0.72
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)) {
                ringScale = 1.07
                ringOpacity = 0.0
            }
        }
    }
}

/// Horizontal weathered timber grain + iron corner rivets overlay.
struct WeatheredWoodTextureOverlay: View {
    var cornerRadius: CGFloat = 14
    var showRivets: Bool = true

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Subtle plank grain striations
                Canvas { context, size in
                    let lines = 4
                    for idx in 1...lines {
                        let y = size.height * (CGFloat(idx) / CGFloat(lines + 1))
                        var p = Path()
                        p.move(to: CGPoint(x: 6, y: y))
                        p.addCurve(
                            to: CGPoint(x: size.width - 6, y: y + (idx.isMultiple(of: 2) ? 1.5 : -1.5)),
                            control1: CGPoint(x: size.width * 0.35, y: y - 2.0),
                            control2: CGPoint(x: size.width * 0.70, y: y + 2.0)
                        )
                        context.stroke(p, with: .color(Color.black.opacity(0.22)), lineWidth: 1)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

                if showRivets && geo.size.width > 72 && geo.size.height > 34 {
                    let inset = max(7, min(11, cornerRadius * 0.5))
                    VStack {
                        HStack {
                            rivetDot
                            Spacer()
                            rivetDot
                        }
                        Spacer()
                        HStack {
                            rivetDot
                            Spacer()
                            rivetDot
                        }
                    }
                    .padding(inset)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var rivetDot: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color(hex: "9CA3AF"), Color(hex: "374151")],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 3
                )
            )
            .frame(width: 4, height: 4)
            .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 0.6))
    }
}

/// Ornate Kingdom brass corner filigree overlay for Royal Castle / Armory / Shop / Achievement plaques.
struct RoyalFiligreeOverlay: View {
    var cornerRadius: CGFloat = 18
    var goldColor: Color = Theme.kingdomGold

    var body: some View {
        GeometryReader { geo in
            let r = min(cornerRadius, min(geo.size.width, geo.size.height) * 0.25)
            let len: CGFloat = 15

            ZStack {
                // Inner brass hairline bezel
                RoundedRectangle(cornerRadius: max(4, cornerRadius - 3), style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Theme.kingdomGoldBright.opacity(0.38),
                                goldColor.opacity(0.14),
                                Theme.kingdomBronze.opacity(0.28)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                    .padding(3)

                // Diamond corner accents hugging rounded curve
                Path { p in
                    // Top-left gold flourish
                    p.move(to: CGPoint(x: r + len, y: 2.5))
                    p.addLine(to: CGPoint(x: r + 2, y: 2.5))
                    p.addQuadCurve(to: CGPoint(x: 2.5, y: r + 2), control: CGPoint(x: 2.5, y: 2.5))
                    p.addLine(to: CGPoint(x: 2.5, y: r + len))

                    // Top-right gold flourish
                    p.move(to: CGPoint(x: geo.size.width - r - len, y: 2.5))
                    p.addLine(to: CGPoint(x: geo.size.width - r - 2, y: 2.5))
                    p.addQuadCurve(to: CGPoint(x: geo.size.width - 2.5, y: r + 2), control: CGPoint(x: geo.size.width - 2.5, y: 2.5))
                    p.addLine(to: CGPoint(x: geo.size.width - 2.5, y: r + len))

                    // Bottom-right
                    p.move(to: CGPoint(x: geo.size.width - 2.5, y: geo.size.height - r - len))
                    p.addLine(to: CGPoint(x: geo.size.width - 2.5, y: geo.size.height - r - 2))
                    p.addQuadCurve(to: CGPoint(x: geo.size.width - r - 2, y: geo.size.height - 2.5), control: CGPoint(x: geo.size.width - 2.5, y: geo.size.height - 2.5))
                    p.addLine(to: CGPoint(x: geo.size.width - r - len, y: geo.size.height - 2.5))

                    // Bottom-left
                    p.move(to: CGPoint(x: r + len, y: geo.size.height - 2.5))
                    p.addLine(to: CGPoint(x: r + 2, y: geo.size.height - 2.5))
                    p.addQuadCurve(to: CGPoint(x: 2.5, y: geo.size.height - r - 2), control: CGPoint(x: 2.5, y: geo.size.height - 2.5))
                    p.addLine(to: CGPoint(x: 2.5, y: geo.size.height - r - len))
                }
                .stroke(goldColor.opacity(0.85), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - GPU-Composited Two-Layer Combat Health Bar

/// High-performance GPU-scaled combat health bar with delayed white/gold damage drain trail.
struct CombatHealthBarView: View {
    let currentHP: Int
    let maxHP: Int
    let colors: [Color]
    var height: CGFloat = 10
    var showCriticalPulse: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trailingRatio: Double = 1.0
    @State private var impactFlashOpacity: Double = 0.0

    private var currentRatio: Double {
        let safeMax = max(1, maxHP)
        return max(0.0, min(1.0, Double(currentHP) / Double(safeMax)))
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.black.opacity(0.68))

            // Delayed damage drain tail
            Capsule()
                .fill(Theme.goldBright.opacity(0.82))
                .scaleEffect(x: max(0.001, trailingRatio), y: 1.0, anchor: .leading)
                .opacity(trailingRatio > currentRatio ? 0.92 : 0.0)

            // Active HP bar
            Capsule()
                .fill(
                    LinearGradient(
                        colors: showCriticalPulse ? [Theme.danger, Theme.warning] : colors,
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .scaleEffect(x: max(currentRatio > 0 ? 0.01 : 0.0, currentRatio), y: 1.0, anchor: .leading)

            // Instant impact glint on hit
            Capsule()
                .fill(Color.white.opacity(impactFlashOpacity))
        }
        .frame(height: height)
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
        )
        .onAppear {
            trailingRatio = currentRatio
        }
        .onChange(of: currentRatio) { oldVal, newVal in
            if reduceMotion {
                trailingRatio = newVal
                return
            }
            if newVal < oldVal {
                impactFlashOpacity = 0.45
                withAnimation(.easeOut(duration: 0.18)) {
                    impactFlashOpacity = 0.0
                }
                // Quick snap foreground, delayed drain tail
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.44).delay(0.18)) {
                    trailingRatio = newVal
                }
            } else {
                withAnimation(Theme.Motion.snappy) {
                    trailingRatio = newVal
                }
            }
        }
        .animation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.16), value: currentRatio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Health")
        .accessibilityValue("\(max(0, currentHP)) of \(max(1, maxHP))")
    }
}

// MARK: - AI Workout Camera Tactical Reticles ("Прицелы")

/// Reactive biomechanical targeting reticle HUD tailored per hero class.
struct RPGTacticalReticleOverlay: View {
    let characterClass: CharacterClass
    let isPersonDetected: Bool
    let isCorrectForm: Bool
    let repTrigger: Int
    var movementAmplitude: Double = 0.0
    var comboMultiplier: Double = 1.0
    var showStatusPill: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recoilScale: CGFloat = 1.0
    @State private var entryScale: CGFloat = 1.14
    @State private var entryOpacity: Double = 0.0
    @State private var shockScale: CGFloat = 0.72
    @State private var shockOpacity: Double = 0.0
    @State private var comboRotation: Double = 0.0
    @State private var scanRotation: Double = 0.0

    private var activeTint: Color {
        if !isPersonDetected {
            return Theme.warning
        }
        if !isCorrectForm {
            return Theme.danger
        }
        if movementAmplitude >= 0.78 {
            return Theme.success
        }
        return characterClass.themeColor
    }

    private var isComboActive: Bool {
        comboMultiplier >= 1.5
    }

    private var statusBadgeText: LocalizedStringKey {
        if !isPersonDetected { return "SCANNING TARGET" }
        if !isCorrectForm { return "ADJUST FORM" }
        return "TARGET LOCKED"
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let frameW = min(w * 0.80, 340)
            let frameH = min(h * 0.72, 460)
            let lockInset: CGFloat = isPersonDetected ? 0 : 14
            let centerSize = min(frameW * 0.56, 190)

            ZStack {
                // 1. Tactical Outer Framing Brackets + Elevation Ruler Ticks
                ZStack {
                    tacticalCorners(width: frameW, height: frameH, inset: lockInset)

                    // Side vertical vernier ruler marks with real-time rep depth gauge bead
                    HStack {
                        vernierGauge(count: 7, amplitude: movementAmplitude)
                        Spacer()
                        vernierGauge(count: 7, amplitude: movementAmplitude)
                    }
                    .frame(width: max(40, frameW - 14), height: frameH * 0.45)

                    // Outer combo runic orbit ring when speed combo >= 1.5x
                    if isComboActive {
                        Circle()
                            .stroke(
                                Theme.kingdomGoldBright.opacity(0.55),
                                style: StrokeStyle(lineWidth: 1.8, dash: [14, 10, 4, 10])
                            )
                            .frame(width: centerSize + 28, height: centerSize + 28)
                            .rotationEffect(.degrees(comboRotation))
                            .transition(.opacity)
                    }

                    // Rep strike shockwave halo burst
                    Circle()
                        .stroke(characterClass.themeColor, lineWidth: 2.4)
                        .frame(width: centerSize, height: centerSize)
                        .scaleEffect(shockScale)
                        .opacity(shockOpacity)

                    // Class-specific central aiming sight
                    classCenterReticle
                        .frame(width: centerSize, height: centerSize)
                        .rotationEffect(.degrees(isPersonDetected || reduceMotion ? 0 : scanRotation * 0.25))
                        .scaleEffect(recoilScale)
                }
                .frame(width: frameW, height: frameH)
                .shadow(color: Color.black.opacity(0.75), radius: 3, x: 0, y: 1)
                .scaleEffect(reduceMotion ? 1.0 : entryScale)
                .opacity(reduceMotion ? 1.0 : entryOpacity)
                .position(x: w * 0.5, y: h * 0.49)

                // 2. Top Tactical Lock Readout Pill (subtle, legible over video)
                if showStatusPill {
                VStack {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(activeTint)
                            .frame(width: 7, height: 7)
                        Text(statusBadgeText)
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                            .tracking(1.1)
                        if isComboActive {
                            Text(String(format: "x%.1f", comboMultiplier))
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Theme.kingdomGold.opacity(0.22))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.62))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(activeTint.opacity(0.55), lineWidth: 1))
                    .padding(.top, max(8, (h - frameH) * 0.5 - 26))

                    Spacer()
                }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion {
                entryScale = 1.0
                entryOpacity = 1.0
            } else {
                entryScale = 1.14
                entryOpacity = 0.0
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.34)) {
                    entryScale = 1.0
                    entryOpacity = 1.0
                }
            }
            syncScanRotation()
        }
        .onChange(of: isPersonDetected) { _, _ in
            syncScanRotation()
        }
        .onChange(of: reduceMotion) { _, _ in
            syncScanRotation()
        }
        .animation(reduceMotion ? nil : Theme.Motion.snappy, value: isPersonDetected)
        .animation(reduceMotion ? nil : Theme.Motion.snappy, value: isCorrectForm)
        .animation(reduceMotion ? nil : Theme.Motion.snappy, value: isComboActive)
        .onChange(of: isComboActive) { _, active in
            guard active && !reduceMotion else {
                comboRotation = 0.0
                return
            }
            withAnimation(.linear(duration: 8.0).repeatForever(autoreverses: false)) {
                comboRotation = 360.0
            }
        }
        .onChange(of: repTrigger) { _, _ in
            guard !reduceMotion else { return }
            recoilScale = 1.10
            shockScale = 0.72
            shockOpacity = 0.78
            withAnimation(.spring(duration: 0.24, bounce: 0.26)) {
                recoilScale = 1.0
            }
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.36)) {
                shockScale = 1.32
                shockOpacity = 0.0
            }
        }
    }

    private func syncScanRotation() {
        if isPersonDetected || reduceMotion {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                scanRotation = 0.0
            }
        } else {
            withAnimation(.linear(duration: 14.0).repeatForever(autoreverses: false)) {
                scanRotation = 360.0
            }
        }
    }

    @ViewBuilder
    private func tacticalCorners(width: CGFloat, height: CGFloat, inset: CGFloat) -> some View {
        let len: CGFloat = 28
        Canvas { ctx, size in
            let r = CGRect(
                x: max(4, inset),
                y: max(4, inset),
                width: max(20, size.width - inset * 2),
                height: max(20, size.height - inset * 2)
            )
            var p = Path()
            // Top-left
            p.move(to: CGPoint(x: r.minX, y: r.minY + len))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX + len, y: r.minY))
            // Top-right
            p.move(to: CGPoint(x: r.maxX - len, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + len))
            // Bottom-right
            p.move(to: CGPoint(x: r.maxX, y: r.maxY - len))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX - len, y: r.maxY))
            // Bottom-left
            p.move(to: CGPoint(x: r.minX + len, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY - len))

            ctx.stroke(
                p,
                with: .color(Color.black.opacity(0.60)),
                style: StrokeStyle(lineWidth: 5.0, lineCap: .square)
            )
            ctx.stroke(
                p,
                with: .color(activeTint.opacity(isPersonDetected ? 0.96 : 0.82)),
                style: StrokeStyle(
                    lineWidth: 2.8,
                    lineCap: .square,
                    dash: isPersonDetected ? [] : [8, 5]
                )
            )
        }
        .frame(width: width, height: height)
    }

    private func vernierGauge(count: Int, amplitude: Double) -> some View {
        let clamped = max(0.0, min(1.0, amplitude))
        return GeometryReader { geo in
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { idx in
                        Rectangle()
                            .fill(activeTint.opacity(idx == count / 2 ? 0.90 : 0.58))
                            .frame(width: idx == count / 2 ? 14 : 8, height: 2.0)
                        if idx < count - 1 {
                            Spacer()
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                // Live biomechanical depth tracker bead
                if isPersonDetected {
                    Circle()
                        .fill(clamped >= 0.78 ? Theme.success : Theme.kingdomGoldBright)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color.black.opacity(0.85), lineWidth: 1.5))
                        .offset(y: CGFloat(clamped) * max(1, geo.size.height - 9))
                        .animation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.10), value: clamped)
                }
            }
        }
        .frame(width: 18)
    }

    @ViewBuilder
    private var classCenterReticle: some View {
        switch characterClass {
        case .archer:
            // Precision bow sight & rangefinder crosshairs
            ZStack {
                Circle()
                    .stroke(
                        activeTint.opacity(0.82),
                        style: StrokeStyle(lineWidth: 2.2, dash: isPersonDetected ? [16, 8] : [7, 6])
                    )
                Circle()
                    .stroke(activeTint.opacity(0.58), lineWidth: 1.5)
                    .padding(24)

                // Horizontal & vertical sight pins
                HStack {
                    Rectangle().fill(activeTint.opacity(0.90)).frame(width: 22, height: 2.2)
                    Spacer()
                    Rectangle().fill(activeTint.opacity(0.90)).frame(width: 22, height: 2.2)
                }
                VStack {
                    Rectangle().fill(activeTint.opacity(0.90)).frame(width: 2.2, height: 22)
                    Spacer()
                    Rectangle().fill(activeTint.opacity(0.90)).frame(width: 2.2, height: 22)
                }

                // Center aiming crosshair
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(activeTint)
            }

        case .swordsman:
            // Heavy Vanguard siege calipers & strike cross
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        activeTint.opacity(0.80),
                        style: StrokeStyle(lineWidth: 2.4, dash: [22, 12])
                    )
                    .rotationEffect(.degrees(45))
                    .padding(18)

                Circle()
                    .stroke(activeTint.opacity(0.62), lineWidth: 1.8)
                    .padding(32)

                Image(systemName: "scope")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(activeTint)
            }

        case .mage:
            // Arcane astrolabe concentric sight
            ZStack {
                Circle()
                    .stroke(
                        activeTint.opacity(0.82),
                        style: StrokeStyle(lineWidth: 2.2, dash: [12, 6, 4, 6])
                    )
                Circle()
                    .stroke(activeTint.opacity(0.58), lineWidth: 1.5)
                    .padding(20)

                ForEach(0..<4, id: \.self) { idx in
                    Image(systemName: "diamond.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(activeTint)
                        .offset(y: -86)
                        .rotationEffect(.degrees(Double(idx) * 90))
                }

                Image(systemName: "sparkle")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(activeTint)
            }

        case .healer:
            // Sacred Sanctuary halo sight
            ZStack {
                Circle()
                    .stroke(activeTint.opacity(0.82), lineWidth: 2.2)
                Circle()
                    .stroke(
                        activeTint.opacity(0.62),
                        style: StrokeStyle(lineWidth: 1.8, dash: [7, 7])
                    )
                    .padding(16)

                Image(systemName: "cross.circle")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(activeTint)
            }
        }
    }
}

// MARK: - Camera Setup Diagram Hint (Before Workout)

struct ExerciseCameraSetupGuideCard: View {
    let characterClass: CharacterClass

    private var framingHint: LocalizedStringKey {
        switch characterClass {
        case .archer:
            return "Place phone ~2m away, full body visible (front or 45°–90° angle) for deep Squats."
        case .mage:
            return "Place phone low ~1.5–2m away (front or 45°–90° angle) so shoulders, elbows, and hips stay in frame for Push-ups."
        case .swordsman:
            return "Place phone ~2m away showing overhead bar, hands, shoulders, and hips for Pull-ups."
        case .healer:
            return "Front or 45°–90° angle at ~1.5–2m distance showing shoulders, elbows, and hips for Dips."
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(characterClass.themeColor.opacity(0.14))
                    .frame(width: 44, height: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(characterClass.themeColor.opacity(0.45), lineWidth: 1)
                    )
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(characterClass.themeColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("CAMERA FRAMING GUIDE")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(characterClass.themeColor)
                Text(framingHint)
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            ObsidianSurfaceBackground(cornerRadius: 16, accentColor: characterClass.themeColor, opacity: 0.90, biome: .tavernMoss)
        )
    }
}

// MARK: - Unified Tactical Camera + Permission + Reticle Surface

/// Shared camera viewport layer across Training Camp, Arena, Dungeon Run, and Boss Raids:
/// renders the live camera feed, graceful Simulator / Denied-permission states, pose skeleton,
/// and the class-specific reactive tactical reticle ("прицел").
struct RPGTacticalCameraSurface: View {
    @ObservedObject var cameraManager: CameraManager
    let characterClass: CharacterClass
    let rawJoints: [VNHumanBodyPoseObservation.JointName: CGPoint]
    let isPersonDetected: Bool
    let isCorrectForm: Bool
    let repCount: Int
    var movementAmplitude: Double = 0.0
    var comboMultiplier: Double = 1.0
    var showSwitchCameraButton: Bool = true
    var showReticle: Bool = false
    var showReticleStatusPill: Bool = false
    var isSessionPausedForOverlay: Bool = false

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if cameraManager.isSimulator {
                LinearGradient(
                    colors: [Color(hex: "0C0E14"), Color(hex: "141923"), Color(hex: "090B0E")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                GeometryReader { geo in
                    Path { path in
                        let step: CGFloat = 44
                        for x in stride(from: 0, to: geo.size.width, by: step) {
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: geo.size.height))
                        }
                        for y in stride(from: 0, to: geo.size.height, by: step) {
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: geo.size.width, y: y))
                        }
                    }
                    .stroke(characterClass.themeColor.opacity(0.14), lineWidth: 0.6)
                }
            } else if cameraManager.authorizationStatus == .denied || cameraManager.authorizationStatus == .restricted {
                Color(hex: "0B0C10")

                VStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Theme.warning)
                    Text("Camera Access Required")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(LocalizedStringKey(
                        cameraManager.authorizationStatus == .restricted
                            ? "Camera access is restricted on this device (Screen Time or device policy)."
                            : "Enable Camera permission in Settings so AI Pose Tracking can count your reps."
                    ))
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)

                    #if canImport(UIKit)
                    if cameraManager.authorizationStatus == .denied {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                        .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 11))
                        .frame(maxWidth: 210)
                    }
                    #endif
                }
                .padding(20)
                .tavernCard(cornerRadius: 18, padding: 0, accentColor: Theme.warning, showMoss: false)
                .padding(.horizontal, 24)
            } else if let errorMsg = cameraManager.cameraError {
                Color(hex: "0B0C10")

                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Theme.danger)
                    Text("Camera Unavailable")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(LocalizedStringKey(errorMsg))
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)

                    Button("RETRY CAMERA") {
                        HapticManager.selection()
                        cameraManager.startOrConfigureSession()
                    }
                    .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 11))
                    .frame(maxWidth: 210)
                }
                .padding(20)
                .tavernCard(cornerRadius: 18, padding: 0, accentColor: Theme.danger, showMoss: false)
                .padding(.horizontal, 24)
            } else {
                CameraPreview(session: cameraManager.session) { layer in
                    cameraManager.attachPreviewLayer(layer)
                }
            }

            if cameraManager.isSimulator || (cameraManager.isAuthorized && cameraManager.cameraError == nil) {
                PoseOverlayView(
                    joints: rawJoints,
                    themeColor: characterClass.themeColor,
                    videoAspect: cameraManager.videoAspectRatio
                )

                if showReticle {
                    RPGTacticalReticleOverlay(
                        characterClass: characterClass,
                        isPersonDetected: isPersonDetected,
                        isCorrectForm: isCorrectForm,
                        repTrigger: repCount,
                        movementAmplitude: movementAmplitude,
                        comboMultiplier: comboMultiplier,
                        showStatusPill: showReticleStatusPill
                    )
                }
            }

            if cameraManager.isInterrupted {
                VStack {
                    HStack(spacing: 8) {
                        Image(systemName: "pause.circle.fill")
                            .foregroundStyle(Theme.warning)
                        Text("Camera Interrupted — Paused")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.75))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Theme.warning.opacity(0.6), lineWidth: 1))
                    .padding(.top, 56)
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            if showSwitchCameraButton && !cameraManager.isSimulator && cameraManager.isAuthorized && cameraManager.cameraError == nil {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            HapticManager.selection()
                            cameraManager.switchCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.black.opacity(0.60))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                                .contentShape(Circle())
                        }
                        .buttonStyle(TactileButtonStyle())
                        .accessibilityLabel("Switch Camera")
                        .padding(.trailing, 14)
                        .padding(.top, 14)
                    }
                    Spacer()
                }
            }
        }
        .onAppear {
            ASCIIBackgroundEventBus.shared.setCameraActive(true)
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = true
            #endif
        }
        .onDisappear {
            ASCIIBackgroundEventBus.shared.setCameraActive(false)
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = false
            #endif
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                let activeCamera = !cameraManager.isSimulator && !isSessionPausedForOverlay
                #if canImport(UIKit)
                UIApplication.shared.isIdleTimerDisabled = !isSessionPausedForOverlay
                #endif
                if activeCamera {
                    cameraManager.checkPermission()
                }
            } else {
                #if canImport(UIKit)
                UIApplication.shared.isIdleTimerDisabled = false
                #endif
                cameraManager.stopSession()
            }
        }
        .onChange(of: isSessionPausedForOverlay) { _, paused in
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = (scenePhase == .active && !paused)
            #endif
            if paused {
                cameraManager.stopSession()
            } else if scenePhase == .active && !cameraManager.isSimulator {
                cameraManager.checkPermission()
            }
        }
        .onChange(of: isPersonDetected) { oldDetected, newDetected in
            if !oldDetected && newDetected && !isSessionPausedForOverlay && scenePhase == .active {
                FitRPGAudioEngine.shared.play(.cameraTargetLock, volumeMultiplier: 0.78)
            }
        }
    }
}

// MARK: - Deterministic Impact Shake Modifier (No CGFloat.random in body)

private struct RPGImpactShakeValues {
    var x: CGFloat = 0
}

private struct RPGImpactShakeModifier: ViewModifier {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: RPGImpactShakeValues(), trigger: trigger) { view, val in
                view.offset(x: val.x)
            } keyframes: { _ in
                KeyframeTrack(\.x) {
                    CubicKeyframe(-8, duration: 0.04)
                    CubicKeyframe(8, duration: 0.04)
                    CubicKeyframe(-5, duration: 0.04)
                    CubicKeyframe(4, duration: 0.04)
                    CubicKeyframe(0, duration: 0.04)
                }
            }
        }
    }
}

extension View {
    func rpgImpactShake(trigger: Int) -> some View {
        modifier(RPGImpactShakeModifier(trigger: trigger))
    }
}

// MARK: - Physical Detent Rotary Knob (`dqnamo` Lab Adapter)

/// Tactile machined rotary dial with angular detents, haptic clicks, and monospaced numeric readout.
struct RPGDetentKnob: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 5
    var accentColor: Color = Theme.mossBright
    var size: CGFloat = 58
    var accessibilityLabel: String = "Target Value"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragStartValue: Int? = nil

    private var clampedValue: Int {
        min(range.upperBound, max(range.lowerBound, value))
    }

    private var normalizedProgress: Double {
        let span = max(1, range.upperBound - range.lowerBound)
        return Double(clampedValue - range.lowerBound) / Double(span)
    }

    private var dialAngleDegrees: Double {
        -135.0 + normalizedProgress * 270.0
    }

    private var tickAngles: [Double] {
        let totalSteps = max(2, min(18, (range.upperBound - range.lowerBound) / max(1, step) + 1))
        return (0..<totalSteps).map { idx in
            let frac = Double(idx) / Double(max(1, totalSteps - 1))
            return -135.0 + frac * 270.0
        }
    }

    var body: some View {
        ZStack {
            ForEach(Array(tickAngles.enumerated()), id: \.offset) { idx, deg in
                let tickProgress = Double(idx) / Double(max(1, tickAngles.count - 1))
                let isLit = tickProgress <= normalizedProgress + 0.001
                Capsule()
                    .fill(isLit ? accentColor : Color.white.opacity(0.18))
                    .frame(width: 2.0, height: idx == 0 || idx == tickAngles.count - 1 ? 6 : 4)
                    .offset(y: -(size * 0.56))
                    .rotationEffect(.degrees(deg))
            }

            Circle()
                .fill(Color(hex: "090A0D"))
                .frame(width: size, height: size)
                .overlay(
                    Circle().stroke(Color.white.opacity(0.14), lineWidth: 1)
                )

            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "282C36"), Color(hex: "14171D")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: size * 0.78, height: size * 0.78)
                .overlay(
                    Circle().stroke(accentColor.opacity(0.45), lineWidth: 1)
                )
                .overlay(alignment: .top) {
                    Capsule()
                        .fill(accentColor)
                        .frame(width: 3, height: size * 0.19)
                        .padding(.top, 5)
                }
                .rotationEffect(.degrees(dialAngleDegrees))
                .animation(reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.85), value: dialAngleDegrees)
        }
        .frame(width: size + 16, height: size + 16)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { drag in
                    if dragStartValue == nil {
                        dragStartValue = clampedValue
                    }
                    let base = dragStartValue ?? clampedValue
                    let span = Double(max(1, range.upperBound - range.lowerBound))
                    let delta = (-drag.translation.height + drag.translation.width * 0.6) / 110.0 * span
                    let raw = Double(base) + delta
                    let snapped = Int((raw / Double(max(1, step))).rounded()) * max(1, step)
                    let clamped = min(range.upperBound, max(range.lowerBound, snapped))
                    if clamped != value {
                        value = clamped
                        HapticManager.selection()
                    }
                }
                .onEnded { _ in
                    dragStartValue = nil
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue("\(clampedValue)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                let next = min(range.upperBound, clampedValue + step)
                if next != value { value = next; HapticManager.selection() }
            case .decrement:
                let prev = max(range.lowerBound, clampedValue - step)
                if prev != value { value = prev; HapticManager.selection() }
            @unknown default:
                break
            }
        }
    }
}

// MARK: - Hold-to-Confirm Tactile Seal (Zero Scroll Conflict)

/// Press-and-hold confirmation control with perimeter fill progress and midpoint/completion haptics.
struct HoldToConfirmButton: View {
    let title: String
    var holdingTitle: String = "KEEP HOLDING..."
    var icon: String = "flame.fill"
    var accentColor: Color = Theme.kingdomGoldBright
    var textColor: Color = Theme.textPrimary
    var holdDuration: TimeInterval = 0.9
    var biome: RPGBiome = .combatObsidian
    var isDisabled: Bool = false
    let onConfirm: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPressing: Bool = false
    @State private var pressStartDate: Date? = nil
    @State private var progress: CGFloat = 0.0
    @State private var lastMilestone: Int = 0
    @State private var burstTrigger: Int = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPressing)) { timeline in
            let liveProgress = currentProgress(at: timeline.date)
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDisabled ? Color.gray.opacity(0.16) : Color(hex: "12151C"))

                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(accentColor.opacity(isPressing ? 0.28 : 0.0))
                        .frame(width: geo.size.width * liveProgress)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: 7) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                    Text(LocalizedStringKey(isPressing ? holdingTitle : title))
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(isDisabled ? Theme.textMuted : textColor)
                .padding(.horizontal, 14)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isDisabled ? Color.white.opacity(0.08) : accentColor.opacity(isPressing ? 0.95 : 0.42), lineWidth: isPressing ? 1.8 : 1.1)
            )
            .overlay(alignment: .top) {
                if !reduceMotion && burstTrigger > 0 {
                    BiomeBurstLayer(biome: biome, trigger: burstTrigger, cornerRadius: 14, density: 0.9, accentColor: accentColor)
                }
            }
            .scaleEffect(!reduceMotion && isPressing ? 0.98 : 1.0)
            .animation(reduceMotion ? nil : Theme.Motion.press, value: isPressing)
            .onChange(of: liveProgress) { _, val in
                let bucket = Int(val * 3.0)
                if isPressing && bucket > lastMilestone && bucket < 3 {
                    lastMilestone = bucket
                    HapticManager.light()
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onLongPressGesture(
            minimumDuration: max(0.35, holdDuration),
            maximumDistance: 24,
            pressing: { pressing in
                guard !isDisabled else { return }
                if pressing {
                    isPressing = true
                    pressStartDate = Date()
                    lastMilestone = 0
                    HapticManager.light()
                } else {
                    isPressing = false
                    pressStartDate = nil
                    progress = 0
                }
            },
            perform: {
                guard !isDisabled else { return }
                isPressing = false
                pressStartDate = nil
                progress = 0
                burstTrigger += 1
                HapticManager.heavy()
                onConfirm()
            }
        )
        .opacity(isDisabled ? 0.6 : 1.0)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Double tap to confirm")
        .accessibilityAction {
            guard !isDisabled else { return }
            burstTrigger += 1
            HapticManager.heavy()
            onConfirm()
        }
    }

    private func currentProgress(at now: Date) -> CGFloat {
        guard isPressing, let start = pressStartDate else { return progress }
        let elapsed = now.timeIntervalSince(start)
        return max(0, min(1, CGFloat(elapsed / max(0.35, holdDuration))))
    }
}

// MARK: - ASCII Scramble Reveal Text (`widgets-cookbook.md` Adapter)

/// Reveals celebratory milestone titles via short left-to-right ASCII glyph decoding.
struct ASCIIScrambleText: View {
    let text: String
    var triggerKey: String = ""
    var font: Font = .system(size: 14, weight: .black, design: .monospaced)
    var color: Color = Theme.kingdomGoldBright

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rendered: String = ""

    private static let scrambleGlyphs: [Swift.Character] = Array(".:+*ox#")

    var body: some View {
        Text(rendered.isEmpty ? text : rendered)
            .font(font)
            .foregroundStyle(color)
            .task(id: "\(text)_\(triggerKey)") {
                guard !reduceMotion, !text.isEmpty else {
                    rendered = text
                    return
                }
                let chars = Array(text)
                let totalSteps = min(14, max(8, chars.count))
                for step in 1...totalSteps {
                    guard !Task.isCancelled else { return }
                    let locked = Int((Double(step) / Double(totalSteps)) * Double(chars.count))
                    var buffer = String()
                    buffer.reserveCapacity(chars.count)
                    for (idx, ch) in chars.enumerated() {
                        if ch == " " || idx < locked {
                            buffer.append(ch)
                        } else {
                            let glyphIdx = (idx &* 7 &+ step &* 3) % Self.scrambleGlyphs.count
                            buffer.append(Self.scrambleGlyphs[glyphIdx])
                        }
                    }
                    rendered = buffer
                    try? await Task.sleep(for: .milliseconds(26))
                }
                rendered = text
            }
    }
}
