import SwiftUI
#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#elseif canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
#endif

enum BackgroundType: String, Codable {
    case general = "rpg_bg_wilderness"
    case village = "bg_village"
    case castle = "bg_castle"
    case forest = "bg_green_forest"
    case mountain = "bg_valley_mountains"

    // Tab & Screen Specific DND/RPG Environs
    case tavern = "bg_tavern"
    case arena = "bg_arena"
    case trainingRuins = "bg_training_ruins"
    case clanHall = "bg_clan_hall"
    case shop = "bg_shop"
}

// MARK: - Static Seed & Artwork Caches (Zero Per-Frame Allocation)

private struct AmbientSeed {
    let index: Int
    let startX: CGFloat
    let phase: Double
    let cycleDuration: Double
    let swayAmplitude: CGFloat
    let swayFrequency: Double
    let size: CGSize
    let primaryColor: Color
    let secondaryColor: Color
    let glowOpacity: Double
    let baseOpacity: Double
    let kind: ParticleKind

    enum ParticleKind {
        case ember
        case spore
        case leaf
        case sparkle
        case dustMote
        case snowAsh
    }
}

private struct StarSeed {
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let phase: Double
    let speed: Double
}

@MainActor
private enum BackgroundAssetCache {
    static let stars: [StarSeed] = {
        (0..<36).map { i in
            let rx = ((i * 29) + 17) % 98 + 1
            let ry = ((i * 43) + 7) % 96 + 2
            return StarSeed(
                x: CGFloat(rx) / 100.0,
                y: CGFloat(ry) / 100.0,
                size: 1.2 + CGFloat(i % 4) * 0.45,
                phase: Double(i) * 0.85,
                speed: 1.3 + Double(i % 5) * 0.45
            )
        }
    }()

    static var particleCache: [BackgroundType: [AmbientSeed]] = [:]
    static let imageCache: NSCache<NSString, PlatformImage> = {
        let cache = NSCache<NSString, PlatformImage>()
        cache.countLimit = 12
        return cache
    }()

    static func particles(for type: BackgroundType) -> [AmbientSeed] {
        if let cached = particleCache[type] {
            return cached
        }
        let generated = makeParticles(for: type)
        particleCache[type] = generated
        return generated
    }

