import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private enum HubSheet: Identifiable, Equatable {
    case classSelection
    case profile
    case notifications
    case friends

    var id: String {
        switch self {
        case .classSelection: return "classSelection"
        case .profile: return "profile"
        case .notifications: return "notifications"
        case .friends: return "friends"
        }
    }
}

struct MainHubView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @ObservedObject var multiplayerService = MultiplayerService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var currentTab: Int = 0
    @State private var activeSheet: HubSheet? = nil
    @State private var queuedSheet: HubSheet? = nil
    @State private var toastMessage: String? = nil
    @State private var showDungeonRun: Bool = false
    @State private var isArenaSubscreenOpen: Bool = false
    @State private var levelUpBannerDismissTask: Task<Void, Never>? = nil
    @State private var isHandlingDuelInvite: Bool = false
    @State private var isHandlingTeamInvite: Bool = false
    @State private var didPlayLaunchStinger: Bool = false

    private var desiredAmbienceBiome: AmbienceBiome? {
        guard firebaseService.currentCharacter != nil,
              !hideBottomNavBar,
              !showDungeonRun else {
            return nil
        }
        switch currentTab {
        case 0: return .tavern
        case 1: return .trainingRuins
        case 2: return .arena
        case 3: return .clanHall
        case 4: return .mountain
        default: return .tavern
        }
    }

    private var hideBottomNavBar: Bool {
        currentTab == 2 && (
            multiplayerService.activeBattle != nil
            || multiplayerService.isSearching
            || isArenaSubscreenOpen
        )
    }

    private var shouldAnimateBackground: Bool {
        !hideBottomNavBar
            && !showDungeonRun
            && activeSheet == nil
    }

    private func sheetBinding(for sheet: HubSheet) -> Binding<Bool> {
        Binding(
            get: { activeSheet == sheet },
            set: { isPresented in
                if isPresented {
                    presentSheet(sheet)
                } else if activeSheet == sheet {
                    activeSheet = nil
                }
            }
        )
    }

    private func presentSheet(_ sheet: HubSheet) {
        if activeSheet == nil {
            activeSheet = sheet
        } else if activeSheet != sheet {
            queuedSheet = sheet
            activeSheet = nil
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                switch currentTab {
                case 0:
                    AnimatedBackgroundView(backgroundType: .tavern, isAnimated: shouldAnimateBackground)
                case 1:
                    AnimatedBackgroundView(backgroundType: .trainingRuins, isAnimated: shouldAnimateBackground)
                case 2:
                    AnimatedBackgroundView(backgroundType: .arena, isAnimated: shouldAnimateBackground)
                case 3:
                    AnimatedBackgroundView(backgroundType: .clanHall, isAnimated: shouldAnimateBackground)
                case 4:
                    AnimatedBackgroundView(backgroundType: .mountain, isAnimated: shouldAnimateBackground)
                default:
                    AnimatedBackgroundView(backgroundType: .general, isAnimated: shouldAnimateBackground)
                }

                if firebaseService.currentCharacter == nil {
                    if firebaseService.isLoadingCharacter {
                        TavernLoadingStateView()
                    } else if let loadError = firebaseService.characterLoadError {
                        VStack(spacing: 16) {
                            Image(systemName: "wifi.exclamationmark")
                                .font(.system(size: 40, weight: .bold))
                                .foregroundStyle(Theme.kingdomGoldBright)

                            Text("COULD NOT LOAD HERO")
                                .font(.system(.headline, design: .monospaced).weight(.black))
                                .foregroundStyle(Theme.textPrimary)
                                .tracking(1.4)

                            Text(loadError)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)

                            Button {
                                HapticManager.selection()
                                firebaseService.retryCharacterLoad()
                            } label: {
                                Label("RETRY", systemImage: "arrow.clockwise")
                                    .font(.system(.subheadline, design: .monospaced).weight(.black))
                            }
                            .buttonStyle(KingdomGoldButtonStyle())
                            .padding(.horizontal, 36)
                        }
                        .royalCard(cornerRadius: 22, padding: 24, accentColor: Theme.kingdomGold)
                        .padding(.horizontal, 24)
                        .readableContainer()
                    } else {
                        ClassSelectionView {
                            activeSheet = nil
                        }
                    }
                } else {
                    ZStack(alignment: .bottom) {
                        ZStack {
                            switch currentTab {
                            case 0:
                                HomeDashboardView(
                                    showClassSelection: sheetBinding(for: .classSelection),
                                    showProfile: sheetBinding(for: .profile),
                                    showFriends: sheetBinding(for: .friends),
                                    toastMessage: $toastMessage,
                                    showNotifications: sheetBinding(for: .notifications)
                                )
                            case 1:
                                TrainingSelectionView()
                            case 2:
                                BattleArenaView(onSubscreenVisibilityChanged: { isOpen in
                                    isArenaSubscreenOpen = isOpen
                                })
                            case 3:
                                ClanDashboardView(currentTab: $currentTab)
                            case 4:
                                WorldBossDashboardView(currentTab: $currentTab)
                            default:
                                HomeDashboardView(
                                    showClassSelection: sheetBinding(for: .classSelection),
                                    showProfile: sheetBinding(for: .profile),
                                    showFriends: sheetBinding(for: .friends),
                                    toastMessage: $toastMessage,
                                    showNotifications: sheetBinding(for: .notifications)
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if !hideBottomNavBar {
                            TabCompanionGuideOverlay(
                                currentTab: currentTab,
                                isActive: shouldAnimateBackground
                                    && multiplayerService.incomingDuel == nil
                                    && multiplayerService.incomingTeamInvite == nil
                                    && multiplayerService.friendDuelCountdown == nil
                            )
                            .zIndex(50)

                            CustomBottomNavBar(
                                currentTab: $currentTab,
                                activeColor: firebaseService.currentCharacter?.selectedClass.themeColor ?? Theme.primary
                            )
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .zIndex(60)
                        }
                    }
                }

                // Floating Toast Notification
                if let msg = toastMessage {
                    VStack {
                        FloatingToastView(message: msg)
                            .padding(.top, 42)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(100)
                }

                // Level-Up Kingdom Celebration Banner
                if let newLevel = firebaseService.recentLevelUpEvent {
                    VStack {
                        LevelUpCelebrationBanner(level: newLevel) {
                            levelUpBannerDismissTask?.cancel()
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                firebaseService.recentLevelUpEvent = nil
                            }
                        }
                        .padding(.top, 52)
                        .padding(.horizontal, 18)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(120)
                }

                // MARK: - Friend Duel Countdown Overlay
                if let countdown = multiplayerService.friendDuelCountdown {
                    Color.black.opacity(0.92).ignoresSafeArea()
                        .zIndex(300)

                    FriendDuelCountdownOverlay(countdown: countdown)
                        .zIndex(301)
                        .transition(.opacity.combined(with: .scale))
                }

                // Incoming Duel Challenge Overlay
                if let duelTicket = multiplayerService.incomingDuel {
                    Color.black.opacity(0.84).ignoresSafeArea()
                        .zIndex(200)

                    VStack(spacing: 22) {
                        ZStack {
                            if let uiImg = loadLocalAvatar(named: duelTicket.playerAvatar) {
                                Image(platformImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 84, height: 84)
                                    .clipShape(Circle())
                            } else {
                                Circle()
                                    .fill(duelTicket.playerClass.themeColor.opacity(0.2))
                                    .frame(width: 84, height: 84)
                                Image(systemName: duelTicket.playerClass.iconName)
                                    .font(.system(size: 32, weight: .bold))
                                    .foregroundStyle(duelTicket.playerClass.themeColor)
                            }
                        }
                        .overlay(Circle().stroke(Theme.kingdomGoldBright, lineWidth: 2.5))
                        .glow(color: duelTicket.playerClass.themeColor, radius: 12)

                        VStack(spacing: 6) {
                            Text("DUEL CHALLENGE")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .tracking(2.5)
                            Text("\(duelTicket.playerName) challenges you!")
                                .font(.system(.title3, design: .rounded).weight(.black))
                                .foregroundStyle(Theme.textPrimary)
                                .multilineTextAlignment(.center)
                            Text("\(AppLanguageManager.shared.localized(duelTicket.playerClass.rawValue)) · Level \(duelTicket.playerLevel)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }

                        HStack(spacing: 14) {
                            Button("Decline") {
                                guard !isHandlingDuelInvite else { return }
                                isHandlingDuelInvite = true
                                MultiplayerService.shared.declineDuel(duelTicket)
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(800))
                                    isHandlingDuelInvite = false
                                }
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                            .disabled(isHandlingDuelInvite)

                            Button {
                                guard !isHandlingDuelInvite else { return }
                                isHandlingDuelInvite = true
                                MultiplayerService.shared.acceptDuel(duelTicket)
                                currentTab = 2
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(800))
                                    isHandlingDuelInvite = false
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text("Accept Duel!")
                                    Text("· 10 ⚡")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundStyle(Theme.kingdomGoldBright)
                                }
                            }
                            .buttonStyle(TavernMossButtonStyle(colors: [Theme.mossBright, Theme.mossDark], accent: Theme.kingdomGold))
                            .disabled(isHandlingDuelInvite)
                        }
                    }
                    .tavernCard(cornerRadius: 24, padding: 26, accentColor: duelTicket.playerClass.themeColor, showMoss: true)
                    .padding(.horizontal, 22)
                    .readableContainer()
                    .zIndex(201)
                    .transition(.scale.combined(with: .opacity))
                }

                // Incoming 3v3 Team Invite Overlay
                if let teamTicket = multiplayerService.incomingTeamInvite {
                    Color.black.opacity(0.84).ignoresSafeArea()
                        .zIndex(202)

                    VStack(spacing: 20) {
                        ZStack {
                            if let uiImg = loadLocalAvatar(named: teamTicket.playerAvatar) {
                                Image(platformImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 80, height: 80)
                                    .clipShape(Circle())
                            } else {
                                Circle()
                                    .fill(teamTicket.playerClass.themeColor.opacity(0.2))
                                    .frame(width: 80, height: 80)
                                Image(systemName: "person.3.fill")
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundStyle(teamTicket.playerClass.themeColor)
                            }
                        }
                        .overlay(Circle().stroke(Theme.kingdomGold, lineWidth: 2.5))
                        .glow(color: teamTicket.playerClass.themeColor, radius: 10)

                        VStack(spacing: 6) {
                            Text("3V3 TEAM INVITE")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .tracking(2.5)
                            Text("\(teamTicket.playerName) wants you on their team!")
                                .font(.system(.title3, design: .rounded).weight(.black))
                                .foregroundStyle(Theme.textPrimary)
                                .multilineTextAlignment(.center)
                            Text("\(AppLanguageManager.shared.localized(teamTicket.playerClass.rawValue)) · Level \(teamTicket.playerLevel)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }

                        HStack(spacing: 14) {
                            Button("Decline") {
                                guard !isHandlingTeamInvite else { return }
                                isHandlingTeamInvite = true
                                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                    multiplayerService.declineTeamInvite(teamTicket)
                                }
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(800))
                                    isHandlingTeamInvite = false
                                }
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                            .disabled(isHandlingTeamInvite)

                            Button {
                                guard !isHandlingTeamInvite else { return }
                                isHandlingTeamInvite = true
                                multiplayerService.acceptTeamInvite(teamTicket)
                                if (firebaseService.currentCharacter?.energy ?? 0) >= 10 {
                                    currentTab = 2
                                }
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(800))
                                    isHandlingTeamInvite = false
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text("Join Team!")
                                    Text("· 10 ⚡")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundStyle(Color(hex: "140F06"))
                                }
                            }
                            .buttonStyle(KingdomGoldButtonStyle())
                            .disabled(isHandlingTeamInvite)
                        }
                    }
                    .royalCard(cornerRadius: 24, padding: 26, accentColor: Theme.kingdomGold)
                    .padding(.horizontal, 22)
                    .readableContainer()
                    .zIndex(203)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .hideNavigationBar()
            .sheet(item: $activeSheet, onDismiss: {
                if let next = queuedSheet {
                    queuedSheet = nil
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(120))
                        if activeSheet == nil {
                            activeSheet = next
                        }
                    }
                }
            }) { sheet in
                switch sheet {
                case .classSelection:
                    ClassSelectionView {
                        activeSheet = nil
                    }
                case .profile:
                    if let char = firebaseService.currentCharacter {
                        PlayerProfileView(character: char)
                    }
                case .notifications:
                    NotificationCenterView()
                case .friends:
                    FriendsView()
                        .environmentObject(FirebaseService.shared)
                        .environmentObject(MultiplayerService.shared)
                }
            }
            .task {
                MultiplayerService.shared.listenForIncomingDuels()
                if let uid = firebaseService.currentCharacter?.id {
                    NotificationManager.shared.listenForInAppNotifications(userId: uid)
                }
            }
            .onAppear {
                FitRPGAudioEngine.shared.setAmbience(desiredAmbienceBiome)
                if firebaseService.currentCharacter != nil && !didPlayLaunchStinger {
                    didPlayLaunchStinger = true
                    FitRPGAudioEngine.shared.play(.appLaunchStinger, volumeMultiplier: 0.85)
                }
            }
            .onDisappear {
                FitRPGAudioEngine.shared.setAmbience(nil)
            }
            .onChange(of: desiredAmbienceBiome) { _, newBiome in
                FitRPGAudioEngine.shared.setAmbience(newBiome)
            }
            .onChange(of: firebaseService.currentCharacter?.id) { _, newId in
                if let uid = newId {
                    NotificationManager.shared.listenForInAppNotifications(userId: uid)
                    MultiplayerService.shared.listenForIncomingDuels()
                    if !didPlayLaunchStinger {
                        didPlayLaunchStinger = true
                        FitRPGAudioEngine.shared.play(.appLaunchStinger, volumeMultiplier: 0.85)
                    }
                } else {
                    NotificationManager.shared.stopListening()
                }
            }
            .onChange(of: firebaseService.recentLevelUpEvent) { _, newLevel in
                levelUpBannerDismissTask?.cancel()
                guard newLevel != nil else { return }
                HapticManager.success()
                FitRPGAudioEngine.shared.play(.levelUpFanfare)
                ASCIIBackgroundEventBus.shared.triggerBurst(.celebration, intensity: 1.6)
                levelUpBannerDismissTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                        firebaseService.recentLevelUpEvent = nil
                    }
                }
            }
            .onChange(of: firebaseService.lastActionError) { _, newError in
                guard let newError, !newError.isEmpty else { return }
                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                    toastMessage = newError
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3.0))
                    if toastMessage == newError {
                        withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                            toastMessage = nil
                        }
                    }
                    if firebaseService.lastActionError == newError {
                        firebaseService.lastActionError = nil
                    }
                }
            }
            .onChange(of: multiplayerService.matchmakingError) { _, newError in
                guard let newError, !newError.isEmpty else { return }
                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                    toastMessage = newError
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3.0))
                    if toastMessage == newError {
                        withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                            toastMessage = nil
                        }
                    }
                    if multiplayerService.matchmakingError == newError {
                        multiplayerService.matchmakingError = nil
                    }
                }
            }
            .onReceive(NotificationManager.shared.$pendingDeepLink) { link in
                guard let link else { return }
                switch link {
                case "hub":
                    queuedSheet = nil
                    activeSheet = nil
                    currentTab = 0
                case "duel", "teamInvite":
                    queuedSheet = nil
                    activeSheet = nil
                    let ticketId = NotificationManager.shared.pendingChallengeTicketId
                    NotificationManager.shared.pendingChallengeTicketId = nil
                    currentTab = 2
                    MultiplayerService.shared.openChallengeFromNotification(ticketId: ticketId, expectedType: link)
                case "arena":
                    queuedSheet = nil
                    activeSheet = nil
                    NotificationManager.shared.pendingChallengeTicketId = nil
                    currentTab = 2
                case "friends":
                    presentSheet(.friends)
                case "clan", "clanwar":
                    queuedSheet = nil
                    activeSheet = nil
                    currentTab = 3
                default:
                    break
                }
                NotificationManager.shared.pendingDeepLink = nil
            }
            .onChange(of: multiplayerService.friendDuelCountdown) { _, newVal in
                if newVal != nil, activeSheet == .friends || activeSheet == .profile || activeSheet == .notifications {
                    queuedSheet = nil
                    activeSheet = nil
                }
                if newVal == nil && multiplayerService.activeBattle != nil {
                    withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                        currentTab = 2
                    }
                }
            }
            .onChange(of: multiplayerService.incomingDuel?.id) { _, newId in
                if newId != nil {
                    FitRPGAudioEngine.shared.play(.duelChallengeHorn)
                }
                if newId != nil, activeSheet == .friends || activeSheet == .profile || activeSheet == .notifications {
                    queuedSheet = nil
                    activeSheet = nil
                }
            }
            .onChange(of: multiplayerService.incomingTeamInvite?.id) { _, newId in
                if newId != nil {
                    FitRPGAudioEngine.shared.play(.duelChallengeHorn)
                }
                if newId != nil, activeSheet == .friends || activeSheet == .profile || activeSheet == .notifications {
                    queuedSheet = nil
                    activeSheet = nil
                }
            }
            .onChange(of: multiplayerService.isSearching) { _, searching in
                if searching && currentTab != 2 {
                    withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                        currentTab = 2
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ShowDungeonRun"))) { _ in
                showDungeonRun = true
            }
            .fullScreenCover(isPresented: $showDungeonRun) {
                DungeonRunView()
            }
        }
    }
}

