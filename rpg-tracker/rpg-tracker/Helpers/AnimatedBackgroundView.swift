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

struct AnimatedBackgroundView: View {
    let backgroundType: BackgroundType
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(backgroundType: BackgroundType = .general) {
        self.backgroundType = backgroundType
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 : 1.0 / 30.0)) { timeline in
            let time = reduceMotion ? 0.0 : timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                ZStack {
                    // 1. Living Painted Artwork with smooth parallax breathing camera
                    baseArtworkLayer(size: geo.size, time: time)

                    // 2. Scene-specific volumetric lighting, aurora ribbons, runes & mist
                    CanvasAtmosphericLayer(type: backgroundType, size: geo.size, time: time)

                    // 3. Readability Scrims tuned cleanly for top HUD & bottom floating dock
                    readabilityOverlay
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func baseArtworkLayer(size: CGSize, time: TimeInterval) -> some View {
        let panX: CGFloat = reduceMotion ? 0 : CGFloat(sin(time * 0.21) * 8.0)
        let panY: CGFloat = reduceMotion ? 0 : CGFloat(cos(time * 0.16) * 6.0)
        let zoom: CGFloat = reduceMotion ? 1.03 : CGFloat(1.065 + 0.016 * sin(time * 0.14))

        if let uiImage = loadProjectImage() {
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
                    colors: [Theme.accent.opacity(0.35), Theme.primary.opacity(0.15), Color.clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 500
                )
            }
        }
    }

    private var readabilityOverlay: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black.opacity(0.58),
                    Color.black.opacity(0.18),
                    Color.black.opacity(0.30),
                    Color.black.opacity(0.68)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color.clear, Color.black.opacity(0.45)],
                center: .center,
                startRadius: 160,
                endRadius: 520
            )
        }
    }

    private func loadProjectImage() -> PlatformImage? {
        loadBundledImage(named: backgroundType.rawValue)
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
        let resolvedName: String
        switch name {
        case "avatar_swordsman": resolvedName = "avatar_knight"
        case "": resolvedName = "avatar_knight"
        default: resolvedName = name
        }
        return loadBundledImage(named: resolvedName) ?? loadBundledImage(named: "avatar_knight")
    }
}

// MARK: - Unified GPU Canvas Atmospheric Engine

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
    let glowRadius: CGFloat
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

struct CanvasAtmosphericLayer: View {
    let type: BackgroundType
    let size: CGSize
    let time: TimeInterval

    private let particles: [AmbientSeed]
    private let stars: [StarSeed]

    init(type: BackgroundType, size: CGSize = .zero, time: TimeInterval = 0) {
        self.type = type
        self.size = size
        self.time = time
        self.particles = Self.makeParticles(for: type)
        self.stars = Self.makeStars()
    }

    var body: some View {
        Canvas { context, canvasSize in
            drawSceneAtmosphere(in: &context, size: canvasSize, time: time)
            drawParticles(in: &context, size: canvasSize, time: time)
        }
        .ignoresSafeArea()
    }

    // MARK: - Scene-Specific Living Lighting & Weather