    static func image(named name: String) -> PlatformImage? {
        let key = name as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached
        }
        if let loaded = loadBundledImage(named: name) {
            imageCache.setObject(loaded, forKey: key)
            return loaded
        }
        return nil
    }

    private static func makeParticles(for type: BackgroundType) -> [AmbientSeed] {
        let count: Int
        switch type {
        case .arena, .tavern, .shop, .trainingRuins: count = 20
        case .general, .clanHall, .mountain: count = 18
        default: count = 14
        }

        return (0..<count).map { i in
            let fracX = CGFloat(((i * 37 + 19) % 100)) / 100.0
            let phase = Double((i * 53 + 11) % 100) / 100.0
            let duration = 9.0 + Double(i % 7) * 2.1

            switch type {
            case .tavern:
                return AmbientSeed(
                    index: i, startX: 0.12 + fracX * 0.78, phase: phase,
                    cycleDuration: duration * 0.9,
                    swayAmplitude: CGFloat(10 + (i % 4) * 5), swayFrequency: 1.2 + Double(i % 3) * 0.4,
                    size: CGSize(width: CGFloat(3 + i % 4), height: CGFloat(3 + i % 4)),
                    primaryColor: Color(hex: "FBBF24"), secondaryColor: Theme.mossBright,
                    glowOpacity: 0.28, baseOpacity: 0.75, kind: i % 3 == 0 ? .leaf : .ember
                )
            case .arena:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 6.5 + Double(i % 5) * 1.4,
                    swayAmplitude: CGFloat(14 + (i % 5) * 4), swayFrequency: 1.9 + Double(i % 4) * 0.5,
                    size: CGSize(width: CGFloat(2.5 + Double(i % 3)), height: CGFloat(4.5 + Double(i % 4))),
                    primaryColor: Color(hex: "FBBF24"), secondaryColor: Color(hex: "EF4444"),
                    glowOpacity: 0.25, baseOpacity: 0.85, kind: .ember
                )
            case .trainingRuins:
                let isLeaf = i % 2 == 0
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: isLeaf ? 14.0 + Double(i % 4) * 2.5 : duration,
                    swayAmplitude: CGFloat(12 + (i % 4) * 5), swayFrequency: 1.4 + Double(i % 3) * 0.3,
                    size: CGSize(width: CGFloat(isLeaf ? 7 : 4 + i % 4), height: CGFloat(isLeaf ? 7 : 4 + i % 4)),
                    primaryColor: Theme.mossBright, secondaryColor: Color(hex: "34D399"),
                    glowOpacity: isLeaf ? 0.12 : 0.24, baseOpacity: 0.78, kind: isLeaf ? .leaf : .spore
                )
            case .clanHall:
                return AmbientSeed(
                    index: i, startX: 0.14 + fracX * 0.72, phase: phase,
                    cycleDuration: duration * 1.2,
                    swayAmplitude: CGFloat(8 + (i % 3) * 4), swayFrequency: 0.9 + Double(i % 3) * 0.25,
                    size: CGSize(width: CGFloat(3 + i % 4), height: CGFloat(3 + i % 4)),
                    primaryColor: Theme.kingdomGoldBright, secondaryColor: Theme.kingdomGold,
                    glowOpacity: 0.28, baseOpacity: 0.75, kind: i % 4 == 0 ? .sparkle : .dustMote
                )
            case .shop:
                let isSparkle = i % 3 != 0
                return AmbientSeed(
                    index: i, startX: 0.15 + fracX * 0.75, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(10 + (i % 3) * 4), swayFrequency: 1.5,
                    size: CGSize(width: CGFloat(isSparkle ? 7 + i % 5 : 4 + i % 3), height: CGFloat(isSparkle ? 7 + i % 5 : 4 + i % 3)),
                    primaryColor: i % 2 == 0 ? Theme.kingdomGoldBright : Theme.kingdomGold,
                    secondaryColor: Color(hex: "F97316"),
                    glowOpacity: 0.26, baseOpacity: 0.85, kind: isSparkle ? .sparkle : .ember
                )
            case .mountain:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 11.0 + Double(i % 5) * 2.0,
                    swayAmplitude: CGFloat(12 + (i % 4) * 5), swayFrequency: 1.3,
                    size: CGSize(width: CGFloat(3 + i % 3), height: CGFloat(3 + i % 3)),
                    primaryColor: Color(hex: "67E8F9"), secondaryColor: Color.white.opacity(0.85),
                    glowOpacity: 0.16, baseOpacity: 0.70, kind: .snowAsh
                )
            case .castle:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration * 0.9,
                    swayAmplitude: CGFloat(10 + (i % 4) * 4), swayFrequency: 1.7,
                    size: CGSize(width: CGFloat(3 + i % 3), height: CGFloat(4 + i % 3)),
                    primaryColor: Theme.kingdomGold, secondaryColor: Color(hex: "EF4444"),
                    glowOpacity: 0.24, baseOpacity: 0.78, kind: .ember
                )
            case .village:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 13.0 + Double(i % 5) * 2.0,
                    swayAmplitude: CGFloat(14 + (i % 4) * 4), swayFrequency: 1.5,
                    size: CGSize(width: CGFloat(6 + i % 4), height: CGFloat(6 + i % 4)),
                    primaryColor: Color(hex: "FDE68A"), secondaryColor: Theme.mossBright,
                    glowOpacity: 0.10, baseOpacity: 0.72, kind: .leaf
                )
            case .forest:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(16 + (i % 5) * 4), swayFrequency: 1.3,
                    size: CGSize(width: CGFloat(4 + i % 4), height: CGFloat(4 + i % 4)),
                    primaryColor: Theme.mossBright, secondaryColor: Color(hex: "67E8F9"),
                    glowOpacity: 0.26, baseOpacity: 0.85, kind: .spore
                )
            case .general:
                let isLeaf = i % 3 == 0
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(14 + (i % 4) * 5), swayFrequency: 1.4,
                    size: CGSize(width: CGFloat(isLeaf ? 7 : 4 + i % 4), height: CGFloat(isLeaf ? 7 : 4 + i % 4)),
                    primaryColor: Theme.mossBright, secondaryColor: Theme.kingdomGold,
                    glowOpacity: isLeaf ? 0.12 : 0.24, baseOpacity: 0.80, kind: isLeaf ? .leaf : .spore
                )
            }
        }
    }
}

