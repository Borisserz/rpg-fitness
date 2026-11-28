import SwiftUI

struct MainHubView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @ObservedObject var multiplayerService = MultiplayerService.shared
    @State private var currentTab: Int = 0
    @State private var showClassSelection: Bool = false
    @State private var showProfile: Bool = false
    @State private var toastMessage: String? = nil
    @State private var showDungeonRun: Bool = false
    @State private var showNotifications: Bool = false
    @State private var showTeamLobby: Bool = false

    var body: some View {
        NavigationStack {
            ZStack {
                switch currentTab {
                case 0:
                    AnimatedBackgroundView(backgroundType: .tavern)
                case 1:
                    AnimatedBackgroundView(backgroundType: .trainingRuins)
                case 2:
                    AnimatedBackgroundView(backgroundType: .arena)
                case 3:
                    AnimatedBackgroundView(backgroundType: .clanHall)
                case 4:
                    AnimatedBackgroundView(backgroundType: .mountain)
                default:
                    AnimatedBackgroundView(backgroundType: .general)
                }
                
                if firebaseService.currentCharacter == nil {
                    ClassSelectionView {
                        showClassSelection = false
                    }
                } else {
                    ZStack(alignment: .bottom) {
                        // Main Tab Views
                        ZStack {
                            switch currentTab {
                            case 0:
                                HomeDashboardView(showClassSelection: $showClassSelection, showProfile: $showProfile, toastMessage: $toastMessage, showNotifications: $showNotifications)
                            case 1:
                                TrainingSelectionView()
                            case 2:
                                BattleArenaView()
                            case 3:
                                ClanDashboardView(currentTab: $currentTab)
                            case 4:
                                WorldBossDashboardView(currentTab: $currentTab)
                            default:
                                HomeDashboardView(showClassSelection: $showClassSelection, showProfile: $showProfile, toastMessage: $toastMessage, showNotifications: $showNotifications)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        
                        // Custom Bottom Nav Bar
                        CustomBottomNavBar(currentTab: $currentTab, activeColor: firebaseService.currentCharacter?.selectedClass.themeColor ?? Theme.primary)
                    }
                }
                
                // Floating Toast Notification
                if let msg = toastMessage {
                    VStack {
                        FloatingToastView(message: msg)
                            .padding(.top, 40)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(100)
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
                if let duelTicket = MultiplayerService.shared.incomingDuel {
                    Color.black.opacity(0.82).ignoresSafeArea()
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
                                    .foregroundColor(duelTicket.playerClass.themeColor)
                            }
                        }
                        .overlay(Circle().stroke(duelTicket.playerClass.themeColor, lineWidth: 3))
                        .glow(color: duelTicket.playerClass.themeColor, radius: 14)

                        VStack(spacing: 6) {
                            Text("DUEL CHALLENGE")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundColor(duelTicket.playerClass.themeColor)
                                .tracking(2.5)
                            Text("\(duelTicket.playerName) challenges you!")
                                .font(.system(.title3, design: .rounded).weight(.black))
                                .foregroundColor(Theme.textPrimary)
                                .multilineTextAlignment(.center)
                            Text("\(duelTicket.playerClass.rawValue) · Level \(duelTicket.playerLevel)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                        }

                        HStack(spacing: 14) {
                            Button("Decline") {
                                MultiplayerService.shared.declineDuel(duelTicket)
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger))

                            Button("Accept Duel!") {
                                MultiplayerService.shared.acceptDuel(duelTicket)
                                currentTab = 2
                            }
                            .buttonStyle(RPGPrimaryButtonStyle(colors: [Theme.success, Color(hex: "059669")]))
                        }
                    }
                    .obsidianCard(cornerRadius: 24, padding: 26, accentColor: duelTicket.playerClass.themeColor)
                    .padding(.horizontal, 22)
                    .zIndex(201)
                    .transition(.scale.combined(with: .opacity))
                }

                // Incoming 3v3 Team Invite Overlay
                if let teamTicket = multiplayerService.incomingTeamInvite {
                    Color.black.opacity(0.82).ignoresSafeArea()
                        .zIndex(202)

                    VStack(spacing: 20) {
                        ZStack {
                            Circle()
                                .fill(teamTicket.playerClass.themeColor.opacity(0.2))
                                .frame(width: 80, height: 80)
                            Image(systemName: "person.3.fill")
                                .font(.system(size: 30))
                                .foregroundColor(teamTicket.playerClass.themeColor)
                        }
                        .glow(color: teamTicket.playerClass.themeColor, radius: 12)

                        VStack(spacing: 6) {
                            Text("3V3 TEAM INVITE")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundColor(Theme.warning)
                                .tracking(2.5)
                            Text("\(teamTicket.playerName) wants you on their team!")
                                .font(.system(.title3, design: .rounded).weight(.black))
                                .foregroundColor(Theme.textPrimary)
                                .multilineTextAlignment(.center)
                            Text("\(teamTicket.playerClass.rawValue) · Level \(teamTicket.playerLevel)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                        }

                        HStack(spacing: 14) {
                            Button("Decline") {
                                withAnimation(.spring()) {
                                    multiplayerService.declineTeamInvite(teamTicket)
                                }
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger))

                            Button("Join Team!") {
                                multiplayerService.acceptTeamInvite(teamTicket)
                                currentTab = 2
                            }
                            .buttonStyle(RPGPrimaryButtonStyle(colors: [Theme.success, Color(hex: "059669")]))
                        }
                    }
                    .obsidianCard(cornerRadius: 24, padding: 26, accentColor: teamTicket.playerClass.themeColor)
                    .padding(.horizontal, 22)
                    .zIndex(203)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .hideNavigationBar()
            .sheet(isPresented: $showClassSelection) {
                ClassSelectionView {
                    showClassSelection = false
                }
            }
            .sheet(isPresented: $showProfile) {
                if let char = firebaseService.currentCharacter {
                    PlayerProfileView(character: char)
                }
            }
            .sheet(isPresented: $showNotifications) {
                NotificationCenterView()
            }
            .task {
                // Try to set up listeners immediately; if character isn't loaded yet,
                // onChange below will retry when it becomes available.
                MultiplayerService.shared.listenForIncomingDuels()
                if let uid = firebaseService.currentCharacter?.id {
                    NotificationManager.shared.listenForInAppNotifications(userId: uid)
                }
            }
            .onChange(of: firebaseService.currentCharacter?.id) { newId in
                if let uid = newId {
                    NotificationManager.shared.listenForInAppNotifications(userId: uid)
                    // Re-setup incoming duel/team listeners now that we have a valid UID.
                    // This handles the timing race where character loads after .task runs.
                    MultiplayerService.shared.listenForIncomingDuels()
                } else {
                    NotificationManager.shared.stopListening()
                }
            }
            // Deep-link navigation from notification taps
            .onReceive(NotificationManager.shared.$pendingDeepLink) { link in
                guard let link = link else { return }
                switch link {
                case "duel", "arena":
                    currentTab = 2  // Battle Arena tab
                case "friends":
                    currentTab = 0  // Home tab (Friends sheet opens from there)
                default:
                    break
                }
                NotificationManager.shared.pendingDeepLink = nil
            }
            // Auto-switch to Battle Arena when friend countdown finishes
            .onChange(of: multiplayerService.friendDuelCountdown) { newVal in
                if newVal == nil && multiplayerService.activeBattle != nil {
                    withAnimation { currentTab = 2 }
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

// MARK: - Friend Duel Countdown Overlay
struct FriendDuelCountdownOverlay: View {
    let countdown: Int
    @State private var ringProgress: CGFloat = 1.0
    @State private var pulse: Bool = false

    var body: some View {
        VStack(spacing: 32) {
            // Crossed-swords badge
            ZStack {
                Circle()
                    .fill(Color.red.opacity(0.12))
                    .frame(width: 100, height: 100)
                    .scaleEffect(pulse ? 1.15 : 1.0)
                    .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: pulse)

                Circle()
                    .trim(from: 0, to: ringProgress)
                    .stroke(
                        LinearGradient(colors: [Color.red, Color.orange],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.8), value: ringProgress)

                Image(systemName: "figure.fencing")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(colors: [Color.orange, Color.red],
                                       startPoint: .top, endPoint: .bottom)
                    )
            }

            VStack(spacing: 10) {
                Text("BATTLE BEGINS IN")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
                    .tracking(4)

                // Countdown number with glow
                ZStack {
                    Text(countdown > 0 ? "\(countdown)" : "FIGHT!")
                        .font(.system(size: countdown > 0 ? 88 : 52, weight: .black, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(colors: [Color.orange, Color.red],
                                           startPoint: .top, endPoint: .bottom)
                        )
                        .shadow(color: Color.orange.opacity(0.6), radius: 20)
                        .shadow(color: Color.red.opacity(0.4), radius: 40)
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: countdown)
                }
                .frame(height: 110)
            }

            Text("Prepare for combat!")
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.textSecondary.opacity(0.7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            pulse = true
            ringProgress = 0.0
        }
        .onChange(of: countdown) { _ in
            withAnimation(.easeInOut(duration: 0.9)) {
                ringProgress = countdown > 0 ? CGFloat(countdown) / 3.0 : 0
            }
        }
    }
}

// Floating Toast View for class changes
struct FloatingToastView: View {
    let message: String
    
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(Theme.success)
            Text(message)
                .font(.system(.caption, design: .monospaced))
                .fontWeight(.bold)
                .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.85))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Theme.success.opacity(0.4), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.3), radius: 6, x: 0, y: 3)
    }
}

// 1. Home Dashboard panel
struct HomeDashboardView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Binding var showClassSelection: Bool
    @Binding var showProfile: Bool
    @Binding var toastMessage: String?
    @Binding var showNotifications: Bool
    @State private var showArmoryShop: Bool = false
    @State private var armoryInitialSlot: EquipmentSlot = .weapon
    @State private var questsAnimated: Bool = false
    @State private var showFriends: Bool = false

    private var character: Character? { firebaseService.currentCharacter }

    private var equippedWeapon: EquipmentItem? {
        guard let char = character else { return nil }
        if let id = char.equippedWeaponId { return EquipmentItem.findWeapon(by: id) }
        return EquipmentItem.starterWeapons[char.selectedClass]
    }

    private var equippedArmor: EquipmentItem? {
        guard let char = character else { return nil }
        if let id = char.equippedArmorId { return EquipmentItem.findArmor(by: id) }
        return EquipmentItem.starterArmors[char.selectedClass]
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
                        onShop: { showArmoryShop = true },
                        onSwitchClass: { showClassSelection = true },
                        onFriends: { showFriends = true }
                    )

                    HeroCard(
                        char: char,
                        equippedWeapon: equippedWeapon,
                        equippedArmor: equippedArmor,
                        equippedRing: equippedRing,
                        equippedAmulet: equippedAmulet,
                        onWeaponTap:  { armoryInitialSlot = .weapon;  showArmoryShop = true },
                        onArmorTap:   { armoryInitialSlot = .armor;   showArmoryShop = true },
                        onRingTap:    { armoryInitialSlot = .ring;    showArmoryShop = true },
                        onAmuletTap:  { armoryInitialSlot = .amulet;  showArmoryShop = true }
                    )
                    .padding(.horizontal)
                    .padding(.top, 14)

                    ClassSwitcherPanel(toastMessage: $toastMessage)
                        .padding(.top, 14)

                    DailyQuestsSection(
                        quests: dailyQuests,
                        character: char,
                        animated: questsAnimated
                    )
                    .padding(.top, 18)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            withAnimation { questsAnimated = true }
                        }
                    }

                    DungeonEntryCard(char: char)
                        .padding(.horizontal)
                        .padding(.top, 18)

                    Color.clear.frame(height: 110)
                }
            }
        }
        .sheet(isPresented: $showArmoryShop) {
            ArmoryShopView(initialSlot: armoryInitialSlot)
        }
        .sheet(isPresented: $showFriends) {
            FriendsView()
                .environmentObject(FirebaseService.shared)
                .environmentObject(MultiplayerService.shared)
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
        HStack(spacing: 8) {
            Button(action: { showProfile = true }) {
                HStack(spacing: 10) {
                    ZStack {
                        if let avatar = char.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                            Image(platformImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 42, height: 42)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: char.selectedClass.iconName)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(char.selectedClass.themeColor)
                                .frame(width: 42, height: 42)
                                .background(Theme.cardSurface)
                                .clipShape(Circle())
                        }
                    }
                    .overlay(Circle().stroke(char.selectedClass.themeColor.opacity(0.85), lineWidth: 2))
                    .glow(color: char.selectedClass.themeColor.opacity(0.35), radius: 7)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("LV \(char.level) · \(char.selectedClass.rawValue.uppercased())")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .foregroundColor(char.selectedClass.themeColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Text(char.username)
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        RPGAnimatedProgressBar(
                            progress: Double(char.xp) / Double(max(1, char.xpForNextLevel)),
                            colors: char.selectedClass.gradientColors,
                            height: 4
                        )
                        .frame(width: 88)
                    }
                }
            }
            .buttonStyle(TactileButtonStyle())
            .layoutPriority(1)

            Spacer(minLength: 4)

            HStack(spacing: 5) {
                Image(systemName: "dollarsign.circle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.goldBright)
                Text("\(char.gold)")
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(ObsidianSurfaceBackground(cornerRadius: 12, accentColor: Theme.gold, opacity: 0.90))
            .fixedSize(horizontal: true, vertical: false)

            navIconButton(systemName: "bell.fill", color: Theme.textPrimary, showDot: hasUnread) {
                showNotifications = true
            }
            navIconButton(systemName: "person.2.fill", color: Theme.cyan, showDot: false) {
                onFriends()
            }
            navIconButton(systemName: "bag.fill", color: Theme.gold, showDot: false) {
                onShop()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    @ViewBuilder
    private func navIconButton(systemName: String, color: Color, showDot: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(color)
                .frame(width: 34, height: 34)
                .background(
                    Circle()
                        .fill(Theme.cardSurface.opacity(0.90))
                        .overlay(Circle().stroke(Color.white.opacity(0.14), lineWidth: 1))
                )
                .overlay(alignment: .topTrailing) {
                    if showDot {
                        Circle()
                            .fill(Theme.danger)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().stroke(Theme.background, lineWidth: 1.5))
                            .offset(x: 1, y: -1)
                    }
                }
        }
        .buttonStyle(TactileButtonStyle())
    }
}

