import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Biome Identity System

/// Visual material & craft dialect per screen location.
enum RPGBiome {
    case tavernMoss     // Weathered timber, mossy stone ledges, warm iron rivets
    case royalKingdom   // Hammered guild gold filigree, royal velvet-obsidian slate
    case combatObsidian // Forged dark steel, crimson/class tactical trim
}

extension BackgroundType {
    var biome: RPGBiome {
        switch self {
        case .tavern, .village, .forest, .trainingRuins, .general, .mountain:
            return .tavernMoss
        case .shop, .clanHall, .castle:
            return .royalKingdom
        case .arena:
            return .combatObsidian
        }
    }
}

// MARK: - Haptic Feedback Helper

@MainActor
enum HapticManager {
    #if canImport(UIKit)
    private static let lightGenerator: UIImpactFeedbackGenerator = {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.prepare()
        return g
    }()
    private static let mediumGenerator: UIImpactFeedbackGenerator = {
        let g = UIImpactFeedbackGenerator(style: .medium)
        g.prepare()
        return g
    }()
    private static let heavyGenerator: UIImpactFeedbackGenerator = {
        let g = UIImpactFeedbackGenerator(style: .heavy)
        g.prepare()
        return g
    }()
    private static let selectionGenerator: UISelectionFeedbackGenerator = {
        let g = UISelectionFeedbackGenerator()
        g.prepare()
        return g
    }()
    private static let notificationGenerator: UINotificationFeedbackGenerator = {
        let g = UINotificationFeedbackGenerator()
        g.prepare()
        return g
    }()
    #endif

    static let enabledKey = "fitrpg_haptics_enabled"

    static var isEnabled: Bool {
        get {
            UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
        }
    }

    static func light() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        lightGenerator.impactOccurred()
        lightGenerator.prepare()
        #endif
    }

    static func medium() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        mediumGenerator.impactOccurred()
        mediumGenerator.prepare()
        #endif
    }

    static func heavy() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        heavyGenerator.impactOccurred()
        heavyGenerator.prepare()
        #endif
    }

    static func selection() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
        #endif
    }

    static func success() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.success)
        notificationGenerator.prepare()
        #endif
    }

    static func warning() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.warning)
        notificationGenerator.prepare()
        #endif
    }

    static func error() {
        guard isEnabled else { return }
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.error)
        notificationGenerator.prepare()
        #endif
    }
}

// MARK: - Design Tokens

struct Theme {
    // Deep Obsidian, Tavern Timber & Royal Slate Surfaces
    static let background = Color(hex: "080B11")
    static let cardBackground = Color(hex: "111622")
    static let cardSurface = Color(hex: "151C2B")
    static let secondaryCard = Color(hex: "1D2638")

    // Tavern Timber & Moss Palette
    static let tavernWoodDark = Color(hex: "16110D")
    static let tavernWood = Color(hex: "271D15")
    static let tavernWoodHighlight = Color(hex: "433122")
    static let mossDark = Color(hex: "1D3B23")
    static let mossMid = Color(hex: "3A6E3C")
    static let mossBright = Color(hex: "6BAE52")

    // Royal Kingdom Gold & Velvet Palette
    static let royalObsidian = Color(hex: "120F1C")
    static let royalPlum = Color(hex: "1E172E")
    static let kingdomGold = Color(hex: "E6B84F")
    static let kingdomGoldBright = Color(hex: "FFF0B5")
    static let kingdomBronze = Color(hex: "9A6520")

    // Core Brand / Class Colors
    static let primary = Color(hex: "3B82F6")
    static let accent = Color(hex: "6366F1")
    static let gold = Color(hex: "F59E0B")
    static let goldBright = Color(hex: "FCD34D")
    static let cyan = Color(hex: "22D3EE")

    // Standardized Gold Coin Icon
    static let goldCoinIcon = "dollarsign.circle.fill"