    private func drawSceneAtmosphere(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        switch type {
        case .general:
            drawStarfield(in: &context, size: size, time: time, maxYFraction: 0.45)
            drawShootingStar(in: &context, size: size, time: time)
            drawAuroraCurtain(
                in: &context, size: size, time: time,
                colors: [Color(hex: "22D3EE"), Color(hex: "10B981"), Color(hex: "8B5CF6")],
                baseY: size.height * 0.20,
                amplitude: 28
            )
            drawDriftingMist(in: &context, size: size, time: time, yFraction: 0.72, color: Color(hex: "38BDF8").opacity(0.08))

        case .mountain:
            drawStarfield(in: &context, size: size, time: time, maxYFraction: 0.40)
            drawAuroraCurtain(
                in: &context, size: size, time: time,
                colors: [Color(hex: "34D399"), Color(hex: "6366F1"), Color(hex: "F43F5E").opacity(0.7)],
                baseY: size.height * 0.16,
                amplitude: 34
            )
            drawDriftingMist(in: &context, size: size, time: time, yFraction: 0.56, color: Color.white.opacity(0.08))
            drawDriftingMist(in: &context, size: size, time: time * 1.4 + 2.0, yFraction: 0.74, color: Color(hex: "93C5FD").opacity(0.06))

        case .tavern:
            // Realistic fireplace + hanging oil lantern flicker
            let hearthFlicker = 0.5 + 0.3 * sin(time * 3.1) + 0.2 * cos(time * 5.7)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.78, y: size.height * 0.56),
                radius: max(size.width, size.height) * 0.42,
                color: Color(hex: "F97316").opacity(0.14 + 0.12 * hearthFlicker)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.28, y: size.height * 0.22),
                radius: size.width * 0.48,
                color: Color(hex: "FBBF24").opacity(0.10 + 0.08 * sin(time * 2.3 + 1.0))
            )
            drawDiagonalLightRays(
                in: &context, size: size, time: time,
                origin: CGPoint(x: size.width * 0.18, y: -40),
                color: Color(hex: "FCD34D"),
                count: 3,
                baseOpacity: 0.065
            )

        case .trainingRuins:
            // Sunbeams streaming from temple canopy
            drawDiagonalLightRays(
                in: &context, size: size, time: time,
                origin: CGPoint(x: size.width * 0.85, y: -60),
                color: Color(hex: "FDE68A"),
                count: 4,
                baseOpacity: 0.075,
                angleSweep: -0.58
            )
            // Twin rune circles breathing on mossy floor (cyan + gold)
            let runePulseCyan = 0.5 + 0.5 * sin(time * 1.8)
            let runePulseGold = 0.5 + 0.5 * cos(time * 1.5 + 0.8)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.34, y: size.height * 0.67),
                radius: size.width * 0.30,
                color: Color(hex: "38BDF8").opacity(0.10 + 0.10 * runePulseCyan)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.16, y: size.height * 0.78),
                radius: size.width * 0.26,
                color: Color(hex: "F59E0B").opacity(0.08 + 0.10 * runePulseGold)
            )
            // Soft waterfall spray mist on right pool
            drawDriftingMist(in: &context, size: size, time: time * 1.1, yFraction: 0.78, color: Color(hex: "67E8F9").opacity(0.07))

        case .arena:
            // Sweeping Gladiator Stadium Searchlights
            let sweep1 = sin(time * 0.48) * 0.22
            let sweep2 = cos(time * 0.42 + 1.1) * 0.20
            drawSearchlight(
                in: &context,
                origin: CGPoint(x: size.width * 0.12, y: -20),
                angle: 1.38 + sweep1,
                spread: 0.24,
                length: size.height * 1.18,
                color: Color(hex: "FBBF24").opacity(0.085)
            )
            drawSearchlight(
                in: &context,
                origin: CGPoint(x: size.width * 0.88, y: -20),
                angle: 1.76 - sweep2,
                spread: 0.24,
                length: size.height * 1.18,
                color: Color(hex: "FB7185").opacity(0.075)
            )
            // Heated arena brazier pulse
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.92),
                radius: size.width * 0.55,
                color: Color(hex: "EF4444").opacity(0.10 + 0.07 * sin(time * 2.8))
            )
            drawDriftingMist(in: &context, size: size, time: time * 1.6, yFraction: 0.65, color: Color(hex: "FDBA74").opacity(0.055))

        case .clanHall:
            // Stained Glass Prisms flowing from high center gothic window
            let stainPulse = 0.5 + 0.5 * sin(time * 0.9)
            drawSearchlight(
                in: &context,
                origin: CGPoint(x: size.width * 0.50, y: size.height * 0.18),
                angle: 1.57 + 0.04 * sin(time * 0.4),
                spread: 0.42,
                length: size.height * 0.85,
                color: Color(hex: "60A5FA").opacity(0.065 + 0.03 * stainPulse)
            )
            // Candelabra & wall torch flickers
            let candle1 = 0.5 + 0.5 * sin(time * 4.1)
            let candle2 = 0.5 + 0.5 * cos(time * 3.4 + 1.5)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.50, y: size.height * 0.63),
                radius: size.width * 0.28,
                color: Color(hex: "FBBF24").opacity(0.10 + 0.08 * candle1)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.16, y: size.height * 0.48),
                radius: size.width * 0.24,
                color: Color(hex: "38BDF8").opacity(0.08 + 0.06 * candle2)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.84, y: size.height * 0.48),
                radius: size.width * 0.24,
                color: Color(hex: "F59E0B").opacity(0.09 + 0.07 * candle2)
            )

        case .shop:
            // Forge hearth pulse in center-top workshop + cool azure enchanted armor rim on right
            let forgePulse = 0.5 + 0.3 * sin(time * 3.8) + 0.2 * sin(time * 6.9)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.65, y: size.height * 0.44),
                radius: size.width * 0.36,
                color: Color(hex: "F97316").opacity(0.14 + 0.12 * forgePulse)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.84, y: size.height * 0.56),
                radius: size.width * 0.28,
                color: Color(hex: "38BDF8").opacity(0.11 + 0.07 * cos(time * 2.1))
            )

        case .castle:
            // Occasional distant storm flash + ominous ember floor haze
            let flashWindow = (time.truncatingRemainder(dividingBy: 9.0))
            let stormIntensity = flashWindow < 0.35 ? sin(flashWindow / 0.35 * .pi) * 0.14 : 0.0
            if stormIntensity > 0 {
                drawRadialGlow(
                    in: &context,
                    center: CGPoint(x: size.width * 0.5, y: size.height * 0.15),
                    radius: max(size.width, size.height) * 0.65,
                    color: Color(hex: "F43F5E").opacity(stormIntensity)
                )
            }
            drawDriftingMist(in: &context, size: size, time: time * 0.9, yFraction: 0.78, color: Color(hex: "EF4444").opacity(0.07))

        case .forest:
            drawDiagonalLightRays(
                in: &context, size: size, time: time,
                origin: CGPoint(x: size.width * 0.25, y: -40),
                color: Color(hex: "6EE7B7"),
                count: 3,
                baseOpacity: 0.06
            )
            drawDriftingMist(in: &context, size: size, time: time * 0.8, yFraction: 0.75, color: Color(hex: "10B981").opacity(0.06))

        case .village:
            drawDiagonalLightRays(
                in: &context, size: size, time: time,
                origin: CGPoint(x: size.width * 0.20, y: -50),
                color: Color(hex: "FDE68A"),
                count: 3,
                baseOpacity: 0.075
            )
            drawSoftClouds(in: &context, size: size, time: time)
        }
    }

    // MARK: - Sub-renderers

    private func drawStarfield(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, maxYFraction: CGFloat) {
        for star in stars {
            let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * star.speed + star.phase))
            let pt = CGPoint(x: star.x * size.width, y: star.y * size.height * maxYFraction)
            let rect = CGRect(x: pt.x, y: pt.y, width: star.size, height: star.size)
            context.drawLayer { ctx in
                ctx.opacity = twinkle * 0.78
                var path = Path()
                path.addEllipse(in: rect)
                ctx.fill(path, with: .color(.white))
            }
        }
    }

    private func drawShootingStar(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let cycle = 7.5
        let local = time.truncatingRemainder(dividingBy: cycle)
        guard local < 0.85 else { return }
        let p = local / 0.85
        let fade = sin(p * .pi)
        let start = CGPoint(x: size.width * 0.82, y: size.height * 0.08)
        let end = CGPoint(x: size.width * 0.24, y: size.height * 0.26)
        let head = CGPoint(x: start.x + (end.x - start.x) * p, y: start.y + (end.y - start.y) * p)
        let tail = CGPoint(
            x: start.x + (end.x - start.x) * max(0, p - 0.16),
            y: start.y + (end.y - start.y) * max(0, p - 0.16)
        )
        var path = Path()
        path.move(to: tail)
        path.addLine(to: head)
        context.drawLayer { ctx in
            ctx.blendMode = .plusLighter
            ctx.opacity = fade * 0.8
            ctx.stroke(
                path,
                with: .linearGradient(
                    Gradient(colors: [Color.clear, Color(hex: "67E8F9"), Color.white]),
                    startPoint: tail,
                    endPoint: head
                ),
                style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
            )
        }
    }

    private func drawAuroraCurtain(
        in context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        colors: [Color],
        baseY: CGFloat,
        amplitude: CGFloat
    ) {
        context.drawLayer { ctx in
            ctx.blendMode = .plusLighter
            ctx.addFilter(.blur(radius: 26))
            for bandIdx in 0..<colors.count {
                var path = Path()
                let bandOffset = CGFloat(bandIdx) * 26.0
                let steps = 16
                for i in 0...steps {
                    let frac = CGFloat(i) / CGFloat(steps)
                    let x = frac * size.width
                    let wave = sin(Double(frac) * 5.2 + time * 0.45 + Double(bandIdx) * 1.4) * Double(amplitude)
                    let wave2 = cos(Double(frac) * 3.1 - time * 0.30 + Double(bandIdx)) * Double(amplitude * 0.45)
                    let y = baseY + bandOffset + CGFloat(wave + wave2)
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                let pulse = 0.14 + 0.06 * sin(time * 0.7 + Double(bandIdx) * 1.1)
                ctx.opacity = pulse
                ctx.stroke(
                    path,
                    with: .linearGradient(
                        Gradient(colors: [Color.clear, colors[bandIdx], colors[bandIdx].opacity(0.6), Color.clear]),
                        startPoint: CGPoint(x: 0, y: baseY),
                        endPoint: CGPoint(x: size.width, y: baseY)
                    ),
                    style: StrokeStyle(lineWidth: 34, lineCap: .round)
                )
            }
        }
    }

    private func drawDiagonalLightRays(
        in context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        origin: CGPoint,
        color: Color,
        count: Int,
        baseOpacity: Double,
        angleSweep: CGFloat = 0.36
    ) {
        context.drawLayer { ctx in
            ctx.blendMode = .plusLighter
            ctx.addFilter(.blur(radius: 14))
            for i in 0..<count {
                let sway = sin(time * 0.55 + Double(i) * 1.3) * 0.04
                let shift = CGFloat(i) * 0.18
                let a1 = (.pi * 0.5) + angleSweep * (0.4 + shift) + CGFloat(sway)
                let a2 = a1 + 0.11
                let len = max(size.width, size.height) * 1.35
                var path = Path()
                path.move(to: origin)
                path.addLine(to: CGPoint(x: origin.x + cos(a1) * len, y: origin.y + sin(a1) * len))
                path.addLine(to: CGPoint(x: origin.x + cos(a2) * len, y: origin.y + sin(a2) * len))
                path.closeSubpath()

                let flicker = baseOpacity * (0.75 + 0.25 * sin(time * 0.9 + Double(i) * 2.0))
                ctx.opacity = flicker
                ctx.fill(
                    path,
                    with: .linearGradient(
                        Gradient(colors: [color, color.opacity(0.15), Color.clear]),
                        startPoint: origin,
                        endPoint: CGPoint(x: origin.x, y: origin.y + size.height * 0.9)
                    )
                )
            }
        }
    }

    private func drawSearchlight(
        in context: inout GraphicsContext,
        origin: CGPoint,
        angle: Double,
        spread: Double,
        length: CGFloat,
        color: Color
    ) {
        var path = Path()
        path.move(to: origin)
        path.addLine(to: CGPoint(x: origin.x + CGFloat(cos(angle - spread * 0.5)) * length, y: origin.y + CGFloat(sin(angle - spread * 0.5)) * length))
        path.addLine(to: CGPoint(x: origin.x + CGFloat(cos(angle + spread * 0.5)) * length, y: origin.y + CGFloat(sin(angle + spread * 0.5)) * length))
        path.closeSubpath()

        context.drawLayer { ctx in
            ctx.blendMode = .plusLighter
            ctx.addFilter(.blur(radius: 12))
            ctx.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [color, color.opacity(0.25), Color.clear]),
                    startPoint: origin,
                    endPoint: CGPoint(x: origin.x + CGFloat(cos(angle)) * length, y: origin.y + CGFloat(sin(angle)) * length)
                )
            )
        }
    }

    private func drawRadialGlow(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        context.drawLayer { ctx in
            ctx.blendMode = .plusLighter
            var path = Path()
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            ctx.fill(
                path,
                with: .radialGradient(
                    Gradient(colors: [color, color.opacity(0.35), Color.clear]),
                    center: center,
                    startRadius: 2,
                    endRadius: radius
                )
            )
        }
    }

    private func drawDriftingMist(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, yFraction: CGFloat, color: Color) {
        let waveX = CGFloat(sin(time * 0.25)) * (size.width * 0.22)
        let centerY = size.height * yFraction
        let rect = CGRect(x: -size.width * 0.3 + waveX, y: centerY - 55, width: size.width * 1.6, height: 110)
        context.drawLayer { ctx in
            ctx.addFilter(.blur(radius: 26))
            var path = Path()
            path.addEllipse(in: rect)
            ctx.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [Color.clear, color, color, Color.clear]),
                    startPoint: CGPoint(x: rect.minX, y: centerY),
                    endPoint: CGPoint(x: rect.maxX, y: centerY)
                )
            )
        }
    }

    private func drawSoftClouds(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for idx in 0..<2 {
            let period = idx == 0 ? 44.0 : 58.0
            let raw = ((Double(idx) * 0.45) + time / period).truncatingRemainder(dividingBy: 1.0)
            let u = raw < 0 ? raw + 1.0 : raw
            let width: CGFloat = idx == 0 ? 220 : 280
            let height: CGFloat = idx == 0 ? 74 : 96
            let x = -width + CGFloat(u) * (size.width + width * 2)
            let y = size.height * (idx == 0 ? 0.12 : 0.21)
            let rect = CGRect(x: x, y: y, width: width, height: height)
            let fade = sin(u * .pi)
            context.drawLayer { ctx in
                ctx.opacity = 0.08 * fade
                ctx.addFilter(.blur(radius: 12))
                ctx.fill(CloudShape().path(in: rect), with: .color(.white))
            }
        }
    }

    // MARK: - Smooth Seamless Particle Physics

    private func drawParticles(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for seed in particles {
            let raw = (seed.phase + time / seed.cycleDuration).truncatingRemainder(dividingBy: 1.0)
            let u = raw < 0 ? raw + 1.0 : raw

            // Smooth edge fade prevents pop-in/pop-out clipping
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
            let finalOpacity: Double
            if seed.kind == .sparkle {
                let blink = pow(max(0, sin(time * 2.2 + seed.phase * 17.0)), 3.0)
                finalOpacity = seed.baseOpacity * blink
            } else {
                finalOpacity = seed.baseOpacity * envelope * pulseWave
            }

            guard finalOpacity > 0.02 else { continue }

            context.drawLayer { ctx in
                ctx.opacity = min(0.95, finalOpacity)
                if seed.glowRadius > 0 {
                    ctx.addFilter(.shadow(color: seed.primaryColor, radius: seed.glowRadius, x: 0, y: 0))
                }

                let rect = CGRect(
                    x: xBase - seed.size.width * 0.5,
                    y: yBase - seed.size.height * 0.5,
                    width: seed.size.width,
                    height: seed.size.height
                )

                switch seed.kind {
                case .sparkle:
                    let cx = xBase
                    let cy = yBase
                    let r = seed.size.width * (0.8 + 0.4 * sin(time * 3.0 + seed.phase))
                    var star = Path()
                    star.move(to: CGPoint(x: cx, y: cy - r))
                    star.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx + r * 0.16, y: cy - r * 0.16))
                    star.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx + r * 0.16, y: cy + r * 0.16))
                    star.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx - r * 0.16, y: cy + r * 0.16))
                    star.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx - r * 0.16, y: cy - r * 0.16))
                    ctx.fill(star, with: .color(seed.primaryColor))

                case .leaf:
                    var leaf = Path()
                    leaf.addEllipse(in: CGRect(x: xBase, y: yBase, width: seed.size.width, height: seed.size.height * 0.62))
                    ctx.fill(leaf, with: .color(seed.index.isMultiple(of: 2) ? seed.primaryColor : seed.secondaryColor))

                case .ember, .spore, .dustMote, .snowAsh:
                    var dot = Path()
                    dot.addEllipse(in: rect)
                    ctx.fill(dot, with: .color(seed.index.isMultiple(of: 2) ? seed.primaryColor : seed.secondaryColor))
                }
            }
        }
    }

    // MARK: - Deterministic Particle Field Generators

    private static func makeParticles(for type: BackgroundType) -> [AmbientSeed] {
        let count: Int
        switch type {
        case .arena, .tavern, .shop, .trainingRuins: count = 24
        case .general, .clanHall, .mountain: count = 22
        default: count = 18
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
                    primaryColor: Color(hex: "FBBF24"), secondaryColor: Color(hex: "F97316"),
                    glowRadius: 6, baseOpacity: 0.75, kind: i % 3 == 0 ? .dustMote : .ember
                )
            case .arena:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 6.5 + Double(i % 5) * 1.4,
                    swayAmplitude: CGFloat(14 + (i % 5) * 4), swayFrequency: 1.9 + Double(i % 4) * 0.5,
                    size: CGSize(width: CGFloat(2.5 + Double(i % 3)), height: CGFloat(4.5 + Double(i % 4))),
                    primaryColor: Color(hex: "FBBF24"), secondaryColor: Color(hex: "EF4444"),
                    glowRadius: 5, baseOpacity: 0.85, kind: .ember
                )
            case .trainingRuins:
                let isLeaf = i % 3 == 0
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: isLeaf ? 14.0 + Double(i % 4) * 2.5 : duration,
                    swayAmplitude: CGFloat(12 + (i % 4) * 5), swayFrequency: 1.4 + Double(i % 3) * 0.3,
                    size: CGSize(width: CGFloat(isLeaf ? 7 : 4 + i % 4), height: CGFloat(isLeaf ? 7 : 4 + i % 4)),
                    primaryColor: Color(hex: "34D399"), secondaryColor: Color(hex: "38BDF8"),
                    glowRadius: isLeaf ? 2 : 7, baseOpacity: 0.80, kind: isLeaf ? .leaf : .spore
                )
            case .clanHall:
                return AmbientSeed(
                    index: i, startX: 0.14 + fracX * 0.72, phase: phase,
                    cycleDuration: duration * 1.2,
                    swayAmplitude: CGFloat(8 + (i % 3) * 4), swayFrequency: 0.9 + Double(i % 3) * 0.25,
                    size: CGSize(width: CGFloat(3 + i % 4), height: CGFloat(3 + i % 4)),
                    primaryColor: Color(hex: "FCD34D"), secondaryColor: Color(hex: "60A5FA"),
                    glowRadius: 7, baseOpacity: 0.75, kind: i % 4 == 0 ? .sparkle : .dustMote
                )
            case .shop:
                let isSparkle = i % 3 != 0
                return AmbientSeed(
                    index: i, startX: 0.15 + fracX * 0.75, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(10 + (i % 3) * 4), swayFrequency: 1.5,
                    size: CGSize(width: CGFloat(isSparkle ? 7 + i % 5 : 4 + i % 3), height: CGFloat(isSparkle ? 7 + i % 5 : 4 + i % 3)),
                    primaryColor: i % 2 == 0 ? Color(hex: "FBBF24") : Color(hex: "38BDF8"),
                    secondaryColor: Color(hex: "F97316"),
                    glowRadius: 6, baseOpacity: 0.85, kind: isSparkle ? .sparkle : .ember
                )
            case .mountain:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 11.0 + Double(i % 5) * 2.0,
                    swayAmplitude: CGFloat(12 + (i % 4) * 5), swayFrequency: 1.3,
                    size: CGSize(width: CGFloat(3 + i % 3), height: CGFloat(3 + i % 3)),
                    primaryColor: Color(hex: "67E8F9"), secondaryColor: Color.white.opacity(0.85),
                    glowRadius: 4, baseOpacity: 0.70, kind: .snowAsh
                )
            case .castle:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration * 0.9,
                    swayAmplitude: CGFloat(10 + (i % 4) * 4), swayFrequency: 1.7,
                    size: CGSize(width: CGFloat(3 + i % 3), height: CGFloat(4 + i % 3)),
                    primaryColor: Color(hex: "EF4444"), secondaryColor: Color(hex: "F59E0B"),
                    glowRadius: 5, baseOpacity: 0.78, kind: .ember
                )
            case .village:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 13.0 + Double(i % 5) * 2.0,
                    swayAmplitude: CGFloat(14 + (i % 4) * 4), swayFrequency: 1.5,
                    size: CGSize(width: CGFloat(6 + i % 4), height: CGFloat(6 + i % 4)),
                    primaryColor: Color(hex: "F472B6"), secondaryColor: Color(hex: "FBCFE8"),
                    glowRadius: 1, baseOpacity: 0.72, kind: .leaf
                )
            case .forest:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(16 + (i % 5) * 4), swayFrequency: 1.3,
                    size: CGSize(width: CGFloat(4 + i % 4), height: CGFloat(4 + i % 4)),
                    primaryColor: Color(hex: "10B981"), secondaryColor: Color(hex: "67E8F9"),
                    glowRadius: 7, baseOpacity: 0.85, kind: .spore
                )
            case .general:
                let isLeaf = i % 3 == 0
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(14 + (i % 4) * 5), swayFrequency: 1.4,
                    size: CGSize(width: CGFloat(isLeaf ? 7 : 4 + i % 4), height: CGFloat(isLeaf ? 7 : 4 + i % 4)),
                    primaryColor: Color(hex: "34D399"), secondaryColor: Color(hex: "FBBF24"),
                    glowRadius: isLeaf ? 2 : 6, baseOpacity: 0.80, kind: isLeaf ? .leaf : .spore
                )
            }
        }
    }

    private static func makeStars() -> [StarSeed] {
        var result: [StarSeed] = []
        result.reserveCapacity(42)
        for i in 0..<42 {
            let rx = ((i * 29) + 17) % 98 + 1
            let ry = ((i * 43) + 7) % 96 + 2
            let starSize: CGFloat = 1.2 + CGFloat(i % 4) * 0.45
            let phase: Double = Double(i) * 0.85
            let speed: Double = 1.3 + Double(i % 5) * 0.45
            result.append(
                StarSeed(
                    x: CGFloat(rx) / 100.0,
                    y: CGFloat(ry) / 100.0,
                    size: starSize,
                    phase: phase,
                    speed: speed
                )
            )
        }
        return result
    }
}

// MARK: - Supporting Shapes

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

// Preserved if any external overlay still draws stars directly
struct StarsOverlay: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for i in 0..<36 {
                    let px = CGFloat(((i * 31 + 11) % 98) + 1) / 100.0 * size.width
                    let py = CGFloat(((i * 47 + 5) % 96) + 2) / 100.0 * size.height * 0.42
                    let sz = CGFloat(1.2 + Double(i % 3) * 0.5)
                    let twinkle = 0.3 + 0.7 * (0.5 + 0.5 * sin(t * 1.6 + Double(i)))
                    context.drawLayer { ctx in
                        ctx.opacity = twinkle * 0.75
                        var p = Path()
                        p.addEllipse(in: CGRect(x: px, y: py, width: sz, height: sz))
                        ctx.fill(p, with: .color(.white))
                    }
                }
            }
        }
    }
}