// MARK: - Hero Card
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
            HStack(alignment: .center, spacing: 16) {
                // Avatar with animated energy halo ring
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 4.5)
                        .frame(width: 86, height: 86)
                    Circle()
                        .trim(from: 0, to: energyProgress)
                        .stroke(
                            AngularGradient(
                                colors: char.selectedClass.gradientColors + [char.selectedClass.themeColor.opacity(0.4)],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                        )
                        .frame(width: 86, height: 86)
                        .rotationEffect(.degrees(-90))
                        .glow(color: char.selectedClass.themeColor.opacity(0.55), radius: 6)

                    ZStack {
                        if let avatar = char.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                            Image(platformImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 74, height: 74)
                                .clipShape(Circle())
                        } else {
                            Circle()
                                .fill(char.selectedClass.themeColor.opacity(0.16))
                                .frame(width: 74, height: 74)
                            Image(systemName: char.selectedClass.iconName)
                                .font(.system(size: 30, weight: .bold))
                                .foregroundColor(char.selectedClass.themeColor)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: char.selectedClass.iconName)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(char.selectedClass.themeColor))
                            .overlay(Circle().stroke(Theme.cardBackground, lineWidth: 2))
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("COMBAT POWER")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                                .tracking(1.1)
                            Text("\(char.combatPower)")
                                .font(.system(size: 31, weight: .black, design: .rounded))
                                .foregroundColor(Theme.textPrimary)
                                .contentTransition(.numericText())
                                .glow(color: char.selectedClass.themeColor.opacity(0.28), radius: 5)
                        }

                        Spacer()

                        if char.statPoints > 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9, weight: .bold))
                                Text("+\(char.statPoints) PTS")
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                            }
                            .foregroundColor(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Theme.goldBright)
                            .clipShape(Capsule())
                            .glow(color: Theme.gold.opacity(0.5), radius: 5)
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("EXPERIENCE")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textMuted)
                            Spacer()
                            Text("\(char.xp) / \(char.xpForNextLevel)")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                        }

                        RPGAnimatedProgressBar(
                            progress: xpProgress,
                            colors: char.selectedClass.gradientColors,
                            height: 6
                        )

                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("ENERGY \(char.energy)/\(char.maxEnergy)")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                        }
                        .foregroundColor(char.selectedClass.themeColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(char.selectedClass.themeColor.opacity(0.14))
                        .clipShape(Capsule())
                    }
                }
            }
            .padding(16)

            Divider().background(Theme.border).padding(.horizontal, 14)

            // Gear strip
            HStack(spacing: 0) {
                GearSlotStrip(slot: "WEAPON", item: equippedWeapon, fallbackIcon: char.selectedClass.iconName,
                              accentColor: char.selectedClass.themeColor, action: onWeaponTap)
                    .frame(maxWidth: .infinity)

                Rectangle().fill(Theme.border).frame(width: 1, height: 50)

                GearSlotStrip(slot: "ARMOR", item: equippedArmor, fallbackIcon: "shield.fill",
                              accentColor: Theme.textSecondary, action: onArmorTap)
                    .frame(maxWidth: .infinity)

                Rectangle().fill(Theme.border).frame(width: 1, height: 50)

                GearSlotStrip(slot: "RING", item: equippedRing, fallbackIcon: "circle.dotted",
                              accentColor: equippedRing?.rarity.color ?? Theme.textMuted,
                              action: onRingTap)
                    .frame(maxWidth: .infinity)

                Rectangle().fill(Theme.border).frame(width: 1, height: 50)

                GearSlotStrip(slot: "AMULET", item: equippedAmulet, fallbackIcon: "sparkles",
                              accentColor: equippedAmulet?.rarity.color ?? Theme.textMuted,
                              action: onAmuletTap)
                    .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 11)
        }
        .background(ObsidianSurfaceBackground(cornerRadius: 22, accentColor: char.selectedClass.themeColor, opacity: 0.90))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .dndBorder(color: char.selectedClass.themeColor.opacity(0.65), length: 18, lineWidth: 1.8)
        .tilt(maxAngle: 10)
    }
}

