import SwiftUI

enum BattleArenaSheetType: Identifiable, Equatable {
    case generalCameraTracker
    case storyStagePrep(stage: Int)
    case storyCameraTracker(exerciseClass: CharacterClass, bossMaxHP: Int, damagePerRep: Int, bossName: String?, bossImage: String?)
    case pvpInviteFriends
    
    var id: String {
        switch self {
        case .generalCameraTracker:
            return "generalCameraTracker"
        case .storyStagePrep(let stage):
            return "storyStagePrep_\(stage)"
        case .storyCameraTracker(let cls, let hp, let dmg, let name, _):
            return "storyCameraTracker_\(cls.rawValue)_\(hp)_\(dmg)_\(name ?? "")"
        case .pvpInviteFriends:
            return "pvpInviteFriends"
        }
    }
    
    static func == (lhs: BattleArenaSheetType, rhs: BattleArenaSheetType) -> Bool {
        lhs.id == rhs.id
    }
}

enum StorySetupStep: Equatable {
    case activeMap        // actual map view
}

struct BattleArenaView: View {
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.dismiss) var dismiss
    @StateObject private var viewModel = BattleVM()
    @State private var selectedTab: Int = 0 // 0: Arena, 1: 1v1 Leaderboards
    @State private var isInLobby: Bool = false
    @State private var showInviteSheet: Bool = false
    @State private var showMatchmakingClassPicker: Bool = false
    @State private var showBossRaid: Bool = false
    var initialPvPType: BattleType? = nil
    
    // Story mode state extensions
    @State private var isStoryModeActive: Bool = false
    @State private var isStoryCoop: Bool = false
    @State private var storyCoopFriend: String? = nil
    @State private var selectedStoryStage: Int? = nil
    @State private var activeSheet: BattleArenaSheetType? = nil
    @State private var storySetupStep: StorySetupStep? = nil
    @State private var selectedStoryExerciseClass: CharacterClass? = nil
    @State private var selectedStoryTargetReps: Int = 0
    @State private var selectedStoryBossMaxHP: Int = 0
    @State private var selectedStoryDamagePerRep: Int = 0
    @State private var showStoryWinOverlay: Bool = false
    @State private var storyRewardXP: Int = 0
    @State private var storyRewardGold: Int = 0
    @State private var storyDailyCapReached: Bool = false
    @State private var pendingStoryRetry: (stage: Int, reps: Int, exerciseClass: CharacterClass)? = nil
    @State private var showStoryRetryAlert: Bool = false
    
    var body: some View {
        arenaWithSheets
            .onChange(of: viewModel.showCameraTracker) { _, newValue in
                if newValue {
                    activeSheet = .generalCameraTracker
                } else if activeSheet == .generalCameraTracker {
                    activeSheet = nil
                }
            }
            .onChange(of: showInviteSheet) { _, newValue in
                if newValue {
                    activeSheet = .pvpInviteFriends
                } else if activeSheet == .pvpInviteFriends {
                    activeSheet = nil
                }
            }
            .onChange(of: activeSheet) { _, newValue in
                if newValue == nil, showInviteSheet {
                    showInviteSheet = false
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    if viewModel.activeBattle != nil {
                        MultiplayerService.shared.surrenderMatch()
                    } else if viewModel.isSearching {
                        viewModel.cancelQueue()
                    }
                }
            }
            .onChange(of: viewModel.activeBattle) { oldBattle, newBattle in
                if oldBattle != nil && newBattle == nil && initialPvPType != nil {
                    dismiss()
                }
            }
            .onChange(of: viewModel.isSearching) { oldSearching, newSearching in
                if oldSearching && !newSearching && viewModel.activeBattle == nil && initialPvPType != nil {
                    dismiss()
                }
            }
            .onAppear {
                handleInitialAppear()
            }
    }

    private func handleInitialAppear() {
        guard let type = initialPvPType else { return }
        viewModel.selectedPvPType = type
        if type == .bossRaid {
            showBossRaid = true
        } else if type == .worldBoss {
            viewModel.startQueue(type: .worldBoss)
        } else if type == .clanWar {
            MultiplayerService.shared.startClanWarSkirmish()
        } else {
            viewModel.startQueue()
        }
    }

    @ViewBuilder
    private var arenaWithSheets: some View {
        arenaRootContent
            .fullScreenCover(isPresented: $showBossRaid) {
                BossRaidView()
            }
            .fullScreenCover(item: $activeSheet) { sheet in
                activeSheetContent(sheet)
            }
            .sheet(isPresented: $showMatchmakingClassPicker) {
                MatchmakingClassPickerSheet(onSelected: { chosenClass in
                    showMatchmakingClassPicker = false
                    if FirebaseService.shared.currentCharacter?.selectedClass != chosenClass {
                        FirebaseService.shared.switchPrimaryClass(chosenClass) { ok, _ in
                            if ok {
                                viewModel.startQueue()
                            }
                        }
                    } else {
                        viewModel.startQueue()
                    }
                }, accentColor: viewModel.currentClass.themeColor)
            }
            .alert("Couldn't Save Story Rewards", isPresented: $showStoryRetryAlert) {
                Button("Retry") {
                    if let retry = pendingStoryRetry {
                        selectedStoryStage = retry.stage
                        handleStoryStageWin(repsCompleted: retry.reps, exerciseClass: retry.exerciseClass)
                    }
                }
                Button("Cancel", role: .cancel) {
                    pendingStoryRetry = nil
                }
            } message: {
                Text("Check your connection and retry to claim your stage XP and gold.")
            }
            .navigationTitle("BATTLE ARENA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if initialPvPType != nil {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(action: { dismiss() }) {
                            Image(systemName: "xmark")
                                .foregroundColor(Theme.textPrimary)
                        }
                    }
                }
            }
    }

    @ViewBuilder
    private func activeSheetContent(_ sheet: BattleArenaSheetType) -> some View {
        switch sheet {
        case .generalCameraTracker:
            CameraTrackingView(selectedClass: viewModel.currentClass)
        case .storyStagePrep(let stage):
            StoryStagePrepView(
                stage: stage,
                isCoop: isStoryCoop,
                coopFriend: storyCoopFriend,
                onStartWorkout: { exerciseClass, bossHP, repDMG in
                    selectedStoryExerciseClass = exerciseClass
                    selectedStoryBossMaxHP = bossHP
                    selectedStoryDamagePerRep = repDMG
                    activeSheet = nil
                    
                    let bName: String
                    let bImg: String
                    if stage == 10 {
                        bName = "Gorgon's Behemoth"
                        bImg = "boss_gorgon_behemoth"
                    } else if stage == 20 {
                        bName = "Dark Lord"
                        bImg = "boss_dark_lord"
                    } else if stage == 30 {
                        bName = "Ice Colossus"
                        bImg = "boss_ice_colossus"
                    } else if stage == 40 {
                        bName = "Volcanic Demon"
                        bImg = "boss_volcanic_peak"
                    } else {
                        bName = "Stage \(stage) Boss"
                        bImg = "boss_gorgon_behemoth"
                    }
                    
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        activeSheet = .storyCameraTracker(exerciseClass: exerciseClass, bossMaxHP: bossHP, damagePerRep: repDMG, bossName: bName, bossImage: bImg)
                    }
                }
            )
        case .storyCameraTracker(let exerciseClass, let bossMaxHP, let damagePerRep, let bossName, let bossImage):
            CameraTrackingView(
                selectedClass: exerciseClass,
                bossMaxHP: bossMaxHP,
                damagePerRep: damagePerRep,
                bossName: bossName,
                bossImage: bossImage,
                onComplete: { repsCompleted in
                    activeSheet = nil
                    handleStoryStageWin(repsCompleted: repsCompleted, exerciseClass: exerciseClass)
                }
            )
        case .pvpInviteFriends:
            InviteFriendsSheet(viewModel: viewModel)
                .environmentObject(MultiplayerService.shared)
                .environmentObject(FirebaseService.shared)
        }
    }

    @ViewBuilder
    private var arenaRootContent: some View {
        ZStack {
            if selectedTab == 1 {
                PvPLeaderboardView()
            } else {
                ZStack {
                    Color.clear
                        .ignoresSafeArea()
                    
                    if viewModel.isSearching || viewModel.activeBattle != nil {
                        ZStack {
                            if viewModel.isSearching {
                                MatchmakingQueueView(cancelAction: viewModel.cancelQueue)
                            } else if let battle = viewModel.activeBattle {
                                CombatArenaView(battle: battle, viewModel: viewModel)
                            }
                        }
                        .toolbar(.hidden, for: .tabBar)
                    } else if viewModel.isInTeamLobby && !showInviteSheet && !MultiplayerService.shared.isBattleStarting {
                        TeamLobbyView(isEmbedded: true, onBattleStarted: { })
                            .environmentObject(MultiplayerService.shared)
                            .environmentObject(FirebaseService.shared)
                    } else if isInLobby {
                        BattleArenaTeamLobbyView(viewModel: viewModel, backAction: {
                            isInLobby = false
                            MultiplayerService.shared.leaveMatch()
                            viewModel.selectedPvPType = .duel1v1
                        }, inviteAction: {
                            showInviteSheet = true
                        }, searchAction: {
                            showMatchmakingClassPicker = true
                        })
                    } else if isStoryModeActive {
                        StoryMapView(
                            isCoop: isStoryCoop,
                            coopFriend: storyCoopFriend,
                            onBack: {
                                withAnimation {
                                    isStoryModeActive = false
                                    storySetupStep = nil
                                }
                            },
                            onSelectStage: { stage in
                                selectedStoryStage = stage
                                activeSheet = .storyStagePrep(stage: stage)
                            }
                        )
                    } else {
                        ZStack {
                            if initialPvPType != nil {
                                AnimatedBackgroundView(backgroundType: .arena)
                            }
                            Color.black.opacity(0.18)
                                .ignoresSafeArea()
                            
                            PvPModeSelectorView(
                                select1v1: {
                                    viewModel.selectedPvPType = .duel1v1
                                    showMatchmakingClassPicker = true
                                },
                                select3v3: {
                                    viewModel.selectedPvPType = .team3v3
                                    viewModel.invitedFriends.removeAll()
                                    showInviteSheet = true
                                },
                                selectStory: {
                                    isStoryCoop = false
                                    storyCoopFriend = nil
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                        isStoryModeActive = true
                                        storySetupStep = .activeMap
                                    }
                                },
                                selectBossRaid: {
                                    showBossRaid = true
                                }
                            )
                        }
                    }
                }
                .overlay(
                    Group {
                        if viewModel.duelFinished {
                            if viewModel.selectedPvPType == .bossRaid {
                                BossRaidResultOverlay(
                                    winnerTitle: viewModel.winnerName,
                                    closeAction: viewModel.endMatch
                                )
                            } else {
                                DuelResultOverlay(
                                    winnerTitle: viewModel.winnerName,
                                    battle: viewModel.activeBattle,
                                    closeAction: viewModel.endMatch
                                )
                            }
                        }
                        if showStoryWinOverlay {
                            StoryWinOverlay(
                                stage: selectedStoryStage ?? 1,
                                xp: storyRewardXP,
                                gold: storyRewardGold,
                                isDailyCapReached: storyDailyCapReached,
                                closeAction: {
                                    showStoryWinOverlay = false
                                }
                            )
                        }
                    }
                )
            }
            
            // Header Segment Control (Hidden during active combat/searching/team lobby/story mode/setup step)
            if viewModel.activeBattle == nil
                && !viewModel.isSearching
                && !viewModel.isInTeamLobby
                && !isStoryModeActive
                && storySetupStep == nil {
                VStack {
                    PillSegmentPicker(
                        selection: $selectedTab,
                        items: ["ARENA", "1V1 LEADERBOARD"],
                        accentColor: FirebaseService.shared.currentCharacter?.selectedClass.themeColor ?? Theme.primary
                    )
                    .padding(.horizontal)
                    .padding(.top, 16)
                    
                    Spacer()
                }
            }
        }
    }
    
    private func handleStoryStageWin(repsCompleted: Int = 0, exerciseClass: CharacterClass? = nil) {
        guard let stage = selectedStoryStage else { return }
        let resolvedClass = exerciseClass ?? selectedStoryExerciseClass ?? FirebaseService.shared.currentCharacter?.selectedClass ?? .archer
        FirebaseService.shared.awardStoryStageRewards(
            stage: stage,
            repsCompleted: repsCompleted,
            exerciseClass: resolvedClass
        ) { outcome in
            if let outcome {
                pendingStoryRetry = nil
                showStoryRetryAlert = false
                storyRewardXP = outcome.xp
                storyRewardGold = outcome.gold
                storyDailyCapReached = outcome.reachedDailyCap
                showStoryWinOverlay = true
            } else {
                pendingStoryRetry = (stage: stage, reps: repsCompleted, exerciseClass: resolvedClass)
                showStoryRetryAlert = true
            }
        }
    }
}


