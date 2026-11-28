import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Haptic Feedback Helper

enum HapticManager {
    static func light() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func medium() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    static func heavy() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        #endif
    }

    static func selection() {
        #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    static func success() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    static func warning() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }

    static func error() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        #endif
    }
}

// MARK: - Design Tokens

struct Theme {
    // Deep Obsidian Surfaces
    static let background = Color(hex: "080B11")
    static let cardBackground = Color(hex: "111622")
    static let cardSurface = Color(hex: "151C2B")
    static let secondaryCard = Color(hex: "1D2638")

    // Core Brand / Class Colors
    static let primary = Color(hex: "3B82F6")
    static let accent = Color(hex: "6366F1")
    static let gold = Color(hex: "F59E0B")
    static let goldBright = Color(hex: "FCD34D")
    static let cyan = Color(hex: "22D3EE")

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

    // Neutral Text Colors
    static let textPrimary = Color(hex: "F8FAFC")
    static let textSecondary = Color(hex: "A8B3C5")
    static let textMuted = Color(hex: "64748B")

    // Border / Outline
    static let border = Color.white.opacity(0.11)
    static let borderHighlight = Color.white.opacity(0.22)
}

// MARK: - Class Visual Identity Helpers

extension CharacterClass {
    var iconName: String {
        switch self {
        case .archer: return "scope"
        case .mage: return "wand.and.stars"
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

    var defaultAvatarName: String {
        switch self {
        case .archer: return "avatar_archer"
        case .mage: return "avatar_mage"
        case .swordsman: return "avatar_knight"
        case .healer: return "avatar_healer"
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

// MARK: - Dark Obsidian Surface & Card Modifiers

struct ObsidianSurfaceBackground: View {
    var cornerRadius: CGFloat = 18
    var accentColor: Color? = nil
    var opacity: Double = 0.86

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Theme.cardSurface.opacity(opacity),
                            Theme.cardBackground.opacity(min(0.95, opacity + 0.06))
                        ],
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
                            startRadius: 10,
                            endRadius: 220
                        )
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            (accentColor ?? Color.white).opacity(accentColor == nil ? 0.18 : 0.36),
                            Color.white.opacity(0.06),
                            (accentColor ?? Color.black).opacity(accentColor == nil ? 0.12 : 0.14)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 8)
    }
}

struct GlassmorphicCard: ViewModifier {
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 16
    var accentColor: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: cornerRadius,
                    accentColor: accentColor,
                    opacity: 0.86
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
            .shadow(color: color.opacity(0.45), radius: radius, x: 0, y: 0)
            .shadow(color: color.opacity(0.24), radius: radius * 0.45, x: 0, y: 0)
    }
}

extension View {
    func glassmorphicCard() -> some View {
        self.modifier(GlassmorphicCard())
    }

    func obsidianCard(cornerRadius: CGFloat = 18, padding: CGFloat = 16, accentColor: Color? = nil) -> some View {
        self.modifier(GlassmorphicCard(cornerRadius: cornerRadius, padding: padding, accentColor: accentColor))
    }

    func glow(color: Color, radius: CGFloat = 8) -> some View {
        self.modifier(Glow(color: color, radius: radius))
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

// MARK: - Kinetic Button Styles

/// Clean tactile spring feedback for cards, icon buttons, and interactive rows (no white square overlay artifact).
struct TactileButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.965
    var withHaptic: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .brightness(configuration.isPressed ? 0.045 : 0.0)
            .opacity(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.68), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && withHaptic {
                    HapticManager.light()
                }
            }
    }
}

/// Sculpted RPG primary action CTA with bevel edge, inner specular rim, glow, and physical press depth.
struct RPGPrimaryButtonStyle: ButtonStyle {
    var colors: [Color] = [Theme.primary, Theme.accent]
    var cornerRadius: CGFloat = 16
    var textColor: Color = .white
    var verticalPadding: CGFloat = 15

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded).weight(.heavy))
            .foregroundColor(textColor)
            .frame(maxWidth: .infinity)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, 18)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: colors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    // Top specular gleam
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), Color.clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )

                    // Bevel rim
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.45), Color.white.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.1
                        )
                }
            )
            .shadow(color: (colors.first ?? Theme.primary).opacity(configuration.isPressed ? 0.25 : 0.45), radius: configuration.isPressed ? 6 : 14, x: 0, y: configuration.isPressed ? 2 : 6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .offset(y: configuration.isPressed ? 1.5 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.66), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed {
                    HapticManager.medium()
                }
            }
    }
}