// MARK: - Gear Slot Strip
struct GearSlotStrip: View {
    let slot: String
    let item: EquipmentItem?
    let fallbackIcon: String
    let accentColor: Color
    let action: () -> Void

    @State private var isPulsing = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    // Pulsing ring for empty slot
                    if item == nil {
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(accentColor.opacity(isPulsing ? 0.5 : 0.15), lineWidth: isPulsing ? 2 : 1)
                            .frame(width: 40, height: 40)
                            .scaleEffect(isPulsing ? 1.08 : 1.0)
                            .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: isPulsing)
                    }

                    if let item = item {
                        ItemIconView(item: item, fallbackIcon: "questionmark")
                            .frame(width: 40, height: 40)
                            .foregroundColor(item.rarity.color)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(item.rarity.color, lineWidth: 1.5)
                                    .opacity(0.6)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(accentColor.opacity(0.07))
                            .frame(width: 40, height: 40)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(accentColor, lineWidth: 0.5)
                                    .opacity(0)
                            )
                        
                        // "+" icon for empty slots
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .light))
                            .foregroundColor(accentColor.opacity(0.4))
                    }
                }
                .glow(color: (item?.rarity.color ?? Color.clear).opacity(0.35), radius: 5)

                Text(slot)
                    .font(.system(size: 7, weight: .black, design: .monospaced))
                    .foregroundColor(item != nil ? Theme.textSecondary : Theme.textMuted)

                if let item = item {
                    Text(item.name)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(item.rarity.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text("EMPTY")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(accentColor.opacity(0.4))
                }
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(TactileButtonStyle())
        .onAppear {
            if item == nil {
                isPulsing = true
            }
        }
        .onChange(of: item?.id) { _, _ in
            isPulsing = (item == nil)
        }
    }
}

