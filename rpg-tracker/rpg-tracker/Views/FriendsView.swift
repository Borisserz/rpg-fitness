import SwiftUI

struct FriendsView: View {
    @StateObject private var vm = FriendsVM()
    @Environment(\.dismiss) var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var firebaseService: FirebaseService
    @EnvironmentObject var multiplayerService: MultiplayerService

    private enum FriendsSheet: Identifiable {
        case teamLobby
        case report(Character)

        var id: String {
            switch self {
            case .teamLobby: return "teamLobby"
            case .report(let player): return "report_\(player.id)"
            }
        }
    }

    private enum FriendsAlert: Identifiable {
        case removeFriend(Character)
        case blockPlayer(Character)

        var id: String {
            switch self {
            case .removeFriend(let player): return "remove_\(player.id)"
            case .blockPlayer(let player): return "block_\(player.id)"
            }
        }
    }

    @State private var activeSheet: FriendsSheet? = nil
    @State private var pendingTeamInviteUids: [String] = []
    @State private var isStartingTeamLobby: Bool = false
    @State private var isStartingDuel: Bool = false
    @State private var activeAlert: FriendsAlert? = nil
    @State private var ugcToast: String? = nil
    @State private var ugcToastTask: Task<Void, Never>? = nil
    @State private var inFlightPlayerIds: Set<String> = []
    @FocusState private var searchFocused: Bool

    var isEmbedded: Bool = false