// 1. PvP Mode selector (Beautiful Hero Cards Grid)
struct PvPModeSelectorView: View {
    let select1v1: () -> Void
    let select3v3: () -> Void
    let selectStory: () -> Void
    let selectBossRaid: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                Color.clear.frame(height: 76)

                VStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.kingdomGoldBright)
                        Text("CHOOSE YOUR BATTLE")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .tracking(2)
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.kingdomGoldBright)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.royalObsidian.opacity(0.85))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.42), lineWidth: 1))

                    Text("SELECT BATTLEGROUND")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .tracking(1)
                        .multilineTextAlignment(.center)

                    Text("Every rep counts. Every match matters.")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 22)
                .opacity(appear ? 1 : 0)
                .offset(y: appear ? 0 : 12)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ArenaHeroCard(
                        title: "STORY\nCAMPAIGN",
                        subtitle: "40 Islands · Epic Bosses",
                        detail: "SOLO CAMPAIGN",
                        icon: "map.fill",
                        accentColor: Theme.mossBright,
                        badge: "SOLO",
                        badgeColor: Theme.mossBright,
                        useRoyal: false,
                        action: { HapticManager.medium(); selectStory() }
                    )
                    ArenaHeroCard(
                        title: "1V1\nSPEED DUEL",
                        subtitle: "60s Exercise Race",
                        detail: "PVP · RANKED",
                        icon: "bolt.shield.fill",
                        accentColor: Theme.danger,
                        badge: "PVP",
                        badgeColor: Theme.danger,
                        useRoyal: true,
                        action: { HapticManager.medium(); select1v1() }
                    )
                    ArenaHeroCard(
                        title: "3V3\nCO-OP",
                        subtitle: "Team Attacks & Heals",
                        detail: "INVITE FRIENDS",
                        icon: "person.3.fill",
                        accentColor: Theme.info,
                        badge: "TEAM",
                        badgeColor: Theme.info,
                        useRoyal: false,
                        action: { HapticManager.medium(); select3v3() }
                    )
                    ArenaHeroCard(
                        title: "BOSS\nRAID",
                        subtitle: "Reps = Direct Damage",
                        detail: "SOLO BOSS RAID",
                        icon: "flame.fill",
                        accentColor: Theme.kingdomGoldBright,
                        badge: "RAID",
                        badgeColor: Theme.kingdomGoldBright,
                        useRoyal: true,
                        action: { HapticManager.medium(); selectBossRaid() }
                    )
                }
                .padding(.horizontal, 16)

                Color.clear.frame(height: 112)
            }
            .readableContainer()
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                appear = true
            }
        }
    }
}

private struct ArenaHeroCard: View {
    let title: String
    let subtitle: String
    let detail: String
    let icon: String
    let accentColor: Color
    let badge: String
    let badgeColor: Color
    let useRoyal: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(LocalizedStringKey(badge))
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(badgeColor.opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(badgeColor.opacity(0.45), lineWidth: 1))

                    Spacer()

                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.kingdomGoldBright.opacity(0.75))
                }

                Spacer()

                Image(systemName: icon)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(accentColor)
                    .padding(.bottom, 12)

                Text(LocalizedStringKey(title))
                    .font(.system(size: 15, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(LocalizedStringKey(subtitle))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .padding(.top, 3)

                HStack(spacing: 4) {
                    Circle()
                        .fill(accentColor)
                        .frame(width: 5, height: 5)
                    Text(LocalizedStringKey(detail))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(accentColor)
                }
                .padding(.top, 5)
            }
            .frame(height: 196)
            .frame(maxWidth: .infinity, alignment: .leading)
            .obsidianCard(
                cornerRadius: 20,
                padding: 16,
                accentColor: accentColor,
                biome: useRoyal ? .royalKingdom : .tavernMoss,
                showMoss: !useRoyal
            )
            .overlay {
                if useRoyal {
                    RoyalSheenOverlay(cornerRadius: 20, ambientPeriodSeconds: 4.0)
                }
            }
        }
        .buttonStyle(TactileButtonStyle(shedMossOnPress: !useRoyal))
    }
}

// 2. 3v3 Party/Lobby screen
struct BattleArenaTeamLobbyView: View {
    @ObservedObject var viewModel: BattleVM
    let backAction: () -> Void
    let inviteAction: () -> Void
    let searchAction: () -> Void
    
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
                .frame(height: 60)
            
            // Header
            HStack {
                Button(action: backAction) {
                    Image(systemName: "chevron.left")
                        .font(.title3)
                        .foregroundColor(.white)
                        .padding(12)
                        .background(Theme.cardBackground)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                }
                .buttonStyle(TactileButtonStyle())
                
                Spacer()
                
                Text("CO-OP LOBBY (3V3)")
                    .font(.system(.headline, design: .monospaced))
                    .fontWeight(.black)
                    .foregroundColor(Theme.textPrimary)
                    .tracking(1)
                
                Spacer()
                Image(systemName: "chevron.left").opacity(0).padding(10) // balance
            }
            .padding(.horizontal)
            
            Text("Invite friends to form a 3-player team")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(Theme.textSecondary)
                .padding(.top, -10)
            
            // Slots List
            VStack(spacing: 16) {
                // Slot 1: You
                HStack(spacing: 12) {
                    Circle()
                        .fill(viewModel.currentClass.themeColor.opacity(0.15))
                        .frame(width: 44, height: 44)
                        .overlay(
                            Image(systemName: "person.fill")
                                .foregroundColor(viewModel.currentClass.themeColor)
                        )
                        .glow(color: viewModel.currentClass.themeColor.opacity(0.35), radius: 5)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("You (Leader)")
                            .font(.subheadline)
                            .fontWeight(.bold)
                            .foregroundColor(Theme.textPrimary)
                        Text(viewModel.currentClass.rawValue.uppercased())
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundColor(viewModel.currentClass.themeColor)
                    }
                    Spacer()
                }
                .padding()
                .background(Theme.cardBackground.opacity(0.85))
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(viewModel.currentClass.themeColor.opacity(0.5), lineWidth: 1.5)
                )
                
                // Slot 2
                LobbySlotRow(friendName: viewModel.invitedFriends.first, inviteAction: inviteAction, removeAction: {
                    if let first = viewModel.invitedFriends.first {
                        viewModel.removeFriend(first)
                    }
                })
                
                // Slot 3
                LobbySlotRow(friendName: viewModel.invitedFriends.count > 1 ? viewModel.invitedFriends[1] : nil, inviteAction: inviteAction, removeAction: {
                    if viewModel.invitedFriends.count > 1 {
                        viewModel.removeFriend(viewModel.invitedFriends[1])
                    }
                })
            }
            .padding(.horizontal)
            
            Spacer()
            
            // Search Match button
            Button(action: searchAction) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.headline)
                    Text("START TEAM BATTLE")
                        .font(.system(.subheadline, design: .monospaced))
                        .fontWeight(.black)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Theme.primary)
                .foregroundColor(.white)
                .cornerRadius(14)
                .shadow(color: Theme.primary.opacity(0.35), radius: 10, y: 5)
            }
            .buttonStyle(TactileButtonStyle())
            .padding(.horizontal)
            .padding(.bottom, 100)
        }
    }
}

struct LobbySlotRow: View {
    let friendName: String?
    let inviteAction: () -> Void
    let removeAction: () -> Void
    
    var body: some View {
        HStack(spacing: 12) {
            if let name = friendName {
                let friendClass: CharacterClass = .swordsman
                Circle()
                    .fill(friendClass.themeColor.opacity(0.15))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: "person.fill")
                            .foregroundColor(friendClass.themeColor)
                    )
                    .glow(color: friendClass.themeColor.opacity(0.3), radius: 4)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(Theme.textPrimary)
                    Text(friendClass.rawValue.uppercased())
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(friendClass.themeColor)
                }
                
                Spacer()
                
                Button(action: removeAction) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundColor(Theme.danger.opacity(0.8))
                }
                .buttonStyle(TactileButtonStyle())
            } else {
                Button(action: inviteAction) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundColor(Theme.textSecondary)
                        Text("INVITE FRIEND")
                            .font(.system(.subheadline, design: .monospaced))
                            .fontWeight(.black)
                            .foregroundColor(Theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(TactileButtonStyle())
            }
        }
        .padding()
        .background(Theme.cardBackground.opacity(0.65))
        .cornerRadius(16)
        .overlay(
            Group {
                if friendName == nil {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .miter, miterLimit: 10, dash: [6, 6], dashPhase: 0))
                        .foregroundColor(Theme.border)
                } else {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Theme.border, lineWidth: 1)
                }
            }
        )
    }
}

// 3. Friend Invitation Modal bottom sheet
struct InviteFriendsSheet: View {
    @ObservedObject var viewModel: BattleVM
    @Environment(\.dismiss) private var dismiss
    @StateObject private var friendsVM = FriendsVM()
    @State private var showTeamLobby = false
    @EnvironmentObject var multiplayerService: MultiplayerService
    
    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern)
            Color.black.opacity(0.45).ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                HStack {
                    Button { 
                        multiplayerService.leaveMatch()
                        dismiss() 
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.bold())
                            .foregroundStyle(Theme.textSecondary)
                            .padding(10)
                            .background(Theme.cardBackground)
                            .clipShape(Circle())
                    }
                    .buttonStyle(TactileButtonStyle())
                    Spacer()
                    Text("INVITE TO 3V3")
                        .font(.system(.headline, design: .monospaced))
                        .fontWeight(.black)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    // Balance
                    Image(systemName: "xmark").opacity(0).padding(10)
                }
                .padding()
                
                if friendsVM.isLoading {
                    Spacer()
                    ProgressView().tint(Theme.primary)
                    Spacer()
                } else if friendsVM.friends.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "person.2.slash")
                            .font(.system(size: 44))
                            .foregroundStyle(Theme.textSecondary.opacity(0.3))
                        Text("No friends yet.")
                            .font(.system(.headline, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary.opacity(0.5))
                        Text("Add friends first from the Friends tab.")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary.opacity(0.4))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 40)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(friendsVM.friends) { friend in
                                let slotMatch = multiplayerService.teamLobbySlots.first(where: { 
                                    if case .invited(let uid, _) = $0.state, uid == friend.id { return true }
                                    if case .joined(let uid, _, _) = $0.state, uid == friend.id { return true }
                                    return false
                                })
                                let isInvited = slotMatch != nil
                                let hasJoined = {
                                    if let slot = slotMatch, case .joined = slot.state { return true }
                                    return false
                                }()
                                
                                HStack(spacing: 14) {
                                    ZStack {
                                        Circle()
                                            .fill(friend.selectedClass.themeColor.opacity(0.15))
                                            .frame(width: 46, height: 46)
                                        Image(systemName: "person.fill")
                                            .font(.title3)
                                            .foregroundStyle(friend.selectedClass.themeColor)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(friend.username)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(Theme.textPrimary)
                                        Text("Lv.\(friend.level) • \(friend.selectedClass.rawValue)")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(friend.selectedClass.themeColor)
                                    }
                                    Spacer()
                                    Button {
                                        if !isInvited {
                                            multiplayerService.sendTeamInvite(uid: friend.id, friendName: friend.username)
                                        }
                                    } label: {
                                        Text(hasJoined ? "JOINED ✓" : (isInvited ? "INVITED ✓" : "INVITE"))
                                            .font(.system(size: 11, weight: .black, design: .monospaced))
                                            .foregroundStyle(isInvited ? .white : Theme.primary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(isInvited ? (hasJoined ? Theme.success : Theme.primary) : Theme.primary.opacity(0.12))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                    .disabled(isInvited)
                                }
                                .padding(14)
                                .background(isInvited ? (hasJoined ? Theme.success.opacity(0.15) : Theme.primary.opacity(0.08)) : Theme.cardBackground.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(isInvited ? (hasJoined ? Theme.success.opacity(0.5) : Theme.primary.opacity(0.5)) : Theme.border, lineWidth: isInvited ? 1.5 : 1))
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 20)
                    }
                }
                
                // Start button
                let activeCount = multiplayerService.teamLobbySlots.filter { 
                    if case .bot = $0.state { return false } else { return true } 
                }.count
                
                if let err = multiplayerService.matchmakingError, !err.isEmpty {
                    Text(err)
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Button {
                    multiplayerService.startTeamBattleFromLobby()
                    dismiss()
                } label: {
                    HStack {
                        Image(systemName: "person.3.fill")
                        Text(activeCount <= 1 ? "FIGHT SOLO 🤖" : "BATTLE! (\(activeCount)/3)")
                            .fontWeight(.black)
                    }
                    .font(.system(.headline, design: .monospaced))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        LinearGradient(colors: [Theme.primary, Theme.mageColor], startPoint: .leading, endPoint: .trailing)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .shadow(color: Theme.primary.opacity(0.35), radius: 10, y: 4)
                }
                .buttonStyle(TactileButtonStyle())
                .disabled(multiplayerService.teamLobbyTicketId == nil)
                .opacity(multiplayerService.teamLobbyTicketId == nil ? 0.5 : 1.0)
                .padding()
            }
        }
        .onAppear {
            if multiplayerService.teamLobbyTicketId == nil {
                multiplayerService.initTeamLobby()
            }
        }
    }
}