// MARK: - Daily Quests Section
struct DailyQuestsSection: View {
    let quests: [DailyQuest]
    let character: Character
    let animated: Bool
    @ObservedObject private var questStore = DailyQuestStore.shared

    private var resetLabel: String {
        let secs = Int(DailyQuestEngine.secondsUntilReset)
        let h = secs / 3600
        let m = (secs % 3600) / 60
        return "\(h)h \(m)m"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: "target")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Theme.warning)
                    Text("DAILY MISSIONS")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(Theme.textPrimary)
                        .tracking(1)
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Theme.textMuted)
                    Text("RESETS IN \(resetLabel)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Theme.cardSurface.opacity(0.85))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
            }
            .padding(.horizontal)

            VStack(spacing: 10) {
                ForEach(Array(quests.enumerated()), id: \.element.id) { idx, quest in
                    let progress = questStore.progress(for: quest)
                    let value = questStore.currentValue(for: quest)
                    let claimed = questStore.isClaimed(quest.id)
                    DailyQuestCard(
                        quest: quest,
                        currentValue: value,
                        progress: progress,
                        isClaimed: claimed,
                        index: idx,
                        animated: animated
                    ) {
                        HapticManager.success()
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) {
                            _ = questStore.claimReward(for: quest)
                        }
                    }
                }
            }
            .padding(.horizontal)

            let completedCount = quests.filter { questStore.progress(for: $0) >= 1.0 }.count
            if completedCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.success)
                    Text("\(completedCount)/\(quests.count) COMPLETED TODAY")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundColor(Theme.success)
                }
                .padding(.horizontal)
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
    let index: Int
    let animated: Bool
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
                        .foregroundColor(Theme.success)
                        .glow(color: Theme.success.opacity(0.5), radius: 5)
                } else {
                    Image(systemName: quest.icon)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(quest.iconColor)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(quest.title)
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundColor(isClaimed ? Theme.textSecondary : Theme.textPrimary)
                        .strikethrough(isClaimed, color: Theme.textMuted)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("\(min(currentValue, quest.targetCount))/\(quest.targetCount)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(isComplete ? Theme.success : Theme.textMuted)
                }

                Text(quest.description)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)

                RPGAnimatedProgressBar(
                    progress: animated ? progress : 0,
                    colors: isComplete ? [Theme.success, Color(hex: "34D399")] : [quest.iconColor, quest.iconColor.opacity(0.65)],
                    height: 5
                )
            }

            if isComplete && !isClaimed {
                Button(action: onClaim) {
                    Text("CLAIM")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(.black)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(
                            LinearGradient(colors: [Theme.goldBright, Theme.gold], startPoint: .top, endPoint: .bottom)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .glow(color: Theme.gold.opacity(0.65), radius: 7)
                }
                .buttonStyle(TactileButtonStyle())
            } else {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(isClaimed ? "DONE" : "+\(quest.xpReward) XP")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundColor(isClaimed ? Theme.success : Theme.info)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background((isClaimed ? Theme.success : Theme.info).opacity(0.14))
                        .cornerRadius(6)
                    if !isClaimed && quest.goldReward > 0 {
                        Text("+\(quest.goldReward)g")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .foregroundColor(Theme.gold)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Theme.gold.opacity(0.14))
                            .cornerRadius(6)
                    }
                }
            }
        }
        .obsidianCard(cornerRadius: 16, padding: 13, accentColor: isComplete ? (isClaimed ? Theme.success : Theme.gold) : nil)
        .dndBorder(color: (isComplete ? Theme.gold : quest.iconColor).opacity(isComplete ? 0.6 : 0.2), length: 10, lineWidth: 1.1)
        .scaleEffect(animated ? 1 : 0.95)
        .opacity(animated ? 1 : 0)
        .animation(.spring(response: 0.45, dampingFraction: 0.8).delay(Double(index) * 0.07), value: animated)
    }
}