    // Class-specific hues
    static let archerColor = Color(hex: "10B981")
    static let mageColor = Color(hex: "8B5CF6")
    static let swordsmanColor = Color(hex: "EF4444")
    static let healerColor = Color(hex: "F59E0B")

    // Status Colors
    static let success = Color(hex: "10B981")
    static let danger = Color(hex: "EF4444")
    static let warning = Color(hex: "F59E0B")
    static let info = Color(hex: "38BDF8")

    // Neutral Text Colors (textMuted boosted to #94A3B8 for >6:1 WCAG AA contrast on dark cards)
    static let textPrimary = Color(hex: "F8FAFC")
    static let textSecondary = Color(hex: "C3CDDC")
    static let textMuted = Color(hex: "94A3B8")

    // Border / Outline
    static let border = Color.white.opacity(0.14)
    static let borderHighlight = Color.white.opacity(0.26)

    // Unified Motion Curves
    enum Motion {
        static let snappy = Animation.spring(duration: 0.22, bounce: 0.14)
        static let press = Animation.spring(response: 0.22, dampingFraction: 0.68)
        static let card = Animation.spring(duration: 0.28, bounce: 0.12)
        static let celebration = Animation.spring(duration: 0.36, bounce: 0.20)
        static let easeOut = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.22)
    }

    /// Readable container max width for iPad while filling iPhone width gracefully.
    static let readableMaxWidth: CGFloat = 680
}

// MARK: - Class Visual Identity Helpers

extension CharacterClass {
    var iconName: String {
        switch self {
        case .archer: return "scope"
        case .mage: return "pencil.and.outline"
        case .swordsman: return "shield.lefthalf.filled"
        case .healer: return "cross.fill"
        }
    }

    var shortTitle: String {
        switch self {
        case .archer: return "RANGER"
        case .mage: return "ARCANE"
        case .swordsman: return "VANGUARD"
        case .healer: return "PALADIN"
        }
    }

    var gradientColors: [Color] {
        switch self {
        case .archer: return [Color(hex: "10B981"), Color(hex: "059669")]
        case .mage: return [Color(hex: "A855F7"), Color(hex: "6366F1")]
        case .swordsman: return [Color(hex: "EF4444"), Color(hex: "B91C1C")]
        case .healer: return [Color(hex: "FBBF24"), Color(hex: "D97706")]
        }
    }

    /// Optimal contrasting text color on top of this class's solid accent fill.
    var contrastingForeground: Color {
        switch self {
        case .healer, .archer: return Color(hex: "0A0D12")
        case .mage, .swordsman: return .white
        }
    }
}

// MARK: - Hex Color Initializer

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Biome Surface & Card Modifiers

struct ObsidianSurfaceBackground: View {
    var cornerRadius: CGFloat = 18
    var accentColor: Color? = nil
    var opacity: Double = 0.88
    var biome: RPGBiome = .combatObsidian
    var showMoss: Bool = false
    var isPressed: Bool = false
    var mossShedTrigger: Int = 0

    private var surfaceColors: [Color] {
        switch biome {
        case .tavernMoss:
            return [
                Theme.tavernWood.opacity(opacity),
                Theme.tavernWoodDark.opacity(min(0.96, opacity + 0.06))
            ]
        case .royalKingdom:
            return [
                Theme.royalPlum.opacity(opacity),
                Theme.royalObsidian.opacity(min(0.96, opacity + 0.06))
            ]
        case .combatObsidian:
            return [
                Theme.cardSurface.opacity(opacity),
                Theme.cardBackground.opacity(min(0.96, opacity + 0.06))
            ]
        }
    }