// 4. Radar matchmaking screen (with .forest background)
struct MatchmakingQueueView: View {
    let cancelAction: () -> Void
    @ObservedObject private var multiplayerService = MultiplayerService.shared
    @State private var pulseScale: CGFloat = 1.0
    
    var body: some View {
        ZStack {
            // Searching screen uses .arena combat background
            AnimatedBackgroundView(backgroundType: .arena)
                .ignoresSafeArea()
            
            Color.black.opacity(0.5)
                .ignoresSafeArea()
            
            VStack(spacing: 40) {
                Spacer()
                
                ZStack {
                    Circle()
                        .stroke(Theme.primary.opacity(0.3), lineWidth: 2)
                        .frame(width: 240, height: 240)
                        .scaleEffect(pulseScale)
                        .opacity(2.0 - Double(pulseScale))
                    
                    Circle()
                        .stroke(Theme.primary.opacity(0.5), lineWidth: 2)
                        .frame(width: 160, height: 160)
                        .scaleEffect(pulseScale * 0.7)
                        .opacity(1.8 - Double(pulseScale))
                    
                    Circle()
                        .fill(Theme.cardBackground)
                        .frame(width: 100, height: 100)
                        .overlay(
                            Image(systemName: multiplayerService.isWaitingForTeamHost ? "person.3.fill" : "person.fill.viewfinder")
                                .font(.largeTitle)
                                .foregroundColor(Theme.primary)
                        )
                }
                .onAppear {
                    withAnimation(Animation.easeInOut(duration: 1.5).repeatForever(autoreverses: false)) {
                        pulseScale = 2.0
                    }
                }
                
                VStack(spacing: 12) {
                    Text(LocalizedStringKey(multiplayerService.isWaitingForTeamHost ? "JOINED TEAM — WAITING FOR HOST..." : "Searching for Opponents..."))
                        .font(.headline)
                        .foregroundColor(Theme.textPrimary)
                        .tracking(1)
                        .multilineTextAlignment(.center)
                    
                    Text(LocalizedStringKey(multiplayerService.isWaitingForTeamHost ? "Your squad leader will launch the 3v3 battle shortly." : "Estimated wait time: ~30s"))
                        .font(.subheadline)
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                        
                    Text(LocalizedStringKey(multiplayerService.isWaitingForTeamHost ? "Stay ready with your camera positioned." : "Securing low latency server sync..."))
                        .font(.caption)
                        .foregroundColor(Theme.textMuted)
                }
                .padding(.horizontal, 24)
                
                Spacer()
                
                Button(action: cancelAction) {
                    Text(LocalizedStringKey(multiplayerService.isWaitingForTeamHost ? "LEAVE TEAM" : "CANCEL MATCHMAKING"))
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(Theme.danger)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Theme.danger.opacity(0.1))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Theme.danger.opacity(0.3), lineWidth: 1)
                        )
                }
                .buttonStyle(TactileButtonStyle())
                .padding(.horizontal)
                .padding(.bottom, 120) // Raised significantly to clear the Tab Bar
            }
        }
    }
}

// 5. Combat Arena panel (Supports both 1v1 and 3v3 layout)
struct FloatingDamage: Identifiable {
    let id = UUID()
    let amount: Int
    let isCritical: Bool
    let isPlayer: Bool
    var position: CGPoint
}

struct CombatArenaView: View {
    let battle: Battle
    @ObservedObject var viewModel: BattleVM

    @StateObject private var cameraVM: CameraTrackingVM
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shakeTrigger: Int = 0
    @State private var combatLogCount: Int = 0
    @State private var damageNumbers: [FloatingDamage] = []
    @State private var arenaViewportSize: CGSize = CGSize(width: 390, height: 844)
    @State private var countdownValue: Int = 3
    @State private var showCountdown: Bool = true
    @State private var countdownScale: CGFloat = 1.0
    @State private var countdownOpacity: Double = 1.0
    @State private var countdownRingScale: CGFloat = 0.65
    @State private var countdownRingOpacity: Double = 0.0
    @State private var localSecondsRemaining: Int = 60
    @State private var localTimerTask: Timer? = nil
    @State private var countdownTask: Task<Void, Never>? = nil
    @State private var hitOverlayTask: Task<Void, Never>? = nil
    @State private var showHitOverlay: Bool = false
    @State private var showForfeitConfirm: Bool = false
    @State private var hasStartedCountdown: Bool = false
    @StateObject private var vfxFeed = ORFXStrikeFeed()

    init(battle: Battle, viewModel: BattleVM) {
        self.battle = battle
        self.viewModel = viewModel

        let dmg = max(10, Int(Double(FirebaseService.shared.currentCharacter?.combatPower ?? 10) * 0.15))
        let cls = viewModel.currentClass
        let oppName = battle.type == .bossRaid ? nil : (battle.opponentTeam.first?.name ?? "Rival")

        _cameraVM = StateObject(wrappedValue: CameraTrackingVM(
            selectedClass: cls,
            targetReps: nil,
            bossMaxHP: battle.type == .bossRaid ? BattleEngine.shared.activeBoss?.maxHealth : nil,
            damagePerRep: battle.type == .bossRaid ? dmg : nil,
            isDungeonMode: false,
            pvpOpponentName: oppName,
            onComplete: nil
        ))
    }

