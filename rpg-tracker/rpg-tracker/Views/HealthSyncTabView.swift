import SwiftUI
import HealthKit
#if canImport(UIKit)
import UIKit
#endif

struct HealthSyncTabView: View {
    @ObservedObject private var healthService = HealthKitService.shared
    @ObservedObject private var firebaseService = FirebaseService.shared
    @Environment(\.openURL) private var openURL

    @State private var showRewards: Bool = false
    @State private var recentResult: HealthSyncResult? = nil
    @State private var showPermissionHelp: Bool = false
    @State private var isRequestingSync: Bool = false

    private var lastSyncText: String {
        guard let date = firebaseService.currentCharacter?.lastHealthSyncDate else {
            return AppLanguageManager.shared.localized("Never synced")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = AppLanguageManager.shared.currentLocale
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private var statusBadgeColor: Color {
        switch healthService.connectionState {
        case .connected: return Theme.success
        case .linkedPendingData: return healthService.lastSyncReturnedZero ? Theme.warning : Theme.mossBright
        case .notConnected, .unavailable: return Theme.danger
        }
    }

    private var statusBadgeTitle: String {
        switch healthService.connectionState {
        case .connected: return "CONNECTED"
        case .linkedPendingData: return healthService.lastSyncReturnedZero ? "CHECK HEALTH IF 0" : "LINKED"
        case .notConnected: return "NOT CONNECTED"
        case .unavailable: return "UNAVAILABLE"
        }
    }

    private var headerTitle: String {
        if healthService.isSyncing { return "Syncing..." }
        switch healthService.connectionState {
        case .connected: return "Health Connected"
        case .linkedPendingData: return "Health Linked"
        case .notConnected: return "Connect Apple Health"
        case .unavailable: return "Apple Health Unavailable"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("APPLE HEALTH SYNC")
                    .font(.system(.caption, design: .monospaced))
                    .fontWeight(.bold)
                    .foregroundStyle(Theme.textSecondary)
                    .tracking(1.2)

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusBadgeColor)
                        .frame(width: 7, height: 7)

                    Text(LocalizedStringKey(statusBadgeTitle))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(statusBadgeColor)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(statusBadgeColor.opacity(0.14))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(statusBadgeColor.opacity(0.35), lineWidth: 1)
                )
            }

            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Theme.danger.opacity(0.16))
                            .frame(width: 48, height: 48)

                        Image(systemName: "heart.text.square.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.danger)
                            .symbolEffect(.pulse, options: .repeating, isActive: healthService.isSyncing)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(LocalizedStringKey(headerTitle))
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.textPrimary)

                        if healthService.isAuthorized {
                            Text("Last sync: \(lastSyncText)")
                                .font(.system(.caption, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                        } else {
                            Text("Earn XP & Gold from your daily steps, calories & workouts")
                                .font(.system(.caption, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    Spacer()

                    Button(action: performSync) {
                        ZStack {
                            Circle()
                                .fill(healthService.isAuthorized ? Theme.danger : Theme.primary)
                                .frame(width: 44, height: 44)
                            if healthService.isSyncing || isRequestingSync {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: healthService.isAuthorized ? "arrow.triangle.2.circlepath" : "link")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(TactileButtonStyle())
                    .disabled(healthService.isSyncing || isRequestingSync || !healthService.isAvailable)
                    .accessibilityLabel("Sync Apple Health")
                }
                .padding(16)

                Divider()
                    .background(Theme.border)
                    .padding(.horizontal, 16)

                // Server-backed reward rules: Steps, Calories, Minutes (daily activity caps apply)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    RewardFormulaChip(icon: "figure.walk", label: "10 steps = 1 XP", color: Theme.cyan)
                    RewardFormulaChip(icon: "flame.fill", label: "1 kcal = 5 XP", color: Theme.danger)
                    RewardFormulaChip(icon: "timer", label: "1 min = 10 XP + 1g", color: Theme.success)
                    RewardFormulaChip(icon: "checkmark.seal.fill", label: "Up to 200 XP · 80g/day", color: Theme.kingdomGold)
                }
                .padding(14)

                if healthService.lastSyncReturnedZero && healthService.lastErrorMessage == nil {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Theme.warning)
                        Text("Seeing 0? Enable Steps, Calories & Workouts in Apple Health → Sharing → Apps → FitRPG.")
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        #if canImport(UIKit)
                        Button("Open Health Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        #endif
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }

                if let err = healthService.lastErrorMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Theme.warning)
                        Text(LocalizedStringKey(err))
                            .font(.system(.caption, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                        Spacer()
                        #if canImport(UIKit)
                        Button("Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        #endif
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }
            .tavernCard(cornerRadius: 16, padding: 0, accentColor: Theme.danger, showMoss: true)
        }
        .sheet(isPresented: $showRewards) {
            if let res = recentResult {
                HealthRewardsView(result: res)
            }
        }
        .alert("Health Access Required", isPresented: $showPermissionHelp) {
            #if canImport(UIKit)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            #endif
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enable Steps, Active Energy, and Workouts in Apple Health Settings to earn rewards.")
        }
    }

    private func performSync() {
        guard !isRequestingSync && !healthService.isSyncing else { return }
        isRequestingSync = true
        Task {
            defer { isRequestingSync = false }
            do {
                if !healthService.isAuthorized {
                    try await healthService.requestAuthorization()
                }
                guard healthService.isAuthorized,
                      let char = firebaseService.currentCharacter else { return }

                let res = try await healthService.syncHealthData(since: char.lastHealthSyncDate)
                let confirmed = await firebaseService.handleHealthSync(result: res)
                if confirmed.didFailServerSync {
                    healthService.lastErrorMessage = firebaseService.lastActionError
                        ?? AppLanguageManager.shared.localized("Couldn't save Health rewards. Check your connection and retry.")
                    HapticManager.warning()
                    FitRPGAudioEngine.shared.play(.uiErrorSoft)
                } else {
                    recentResult = confirmed
                    showRewards = true
                    HapticManager.success()
                    FitRPGAudioEngine.shared.play(.uiQuestClaim)
                }
            } catch {
                let nsError = error as NSError
                if nsError.domain == "HealthKit" && nsError.code == 3 { return }
                HapticManager.warning()
                FitRPGAudioEngine.shared.play(.uiErrorSoft)
                if HealthKitService.isAuthorizationError(error) {
                    showPermissionHelp = true
                } else {
                    healthService.lastErrorMessage = error.localizedDescription
                }
            }
        }
    }
}

private struct RewardFormulaChip: View {
    let icon: String
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
            Text(LocalizedStringKey(label))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.11))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(color.opacity(0.24), lineWidth: 0.8)
        )
    }
}