// MARK: - Dungeon Entry Card
struct DungeonEntryCard: View {
    let char: Character
    @State private var pulse = false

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
                        .scaleEffect(pulse ? 1.18 : 1.0)
                        .opacity(pulse ? 0.25 : 0.14)
                        .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: pulse)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(Theme.danger)
                        .glow(color: Theme.danger.opacity(0.7), radius: 8)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("DUNGEON RUN")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .tracking(0.6)
                    Text("3 Waves · Endless Combat · Gear Loot Drops")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundColor(.white.opacity(0.75))
                }

                Spacer()

                Image(systemName: "chevron.right.circle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.white.opacity(0.85))
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 18)
            .background(
                LinearGradient(
                    colors: [Color(hex: "9B1C1C"), Color(hex: "6B1212"), Color(hex: "2B0909")],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.danger.opacity(0.55), lineWidth: 1.5))
            .shadow(color: Theme.danger.opacity(0.38), radius: 14, y: 6)
        }
        .buttonStyle(TactileButtonStyle())
        .onAppear { pulse = true }
    }
}

// MARK: - SlotCard (legacy compat)
struct SlotCard: View {
    let title: String
    let itemName: String
    let rarity: ItemRarity
    let combatBonus: String
    let icon: String
    let color: Color
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.textSecondary).tracking(1)
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(color.opacity(0.12)).frame(width: 52, height: 52)
                    Image(systemName: icon).font(.title3).foregroundColor(color)
                }
                .glow(color: color.opacity(0.35), radius: 6)
                VStack(spacing: 2) {
                    Text(itemName).font(.system(.caption)).fontWeight(.black).foregroundColor(Theme.textPrimary).lineLimit(1)
                    Text(combatBonus).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(Theme.success)
                }
            }
            .padding(.vertical, 16).padding(.horizontal, 10).frame(maxWidth: .infinity)
            .background(Theme.cardBackground.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(LinearGradient(colors: [color.opacity(0.35), Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
            .shadow(color: Color.black.opacity(0.2), radius: 8, y: 4)
        }
        .buttonStyle(TactileButtonStyle())
    }
}

// MARK: - QuestRow (legacy compat)
struct QuestRow: View {
    let title: String
    let progress: String
    let completed: Bool
    let xpReward: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(completed ? Theme.success.opacity(0.15) : Theme.secondaryCard).frame(width: 28, height: 28)
                Image(systemName: completed ? "checkmark" : "circle")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(completed ? Theme.success : Theme.textSecondary)
            }
            .glow(color: completed ? Theme.success.opacity(0.3) : .clear, radius: 4)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(completed ? Theme.textSecondary : Theme.textPrimary).lineLimit(2)
                Text(xpReward).font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(Theme.success)
            }
            Spacer()
            Text(progress)
                .font(.system(.caption, design: .monospaced)).foregroundColor(completed ? Theme.success : Theme.textSecondary).fontWeight(.bold)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(completed ? Theme.success.opacity(0.1) : Theme.secondaryCard.opacity(0.5)).cornerRadius(6)
        }
        .padding()
        .background(Theme.cardBackground.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(completed ? Theme.success.opacity(0.3) : Theme.border, lineWidth: 1))
    }
}

