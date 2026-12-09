import SwiftUI

// MARK: - Hand-Drawn Ancient Calligraphy Feather Quill (Replaces ALL Magic Wands!)

struct AncientQuillIcon: View {
    var size: CGFloat = 20
    var primaryColor: Color = Theme.mageColor
    var nibColor: Color = Theme.kingdomGoldBright
    var glow: Bool = true

    var body: some View {
        Canvas { ctx, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let s = min(w, h)
            let ox = (w - s) * 0.5
            let oy = (h - s) * 0.5

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: ox + x * s, y: oy + y * s)
            }

            // 1. Subtle golden ink shimmer glow behind plume
            if glow {
                let glowRect = CGRect(x: ox + s * 0.16, y: oy + s * 0.04, width: s * 0.76, height: s * 0.72)
                ctx.fill(
                    Path(ellipseIn: glowRect),
                    with: .radialGradient(
                        Gradient(colors: [primaryColor.opacity(0.32), .clear]),
                        center: pt(0.55, 0.36),
                        startRadius: 1,
                        endRadius: s * 0.44
                    )
                )
            }

            // 2. Full curved vintage goose/phoenix feather vane with hand-cut barb notches
            var vane = Path()
            vane.move(to: pt(0.24, 0.72))
            // Upper-left sculpted curve with two classic antique feather notches
            vane.addCurve(to: pt(0.36, 0.34), control1: pt(0.18, 0.56), control2: pt(0.22, 0.42))
            vane.addLine(to: pt(0.42, 0.36)) // barb notch 1
            vane.addLine(to: pt(0.40, 0.27))
            vane.addCurve(to: pt(0.66, 0.10), control1: pt(0.45, 0.19), control2: pt(0.55, 0.12))
            vane.addLine(to: pt(0.66, 0.16)) // barb notch 2
            vane.addLine(to: pt(0.73, 0.11))
            vane.addCurve(to: pt(0.92, 0.08), control1: pt(0.80, 0.07), control2: pt(0.87, 0.06))
            // Outer-right sweeping belly back down toward shaft
            vane.addCurve(to: pt(0.78, 0.42), control1: pt(0.92, 0.22), control2: pt(0.87, 0.34))
            vane.addLine(to: pt(0.69, 0.42)) // right barb notch
            vane.addLine(to: pt(0.74, 0.48))
            vane.addCurve(to: pt(0.32, 0.76), control1: pt(0.64, 0.62), control2: pt(0.46, 0.72))
            vane.closeSubpath()

            ctx.fill(
                vane,
                with: .linearGradient(
                    Gradient(colors: [
                        nibColor,
                        primaryColor.opacity(0.95),
                        primaryColor.opacity(0.72)
                    ]),
                    startPoint: pt(0.90, 0.08),
                    endPoint: pt(0.20, 0.78)
                )
            )
            ctx.stroke(
                vane,
                with: .color(Color.white.opacity(0.45)),
                style: StrokeStyle(lineWidth: max(0.7, s * 0.032), lineCap: .round, lineJoin: .round)
            )

            // 3. Delicate antique feather rib veins
            let veins: [(CGPoint, CGPoint)] = [
                (pt(0.44, 0.56), pt(0.32, 0.42)),
                (pt(0.56, 0.44), pt(0.46, 0.26)),
                (pt(0.68, 0.31), pt(0.62, 0.16)),
                (pt(0.52, 0.50), pt(0.68, 0.52)),
                (pt(0.64, 0.38), pt(0.80, 0.32))
            ]
            for (a, b) in veins {
                var vp = Path()
                vp.move(to: a)
                vp.addLine(to: b)
                ctx.stroke(vp, with: .color(Color.white.opacity(0.32)), lineWidth: max(0.6, s * 0.025))
            }

            // 4. Curved golden central rachis (quill spine) from feather tip to brass nib collar
            var shaft = Path()
            shaft.move(to: pt(0.88, 0.11))
            shaft.addQuadCurve(to: pt(0.23, 0.78), control: pt(0.52, 0.42))
            ctx.stroke(
                shaft,
                with: .linearGradient(
                    Gradient(colors: [Color.white, nibColor, Theme.kingdomBronze]),
                    startPoint: pt(0.88, 0.11),
                    endPoint: pt(0.22, 0.80)
                ),
                style: StrokeStyle(lineWidth: max(1.2, s * 0.07), lineCap: .round)
            )