// MARK: - Tavern Loading State
private struct TavernLoadingStateView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(Theme.kingdomGold.opacity(0.16))
                    .frame(width: 82, height: 82)
                    .scaleEffect(pulse && !reduceMotion ? 1.06 : 1.0)
                Image(systemName: "flame.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Theme.kingdomGoldBright)
            }

            VStack(spacing: 6) {
                Text("THE TAVERN LEDGER")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.kingdomGold)
                    .tracking(2.2)

                Text("Summoning Hero Record...")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
            }

            ProgressView()
                .tint(Theme.kingdomGoldBright)
        }
        .tavernCard(cornerRadius: 24, padding: 30, accentColor: Theme.kingdomGold, showMoss: true)
        .padding(.horizontal, 32)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - Level-Up Celebration Banner
private struct LevelUpCelebrationBanner: View {
    let level: Int
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.kingdomGoldBright.opacity(0.22))
                    .frame(width: 44, height: 44)
                Image(systemName: "crown.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.kingdomGoldBright)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("LEVEL UP!")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.kingdomGoldBright)
                    .tracking(1.6)
                Text("You reached Level \(level)! +3 Skill Points earned.")
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            RPGCloseButton(action: onDismiss, size: 15, biome: .royalKingdom)
        }
        .royalCard(cornerRadius: 18, padding: 14, accentColor: Theme.kingdomGoldBright)
    }
}