    private var localPlayer: BattlePlayer? { battle.localTeam.first }
    private var localHPPercent: Double {
        guard let p = localPlayer, p.maxHealth > 0 else { return 1.0 }
        return Double(max(0, p.health)) / Double(p.maxHealth)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let splitLength = max(0, (isLandscape ? geo.size.width : geo.size.height) - 3)
            ZStack {
                Color.black.ignoresSafeArea()

                Group {
                    if isLandscape {
                        HStack(spacing: 0) {
                            battleHudPanel(geo: geo, isLandscape: true)
                                .frame(width: splitLength * 0.45, height: geo.size.height)
                            hammeredGoldArenaDivider(isLandscape: true)
                            arenaCameraPanel(geo: geo)
                                .frame(width: splitLength * 0.55, height: geo.size.height)
                                .clipped()
                        }
                    } else {
                        VStack(spacing: 0) {
                            battleHudPanel(geo: geo, isLandscape: false)
                                .frame(height: splitLength * 0.48)
                            hammeredGoldArenaDivider(isLandscape: false)
                            arenaCameraPanel(geo: geo)
                                .frame(height: splitLength * 0.52)
                                .clipped()
                        }
                    }
                }
                .rpgImpactShake(trigger: shakeTrigger)
            }
        }
        .ignoresSafeArea(edges: .top)
        .overlay {
            GeometryReader { overlayGeo in
                ZStack {
                    ForEach(damageNumbers) { dmg in
                        DamageNumberView(damage: dmg)
                    }
                    ORFXCombatOverlay(strikes: vfxFeed.strikes)
                }
                .onAppear { arenaViewportSize = overlayGeo.size }
                .onChange(of: overlayGeo.size) { _, newSize in
                    arenaViewportSize = newSize
                }
            }
            .allowsHitTesting(false)
        }
        .onChange(of: battle.combatLog.last?.id) { _, lastId in
            guard lastId != nil else { return }
            let newCount = battle.combatLog.count
            combatLogCount = newCount
            if let lastEvent = battle.combatLog.last {
                if lastEvent.actionType == .skill {
                    shakeTrigger += 1
                }
                let localName = FirebaseService.shared.currentCharacter?.username
                let isPlayerTarget = lastEvent.targetName == localName
                let isCrit = (lastEvent.isCritical ?? false) || lastEvent.actionType == .skill
                spawnDamageNumber(amount: lastEvent.value, isCritical: isCrit, isPlayerTarget: isPlayerTarget)

                let actorPlayer = (battle.localTeam + battle.opponentTeam).first { $0.name == lastEvent.actorName }
                let isActorLocalTeam = battle.localTeam.contains { $0.name == lastEvent.actorName } || lastEvent.actorName == localName

                if battle.type == .bossRaid && actorPlayer == nil {
                    let bossPool: [RaidBoss.BossElement] = [.fire, .ice, .shadow, .volcanic, .earth]
                    vfxFeed.fireBossAttack(
                        element: bossPool[newCount % bossPool.count],
                        startUnit: UnitPoint(x: 0.5, y: 0.21),
                        endUnit: UnitPoint(x: 0.5, y: 0.74)
                    )
                } else {
                    let cls = actorPlayer?.characterClass ?? viewModel.currentClass
                    let startPoint: UnitPoint
                    let endPoint: UnitPoint
                    if battle.type == .team3v3 {
                        if isActorLocalTeam {
                            startPoint = lastEvent.actorName == localName
                                ? UnitPoint(x: 0.5, y: 0.75)
                                : UnitPoint(x: 0.26, y: 0.27)
                            endPoint = UnitPoint(x: 0.74, y: 0.27)
                        } else {
                            startPoint = UnitPoint(x: 0.74, y: 0.27)
                            endPoint = isPlayerTarget
                                ? UnitPoint(x: 0.5, y: 0.74)
                                : UnitPoint(x: 0.26, y: 0.27)
                        }
                    } else {
                        startPoint = isPlayerTarget ? UnitPoint(x: 0.5, y: 0.21) : UnitPoint(x: 0.5, y: 0.75)
                        endPoint = isPlayerTarget ? UnitPoint(x: 0.5, y: 0.74) : UnitPoint(x: 0.5, y: 0.21)
                    }
                    vfxFeed.fire(ORFXCombatStrike(
                        effectCode: ORFXEffectCode.forClass(cls, isCritical: isCrit, variation: newCount),
                        actorClass: cls,
                        startUnit: startPoint,
                        endUnit: endPoint,
                        isCritical: isCrit,
                        isIncomingToPlayer: isPlayerTarget
                    ))
                }

                if !isPlayerTarget {
                    withAnimation(.easeInOut(duration: 0.1)) {
                        showHitOverlay = true
                    }
                    hitOverlayTask?.cancel()
                    hitOverlayTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        guard !Task.isCancelled else { return }
                        withAnimation {
                            showHitOverlay = false
                        }
                    }
                }
            }
        }
        .onChange(of: cameraVM.isPersonDetected) { _, detected in
            if !showCountdown {
                BattleEngine.shared.isCombatPaused = !detected
            }
        }
        .sensoryFeedback(.increase, trigger: cameraVM.repCount)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            combatLogCount = battle.combatLog.count
            localSecondsRemaining = max(1, battle.secondsRemaining)
            let participantClasses = (battle.localTeam + battle.opponentTeam).map(\.characterClass)
            vfxFeed.warmUp(forClasses: participantClasses.isEmpty ? [cameraVM.selectedClass] : participantClasses)
            hasStartedCountdown = false
            cameraVM.cameraManager.checkPermission()
            let canStartCamera = cameraVM.cameraManager.isAuthorized || cameraVM.cameraManager.isSimulator
            showCountdown = canStartCamera
            cameraVM.isRepRegistrationPaused = canStartCamera
            BattleEngine.shared.isCombatPaused = true
            if canStartCamera {
                hasStartedCountdown = true
                startCountdownThenBattleClock()
            }
        }
        .onReceive(cameraVM.cameraManager.$isAuthorized) { authorized in
            if authorized && !hasStartedCountdown {
                hasStartedCountdown = true
                showCountdown = true
                cameraVM.isRepRegistrationPaused = true
                startCountdownThenBattleClock()
            }
        }
        .onChange(of: showCountdown) { _, countingDown in
            cameraVM.isRepRegistrationPaused = countingDown
        }
        .onChange(of: battle.secondsRemaining) { _, newVal in
            if !showCountdown && newVal < localSecondsRemaining {
                localSecondsRemaining = newVal
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            countdownTask?.cancel()
            hitOverlayTask?.cancel()
            cameraVM.cameraManager.stopSession()
            ORFXAssetStore.shared.clearTransientCaches()
            localTimerTask?.invalidate()
            localTimerTask = nil
            BattleEngine.shared.isCombatPaused = false
        }
        .confirmationDialog("Forfeit Match?", isPresented: $showForfeitConfirm, titleVisibility: .visible) {
            Button("Forfeit & Leave", role: .destructive) {
                if battle.type == .bossRaid {
                    BattleEngine.shared.endBattle()
                    viewModel.endMatch()
                } else {
                    // Online PvP / 3v3 / Clan War: let surrenderMatch() apply local completion
                    // so DuelResultOverlay presents the honest settlement card.
                    MultiplayerService.shared.surrenderMatch()
                }
            }
            Button("Keep Fighting", role: .cancel) {}
        } message: {
            Text("Forfeiting awards the victory to your opponent.")
        }
        .overlay {
            if showCountdown && (cameraVM.cameraManager.isAuthorized || cameraVM.cameraManager.isSimulator) {
                ZStack {
                    Color.black.opacity(0.78).ignoresSafeArea()

                    Circle()
                        .stroke(
                            countdownValue > 0 ? Theme.kingdomGoldBright : Theme.danger,
                            lineWidth: countdownValue > 0 ? 3.0 : 5.0
                        )
                        .frame(width: 170, height: 170)
                        .scaleEffect(countdownRingScale)
                        .opacity(countdownRingOpacity)

                    VStack(spacing: 22) {
                        Text(countdownValue > 0 ? "\(countdownValue)" : "FIGHT!")
                            .font(.system(size: countdownValue > 0 ? 112 : 68, weight: .black, design: .rounded))
                            .foregroundStyle(
                                countdownValue > 0
                                    ? Theme.kingdomGoldBright
                                    : Theme.danger
                            )
                            .scaleEffect(countdownScale)
                            .opacity(countdownOpacity)

                        if countdownValue > 0 {
                            Text("GET READY")
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .tracking(4)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func hammeredGoldArenaDivider(isLandscape: Bool) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [Theme.kingdomBronze, Theme.kingdomGoldBright, Theme.kingdomBronze],
                    startPoint: isLandscape ? .top : .leading,
                    endPoint: isLandscape ? .bottom : .trailing
                )
            )
            .frame(width: isLandscape ? 3 : nil, height: isLandscape ? nil : 3)
    }

    @ViewBuilder
    private func battleHudPanel(geo: GeometryProxy, isLandscape: Bool) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black,
                    Color(red: 0.06, green: 0.04, blue: 0.10),
                    Theme.tavernWoodDark.opacity(0.65)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button(action: { showForfeitConfirm = true }) {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.danger)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.62))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Theme.danger.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())
                    .accessibilityLabel("Forfeit Match")

                    Text(battle.type == .bossRaid ? "BOSS RAID" : (battle.type == .clanWar ? "CLAN WAR" : (battle.type == .duel1v1 ? "1V1 DUEL" : "3V3 TEAM BATTLE")))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))

                    Spacer()

                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.14), lineWidth: 3.5)
                            .frame(width: 46, height: 46)
                        Circle()
                            .trim(from: 0.0, to: CGFloat(localSecondsRemaining) / 60.0)
                            .stroke(
                                localSecondsRemaining < 15 ? Theme.danger : Theme.kingdomGoldBright,
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                            )
                            .frame(width: 46, height: 46)
                            .rotationEffect(.degrees(-90))
                        Text("\(localSecondsRemaining)")
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, max(geo.safeAreaInsets.top + 8, 16))

                Spacer(minLength: 6)

                if battle.type == .bossRaid {
                    if let boss = BattleEngine.shared.activeBoss {
                        VStack(spacing: 8) {
                            Text(boss.name)
                                .font(.system(size: 15, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.danger)

                            Image(boss.avatarName)
                                .resizable()
                                .scaledToFit()
                                .frame(height: min(geo.size.height, geo.size.width) * (isLandscape ? 0.30 : 0.20))
                                .shadow(color: Theme.danger.opacity(0.4), radius: 14)

                            VStack(spacing: 4) {
                                HStack {
                                    Text("BOSS HP")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(Theme.danger)
                                    Spacer()
                                    Text("\(boss.currentHealth) / \(boss.maxHealth)")
                                        .font(.system(size: 11, weight: .black, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .monospacedDigit()
                                }
                                CombatHealthBarView(
                                    currentHP: boss.currentHealth,
                                    maxHP: max(1, boss.maxHealth),
                                    colors: [Theme.danger, Color.orange],
                                    height: 10,
                                    showCriticalPulse: Double(boss.currentHealth) / Double(max(1, boss.maxHealth)) < 0.3
                                )
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .tavernCard(cornerRadius: 12, padding: 0, accentColor: Theme.danger, showMoss: false)
                            .padding(.horizontal, 20)
                        }
                    }
                } else if battle.type == .duel1v1 || battle.type == .clanWar {
                    if let opponent = battle.opponentTeam.first {
                        VStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Text(opponent.name.uppercased())
                                    .font(.system(size: 15, weight: .black, design: .monospaced))
                                    .foregroundStyle(.white)
                                if !opponent.id.hasPrefix("bot_") && !opponent.id.contains("_bot_") {
                                    PlayerSafetyMenu(
                                        targetUid: opponent.id,
                                        displayName: opponent.name,
                                        contextLabel: "Player"
                                    )
                                }
                            }

                            Text(LocalizedStringKey(opponent.characterClass.rawValue.uppercased()))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(opponent.characterClass.themeColor)

                            CombatHealthBarView(
                                currentHP: max(0, opponent.health),
                                maxHP: max(1, opponent.maxHealth),
                                colors: [opponent.characterClass.themeColor, opponent.characterClass.themeColor.opacity(0.65)],
                                height: 11
                            )
                            .frame(maxWidth: 220)

                            Text("HP: \(max(0, opponent.health)) / \(opponent.maxHealth)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.88))
                                .monospacedDigit()

                            ZStack {
                                Circle()
                                    .fill(opponent.characterClass.themeColor.opacity(0.14))
                                    .frame(width: 96, height: 96)
                                    .overlay(Circle().stroke(Theme.kingdomGoldBright, lineWidth: 2))

                                if let avatar = opponent.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                                    Image(platformImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 90, height: 90)
                                        .clipShape(Circle())
                                } else {
                                    Image(systemName: opponent.characterClass.iconName)
                                        .font(.system(size: 40, weight: .bold))
                                        .foregroundStyle(opponent.characterClass.themeColor)
                                }

                                if showHitOverlay {
                                    Circle()
                                        .fill(Color.red.opacity(0.45))
                                        .frame(width: 96, height: 96)
                                }
                            }
                            .scaleEffect(showHitOverlay && !reduceMotion ? 1.12 : 1.0)
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        VStack(spacing: 6) {
                            ForEach(battle.localTeam) { player in
                                ArenaTeamMemberRow(player: player, isLocal: player.id == FirebaseService.shared.currentCharacter?.id, alignment: .leading)
                            }
                        }
                        .frame(maxWidth: .infinity)

                        Image(systemName: "bolt.fill")
                            .font(.system(size: 16, weight: .black))
                            .foregroundStyle(Theme.kingdomGoldBright)

                        VStack(spacing: 6) {
                            ForEach(battle.opponentTeam) { player in
                                ArenaTeamMemberRow(player: player, isLocal: false, alignment: .trailing)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 12)
                }

                Spacer(minLength: isLandscape ? max(geo.safeAreaInsets.bottom + 12, 18) : 8)
            }
        }
    }

    @ViewBuilder
    private func arenaCameraPanel(geo: GeometryProxy) -> some View {
        ZStack(alignment: .bottom) {
            RPGTacticalCameraSurface(
                cameraManager: cameraVM.cameraManager,
                characterClass: cameraVM.selectedClass,
                rawJoints: cameraVM.rawJoints,
                isPersonDetected: cameraVM.isPersonDetected,
                isCorrectForm: cameraVM.isCorrectForm,
                repCount: cameraVM.repCount,
                movementAmplitude: cameraVM.repAmplitude,
                comboMultiplier: cameraVM.activeCombo,
                isSessionPausedForOverlay: viewModel.duelFinished || showForfeitConfirm
            )

            if let player = localPlayer {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if let avatar = FirebaseService.shared.currentCharacter?.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                            Image(platformImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 30, height: 30)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: cameraVM.selectedClass.iconName)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(cameraVM.selectedClass.themeColor)
                                .frame(width: 30, height: 30)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(player.name)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                            Text("HP: \(max(0, player.health))/\(player.maxHealth)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.85))
                                .monospacedDigit()
                        }
                    }

                    CombatHealthBarView(
                        currentHP: max(0, player.health),
                        maxHP: max(1, player.maxHealth),
                        colors: [cameraVM.selectedClass.themeColor, Theme.mossBright],
                        height: 5
                    )
                    .frame(width: 96)
                }
                .padding(8)
                .tavernCard(cornerRadius: 12, padding: 0, accentColor: cameraVM.selectedClass.themeColor, showMoss: false)
                .padding(.leading, 12)
                .padding(.top, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            VStack(spacing: 6) {
                Spacer()

                HStack(spacing: 8) {
                    Circle()
                        .fill(cameraVM.isPersonDetected ? Theme.success : Theme.danger)
                        .frame(width: 8, height: 8)
                    Text(LocalizedStringKey(cameraVM.feedbackMessage))
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.68)))

                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(cameraVM.repCount)")
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("REPS")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.65))
                }

                Spacer()

                VStack(spacing: 5) {
                    HStack {
                        Text("YOUR HP")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(localHPPercent < 0.25 ? Theme.danger : .white.opacity(0.75))
                        Spacer()
                        if let p = localPlayer {
                            Text("\(max(0, p.health)) / \(p.maxHealth)")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                        }
                    }

                    CombatHealthBarView(
                        currentHP: max(0, localPlayer?.health ?? 0),
                        maxHP: max(1, localPlayer?.maxHealth ?? 1),
                        colors: localHPPercent < 0.25
                            ? [Theme.danger, Theme.warning]
                            : [cameraVM.selectedClass.themeColor, Theme.mossBright],
                        height: 11,
                        showCriticalPulse: localHPPercent < 0.25
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, max(geo.safeAreaInsets.bottom + 8, 14))
                .background(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.90)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
    }

    private func startCountdownThenBattleClock() {
        countdownTask?.cancel()
        countdownTask = Task { @MainActor in
            for value in [3, 2, 1] {
                guard !Task.isCancelled else { return }
                countdownValue = value
                countdownScale = 0.65
                countdownOpacity = 0.2
                countdownRingScale = 0.72
                countdownRingOpacity = 0.75
                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                    countdownScale = 1.0
                    countdownOpacity = 1.0
                }
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.65)) {
                    countdownRingScale = 1.65
                    countdownRingOpacity = 0.0
                }
                HapticManager.medium()
                try? await Task.sleep(for: .milliseconds(720))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    countdownOpacity = 0.0
                    countdownScale = 1.25
                }
                try? await Task.sleep(for: .milliseconds(250))
            }

            guard !Task.isCancelled else { return }
            countdownValue = 0
            countdownScale = 0.75
            countdownOpacity = 1.0
            countdownRingScale = 0.78
            countdownRingOpacity = 0.90
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                countdownScale = 1.0
            }
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.55)) {
                countdownRingScale = 2.25
                countdownRingOpacity = 0.0
            }
            HapticManager.heavy()
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.25)) {
                showCountdown = false
            }
            BattleEngine.shared.isCombatPaused = !cameraVM.isPersonDetected
            startBattleClock()
        }
    }

    private func startBattleClock() {
        localTimerTask?.invalidate()
        localTimerTask = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { @MainActor in
                if localSecondsRemaining > 0 {
                    localSecondsRemaining -= 1
                } else {
                    localTimerTask?.invalidate()
                    localTimerTask = nil
                    MultiplayerService.shared.forceEndBattleTimeout()
                }
            }
        }
    }

    private func spawnDamageNumber(amount: Int, isCritical: Bool, isPlayerTarget: Bool) {
        let w = max(320, arenaViewportSize.width)
        let h = max(568, arenaViewportSize.height)
        let horizontalSpread = min(110, w * 0.22)
        let xOff: CGFloat = isPlayerTarget ? -horizontalSpread : horizontalSpread
        let yPos: CGFloat = isPlayerTarget ? h * 0.40 : h * 0.23

        let damage = FloatingDamage(
            amount: amount,
            isCritical: isCritical,
            isPlayer: !isPlayerTarget,
            position: CGPoint(x: (w * 0.5) + xOff + CGFloat.random(in: -18...18), y: yPos + CGFloat.random(in: -16...16))
        )
        damageNumbers.append(damage)

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1300))
            damageNumbers.removeAll { $0.id == damage.id }
        }
    }
}

// MARK: - Arena fighter card (1v1)
enum CardSide { case left, right }

struct ArenaFighterCard: View {
    let player: BattlePlayer
    let isLocal: Bool
    let side: CardSide