struct AnimatedBackgroundView: View {
    let backgroundType: BackgroundType
    /// Set to `false` behind live camera feeds, dense shops, or leaderboards to save GPU/battery and maintain sharp readability.
    var isAnimated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(backgroundType: BackgroundType = .general, isAnimated: Bool = true) {
        self.backgroundType = backgroundType
        self.isAnimated = isAnimated
    }

    private var shouldRunTimeline: Bool {
        isAnimated && !reduceMotion && scenePhase == .active
    }

    var body: some View {
        Group {
            if shouldRunTimeline {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: false)) { timeline in
                    backgroundScene(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                backgroundScene(time: 0)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func backgroundScene(time: TimeInterval) -> some View {
        GeometryReader { geo in
            ZStack {
                baseArtworkLayer(size: geo.size, time: time)

                if shouldRunTimeline {
                    CanvasAtmosphericLayer(
                        type: backgroundType,
                        particles: BackgroundAssetCache.particles(for: backgroundType),
                        stars: BackgroundAssetCache.stars,
                        time: time
                    )
                }

                readabilityOverlay
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func baseArtworkLayer(size: CGSize, time: TimeInterval) -> some View {
        let animateParallax = shouldRunTimeline
        let panX: CGFloat = animateParallax ? CGFloat(sin(time * 0.21) * 7.0) : 0
        let panY: CGFloat = animateParallax ? CGFloat(cos(time * 0.16) * 5.0) : 0
        let zoom: CGFloat = animateParallax ? CGFloat(1.06 + 0.012 * sin(time * 0.14)) : 1.03

        if let uiImage = BackgroundAssetCache.image(named: backgroundType.rawValue) {
            Image(platformImage: uiImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .scaleEffect(zoom)
                .offset(x: panX, y: panY)
                .clipped()
        } else {
            ZStack {
                Theme.background
                RadialGradient(
                    colors: [
                        (backgroundType.biome == .royalKingdom ? Theme.kingdomGold : Theme.mossMid).opacity(0.28),
                        Theme.primary.opacity(0.12),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 480
                )
            }
        }
    }

    private var readabilityOverlay: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black.opacity(0.62),
                    Color.black.opacity(0.24),
                    Color.black.opacity(0.36),
                    Color.black.opacity(0.74)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color.clear, Color.black.opacity(0.45)],
                center: .center,
                startRadius: 150,
                endRadius: 520
            )
        }
    }
}

// MARK: - Asset Loading (Assets.car + Bundle Fallback)

fileprivate func loadBundledImage(named name: String) -> PlatformImage? {
    #if canImport(UIKit)
    if let img = UIImage(named: name, in: .main, compatibleWith: nil) {
        return img
    }
    if let path = Bundle.main.path(forResource: name, ofType: "png"),
       let img = UIImage(contentsOfFile: path) {
        return img
    }
    return nil
    #elseif canImport(AppKit)
    if let img = NSImage(named: name) {
        return img
    }
    if let path = Bundle.main.path(forResource: name, ofType: "png"),
       let img = NSImage(contentsOfFile: path) {
        return img
    }
    return nil
    #endif
}

extension Image {
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #elseif canImport(AppKit)
        self.init(nsImage: platformImage)
        #endif
    }
}

extension View {
    func loadLocalAvatar(named name: String) -> PlatformImage? {
        let resolvedName = BattleAvatar.canonicalName(name) ?? "avatar_knight"
        return BattleAvatar.loadPlatformImage(named: resolvedName)
            ?? BattleAvatar.loadPlatformImage(named: "avatar_knight")
    }
}

// MARK: - Lightweight Atmospheric Canvas (No Heavy Filters / No Per-Frame Shadow Passes)

private struct CanvasAtmosphericLayer: View {
    let type: BackgroundType
    let particles: [AmbientSeed]
    let stars: [StarSeed]
    let time: TimeInterval

    var body: some View {
        Canvas { context, canvasSize in
            drawSceneAtmosphere(in: &context, size: canvasSize, time: time)
            drawParticles(in: &context, size: canvasSize, time: time)
        }
        .ignoresSafeArea()
    }

    private func drawSceneAtmosphere(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        switch type {
        case .general, .mountain:
            drawStarfield(in: &context, size: size, time: time, maxYFraction: 0.42)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.18),
                radius: size.width * 0.65,
                color: (type == .mountain ? Color(hex: "34D399") : Color(hex: "22D3EE")).opacity(0.08 + 0.04 * sin(time * 0.6))
            )

        case .tavern:
            let hearthFlicker = 0.5 + 0.3 * sin(time * 3.1) + 0.2 * cos(time * 5.7)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.78, y: size.height * 0.56),
                radius: max(size.width, size.height) * 0.42,
                color: Color(hex: "F97316").opacity(0.14 + 0.10 * hearthFlicker)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.28, y: size.height * 0.22),
                radius: size.width * 0.45,
                color: Color(hex: "FBBF24").opacity(0.10 + 0.06 * sin(time * 2.3 + 1.0))
            )