    private var strokeColorLeading: Color {
        switch biome {
        case .tavernMoss:
            return (accentColor ?? Theme.mossBright).opacity(accentColor == nil ? 0.28 : 0.42)
        case .royalKingdom:
            return Theme.kingdomGold.opacity(0.46)
        case .combatObsidian:
            return (accentColor ?? Color.white).opacity(accentColor == nil ? 0.18 : 0.36)
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: surfaceColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let accentColor {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [accentColor.opacity(0.14), Color.clear],
                            center: .topLeading,
                            startRadius: 8,
                            endRadius: 220
                        )
                    )
            } else if biome == .royalKingdom {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [Theme.kingdomGold.opacity(0.10), Color.clear],
                            center: .top,
                            startRadius: 6,
                            endRadius: 200
                        )
                    )
            }

            if showMoss {
                TavernMossDrapeOverlay(
                    cornerRadius: cornerRadius,
                    density: 0.92,
                    isPressed: isPressed,
                    shedTrigger: mossShedTrigger
                )
                .opacity(0.85)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            strokeColorLeading,
                            Color.white.opacity(0.08),
                            (biome == .royalKingdom ? Theme.kingdomBronze : Color.black).opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: biome == .royalKingdom ? 1.25 : 1.0
                )
        )
        .overlay {
            if biome == .royalKingdom {
                RoyalFiligreeOverlay(cornerRadius: cornerRadius)
                    .opacity(0.75)
            }
        }
        .shadow(color: Color.black.opacity(0.45), radius: 12, x: 0, y: 6)
    }
}

struct GlassmorphicCard: ViewModifier {
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 16
    var accentColor: Color? = nil
    var biome: RPGBiome = .combatObsidian
    var showMoss: Bool = false

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: cornerRadius,
                    accentColor: accentColor,
                    opacity: 0.90,
                    biome: biome,
                    showMoss: showMoss
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct Glow: ViewModifier {
    var color: Color
    var radius: CGFloat = 8

    func body(content: Content) -> some View {
        content
            .shadow(color: color.opacity(0.42), radius: radius, x: 0, y: 0)
            .shadow(color: color.opacity(0.20), radius: radius * 0.45, x: 0, y: 0)
    }
}

extension View {
    func glassmorphicCard() -> some View {
        self.modifier(GlassmorphicCard(biome: .tavernMoss))
    }

    func obsidianCard(
        cornerRadius: CGFloat = 18,
        padding: CGFloat = 16,
        accentColor: Color? = nil,
        biome: RPGBiome = .combatObsidian,
        showMoss: Bool = false
    ) -> some View {
        self.modifier(GlassmorphicCard(cornerRadius: cornerRadius, padding: padding, accentColor: accentColor, biome: biome, showMoss: showMoss))
    }

    func tavernCard(cornerRadius: CGFloat = 18, padding: CGFloat = 16, accentColor: Color? = nil, showMoss: Bool = true) -> some View {
        self.modifier(GlassmorphicCard(cornerRadius: cornerRadius, padding: padding, accentColor: accentColor, biome: .tavernMoss, showMoss: showMoss))
    }

    func royalCard(cornerRadius: CGFloat = 18, padding: CGFloat = 16, accentColor: Color? = Theme.kingdomGold) -> some View {
        self.modifier(GlassmorphicCard(cornerRadius: cornerRadius, padding: padding, accentColor: accentColor, biome: .royalKingdom, showMoss: false))
    }

    func glow(color: Color, radius: CGFloat = 8) -> some View {
        self.modifier(Glow(color: color, radius: radius))
    }

    func readableContainer(maxWidth: CGFloat = Theme.readableMaxWidth) -> some View {
        self.frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }

    func inlineNavigationBarTitle() -> some View {
        #if os(iOS)
        return self.navigationBarTitleDisplayMode(.inline)
        #else
        return self
        #endif
    }

    func hideNavigationBar() -> some View {
        #if os(iOS)
        return self.navigationBarHidden(true)
        #else
        return self
        #endif
    }
}

// MARK: - Kinetic Biome Button Styles

/// Clean tactile spring feedback for cards, icon buttons, and interactive rows.
struct TactileButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.965
    var withHaptic: Bool = true
    var shedMossOnPress: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        TactileButtonBody(
            configuration: configuration,
            scale: scale,
            withHaptic: withHaptic,
            shedMossOnPress: shedMossOnPress
        )
    }
}