    var body: some View {
        VStack(spacing: 6) {
            // Avatar
            ZStack {
                Circle()
                    .fill(player.characterClass.themeColor.opacity(isLocal ? 0.2 : 0.1))
                    .frame(width: 52, height: 52)
                    .overlay(Circle().stroke(isLocal ? player.characterClass.themeColor : Color.white.opacity(0.15), lineWidth: isLocal ? 2 : 1))
                    .glow(color: isLocal ? player.characterClass.themeColor.opacity(0.5) : .clear, radius: 6)

                Image(systemName: "figure.walk")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(player.characterClass.themeColor)
            }

            Text(player.name)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text(player.characterClass.rawValue.uppercased())
                .font(.system(size: 8, weight: .black, design: .monospaced))
                .foregroundStyle(player.characterClass.themeColor)

            // HP bar
            VStack(spacing: 3) {
                CombatHealthBarView(
                    currentHP: max(0, player.health),
                    maxHP: max(1, player.maxHealth),
                    colors: player.health < 30 ? [Theme.danger, Theme.warning] : [Theme.success, player.characterClass.themeColor],
                    height: 6
                )

                HStack {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 8))
                        .foregroundStyle(Theme.danger)
                    Text("\(player.health)")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                    Spacer()
                    Text("\(player.reps) reps")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(player.characterClass.themeColor)
                        .monospacedDigit()
                }
            }
        }
        .tavernCard(
            cornerRadius: 12,
            padding: 10,
            accentColor: isLocal ? player.characterClass.themeColor : nil,
            showMoss: false
        )
    }
}

// MARK: - 3v3 team member row
struct ArenaTeamMemberRow: View {
    let player: BattlePlayer
    let isLocal: Bool
    let alignment: HorizontalAlignment

    var body: some View {
        HStack(spacing: 8) {
            if alignment == .trailing {
                Spacer()
            }

            Circle()
                .fill(player.characterClass.themeColor)
                .frame(width: 8, height: 8)

            VStack(alignment: alignment == .leading ? .leading : .trailing, spacing: 3) {
                Text(player.name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                CombatHealthBarView(
                    currentHP: max(0, player.health),
                    maxHP: max(1, player.maxHealth),
                    colors: player.isDead ? [.gray, .gray] : [player.characterClass.themeColor, player.characterClass.themeColor.opacity(0.65)],
                    height: 5
                )

                Text("HP:\(max(0, player.health)) · \(player.reps) reps")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(isLocal ? player.characterClass.themeColor : Theme.textSecondary)
                    .monospacedDigit()
            }

            if alignment == .leading {
                Spacer()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .tavernCard(
            cornerRadius: 10,
            padding: 0,
            accentColor: isLocal ? player.characterClass.themeColor : nil,
            showMoss: false
        )
    }
}


struct DamageNumberView: View {
    let damage: FloatingDamage
    @State private var yOffset: CGFloat = 0
    @State private var xDrift: CGFloat = 0
    @State private var scale: CGFloat = 0.85
    @State private var opacity: Double = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text("-\(damage.amount)")
            .font(.system(size: damage.isCritical ? 34 : 24, weight: .black, design: .monospaced))
            .foregroundColor(damage.isCritical ? Theme.kingdomGoldBright : Theme.danger)
            .shadow(color: .black, radius: 2)
            .scaleEffect(scale)
            .position(x: damage.position.x + xDrift, y: damage.position.y + yOffset)
            .opacity(opacity)
            .onAppear {
                let targetDrift = CGFloat(((damage.amount * 19) % 56) - 28)
                scale = damage.isCritical ? 1.38 : 1.05
                withAnimation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.95)) {
                    yOffset = -102
                    xDrift = targetDrift
                    scale = damage.isCritical ? 1.02 : 0.90
                }
                withAnimation(.easeIn(duration: 0.45).delay(0.5)) {
                    opacity = 0
                }
            }
    }
}

struct FighterCard: View {
    let player: BattlePlayer
    let isLocal: Bool
    
    var body: some View {
        VStack(spacing: 8) {
            Text(player.name)
                .font(.subheadline)
                .fontWeight(.bold)
                .foregroundColor(Theme.textPrimary)
                .lineLimit(1)
            
            Text(player.characterClass.rawValue)
                .font(.caption2)
                .foregroundColor(player.characterClass.themeColor)
                .fontWeight(.semibold)
            
            // Custom avatar or class fallback
            ZStack {
                if let avatar = player.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                    Image(platformImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 50, height: 50)
                        .clipShape(Circle())
                        .glow(color: player.characterClass.themeColor.opacity(0.4), radius: 6)
                } else {
                    Circle()
                        .fill(player.characterClass.themeColor.opacity(0.15))
                        .frame(width: 50, height: 50)
                        .overlay(
                            Image(systemName: "figure.walk")
                                .font(.title3)
                                .foregroundColor(player.characterClass.themeColor)
                        )
                }
            }
            
            // Health statistics bar
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("HP")
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(Theme.textMuted)
                    Spacer()
                    Text("\(player.health)/\(player.maxHealth)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                }
                
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Theme.secondaryCard)
                        
                        RoundedRectangle(cornerRadius: 4)
                            .fill(LinearGradient(
                                colors: [Theme.success, player.characterClass.themeColor],
                                startPoint: .leading,
                                endPoint: .trailing
                             ))
                            .frame(width: CGFloat(player.health) / CGFloat(player.maxHealth) * geo.size.width)
                            .animation(.spring(), value: player.health)
                    }
                }
                .frame(height: 8)
            }
            
            // Exercise counts HUD
            HStack {
                Text("REPS:")
                    .font(.caption2)
                    .foregroundColor(Theme.textMuted)
                Spacer()
                Text("\(player.reps)")
                    .font(.system(.subheadline, design: .monospaced))
                    .fontWeight(.bold)
                    .foregroundColor(Theme.textPrimary)
            }
            .padding(.top, 4)
        }
        .padding(12)
        .background(Theme.cardBackground)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isLocal ? Theme.primary.opacity(0.5) : Theme.border, lineWidth: 1.5)
        )
        .frame(maxWidth: .infinity)
    }
}

// Compact card for 3v3 list
struct CompactFighterCard: View {
    let player: BattlePlayer
    let isLocal: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(player.name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                
                Spacer()
                
                Text(player.characterClass.rawValue.prefix(3).uppercased())
                    .font(.system(size: 8, weight: .black, design: .monospaced))
                    .foregroundColor(player.characterClass.themeColor)
            }
            
            // HP Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.secondaryCard)
                    
                    RoundedRectangle(cornerRadius: 2)
                        .fill(player.isDead ? Color.clear : (player.health < 30 ? Theme.danger : player.characterClass.themeColor))
                        .frame(width: CGFloat(player.health) / CGFloat(player.maxHealth) * geo.size.width)
                        .animation(.spring(), value: player.health)
                }
            }
            .frame(height: 5)
            
            HStack(spacing: 2) {
                Text("HP: \(player.health)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
                
                Spacer()
                
                Text("Reps: \(player.reps)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
            }
        }
        .padding(8)
        .background(Theme.cardBackground.opacity(0.9))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isLocal ? Theme.primary.opacity(0.5) : (player.isDead ? Theme.danger.opacity(0.4) : Theme.border), lineWidth: 1)
        )
    }
}

struct LogRowView: View {
    let event: CombatEvent
    
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text(">")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(Theme.textMuted)
            
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(event.actorName)
                        .fontWeight(.bold)
                        .foregroundColor(event.actorName == FirebaseService.shared.currentCharacter?.username ? FirebaseService.shared.currentCharacter?.selectedClass.themeColor ?? Theme.textPrimary : Theme.danger)
                    
                    if event.isCritical == true {
                        Text(event.detailText)
                            .foregroundColor(Theme.healerColor) // Gold/Yellow color for crits
                            .fontWeight(.black)
                    } else if event.detailText.contains("[BAD FORM]") || event.detailText.contains("[ENRAGED]") || event.detailText.contains("[SKILL:") {
                        Text(event.detailText)
                            .foregroundColor(Theme.danger)
                    } else {
                        Text(event.detailText)
                            .foregroundColor(Theme.textSecondary)
                    }
                }
                .font(.system(size: 11, design: .monospaced))
            }
        }
        .padding(.horizontal)
    }
}

// 6. Overlaid stats summary card
struct DuelResultOverlay: View {
    let winnerTitle: String
    var battle: Battle? = nil
    let closeAction: () -> Void
    @ObservedObject private var firebaseService = FirebaseService.shared
    @ObservedObject private var multiplayerService = MultiplayerService.shared
    @State private var sharePayload: RPGShareCardPayload? = nil

    private var isClanWar: Bool {
        battle?.type == .clanWar
    }

    private var humanOpponent: BattlePlayer? {
        battle?.opponentTeam.first { !$0.id.hasPrefix("bot_") && !$0.id.contains("_bot_") }
    }

    private var xpNumeric: Int {
        if isClanWar {
            if let war = firebaseService.lastClanWarSettlement, war.battleId == (battle?.id ?? "") {
                return war.xp
            }
            return 0
        }
        if case let .settled(_, xp, _) = firebaseService.lastPvPSettlement?.status {
            return xp
        }
        return 0
    }

    private var goldNumeric: Int {
        if isClanWar {
            if let war = firebaseService.lastClanWarSettlement, war.battleId == (battle?.id ?? "") {
                return war.gold
            }
            return 0
        }
        if case let .settled(_, _, gold) = firebaseService.lastPvPSettlement?.status {
            return gold
        }
        return 0
    }

    private var xpText: String {
        if isClanWar {
            if firebaseService.lastClanWarSettlement?.battleId != (battle?.id ?? "") {
                return multiplayerService.clanWarSettlementFailed ? "—" : "..."
            }
            return "+\(xpNumeric) XP"
        }
        if case .settling = firebaseService.lastPvPSettlement?.status {
            return "..."
        }
        return "+\(xpNumeric) XP"
    }

    private var goldText: String {
        if isClanWar {
            if firebaseService.lastClanWarSettlement?.battleId != (battle?.id ?? "") {
                return multiplayerService.clanWarSettlementFailed ? "—" : "..."
            }
            return "+\(goldNumeric) Gold"
        }
        if case .settling = firebaseService.lastPvPSettlement?.status {
            return "..."
        }
        return "+\(goldNumeric) Gold"
    }

    private var accentColor: Color {
        switch winnerTitle {
        case "VICTORY!": return Theme.kingdomGoldBright
        case "DRAW!": return Theme.warning
        default: return Theme.danger
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.84)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                HStack {
                    Spacer()
                    Text(LocalizedStringKey(winnerTitle))
                        .font(.system(size: 34, weight: .black, design: .monospaced))
                        .foregroundStyle(accentColor)
                    Spacer()
                }
                .overlay(alignment: .trailing) {
                    if let opponent = humanOpponent {
                        PlayerSafetyMenu(
                            targetUid: opponent.id,
                            displayName: opponent.name,
                            contextLabel: "Player"
                        )
                    }
                }

                VStack(spacing: 12) {
                    Text("REWARDS GAINED")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)

                    HStack(spacing: 24) {
                        RewardBadge(icon: "star.fill", value: xpText, color: Theme.success)
                        RewardBadge(icon: Theme.goldCoinIcon, value: goldText, color: Theme.kingdomGoldBright)
                    }
                }
                .tavernCard(cornerRadius: 14, padding: 14, accentColor: accentColor, showMoss: false)

                if isClanWar && multiplayerService.clanWarSettlementFailed {
                    Text("Could not verify war battle result. Please try again.")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.warning)
                        .multilineTextAlignment(.center)
                }

                Button(action: {
                    let char = FirebaseService.shared.currentCharacter
                    let cls = char?.selectedClass ?? .swordsman
                    let localizedClass = AppLanguageManager.shared.localized(cls.rawValue)
                    sharePayload = RPGShareCardPayload(
                        headline: winnerTitle == "VICTORY!" ? "ARENA CHAMPION" : "ARENA CLASH",
                        subtitle: AppLanguageManager.shared.localizedFormat("%@ · PvP Duel", localizedClass),
                        heroName: char?.username ?? "Hero",
                        heroClass: cls,
                        level: char?.level ?? 1,
                        metricValue: AppLanguageManager.shared.localized(winnerTitle),
                        metricLabel: "DUEL RESULT",
                        funComparison: AppLanguageManager.shared.localizedFormat("Earned %@ and %@ in 60s combat", xpText, goldText),
                        xpGained: xpNumeric,
                        goldGained: goldNumeric,
                        streakDays: char?.unwrappedStreak ?? 1
                    )
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text("SHARE DUEL CARD")
                    }
                }
                .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, biome: .royalKingdom))

                Button(action: {
                    HapticManager.medium()
                    closeAction()
                }) {
                    Text("CONFIRM & CLOSE")
                        .tracking(1.0)
                }
                .buttonStyle(KingdomGoldButtonStyle())
            }
            .royalCard(cornerRadius: 24, padding: 24, accentColor: accentColor)
            .padding(.horizontal, 26)
            .readableContainer(maxWidth: 480)
        }
        .sheet(item: $sharePayload) { payload in
            RPGShareReceiptSheet(payload: payload)
        }
    }
}

