import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Shareable 9:16 Tavern/Kingdom Achievement & Workout Receipt rendered via `ImageRenderer`.
struct RPGShareCardPayload: Identifiable {
    let id = UUID()
    let headline: String
    let subtitle: String
    let heroName: String
    let heroClass: CharacterClass
    let level: Int
    let metricValue: String
    let metricLabel: String
    let funComparison: String
    let xpGained: Int
    let goldGained: Int
    let streakDays: Int
}

/// Torn receipt lower-edge silhouette (`dqnamo` Lab Receipt Printer pattern).
private struct SerratedTicketShape: Shape {
    var cornerRadius: CGFloat = 24
    var toothWidth: CGFloat = 14
    var toothHeight: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.2)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - toothHeight))

        let count = max(6, Int((rect.width / max(8, toothWidth)).rounded()))
        let step = rect.width / CGFloat(count)
        for idx in stride(from: count - 1, through: 0, by: -1) {
            let xLeft = CGFloat(idx) * step
            let xMid = xLeft + step * 0.5
            path.addLine(to: CGPoint(x: xMid, y: rect.maxY))
            path.addLine(to: CGPoint(x: xLeft, y: rect.maxY - toothHeight))
        }
        path.closeSubpath()
        return path
    }
}

struct RPGShareReceiptGraphic: View {
    let payload: RPGShareCardPayload

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "0C0A12"), Color(hex: "17120D"), Color(hex: "090B10")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Subtle iridescent diagonal hairline wash
            LinearGradient(
                colors: [
                    payload.heroClass.themeColor.opacity(0.10),
                    Theme.kingdomGoldBright.opacity(0.06),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 18) {
                HStack {
                    Image(systemName: "shield.lefthalf.filled")
                        .foregroundStyle(Theme.kingdomGold)
                    Text("FITRPG CHRONICLE")
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .tracking(2.2)
                    Spacer()
                    if payload.streakDays > 0 {
                        Label(
                            AppLanguageManager.shared.localizedFormat("%lldd", Int64(payload.streakDays)),
                            systemImage: "flame.fill"
                        )
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.warning)
                    }
                }

                VStack(spacing: 8) {
                    Text(LocalizedStringKey(payload.headline))
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .textCase(.uppercase)
                        .multilineTextAlignment(.center)
                    Text(LocalizedStringKey(payload.subtitle))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }

                VStack(spacing: 6) {
                    Text(payload.metricValue)
                        .font(.system(size: 56, weight: .black, design: .rounded))
                        .foregroundStyle(payload.heroClass.themeColor)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .padding(.horizontal, 12)
                    Text(LocalizedStringKey(payload.metricLabel))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                        .textCase(.uppercase)
                        .tracking(2)
                    Text(LocalizedStringKey(payload.funComparison))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.kingdomGold.opacity(0.16))
                        .clipShape(Capsule())
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.black.opacity(0.35))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Theme.kingdomGold.opacity(0.4), lineWidth: 1.2)
                        )
                )

                HStack(spacing: 12) {
                    statChip(
                        icon: "star.fill",
                        text: AppLanguageManager.shared.localizedFormat("+%lld XP", Int64(payload.xpGained)),
                        color: Theme.success
                    )
                    statChip(
                        icon: Theme.goldCoinIcon,
                        text: AppLanguageManager.shared.localizedFormat("+%lld G", Int64(payload.goldGained)),
                        color: Theme.kingdomGoldBright
                    )
                }

                // Perforated monospace receipt separator
                Text("- - - - - - - - - - - - - - - - - - - -")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.kingdomGold.opacity(0.38))
                    .lineLimit(1)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(payload.heroName)
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(AppLanguageManager.shared.localizedFormat("LV %lld", Int64(payload.level))) · \(AppLanguageManager.shared.localized(payload.heroClass.rawValue.uppercased()))")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(payload.heroClass.themeColor)
                    }
                    Spacer()
                    Image(systemName: payload.heroClass.iconName)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(payload.heroClass.themeColor)
                }
            }
            .padding(24)
            .padding(.bottom, 8)
            .overlay(RoyalFiligreeOverlay(cornerRadius: 24))
        }
        .frame(width: 340, height: 486)
        .clipShape(SerratedTicketShape(cornerRadius: 24))
    }

    private func statChip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 13, weight: .black, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .background(color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct RPGShareReceiptSheet: View {
    let payload: RPGShareCardPayload
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @State private var renderedImage: UIImage? = nil
    @State private var renderFailed = false
    @State private var cardEntranceScale: CGFloat = 0.90
    @State private var cardEntranceTilt: Double = 8.0
    @State private var cardEntranceOpacity: Double = 0.0

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .clanHall, isAnimated: false)

            VStack(spacing: 20) {
                HStack {
                    ASCIIScrambleText(
                        text: AppLanguageManager.shared.localized("SHARE CHRONICLE"),
                        triggerKey: payload.id.uuidString,
                        font: .system(size: 14, weight: .black, design: .monospaced),
                        color: Theme.kingdomGoldBright
                    )
                    Spacer()
                    RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        RPGShareReceiptGraphic(payload: payload)
                            .overlay {
                                RoyalSheenOverlay(cornerRadius: 24, ambientPeriodSeconds: 3.6)
                            }
                            .shadow(color: Theme.kingdomGold.opacity(0.25), radius: 18, y: 8)
                            .tilt(maxAngle: 9)
                            .scaleEffect(reduceMotion ? 1.0 : cardEntranceScale)
                            .rotation3DEffect(.degrees(reduceMotion ? 0 : cardEntranceTilt), axis: (x: 1, y: 0, z: 0))
                            .opacity(reduceMotion ? 1.0 : cardEntranceOpacity)

                        if let img = renderedImage {
                            let shareImage = Image(uiImage: img)
                            ShareLink(
                                item: shareImage,
                                preview: SharePreview(AppLanguageManager.shared.localized(payload.headline), image: shareImage)
                            ) {
                                Label("SHARE STORY / CARD", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(KingdomGoldButtonStyle())
                            .padding(.horizontal, 24)
                        } else if renderFailed {
                            VStack(spacing: 10) {
                                Text("Could not render share card. Please try again.")
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(Theme.textSecondary)
                                    .multilineTextAlignment(.center)
                                Button("RETRY") {
                                    HapticManager.selection()
                                    renderShareImage()
                                }
                                .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 11))
                                .frame(maxWidth: 200)
                            }
                            .padding(.horizontal, 24)
                        }
                    }
                    .padding(.bottom, 30)
                }
            }
            .readableContainer()
        }
        .onAppear {
            renderShareImage()
            guard !reduceMotion else { return }
            withAnimation(Theme.Motion.celebration) {
                cardEntranceScale = 1.0
                cardEntranceTilt = 0.0
                cardEntranceOpacity = 1.0
            }
        }
    }

    @MainActor
    private func renderShareImage() {
        let renderer = ImageRenderer(
            content: RPGShareReceiptGraphic(payload: payload)
                .environment(\.locale, locale)
        )
        renderer.scale = 3.0
        if let img = renderer.uiImage {
            renderedImage = img
            renderFailed = false
        } else {
            renderedImage = nil
            renderFailed = true
        }
    }
}
