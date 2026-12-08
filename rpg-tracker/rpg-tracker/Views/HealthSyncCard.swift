import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct HealthRewardsView: View {
    let result: HealthSyncResult
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern, isAnimated: false)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    HStack {
                        Spacer()
                        RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)
                    }
                    .padding(.top, 12)

                    Text("HEALTH SYNC COMPLETE")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .multilineTextAlignment(.center)

                    if result.steps == 0 && result.activeCalories == 0 && result.workoutMinutes == 0 {
                        VStack(spacing: 14) {
                            Image(systemName: "moon.zzz.fill")
                                .font(.system(size: 56))
                                .foregroundStyle(Theme.textMuted)

                            Text("No new activities found since last sync. Time to get moving!")
                                .font(.system(.headline, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)

                            Text("Seeing 0? Verify Read permissions in Apple Health → Sharing → Apps → FitRPG.")
                                .font(.system(.caption, design: .rounded))
                                .foregroundStyle(Theme.textMuted)
                                .multilineTextAlignment(.center)

                            #if canImport(UIKit)
                            Button("Open Health Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            }
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            #endif
                        }
                        .tavernCard(cornerRadius: 20, padding: 24, accentColor: Theme.mossBright)
                    } else {
                        HStack(spacing: 12) {
                            statBox(title: "STEPS", value: "\(result.steps)", icon: "figure.walk", color: Theme.cyan)
                            statBox(title: "CALORIES", value: "\(result.activeCalories)", icon: "flame.fill", color: Theme.danger)
                            statBox(title: "MINUTES", value: "\(result.workoutMinutes)", icon: "timer", color: Theme.success)
                        }

                        VStack(spacing: 12) {
                            Text("REWARDS GAINED")
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGold)

                            if result.xpGained == 0 && result.goldGained == 0 && result.energyGained == 0 {
                                Text("Daily Health Sync cap reached (200 XP / 80g) — daily quests updated!")
                                    .font(.system(.caption, design: .rounded).weight(.semibold))
                                    .foregroundStyle(Theme.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 8)
                            } else {
                                HStack(spacing: 12) {
                                    RewardBadge(icon: "star.fill", value: "+\(result.xpGained) XP", color: Theme.warning)
                                    if result.energyGained > 0 {
                                        RewardBadge(icon: "bolt.fill", value: "+\(result.energyGained) ENERGY", color: Theme.primary)
                                    }
                                    RewardBadge(icon: Theme.goldCoinIcon, value: "+\(result.goldGained) G", color: Theme.kingdomGoldBright)
                                }
                            }
                        }
                        .royalCard(cornerRadius: 20, padding: 18, accentColor: Theme.kingdomGold)
                    }

                    Button(action: { dismiss() }) {
                        Text("CLAIM & CONTINUE")
                    }
                    .buttonStyle(KingdomGoldButtonStyle())
                    .padding(.bottom, 28)
                }
                .padding(.horizontal, 20)
                .readableContainer()
            }
        }
    }

    private func statBox(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
            Text(LocalizedStringKey(title))
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .tavernCard(cornerRadius: 14, padding: 8, accentColor: color, showMoss: false)
    }
}

struct RewardBadge: View {
    let icon: String
    let value: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 12, weight: .black, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(color.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(color.opacity(0.38), lineWidth: 1)
        )
    }
}