// MARK: - Friend Duel Countdown Overlay
struct FriendDuelCountdownOverlay: View {
    let countdown: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringProgress: CGFloat = 1.0

    var body: some View {
        VStack(spacing: 32) {
            ZStack {
                Circle()
                    .fill(Theme.danger.opacity(0.14))
                    .frame(width: 100, height: 100)

                Circle()
                    .trim(from: 0, to: ringProgress)
                    .stroke(
                        LinearGradient(
                            colors: [Theme.danger, Theme.kingdomGoldBright],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                    )
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.75), value: ringProgress)

                Image(systemName: "figure.fencing")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(Theme.kingdomGoldBright)
            }

            VStack(spacing: 10) {
                Text("BATTLE BEGINS IN")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .tracking(4)

                (countdown > 0 ? Text("\(countdown)") : Text("FIGHT!"))
                    .font(.system(size: countdown > 0 ? 84 : 50, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Theme.kingdomGoldBright, Theme.danger],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .contentTransition(.numericText())
                    .glow(color: Theme.kingdomGold.opacity(0.65), radius: 18)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.65), value: countdown)
            }
        }
        .onAppear {
            FitRPGAudioEngine.shared.play(countdown > 0 ? .countdownTick : .countdownFight)
        }
        .onChange(of: countdown) { _, newValue in
            ringProgress = max(0.05, CGFloat(newValue) / 3.0)
            FitRPGAudioEngine.shared.play(newValue > 0 ? .countdownTick : .countdownFight)
        }
    }
}

