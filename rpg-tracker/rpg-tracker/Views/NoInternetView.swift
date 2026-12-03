import SwiftUI

struct NoInternetView: View {
    @ObservedObject private var networkMonitor = NetworkMonitor.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isChecking = false
    @State private var statusHint: String = ""

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern, isAnimated: false)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 28) {
                    Spacer(minLength: 40)

                    ZStack {
                        Circle()
                            .fill(Theme.tavernWoodDark.opacity(0.92))
                            .frame(width: 108, height: 108)
                            .overlay(
                                Circle()
                                    .stroke(Theme.danger.opacity(0.55), lineWidth: 2)
                            )

                        Image(systemName: "wifi.slash")
                            .font(.system(size: 42, weight: .semibold))
                            .foregroundStyle(Theme.danger)
                    }
                    .glow(color: Theme.danger.opacity(0.35), radius: 12)

                    VStack(spacing: 12) {
                        Text("NO CONNECTION")
                            .font(.system(.title2, design: .rounded).weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                            .tracking(2.2)

                        Text("FitRPG requires an internet connection to sync your battles, progress, and clan data.")
                            .font(.system(.subheadline, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(4)
                    }
                    .padding(.horizontal, 16)

                    statusCard

                    retryButton

                    Text(LocalizedStringKey(statusHint.isEmpty ? "Waiting for connection..." : statusHint))
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                        .padding(.bottom, 32)
                }
                .padding(.horizontal, 28)
                .readableContainer()
            }
        }
    }

    private var statusCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
                .foregroundStyle(Theme.danger)
                .font(.system(size: 18, weight: .semibold))

            VStack(alignment: .leading, spacing: 3) {
                Text("Network Status")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Theme.textMuted)
                Text(networkMonitor.isConnected ? "Connected" : "Disconnected")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(networkMonitor.isConnected ? Theme.success : Theme.danger)
            }

            Spacer()

            if isChecking {
                ProgressView()
                    .tint(Theme.kingdomGold)
            }
        }
        .tavernCard(cornerRadius: 16, padding: 16, accentColor: Theme.danger, showMoss: false)
    }

    private var retryButton: some View {
        Button(action: performRetryCheck) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .bold))
                Text(isChecking ? "CHECKING..." : "RETRY CONNECTION")
                    .tracking(1.2)
            }
        }
        .buttonStyle(
            RPGPrimaryButtonStyle(
                colors: [Theme.danger, Color(hex: "991B1B")],
                cornerRadius: 16,
                biome: .combatObsidian,
                withMoss: false
            )
        )
        .disabled(isChecking)
    }

    private func performRetryCheck() {
        HapticManager.medium()
        isChecking = true
        statusHint = "Checking connection..."
        networkMonitor.retryConnectionCheck()

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            isChecking = false
            if networkMonitor.isConnected {
                statusHint = "Connection restored!"
                HapticManager.success()
                if AuthManager.shared.currentUser == nil {
                    AuthManager.shared.retryAnonymousSignIn()
                }
                FirebaseService.shared.fetchLeaderboards()
            } else {
                statusHint = "Still offline — check Wi-Fi or cellular data."
                HapticManager.warning()
            }
        }
    }
}
