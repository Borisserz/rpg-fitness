import SwiftUI
import DeviceCheck
import UserNotifications
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseAppCheck

import GoogleSignIn

#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

@MainActor
enum FitRPGFirebaseBootstrap {
    static func configureIfNeeded() {
        guard FirebaseApp.app() == nil else { return }
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(FitRPGAppCheckProviderFactory())
        #endif
        FirebaseApp.configure()
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {

        FitRPGFirebaseBootstrap.configureIfNeeded()

        // Assign notification center delegate before didFinishLaunchingWithOptions returns
        // so cold-launch push notification deep links are never dropped by iOS.
        UNUserNotificationCenter.current().delegate = NotificationManager.shared
        
        #if canImport(FirebaseMessaging)
        Messaging.messaging().delegate = self
        #endif
        
        // Register for remote notifications
        application.registerForRemoteNotifications()
        
        return true
    }

    func application(_ app: UIApplication,
                     open url: URL,
                     options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        return GIDSignIn.sharedInstance.handle(url)
    }
    
    // Captured APNs token
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        #if canImport(FirebaseMessaging)
        Messaging.messaging().apnsToken = deviceToken
        #endif
    }
}

final class FitRPGAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> (any AppCheckProvider)? {
        if DCAppAttestService.shared.isSupported {
            return AppAttestProvider(app: app)
        }
        return DeviceCheckProvider(app: app)
    }
}

#if canImport(FirebaseMessaging)
extension AppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        if let token = fcmToken {
            #if DEBUG
            print("FCM Token Received: \(token)")
            #endif
            // Safe to call on MainActor once FirebaseService is initialized
            Task { @MainActor in
                FirebaseService.shared.updateFCMToken(token)
            }
        }
    }
}
#endif