private struct TactileButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let scale: CGFloat
    let withHaptic: Bool
    let shedMossOnPress: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mossTapTrigger: Int = 0
    @State private var lastBurstTimestamp: TimeInterval = 0

    private func fireMossBurst() {
        guard shedMossOnPress, isEnabled else { return }
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastBurstTimestamp > 0.16 else { return }
        lastBurstTimestamp = now
        mossTapTrigger += 1
    }

    var body: some View {
        let pressed = configuration.isPressed && isEnabled
        configuration.label
            .overlay(alignment: .top) {
                if shedMossOnPress && !reduceMotion {
                    MossShedBurstLayer(trigger: mossTapTrigger, cornerRadius: 16, density: 0.95)
                }
            }
            .contentShape(Rectangle())
            .scaleEffect(!reduceMotion && pressed ? scale : 1.0)
            .brightness(pressed ? 0.04 : 0.0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.92 : 1.0) : 0.55)
            .animation(reduceMotion ? nil : Theme.Motion.press, value: pressed)
            .onChange(of: configuration.isPressed) { _, nowPressed in
                if nowPressed && isEnabled {
                    fireMossBurst()
                    if withHaptic {
                        HapticManager.light()
                    }
                }
            }
    }
}

/// Sculpted RPG primary action CTA supporting Weathered Tavern Moss planks, Royal Kingdom Gold bars, and Obsidian combat slabs.
struct RPGPrimaryButtonStyle: ButtonStyle {
    var colors: [Color] = [Theme.primary, Theme.accent]
    var cornerRadius: CGFloat = 16
    var textColor: Color = .white
    var verticalPadding: CGFloat = 15
    var biome: RPGBiome = .tavernMoss
    var withMoss: Bool? = nil

    func makeBody(configuration: Configuration) -> some View {
        RPGPrimaryButtonBody(
            configuration: configuration,
            colors: colors,
            cornerRadius: cornerRadius,
            textColor: textColor,
            verticalPadding: verticalPadding,
            biome: biome,
            withMoss: withMoss
        )
    }
}

private struct RPGPrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let colors: [Color]
    let cornerRadius: CGFloat
    let textColor: Color
    let verticalPadding: CGFloat
    let biome: RPGBiome
    let withMoss: Bool?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tapTrigger: Int = 0
    @State private var lastTapTimestamp: TimeInterval = 0

    private func fireTapEffect() {
        guard isEnabled else { return }
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastTapTimestamp > 0.16 else { return }
        lastTapTimestamp = now
        tapTrigger += 1
    }

    private var shouldShowMoss: Bool {
        withMoss ?? (biome == .tavernMoss)
    }

    private var resolvedColors: [Color] {
        guard isEnabled else {
            return [Color(hex: "252A34"), Color(hex: "1B1F27")]
        }
        if biome == .royalKingdom {
            return [Theme.kingdomGold, Theme.kingdomBronze]
        }
        return colors
    }

    private var resolvedForeground: Color {
        guard isEnabled else { return Theme.textMuted }
        if biome == .royalKingdom {
            return Color(hex: "140F06")
        }
        return textColor
    }

    var body: some View {
        let pressed = configuration.isPressed && isEnabled

        configuration.label
            .font(.system(.headline, design: .rounded).weight(.heavy))
            .foregroundColor(resolvedForeground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, 18)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: resolvedColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    if biome == .tavernMoss && isEnabled {
                        WeatheredWoodTextureOverlay(cornerRadius: cornerRadius, showRivets: true)
                    } else if biome == .royalKingdom && isEnabled {
                        RoyalFiligreeOverlay(cornerRadius: cornerRadius, goldColor: Theme.kingdomGoldBright)
                    }

                    if isEnabled {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(biome == .royalKingdom ? 0.34 : 0.22),
                                        Color.clear
                                    ],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                    }

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: isEnabled ? [
                                    (biome == .royalKingdom ? Theme.kingdomGoldBright : Color.white).opacity(0.45),
                                    Color.black.opacity(0.35)
                                ] : [
                                    Color.white.opacity(0.08),
                                    Color.black.opacity(0.20)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: biome == .royalKingdom ? 1.4 : 1.15
                        )
                }
                .overlay {
                    if biome == .royalKingdom && isEnabled {
                        RoyalSheenOverlay(cornerRadius: cornerRadius, trigger: tapTrigger)
                    } else if biome == .combatObsidian && isEnabled {
                        ArenaSparkOverlay(cornerRadius: cornerRadius, accentColor: resolvedColors.first ?? Theme.warning, trigger: tapTrigger)
                    }
                }
            )
            .overlay(alignment: .top) {
                if shouldShowMoss && isEnabled {
                    TavernMossDrapeOverlay(
                        cornerRadius: cornerRadius,
                        density: 1.0,
                        isPressed: pressed,
                        shedTrigger: tapTrigger
                    )
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(
                color: isEnabled ? (resolvedColors.first ?? Theme.primary).opacity(pressed ? 0.20 : 0.38) : .clear,
                radius: pressed ? 5 : 12,
                x: 0,
                y: pressed ? 2 : 5
            )
            .scaleEffect(!reduceMotion && pressed ? 0.965 : 1.0)
            .offset(y: !reduceMotion && pressed ? 1.5 : 0)
            .animation(reduceMotion ? nil : Theme.Motion.press, value: pressed)
            .onChange(of: configuration.isPressed) { _, isNowPressed in
                if isNowPressed && isEnabled {
                    fireTapEffect()
                    HapticManager.medium()
                }
            }
    }
}

