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

struct RPGShareReceiptGraphic: View {
    let payload: RPGShareCardPayload

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "0C0A12"), Color(hex: "17120D"), Color(hex: "090B10")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 20) {
                HStack {
                    Image(systemName: "shield.lefthalf.filled")
                        .foregroundStyle(Theme.kingdomGold)
                    Text("FITRPG CHRONICLE")
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .tracking(2.2)
                    Spacer()
                    if payload.streakDays > 0 {
                        Label("\(payload.streakDays)d", systemImage: "flame.fill")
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
                    Text(LocalizedStringKey(payload.metricLabel))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                        .textCase(.uppercase)
                        .tracking(2)
                    Text(LocalizedStringKey(payload.funComparison))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.kingdomGoldBright)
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
                    statChip(icon: "star.fill", text: "+\(payload.xpGained) XP", color: Theme.success)
                    statChip(icon: Theme.goldCoinIcon, text: "+\(payload.goldGained) G", color: Theme.kingdomGoldBright)
                }

                Divider().background(Theme.kingdomGold.opacity(0.3))

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(payload.heroName)
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("LV \(payload.level) · \(payload.heroClass.rawValue.uppercased())")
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
            .overlay(RoyalFiligreeOverlay(cornerRadius: 24))
        }
        .frame(width: 340, height: 480)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func statChip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 13, weight: .black, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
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
    @State private var cardEntranceScale: CGFloat = 0.90
    @State private var cardEntranceTilt: Double = 8.0
    @State private var cardEntranceOpacity: Double = 0.0

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .clanHall, isAnimated: false)

            VStack(spacing: 20) {
                HStack {
                    Text("SHARE CHRONICLE")
                        .font(.system(size: 14, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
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
                                preview: SharePreview(payload.headline, image: shareImage)
                            ) {
                                Label("SHARE STORY / CARD", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(KingdomGoldButtonStyle())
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
        renderedImage = renderer.uiImage
    }
}