        case .trainingRuins, .forest, .village:
            let pulse = 0.5 + 0.5 * sin(time * 1.4)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.75, y: size.height * 0.15),
                radius: size.width * 0.55,
                color: Theme.mossBright.opacity(0.08 + 0.05 * pulse)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.24, y: size.height * 0.74),
                radius: size.width * 0.35,
                color: Color(hex: "F59E0B").opacity(0.07 + 0.05 * pulse)
            )

        case .arena:
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.90),
                radius: size.width * 0.55,
                color: Color(hex: "EF4444").opacity(0.10 + 0.06 * sin(time * 2.4))
            )

        case .clanHall, .shop, .castle:
            let goldPulse = 0.5 + 0.5 * sin(time * 1.8)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.50, y: size.height * 0.35),
                radius: size.width * 0.45,
                color: Theme.kingdomGold.opacity(0.09 + 0.06 * goldPulse)
            )
        }
    }

    private func drawStarfield(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, maxYFraction: CGFloat) {
        for star in stars {
            let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * star.speed + star.phase))
            let pt = CGPoint(x: star.x * size.width, y: star.y * size.height * maxYFraction)
            let rect = CGRect(x: pt.x, y: pt.y, width: star.size, height: star.size)
            var path = Path()
            path.addEllipse(in: rect)
            context.fill(path, with: .color(Color.white.opacity(twinkle * 0.72)))
        }
    }

    private func drawRadialGlow(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [color, color.opacity(0.35), Color.clear]),
                center: center,
                startRadius: 0,
                endRadius: radius
            )
        )
    }

    private func drawParticles(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for seed in particles {
            let raw = (seed.phase + time / seed.cycleDuration).truncatingRemainder(dividingBy: 1.0)
            let u = raw < 0 ? raw + 1.0 : raw

            let edgeIn = min(1.0, u / 0.10)
            let edgeOut = min(1.0, (1.0 - u) / 0.14)
            let envelope = edgeIn * edgeOut

            let xBase: CGFloat
            let yBase: CGFloat

            switch seed.kind {
            case .ember, .spore, .dustMote:
                let sway = CGFloat(sin(time * seed.swayFrequency + seed.phase * 12.0)) * seed.swayAmplitude
                xBase = seed.startX * size.width + sway
                yBase = (1.0 - CGFloat(u)) * (size.height + 60) - 30

            case .leaf, .snowAsh:
                let horizontalDrift = CGFloat(u) * (size.width + 80) - 40
                let flutter = CGFloat(sin(time * seed.swayFrequency + seed.phase * 10.0)) * seed.swayAmplitude
                xBase = horizontalDrift
                yBase = ((seed.startX * 0.75 + 0.12) * size.height) + flutter + CGFloat(u) * 85

            case .sparkle:
                xBase = seed.startX * size.width
                yBase = (0.18 + CGFloat(seed.phase) * 0.64) * size.height
            }

            let pulseWave = 0.72 + 0.28 * sin(time * (1.8 + seed.swayFrequency * 0.4) + seed.phase * 9.0)
            let finalOpacity: Double = seed.kind == .sparkle
                ? seed.baseOpacity * pow(max(0, sin(time * 2.2 + seed.phase * 17.0)), 3.0)
                : seed.baseOpacity * envelope * pulseWave

            guard finalOpacity > 0.03 else { continue }

            let color = (seed.index.isMultiple(of: 2) ? seed.primaryColor : seed.secondaryColor).opacity(min(0.92, finalOpacity))

            // Cheap radial halo instead of offscreen .shadow filter
            if seed.glowOpacity > 0.15 {
                let haloR = max(seed.size.width, seed.size.height) * 1.9
                let haloRect = CGRect(x: xBase - haloR, y: yBase - haloR, width: haloR * 2, height: haloR * 2)
                context.fill(Path(ellipseIn: haloRect), with: .color(color.opacity(seed.glowOpacity * 0.45)))
            }

            let rect = CGRect(
                x: xBase - seed.size.width * 0.5,
                y: yBase - seed.size.height * 0.5,
                width: seed.size.width,
                height: seed.size.height
            )

            switch seed.kind {
            case .sparkle:
                let r = seed.size.width * (0.8 + 0.35 * sin(time * 3.0 + seed.phase))
                var star = Path()
                star.move(to: CGPoint(x: xBase, y: yBase - r))
                star.addQuadCurve(to: CGPoint(x: xBase + r, y: yBase), control: CGPoint(x: xBase + r * 0.16, y: yBase - r * 0.16))
                star.addQuadCurve(to: CGPoint(x: xBase, y: yBase + r), control: CGPoint(x: xBase + r * 0.16, y: yBase + r * 0.16))
                star.addQuadCurve(to: CGPoint(x: xBase - r, y: yBase), control: CGPoint(x: xBase - r * 0.16, y: yBase + r * 0.16))
                star.addQuadCurve(to: CGPoint(x: xBase, y: yBase - r), control: CGPoint(x: xBase - r * 0.16, y: yBase - r * 0.16))
                context.fill(star, with: .color(color))

            case .leaf:
                var leaf = Path()
                leaf.addEllipse(in: CGRect(x: xBase - seed.size.width * 0.5, y: yBase - seed.size.height * 0.31, width: seed.size.width, height: seed.size.height * 0.62))
                context.fill(leaf, with: .color(color))

            case .ember, .spore, .dustMote, .snowAsh:
                var dot = Path()
                dot.addEllipse(in: rect)
                context.fill(dot, with: .color(color))
            }
        }
    }
}

