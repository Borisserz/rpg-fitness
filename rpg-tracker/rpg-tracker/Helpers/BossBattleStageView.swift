import SwiftUI

// MARK: - Strike Visual Event Model (Multi-Style Damage Variations per Exercise Class)

struct BossImpactBurst: Identifiable {
    let id = UUID()
    let attackClass: CharacterClass
    let damage: Int
    let isCrit: Bool
    let combo: Double
    let isWeaknessHit: Bool
    let angleDegrees: Double
    let offsetX: CGFloat
    let offsetY: CGFloat
    let createdAt: Date = Date()
}

// MARK: - Kinetic Souls-Like Boss HP Bar (Instant Drop + Delayed White/Gold Ghost Drain)

struct KineticBossHPBar: View {
    let currentHP: Int
    let maxHP: Int
    let accentColor: Color
    var height: CGFloat = 13

    @State private var ghostFraction: Double = 1.0

    private var targetFraction: Double {
        max(0, min(1, Double(currentHP) / Double(max(1, maxHP))))
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                // Dark forged iron track
                Capsule()
                    .fill(Color.black.opacity(0.62))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )

                // Delayed white/gold ghost damage chunk trail
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.92), Theme.kingdomGoldBright.opacity(0.85)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, w * ghostFraction))

                // Real-time elemental HP fill
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [accentColor, accentColor.opacity(0.75), Color(hex: "EF4444")],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, w * targetFraction))
                    .shadow(color: accentColor.opacity(0.55), radius: 6)

                // Top specular bevel highlight
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.32), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: max(0, w * targetFraction), height: height * 0.45)
                    .offset(y: -height * 0.18)
            }
        }
        .frame(height: height)
        .onAppear {
            ghostFraction = targetFraction
        }
        .onChange(of: currentHP) { _, _ in
            // Delay the white ghost bar so every rep chunk visually reads!
            let snapTarget = targetFraction
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                withAnimation(.easeOut(duration: 0.48)) {
                    ghostFraction = snapTarget
                }
            }
        }
    }
}

// MARK: - AAA Frameless Large Boss Battle Stage (NO Gold Circle, NO Square Box!)