struct BossRaidResultOverlay: View {
    @ObservedObject var engine = BattleEngine.shared
    let winnerTitle: String
    let closeAction: () -> Void
    @State private var sharePayload: RPGShareCardPayload? = nil

    private var settledRewards: (xp: Int, gold: Int)? {
        if case let .settled(xp, gold) = engine.raidRewardSettlement {
            return (xp, gold)
        }
        return nil
    }
    private var bossXP: Int { settledRewards?.xp ?? 0 }
    private var bossGold: Int { settledRewards?.gold ?? 0 }

    var body: some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Text(LocalizedStringKey(winnerTitle))
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .foregroundStyle(winnerTitle == "VICTORY!" ? Theme.kingdomGoldBright : Theme.danger)

                VStack(spacing: 12) {
                    Text(winnerTitle == "VICTORY!" ? "BOSS DEFEATED" : "YOU FELL IN BATTLE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)

                    if winnerTitle == "VICTORY!" {
                        if case .settling = engine.raidRewardSettlement {
                            ProgressView()
                                .tint(Theme.kingdomGoldBright)
                                .padding(.vertical, 8)
                        } else if case .failed = engine.raidRewardSettlement {
                            Text("Couldn't confirm raid rewards. Check your connection.")
                                .font(.caption)
                                .foregroundStyle(Theme.danger)
                                .multilineTextAlignment(.center)
                        } else {
                            HStack(spacing: 24) {
                                RewardBadge(icon: "star.fill", value: "+\(bossXP) XP", color: Theme.success)
                                RewardBadge(icon: Theme.goldCoinIcon, value: "+\(bossGold) Gold", color: Theme.kingdomGoldBright)
                            }
                        }

                        if let droppedLoot = engine.droppedLoot {
                            Divider()
                                .background(Theme.border)
                                .padding(.vertical, 6)

                            Text("LOOT SECURED")
                                .font(.system(.caption, design: .monospaced).weight(.black))
                                .foregroundStyle(droppedLoot.rarity.color)

                            HStack(spacing: 14) {
                                ItemIconView(item: droppedLoot, fallbackIcon: "shield.fill")
                                    .frame(width: 44, height: 44)
                                    .foregroundStyle(droppedLoot.rarity.color)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(droppedLoot.rarity.color, lineWidth: 1.5)
                                    )

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(droppedLoot.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("\(droppedLoot.rarity.rawValue) \(droppedLoot.slot.rawValue)")
                                        .font(.caption)
                                        .foregroundStyle(droppedLoot.rarity.color)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    } else {
                        Text("The Boss proved too powerful. Train harder and challenge again.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .tavernCard(cornerRadius: 16, padding: 16, accentColor: Theme.kingdomGold, showMoss: false)

                if winnerTitle == "VICTORY!" {
                    Button(action: {
                        let char = FirebaseService.shared.currentCharacter
                        let cls = char?.selectedClass ?? .swordsman
                        let bossName = AppLanguageManager.shared.localized(engine.activeBoss?.name ?? "Raid Boss")
                        sharePayload = RPGShareCardPayload(
                            headline: "BOSS VANQUISHED",
                            subtitle: bossName,
                            heroName: char?.username ?? "Hero",
                            heroClass: cls,
                            level: char?.level ?? 1,
                            metricValue: AppLanguageManager.shared.localized("VICTORY"),
                            metricLabel: "RAID STATUS",
                            funComparison: engine.droppedLoot.map {
                                AppLanguageManager.shared.localizedFormat("Secured %@!", AppLanguageManager.shared.localized($0.name))
                            } ?? AppLanguageManager.shared.localizedFormat("Defeated %@", bossName),
                            xpGained: bossXP,
                            goldGained: bossGold,
                            streakDays: char?.unwrappedStreak ?? 1
                        )
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text("SHARE RAID CARD")
                        }
                    }
                    .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, biome: .royalKingdom))
                }

                Button(action: {
                    HapticManager.medium()
                    closeAction()
                }) {
                    Text("CONFIRM & CLOSE")
                        .tracking(1.0)
                }
                .buttonStyle(KingdomGoldButtonStyle())
            }
            .royalCard(cornerRadius: 24, padding: 24, accentColor: winnerTitle == "VICTORY!" ? Theme.kingdomGoldBright : Theme.danger)
            .padding(.horizontal, 26)
            .readableContainer(maxWidth: 480)
        }
        .sheet(item: $sharePayload) { payload in
            RPGShareReceiptSheet(payload: payload)
        }
    }
}

// 7. PvP 1v1 Leaderboards list view (uses .forest background)
struct PvPLeaderboardView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @State private var isLoading: Bool = false
    
    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .arena)
            Color.black.opacity(0.5)
                .ignoresSafeArea()
            
            VStack(spacing: 16) {
                Spacer()
                    .frame(height: 60)
                
                Text("1V1 PVP LEADERBOARDS")
                    .font(.system(.headline, design: .monospaced))
                    .fontWeight(.black)
                    .foregroundColor(Theme.textPrimary)
                    .tracking(2)
                    .glow(color: Theme.accent.opacity(0.35), radius: 8)
                
                ScrollView {
                    VStack(spacing: 8) {
                        let _ = firebaseService.blockedUsersRevision
                        let players = (firebaseService.leaderboards["pvp_1v1"] ?? [])
                            .filter { !BlockedUsersStore.isBlocked($0.id) }
                        if isLoading {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: Theme.primary))
                                    .scaleEffect(1.3)
                                Text("Loading PvP rankings...")
                                    .font(.caption)
                                    .foregroundColor(Theme.textMuted)
                            }
                            .padding(.top, 60)
                        } else if players.isEmpty {
                            VStack(spacing: 12) {
                                Image(systemName: "trophy")
                                    .font(.system(size: 36))
                                    .foregroundColor(Theme.textMuted.opacity(0.4))
                                Text("No PvP rankings yet")
                                    .font(.system(.subheadline, design: .monospaced))
                                    .foregroundColor(Theme.textMuted)
                                Text("Win 1v1 duels to appear here!")
                                    .font(.caption)
                                    .foregroundColor(Theme.textMuted.opacity(0.6))
                                Button(action: {
                                    isLoading = true
                                    FirebaseService.shared.fetchLeaderboards(for: ["pvp_1v1"])
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { isLoading = false }
                                }) {
                                    Label("Refresh", systemImage: "arrow.clockwise")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.primary)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(Theme.primary.opacity(0.12))
                                        .cornerRadius(10)
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.primary.opacity(0.3), lineWidth: 1))
                                }
                                .buttonStyle(TactileButtonStyle())
                            }
                            .padding(.top, 40)
                        } else {
                            ForEach(Array(players.enumerated()), id: \.offset) { index, player in
                                let isMe = player.id == FirebaseService.shared.currentCharacter?.id
                                HStack(spacing: 12) {
                                    RankIndicator(rank: index + 1)
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            Text(player.username)
                                                .font(.subheadline)
                                                .fontWeight(.bold)
                                                .foregroundColor(isMe ? Theme.primary : Theme.textPrimary)
                                            if isMe {
                                                Text("YOU")
                                                    .font(.system(size: 8, weight: .black, design: .monospaced))
                                                    .foregroundColor(.white)
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 2)
                                                    .background(Theme.primary)
                                                    .cornerRadius(4)
                                            }
                                        }
                                        Text("Lvl \(player.level) • \(player.selectedClass.rawValue)")
                                            .font(.caption2)
                                            .foregroundColor(player.selectedClass.themeColor)
                                    }
                                    
                                    Spacer()
                                    
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Label("\(player.unwrappedPvPTrophies)", systemImage: "trophy.fill")
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundColor(Theme.healerColor)
                                            .fontWeight(.bold)
                                        
                                        Text("\(player.unwrappedPvPWins) Wins")
                                            .font(.system(size: 10, design: .default))
                                            .foregroundColor(Theme.textSecondary)
                                    }

                                    if !isMe {
                                        PlayerSafetyMenu(
                                            targetUid: player.id,
                                            displayName: player.username,
                                            contextLabel: "Player"
                                        )
                                    }
                                }
                                .padding()
                                .background(isMe ? Theme.primary.opacity(0.15) : Theme.cardBackground.opacity(0.85))
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(isMe ? Theme.primary.opacity(0.6) : (index < 3 ? Theme.warning.opacity(0.3) : Theme.border), lineWidth: isMe ? 1.5 : 1)
                                )
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 60)
                }
            }
        }
        .onAppear {
            isLoading = true
            FirebaseService.shared.fetchLeaderboards(for: ["pvp_1v1"])
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { isLoading = false }
        }
    }
}

struct StoryModePromptInlineView: View {
    let selectSolo: () -> Void
    let selectCoop: () -> Void
    let onCancel: () -> Void
    
    var body: some View {
        VStack(spacing: 24) {
            Text("STORY CAMPAIGN MODE")
                .font(.system(.title3, design: .monospaced))
                .fontWeight(.black)
                .foregroundColor(Theme.textPrimary)
                .tracking(2)
                .glow(color: Theme.primary.opacity(0.4), radius: 8)
            
            Text("Choose how you want to conquer the 40 fitness islands")
                .font(.caption)
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            VStack(spacing: 16) {
                Button(action: selectSolo) {
                    HStack {
                        Image(systemName: "person.fill")
                        Text("SOLO ADVENTURE")
                            .fontWeight(.bold)
                    }
                    .font(.system(.subheadline, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Theme.primary)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                    .shadow(color: Theme.primary.opacity(0.3), radius: 8, y: 4)
                }
                .buttonStyle(TactileButtonStyle())
                
                Button(action: selectCoop) {
                    HStack {
                        Image(systemName: "person.2.fill")
                        Text("CO-OP WITH A FRIEND")
                            .fontWeight(.bold)
                    }
                    .font(.system(.subheadline, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Theme.healerColor)
                    .foregroundColor(.white)
                    .cornerRadius(12)
                    .shadow(color: Theme.healerColor.opacity(0.3), radius: 8, y: 4)
                }
                .buttonStyle(TactileButtonStyle())
            }
            .padding(.horizontal)
            
            Button(action: {
                onCancel()
            }) {
                Text("CANCEL")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(Theme.danger)
                    .fontWeight(.bold)
                    .padding(.top, 8)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(24)
        .background(Theme.cardBackground.opacity(0.85))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Theme.border, lineWidth: 1)
        )
        .padding(.horizontal, 32)
    }
}

struct StoryInviteFriendsInlineView: View {
    @Binding var invitedFriend: String?
    let onCompleted: () -> Void
    let onCancel: () -> Void
    
    @StateObject private var vm = FriendsVM()
    
    var body: some View {
        VStack(spacing: 20) {
            Text("INVITE STORY COMPANION")
                .font(.system(.headline, design: .monospaced))
                .fontWeight(.black)
                .foregroundColor(Theme.textPrimary)
                .tracking(1.5)
            
            if vm.isLoading {
                ProgressView()
                    .frame(height: 100)
            } else if vm.friends.isEmpty {
                Text("No friends available")
                    .foregroundColor(Theme.textSecondary)
                    .frame(height: 100)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(vm.friends) { friend in
                            let friendClass = friend.selectedClass
                            let isOnline = friend.isOnline
                            
                            HStack {
                                Circle()
                                    .fill(friendClass.themeColor.opacity(0.15))
                                    .frame(width: 38, height: 38)
                                    .overlay(
                                        Image(systemName: "person.fill")
                                            .foregroundColor(friendClass.themeColor)
                                    )
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(friend.username)
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .foregroundColor(Theme.textPrimary)
                                    Text("\(isOnline ? "Online" : "Offline") • Lvl \(friend.level) \(friendClass.rawValue)")
                                        .font(.system(size: 8))
                                        .foregroundColor(isOnline ? Theme.success : Theme.textSecondary)
                                }
                                
                                Spacer()
                                
                                Button(action: {
                                    invitedFriend = friend.username
                                    onCompleted()
                                }) {
                                    Text("INVITE")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .foregroundColor(isOnline ? .white : .gray)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 6)
                                        .background(isOnline ? Theme.primary : Color.gray.opacity(0.3))
                                        .cornerRadius(8)
                                }
                                .buttonStyle(TactileButtonStyle())
                                .disabled(!isOnline)
                            }
                            .padding()
                            .background(Theme.secondaryCard)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Theme.border, lineWidth: 0.5)
                            )
                        }
                    }
                }
                .frame(maxHeight: 250)
            }
            
            Button(action: {
                onCancel()
            }) {
                Text("CANCEL")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(Theme.danger)
                    .fontWeight(.bold)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(24)
        .background(Theme.cardBackground.opacity(0.85))
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Theme.border, lineWidth: 1)
        )
        .padding(.horizontal, 24)
    }
}