@main
struct FitRPGApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var authManager = AuthManager.shared
    @StateObject private var firebaseService = FirebaseService.shared
    @StateObject private var versionManager = VersionManager.shared
    @StateObject private var networkMonitor = NetworkMonitor.shared
    @StateObject private var languageManager = AppLanguageManager.shared

    init() {
        FitRPGFirebaseBootstrap.configureIfNeeded()
    }
    
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var pendingFriendInviteUid: String? = nil
    @State private var lastForegroundConfigCheckAt: Date = Date()

    #if DEBUG
    private var previewRoute: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-preview_route"), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
    #endif

    var body: some Scene {
        WindowGroup {
            ZStack {
                #if DEBUG
                if let route = previewRoute {
                    DebugRoutePreviewHost(route: route)
                } else {
                    mainRouterView
                }
                #else
                mainRouterView
                #endif
            }
            .preferredColorScheme(.dark)
            .environment(\.locale, languageManager.currentLocale)
            .animation(Theme.Motion.card, value: networkMonitor.isConnected)
            .animation(Theme.Motion.card, value: authManager.currentUser == nil)
            .task {
                #if DEBUG
                if previewRoute != nil { return }
                #endif
                FirebaseService.shared.completePendingAccountDeletionWipeIfNeeded()
                if MultiplayerService.shared.activeBattle == nil {
                    await LiveActivityManager.shared.endLiveActivity()
                }
                TrackingManager.shared.track(.appOpened(source: "launch"))
                await RemoteConfigManager.shared.fetchCloudValues()
                await versionManager.checkVersion()
            }
            .task(id: "\(hasCompletedOnboarding)_\(firebaseService.currentCharacter != nil)") {
                #if DEBUG
                if previewRoute != nil { return }
                #endif
                guard hasCompletedOnboarding, firebaseService.currentCharacter != nil else { return }

                // Flush cold-launch friend invite deep link once the hero is loaded.
                if let inviteUid = pendingFriendInviteUid {
                    pendingFriendInviteUid = nil
                    await firebaseService.sendFriendRequest(to: inviteUid)
                }

                // Refresh already-granted permissions silently — never auto-prompt HealthKit or Push on launch.
                NotificationManager.shared.refreshAuthorizationAndScheduleIfGranted()

                let healthService = HealthKitService.shared
                await healthService.refreshAuthorizationStatus()
                if healthService.isAuthorized,
                   let char = firebaseService.currentCharacter {
                    // Avoid re-syncing on rapid relaunches within 5 minutes
                    let recentlySynced = char.lastHealthSyncDate.map { Date().timeIntervalSince($0) < 300 } ?? false
                    if !recentlySynced,
                       let result = try? await healthService.syncHealthData(since: char.lastHealthSyncDate) {
                        _ = await firebaseService.handleHealthSync(result: result)
                    }
                }
            }
            .onChange(of: networkMonitor.isConnected) { _, connected in
                guard connected else { return }
                MultiplayerService.shared.retryPendingSettlementOnReconnect()
                Task {
                    await RemoteConfigManager.shared.fetchCloudValues()
                    await versionManager.checkVersion()
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                FitRPGAudioEngine.shared.handleScenePhase(newPhase)
                guard newPhase == .active else { return }
                #if DEBUG
                if previewRoute != nil { return }
                #endif
                firebaseService.applyEnergyRegenIfNeeded()
                let now = Date()
                guard now.timeIntervalSince(lastForegroundConfigCheckAt) >= 15 * 60 else { return }
                lastForegroundConfigCheckAt = now
                Task {
                    await RemoteConfigManager.shared.fetchCloudValues()
                    await versionManager.checkVersion()
                    let healthService = HealthKitService.shared
                    await healthService.refreshAuthorizationStatus()
                    if healthService.isAuthorized,
                       let char = firebaseService.currentCharacter {
                        let recentlySynced = char.lastHealthSyncDate.map { Date().timeIntervalSince($0) < 900 } ?? false
                        if !recentlySynced,
                           let result = try? await healthService.syncHealthData(since: char.lastHealthSyncDate) {
                            _ = await firebaseService.handleHealthSync(result: result)
                        }
                    }
                }
            }
            .onOpenURL { url in
                if GIDSignIn.sharedInstance.handle(url) { return }
                if url.scheme == "rpgfitness", url.host == "hub" {
                    NotificationManager.shared.pendingDeepLink = "hub"
                    return
                }
                if url.scheme == "rpgfitness", url.host == "friend" {
                    if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                       let uid = components.queryItems?.first(where: { $0.name == "uid" })?.value,
                       !uid.isEmpty {
                        if firebaseService.currentCharacter != nil {
                            Task {
                                await firebaseService.sendFriendRequest(to: uid)
                            }
                        } else {
                            pendingFriendInviteUid = uid
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var mainRouterView: some View {
        ZStack {
            if authManager.currentUser == nil {
                FitRPGConnectingView()
                    .transition(.opacity)
            } else if !hasCompletedOnboarding {
                RPGOnboardingView {
                    TrackingManager.shared.track(.onboardingCompleted)
                    withAnimation(Theme.Motion.card) {
                        hasCompletedOnboarding = true
                    }
                }
                .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .top).combined(with: .opacity)))
            } else {
                MainHubView()
                    .environmentObject(authManager)
                    .environmentObject(firebaseService)
                    .transition(.opacity)
            }

            if !networkMonitor.isConnected {
                FitRPGOfflineBannerHost()
            }

            if versionManager.updateRequirement == .hardUpdate ||
              (versionManager.updateRequirement == .softUpdate && !versionManager.hasDismissedSoftUpdate) {
                UpdateRequiredView()
                    .transition(.opacity)
                    .zIndex(100)
            }
        }
        .alert(
            "Account Notice",
            isPresented: Binding(
                get: { authManager.pendingAccountNotice != nil },
                set: { isPresented in
                    if !isPresented {
                        authManager.pendingAccountNotice = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {
                authManager.pendingAccountNotice = nil
            }
        } message: {
            Text(authManager.pendingAccountNotice ?? "")
        }
    }
}

#if DEBUG
private struct DebugRoutePreviewHost: View {
    let route: String
    @StateObject private var firebaseService = FirebaseService.shared
    @StateObject private var authManager = AuthManager.shared
    @State private var dummyTab: Int = 0
    @State private var seededPreviewHero: Bool = false

    private static func makePreviewCharacter() -> Character {
        var c = Character(
            id: "preview_hero",
            username: "FitWarrior",
            selectedClass: .swordsman,
            level: 25,
            xp: 1250,
            gold: 3200,
            energy: 95,
            maxEnergy: 120,
            basePower: 420,
            statPoints: 4,
            baseStrength: 28,
            baseDexterity: 18,
            baseIntelligence: 15,
            baseVitality: 22,
            stats: CharacterStats(totalSquats: 140, totalPushups: 120, totalPullups: 85, totalDips: 60),
            equippedWeaponId: "w_swor_1",
            equippedArmorId: "arm_epi_1",
            equippedRingId: "rng_epi_1",
            equippedAmuletId: "amu_leg_1",
            ownedEquipmentIds: ["w_swor_1", "a_swor_1", "arm_epi_1", "rng_epi_1", "amu_leg_1"],
            pvpWins: 12,
            pvpTrophies: 1450,
            lastActive: Date(),
            avatarName: "avatar_knight"
        )
        c.clanId = "clan_iron_vanguard"
        c.currentStreak = 14
        c.bestStreak = 21
        return c
    }

    private static func makePreviewClan() -> Clan {
        let members: [ClanMember] = [
            ClanMember(id: "preview_hero", username: "FitWarrior", level: 25, characterClass: .swordsman, role: .leader, repsContributed: 145, warAttacksUsed: 2, warScoreContributed: 420),
            ClanMember(id: "m_archer", username: "SylvanBow", level: 22, characterClass: .archer, role: .officer, repsContributed: 112, warAttacksUsed: 2, warScoreContributed: 360),
            ClanMember(id: "m_mage", username: "ArcaneNova", level: 21, characterClass: .mage, role: .officer, repsContributed: 98, warAttacksUsed: 1, warScoreContributed: 290),
            ClanMember(id: "m_healer", username: "Solaris", level: 19, characterClass: .healer, role: .member, repsContributed: 74, warAttacksUsed: 1, warScoreContributed: 215),
            ClanMember(id: "m_knight2", username: "IronValkyrie", level: 24, characterClass: .swordsman, role: .member, repsContributed: 88, warAttacksUsed: 2, warScoreContributed: 310),
            ClanMember(id: "m_archer2", username: "FrostHawk", level: 18, characterClass: .archer, role: .member, repsContributed: 63, warAttacksUsed: 1, warScoreContributed: 185),
        ]
        return Clan(
            id: "clan_iron_vanguard",
            name: "Iron Vanguard",
            description: "Daily reps, boss raids & Clan Wars. No excuses!",
            emblem: "crown.fill",
            leaderId: "preview_hero",
            members: members,
            memberIds: members.map(\.id),
            trophies: 2480,
            totalReps: 380,
            level: 8,
            xp: 14200,
            activeWar: ClanWar(
                phase: .active,
                phaseEndsAt: Date().addingTimeInterval(6 * 3600),
                opponentClanId: "clan_shadow_legion",
                opponentClanName: "Shadow Legion",
                myClanScore: 1780,
                opponentClanScore: 1520
            ),
            treasuryGold: 4600
        )
    }

    private static func makePreviewWorldBoss() -> WorldBoss {
        WorldBoss(
            id: "current",
            bossTemplateId: "boss_dragon",
            maxHealth: 30_000_000,
            currentHealth: 24_680_420,
            isActive: true,
            startedAt: Date().addingTimeInterval(-36 * 3600),
            topAttackers: [
                "preview_hero": 18450,
                "m_archer": 14920,
                "m_mage": 12380,
            ]
        )
    }

    init(route: String) {
        self.route = route
        let fs = FirebaseService.shared
        fs.currentCharacter = Self.makePreviewCharacter()
        fs.userClan = Self.makePreviewClan()
        fs.activeWorldBoss = Self.makePreviewWorldBoss()
        fs.worldBossStatus = .ready
        fs.isLoadingCharacter = false
    }

    var body: some View {
        ZStack {
            switch route {
            case "onboarding":
                RPGOnboardingView {}
            case "class_selection":
                ClassSelectionView {}
            case "tab_0":
                ZStack {
                    AnimatedBackgroundView(backgroundType: .tavern)
                    ZStack(alignment: .bottom) {
                        HomeDashboardView(showClassSelection: .constant(false), showProfile: .constant(false), showFriends: .constant(false), toastMessage: .constant(nil), showNotifications: .constant(false))
                        TabCompanionGuideOverlay(currentTab: 0, isActive: true)
                        CustomBottomNavBar(currentTab: .constant(0), activeColor: Theme.swordsmanColor)
                    }
                }
            case "tab_1":
                ZStack {
                    AnimatedBackgroundView(backgroundType: .trainingRuins)
                    ZStack(alignment: .bottom) {
                        TrainingSelectionView()
                        TabCompanionGuideOverlay(currentTab: 1, isActive: true)
                        CustomBottomNavBar(currentTab: .constant(1), activeColor: Theme.swordsmanColor)
                    }
                }
            case "tab_2":
                ZStack {
                    AnimatedBackgroundView(backgroundType: .arena)
                    ZStack(alignment: .bottom) {
                        BattleArenaView()
                        TabCompanionGuideOverlay(currentTab: 2, isActive: true)
                        CustomBottomNavBar(currentTab: .constant(2), activeColor: Theme.swordsmanColor)
                    }
                }
            case "tab_3":
                ZStack {
                    AnimatedBackgroundView(backgroundType: .clanHall)
                    ZStack(alignment: .bottom) {
                        ClanDashboardView(currentTab: $dummyTab)
                        TabCompanionGuideOverlay(currentTab: 3, isActive: true)
                        CustomBottomNavBar(currentTab: .constant(3), activeColor: Theme.swordsmanColor)
                    }
                }
            case "tab_4":
                ZStack {
                    AnimatedBackgroundView(backgroundType: .mountain)
                    ZStack(alignment: .bottom) {
                        WorldBossDashboardView(currentTab: $dummyTab)
                        TabCompanionGuideOverlay(currentTab: 4, isActive: true)
                        CustomBottomNavBar(currentTab: .constant(4), activeColor: Theme.swordsmanColor)
                    }
                }
            case "shop":
                ArmoryShopView(initialSlot: .armor)
            case "profile":
                if let char = firebaseService.currentCharacter {
                    PlayerProfileView(character: char)
                }
            case "constellations":
                ConstellationSkillTreeView()
            case "story_map":
                StoryMapView(onBack: {}, onSelectStage: { _ in })
            case "boss_chest":
                BossLootChestOverlay(
                    bossName: "Obsidian Golem",
                    xpEarned: 420,
                    goldEarned: 185,
                    droppedItem: EquipmentItem.findWeapon(by: "wpn_epi_3"),
                    initialOpened: false,
                    forcedBackdropIndex: 4, // bg_loot_05 Arcane Crystal Cavern
                    previewFrozenSparkProgress: 0.28,
                    onEquip: { _ in },
                    onDismiss: {}
                )
            case "boss_chest_spin":
                BossLootChestOverlay(
                    bossName: "Infernal Titan",
                    xpEarned: 680,
                    goldEarned: 320,
                    droppedItem: EquipmentItem.findWeapon(by: "wpn_leg_3"),
                    initialOpened: false,
                    forcedBackdropIndex: 0, // bg_loot_01 Torchlit Royal Vault
                    previewFrozenSparkProgress: 0.28,
                    previewFrozenSpinProgress: 0.42,
                    onEquip: { _ in },
                    onDismiss: {}
                )
            case "boss_chest_open":
                BossLootChestOverlay(
                    bossName: "Infernal Titan",
                    xpEarned: 680,
                    goldEarned: 320,
                    droppedItem: EquipmentItem.findWeapon(by: "wpn_leg_3"),
                    initialOpened: true,
                    forcedBackdropIndex: 0, // bg_loot_01 Torchlit Royal Vault
                    previewFrozenSparkProgress: 0.32,
                    onEquip: { _ in },
                    onDismiss: {}
                )
            case "boss_chest_rare":
                BossLootChestOverlay(
                    bossName: "Mossbound Warden",
                    xpEarned: 290,
                    goldEarned: 120,
                    droppedItem: EquipmentItem.findWeapon(by: "wpn_rar_5"),
                    initialOpened: true,
                    forcedBackdropIndex: 1, // bg_loot_02 Emerald Deepwoods
                    onEquip: { _ in },
                    onDismiss: {}
                )
            case let r where r.hasPrefix("boss_chest_step_"):
                let stepNum = Int(r.replacingOccurrences(of: "boss_chest_step_", with: "")) ?? 1
                let sparkProg: Double? = {
                    switch stepNum {
                    case 4: return 0.12
                    case 5: return 0.34
                    case 7: return 0.24
                    case 8: return 0.56
                    case 10: return 0.36
                    default: return nil
                    }
                }()
                let spinProg: Double? = {
                    switch stepNum {
                    case 7: return 0.14
                    case 8: return 0.46
                    case 9: return 0.95
                    default: return nil
                    }
                }()
                BossLootChestOverlay(
                    bossName: "Infernal Titan",
                    xpEarned: 680,
                    goldEarned: 320,
                    droppedItem: EquipmentItem.findWeapon(by: "wpn_leg_3"),
                    initialOpened: stepNum >= 10,
                    forcedBackdropIndex: 0, // bg_loot_01 Torchlit Royal Vault
                    previewFrozenSparkProgress: sparkProg,
                    previewFrozenSpinProgress: spinProg,
                    previewStoryboardStep: stepNum,
                    onEquip: { _ in },
                    onDismiss: {}
                )
            case "camp":
                CameraTrackingView(selectedClass: .swordsman)
            default:
                RPGOnboardingView {}
            }
        }
        .environmentObject(authManager)
        .environmentObject(firebaseService)
        .onAppear {
            guard !seededPreviewHero else { return }
            seededPreviewHero = true
            firebaseService.currentCharacter = Self.makePreviewCharacter()
            firebaseService.userClan = Self.makePreviewClan()
            firebaseService.activeWorldBoss = Self.makePreviewWorldBoss()
            firebaseService.worldBossStatus = .ready
            firebaseService.isLoadingCharacter = false
        }
        .onChange(of: firebaseService.currentCharacter == nil) { _, isNil in
            guard isNil, seededPreviewHero else { return }
            Task { @MainActor in
                firebaseService.currentCharacter = Self.makePreviewCharacter()
                firebaseService.userClan = Self.makePreviewClan()
                firebaseService.activeWorldBoss = Self.makePreviewWorldBoss()
                firebaseService.worldBossStatus = .ready
            }
        }
    }
}
#endif

private struct FitRPGConnectingView: View {
    @ObservedObject private var authManager = AuthManager.shared
    @State private var pulse = false
    @State private var ringRotation: Double = 0
    @State private var showSlowRetry = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern)

            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [Theme.kingdomGoldBright.opacity(0.85), Theme.mossBright.opacity(0.45), Theme.kingdomGold.opacity(0.65), Theme.kingdomGoldBright.opacity(0.85)],
                                center: .center
                            ),
                            lineWidth: 2
                        )
                        .frame(width: 112, height: 112)
                        .rotationEffect(.degrees(reduceMotion ? 0 : ringRotation))

                    Circle()
                        .fill(Theme.tavernWoodDark.opacity(0.88))
                        .frame(width: 90, height: 90)
                        .overlay(
                            Circle().stroke(Theme.kingdomGold.opacity(0.35), lineWidth: 1)
                        )
                        .scaleEffect(reduceMotion ? 1.0 : (pulse ? 1.04 : 0.96))

                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Theme.kingdomGoldBright, Theme.kingdomGold],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .glow(color: Theme.kingdomGold, radius: 10)
                }

                VStack(spacing: 12) {
                    Text(authManager.authError == nil ? "ENTERING THE REALM" : "CONNECTION FAILED")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .tracking(2.5)
                        .foregroundColor(authManager.authError == nil ? Theme.textPrimary : Theme.warning)

                    if let error = authManager.authError {
                        Text(error)
                            .font(.system(.caption, design: .rounded))
                            .foregroundColor(Theme.danger)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                    } else {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(Theme.kingdomGoldBright)
                                .scaleEffect(0.85)
                            Text("Connecting to tavern servers...")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                        }
                    }

                    if authManager.authError != nil || showSlowRetry {
                        Button(action: {
                            HapticManager.medium()
                            showSlowRetry = false
                            authManager.retryAnonymousSignIn()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.clockwise")
                                Text("RETRY CONNECTION")
                                    .tracking(1)
                            }
                        }
                        .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 12))
                        .padding(.top, 6)
                    }
                }
            }
            .padding(32)
            .tavernCard(cornerRadius: 24, padding: 28, accentColor: Theme.kingdomGold)
            .padding(.horizontal, 36)
            .readableContainer()
        }
        .task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled && authManager.currentUser == nil {
                showSlowRetry = true
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                pulse = true
            }
            withAnimation(.linear(duration: 8.0).repeatForever(autoreverses: false)) {
                ringRotation = 360
            }
        }
    }
}

private struct FitRPGOfflineBannerHost: View {
    @ObservedObject private var multiplayerService = MultiplayerService.shared

    var body: some View {
        if multiplayerService.activeBattle != nil {
            // Never bury an active camera PvP battle underneath a full-screen offline cover;
            // show a non-blocking banner while preserving live combat & retrying settlement on reconnect.
            VStack {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.slash")
                        .font(.caption.bold())
                    Text("Connection lost — reconnecting...")
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.danger.opacity(0.92))
                .clipShape(Capsule())
                .safeAreaPadding(.top, 8)
                Spacer()
            }
            .allowsHitTesting(false)
            .transition(.move(edge: .top).combined(with: .opacity))
            .zIndex(1000)
        } else {
            NoInternetView()
                .transition(.opacity)
                .zIndex(1000)
        }
    }
}