// MARK: - Floating Toast View
struct FloatingToastView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.kingdomGoldBright)
            Text(LocalizedStringKey(message))
                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .tavernCard(cornerRadius: 14, padding: 0, accentColor: Theme.kingdomGold, showMoss: false)
        .shadow(color: Color.black.opacity(0.45), radius: 10, y: 4)
    }
}

// MARK: - Home Dashboard View
struct HomeDashboardView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Binding var showClassSelection: Bool
    @Binding var showProfile: Bool
    @Binding var showFriends: Bool
    @Binding var toastMessage: String?
    @Binding var showNotifications: Bool

    private enum HomeSheet: Identifiable {
        case armoryShop(EquipmentSlot)
        case share(RPGShareCardPayload)
        case healthRewards(HealthSyncResult)

        var id: String {
            switch self {
            case .armoryShop(let slot): return "armory_\(slot.rawValue)"
            case .share(let payload): return "share_\(payload.id)"
            case .healthRewards: return "healthRewards"
            }
        }
    }

    @State private var activeSheet: HomeSheet? = nil
    @State private var showConstellations: Bool = false
    @State private var showHealthPermissionAlert: Bool = false

    private var character: Character? { firebaseService.currentCharacter }

    private var equippedWeapon: EquipmentItem? {
        guard let char = character, let id = char.equippedWeaponId else { return nil }
        return EquipmentItem.findWeapon(by: id)
    }

    private var equippedArmor: EquipmentItem? {
        guard let char = character, let id = char.equippedArmorId else { return nil }
        return EquipmentItem.findArmor(by: id)
    }

    private var equippedRing: EquipmentItem? {
        guard let char = character, let id = char.equippedRingId else { return nil }
        return EquipmentItem.findRing(by: id)
    }

    private var equippedAmulet: EquipmentItem? {
        guard let char = character, let id = char.equippedAmuletId else { return nil }
        return EquipmentItem.findAmulet(by: id)
    }

    private var dailyQuests: [DailyQuest] {
        DailyQuestEngine.dailyQuests()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                if let char = character {
                    DashboardNavBar(
                        char: char,
                        showProfile: $showProfile,
                        showNotifications: $showNotifications,
                        onShop: { activeSheet = .armoryShop(.weapon) },
                        onSwitchClass: { showClassSelection = true },
                        onFriends: { showFriends = true }
                    )
                    .uberEntrance(index: 0, offsetY: -8, scale: 0.99)

                    HeroCard(
                        char: char,
                        equippedWeapon: equippedWeapon,
                        equippedArmor: equippedArmor,
                        equippedRing: equippedRing,
                        equippedAmulet: equippedAmulet,
                        onWeaponTap: { activeSheet = .armoryShop(.weapon) },
                        onArmorTap: { activeSheet = .armoryShop(.armor) },
                        onRingTap: { activeSheet = .armoryShop(.ring) },
                        onAmuletTap: { activeSheet = .armoryShop(.amulet) },
                        onSkillPointsTap: { showConstellations = true },
                        onShareTap: {
                            let localizedClass = AppLanguageManager.shared.localized(char.selectedClass.rawValue)
                            activeSheet = .share(RPGShareCardPayload(
                                headline: "HERO LEDGER",
                                subtitle: AppLanguageManager.shared.localizedFormat("%@ · Level %d", localizedClass, char.level),
                                heroName: char.username,
                                heroClass: char.selectedClass,
                                level: char.level,
                                metricValue: "\(char.combatPower)",
                                metricLabel: "COMBAT POWER",
                                funComparison: AppLanguageManager.shared.localizedFormat(
                                    "%d lifetime reps forged across the realm",
                                    char.stats.totalReps
                                ),
                                xpGained: char.xp,
                                goldGained: char.gold,
                                streakDays: char.unwrappedStreak
                            ))
                        }
                    )
                    .padding(.horizontal)
                    .padding(.top, 14)
                    .uberEntrance(index: 1)
                    .uberScrollDepth()

                    ClassSwitcherPanel(toastMessage: $toastMessage)
                        .padding(.top, 16)
                        .uberEntrance(index: 2)
                        .uberScrollDepth()

                    HomeHealthSyncStrip(
                        char: char,
                        recentResult: Binding(
                            get: {
                                if case .healthRewards(let res) = activeSheet { return res }
                                return nil
                            },
                            set: { newVal in
                                if let res = newVal {
                                    activeSheet = .healthRewards(res)
                                } else if case .healthRewards = activeSheet {
                                    activeSheet = nil
                                }
                            }
                        ),
                        showPermissionHelp: $showHealthPermissionAlert
                    )
                    .padding(.horizontal)
                    .padding(.top, 16)
                    .uberEntrance(index: 3)
                    .uberScrollDepth()

                    DailyQuestsSection(
                        quests: dailyQuests,
                        character: char
                    )
                    .padding(.top, 18)
                    .uberEntrance(index: 4)

                    DungeonEntryCard(char: char)
                        .padding(.horizontal)
                        .padding(.top, 18)
                        .uberEntrance(index: 6)
                        .uberScrollDepth()

                    Color.clear.frame(height: 160)
                }
            }
            .readableContainer()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .armoryShop(let slot):
                ArmoryShopView(initialSlot: slot)
            case .share(let payload):
                RPGShareReceiptSheet(payload: payload)
            case .healthRewards(let res):
                HealthRewardsView(result: res)
            }
        }
        .fullScreenCover(isPresented: $showConstellations) {
            ConstellationSkillTreeView()
        }
        .alert("Health Access Required", isPresented: $showHealthPermissionAlert) {
            #if canImport(UIKit)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            #endif
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enable Steps, Active Energy, and Workouts in Apple Health Settings to earn rewards.")
        }
    }
}

// MARK: - Dashboard Nav Bar
struct DashboardNavBar: View {
    let char: Character
    @Binding var showProfile: Bool
    @Binding var showNotifications: Bool
    let onShop: () -> Void
    let onSwitchClass: () -> Void
    let onFriends: () -> Void
    @ObservedObject private var notificationManager = NotificationManager.shared