struct StoryMapView: View {
    let isCoop: Bool
    let coopFriend: String?
    let onBack: () -> Void
    let onSelectStage: (Int) -> Void

    @ObservedObject var firebaseService = FirebaseService.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var routeDrawProgress: CGFloat = 0.0

    private var activeStage: Int {
        firebaseService.currentCharacter?.storyStage ?? 1
    }

    private func stageCoordinate(for stage: Int, width: CGFloat) -> CGPoint {
        let clampedW = max(280, width)
        let leftX = clampedW * 0.30
        let rightX = clampedW * 0.70
        let xOffset: CGFloat = stage % 2 == 0 ? rightX : leftX
        let yPos: CGFloat = CGFloat(41 - stage) * 110
        return CGPoint(x: xOffset, y: yPos)
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .mountain, isAnimated: false)
                .ignoresSafeArea()
            Color.black.opacity(0.32)
                .ignoresSafeArea()

            GeometryReader { mapGeo in
                let contentWidth = min(mapGeo.size.width, 520)
                let coords = (1...40).map { stageCoordinate(for: $0, width: contentWidth) }

                ScrollViewReader { scrollProxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            ZStack(alignment: .top) {
                                VStack(spacing: 0) {
                                    Spacer().frame(height: 55)
                                    ForEach(0..<40, id: \.self) { index in
                                        let stage = 40 - index
                                        Color.clear
                                            .frame(width: 10, height: 110)
                                            .id(stage)
                                    }
                                    Spacer().frame(height: 55)
                                }

                                // Faint unvisited trail
                                Path { path in
                                    if !coords.isEmpty {
                                        path.move(to: coords[0])
                                        for i in 1..<coords.count {
                                            path.addLine(to: coords[i])
                                        }
                                    }
                                }
                                .stroke(style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [10, 8]))
                                .foregroundStyle(Theme.border)

                                // Animated golden ink path up to active stage
                                let unlockedCount = min(coords.count, max(1, activeStage))
                                Path { path in
                                    if unlockedCount > 1 {
                                        path.move(to: coords[0])
                                        for i in 1..<unlockedCount {
                                            path.addLine(to: coords[i])
                                        }
                                    }
                                }
                                .trim(from: 0, to: reduceMotion ? 1.0 : routeDrawProgress)
                                .stroke(
                                    LinearGradient(
                                        colors: [Theme.mossBright, Theme.kingdomGoldBright],
                                        startPoint: .bottom,
                                        endPoint: .top
                                    ),
                                    style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                                )

                                MapDecoratorView(x: contentWidth * 0.16, y: 3900, icon: "tree.fill")
                                MapDecoratorView(x: contentWidth * 0.84, y: 3600, icon: "mountain.2.fill")
                                MapDecoratorView(x: contentWidth * 0.16, y: 3000, icon: "tree.fill")
                                MapDecoratorView(x: contentWidth * 0.85, y: 2400, icon: "tent.fill")
                                MapDecoratorView(x: contentWidth * 0.20, y: 1800, icon: "tree.fill")
                                MapDecoratorView(x: contentWidth * 0.82, y: 1200, icon: "bonfire.fill")
                                MapDecoratorView(x: contentWidth * 0.16, y: 600, icon: "tree.fill")

                                ForEach(1...40, id: \.self) { stage in
                                    let isUnlocked = stage <= activeStage
                                    let isCompleted = stage < activeStage
                                    let isBoss = stage % 10 == 0
                                    let coord = coords[stage - 1]

                                    StoryStageTile(
                                        stage: stage,
                                        isUnlocked: isUnlocked,
                                        isCompleted: isCompleted,
                                        isBoss: isBoss,
                                        action: {
                                            onSelectStage(stage)
                                        }
                                    )
                                    .position(x: coord.x, y: coord.y)
                                }
                            }
                            .frame(width: contentWidth, height: 4510)
                            .frame(maxWidth: .infinity)

                            Color.clear.frame(height: 115)
                        }
                    }
                    .task {
                        try? await Task.sleep(for: .milliseconds(250))
                        withAnimation(.easeOut(duration: 0.7)) {
                            scrollProxy.scrollTo(activeStage, anchor: .center)
                        }
                        withAnimation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.85)) {
                            routeDrawProgress = 1.0
                        }
                    }
                }
            }

            // Map Top Bar
            VStack {
                HStack {
                    Button(action: onBack) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                            Text("BACK")
                        }
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.tavernWoodDark.opacity(0.9))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("40 FITNESS ISLANDS")
                            .font(.system(.caption, design: .monospaced).weight(.black))
                            .foregroundStyle(Theme.kingdomGoldBright)

                        if isCoop, let name = coopFriend {
                            Text("CO-OP COMPANION: \(name)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(Theme.mossBright)
                        } else {
                            Text("SOLO EXPEDITION")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .tavernCard(cornerRadius: 12, padding: 0, accentColor: Theme.kingdomGold, showMoss: false)
                }
                .padding(.horizontal)
                .padding(.top, 14)
                .readableContainer()

                Spacer()
            }

            SubscreenPixelCompanionView(kind: .campaignWen, bottomPadding: 24)
                .zIndex(80)
        }
    }
}

// 3D Isometric Map Stage Tile
struct StoryStageTile: View {
    let stage: Int
    let isUnlocked: Bool
    let isCompleted: Bool
    let isBoss: Bool
    let action: () -> Void

    private var isVolcanic: Bool { stage > 20 }
    private var isActiveCurrent: Bool { isUnlocked && !isCompleted }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    if isActiveCurrent {
                        Circle()
                            .stroke(Theme.kingdomGoldBright.opacity(0.65), lineWidth: 2)
                            .frame(width: (isBoss ? 78 : 64), height: (isBoss ? 78 : 64))
                    }
                    // Bevel Depth Shadow Layer
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isVolcanic
                            ? Color(red: 0.25, green: 0.1, blue: 0.1) // Obsidian deep red depth
                            : Color(red: 0.35, green: 0.25, blue: 0.15) // Forest dirt soil depth
                        )
                        .frame(width: isBoss ? 64 : 50, height: isBoss ? 64 : 50)
                        .offset(y: 6) // Creates 3D look
                    
                    // Main Beveled Platform Face
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(
                            colors: isUnlocked
                                ? (isCompleted
                                    ? (isVolcanic
                                        ? [Color(red: 0.22, green: 0.22, blue: 0.24), Color(red: 0.12, green: 0.12, blue: 0.14)] // volcanic black obsidian
                                        : [Theme.success, Color(red: 0.18, green: 0.65, blue: 0.28)]) // pasture forest grass green
                                    : [Color.yellow, Color.orange]) // active next cell
                                : [Color.gray.opacity(0.6), Color.gray.opacity(0.45)],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                        .frame(width: isBoss ? 64 : 50, height: isBoss ? 64 : 50)
                        .overlay(
                            Group {
                                // Volcano lava crack cracks (Stages 21-40)
                                if isVolcanic && isUnlocked {
                                    VolcanicCracksOverlay(isBoss: isBoss)
                                }
                            }
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(isUnlocked
                                    ? (isBoss ? Theme.danger : Theme.primary.opacity(0.8))
                                    : Theme.border,
                                    lineWidth: isBoss ? 2.5 : 1.5
                                )
                        )
                        .glow(color: isUnlocked ? (isBoss ? Theme.danger.opacity(0.6) : Theme.primary.opacity(0.35)) : .clear, radius: 8)
                    
                    // Emblems / Indicators inside Platform Face
                    VStack {
                        if isBoss {
                            VStack(spacing: 2) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(isUnlocked ? Theme.danger : .white.opacity(0.7))
                                Text("\(stage)")
                                    .font(.system(size: 13, weight: .black, design: .monospaced))
                                    .foregroundColor(.white)
                                    .shadow(color: .black, radius: 3)
                            }
                        } else if isCompleted {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                        } else {
                            Text("\(stage)")
                                .font(.system(.subheadline, design: .monospaced))
                                .fontWeight(.black)
                                .foregroundColor(.white)
                        }
                    }
                }
                
                Text(isBoss ? "BOSS \(stage)" : "STAGE \(stage)")
                    .font(.system(size: 8, design: .monospaced))
                    .fontWeight(.bold)
                    .foregroundColor(isUnlocked ? Theme.textPrimary : Theme.textMuted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.55))
                    .cornerRadius(4)
            }
        }
        .buttonStyle(TactileButtonStyle())
        .disabled(!isUnlocked)
    }
}

// Glowing lava veins for volcanic obsidian tiles
struct VolcanicCracksOverlay: View {
    let isBoss: Bool
    
    var body: some View {
        GeometryReader { geo in
            Path { path in
                // Draw jagged lava fissure paths
                path.move(to: CGPoint(x: geo.size.width * 0.15, y: geo.size.height * 0.25))
                path.addLine(to: CGPoint(x: geo.size.width * 0.45, y: geo.size.height * 0.55))
                path.addLine(to: CGPoint(x: geo.size.width * 0.35, y: geo.size.height * 0.85))
                
                path.move(to: CGPoint(x: geo.size.width * 0.85, y: geo.size.height * 0.15))
                path.addLine(to: CGPoint(x: geo.size.width * 0.6, y: geo.size.height * 0.65))
                path.addLine(to: CGPoint(x: geo.size.width * 0.75, y: geo.size.height * 0.85))
            }
            .stroke(Color.orange, lineWidth: 1.5)
            .glow(color: Color.orange.opacity(0.8), radius: 3)
        }
    }
}

// Preparation Countdown Screen
struct StoryStagePrepView: View {
    let stage: Int
    let isCoop: Bool
    let coopFriend: String?
    let onStartWorkout: (CharacterClass, Int, Int) -> Void
    
    @State private var timeRemaining: Int = 25
    @State private var selectedExerciseIndex: Int = 0
    @State private var timer: Timer? = nil
    @State private var pulse: Bool = false
    @Environment(\.dismiss) private var dismiss
    
    private var isBoss: Bool { stage % 10 == 0 }
    
    // Choose all exercises for the stage
    private var eligibleExercises: [CharacterClass] {
        return CharacterClass.allCases
    }
    
    private var bossMaxHP: Int {
        if stage == 10 { return 2500 }
        if stage == 20 { return 5000 }
        if stage == 30 { return 7500 }
        if stage == 40 { return 10000 }
        return stage * 150
    }
    
    private func damagePerRep(for cls: CharacterClass) -> Int {
        switch cls {
        case .archer: return 10 + stage * 2
        case .mage: return 15 + stage * 3
        case .swordsman: return 30 + stage * 4
        case .healer: return 20 + stage * 3
        }
    }
    
    var body: some View {
        ZStack {
            // Background
            AnimatedBackgroundView(backgroundType: .mountain)
            
            // Subtle animated glow in background
            RadialGradient(
                colors: [(isBoss ? Theme.danger : Theme.primary).opacity(0.15), .clear],
                center: .top,
                startRadius: 50,
                endRadius: 500
            )
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        // Header
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: isBoss ? "flame.fill" : "bolt.shield.fill")
                                Text(isBoss ? "BOSS PREPARATION" : "PREPARATION ARENA")
                                Image(systemName: isBoss ? "flame.fill" : "bolt.shield.fill")
                            }
                            .font(.system(size: 11, design: .monospaced))
                            .fontWeight(.black)
                            .foregroundColor(isBoss ? Theme.danger : Theme.primary)
                            .tracking(2)
                            
