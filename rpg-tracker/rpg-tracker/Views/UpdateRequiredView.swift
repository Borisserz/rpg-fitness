import SwiftUI

struct UpdateRequiredView: View {
    @ObservedObject var versionManager = VersionManager.shared
    @ObservedObject private var remoteConfig = RemoteConfigManager.shared
    @Environment(\.openURL) var openURL
    @State private var urlUnavailableNotice = false
    @State private var isCheckingAgain = false

    private var appStoreURL: URL? {
        let remoteURL = remoteConfig.updateURLString
        if !remoteURL.isEmpty, let url = URL(string: remoteURL), remoteURL.contains("apps.apple.com") {
            return url
        }
        return AppStoreConfig.appStoreURL(remoteConfig: remoteConfig)
    }

    var isHardUpdate: Bool {
        versionManager.updateRequirement == .hardUpdate
    }

    private var titleText: String {
        let t = remoteConfig.updateTitle
        if isHardUpdate && t == "Update Available" {
            return "Update Required"
        }
        return t
    }

    private var messageText: String {
        let m = remoteConfig.updateMessage
        if isHardUpdate && m.contains("improvements and fixes") {
            return "A critical update is required to continue your adventure and keep battles synced."
        }
        return m
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .castle, isAnimated: false)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    Spacer(minLength: 48)

                    ZStack {
                        Circle()
                            .fill(Theme.kingdomGold.opacity(0.16))
                            .frame(width: 108, height: 108)
                            .overlay(
                                Circle()
                                    .stroke(Theme.kingdomGoldBright.opacity(0.6), lineWidth: 2)
                            )
                        Image(systemName: "arrow.down.app.fill")
                            .font(.system(size: 46, weight: .bold))
                            .foregroundStyle(Theme.kingdomGoldBright)
                    }
                    .glow(color: Theme.kingdomGold.opacity(0.45), radius: 14)

                    VStack(spacing: 12) {
                        Text("ROYAL DECREE · UPDATE AVAILABLE")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGold)
                            .tracking(1.6)

                        Text(LocalizedStringKey(titleText))
                            .font(.system(.largeTitle, design: .rounded).weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                            .multilineTextAlignment(.center)

                        Text(LocalizedStringKey(messageText))
                        .font(.system(.body, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                    }
                    .royalCard(cornerRadius: 22, padding: 24, accentColor: Theme.kingdomGold)

                    if urlUnavailableNotice {
                        Text("Open the App Store app and check Updates to install the latest version.")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .multilineTextAlignment(.center)
                    }

                    VStack(spacing: 12) {
                        Button(action: {
                            HapticManager.medium()
                            if let url = appStoreURL {
                                openURL(url)
                            } else {
                                urlUnavailableNotice = true
                            }
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "crown.fill")
                                Text("UPDATE NOW")
                                    .tracking(1.2)
                            }
                        }
                        .buttonStyle(KingdomGoldButtonStyle())

                        Button(action: {
                            guard !isCheckingAgain else { return }
                            HapticManager.selection()
                            isCheckingAgain = true
                            Task { @MainActor in
                                await RemoteConfigManager.shared.forceRefresh()
                                await versionManager.checkVersion()
                                isCheckingAgain = false
                            }
                        }) {
                            HStack(spacing: 8) {
                                if isCheckingAgain {
                                    ProgressView()
                                        .tint(Theme.kingdomGoldBright)
                                        .scaleEffect(0.85)
                                    Text("CHECKING...")
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                    Text("Check Again")
                                }
                            }
                        }
                        .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, biome: .royalKingdom))
                        .disabled(isCheckingAgain)

                        if !isHardUpdate {
                            Button(action: {
                                withAnimation(Theme.Motion.card) {
                                    versionManager.hasDismissedSoftUpdate = true
                                }
                            }) {
                                Text("Later")
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.textSecondary, biome: .royalKingdom))
                        }
                    }

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 24)
                .readableContainer()
            }
        }
    }
}