    private var hasUnread: Bool {
        notificationManager.inAppNotifications.contains { !$0.isRead }
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: { showProfile = true }) {
                HStack(spacing: 8) {
                    ZStack {
                        if let avatar = char.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                            Image(platformImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 44, height: 44)
                                .clipShape(Circle())
                        } else {
                            CharacterClassGlyph(charClass: char.selectedClass, size: 19)
                                .frame(width: 44, height: 44)
                                .background(Theme.tavernWoodDark)
                                .clipShape(Circle())
                        }
                    }
                    .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.8), lineWidth: 2))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(AppLanguageManager.shared.localized("LVL")) \(char.level) · \(AppLanguageManager.shared.localized(char.selectedClass.rawValue.uppercased()))")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundStyle(char.selectedClass.themeColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                        Text(char.username)
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                        RPGAnimatedProgressBar(
                            progress: Double(char.xp) / Double(max(1, char.xpForNextLevel)),
                            colors: char.selectedClass.gradientColors,
                            height: 4
                        )
                        .frame(width: 72)
                    }
                }
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel("Open hero profile")
            .layoutPriority(1)

            Spacer(minLength: 2)

            // Matching 44x44 Gold Treasure Chest with Glittering Golden Coin Count Above!
            GoldChestHeaderButton(gold: char.gold, action: onShop)

            navIconButton(
                systemName: "bell.fill",
                color: Theme.textPrimary,
                showDot: hasUnread,
                label: "Notifications"
            ) {
                showNotifications = true
            }
            navIconButton(
                systemName: "person.2.fill",
                color: Theme.cyan,
                showDot: !char.unwrappedFriendRequests.isEmpty,
                label: "Friends"
            ) {
                onFriends()
            }
            navIconButton(
                systemName: "bag.fill",
                color: Theme.kingdomGoldBright,
                showDot: false,
                label: "Armory Shop"
            ) {
                onShop()
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
    }

    @ViewBuilder
    private func navIconButton(
        systemName: String,
        color: Color,
        showDot: Bool,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(
                    Circle()
                        .fill(Theme.tavernWoodDark.opacity(0.92))
                        .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.28), lineWidth: 1))
                )
                .overlay(alignment: .topTrailing) {
                    if showDot {
                        Circle()
                            .fill(Theme.danger)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Theme.background, lineWidth: 1.5))
                            .offset(x: -3, y: 3)
                    }
                }
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel(label)
    }
}

// MARK: - Hero Card (Tavern Oak + Moss + Filigree)
struct HeroCard: View {
    let char: Character
    let equippedWeapon: EquipmentItem?
    let equippedArmor: EquipmentItem?
    let equippedRing: EquipmentItem?
    let equippedAmulet: EquipmentItem?
    let onWeaponTap: () -> Void
    let onArmorTap: () -> Void
    let onRingTap: () -> Void
    let onAmuletTap: () -> Void
    let onSkillPointsTap: () -> Void
    let onShareTap: () -> Void

    private var xpProgress: Double {
        let cap = max(1, char.xpForNextLevel)
        return min(Double(char.xp) / Double(cap), 1.0)
    }

    private var energyProgress: Double {
        guard char.maxEnergy > 0 else { return 0 }
        return min(Double(char.energy) / Double(char.maxEnergy), 1.0)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                // Avatar with energy ring + ubernatural orbital aura
                ZStack {
                    UbernaturalOrbitalAura(
                        primaryColor: char.selectedClass.themeColor,
                        secondaryColor: Theme.kingdomGoldBright,
                        diameter: 96,
                        lineWidth: 1.5
                    )
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 4.5)
                        .frame(width: 86, height: 86)
                    Circle()
                        .trim(from: 0, to: energyProgress)
                        .stroke(
                            AngularGradient(
                                colors: char.selectedClass.gradientColors + [Theme.kingdomGold.opacity(0.5)],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                        )
                        .frame(width: 86, height: 86)
                        .rotationEffect(.degrees(-90))

                    ZStack {
                        if let avatar = char.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                            Image(platformImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 74, height: 74)
                                .clipShape(Circle())
                        } else {
                            Circle()
                                .fill(char.selectedClass.themeColor.opacity(0.18))
                                .frame(width: 74, height: 74)
                            CharacterClassGlyph(charClass: char.selectedClass, size: 30)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        CharacterClassGlyph(charClass: char.selectedClass, size: 12, tint: .white)
                            .frame(width: 25, height: 25)
                            .background(Circle().fill(char.selectedClass.themeColor))
                            .overlay(Circle().stroke(Theme.tavernWoodDark, lineWidth: 2))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 6) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("COMBAT POWER")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                                .tracking(0.8)
                                .lineLimit(1)
                            Text("\(char.combatPower)")
                                .font(.system(size: 30, weight: .black, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }

                        Spacer(minLength: 4)

                        Button(action: onShareTap) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .frame(width: 36, height: 36)
                                .background(Theme.royalObsidian.opacity(0.85))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Circle())
                        }
                        .buttonStyle(TactileButtonStyle())
                        .accessibilityLabel("Share Hero Card")
                    }