/// Weathered timber plank button preconfigured for Tavern / Wilderness / Dungeon actions.
struct TavernMossButtonStyle: ButtonStyle {
    var colors: [Color] = [Theme.tavernWoodHighlight, Theme.tavernWood]
    var accent: Color = Theme.mossBright
    var verticalPadding: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        RPGPrimaryButtonBody(
            configuration: configuration,
            colors: colors,
            cornerRadius: 15,
            textColor: Theme.textPrimary,
            verticalPadding: verticalPadding,
            biome: .tavernMoss,
            withMoss: true
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(accent.opacity(0.32), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }
}

/// Gilded brushed brass CTA preconfigured for Royal Kingdom screens (Armory, Rewards, Events).
struct KingdomGoldButtonStyle: ButtonStyle {
    var verticalPadding: CGFloat = 15

    func makeBody(configuration: Configuration) -> some View {
        RPGPrimaryButtonBody(
            configuration: configuration,
            colors: [Theme.kingdomGold, Theme.kingdomBronze],
            cornerRadius: 16,
            textColor: Color(hex: "140F06"),
            verticalPadding: verticalPadding,
            biome: .royalKingdom,
            withMoss: false
        )
    }
}

/// Layered 3D physical keycap button (`dqnamo` Lab / `Chord` style) with recessed well, top specular highlight, and biome particles.
struct TactileCapButtonStyle: ButtonStyle {
    var fill: Color = Color(hex: "EFE3D3")
    var lipColor: Color = Color(hex: "9A8C78")
    var textColor: Color = Color(hex: "0E0F12")
    var cornerRadius: CGFloat = 14
    var biome: RPGBiome = .combatObsidian
    var verticalPadding: CGFloat = 13

    func makeBody(configuration: Configuration) -> some View {
        TactileCapButtonBody(
            configuration: configuration,
            fill: fill,
            lipColor: lipColor,
            textColor: textColor,
            cornerRadius: cornerRadius,
            biome: biome,
            verticalPadding: verticalPadding
        )
    }
}

private struct TactileCapButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color
    let lipColor: Color
    let textColor: Color
    let cornerRadius: CGFloat
    let biome: RPGBiome
    let verticalPadding: CGFloat

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burstTrigger: Int = 0
    @State private var lastBurstAt: TimeInterval = 0

