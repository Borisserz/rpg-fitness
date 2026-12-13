import SwiftUI

struct TeamLobbyView: View {
    @EnvironmentObject var multiplayerService: MultiplayerService
    @EnvironmentObject var firebaseService: FirebaseService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var isEmbedded: Bool = false
    var onBattleStarted: () -> Void

    @State private var countdown: Int = 25
    @State private var countdownTimer: Timer?
    @State private var isStarting: Bool = false

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .arena, isAnimated: false)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(spacing: 6) {
                        Text("3V3 TEAM LOBBY")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .tracking(3)
                        Text("WAITING FOR YOUR SQUAD")
                            .font(.system(.title3, design: .monospaced).weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.top, 36)
                    .padding(.bottom, 26)

                    VStack(spacing: 14) {
                        ForEach(multiplayerService.teamLobbySlots) { slot in
                            TeamSlotCard(slot: slot)
                        }

                        let filledCount = min(3, multiplayerService.teamLobbySlots.count)
                        ForEach(filledCount..<3, id: \.self) { _ in
                            BotSlotCard(countdown: countdown)
                        }
                    }
                    .padding(.horizontal, 20)

                    VStack(spacing: 6) {
                        Text("Empty slots fill with bots in")
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                        Text("\(countdown)s")
                            .font(.system(size: 32, weight: .black, design: .monospaced))
                            .foregroundStyle(countdown <= 5 ? Theme.warning : Theme.kingdomGoldBright)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : Theme.Motion.snappy, value: countdown)
                    }
                    .padding(.vertical, 26)

                    if let err = multiplayerService.matchmakingError, !err.isEmpty {
                        Text(err)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.danger)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 10)
                    }

                    VStack(spacing: 12) {
                        Button {
                            HapticManager.heavy()
                            FitRPGAudioEngine.shared.play(.duelChallengeHorn)
                            startBattle()
                        } label: {
                            HStack(spacing: 10) {
                                if isStarting || multiplayerService.isSearching {
                                    ProgressView().tint(.black)
                                } else {
                                    Image(systemName: "bolt.fill")
                                }
                                Text("START BATTLE NOW")
                                    .tracking(1.0)
                            }
                        }
                        .buttonStyle(KingdomGoldButtonStyle())
                        .disabled(isStarting || multiplayerService.isSearching)

                        Button("Cancel Lobby", action: cancelLobby)
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
                .readableContainer(maxWidth: 520)
            }
        }
        .onAppear { startCountdown() }
        .onDisappear {
            countdownTimer?.invalidate()
            countdownTimer = nil
        }
        .onChange(of: multiplayerService.isSearching) { _, searching in
            if searching {
                countdownTimer?.invalidate()
                countdownTimer = nil
                if !isEmbedded {
                    dismiss()
                }
            } else if multiplayerService.activeBattle == nil {
                isStarting = false
            }
        }
        .onChange(of: multiplayerService.matchmakingError) { _, error in
            if error != nil {
                isStarting = false
            }
        }
        .onChange(of: multiplayerService.activeBattle) { _, battle in
            if battle != nil {
                countdownTimer?.invalidate()
                countdownTimer = nil
                if !isEmbedded {
                    dismiss()
                }
                onBattleStarted()
            }
        }
    }

    private func startCountdown() {
        countdown = 25
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in
                if self.countdown > 0 {
                    withAnimation(self.reduceMotion ? nil : Theme.Motion.snappy) { self.countdown -= 1 }
                } else {
                    self.countdownTimer?.invalidate()
                    self.startBattle()
                }
            }
        }
    }

    private func startBattle() {
        guard !isStarting && !multiplayerService.isSearching else { return }
        isStarting = true
        countdownTimer?.invalidate()
        countdownTimer = nil
        multiplayerService.startTeamBattleFromLobby()
    }

    private func cancelLobby() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        multiplayerService.leaveMatch()
        if !isEmbedded {
            dismiss()
        }
    }
}

struct TeamSlotCard: View {
    let slot: TeamSlot
    @ObservedObject private var firebaseService = FirebaseService.shared

    private var isBlockedPlayer: Bool {
        guard let uid = humanSlotTarget?.uid else { return false }
        return BlockedUsersStore.isBlocked(uid)
    }

    private var maskedDisplayName: String {
        isBlockedPlayer ? AppLanguageManager.shared.localized("Blocked Player") : slot.displayName
    }

    var body: some View {
        let _ = firebaseService.blockedUsersRevision
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(statusColor.opacity(0.16))
                    .frame(width: 48, height: 48)
                Image(systemName: statusIcon)
                    .font(.title3.bold())
                    .foregroundStyle(statusColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(maskedDisplayName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(isBlockedPlayer ? Theme.textMuted : Theme.textPrimary)
                    .lineLimit(1)
                Text(statusLabel)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer()

            if case .joined(_, _, let cls) = slot.state {
                Text(LocalizedStringKey(cls.rawValue.uppercased()))
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundStyle(cls.contrastingForeground)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(cls.themeColor)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            if case .me = slot.state {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.success)
            } else if let safetyTarget = humanSlotTarget {
                PlayerSafetyMenu(
                    targetUid: safetyTarget.uid,
                    displayName: safetyTarget.name,
                    contextLabel: "Player"
                )
            }
        }
        .tavernCard(cornerRadius: 16, padding: 16, accentColor: statusColor, showMoss: false)
    }

    private var humanSlotTarget: (uid: String, name: String)? {
        switch slot.state {
        case .invited(let uid, let name):
            return (uid, name)
        case .joined(let uid, let name, _):
            return (uid, name)
        case .me, .bot:
            return nil
        }
    }

    private var statusColor: Color {
        switch slot.state {
        case .me: return Theme.success
        case .invited: return Theme.warning
        case .joined: return Theme.success
        case .bot: return Theme.textSecondary
        }
    }

    private var statusIcon: String {
        switch slot.state {
        case .me: return "person.fill.checkmark"
        case .invited: return "clock.fill"
        case .joined: return "checkmark.seal.fill"
        case .bot: return "cpu.fill"
        }
    }

    private var statusLabel: String {
        switch slot.state {
        case .me:
            return AppLanguageManager.shared.localized("YOU • READY")
        case .invited(_, let name):
            return AppLanguageManager.shared.localizedFormat("WAITING FOR %@…", name.uppercased())
        case .joined(_, _, let cls):
            let clsLabel = AppLanguageManager.shared.localized(cls.rawValue).uppercased()
            return AppLanguageManager.shared.localizedFormat("JOINED • %@", clsLabel)
        case .bot:
            return AppLanguageManager.shared.localized("BOT ALLY")
        }
    }
}

struct BotSlotCard: View {
    let countdown: Int

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Theme.textMuted.opacity(0.12))
                    .frame(width: 48, height: 48)
                Image(systemName: "cpu.fill")
                    .font(.title3.bold())
                    .foregroundStyle(Theme.textMuted)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Empty Slot")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                Text("BOT IN \(countdown)S")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textMuted)
                    .contentTransition(.numericText())
            }

            Spacer()
        }
        .padding(16)
        .background(ObsidianSurfaceBackground(cornerRadius: 16, opacity: 0.78, biome: .tavernMoss))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                .foregroundStyle(Theme.border)
        )
    }
}