                    // Single-line horizontal Streak & Skill Points row placed cleanly below Combat Power (NEVER wraps vertically!)
                    HStack(spacing: 8) {
                        let isRussian = AppLanguageManager.shared.selectedOption.languageCode == "ru"
                        let streak = max(0, char.unwrappedStreak)
                        HStack(spacing: 5) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(isRussian ? "\(streak)д СТРИК" : "\(streak)d STREAK")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(char.unwrappedStreak > 0 ? Theme.warning : Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background((char.unwrappedStreak > 0 ? Theme.warning : Color.white).opacity(0.11))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke((char.unwrappedStreak > 0 ? Theme.warning : Color.white).opacity(0.24), lineWidth: 1)
                        )
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityLabel("Workout streak: \(char.unwrappedStreak) days")

                        if char.statPoints > 0 {
                            Button(action: onSkillPointsTap) {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("+\(char.statPoints) SP")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .foregroundStyle(Color(hex: "1B1206"))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Theme.kingdomGoldBright)
                                .clipShape(Capsule())
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(TactileButtonStyle())
                            .accessibilityLabel("Spend \(char.statPoints) skill points")
                        }

                        Spacer(minLength: 0)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("EXPERIENCE")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                            Spacer()
                            Text("\(char.xp) / \(char.xpForNextLevel)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .monospacedDigit()
                        }

                        RPGAnimatedProgressBar(
                            progress: xpProgress,
                            colors: char.selectedClass.gradientColors,
                            height: 7
                        )

                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text(AppLanguageManager.shared.localizedFormat("ENERGY %d/%d", char.energy, char.maxEnergy))
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .monospacedDigit()
                        }
                        .foregroundStyle(char.selectedClass.themeColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(char.selectedClass.themeColor.opacity(0.14))
                        .clipShape(Capsule())
                    }
                }
            }
            .padding(16)

            Divider().background(Theme.kingdomGold.opacity(0.22)).padding(.horizontal, 14)

            // Gear strip
            HStack(spacing: 0) {
                GearSlotStrip(
                    slot: "WEAPON",
                    item: equippedWeapon,
                    fallbackIcon: char.selectedClass.iconName,
                    accentColor: char.selectedClass.themeColor,
                    action: onWeaponTap
                )
                .frame(maxWidth: .infinity)

                Rectangle().fill(Theme.border).frame(width: 1, height: 54)

                GearSlotStrip(
                    slot: "ARMOR",
                    item: equippedArmor,
                    fallbackIcon: "shield.fill",
                    accentColor: Theme.textSecondary,
                    action: onArmorTap
                )
                .frame(maxWidth: .infinity)

                Rectangle().fill(Theme.border).frame(width: 1, height: 54)

                GearSlotStrip(
                    slot: "RING",
                    item: equippedRing,
                    fallbackIcon: "circle.dotted",
                    accentColor: equippedRing?.rarity.color ?? Theme.kingdomGold,
                    action: onRingTap
                )
                .frame(maxWidth: .infinity)

                Rectangle().fill(Theme.border).frame(width: 1, height: 54)

                GearSlotStrip(
                    slot: "AMULET",
                    item: equippedAmulet,
                    fallbackIcon: "sparkles",
                    accentColor: equippedAmulet?.rarity.color ?? Theme.kingdomGold,
                    action: onAmuletTap
                )
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 11)
        }
        .tavernCard(cornerRadius: 22, padding: 0, accentColor: char.selectedClass.themeColor, showMoss: true)
        .uberSheen(cornerRadius: 22, color: char.selectedClass.themeColor, period: 6.2)
    }
}

// MARK: - Gear Slot Strip
struct GearSlotStrip: View {
    let slot: String
    let item: EquipmentItem?
    let fallbackIcon: String
    let accentColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    if let item = item {
                        ItemIconView(item: item, fallbackIcon: fallbackIcon)
                            .frame(width: 42, height: 42)
                            .foregroundStyle(item.rarity.color)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(item.rarity.color.opacity(0.65), lineWidth: 1.5)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accentColor.opacity(0.08))
                            .frame(width: 42, height: 42)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                                    .foregroundStyle(accentColor.opacity(0.42))
                            )

                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(accentColor.opacity(0.65))
                    }
                }

                Text(LocalizedStringKey(slot))
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundStyle(item != nil ? Theme.textSecondary : Theme.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if let item = item {
                    Text(LocalizedStringKey(item.name))
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(item.rarity.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text("EMPTY")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(accentColor.opacity(0.65))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 48)
        }
        .buttonStyle(TactileButtonStyle())
    }
}

// MARK: - Home Apple Health Quick Sync Strip
private struct HomeHealthSyncStrip: View {
    let char: Character
    @Binding var recentResult: HealthSyncResult?
    @Binding var showPermissionHelp: Bool
    @ObservedObject private var healthService = HealthKitService.shared
    @State private var isRequestingSync: Bool = false

    private var syncStatusText: String {
        guard let date = char.lastHealthSyncDate else {
            return AppLanguageManager.shared.localized("Sync steps & calories for XP & Gold")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        formatter.locale = AppLanguageManager.shared.currentLocale
        return AppLanguageManager.shared.localizedFormat("Synced %@", formatter.localizedString(for: date, relativeTo: Date()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.danger.opacity(0.16))
                        .frame(width: 42, height: 42)
                    Image(systemName: "heart.text.square.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.danger)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        if healthService.isAvailable {
                            UbernaturalPulseBeacon(color: Theme.mossBright, size: 5.5)
                        } else {
                            Circle()
                                .fill(Theme.textMuted)
                                .frame(width: 6, height: 6)
                        }
                        Text("APPLE HEALTH")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(healthService.isAvailable ? Theme.textPrimary : Theme.textSecondary)
                            .tracking(0.8)
                            .lineLimit(1)
                    }
                    Text(healthService.isAvailable ? syncStatusText : AppLanguageManager.shared.localized("Apple Health is unavailable on this device."))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(healthService.isAvailable ? Theme.textSecondary : Theme.textMuted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)

                Spacer(minLength: 6)

                if healthService.isAvailable {
                    Button(action: triggerQuickSync) {
                        HStack(spacing: 5) {
                            if healthService.isSyncing || isRequestingSync {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(.white)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 12, weight: .bold))
                                Text("Sync")
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                            }
                        }
                    }
                    .buttonStyle(TavernMossButtonStyle(colors: [Theme.mossBright, Theme.mossDark], accent: Theme.kingdomGold, verticalPadding: 10))
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(healthService.isSyncing || isRequestingSync)
                } else {
                    Text("UNAVAILABLE")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.royalObsidian.opacity(0.75))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