    var body: some View {
        let pressed = configuration.isPressed && isEnabled
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.black))
            .foregroundColor(isEnabled ? textColor : Theme.textMuted)
            .padding(.horizontal, 18)
            .padding(.vertical, verticalPadding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(isEnabled ? lipColor : Color(hex: "1B1F27"))
                        .offset(y: 4)

                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(isEnabled ? fill : Color(hex: "252A34"))
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Color.white.opacity(isEnabled ? 0.34 : 0.08), lineWidth: 1)
                        )
                        .offset(y: (!reduceMotion && pressed) ? 3.5 : 0)
                }
            )
            .overlay(alignment: .top) {
                if !reduceMotion && burstTrigger > 0 {
                    BiomeBurstLayer(biome: biome, trigger: burstTrigger, cornerRadius: cornerRadius, density: 0.75, accentColor: fill)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .offset(y: (!reduceMotion && pressed) ? 0.5 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.20, dampingFraction: 0.84), value: pressed)
            .onChange(of: configuration.isPressed) { _, nowPressed in
                guard nowPressed && isEnabled else { return }
                let now = Date().timeIntervalSinceReferenceDate
                if now - lastBurstAt > 0.16 {
                    lastBurstAt = now
                    burstTrigger += 1
                }
                HapticManager.light()
            }
    }
}

/// Weathered stone/iron outline CTA for secondary actions, modal cancels, and auxiliary navigation.
struct RPGSecondaryButtonStyle: ButtonStyle {
    var accentColor: Color = Theme.textSecondary
    var cornerRadius: CGFloat = 14
    var verticalPadding: CGFloat = 13
    var biome: RPGBiome = .tavernMoss
    var withMoss: Bool? = nil

    func makeBody(configuration: Configuration) -> some View {
        RPGSecondaryButtonBody(
            configuration: configuration,
            accentColor: accentColor,
            cornerRadius: cornerRadius,
            verticalPadding: verticalPadding,
            biome: biome,
            withMoss: withMoss
        )
    }
}

private struct RPGSecondaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let accentColor: Color
    let cornerRadius: CGFloat
    let verticalPadding: CGFloat
    let biome: RPGBiome
    let withMoss: Bool?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tapTrigger: Int = 0
    @State private var lastTapTimestamp: TimeInterval = 0

    private func fireTapEffect() {
        guard isEnabled else { return }
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastTapTimestamp > 0.16 else { return }
        lastTapTimestamp = now
        tapTrigger += 1
    }

    var body: some View {
        let pressed = configuration.isPressed && isEnabled
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .foregroundColor(isEnabled ? Theme.textPrimary : Theme.textMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, 16)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: cornerRadius,
                    accentColor: accentColor,
                    opacity: pressed ? 0.96 : 0.82,
                    biome: biome,
                    showMoss: withMoss ?? (biome == .tavernMoss),
                    isPressed: pressed,
                    mossShedTrigger: tapTrigger
                )
            )
            .overlay {
                if biome == .royalKingdom && isEnabled {
                    RoyalSheenOverlay(cornerRadius: cornerRadius, trigger: tapTrigger)
                } else if biome == .combatObsidian && isEnabled {
                    ArenaSparkOverlay(cornerRadius: cornerRadius, accentColor: accentColor, trigger: tapTrigger)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .opacity(isEnabled ? 1.0 : 0.6)
            .scaleEffect(!reduceMotion && pressed ? 0.97 : 1.0)
            .animation(reduceMotion ? nil : Theme.Motion.press, value: pressed)
            .onChange(of: configuration.isPressed) { _, isNowPressed in
                if isNowPressed && isEnabled {
                    tapTrigger += 1
                    HapticManager.light()
                }
            }
    }
}

// MARK: - Reusable Kinetic UI Controls