// Custom Bottom Nav controller bar
struct CustomBottomNavBar: View {
    @Binding var currentTab: Int
    let activeColor: Color
    @Namespace private var activeTabNamespace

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
        .background(ObsidianSurfaceBackground(cornerRadius: 26, accentColor: activeColor, opacity: 0.94))
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }
}

struct NavBarItem: View {
    let icon: String
    let label: String
    let tab: Int
    @Binding var currentTab: Int
    let color: Color
    let namespace: Namespace.ID

    private var isSelected: Bool { currentTab == tab }

    var body: some View {
        Button(action: {
            HapticManager.selection()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.74)) {
                currentTab = tab
            }
        }) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .bold))
                    .scaleEffect(isSelected ? 1.12 : 1.0)
                    .glow(color: isSelected ? color.opacity(0.55) : .clear, radius: 5)

                Text(label)
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .lineLimit(1)
            }
            .foregroundColor(isSelected ? color : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                ZStack {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(color.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(color.opacity(0.35), lineWidth: 1)
                            )
                            .matchedGeometryEffect(id: "activeTabBackground", in: namespace)
                    }
                }
            )
        }
        .buttonStyle(TactileButtonStyle())
    }
}

struct ClassSwitcherPanel: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Binding var toastMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ACTIVE HERO CLASS")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(Theme.textSecondary)
                .tracking(1.4)
                .padding(.horizontal)

            HStack(spacing: 8) {
                ForEach(CharacterClass.allCases) { charClass in
                    let isSelected = firebaseService.currentCharacter?.selectedClass == charClass
                    let prog = firebaseService.currentCharacter?.progressions[charClass.rawValue]
                    let lvl = prog?.level ?? 1

                    Button(action: {
                        guard var char = firebaseService.currentCharacter else { return }
                        if char.selectedClass != charClass {
                            HapticManager.selection()
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                                char.selectedClass = charClass
                                firebaseService.syncCharacter(char)
                                toastMessage = "Switched to \(charClass.rawValue)!"
                            }

                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                                if toastMessage == "Switched to \(charClass.rawValue)!" {
                                    withAnimation {
                                        toastMessage = nil
                                    }
                                }
                            }
                        }
                    }) {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .fill(charClass.themeColor.opacity(isSelected ? 0.25 : 0.10))
                                    .frame(width: 38, height: 38)

                                Image(systemName: charClass.iconName)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(charClass.themeColor)
                            }
                            .glow(color: isSelected ? charClass.themeColor.opacity(0.45) : .clear, radius: 6)

                            VStack(spacing: 1) {
                                Text(charClass.rawValue.uppercased())
                                    .font(.system(size: 8, weight: .black, design: .monospaced))
                                    .foregroundColor(isSelected ? Theme.textPrimary : Theme.textSecondary)
                                    .lineLimit(1)

                                Text("LV \(lvl)")
                                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    .foregroundColor(isSelected ? charClass.themeColor : Theme.textMuted)
                            }
                        }
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(
                            ObsidianSurfaceBackground(
                                cornerRadius: 14,
                                accentColor: isSelected ? charClass.themeColor : nil,
                                opacity: isSelected ? 0.94 : 0.65
                            )
                        )
                        .scaleEffect(isSelected ? 1.03 : 0.97)
                    }
                    .buttonStyle(TactileButtonStyle())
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