            // 5. Forged antique calligraphy nib tip at lower-left
            var nib = Path()
            nib.move(to: pt(0.27, 0.73))
            nib.addLine(to: pt(0.11, 0.91))
            nib.addLine(to: pt(0.21, 0.85))
            nib.addLine(to: pt(0.31, 0.77))
            nib.closeSubpath()
            ctx.fill(nib, with: .color(nibColor))

            // 6. Subtle flowing ancient ink flourish stroke beneath the nib
            var inkStroke = Path()
            inkStroke.move(to: pt(0.10, 0.92))
            inkStroke.addQuadCurve(to: pt(0.42, 0.91), control: pt(0.24, 0.98))
            ctx.stroke(
                inkStroke,
                with: .linearGradient(
                    Gradient(colors: [nibColor.opacity(0.9), primaryColor.opacity(0.35), .clear]),
                    startPoint: pt(0.10, 0.92),
                    endPoint: pt(0.42, 0.91)
                ),
                style: StrokeStyle(lineWidth: max(1.0, s * 0.055), lineCap: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified Class Glyph (Uses AncientQuillIcon for Mage — Zero Wands!)

struct CharacterClassGlyph: View {
    let charClass: CharacterClass
    var size: CGFloat = 18
    var tint: Color? = nil

    var body: some View {
        let activeColor = tint ?? charClass.themeColor
        switch charClass {
        case .mage:
            AncientQuillIcon(
                size: size * 1.18,
                primaryColor: activeColor,
                nibColor: Theme.kingdomGoldBright,
                glow: true
            )
        case .archer:
            Image(systemName: "scope")
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(activeColor)
        case .swordsman:
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(activeColor)
        case .healer:
            Image(systemName: "cross.fill")
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(activeColor)
        }
    }
}

// MARK: - Main Hub Gold Treasure Chest Button (Matches 44x44 Header Circles + Glittering Coin Count)

struct GoldChestHeaderButton: View {
    let gold: Int
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var formattedGold: String {
        if gold >= 1_000_000 {
            return String(format: "%.1fM", Double(gold) / 1_000_000.0)
        } else if gold >= 10_000 {
            return String(format: "%.1fK", Double(gold) / 1_000.0)
        }
        return "\(gold)"
    }

    var body: some View {
        Button(action: {
            HapticManager.selection()
            action()
        }) {
            TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 : 1.0 / 24.0, paused: reduceMotion)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let shimmer = (sin(t * 3.1) + 1.0) * 0.5

                ZStack {
                    // Matching 44x44 royal circular medal housing
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(hex: "3D280C"),
                                    Color(hex: "1B1209")
                                ],
                                center: .center,
                                startRadius: 2,
                                endRadius: 24
                            )
                        )
                        .frame(width: 44, height: 44)
                        .overlay(
                            Circle()
                                .stroke(
                                    LinearGradient(
                                        colors: [
                                            Theme.kingdomGoldBright.opacity(0.85 + shimmer * 0.15),
                                            Theme.kingdomBronze,
                                            Theme.kingdomGold.opacity(0.65)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 1.5
                                )
                        )
                        .shadow(color: Theme.kingdomGold.opacity(0.28 + shimmer * 0.16), radius: 8, y: 2)

                    // Hand-drawn miniature open treasure chest overflowing with gold
                    Canvas { ctx, sz in
                        let w = sz.width
                        let h = sz.height

                        // Warm gold aura spilling out of chest
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: w * 0.16, y: h * 0.22, width: w * 0.68, height: h * 0.40)),
                            with: .radialGradient(
                                Gradient(colors: [Theme.kingdomGoldBright.opacity(0.55 + shimmer * 0.2), .clear]),
                                center: CGPoint(x: w * 0.5, y: h * 0.44),
                                startRadius: 1,
                                endRadius: w * 0.36
                            )
                        )

                        // Raised wooden lid (open slightly at top)
                        let lidRect = CGRect(x: w * 0.22, y: h * 0.28, width: w * 0.56, height: h * 0.18)
                        let lidPath = Path(roundedRect: lidRect, cornerRadius: 4)
                        ctx.fill(lidPath, with: .linearGradient(
                            Gradient(colors: [Color(hex: "6E421B"), Color(hex: "3E230D")]),
                            startPoint: CGPoint(x: w * 0.5, y: lidRect.minY),
                            endPoint: CGPoint(x: w * 0.5, y: lidRect.maxY)
                        ))
                        ctx.stroke(lidPath, with: .color(Theme.kingdomGold), lineWidth: 1.2)

                        // Glowing heap of gold coins brimming between lid and base
                        let coins: [(CGFloat, CGFloat, CGFloat)] = [
                            (0.36, 0.46, 3.2), (0.46, 0.42, 3.5), (0.56, 0.43, 3.4),
                            (0.64, 0.46, 3.0), (0.42, 0.48, 3.2), (0.52, 0.47, 3.6)
                        ]
                        for (cx, cy, r) in coins {
                            let cRect = CGRect(x: w * cx - r, y: h * cy - r, width: r * 2, height: r * 2)
                            ctx.fill(Path(ellipseIn: cRect), with: .color(Theme.kingdomGoldBright))
                            ctx.stroke(Path(ellipseIn: cRect), with: .color(Theme.kingdomBronze), lineWidth: 0.6)
                        }

                        // Chest oak body
                        let bodyRect = CGRect(x: w * 0.20, y: h * 0.48, width: w * 0.60, height: h * 0.30)
                        let bodyPath = Path(roundedRect: bodyRect, cornerRadius: 4)
                        ctx.fill(bodyPath, with: .linearGradient(
                            Gradient(colors: [Color(hex: "7B481C"), Color(hex: "3B200B")]),
                            startPoint: CGPoint(x: w * 0.5, y: bodyRect.minY),
                            endPoint: CGPoint(x: w * 0.5, y: bodyRect.maxY)
                        ))
                        ctx.stroke(bodyPath, with: .color(Theme.kingdomGoldBright.opacity(0.9)), lineWidth: 1.3)

                        // Vertical iron/gold straps
                        ctx.fill(Path(CGRect(x: w * 0.31, y: h * 0.48, width: 2.2, height: h * 0.30)), with: .color(Theme.kingdomGold))
                        ctx.fill(Path(CGRect(x: w * 0.64, y: h * 0.48, width: 2.2, height: h * 0.30)), with: .color(Theme.kingdomGold))

                        // Central golden lock clasp
                        let clasp = CGRect(x: w * 0.44, y: h * 0.53, width: w * 0.12, height: h * 0.14)
                        ctx.fill(Path(roundedRect: clasp, cornerRadius: 2), with: .color(Theme.kingdomGoldBright))

                        // Animated glittering gold coin sparkles floating above the chest
                        for i in 0..<3 {
                            let phase = (t * 0.9 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                            let sx = w * (0.28 + CGFloat(i) * 0.22) + CGFloat(sin(t * 2.5 + Double(i) * 2.0)) * 2.0
                            let sy = h * (0.36 - CGFloat(phase) * 0.28)
                            let alpha = sin(phase * .pi)
                            let sr = 1.6 + CGFloat(alpha) * 1.4
                            var star = Path()
                            star.move(to: CGPoint(x: sx, y: sy - sr))
                            star.addLine(to: CGPoint(x: sx + sr * 0.35, y: sy - sr * 0.35))
                            star.addLine(to: CGPoint(x: sx + sr, y: sy))
                            star.addLine(to: CGPoint(x: sx + sr * 0.35, y: sy + sr * 0.35))
                            star.addLine(to: CGPoint(x: sx, y: sy + sr))
                            star.addLine(to: CGPoint(x: sx - sr * 0.35, y: sy + sr * 0.35))
                            star.addLine(to: CGPoint(x: sx - sr, y: sy))
                            star.addLine(to: CGPoint(x: sx - sr * 0.35, y: sy - sr * 0.35))
                            star.closeSubpath()
                            ctx.fill(star, with: .color(Theme.kingdomGoldBright.opacity(alpha)))
                        }
                    }
                    .frame(width: 44, height: 44)
                }
                .overlay(alignment: .top) {
                    // Sparkling golden coin-number badge perched gleaming above the chest
                    HStack(spacing: 2) {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [.white, Theme.kingdomGoldBright, Theme.gold],
                                    center: .topLeading,
                                    startRadius: 0.5,
                                    endRadius: 5
                                )
                            )
                            .frame(width: 7, height: 7)
                        Text(formattedGold)
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.white, Theme.kingdomGoldBright, Theme.gold],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color(hex: "1B1206").opacity(0.95))
                            .overlay(
                                Capsule()
                                    .stroke(Theme.kingdomGoldBright.opacity(0.75 + shimmer * 0.25), lineWidth: 1)
                            )
                    )
                    .shadow(color: Theme.kingdomGoldBright.opacity(0.5 + shimmer * 0.3), radius: 5)
                    .offset(y: -8)
                }
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel("\(gold) Gold")
    }
}