struct RPGCloseButton: View {
    let action: () -> Void
    /// Visual circle size (`>= 38 pt`); hit area is always guaranteed at least `44×44 pt`.
    var size: CGFloat = 40
    var biome: RPGBiome = .tavernMoss

    var body: some View {
        Button(action: {
            HapticManager.light()
            action()
        }) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Theme.textPrimary)
                .frame(width: max(36, size), height: max(36, size))
                .background(
                    Circle()
                        .fill(biome == .tavernMoss ? Theme.tavernWoodDark.opacity(0.94) : Theme.cardSurface.opacity(0.94))
                        .overlay(
                            Circle().stroke(
                                biome == .royalKingdom ? Theme.kingdomGold.opacity(0.45) : Color.white.opacity(0.22),
                                lineWidth: 1.1
                            )
                        )
                )
                .shadow(color: .black.opacity(0.38), radius: 6, x: 0, y: 3)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel("Close")
    }
}

struct RPGAnimatedProgressBar: View {
    let progress: Double
    var colors: [Color] = [Theme.primary, Theme.accent]
    var height: CGFloat = 8
    var backgroundColor: Color = Color.white.opacity(0.10)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clampedProgress: Double {
        max(0, min(1, progress))
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(backgroundColor)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: colors,
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .scaleEffect(x: clampedProgress > 0 ? max(0.02, clampedProgress) : 0.0, y: 1.0, anchor: .leading)
                .overlay(
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), Color.clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .scaleEffect(x: clampedProgress > 0 ? max(0.02, clampedProgress) : 0.0, y: 1.0, anchor: .leading)
                )
                .shadow(color: (colors.last ?? Theme.primary).opacity(0.40), radius: 4, x: 0, y: 0)
        }
        .frame(height: height)
        .clipShape(Capsule())
        .animation(reduceMotion ? nil : Theme.Motion.card, value: clampedProgress)
    }
}

// MARK: - Segmented Picker with Sliding Pill

struct PillSegmentPicker: View {
    @Binding var selection: Int
    let items: [String]
    let accentColor: Color
    var selectedTextColor: Color = Color(hex: "0B0F17")
    @Namespace private var pillNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<items.count, id: \.self) { idx in
                let isSelected = selection == idx
                Button(action: {
                    HapticManager.selection()
                    if reduceMotion {
                        selection = idx
                    } else {
                        withAnimation(Theme.Motion.card) {
                            selection = idx
                        }
                    }
                }) {
                    Text(LocalizedStringKey(items[idx]))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundColor(isSelected ? contrastText(for: accentColor) : Theme.textSecondary)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(
                            ZStack {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [accentColor, accentColor.opacity(0.84)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(Color.white.opacity(0.35), lineWidth: 1)
                                        )
                                        .matchedGeometryEffect(id: "ActiveSegmentPill", in: pillNamespace)
                                        .glow(color: accentColor.opacity(0.40), radius: 6)
                                }
                            }
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            ObsidianSurfaceBackground(cornerRadius: 14, opacity: 0.92, biome: .royalKingdom)
        )
    }

    private func contrastText(for bg: Color) -> Color {
        #if canImport(UIKit)
        let uiColor = UIColor(bg)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            let luminance = 0.299 * r + 0.587 * g + 0.114 * b
            return luminance > 0.55 ? Color(hex: "0A0D12") : .white
        }
        #endif
        return selectedTextColor
    }
}

// MARK: - Touch-Reactive 3D Tilt Effect (Opt-in & Reduce-Motion Safe)

public struct TiltCardModifier: ViewModifier {
    public var maxTiltAngle: Double = 15
    @State private var dragOffset: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(maxTiltAngle: Double = 15) {
        self.maxTiltAngle = maxTiltAngle
    }