struct CloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.minY + rect.height * 0.2),
            control: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.4)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + rect.width * 0.65, y: rect.minY),
            control: CGPoint(x: rect.minX + rect.width * 0.45, y: rect.minY + rect.height * 0.1)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.minX + rect.width * 0.85, y: rect.minY + rect.height * 0.3)
        )
        path.closeSubpath()
        return path
    }
}

/// Static/Reduce-motion aware twinkling stars overlay.
struct StarsOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if !reduceMotion && scenePhase == .active {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { timeline in
                    starsCanvas(t: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                starsCanvas(t: 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func starsCanvas(t: TimeInterval) -> some View {
        Canvas { context, size in
            for i in 0..<32 {
                let px = CGFloat(((i * 31 + 11) % 98) + 1) / 100.0 * size.width
                let py = CGFloat(((i * 47 + 5) % 96) + 2) / 100.0 * size.height * 0.42
                let sz = CGFloat(1.2 + Double(i % 3) * 0.5)
                let twinkle = reduceMotion ? 0.6 : (0.3 + 0.7 * (0.5 + 0.5 * sin(t * 1.6 + Double(i))))
                var p = Path()
                p.addEllipse(in: CGRect(x: px, y: py, width: sz, height: sz))
                context.fill(p, with: .color(Color.white.opacity(twinkle * 0.72)))
            }
        }
    }
}
