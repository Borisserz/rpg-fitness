import SwiftUI

// MARK: - ubernatural Editorial & Spatial Motion System
// Crafted by Главный дизайнер (inspired by ubernatural.io / uberdesigner.ai motion language)

enum UbernaturalMotion {
    /// Signature exponential-out editorial curve: swift launch, weightless luxury settle.
    static func expoOut(duration: Double = 0.58) -> Animation {
        Animation.timingCurve(0.16, 1.0, 0.3, 1.0, duration: duration)
    }

    /// Crisp spring for interactive dashboard cards and status badges.
    static var springSettle: Animation {
        Animation.spring(response: 0.44, dampingFraction: 0.78, blendDuration: 0.08)
    }

    /// Snappy micro-interaction curve for taps, pill selections, and metric shifts.
    static var crispSnap: Animation {
        Animation.spring(response: 0.28, dampingFraction: 0.82)
    }

    /// Capped stagger delay for sequential card choreography.
    static func staggerDelay(index: Int, step: Double = 0.055, cap: Double = 0.40) -> Double {
        min(Double(max(0, index)) * step, cap)
    }
}

// MARK: - 1. Staggered Editorial Card Entrance

private struct UberEntranceModifier<Trigger: Equatable>: ViewModifier {
    let index: Int
    let trigger: Trigger
    let offsetY: CGFloat
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRevealed: Bool = false
    @State private var didInitialReveal: Bool = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || isRevealed ? 1.0 : 0.0)
            .offset(y: reduceMotion || isRevealed ? 0 : offsetY)
            .scaleEffect(reduceMotion || isRevealed ? 1.0 : scale)
            .onAppear {
                guard !didInitialReveal else { return }
                didInitialReveal = true
                reveal(animated: !reduceMotion)
            }
            .task(id: trigger) {
                guard didInitialReveal, !reduceMotion else { return }
                isRevealed = false
                try? await Task.sleep(for: .milliseconds(20))
                guard !Task.isCancelled else { return }
                reveal(animated: true)
            }
    }

    private func reveal(animated: Bool) {
        if !animated {
            isRevealed = true
            return
        }
        let anim = UbernaturalMotion.expoOut(duration: 0.56)
            .delay(UbernaturalMotion.staggerDelay(index: index))
        withAnimation(anim) {
            isRevealed = true
        }
    }
}

// MARK: - 2. Scroll-Linked Spatial Depth Choreography (iOS 17+)

private struct UberScrollDepthModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.scrollTransition(.interactive, axis: .vertical) { effect, phase in
                effect
                    .scaleEffect(phase.isIdentity ? 1.0 : 0.968)
                    .opacity(phase.isIdentity ? 1.0 : 0.84)
                    .offset(y: phase.value * -5.0)
            }
        }
    }
}

// MARK: - 3. Live Orbital Energy Aura (Hero / World Boss / Clan Emblem)

struct UbernaturalOrbitalAura: View {
    let primaryColor: Color
    var secondaryColor: Color = Theme.kingdomGoldBright
    var diameter: CGFloat = 104
    var lineWidth: CGFloat = 2.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var angle: Double = 0
    @State private var breathe: Bool = false

    private var shouldAnimate: Bool {
        !reduceMotion && scenePhase == .active
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            primaryColor.opacity(breathe ? 0.24 : 0.12),
                            secondaryColor.opacity(0.06),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: diameter * 0.15,
                        endRadius: diameter * 0.62
                    )
                )
                .frame(width: diameter * 1.18, height: diameter * 1.18)
                .scaleEffect(shouldAnimate && breathe ? 1.06 : 0.96)

            Circle()
                .stroke(
                    AngularGradient(
                        colors: [
                            primaryColor.opacity(0.05),
                            primaryColor.opacity(0.75),
                            secondaryColor.opacity(0.95),
                            primaryColor.opacity(0.12),
                            primaryColor.opacity(0.05)
                        ],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: [18, 10, 6, 10])
                )
                .frame(width: diameter, height: diameter)
                .rotationEffect(.degrees(shouldAnimate ? angle : 0))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            startMotion()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                startMotion()
            }
        }
    }

    private func startMotion() {
        guard shouldAnimate else { return }
        angle = 0
        withAnimation(.linear(duration: 12.0).repeatForever(autoreverses: false)) {
            angle = 360.0
        }
        withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
            breathe = true
        }
    }
}