    var body: some View {
        ZStack {
            if !isEmbedded {
                AnimatedBackgroundView(backgroundType: .tavern, isAnimated: false)
            }

            VStack(spacing: 0) {
                if !isEmbedded {
                    HStack {
                        RPGCloseButton(action: { dismiss() }, biome: .tavernMoss)

                        Spacer()

                        VStack(spacing: 2) {
                            Text("FRIENDS")
                                .font(.system(.headline, design: .monospaced).weight(.black))
                                .foregroundStyle(Theme.kingdomGoldBright)
                            if !vm.friendRequests.isEmpty {
                                Text("\(vm.friendRequests.count) requests")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.warning)
                            }
                        }

                        Spacer()

                        shareInviteLinkButton
                    }
                    .padding(.horizontal)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                } else {
                    HStack {
                        if !vm.friendRequests.isEmpty {
                            Text("\(vm.friendRequests.count) FRIEND REQUESTS")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.warning)
                        } else {
                            Text("FIND TAVERN ALLIES")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        shareInviteLinkButton
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                }

                // Search bar
                HStack(spacing: 10) {
                    Image(systemName: vm.searchIsLoading ? "arrow.triangle.2.circlepath" : "magnifyingglass")
                        .foregroundStyle(Theme.kingdomGold)
                        .font(.body.bold())

                    TextField("Search by username or ID", text: $vm.searchText)
                        .font(.system(.body, design: .default))
                        .foregroundStyle(Theme.textPrimary)
                        .focused($searchFocused)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    if !vm.searchText.isEmpty {
                        Button { vm.searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .tavernCard(
                    cornerRadius: 14,
                    padding: 0,
                    accentColor: searchFocused ? Theme.kingdomGoldBright : nil,
                    showMoss: false
                )
                .padding(.horizontal)
                .padding(.bottom, 12)

                if vm.isLoading && vm.friends.isEmpty && vm.friendRequests.isEmpty {
                    Spacer()
                    ProgressView()
                        .tint(Theme.kingdomGoldBright)
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 20) {
                            if !vm.searchText.isEmpty {
                                searchResultsSection
                            } else {
                                if !vm.friendRequests.isEmpty {
                                    requestsSection
                                }
                                friendsListSection
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 120)
                    }
                    .refreshable {
                        await vm.refreshAsync()
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .readableContainer()
        }
        .onAppear {
            vm.refresh()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .teamLobby:
                TeamLobbyView(onBattleStarted: { dismiss() })
                    .environmentObject(multiplayerService)
                    .environmentObject(firebaseService)
            case .report(let target):
                ReportUserSheet(targetUsername: target.username) { reason in
                    firebaseService.submitUserReport(targetUid: target.id, reason: reason) { ok, err in
                        if ok {
                            HapticManager.success()
                            showUgcToast(AppLanguageManager.shared.localized("Report submitted. Thank you."))
                        } else {
                            HapticManager.warning()
                            showUgcToast(err ?? AppLanguageManager.shared.localized("Could not submit report."))
                        }
                    }
                }
            }
        }
        .onChange(of: multiplayerService.isSearching) { _, searching in
            if searching && !isEmbedded { dismiss() }
        }
        .onChange(of: multiplayerService.activeBattle) { _, battle in
            if battle != nil && !isEmbedded { dismiss() }
        }
        .alert(
            friendsAlertTitle(for: activeAlert),
            isPresented: Binding(
                get: { activeAlert != nil },
                set: { if !$0 { activeAlert = nil } }
            ),
            presenting: activeAlert
        ) { alert in
            switch alert {
            case .removeFriend(let target):
                Button("Remove Friend", role: .destructive) {
                    Task { await firebaseService.removeFriendByUid(target.id) }
                    HapticManager.medium()
                    activeAlert = nil
                }
                Button("Cancel", role: .cancel) { activeAlert = nil }
            case .blockPlayer(let target):
                Button("Block Player", role: .destructive) {
                    firebaseService.blockUser(uid: target.id)
                    HapticManager.warning()
                    showUgcToast(AppLanguageManager.shared.localizedFormat("Blocked %@.", target.username))
                    activeAlert = nil
                }
                Button("Cancel", role: .cancel) { activeAlert = nil }
            }
        } message: { alert in
            switch alert {
            case .removeFriend:
                Text("You can always send them a new friend request later.")
            case .blockPlayer:
                Text("Blocked players are hidden from search, requests, and duels. You can unblock them anytime in Profile.")
            }
        }
        .onChange(of: firebaseService.lastActionError) { _, err in
            if let err, !err.isEmpty {
                showUgcToast(err)
            }
        }
        .overlay(alignment: .top) {
            if let msg = ugcToast {
                FloatingToastView(message: msg)
                    .padding(.top, 16)
                    .allowsHitTesting(false)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func showUgcToast(_ message: String) {
        ugcToastTask?.cancel()
        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
            ugcToast = message
        }
        ugcToastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            if ugcToast == message {
                withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                    ugcToast = nil
                }
            }
        }
    }

    private func friendsAlertTitle(for alert: FriendsAlert?) -> LocalizedStringKey {
        switch alert {
        case .removeFriend(let target):
            return "Remove \(target.username)?"
        case .blockPlayer(let target):
            return "Block \(target.username)?"
        case nil:
            return ""
        }
    }

    @ViewBuilder
    private func ugcMoreMenu(for player: Character, includeRemoveFriend: Bool = false) -> some View {
        Menu {
            if includeRemoveFriend {
                Button(role: .destructive) {
                    HapticManager.warning()
                    activeAlert = .removeFriend(player)
                } label: {
                    Label("Remove Friend", systemImage: "person.crop.circle.badge.minus")
                }
            }
            Button(role: .destructive) {
                HapticManager.warning()
                activeAlert = .blockPlayer(player)
            } label: {
                Label("Block Player", systemImage: "nosign")
            }
            Button {
                activeSheet = .report(player)
            } label: {
                Label("Report Player", systemImage: "exclamationmark.bubble")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.textSecondary)
                .frame(minWidth: 44, minHeight: 44)
                .background(Theme.tavernWoodDark)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More actions for \(player.username)")
    }

    @ViewBuilder
    private var shareInviteLinkButton: some View {
        if let char = firebaseService.currentCharacter,
           let inviteUrl = URL(string: "rpgfitness://friend?uid=\(char.id)") {
            ShareLink(
                item: inviteUrl,
                subject: Text("FitRPG — Add me!"),
                message: Text("Tap to add me as a friend in FitRPG!")
            ) {
                HStack(spacing: 6) {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 14, weight: .bold))
                    Text("Invite")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(Theme.kingdomGoldBright)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.royalObsidian.opacity(0.9))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
            }
        }
    }

    @ViewBuilder
    private var searchResultsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SEARCH RESULTS")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .tracking(1.6)
                Spacer()
                if !vm.searchResults.isEmpty {
                    Text("\(vm.searchResults.count) found")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            if vm.searchText.count < 2 {
                Text("Type at least 2 characters to search")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)
            } else if vm.searchIsLoading {
                HStack {
                    Spacer()
                    ProgressView().tint(Theme.kingdomGoldBright)
                    Spacer()
                }
                .padding(.top, 20)
            } else if vm.searchResults.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "person.slash")
                        .font(.largeTitle)
                        .foregroundStyle(Theme.textMuted)
                    Text("No players found for \"\(vm.searchText)\"")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
            } else {
                ForEach(vm.searchResults) { player in
                    searchResultRow(player: player)
                }
            }
        }
    }

    @ViewBuilder
    private var requestsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("FRIEND REQUESTS", systemImage: "bell.badge.fill")
                .font(.system(size: 11, weight: .black, design: .monospaced))
                .foregroundStyle(Theme.warning)
                .tracking(1.6)

            ForEach(vm.friendRequests) { req in
                friendRequestRow(char: req)
            }
        }
    }

    @ViewBuilder
    private var friendsListSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MY SQUAD (\(vm.friends.count))")
                .font(.system(size: 11, weight: .black, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1.6)

            if vm.friends.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "person.2.slash")
                        .font(.system(size: 40))
                        .foregroundStyle(Theme.textMuted)
                    Text("No allies yet.")
                        .font(.system(.headline, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                    Text("Search for players or tap Invite to add Tavern allies!")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 36)
            } else {
                ForEach(vm.friends) { friend in
                    friendRow(char: friend)
                }
            }
        }
    }

    @ViewBuilder
    private func searchResultRow(player: Character) -> some View {
        let alreadyFriend = vm.isFriend(player.id)
        let pending = vm.hasPendingRequest(to: player.id)
        let incomingReq = vm.isIncomingRequest(from: player.id)

        HStack(spacing: 12) {
            ZStack {
                if let av = player.avatarName, let uiImg = loadLocalAvatar(named: av) {
                    Image(platformImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())
                } else {
                    Circle()
                        .fill(player.selectedClass.themeColor.opacity(0.18))
                        .frame(width: 48, height: 48)
                    Image(systemName: player.selectedClass.iconName)
                        .font(.title3)
                        .foregroundStyle(player.selectedClass.themeColor)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(player.username)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("Lv. \(player.level)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                    Text("•").foregroundStyle(Theme.textMuted)
                    Text(LocalizedStringKey(player.selectedClass.rawValue))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(player.selectedClass.themeColor)
                }
            }

            Spacer()

            let isBusy = inFlightPlayerIds.contains(player.id)
            if incomingReq {
                Button {
                    guard !isBusy else { return }
                    inFlightPlayerIds.insert(player.id)
                    vm.acceptRequest(from: player.id)
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.5))
                        inFlightPlayerIds.remove(player.id)
                    }
                } label: {
                    Label("Accept", systemImage: "checkmark")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.mossBright)
                        .clipShape(Capsule())
                }
                .buttonStyle(TactileButtonStyle())
                .disabled(isBusy)
                .opacity(isBusy ? 0.6 : 1.0)
            } else if alreadyFriend {
                Label("Friends", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.success)
            } else if pending {
                Label("Pending", systemImage: "clock")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.warning)
            } else {
                Button {
                    guard !isBusy else { return }
                    inFlightPlayerIds.insert(player.id)
                    vm.sendFriendRequest(to: player.id)
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.5))
                        inFlightPlayerIds.remove(player.id)
                    }
                } label: {
                    Label("Add", systemImage: "person.badge.plus")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: "1B1206"))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.kingdomGoldBright)
                        .clipShape(Capsule())
                }
                .buttonStyle(TactileButtonStyle())
                .disabled(isBusy)
                .opacity(isBusy ? 0.6 : 1.0)
            }
            ugcMoreMenu(for: player)
        }
        .tavernCard(cornerRadius: 16, padding: 14, accentColor: player.selectedClass.themeColor, showMoss: false)
    }

    @ViewBuilder
    private func friendRequestRow(char: Character) -> some View {
        HStack(spacing: 12) {
            ZStack {
                if let av = char.avatarName, let uiImg = loadLocalAvatar(named: av) {
                    Image(platformImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())
                } else {
                    Circle()
                        .fill(char.selectedClass.themeColor.opacity(0.18))
                        .frame(width: 48, height: 48)
                    Image(systemName: char.selectedClass.iconName)
                        .font(.title3)
                        .foregroundStyle(char.selectedClass.themeColor)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(char.username)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text("Lv. \(char.level)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                    Text("•").foregroundStyle(Theme.textMuted)
                    Text(LocalizedStringKey(char.selectedClass.rawValue))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(char.selectedClass.themeColor)
                }
            }

            Spacer()

            let isBusy = inFlightPlayerIds.contains(char.id)
            HStack(spacing: 10) {
                Button(action: {
                    guard !isBusy else { return }
                    inFlightPlayerIds.insert(char.id)
                    vm.acceptRequest(from: char.id)
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.5))
                        inFlightPlayerIds.remove(char.id)
                    }
                }) {
                    Image(systemName: "checkmark")
                        .font(.body.bold())
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Theme.mossBright)
                        .clipShape(Circle())
                }
                .buttonStyle(TactileButtonStyle())
                .disabled(isBusy)
                .opacity(isBusy ? 0.6 : 1.0)
                .accessibilityLabel("Accept friend request")

                Button(action: {
                    guard !isBusy else { return }
                    inFlightPlayerIds.insert(char.id)
                    vm.declineRequest(from: char.id)
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(1.5))
                        inFlightPlayerIds.remove(char.id)
                    }
                }) {
                    Image(systemName: "xmark")
                        .font(.body.bold())
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(Theme.tavernWoodDark)
                        .clipShape(Circle())
                }
                .buttonStyle(TactileButtonStyle())
                .disabled(isBusy)
                .opacity(isBusy ? 0.6 : 1.0)
                .accessibilityLabel("Decline friend request")

                ugcMoreMenu(for: char)
            }
        }
        .tavernCard(cornerRadius: 16, padding: 14, accentColor: Theme.warning, showMoss: false)
    }

    @ViewBuilder
    private func friendRow(char: Character) -> some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    if let avatarName = char.avatarName, let uiImg = loadLocalAvatar(named: avatarName) {
                        Image(platformImage: uiImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 50, height: 50)
                            .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(char.selectedClass.themeColor.opacity(0.18))
                            .frame(width: 50, height: 50)
                        Image(systemName: char.selectedClass.iconName)
                            .font(.title3.bold())
                            .foregroundStyle(char.selectedClass.themeColor)
                    }
                }
                .overlay(Circle().stroke(char.selectedClass.themeColor.opacity(0.7), lineWidth: 1.5))

                Circle()
                    .fill(char.isOnline ? Theme.success : Theme.textMuted)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(Theme.background, lineWidth: 2))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(char.username)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                HStack(spacing: 4) {
                    Text(LocalizedStringKey(char.isOnline ? "ONLINE" : "OFFLINE"))
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundStyle(char.isOnline ? Theme.success : Theme.textMuted)
                    Text("•").foregroundStyle(Theme.textMuted)
                    Text("Lv. \(char.level)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                    Text("•").foregroundStyle(Theme.textMuted)
                    Text(LocalizedStringKey(char.selectedClass.rawValue))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(char.selectedClass.themeColor)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button {
                    guard !isStartingDuel else { return }
                    firebaseService.applyEnergyRegenIfNeeded()
                    guard (firebaseService.currentCharacter?.energy ?? 0) >= 10 else {
                        HapticManager.warning()
                        FitRPGAudioEngine.shared.play(.uiErrorSoft)
                        showUgcToast(AppLanguageManager.shared.localized("Not enough energy for a duel (need 10)."))
                        return
                    }
                    isStartingDuel = true
                    HapticManager.medium()
                    FitRPGAudioEngine.shared.play(.duelChallengeHorn)
                    MultiplayerService.shared.challengeFriend(friendUid: char.id, friendName: char.username)
                    if !isEmbedded {
                        dismiss()
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1200))
                        isStartingDuel = false
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "bolt.fill")
                            .font(.caption.bold())
                        Text("1v1")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                    }
                    .foregroundStyle(Color(hex: "1B1206"))
                    .frame(width: 44, height: 44)
                    .background(Theme.kingdomGoldBright)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(isStartingDuel)
                .opacity(isStartingDuel ? 0.65 : 1.0)
                .buttonStyle(TactileButtonStyle())
                .accessibilityLabel("Challenge \(char.username) to 1v1")

                Button {
                    guard !isStartingTeamLobby else { return }
                    firebaseService.applyEnergyRegenIfNeeded()
                    guard (firebaseService.currentCharacter?.energy ?? 0) >= 10 else {
                        HapticManager.warning()
                        FitRPGAudioEngine.shared.play(.uiErrorSoft)
                        showUgcToast(AppLanguageManager.shared.localized("Not enough energy! 3v3 requires 10 Energy."))
                        return
                    }
                    HapticManager.medium()
                    FitRPGAudioEngine.shared.play(.duelChallengeHorn)
                    isStartingTeamLobby = true
                    pendingTeamInviteUids = [char.id]
                    Task { @MainActor in
                        defer { isStartingTeamLobby = false }
                        guard let ticketId = await MultiplayerService.shared.initTeamLobbyAndWait(), !ticketId.isEmpty else {
                            pendingTeamInviteUids.removeAll { $0 == char.id }
                            if let err = MultiplayerService.shared.matchmakingError, !err.isEmpty {
                                showUgcToast(err)
                            }
                            return
                        }
                        MultiplayerService.shared.sendTeamInvite(uid: char.id, friendName: char.username)
                        activeSheet = .teamLobby
                    }
                } label: {
                    VStack(spacing: 2) {
                        if isStartingTeamLobby {
                            ProgressView().controlSize(.mini).tint(.white)
                        } else {
                            Image(systemName: "person.3.fill")
                                .font(.caption.bold())
                            Text("3v3")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.mossBright)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(isStartingTeamLobby)
                .buttonStyle(TactileButtonStyle())
                .accessibilityLabel("Invite \(char.username) to 3v3")

                ugcMoreMenu(for: char, includeRemoveFriend: true)
            }
        }
        .tavernCard(cornerRadius: 16, padding: 14, accentColor: char.isOnline ? char.selectedClass.themeColor : nil, showMoss: false)
    }
}

struct ReportUserSheet: View {
    let targetUsername: String
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedReason = "harassment"
    @State private var details = ""

    private let reasons: [(id: String, label: String)] = [
        ("harassment", "Harassment"),
        ("spam", "Spam"),
        ("hate", "Hate speech"),
        ("sexual", "Sexual content"),
        ("violence", "Violence"),
        ("other", "Other")
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Report \(targetUsername)")
                        .font(.headline)
                }
                Section("Reason") {
                    Picker("Reason", selection: $selectedReason) {
                        ForEach(reasons, id: \.id) { reason in
                            Text(LocalizedStringKey(reason.label)).tag(reason.id)
                        }
                    }
                    .pickerStyle(.inline)
                }
                Section("Details (optional)") {
                    TextField("What happened?", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: details) { _, newValue in
                            if newValue.count > 170 {
                                details = String(newValue.prefix(170))
                            }
                        }
                }
            }
            .navigationTitle("Report Player")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Submit") {
                        var reason = selectedReason
                        let trimmed = details.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            reason += ": \(trimmed)"
                        }
                        onSubmit(String(reason.prefix(200)))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