struct BossBattleStageView: View {
    let bossImageName: String
    let bossName: String
    let bossSubtitle: String
    let elementColor: Color
    let currentHP: Int
    let maxHP: Int
    let attackClass: CharacterClass
    let hitTrigger: Int               // Increment on every player hit
    let lastDamageDealt: Int
    let lastHitWasCrit: Bool
    let lastCombo: Double
    let isWeaknessHit: Bool
    let bossAttackTelegraph: Bool     // True right before boss strikes player
    let bossAttackTrigger: Int        // Increment when boss lunges & hits player
    let passiveBadgeText: String?
    var bossHeight: CGFloat = 218

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Game-Feel State (Trauma Shake, Hit-Stop, Squash & Stretch, Boss Lunge)
    @State private var trauma: Double = 0
    @State private var hitFlashOpacity: Double = 0
    @State private var crimsonWoundOpacity: Double = 0
    @State private var scaleX: CGFloat = 1.0
    @State private var scaleY: CGFloat = 1.0
    @State private var recoilTilt: Double = 0
    @State private var recoilOffsetY: CGFloat = 0
    @State private var lungeScale: CGFloat = 1.0
    @State private var lungeOffsetY: CGFloat = 0
    @State private var bossClawFlash: Double = 0
    @State private var isHitStopped: Bool = false
    @State private var impacts: [BossImpactBurst] = []

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.5 : 1.0 / 60.0, paused: reduceMotion)) { timeline in
            let now = timeline.date
            let t = now.timeIntervalSinceReferenceDate
            let breath = isHitStopped ? 0.0 : sin(t * 2.4)
            let floatY = reduceMotion ? 0.0 : CGFloat(breath * 4.5)
            let breathScale = reduceMotion ? 1.0 : CGFloat(1.0 + breath * 0.016)

            // Smooth summed-sine trauma camera shake (game-feel skill formula: shake = trauma^2)
            let shakeMag = trauma * trauma
            let shakeX = reduceMotion ? 0.0 : CGFloat(13.0 * shakeMag * sin(t * 58.0))
            let shakeY = reduceMotion ? 0.0 : CGFloat(9.0 * shakeMag * sin(t * 73.0))
            let shakeRot = reduceMotion ? 0.0 : (3.2 * shakeMag * sin(t * 42.0))

            ZStack {
                // 1. Deep atmospheric elemental aura backdrop (full-width, frameless!)
                RadialGradient(
                    colors: [
                        (bossAttackTelegraph ? Theme.danger : elementColor).opacity(bossAttackTelegraph ? 0.44 : 0.28),
                        elementColor.opacity(0.09),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 12,
                    endRadius: bossHeight * 0.85
                )
                .frame(height: bossHeight + 30)

                // 2. Living ambient arena particles behind boss (embers / arcane motes)
                if !reduceMotion {
                    Canvas { ctx, sz in
                        let w = sz.width
                        let h = sz.height
                        for i in 0..<14 {
                            let seed: Double = Double(i) * 1.73
                            let speed: Double = 0.28 + Double(i % 4) * 0.07
                            let rawPhase: Double = t * speed + seed
                            let phase: Double = rawPhase.truncatingRemainder(dividingBy: 1.0)
                            let normX: CGFloat = CGFloat(0.14 + 0.72 * ((sin(seed * 4.1) + 1.0) * 0.5))
                            let driftX: CGFloat = CGFloat(sin(t * 1.8 + seed) * 10.0)
                            let px: CGFloat = w * normX + driftX
                            let py: CGFloat = h * (0.95 - CGFloat(phase) * 0.88)
                            let baseAlpha: Double = bossAttackTelegraph ? 0.85 : 0.52
                            let alpha: Double = sin(phase * .pi) * baseAlpha
                            let r: CGFloat = CGFloat(2 + (i % 3))
                            let particleColor: Color = bossAttackTelegraph ? Theme.danger : elementColor
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                                with: .color(particleColor.opacity(alpha))
                            )
                        }
                    }
                    .frame(height: bossHeight + 16)
                    .allowsHitTesting(false)
                }

                // 3. Boss Attack Telegraph Warning Halo (glowing pulsing danger wave — NO ugly box!)
                if bossAttackTelegraph {
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Theme.danger, Theme.warning, Theme.danger.opacity(0.2), Theme.danger],
                                center: .center
                            ),
                            lineWidth: 3.5
                        )
                        .frame(width: bossHeight * 0.86, height: bossHeight * 0.86)
                        .scaleEffect(1.0 + CGFloat(sin(t * 14.0) * 0.04))
                        .blur(radius: 1.5)
                }

                // 4. MASSIVE FRAMELESS BOSS ARTWORK (Soft radial + bottom edge feather mask — NO square box, NO gold circle!)
                ZStack {
                    Image(bossImageName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: bossHeight * 1.18, height: bossHeight)
                        .clipped()
                        .mask(
                            // Seamless edge vignette mask so square JPEG edges vanish completely into the obsidian arena
                            RadialGradient(
                                stops: [
                                    .init(color: .white, location: 0.0),
                                    .init(color: .white, location: 0.56),
                                    .init(color: .white.opacity(0.65), location: 0.78),
                                    .init(color: .clear, location: 1.0)
                                ],
                                center: UnitPoint(x: 0.5, y: 0.44),
                                startRadius: 10,
                                endRadius: bossHeight * 0.62
                            )
                        )
                        // White-hot hit flash silhouette burst
                        .overlay {
                            if hitFlashOpacity > 0.01 {
                                Color.white
                                    .opacity(hitFlashOpacity)
                                    .blendMode(.plusLighter)
                                    .mask(
                                        RadialGradient(
                                            colors: [.white, .white.opacity(0.5), .clear],
                                            center: .center,
                                            startRadius: 8,
                                            endRadius: bossHeight * 0.55
                                        )
                                    )
                            }
                        }
                        // Crimson impact wound pulse
                        .overlay {
                            if crimsonWoundOpacity > 0.01 {
                                Color(hex: "FF2D55")
                                    .opacity(crimsonWoundOpacity)
                                    .blendMode(.screen)
                                    .mask(
                                        RadialGradient(
                                            colors: [.white, .clear],
                                            center: .center,
                                            startRadius: 4,
                                            endRadius: bossHeight * 0.52
                                        )
                                    )
                            }
                        }
                }
                .scaleEffect(x: scaleX * breathScale * lungeScale, y: scaleY * breathScale * lungeScale)
                .rotationEffect(.degrees(recoilTilt + shakeRot))
                .offset(x: shakeX, y: floatY + recoilOffsetY + lungeOffsetY + shakeY)
                .shadow(color: (bossAttackTelegraph ? Theme.danger : elementColor).opacity(0.42), radius: 22, y: 8)

                // 5. Multi-Style Exercise Attack Impact VFX Layer (Slashes, Arcane Novas, Arrow Volleys, Solar Beams + Floating Kinetic Numbers!)
                ForEach(impacts) { burst in
                    let age = now.timeIntervalSince(burst.createdAt)
                    if age >= 0 && age < 0.85 {
                        BossStrikeImpactLayer(burst: burst, age: age, stageSize: bossHeight)
                            .allowsHitTesting(false)
                    }
                }

                // 6. Boss Counter-Strike Claw Slash Overlay when Boss Hits Player!
                if bossClawFlash > 0.01 {
                    Canvas { ctx, sz in
                        let w = sz.width
                        let h = sz.height
                        for offset in [-22.0, 0.0, 22.0] {
                            var claw = Path()
                            claw.move(to: CGPoint(x: w * 0.22 + offset, y: h * 0.14))
                            claw.addQuadCurve(
                                to: CGPoint(x: w * 0.78 + offset * 0.6, y: h * 0.86),
                                control: CGPoint(x: w * 0.55 + offset, y: h * 0.45)
                            )
                            ctx.stroke(
                                claw,
                                with: .linearGradient(
                                    Gradient(colors: [.clear, Theme.danger, .white, Theme.danger, .clear]),
                                    startPoint: CGPoint(x: w * 0.22, y: h * 0.14),
                                    endPoint: CGPoint(x: w * 0.78, y: h * 0.86)
                                ),
                                style: StrokeStyle(lineWidth: 6.5, lineCap: .round)
                            )
                        }
                    }
                    .frame(height: bossHeight)
                    .opacity(bossClawFlash)
                    .allowsHitTesting(false)
                }

                // 7. Boss Telegraph Floating Warning Pill
                if bossAttackTelegraph {
                    VStack {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11, weight: .black))
                            Text(AppLanguageManager.shared.localized("INCOMING BOSS STRIKE!"))
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .tracking(1.1)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.danger.opacity(0.92)))
                        .overlay(Capsule().stroke(Theme.kingdomGoldBright.opacity(0.8), lineWidth: 1))
                        .shadow(color: Theme.danger.opacity(0.75), radius: 10)
                        Spacer()
                    }
                    .padding(.top, 6)
                    .transition(.scale.combined(with: .opacity))
                }

                // 8. Passive Boss Effect Chip (bottom-left atmospheric tag)
                if let passiveBadgeText, !passiveBadgeText.isEmpty, !bossAttackTelegraph {
                    VStack {
                        Spacer()
                        HStack {
                            HStack(spacing: 4) {
                                Circle().fill(elementColor).frame(width: 6, height: 6)
                                Text(passiveBadgeText.uppercased())
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.black.opacity(0.62)))
                            .overlay(Capsule().stroke(elementColor.opacity(0.5), lineWidth: 1))
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: bossHeight)
        }
        .onChange(of: hitTrigger) { _, _ in
            triggerPlayerHitFeedback()
        }
        .onChange(of: bossAttackTrigger) { _, _ in
            triggerBossAttackLunge()
        }
    }

    private func triggerPlayerHitFeedback() {
        let impact = BossImpactBurst(
            attackClass: attackClass,
            damage: max(1, lastDamageDealt),
            isCrit: lastHitWasCrit,
            combo: lastCombo,
            isWeaknessHit: isWeaknessHit,
            angleDegrees: Double.random(in: -38 ... -14) * (Bool.random() ? 1 : -1),
            offsetX: CGFloat.random(in: -32...32),
            offsetY: CGFloat.random(in: -24...18)
        )
        impacts.append(impact)
        if impacts.count > 8 {
            impacts.removeFirst(impacts.count - 8)
        }

        // Prune expired bursts cleanly
        let burstId = impact.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            impacts.removeAll { $0.id == burstId }
        }

        guard !reduceMotion else { return }

        // 1. Hit-stop freeze (large tier for crits, medium tier for normal hits)
        isHitStopped = true
        let hitStopDuration = lastHitWasCrit ? 0.085 : 0.048
        DispatchQueue.main.asyncAfter(deadline: .now() + hitStopDuration) {
            isHitStopped = false
        }

        // 2. Trauma accumulation & smooth decay
        trauma = min(1.0, trauma + (lastHitWasCrit ? 0.85 : 0.52))
        withAnimation(.easeOut(duration: lastHitWasCrit ? 0.42 : 0.28)) {
            trauma = 0
        }

        // 3. White-hot impact flash + crimson wound pulse
        hitFlashOpacity = lastHitWasCrit ? 0.72 : 0.48
        crimsonWoundOpacity = lastHitWasCrit ? 0.50 : 0.28
        withAnimation(.easeOut(duration: 0.14)) {
            hitFlashOpacity = 0
        }
        withAnimation(.easeOut(duration: 0.30)) {
            crimsonWoundOpacity = 0
        }

        // 4. Squash & stretch + directional knockback tilt
        let knockDir: Double = Bool.random() ? 1.0 : -1.0
        scaleX = lastHitWasCrit ? 1.18 : 1.11
        scaleY = lastHitWasCrit ? 0.83 : 0.90
        recoilTilt = knockDir * (lastHitWasCrit ? 6.5 : 3.8)
        recoilOffsetY = lastHitWasCrit ? -12 : -7

        withAnimation(.spring(response: 0.24, dampingFraction: 0.48)) {
            scaleX = 1.0
            scaleY = 1.0
            recoilTilt = 0
            recoilOffsetY = 0
        }
    }

    private func triggerBossAttackLunge() {
        guard !reduceMotion else { return }
        HapticManager.heavy()

        // Lunge aggressively toward the player camera!
        withAnimation(.easeIn(duration: 0.11)) {
            lungeScale = 1.20
            lungeOffsetY = 24
            bossClawFlash = 0.95
            trauma = 0.92
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.58)) {
                lungeScale = 1.0
                lungeOffsetY = 0
                trauma = 0
            }
            withAnimation(.easeOut(duration: 0.28)) {
                bossClawFlash = 0
            }
        }
    }
}