// MARK: - 4. Live Status Pulse Beacon

struct UbernaturalPulseBeacon: View {
    let color: Color
    var size: CGFloat = 8

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var pulsing: Bool = false

    private var shouldAnimate: Bool {
        !reduceMotion && scenePhase == .active
    }

    var body: some View {
        ZStack {
            if shouldAnimate {
                Circle()
                    .stroke(color.opacity(pulsing ? 0.0 : 0.72), lineWidth: 1.5)
                    .frame(width: size, height: size)
                    .scaleEffect(pulsing ? 2.5 : 1.0)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            restartPulse()
        }
        .onChange(of: shouldAnimate) { _, active in
            if active {
                restartPulse()
            } else {
                pulsing = false
            }
        }
    }

    private func restartPulse() {
        pulsing = false
        guard shouldAnimate else { return }
        withAnimation(UbernaturalMotion.expoOut(duration: 1.7).repeatForever(autoreverses: false)) {
            pulsing = true
        }
    }
}

// MARK: - 5. Subtle Specular Card Edge Sheen

private struct UberSpecularSheenModifier: ViewModifier {
    let cornerRadius: CGFloat
    let color: Color
    let period: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var sweep: CGFloat = -0.45
    @State private var opacity: Double = 0.0

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(
                            colors: [
                                Color.clear,
                                color.opacity(0.14),
                                Color.white.opacity(0.18),
                                color.opacity(0.14),
                                Color.clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: 74, height: geo.size.height * 2.1)
                        .rotationEffect(.degrees(20))
                        .offset(x: sweep * (geo.size.width + 150) - geo.size.width * 0.5)
                        .opacity(opacity)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .allowsHitTesting(false)
                }
            }
            .task(id: "\(reduceMotion)_\(scenePhase == .active)") {
                guard !reduceMotion, scenePhase == .active, period > 0 else { return }
                try? await Task.sleep(for: .milliseconds(350))
                while !Task.isCancelled {
                    sweep = -0.45
                    opacity = 0.9
                    withAnimation(UbernaturalMotion.expoOut(duration: 0.95)) {
                        sweep = 1.25
                    }
                    withAnimation(.easeOut(duration: 0.7).delay(0.25)) {
                        opacity = 0.0
                    }
                    try? await Task.sleep(for: .seconds(period))
                }
            }
    }
}

// MARK: - View Extension Ergonomics

extension View {
    func uberEntrance(
        index: Int = 0,
        offsetY: CGFloat = 18,
        scale: CGFloat = 0.97
    ) -> some View {
        modifier(UberEntranceModifier(index: index, trigger: 0, offsetY: offsetY, scale: scale))
    }

    func uberEntrance<Trigger: Equatable>(
        index: Int = 0,
        trigger: Trigger,
        offsetY: CGFloat = 18,
        scale: CGFloat = 0.97
    ) -> some View {
        modifier(UberEntranceModifier(index: index, trigger: trigger, offsetY: offsetY, scale: scale))
    }

    func uberScrollDepth() -> some View {
        modifier(UberScrollDepthModifier())
    }

    func uberSheen(
        cornerRadius: CGFloat = 20,
        color: Color = Theme.kingdomGoldBright,
        period: Double = 5.4
    ) -> some View {
        modifier(UberSpecularSheenModifier(cornerRadius: cornerRadius, color: color, period: period))
    }
}