            if let err = healthService.lastErrorMessage, !err.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.warning)
                    Text(LocalizedStringKey(err))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.warning)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        healthService.lastErrorMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.textMuted)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss error")
                }
                .padding(.top, 2)
            }
        }
        .tavernCard(cornerRadius: 16, padding: 12, accentColor: Theme.mossBright, showMoss: true)
    }

    private func triggerQuickSync() {
        guard !isRequestingSync && !healthService.isSyncing else { return }
        isRequestingSync = true
        healthService.lastErrorMessage = nil
        Task {
            defer { isRequestingSync = false }
            do {
                if !healthService.isAuthorized {
                    try await healthService.requestAuthorization()
                }
                guard healthService.isAuthorized else { return }
                let res = try await healthService.syncHealthData(since: char.lastHealthSyncDate)
                let confirmed = await FirebaseService.shared.handleHealthSync(result: res)
                await MainActor.run {
                    if confirmed.didFailServerSync {
                        healthService.lastErrorMessage = FirebaseService.shared.lastActionError
                            ?? AppLanguageManager.shared.localized("Couldn't save Health rewards. Check your connection and retry.")
                        HapticManager.warning()
                        FitRPGAudioEngine.shared.play(.uiErrorSoft)
                    } else {
                        recentResult = confirmed
                        HapticManager.success()
                        FitRPGAudioEngine.shared.play(.uiQuestClaim)
                        ASCIIBackgroundEventBus.shared.triggerBurst(.celebration, intensity: 1.6)
                    }
                }
            } catch {
                let nsError = error as NSError
                if nsError.domain == "HealthKit" && nsError.code == 3 { return }
                await MainActor.run {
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
}

// MARK: - Daily Quests Section
struct DailyQuestsSection: View {
    let quests: [DailyQuest]
    let character: Character
    @ObservedObject private var questStore = DailyQuestStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var resetLabel: String {
        let secs = Int(DailyQuestEngine.secondsUntilReset)
        let h = secs / 3600
        let m = (secs % 3600) / 60
        if AppLanguageManager.shared.selectedOption.languageCode == "ru" {
            return "\(h)ч \(m)м"
        }
        return "\(h)h \(m)m"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: "scroll.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.kingdomGoldBright)
                    Text("TAVERN BOUNTIES")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                        .tracking(1)
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textMuted)
                    Text(AppLanguageManager.shared.localizedFormat("RESETS IN %@", resetLabel))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.tavernWoodDark.opacity(0.9))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
            }
            .padding(.horizontal)

            VStack(spacing: 10) {
                ForEach(Array(quests.enumerated()), id: \.element.id) { idx, quest in
                    let progress = questStore.progress(for: quest)
                    let value = questStore.currentValue(for: quest)
                    let claimed = questStore.isClaimed(quest.id, character: character)
                    DailyQuestCard(
                        quest: quest,
                        currentValue: value,
                        progress: progress,
                        isClaimed: claimed
                    ) {
                        var didClaim = false
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            didClaim = questStore.claimReward(for: quest)
                        }
                        if didClaim {
                            HapticManager.success()
                            FitRPGAudioEngine.shared.play(.uiQuestClaim)
                            ASCIIBackgroundEventBus.shared.triggerBurst(.celebration, intensity: 1.6)
                        }
                    }
                    .uberEntrance(index: 4 + idx)
                    .uberScrollDepth()
                }

                // All-Quests Bonus Chest Card
                DailyBonusChestCard(
                    quests: quests,
                    canClaim: questStore.canClaimAllQuestsBonusChest(quests: quests),
                    isClaimed: questStore.isAllQuestsBonusClaimed(),
                    claimedCount: quests.filter { questStore.isClaimed($0.id, character: character) }.count,
                    totalCount: quests.count
                ) {
                    var didClaim = false
                    withAnimation(reduceMotion ? nil : Theme.Motion.celebration) {
                        didClaim = questStore.claimAllQuestsBonusChest(quests: quests)
                    }
                    if didClaim {
                        HapticManager.success()
                        FitRPGAudioEngine.shared.play(.uiQuestClaim)
                        ASCIIBackgroundEventBus.shared.triggerBurst(.celebration, intensity: 1.6)
                    }
                }
                .uberEntrance(index: 7)
                .uberScrollDepth()
            }
            .padding(.horizontal)
        }
        .onAppear {
            questStore.rolloverIfNeeded()
        }
    }
}

private struct DailyBonusChestCard: View {
    let quests: [DailyQuest]
    let canClaim: Bool
    let isClaimed: Bool
    let claimedCount: Int
    let totalCount: Int
    let onClaim: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if canClaim {
                    Circle()
                        .fill(Theme.kingdomGold.opacity(0.24))
                        .frame(width: 52, height: 52)
                }
                Image(isClaimed ? "chest_open" : "chest_closed")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 46, height: 46)
                    .rotationEffect(.degrees(canClaim ? -4 : 0))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("ROYAL BOUNTY CHEST")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(isClaimed ? Theme.success : Theme.kingdomGoldBright)
                Group {
                    if isClaimed {
                        Text("Bonus Chest claimed today!")
                    } else {
                        Text("Claim all \(totalCount) missions (\(claimedCount)/\(totalCount)) · +250 XP · +100g")
                    }
                }
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
            }

            Spacer(minLength: 6)

            if canClaim {
                Button(action: onClaim) {
                    Text("OPEN")
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 10))
                .frame(minWidth: 88, minHeight: 44)
                .fixedSize(horizontal: true, vertical: false)
            } else if isClaimed {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.success)
                    .symbolEffect(.bounce.down, value: isClaimed)
            } else {
                Text("\(claimedCount)/\(totalCount)")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.textMuted)
                    .monospacedDigit()
            }
        }
        .royalCard(cornerRadius: 16, padding: 13, accentColor: canClaim ? Theme.kingdomGoldBright : Theme.kingdomGold)
        .overlay {
            if canClaim {
                RoyalSheenOverlay(cornerRadius: 16, ambientPeriodSeconds: 2.8)
            }
        }
    }
}

// MARK: - Daily Quest Card
struct DailyQuestCard: View {
    let quest: DailyQuest
    let currentValue: Int
    let progress: Double
    let isClaimed: Bool
    let onClaim: () -> Void

    private var isComplete: Bool { progress >= 1.0 }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(quest.iconColor.opacity(isComplete ? 0.24 : 0.14))
                    .frame(width: 46, height: 46)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(quest.iconColor.opacity(isComplete ? 0.7 : 0.3), lineWidth: 1.4)
                    )
                if isClaimed {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.success)
                        .symbolEffect(.bounce.down, value: isClaimed)
                } else {
                    Image(systemName: quest.icon)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(quest.iconColor)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(LocalizedStringKey(quest.title))
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(isClaimed ? Theme.textSecondary : Theme.textPrimary)
                        .strikethrough(isClaimed, color: Theme.textMuted)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("\(min(currentValue, quest.targetCount))/\(quest.targetCount)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(isComplete ? Theme.success : Theme.textMuted)
                        .monospacedDigit()
                }

                Text(LocalizedStringKey(quest.description))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)

                RPGAnimatedProgressBar(
                    progress: progress,
                    colors: isComplete ? [Theme.success, Color(hex: "34D399")] : [quest.iconColor, quest.iconColor.opacity(0.65)],
                    height: 5
                )
            }

            if isComplete && !isClaimed {
                Button(action: onClaim) {
                    Text("CLAIM")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 9))
                .frame(minWidth: 88, minHeight: 44)
                .fixedSize(horizontal: true, vertical: false)
            } else {
                VStack(alignment: .trailing, spacing: 4) {
                    (isClaimed ? Text("DONE") : Text("+\(quest.xpReward) XP"))
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(isClaimed ? Theme.success : Theme.info)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background((isClaimed ? Theme.success : Theme.info).opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    if !isClaimed && quest.goldReward > 0 {
                        Text("+\(quest.goldReward)\(AppLanguageManager.shared.selectedOption.languageCode == "ru" ? "з" : "g")")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Theme.kingdomGold.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
        }
        .tavernCard(
            cornerRadius: 16,
            padding: 13,
            accentColor: isComplete ? (isClaimed ? Theme.success : Theme.kingdomGold) : quest.iconColor,
            showMoss: isComplete && !isClaimed
        )
    }
}

// MARK: - Dungeon Entry Card
struct DungeonEntryCard: View {
    let char: Character

    var body: some View {
        Button(action: {
            HapticManager.medium()
            NotificationCenter.default.post(name: NSNotification.Name("ShowDungeonRun"), object: nil)
        }) {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Theme.danger.opacity(0.24))
                        .frame(width: 52, height: 52)
                        .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.4), lineWidth: 1.2))
                    Image(systemName: "flame.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.danger)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("DUNGEON RUN")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .tracking(0.6)
                    Text("3 Waves · Endless Combat · Gear Loot Drops")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(Theme.kingdomGoldBright)
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 18)
            .background(
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: "7B1717"), Color(hex: "4A1111"), Color(hex: "250B0B")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    WeatheredWoodTextureOverlay()
                        .opacity(0.35)
                }
            )
            .overlay(alignment: .topTrailing) {
                TavernMossDrapeOverlay()
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.kingdomGold.opacity(0.55), lineWidth: 1.5)
            )
            .uberSheen(cornerRadius: 20, color: Theme.danger, period: 5.0)
            .shadow(color: Theme.danger.opacity(0.32), radius: 12, y: 5)
        }
        .buttonStyle(TactileButtonStyle(shedMossOnPress: true))
    }
}