// MARK: - Bespoke Bottom Tab Bar RPG Emblems (Replaces Generic Stickman / Plain Symbols)

struct RPGTabGlyphView: View {
    let tabIndex: Int
    let isSelected: Bool
    var size: CGFloat = 22

    private var activeGradient: LinearGradient {
        if isSelected {
            return LinearGradient(
                colors: [Theme.kingdomGoldBright, Theme.kingdomGold, Color(hex: "D97706")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [Theme.textMuted.opacity(0.85), Theme.textMuted.opacity(0.60)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let h = sz.height
            let s = min(w, h)
            let ox = (w - s) * 0.5
            let oy = (h - s) * 0.5
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }

            let fillStyle: GraphicsContext.Shading = isSelected
                ? .linearGradient(
                    Gradient(colors: [Theme.kingdomGoldBright, Theme.kingdomGold, Theme.kingdomBronze]),
                    startPoint: pt(0.2, 0.05),
                    endPoint: pt(0.8, 0.95)
                )
                : .color(Theme.textMuted.opacity(0.78))

            switch tabIndex {
            case 0: // HOME — Fantasy Fortress Keep with Warm Hearth Arch
                var keep = Path()
                // Battlements top
                keep.move(to: pt(0.18, 0.34))
                keep.addLine(to: pt(0.18, 0.20))
                keep.addLine(to: pt(0.32, 0.20))
                keep.addLine(to: pt(0.32, 0.28))
                keep.addLine(to: pt(0.43, 0.28))
                keep.addLine(to: pt(0.43, 0.14))
                keep.addLine(to: pt(0.50, 0.06)) // spire tip
                keep.addLine(to: pt(0.57, 0.14))
                keep.addLine(to: pt(0.57, 0.28))
                keep.addLine(to: pt(0.68, 0.28))
                keep.addLine(to: pt(0.68, 0.20))
                keep.addLine(to: pt(0.82, 0.20))
                keep.addLine(to: pt(0.82, 0.34))
                keep.addLine(to: pt(0.86, 0.88))
                keep.addLine(to: pt(0.14, 0.88))
                keep.closeSubpath()
                ctx.fill(keep, with: fillStyle)

                // Warm glowing arched doorway
                var gate = Path()
                gate.move(to: pt(0.39, 0.88))
                gate.addLine(to: pt(0.39, 0.62))
                gate.addQuadCurve(to: pt(0.61, 0.62), control: pt(0.50, 0.48))
                gate.addLine(to: pt(0.61, 0.88))
                gate.closeSubpath()
                ctx.fill(gate, with: .color(isSelected ? Color(hex: "2A1606") : Color(hex: "0D1017")))

                if isSelected {
                    ctx.fill(Path(ellipseIn: CGRect(x: ox + s * 0.45, y: oy + s * 0.68, width: s * 0.10, height: s * 0.12)), with: .color(Color(hex: "F97316")))
                }

            case 1: // TRAIN — Forged Runic War-Anvil & Rising Forge Flame (NO stickman!)
                // Forge flame crest rising above anvil
                var flame = Path()
                flame.move(to: pt(0.50, 0.08))
                flame.addCurve(to: pt(0.68, 0.36), control1: pt(0.64, 0.16), control2: pt(0.72, 0.28))
                flame.addCurve(to: pt(0.50, 0.46), control1: pt(0.65, 0.44), control2: pt(0.56, 0.46))
                flame.addCurve(to: pt(0.32, 0.36), control1: pt(0.44, 0.46), control2: pt(0.35, 0.44))
                flame.addCurve(to: pt(0.50, 0.08), control1: pt(0.28, 0.28), control2: pt(0.38, 0.16))
                flame.closeSubpath()
                ctx.fill(flame, with: isSelected ? .color(Theme.mossBright) : fillStyle)

                // Anvil horn & heavy forged base
                var anvil = Path()
                anvil.move(to: pt(0.08, 0.54))
                anvil.addQuadCurve(to: pt(0.34, 0.50), control: pt(0.20, 0.50))
                anvil.addLine(to: pt(0.84, 0.50))
                anvil.addLine(to: pt(0.90, 0.58))
                anvil.addLine(to: pt(0.74, 0.65))
                anvil.addLine(to: pt(0.68, 0.78))
                anvil.addLine(to: pt(0.82, 0.88))
                anvil.addLine(to: pt(0.24, 0.88))
                anvil.addLine(to: pt(0.38, 0.78))
                anvil.addLine(to: pt(0.33, 0.64))
                anvil.addQuadCurve(to: pt(0.08, 0.54), control: pt(0.18, 0.62))
                anvil.closeSubpath()
                ctx.fill(anvil, with: fillStyle)

            case 2: // ARENA — Crossed Coliseum Blades with Spark Star
                func drawBlade(mirrored: Bool) {
                    var b = Path()
                    let x0: CGFloat = mirrored ? 0.84 : 0.16
                    let x1: CGFloat = mirrored ? 0.20 : 0.80
                    let gx0: CGFloat = mirrored ? 0.68 : 0.32
                    let gx1: CGFloat = mirrored ? 0.84 : 0.16
                    b.move(to: pt(x0, 0.12))
                    b.addLine(to: pt(x1, 0.76))
                    ctx.stroke(b, with: fillStyle, style: StrokeStyle(lineWidth: max(2.2, s * 0.12), lineCap: .round))
                    var guardLine = Path()
                    guardLine.move(to: pt(gx0, 0.60))
                    guardLine.addLine(to: pt(gx1, 0.78))
                    ctx.stroke(guardLine, with: fillStyle, style: StrokeStyle(lineWidth: max(1.8, s * 0.09), lineCap: .round))
                    var pommel = Path()
                    pommel.move(to: pt(x1, 0.76))
                    pommel.addLine(to: pt(mirrored ? 0.12 : 0.88, 0.86))
                    ctx.stroke(pommel, with: fillStyle, style: StrokeStyle(lineWidth: max(2.0, s * 0.10), lineCap: .round))
                }
                drawBlade(mirrored: false)
                drawBlade(mirrored: true)
                if isSelected {
                    let spark = Path(ellipseIn: CGRect(x: ox + s * 0.42, y: oy + s * 0.36, width: s * 0.16, height: s * 0.16))
                    ctx.fill(spark, with: .color(.white))
                }

            case 3: // CLAN — Heraldic Guild War Banner & Crown Crest
                // Crossbar
                var rod = Path()
                rod.move(to: pt(0.16, 0.18))
                rod.addLine(to: pt(0.84, 0.18))
                ctx.stroke(rod, with: fillStyle, style: StrokeStyle(lineWidth: max(2.0, s * 0.09), lineCap: .round))

                // Hanging notched heraldic banner
                var banner = Path()
                banner.move(to: pt(0.24, 0.22))
                banner.addLine(to: pt(0.76, 0.22))
                banner.addLine(to: pt(0.76, 0.76))
                banner.addLine(to: pt(0.50, 0.92))
                banner.addLine(to: pt(0.24, 0.76))
                banner.closeSubpath()
                ctx.fill(banner, with: fillStyle)

                // Inner crown emblem cut-in
                var crown = Path()
                crown.move(to: pt(0.35, 0.60))
                crown.addLine(to: pt(0.37, 0.40))
                crown.addLine(to: pt(0.45, 0.49))
                crown.addLine(to: pt(0.50, 0.36))
                crown.addLine(to: pt(0.55, 0.49))
                crown.addLine(to: pt(0.63, 0.40))
                crown.addLine(to: pt(0.65, 0.60))
                crown.closeSubpath()
                ctx.fill(crown, with: .color(isSelected ? Color(hex: "221208") : Color(hex: "0D1017")))

            default: // RAIDS — Horned World-Boss Dragon Skull with Glowing Ember Eyes
                // Swept dragon horns
                var horns = Path()
                horns.move(to: pt(0.28, 0.34))
                horns.addQuadCurve(to: pt(0.12, 0.10), control: pt(0.12, 0.26))
                horns.addQuadCurve(to: pt(0.38, 0.24), control: pt(0.24, 0.18))
                horns.move(to: pt(0.72, 0.34))
                horns.addQuadCurve(to: pt(0.88, 0.10), control: pt(0.88, 0.26))
                horns.addQuadCurve(to: pt(0.62, 0.24), control: pt(0.76, 0.18))
                ctx.fill(horns, with: fillStyle)

                // Cranium + fanged jaw
                var skull = Path()
                skull.move(to: pt(0.50, 0.18))
                skull.addCurve(to: pt(0.80, 0.48), control1: pt(0.72, 0.18), control2: pt(0.82, 0.32))
                skull.addLine(to: pt(0.72, 0.70))
                skull.addLine(to: pt(0.66, 0.86))
                skull.addLine(to: pt(0.58, 0.78))
                skull.addLine(to: pt(0.50, 0.88))
                skull.addLine(to: pt(0.42, 0.78))
                skull.addLine(to: pt(0.34, 0.86))
                skull.addLine(to: pt(0.28, 0.70))
                skull.addLine(to: pt(0.20, 0.48))
                skull.addCurve(to: pt(0.50, 0.18), control1: pt(0.18, 0.32), control2: pt(0.28, 0.18))
                skull.closeSubpath()
                ctx.fill(skull, with: fillStyle)

                // Fierce glowing eyes
                let eyeColor: Color = isSelected ? Color(hex: "FF3B30") : Color(hex: "0D1017")
                var leftEye = Path()
                leftEye.move(to: pt(0.31, 0.48))
                leftEye.addLine(to: pt(0.44, 0.54))
                leftEye.addLine(to: pt(0.34, 0.60))
                leftEye.closeSubpath()
                var rightEye = Path()
                rightEye.move(to: pt(0.69, 0.48))
                rightEye.addLine(to: pt(0.56, 0.54))
                rightEye.addLine(to: pt(0.66, 0.60))
                rightEye.closeSubpath()
                ctx.fill(leftEye, with: .color(eyeColor))
                ctx.fill(rightEye, with: .color(eyeColor))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Bespoke Illustrated Arena 4-Mode Circular Emblems

enum ArenaEmblemMode {
    case storyCampaign
    case speedDuel1v1
    case coop3v3
    case bossRaid
}

struct ArenaModeEmblemView: View {
    let mode: ArenaEmblemMode
    let accentColor: Color
    var size: CGFloat = 58
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 : 1.0 / 24.0, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let pulse = (sin(t * 2.6) + 1.0) * 0.5

            ZStack {
                // Deep beveled royal medallion backing
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [accentColor.opacity(0.34 + pulse * 0.10), Color(hex: "0E1119")],
                            center: .center,
                            startRadius: 2,
                            endRadius: size * 0.52
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [accentColor.opacity(0.92), Theme.kingdomGoldBright.opacity(0.55), accentColor.opacity(0.35)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.8
                            )
                    )
                    .shadow(color: accentColor.opacity(0.38), radius: 10, y: 3)

                Canvas { ctx, sz in
                    let w = sz.width
                    let h = sz.height
                    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * h) }

                    switch mode {
                    case .storyCampaign:
                        // Ancient Unfurled Map Scroll + Glowing Golden Compass Rose
                        let scrollRect = CGRect(x: w * 0.22, y: h * 0.22, width: w * 0.56, height: h * 0.56)
                        let scroll = Path(roundedRect: scrollRect, cornerRadius: 6)
                        ctx.fill(scroll, with: .linearGradient(
                            Gradient(colors: [Color(hex: "F3DEC0"), Color(hex: "C8A16B")]),
                            startPoint: pt(0.2, 0.2),
                            endPoint: pt(0.8, 0.8)
                        ))
                        ctx.stroke(scroll, with: .color(Color(hex: "5E3B18")), lineWidth: 1.5)

                        // Rolled wooden ends
                        ctx.fill(Path(roundedRect: CGRect(x: w * 0.18, y: h * 0.18, width: w * 0.64, height: h * 0.09), cornerRadius: 3), with: .color(Theme.kingdomGold))
                        ctx.fill(Path(roundedRect: CGRect(x: w * 0.18, y: h * 0.73, width: w * 0.64, height: h * 0.09), cornerRadius: 3), with: .color(Theme.kingdomGold))

                        // Dotted adventure path + emerald X waypoint
                        var route = Path()
                        route.move(to: pt(0.32, 0.62))
                        route.addQuadCurve(to: pt(0.66, 0.36), control: pt(0.45, 0.36))
                        ctx.stroke(route, with: .color(Color(hex: "1B4332")), style: StrokeStyle(lineWidth: 1.8, dash: [3, 2.5]))

                        // Glowing emerald compass star at center-right
                        var star = Path()
                        star.move(to: pt(0.64, 0.28))
                        star.addLine(to: pt(0.68, 0.36))
                        star.addLine(to: pt(0.75, 0.40))
                        star.addLine(to: pt(0.68, 0.44))
                        star.addLine(to: pt(0.64, 0.52))
                        star.addLine(to: pt(0.60, 0.44))
                        star.addLine(to: pt(0.53, 0.40))
                        star.addLine(to: pt(0.60, 0.36))
                        star.closeSubpath()
                        ctx.fill(star, with: .color(Theme.mossBright))

                    case .speedDuel1v1:
                        // Twin Clashing Runic Blades with Fiery Impact Lightning
                        let bladeGrad = GraphicsContext.Shading.linearGradient(
                            Gradient(colors: [.white, Color(hex: "E2E8F0"), Color(hex: "94A3B8")]),
                            startPoint: pt(0.2, 0.15),
                            endPoint: pt(0.8, 0.85)
                        )
                        var b1 = Path()
                        b1.move(to: pt(0.22, 0.20))
                        b1.addLine(to: pt(0.74, 0.74))
                        ctx.stroke(b1, with: bladeGrad, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        var g1 = Path()
                        g1.move(to: pt(0.60, 0.74))
                        g1.addLine(to: pt(0.76, 0.58))
                        ctx.stroke(g1, with: .color(Theme.kingdomGoldBright), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))

                        var b2 = Path()
                        b2.move(to: pt(0.78, 0.20))
                        b2.addLine(to: pt(0.26, 0.74))
                        ctx.stroke(b2, with: bladeGrad, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                        var g2 = Path()
                        g2.move(to: pt(0.40, 0.74))
                        g2.addLine(to: pt(0.24, 0.58))
                        ctx.stroke(g2, with: .color(Theme.kingdomGoldBright), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))

                        // Animated clash flash star in center
                        let r = 7.0 + pulse * 3.0
                        var burst = Path()
                        burst.move(to: CGPoint(x: w * 0.5, y: h * 0.46 - r))
                        burst.addLine(to: CGPoint(x: w * 0.5 + r * 0.32, y: h * 0.46 - r * 0.32))
                        burst.addLine(to: CGPoint(x: w * 0.5 + r, y: h * 0.46))
                        burst.addLine(to: CGPoint(x: w * 0.5 + r * 0.32, y: h * 0.46 + r * 0.32))
                        burst.addLine(to: CGPoint(x: w * 0.5, y: h * 0.46 + r))
                        burst.addLine(to: CGPoint(x: w * 0.5 - r * 0.32, y: h * 0.46 + r * 0.32))
                        burst.addLine(to: CGPoint(x: w * 0.5 - r, y: h * 0.46))
                        burst.addLine(to: CGPoint(x: w * 0.5 - r * 0.32, y: h * 0.46 - r * 0.32))
                        burst.closeSubpath()
                        ctx.fill(burst, with: .color(Color(hex: "FF5A5F")))

                    case .coop3v3:
                        // Trio of Interlocking Azure & Gold Vanguard Shields
                        func drawShield(cx: CGFloat, cy: CGFloat, scale: CGFloat, tint: Color) {
                            let sw = w * 0.34 * scale
                            let sh = h * 0.40 * scale
                            var p = Path()
                            p.move(to: CGPoint(x: cx, y: cy - sh * 0.5))
                            p.addLine(to: CGPoint(x: cx + sw * 0.5, y: cy - sh * 0.28))
                            p.addLine(to: CGPoint(x: cx + sw * 0.42, y: cy + sh * 0.16))
                            p.addQuadCurve(to: CGPoint(x: cx, y: cy + sh * 0.52), control: CGPoint(x: cx + sw * 0.28, y: cy + sh * 0.42))
                            p.addQuadCurve(to: CGPoint(x: cx - sw * 0.42, y: cy + sh * 0.16), control: CGPoint(x: cx - sw * 0.28, y: cy + sh * 0.42))
                            p.addLine(to: CGPoint(x: cx - sw * 0.5, y: cy - sh * 0.28))
                            p.closeSubpath()
                            ctx.fill(p, with: .color(tint))
                            ctx.stroke(p, with: .color(Theme.kingdomGoldBright), lineWidth: 1.4)
                        }
                        drawShield(cx: w * 0.31, cy: h * 0.56, scale: 0.78, tint: Color(hex: "1E40AF"))
                        drawShield(cx: w * 0.69, cy: h * 0.56, scale: 0.78, tint: Color(hex: "1E40AF"))
                        drawShield(cx: w * 0.50, cy: h * 0.48, scale: 1.02, tint: Color(hex: "0284C7"))
                        // Center bright chevron on lead shield
                        var chev = Path()
                        chev.move(to: pt(0.42, 0.44))
                        chev.addLine(to: pt(0.50, 0.55))
                        chev.addLine(to: pt(0.58, 0.44))
                        ctx.stroke(chev, with: .color(Theme.kingdomGoldBright), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

                    case .bossRaid:
                        // Horned Obsidian-Gold Dragon Crown over Blazing Embers
                        var halo = Path(ellipseIn: CGRect(x: w * 0.20, y: h * 0.20, width: w * 0.60, height: h * 0.60))
                        ctx.fill(halo, with: .radialGradient(
                            Gradient(colors: [Color(hex: "F97316").opacity(0.45 + pulse * 0.2), .clear]),
                            center: pt(0.5, 0.5),
                            startRadius: 2,
                            endRadius: w * 0.34
                        ))

                        var horns = Path()
                        horns.move(to: pt(0.30, 0.40))
                        horns.addQuadCurve(to: pt(0.16, 0.16), control: pt(0.15, 0.30))
                        horns.addQuadCurve(to: pt(0.40, 0.32), control: pt(0.28, 0.24))
                        horns.move(to: pt(0.70, 0.40))
                        horns.addQuadCurve(to: pt(0.84, 0.16), control: pt(0.85, 0.30))
                        horns.addQuadCurve(to: pt(0.60, 0.32), control: pt(0.72, 0.24))
                        ctx.fill(horns, with: .color(Theme.kingdomGoldBright))

                        var head = Path()
                        head.move(to: pt(0.50, 0.24))
                        head.addLine(to: pt(0.76, 0.48))
                        head.addLine(to: pt(0.66, 0.78))
                        head.addLine(to: pt(0.50, 0.84))
                        head.addLine(to: pt(0.34, 0.78))
                        head.addLine(to: pt(0.24, 0.48))
                        head.closeSubpath()
                        ctx.fill(head, with: .linearGradient(
                            Gradient(colors: [Color(hex: "991B1B"), Color(hex: "450A0A")]),
                            startPoint: pt(0.5, 0.24),
                            endPoint: pt(0.5, 0.84)
                        ))
                        ctx.stroke(head, with: .color(Theme.kingdomGoldBright), lineWidth: 1.5)

                        // Glowing molten amber eyes
                        ctx.fill(Path(ellipseIn: CGRect(x: w * 0.34, y: h * 0.49, width: w * 0.11, height: h * 0.07)), with: .color(Theme.kingdomGoldBright))
                        ctx.fill(Path(ellipseIn: CGRect(x: w * 0.55, y: h * 0.49, width: w * 0.11, height: h * 0.07)), with: .color(Theme.kingdomGoldBright))
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
    }
}