// MARK: - Class-Specific Animated Impact VFX + Floating Kinetic Damage Number

private struct BossStrikeImpactLayer: View {
    let burst: BossImpactBurst
    let age: TimeInterval
    let stageSize: CGFloat

    var body: some View {
        let p = min(1.0, age / 0.42) // VFX burst curve 0...1
        let numP = min(1.0, age / 0.85) // Floating damage number lifetime 0...1
        let vfxAlpha = max(0.0, 1.0 - pow(p, 1.8))

        ZStack {
            // Class-specific directional impact graphic!
            if age < 0.45 {
                Canvas { ctx, sz in
                    let cx = sz.width * 0.5 + burst.offsetX * 0.5
                    let cy = sz.height * 0.48 + burst.offsetY * 0.5

                    switch burst.attackClass {
                    case .swordsman:
                        // CRIMSON CLEAVE SLASH — Sweeping razor sword arc + directional spark burst
                        let sweep = stageSize * (0.45 + CGFloat(p) * 0.42)
                        let rad = burst.angleDegrees * .pi / 180.0
                        let dx = cos(rad) * sweep * 0.55
                        let dy = sin(rad) * sweep * 0.55
                        var slash = Path()
                        slash.move(to: CGPoint(x: cx - dx, y: cy - dy))
                        slash.addQuadCurve(
                            to: CGPoint(x: cx + dx, y: cy + dy),
                            control: CGPoint(x: cx - dy * 0.32, y: cy + dx * 0.32)
                        )
                        ctx.stroke(
                            slash,
                            with: .color(Theme.swordsmanColor.opacity(vfxAlpha * 0.85)),
                            style: StrokeStyle(lineWidth: (burst.isCrit ? 15 : 10) * CGFloat(1.0 - p * 0.65), lineCap: .round)
                        )
                        ctx.stroke(
                            slash,
                            with: .color(Color.white.opacity(vfxAlpha)),
                            style: StrokeStyle(lineWidth: (burst.isCrit ? 6 : 3.5) * CGFloat(1.0 - p * 0.6), lineCap: .round)
                        )
                        // Flying crimson sparks
                        for i in 0..<8 {
                            let a = Double(i) * (.pi / 4.0) + rad
                            let dist = CGFloat(p) * stageSize * 0.44
                            let sx = cx + cos(a) * dist
                            let sy = cy + sin(a) * dist
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: sx - 2.5, y: sy - 2.5, width: 5, height: 5)),
                                with: .color(Theme.kingdomGoldBright.opacity(vfxAlpha))
                            )
                        }

                    case .mage:
                        // ARCANE SHATTER NOVA — Expanding violet runic halo + crystalline shards
                        let radius = stageSize * (0.12 + CGFloat(p) * 0.44)
                        let ringRect = CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
                        ctx.stroke(
                            Path(ellipseIn: ringRect),
                            with: .color(Theme.mageColor.opacity(vfxAlpha)),
                            style: StrokeStyle(lineWidth: (burst.isCrit ? 7 : 4.5) * CGFloat(1.0 - p * 0.6))
                        )
                        // Secondary inner rune star
                        for i in 0..<6 {
                            let a = Double(i) * (.pi / 3.0) + p * 1.4
                            let d = radius * 0.88
                            let sx = cx + cos(a) * d
                            let sy = cy + sin(a) * d
                            var shard = Path()
                            shard.move(to: CGPoint(x: sx, y: sy - 5))
                            shard.addLine(to: CGPoint(x: sx + 3.5, y: sy))
                            shard.addLine(to: CGPoint(x: sx, y: sy + 5))
                            shard.addLine(to: CGPoint(x: sx - 3.5, y: sy))
                            shard.closeSubpath()
                            ctx.fill(shard, with: .color(Color.white.opacity(vfxAlpha)))
                        }

                    case .archer:
                        // EMERALD PIERCING VOLLEY — Triple high-velocity arrow streaks + shockwave ring
                        for idx in [-1, 0, 1] {
                            let shiftY = CGFloat(idx) * 16.0
                            let len = stageSize * 0.42
                            let xStart = cx - len * 0.55 + CGFloat(p) * 28
                            let xEnd = cx + len * 0.45 + CGFloat(p) * 28
                            var arrow = Path()
                            arrow.move(to: CGPoint(x: xStart, y: cy + shiftY + 12))
                            arrow.addLine(to: CGPoint(x: xEnd, y: cy + shiftY - 12))
                            ctx.stroke(
                                arrow,
                                with: .linearGradient(
                                    Gradient(colors: [.clear, Theme.archerColor, .white]),
                                    startPoint: CGPoint(x: xStart, y: cy + shiftY + 12),
                                    endPoint: CGPoint(x: xEnd, y: cy + shiftY - 12)
                                ),
                                style: StrokeStyle(lineWidth: idx == 0 ? 5.0 : 3.0, lineCap: .round)
                            )
                        }
                        let r = stageSize * (0.08 + CGFloat(p) * 0.30)
                        ctx.stroke(
                            Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                            with: .color(Theme.archerColor.opacity(vfxAlpha)),
                            lineWidth: 3.0
                        )

                    case .healer:
                        // SOLAR JUDGEMENT PILLAR — Radiant golden column + sun-ring explosion
                        let beamW = (burst.isCrit ? 34.0 : 22.0) * CGFloat(1.0 - p * 0.55)
                        let beamRect = CGRect(x: cx - beamW * 0.5, y: 0, width: beamW, height: sz.height)
                        ctx.fill(
                            Path(beamRect),
                            with: .linearGradient(
                                Gradient(colors: [.clear, Theme.healerColor.opacity(vfxAlpha * 0.8), .white.opacity(vfxAlpha), Theme.healerColor.opacity(vfxAlpha * 0.6), .clear]),
                                startPoint: CGPoint(x: cx, y: 0),
                                endPoint: CGPoint(x: cx, y: sz.height)
                            )
                        )
                        let r = stageSize * (0.14 + CGFloat(p) * 0.38)
                        ctx.stroke(
                            Path(ellipseIn: CGRect(x: cx - r, y: cy - r * 0.45, width: r * 2, height: r * 0.9)),
                            with: .color(Theme.kingdomGoldBright.opacity(vfxAlpha)),
                            lineWidth: 3.5
                        )
                    }

                    // Crit extra golden cross-flash
                    if burst.isCrit {
                        let cr = stageSize * (0.18 + CGFloat(p) * 0.42)
                        ctx.stroke(
                            Path(ellipseIn: CGRect(x: cx - cr, y: cy - cr, width: cr * 2, height: cr * 2)),
                            with: .color(Theme.kingdomGoldBright.opacity(vfxAlpha * 0.9)),
                            lineWidth: 2.5
                        )
                    }
                }
                .frame(height: stageSize)
            }

            // Kinetic Floating Damage Number (Arc trajectory + Overshoot Pop!)
            let popScale: CGFloat = numP < 0.14
                ? 0.5 + CGFloat(numP / 0.14) * (burst.isCrit ? 0.95 : 0.72)
                : (burst.isCrit ? 1.32 : 1.05) - CGFloat(numP - 0.14) * 0.18
            let riseY = -CGFloat(numP) * 78.0 + CGFloat(numP * numP) * 18.0
            let driftX = burst.offsetX * (1.0 + CGFloat(numP) * 0.6)
            let textAlpha = numP < 0.65 ? 1.0 : max(0.0, 1.0 - (numP - 0.65) / 0.35)

            VStack(spacing: 1) {
                if burst.isCrit || burst.isWeaknessHit {
                    Text(burst.isCrit ? "\(AppLanguageManager.shared.localized("CRIT"))!" : AppLanguageManager.shared.localized("WEAKNESS +25%"))
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(burst.isCrit ? Theme.kingdomGoldBright : Theme.mossBright)
                        .shadow(color: .black, radius: 3)
                }
                Text("-\(burst.damage)")
                    .font(.system(size: burst.isCrit ? 34 : 26, weight: .black, design: .rounded))
                    .foregroundStyle(
                        burst.isCrit
                            ? LinearGradient(colors: [.white, Theme.kingdomGoldBright, Color(hex: "F97316")], startPoint: .top, endPoint: .bottom)
                            : LinearGradient(colors: [.white, burst.attackClass.themeColor], startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: .black.opacity(0.95), radius: 3, y: 2)
                    .shadow(color: (burst.isCrit ? Theme.kingdomGoldBright : burst.attackClass.themeColor).opacity(0.75), radius: 8)
            }
            .scaleEffect(max(0.1, popScale))
            .offset(x: driftX, y: burst.offsetY + riseY)
            .opacity(textAlpha)
        }
    }
}