// MARK: - Custom Bottom Nav Bar
struct CustomBottomNavBar: View {
    @Binding var currentTab: Int
    let activeColor: Color
    @Namespace private var activeTabNamespace

    private var isWildTavernBiome: Bool {
        currentTab == 0 || currentTab == 1
    }

    var body: some View {
        HStack(spacing: 4) {
            NavBarItem(icon: "house.fill", label: "HOME", tab: 0, currentTab: $currentTab, color: activeColor, namespace: activeTabNamespace)
            NavBarItem(icon: "figure.strengthtraining.traditional", label: "TRAIN", tab: 1, currentTab: $currentTab, color: activeColor, namespace: activeTabNamespace)
            NavBarItem(icon: "bolt.shield.fill", label: "ARENA", tab: 2, currentTab: $currentTab, color: activeColor, namespace: activeTabNamespace)
            NavBarItem(icon: "shield.lefthalf.filled", label: "CLAN", tab: 3, currentTab: $currentTab, color: activeColor, namespace: activeTabNamespace)
            NavBarItem(icon: "flame.fill", label: "RAIDS", tab: 4, currentTab: $currentTab, color: activeColor, namespace: activeTabNamespace)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .obsidianCard(
            cornerRadius: 26,
            padding: 0,
            accentColor: isWildTavernBiome ? Theme.mossBright : Theme.kingdomGold,
            biome: isWildTavernBiome ? .tavernMoss : .royalKingdom,
            showMoss: isWildTavernBiome
        )
        .animation(Theme.Motion.snappy, value: currentTab)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .readableContainer(maxWidth: 560)
    }
}

struct NavBarItem: View {
    let icon: String
    let label: String
    let tab: Int
    @Binding var currentTab: Int
    let color: Color
    let namespace: Namespace.ID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSelected: Bool { currentTab == tab }

    var body: some View {
        Button(action: {
            HapticManager.selection()
            if currentTab != tab {
                FitRPGAudioEngine.shared.play(.uiTabSwitch)
            }
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                currentTab = tab
            }
        }) {
            VStack(spacing: 3) {
                RPGTabGlyphView(tabIndex: tab, isSelected: isSelected, size: 22)
                    .scaleEffect(isSelected ? 1.12 : 0.96)
                    .shadow(color: isSelected ? Theme.kingdomGoldBright.opacity(0.45) : .clear, radius: 5)

                Text(LocalizedStringKey(label))
                    .font(.system(size: 9.5, weight: .black, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .foregroundStyle(isSelected ? Theme.kingdomGoldBright : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(color.opacity(0.18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Theme.kingdomGold.opacity(0.48), lineWidth: 1)
                        )
                        .matchedGeometryEffect(id: "activeTabBackground", in: namespace)
                }
            }
        }
        .buttonStyle(TactileButtonStyle(shedMossOnPress: tab == 0 || tab == 1))
        .accessibilityLabel(LocalizedStringKey(label))
    }
}

// MARK: - Class Switcher Panel
struct ClassSwitcherPanel: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Binding var toastMessage: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var toastDismissTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("ACTIVE HERO CLASS")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .tracking(1.4)
            }
            .padding(.horizontal)

            HStack(spacing: 8) {
                ForEach(CharacterClass.allCases) { charClass in
                    let isSelected = firebaseService.currentCharacter?.selectedClass == charClass
                    let prog = firebaseService.currentCharacter?.progressions[charClass.rawValue]
                    let lvl = prog?.level ?? 1

                    Button(action: {
                        guard let char = firebaseService.currentCharacter,
                              char.selectedClass != charClass else { return }
                        HapticManager.success()
                        let successMsg = AppLanguageManager.shared.localizedFormat("Switched to %@!", charClass.localizedName)
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            toastMessage = successMsg
                        }
                        toastDismissTask?.cancel()
                        toastDismissTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.6))
                            guard !Task.isCancelled else { return }
                            if toastMessage == successMsg {
                                withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                                    toastMessage = nil
                                }
                            }
                        }
                        firebaseService.switchPrimaryClass(charClass) { ok, err in
                            guard !ok else { return }
                            HapticManager.warning()
                            let errMsg = err ?? AppLanguageManager.shared.localized("Couldn't switch class. Try again.")
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                toastMessage = errMsg
                            }
                            toastDismissTask?.cancel()
                            toastDismissTask = Task { @MainActor in
                                try? await Task.sleep(for: .seconds(2.2))
                                guard !Task.isCancelled else { return }
                                if toastMessage == errMsg {
                                    withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                                        toastMessage = nil
                                    }
                                }
                            }
                        }
                    }) {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .fill(charClass.themeColor.opacity(isSelected ? 0.25 : 0.12))
                                    .frame(width: 40, height: 40)

                                CharacterClassGlyph(charClass: charClass, size: 17)
                            }

                            VStack(spacing: 2) {
                                Text(LocalizedStringKey(charClass.rawValue.uppercased()))
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)

                                Text("\(AppLanguageManager.shared.localized("LVL")) \(lvl)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isSelected ? Theme.kingdomGoldBright : Theme.textMuted)
                            }
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .tavernCard(
                            cornerRadius: 14,
                            padding: 4,
                            accentColor: isSelected ? charClass.themeColor : nil,
                            showMoss: isSelected
                        )
                        .scaleEffect(isSelected ? 1.02 : 0.98)
                    }
                    .buttonStyle(TactileButtonStyle(shedMossOnPress: true))
                }
            }
            .padding(.horizontal)
        }
    }
}

struct MainHubView_Previews: PreviewProvider {
    static var previews: some View {
        MainHubView()
    }
}