                            Text("STAGE \(stage): \(stageName(for: stage).uppercased())")
                                .font(.system(size: 20, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                                .glow(color: (isBoss ? Theme.danger : Theme.primary).opacity(0.3), radius: 8)
                        }
                        .padding(.top, 24)
                        
                        // Countdown Timer Card
                        VStack(spacing: 8) {
                            Text("STARTING WORKOUT IN")
                                .font(.system(size: 10, design: .monospaced))
                                .fontWeight(.bold)
                                .foregroundColor(Theme.textSecondary)
                            
                            Text("\(timeRemaining)")
                                .font(.system(size: 72, weight: .black, design: .monospaced))
                                .foregroundColor(isBoss ? Theme.danger : Theme.accent)
                                .glow(color: (isBoss ? Theme.danger : Theme.accent).opacity(0.6), radius: 15)
                                .scaleEffect(pulse ? 1.05 : 1.0)
                                .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: pulse)
                            
                            Text("SECONDS")
                                .font(.system(size: 10, design: .monospaced))
                                .fontWeight(.bold)
                                .foregroundColor(Theme.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .background(
                            ZStack {
                                RoundedRectangle(cornerRadius: 24)
                                    .fill(Theme.cardBackground.opacity(0.8))
                                RoundedRectangle(cornerRadius: 24)
                                    .stroke(LinearGradient(colors: [(isBoss ? Theme.danger : Theme.accent).opacity(0.5), .clear], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
                            }
                        )
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
                        .padding(.horizontal)
                        
                        // Target HP indicator
                        VStack(spacing: 6) {
                            HStack {
                                Text("STAGE TARGET HP")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(Theme.textSecondary)
                                Spacer()
                                Text("\(bossMaxHP) HP")
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                            
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.white.opacity(0.1))
                                    .frame(height: 10)
                                
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(isBoss ? Theme.danger : Theme.primary)
                                    .frame(height: 10)
                                    .glow(color: (isBoss ? Theme.danger : Theme.primary).opacity(0.5), radius: 6)
                            }
                        }
                        .padding(.horizontal, 20)
                        
                        // Exercise choices
                        VStack(alignment: .leading, spacing: 12) {
                            Text("CHOOSE COMBAT ATTACK")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                                .tracking(1)
                                .padding(.horizontal, 20)
                            
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                ForEach(0..<eligibleExercises.count, id: \.self) { idx in
                                    let cls = eligibleExercises[idx]
                                    let isSelected = selectedExerciseIndex == idx
                                    let rawDMG = damagePerRep(for: cls)
                                    let dmg = isCoop ? Int(Double(rawDMG) * 1.25) : rawDMG
                                    let repsNeeded = Int(ceil(Double(bossMaxHP) / Double(dmg)))
                                    
                                    Button(action: {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                            selectedExerciseIndex = idx
                                        }
                                    }) {
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack {
                                                ZStack {
                                                    Circle()
                                                        .fill(cls.themeColor.opacity(isSelected ? 0.2 : 0.05))
                                                        .frame(width: 32, height: 32)
                                                    
                                                    Image(systemName: cls.iconName)
                                                        .font(.system(size: 14, weight: .bold))
                                                        .foregroundColor(cls.themeColor)
                                                }
                                                Spacer()
                                                if isSelected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundColor(cls.themeColor)
                                                        .font(.system(size: 16))
                                                }
                                            }
                                            
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(cls.rawValue.uppercased())
                                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                                    .foregroundColor(isSelected ? .white : Theme.textPrimary)
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.8)
                                                
                                                Text(cls.primaryExercise)
                                                    .font(.system(size: 9, weight: .medium))
                                                    .foregroundColor(Theme.textSecondary)
                                            }
                                            
                                            HStack(alignment: .bottom) {
                                                VStack(alignment: .leading, spacing: 0) {
                                                    Text("+\(dmg) DMG")
                                                        .font(.system(size: 9, weight: .bold))
                                                        .foregroundColor(Theme.textMuted)
                                                }
                                                Spacer()
                                                Text("\(repsNeeded) Reps")
                                                    .font(.system(size: 13, weight: .black, design: .monospaced))
                                                    .foregroundColor(isSelected ? cls.themeColor : .white.opacity(0.8))
                                            }
                                        }
                                        .padding(14)
                                        .background(
                                            RoundedRectangle(cornerRadius: 16)
                                                .fill(isSelected ? Theme.secondaryCard.opacity(0.8) : Theme.cardBackground.opacity(0.5))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .stroke(isSelected ? cls.themeColor : Color.white.opacity(0.05), lineWidth: isSelected ? 2 : 1)
                                        )
                                        .shadow(color: isSelected ? cls.themeColor.opacity(0.2) : .clear, radius: 8, y: 4)
                                        .scaleEffect(isSelected ? 1.02 : 1.0)
                                    }
                                    .buttonStyle(TactileButtonStyle())
                                }
                            }
                            .padding(.horizontal, 20)
                            
                            if isCoop {
                                HStack {
                                    Spacer()
                                    Label("+25% Co-op Damage Buff Active", systemImage: "person.2.fill")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.success)
                                        .padding(.top, 4)
                                    Spacer()
                                }
                            }
                        }
                        
                        Spacer().frame(height: 10)
                    }
                }
                
                // Action buttons fixed at bottom
                VStack(spacing: 12) {
                    let activeClass = eligibleExercises[selectedExerciseIndex]
                    
                    Button(action: {
                        HapticManager.medium()
                        startWorkout()
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "bolt.fill")
                            Text("SKIP & START WORKOUT")
                        }
                    }
                    .buttonStyle(RPGPrimaryButtonStyle(colors: activeClass.gradientColors))
                    
                    Button(action: {
                        dismiss()
                    }) {
                        Text("CANCEL EXPEDITION")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(Theme.textSecondary)
                            .padding(.vertical, 10)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
                .padding(.top, 16)
                .background(
                    LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                )
            }
        }
        .onAppear {
            pulse = true
            startTimeCountdown()
        }
        .onDisappear {
            timer?.invalidate()
        }
    }
    
    private func startTimeCountdown() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            if timeRemaining > 0 {
                timeRemaining -= 1
            } else {
                timer?.invalidate()
                startWorkout()
            }
        }
    }
    
    private func startWorkout() {
        timer?.invalidate()
        let cls = eligibleExercises[selectedExerciseIndex]
        let dmg = isCoop ? Int(Double(damagePerRep(for: cls)) * 1.25) : damagePerRep(for: cls)
        onStartWorkout(cls, bossMaxHP, dmg)
    }
    
    private func classIcon(for cls: CharacterClass) -> String {
        cls.iconName
    }
    
    private func stageName(for stage: Int) -> String {
        if stage % 10 == 0 {
            if stage == 10 { return "Gorgon's Behemoth Isle" }
            if stage == 20 { return "Dark Lord's Spire" }
            if stage == 30 { return "Ice Colossus Cave" }
            return "Final Volcanic Peak"
        }
        let descriptors = ["Whispering", "Sunken", "Crimson", "Shadowy", "Frozen", "Volcanic", "Forgotten", "Glimmering", "Haunted", "Emerald"]
        let nouns = ["Isle", "Atoll", "Reef", "Rock", "Cove", "Shoal", "Bay", "Peak", "Haven", "Sanctuary"]
        let desc = descriptors[stage % descriptors.count]
        let noun = nouns[stage % nouns.count]
        return "\(desc) \(noun)"
    }
}

struct StoryWinOverlay: View {
    let stage: Int
    let xp: Int
    let gold: Int
    var isDailyCapReached: Bool = false
    let closeAction: () -> Void
    @State private var sharePayload: RPGShareCardPayload? = nil

    var body: some View {
        ZStack {
            Color.black.opacity(0.86)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Text("STAGE CONQUERED!")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.kingdomGoldBright)

                Text("You defeated the defender of Stage \(stage) and advanced on the adventure map.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                VStack(spacing: 12) {
                    if isDailyCapReached && xp == 0 && gold == 0 {
                        Text("DAILY REWARD LIMIT REACHED")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.warning)
                        Text("You have reached today's 5-stage Story reward cap. Come back tomorrow for more XP & Gold!")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    } else {
                        Text("REWARDS EARNED")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)

                        HStack(spacing: 20) {
                            RewardBadge(icon: "star.fill", value: "+\(xp) XP", color: Theme.success)
                            RewardBadge(icon: Theme.goldCoinIcon, value: "+\(gold) Gold", color: Theme.kingdomGoldBright)
                        }
                    }
                }
                .tavernCard(cornerRadius: 14, padding: 14, accentColor: Theme.kingdomGold, showMoss: false)

                Button(action: {
                    let char = FirebaseService.shared.currentCharacter
                    let cls = char?.selectedClass ?? .swordsman
                    let localizedClass = AppLanguageManager.shared.localized(cls.rawValue)
                    sharePayload = RPGShareCardPayload(
                        headline: "ISLAND CONQUERED",
                        subtitle: AppLanguageManager.shared.localizedFormat("Story Stage %d · %@", stage, localizedClass),
                        heroName: char?.username ?? "Hero",
                        heroClass: cls,
                        level: char?.level ?? 1,
                        metricValue: AppLanguageManager.shared.localizedFormat("STAGE %d", stage),
                        metricLabel: "EXPEDITION PROGRESS",
                        funComparison: AppLanguageManager.shared.localizedFormat("Earned +%d XP and +%d Gold", xp, gold),
                        xpGained: xp,
                        goldGained: gold,
                        streakDays: char?.unwrappedStreak ?? 1
                    )
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                        Text("SHARE STAGE VICTORY")
                    }
                }
                .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, biome: .royalKingdom))

                Button("CONTINUE ADVENTURE", action: closeAction)
                    .buttonStyle(KingdomGoldButtonStyle())
            }
            .royalCard(cornerRadius: 24, padding: 24, accentColor: Theme.kingdomGoldBright)
            .padding(.horizontal, 26)
            .readableContainer(maxWidth: 480)
        }
        .sheet(item: $sharePayload) { payload in
            RPGShareReceiptSheet(payload: payload)
        }
    }
}

struct MapDecoratorView: View {
    let x: CGFloat
    let y: CGFloat
    let icon: String
    
    var body: some View {
        Image(systemName: icon)
            .font(.title3)
            .foregroundColor(Theme.textMuted.opacity(0.3))
            .position(x: x, y: y)
    }
}

struct MatchmakingClassPickerSheet: View {
    let onSelected: (CharacterClass) -> Void
    let accentColor: Color
    @Environment(\.dismiss) private var dismiss
    @State private var tempClassSelection: CharacterClass = .swordsman
    
    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .arena, isAnimated: false)
            
            VStack(spacing: 20) {
                // Header
                VStack(spacing: 6) {
                    Text("PVP MATCHMAKING PREPARATION")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                        .tracking(1.5)
                        .padding(.top, 24)
                    
                    Text("CHOOSE COMBAT CLASS")
                        .font(.system(.title3, design: .monospaced))
                        .fontWeight(.black)
                        .foregroundColor(Theme.textPrimary)
                }
                
                Text("Choose your combat class and exercise for this 60-second Arena duel. Clean AI-tracked reps power your attacks!")
                    .font(.caption2)
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 6)
                
                // 2x2 Grid of classes
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(CharacterClass.allCases) { charClass in
                        let isSelected = tempClassSelection == charClass
                        Button(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                tempClassSelection = charClass
                            }
                        }) {
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle()
                                        .fill(charClass.themeColor.opacity(isSelected ? 0.25 : 0.08))
                                        .frame(width: 44, height: 44)
                                    
                                    Image(systemName: charClass.iconName)
                                        .font(.title3)
                                        .foregroundColor(charClass.themeColor)
                                }
                                .glow(color: isSelected ? charClass.themeColor.opacity(0.3) : .clear, radius: 5)
                                
                                VStack(spacing: 2) {
                                    Text(charClass.rawValue.uppercased())
                                        .font(.system(.caption, design: .monospaced))
                                        .fontWeight(.black)
                                        .foregroundColor(isSelected ? Theme.textPrimary : Theme.textSecondary)
                                    
                                    Text(charClass.primaryExercise.uppercased())
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .foregroundColor(isSelected ? charClass.themeColor : Theme.textMuted)
                                }
                            }
                            .padding(.vertical, 14)
                            .frame(maxWidth: .infinity)
                            .background(isSelected ? Theme.secondaryCard.opacity(0.85) : Theme.cardBackground.opacity(0.6))
                            .cornerRadius(14)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(isSelected ? charClass.themeColor : Theme.border, lineWidth: isSelected ? 2 : 1)
                            )
                            .scaleEffect(isSelected ? 1.02 : 0.98)
                        }
                        .buttonStyle(TactileButtonStyle())
                    }
                }
                .padding(.horizontal, 24)
                
                // Exercise detail preview
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .foregroundColor(tempClassSelection.themeColor)
                    Text("ACTIVE COMPETING EXERCISE: \(tempClassSelection.primaryExercise.uppercased())")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(tempClassSelection.themeColor.opacity(0.08))
                .cornerRadius(10)
                .padding(.horizontal, 24)
                
                Spacer()
                
                // Start button
                Button(action: {
                    HapticManager.medium()
                    dismiss()
                    onSelected(tempClassSelection)
                }) {
                    Text("FIND EQUAL-EXERCISE MATCH")
                        .tracking(1.2)
                }
                .buttonStyle(RPGPrimaryButtonStyle(colors: tempClassSelection.gradientColors))
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            if let userClass = FirebaseService.shared.currentCharacter?.selectedClass {
                tempClassSelection = userClass
            }
        }
    }
    
    private func classIcon(for cls: CharacterClass) -> String {
        cls.iconName
    }
}

struct BattleArenaView_Previews: PreviewProvider {
    static var previews: some View {
        BattleArenaView()
    }
}