    public func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content
                .rotation3DEffect(
                    .degrees(Double(dragOffset.width / 15)),
                    axis: (x: 0.0, y: 1.0, z: 0.0)
                )
                .rotation3DEffect(
                    .degrees(Double(-dragOffset.height / 15)),
                    axis: (x: 1.0, y: 0.0, z: 0.0)
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14)
                        .onChanged { value in
                            // Let vertical ScrollView gestures win when dragging predominantly vertically
                            guard abs(value.translation.width) >= abs(value.translation.height) * 0.55 else {
                                return
                            }
                            withAnimation(.interactiveSpring()) {
                                let w = max(-maxTiltAngle * 15, min(maxTiltAngle * 15, value.translation.width))
                                let h = max(-maxTiltAngle * 15, min(maxTiltAngle * 15, value.translation.height))
                                dragOffset = CGSize(width: w, height: h)
                            }
                        }
                        .onEnded { _ in
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
                                dragOffset = .zero
                            }
                        }
                )
        }
    }
}

extension View {
    public func tilt(maxAngle: Double = 15) -> some View {
        self.modifier(TiltCardModifier(maxTiltAngle: maxAngle))
    }
}

// MARK: - Curved Fantasy Corner Bracket Modifier

struct DndBorderModifier: ViewModifier {
    let color: Color
    let length: CGFloat
    let lineWidth: CGFloat
    var cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { geo in
                    let r = min(cornerRadius, min(geo.size.width, geo.size.height) * 0.25)
                    let inset: CGFloat = 2.0
                    let arcR = max(4, r - inset)
                    Path { path in
                        // Top-Left curved bracket
                        path.move(to: CGPoint(x: inset, y: inset + arcR + length * 0.65))
                        path.addLine(to: CGPoint(x: inset, y: inset + arcR))
                        path.addQuadCurve(
                            to: CGPoint(x: inset + arcR, y: inset),
                            control: CGPoint(x: inset, y: inset)
                        )
                        path.addLine(to: CGPoint(x: inset + arcR + length * 0.65, y: inset))

                        // Top-Right curved bracket
                        path.move(to: CGPoint(x: geo.size.width - inset - arcR - length * 0.65, y: inset))
                        path.addLine(to: CGPoint(x: geo.size.width - inset - arcR, y: inset))
                        path.addQuadCurve(
                            to: CGPoint(x: geo.size.width - inset, y: inset + arcR),
                            control: CGPoint(x: geo.size.width - inset, y: inset)
                        )
                        path.addLine(to: CGPoint(x: geo.size.width - inset, y: inset + arcR + length * 0.65))

                        // Bottom-Right curved bracket
                        path.move(to: CGPoint(x: geo.size.width - inset, y: geo.size.height - inset - arcR - length * 0.65))
                        path.addLine(to: CGPoint(x: geo.size.width - inset, y: geo.size.height - inset - arcR))
                        path.addQuadCurve(
                            to: CGPoint(x: geo.size.width - inset - arcR, y: geo.size.height - inset),
                            control: CGPoint(x: geo.size.width - inset, y: geo.size.height - inset)
                        )
                        path.addLine(to: CGPoint(x: geo.size.width - inset - arcR - length * 0.65, y: geo.size.height - inset))

                        // Bottom-Left curved bracket
                        path.move(to: CGPoint(x: inset + arcR + length * 0.65, y: geo.size.height - inset))
                        path.addLine(to: CGPoint(x: inset + arcR, y: geo.size.height - inset))
                        path.addQuadCurve(
                            to: CGPoint(x: inset, y: geo.size.height - inset - arcR),
                            control: CGPoint(x: inset, y: geo.size.height - inset)
                        )
                        path.addLine(to: CGPoint(x: inset, y: geo.size.height - inset - arcR - length * 0.65))
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            )
    }
}

extension View {
    func dndBorder(color: Color = Theme.kingdomGold, length: CGFloat = 14, lineWidth: CGFloat = 1.5, cornerRadius: CGFloat = 18) -> some View {
        self.modifier(DndBorderModifier(color: color, length: length, lineWidth: lineWidth, cornerRadius: cornerRadius))
    }
}