/// Obsidian frosted outline CTA for secondary actions, modal cancels, and auxiliary navigation.
struct RPGSecondaryButtonStyle: ButtonStyle {
    var accentColor: Color = Theme.textSecondary
    var cornerRadius: CGFloat = 14
    var verticalPadding: CGFloat = 13

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.bold))
            .foregroundColor(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, 16)
            .background(
                ObsidianSurfaceBackground(
                    cornerRadius: cornerRadius,
                    accentColor: accentColor,
                    opacity: configuration.isPressed ? 0.95 : 0.78
                )
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.70), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed {
                    HapticManager.light()
                }
            }
    }
}

// MARK: - Reusable Kinetic UI Controls

struct RPGCloseButton: View {
    let action: () -> Void
    var size: CGFloat = 34

    var body: some View {
        Button(action: {
            HapticManager.light()
            action()
        }) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Theme.textPrimary)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(Theme.cardSurface.opacity(0.92))
                        .overlay(
                            Circle().stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )
                )
                .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(TactileButtonStyle())
    }
}

struct RPGAnimatedProgressBar: View {
    let progress: Double
    var colors: [Color] = [Theme.primary, Theme.accent]
    var height: CGFloat = 8
    var backgroundColor: Color = Color.white.opacity(0.08)

    private var clampedProgress: Double {
        max(0, min(1, progress))
    }

    var body: some View {
        GeometryReader { geo in
            let fillWidth = max(clampedProgress > 0 ? height : 0, geo.size.width * clampedProgress)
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
                    .frame(width: fillWidth)
                    .overlay(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.32), Color.clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: fillWidth)
                    )
                    .shadow(color: (colors.last ?? Theme.primary).opacity(0.45), radius: 5, x: 0, y: 0)
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.45, dampingFraction: 0.78), value: clampedProgress)
    }
}

// MARK: - Segmented Picker with Sliding Glow Pill

struct PillSegmentPicker: View {
    @Binding var selection: Int
    let items: [String]
    let accentColor: Color
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<items.count, id: \.self) { idx in
                let isSelected = selection == idx
                Button(action: {
                    HapticManager.selection()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.74)) {
                        selection = idx
                    }
                }) {
                    Text(items[idx])
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundColor(isSelected ? Color.black : Theme.textSecondary)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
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
                                        .glow(color: accentColor.opacity(0.45), radius: 7)
                                }
                            }
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            ObsidianSurfaceBackground(cornerRadius: 14, opacity: 0.90)
        )
    }
}

// MARK: - Touch-Reactive 3D Tilt Effect

public struct TiltCardModifier: ViewModifier {
    public var maxTiltAngle: Double = 15
    @State private var dragOffset: CGSize = .zero

    public init(maxTiltAngle: Double = 15) {
        self.maxTiltAngle = maxTiltAngle
    }

    public func body(content: Content) -> some View {
        content
            .rotation3DEffect(
                .degrees(Double(dragOffset.width / 15)),
                axis: (x: 0.0, y: 1.0, z: 0.0)
            )
            .rotation3DEffect(
                .degrees(Double(-dragOffset.height / 15)),
                axis: (x: 1.0, y: 0.0, z: 0.0)
            )
            .gesture(
                DragGesture()
                    .onChanged { value in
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

extension View {
    public func tilt(maxAngle: Double = 15) -> some View {
        self.modifier(TiltCardModifier(maxTiltAngle: maxAngle))
    }
}

// MARK: - D&D Corner Border Frame Modifier

struct DndBorderModifier: ViewModifier {
    let color: Color
    let length: CGFloat
    let lineWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { geo in
                    Path { path in
                        // Top-Left corner
                        path.move(to: CGPoint(x: 0, y: length))
                        path.addLine(to: CGPoint(x: 0, y: 0))
                        path.addLine(to: CGPoint(x: length, y: 0))

                        // Top-Right corner
                        path.move(to: CGPoint(x: geo.size.width - length, y: 0))
                        path.addLine(to: CGPoint(x: geo.size.width, y: 0))
                        path.addLine(to: CGPoint(x: geo.size.width, y: length))

                        // Bottom-Right corner
                        path.move(to: CGPoint(x: geo.size.width, y: geo.size.height - length))
                        path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                        path.addLine(to: CGPoint(x: geo.size.width - length, y: geo.size.height))

                        // Bottom-Left corner
                        path.move(to: CGPoint(x: length, y: geo.size.height))
                        path.addLine(to: CGPoint(x: 0, y: geo.size.height))
                        path.addLine(to: CGPoint(x: 0, y: geo.size.height - length))
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .square, lineJoin: .miter))
                }
                .allowsHitTesting(false)
            )
    }
}

extension View {
    func dndBorder(color: Color = Color(hex: "F59E0B"), length: CGFloat = 14, lineWidth: CGFloat = 1.5) -> some View {
        self.modifier(DndBorderModifier(color: color, length: length, lineWidth: lineWidth))
    }
}
