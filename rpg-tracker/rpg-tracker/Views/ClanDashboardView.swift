import Combine
import SwiftUI

struct ClanDashboardView: View {
    @Binding var currentTab: Int
    @StateObject private var viewModel = ClanVM()
    @State private var selectedTab = 0 // 0: My Clan, 1: Leaderboards, 2: Friends
    @State private var selectedMemberForDetail: ClanMember? = nil

    var body: some View {
        ZStack {
            Color.clear.ignoresSafeArea()

            VStack(spacing: 0) {
                PillSegmentPicker(
                    selection: $selectedTab,
                    items: ["CLAN SOCIAL", "LEADERBOARDS", "FRIENDS"],
                    accentColor: Theme.kingdomGoldBright
                )
                .padding(.horizontal)
                .padding(.top, 16)
                .padding(.bottom, 8)
                .readableContainer()
                .uberEntrance(index: 0, offsetY: 8)

                if selectedTab == 0 {
                    ScrollView(showsIndicators: false) {
                        Group {
                            if let clan = viewModel.userClan {
                                ActiveClanView(
                                    clan: clan,
                                    viewModel: viewModel,
                                    selectedMemberForDetail: $selectedMemberForDetail
                                )
                            } else {
                                NoClanView(viewModel: viewModel)
                            }
                        }
                        .readableContainer()
                    }
                } else if selectedTab == 1 {
                    LeaderboardListView(viewModel: viewModel)
                        .readableContainer()
                } else {
                    FriendsView(isEmbedded: true)
                        .environmentObject(FirebaseService.shared)
                        .environmentObject(MultiplayerService.shared)
                }
            }

            if let member = selectedMemberForDetail {
                ClanTavernMemberDetailModal(member: member) {
                    withAnimation {
                        selectedMemberForDetail = nil
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
                .zIndex(90)
            }

            if let result = viewModel.showWarResults {
                WarResultOverlay(result: result) {
                    withAnimation {
                        viewModel.showWarResults = nil
                    }
                }
                .zIndex(100)
            }
        }
        .hideNavigationBar()
    }
}

// 1. View when player doesn't belong to any clan
struct NoClanView: View {
    @ObservedObject var viewModel: ClanVM
    @ObservedObject private var firebaseService = FirebaseService.shared
    @State private var showCreateClanSheet: Bool = false
    @State private var clanQuery: String = ""
    @State private var joiningClanId: String? = nil

    private var filteredClans: [Clan] {
        let q = clanQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return viewModel.searchResults }
        return viewModel.searchResults.filter {
            $0.name.lowercased().contains(q) || $0.description.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 16) {
                ZStack {
                    UbernaturalOrbitalAura(
                        primaryColor: Theme.kingdomGold,
                        secondaryColor: Theme.kingdomGoldBright,
                        diameter: 96,
                        lineWidth: 1.6
                    )
                    ClanEmblemView(emblem: "shield.fill", size: 78)
                }
                .padding(.top, 6)

                Text("YOU ARE NOT IN A CLAN")
                    .font(.system(.headline, design: .monospaced).weight(.black))
                    .foregroundStyle(Theme.kingdomGoldBright)
                    .tracking(1.4)

                Text("Form or join a guild with other heroes to unlock passive buffs, raid rewards, and guild wars.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .padding(.horizontal)

                Button(action: {
                    HapticManager.medium()
                    showCreateClanSheet = true
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "shield.lefthalf.filled")
                        Text("CREATE A NEW CLAN")
                            .tracking(1.0)
                    }
                }
                .buttonStyle(KingdomGoldButtonStyle())
            }
            .royalCard(cornerRadius: 22, padding: 18, accentColor: Theme.kingdomGold)
            .uberSheen(cornerRadius: 22, color: Theme.kingdomGoldBright, period: 5.5)
            .padding(.horizontal)
            .padding(.top, 12)
            .uberEntrance(index: 1)
            .uberScrollDepth()
            .sheet(isPresented: $showCreateClanSheet) {
                CreateClanSheetView(viewModel: viewModel)
            }

            VStack(alignment: .leading, spacing: 14) {
                Text("RECOMMENDED CLANS")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .tracking(1.5)
                    .padding(.horizontal)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Theme.kingdomGold)
                    TextField("Search guilds by name...", text: $clanQuery)
                        .foregroundStyle(Theme.textPrimary)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .tavernCard(cornerRadius: 12, padding: 0, showMoss: false)
                .padding(.horizontal)

                let _ = FirebaseService.shared.blockedUsersRevision
                ForEach(filteredClans.filter { !BlockedUsersStore.isBlocked($0.leaderId) }) { clan in
                    let isFull = clan.members.count >= clan.maxMembers

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            ClanEmblemView(emblem: clan.emblem, size: 44)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(clan.name.uppercased())
                                    .font(.system(.subheadline, design: .rounded).weight(.black))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)

                                Text(clan.description)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            PlayerSafetyMenu(
                                targetUid: clan.leaderId,
                                displayName: clan.name,
                                contextLabel: "Clan",
                                targetType: "clan",
                                targetClanId: clan.id
                            )

                            let isJoiningThis = joiningClanId == clan.id
                            Button(action: {
                                guard !isFull, joiningClanId == nil else { return }
                                HapticManager.selection()
                                joiningClanId = clan.id
                                viewModel.joinClan(clan)
                                Task { @MainActor in
                                    try? await Task.sleep(for: .seconds(2.0))
                                    if joiningClanId == clan.id { joiningClanId = nil }
                                }
                            }) {
                                Group {
                                    if isJoiningThis {
                                        ProgressView().tint(.white)
                                    } else {
                                        Text(LocalizedStringKey(isFull ? "FULL" : "JOIN"))
                                            .font(.system(.caption, design: .monospaced).weight(.black))
                                    }
                                }
                                .padding(.horizontal, 16)
                                .frame(minWidth: 68, minHeight: 44)
                                .background(isFull ? Color.gray.opacity(0.2) : Theme.mossBright)
                                .foregroundStyle(isFull ? Theme.textMuted : .white)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(TactileButtonStyle())
                            .disabled(isFull || joiningClanId != nil)
                        }

                        Divider().background(Theme.border)

                        HStack(spacing: 16) {
                            Label("\(clan.members.count)/\(clan.maxMembers) members", systemImage: "person.3.fill")
                            Spacer()
                            Label("\(clan.trophies)", systemImage: "trophy.fill")
                                .foregroundStyle(Theme.kingdomGoldBright)
                        }
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                    }
                    .tavernCard(cornerRadius: 18, padding: 16, accentColor: Theme.mossBright, showMoss: true)
                    .padding(.horizontal)
                }
            }

            Spacer().frame(height: 160)
        }
    }
}

// Popup to configure and establish a clan
struct CreateClanSheetView: View {
    @ObservedObject var viewModel: ClanVM
    @Environment(\.dismiss) private var dismiss
    @State private var validationError: String? = nil
    @State private var isCreating: Bool = false
    @FocusState private var isDescriptionFocused: Bool
    
    let emblems = [
        "shield.fill", "flame.fill", "bolt.fill", "crown.fill",
        "leaf.fill", "drop.fill", "heart.fill", "wand.and.stars"
    ]
    
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                HStack {
                    Color.clear.frame(width: 44, height: 44)
                    Spacer()
                    Text("FOUND A NEW CLAN")
                        .font(.system(.headline, design: .monospaced))
                        .fontWeight(.black)
                        .foregroundColor(Theme.textPrimary)
                        .tracking(1.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer()
                    RPGCloseButton(action: { dismiss() }, biome: .tavernMoss)
                }
                .padding(.horizontal)
                .padding(.top, 16)
                
                // Name Input
                VStack(alignment: .leading, spacing: 8) {
                    Text("CLAN NAME")
                        .font(.system(size: 10, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundColor(Theme.textSecondary)
                    
                    TextField("Enter clan name...", text: $viewModel.clanNameInput)
                        .padding()
                        .background(Theme.secondaryCard)
                        .cornerRadius(10)
                        .foregroundColor(Theme.textPrimary)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Theme.border, lineWidth: 1)
                        )
                }
                .padding(.horizontal)
                
                // Description Input
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("CLAN DESCRIPTION")
                            .font(.system(size: 10, design: .monospaced))
                            .fontWeight(.bold)
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Text("\(viewModel.clanDescriptionInput.count)/200")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(viewModel.clanDescriptionInput.count > 200 ? Theme.danger : Theme.textMuted)
                    }
                    
                    ZStack(alignment: .topLeading) {
                        if viewModel.clanDescriptionInput.isEmpty {
                            Text("Describe your clan's goals, requirements, and style...")
                                .font(.caption)
                                .foregroundColor(Theme.textMuted)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)
                        }
                        
                        TextEditor(text: Binding(
                            get: { viewModel.clanDescriptionInput },
                            set: { if $0.count <= 200 { viewModel.clanDescriptionInput = $0 } }
                        ))
                        .focused($isDescriptionFocused)
                        .font(.caption)
                        .foregroundColor(Theme.textPrimary)
                        .padding(8)
                        .frame(height: 84)
                        .scrollContentBackground(.hidden)
                        .background(Theme.secondaryCard)
                        .cornerRadius(10)
                        .toolbar {
                            ToolbarItemGroup(placement: .keyboard) {
                                Spacer()
                                Button(AppLanguageManager.shared.localized("Done")) {
                                    isDescriptionFocused = false
                                }
                            }
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Theme.border, lineWidth: 1)
                    )
                }
                .padding(.horizontal)
                
                // Emblem Selection Grid
                VStack(alignment: .leading, spacing: 12) {
                    Text("SELECT CLAN EMBLEM")
                        .font(.system(size: 10, design: .monospaced))
                        .fontWeight(.bold)
                        .foregroundColor(Theme.textSecondary)
                        .padding(.horizontal)
                    
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 16) {
                        ForEach(emblems, id: \.self) { emblem in
                            let isSelected = viewModel.clanEmblemInput == emblem
                            Button(action: {
                                viewModel.clanEmblemInput = emblem
                            }) {
                                ClanEmblemView(emblem: emblem, size: 54, isSelected: isSelected)
                            }
                            .buttonStyle(TactileButtonStyle())
                        }
                    }
                    .padding(.horizontal)
                }
                
                VStack(spacing: 12) {
                    if let validationError {
                        Text(LocalizedStringKey(validationError))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Theme.danger)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Button(action: {
                        guard !isCreating else { return }
                        guard let cleanedName = UGCText.clanName(viewModel.clanNameInput) else {
                            validationError = "Use 2–24 letters or numbers. No links or offensive words."
                            return
                        }
                        viewModel.clanNameInput = cleanedName
                        let rawDesc = viewModel.clanDescriptionInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !rawDesc.isEmpty {
                            guard let cleanedDesc = UGCText.clanDescription(rawDesc) else {
                                validationError = "Description must be under 200 characters with no links or offensive words."
                                return
                            }
                            viewModel.clanDescriptionInput = cleanedDesc
                        }
                        validationError = nil
                        isCreating = true
                        viewModel.createClan { result in
                            isCreating = false
                            switch result {
                            case .success:
                                dismiss()
                            case .failure(let error):
                                validationError = error.localizedDescription
                            }
                        }
                    }) {
                        HStack(spacing: 8) {
                            if isCreating {
                                ProgressView().tint(.white)
                            }
                            Text("ESTABLISH CLAN")
                                .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Theme.primary)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .buttonStyle(TactileButtonStyle())
                    .disabled(isCreating || viewModel.clanNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity((isCreating || viewModel.clanNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? 0.6 : 1.0)
                    
                    Button(action: {
                        dismiss()
                    }) {
                        Text("CANCEL")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Theme.danger)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .readableContainer()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
    }
}

// 2. Active clan home panel
struct ActiveClanView: View {
    let clan: Clan
    @ObservedObject var viewModel: ClanVM
    @ObservedObject private var firebaseService = FirebaseService.shared
    @Binding var selectedMemberForDetail: ClanMember?

    @State private var isEditingDescription: Bool = false
    @State private var editedDescription: String = ""
    @State private var descriptionError: String? = nil
    @State private var showWarBattle: Bool = false
    @State private var showSettings: Bool = false
    @State private var showLeaveConfirm: Bool = false
    @FocusState private var isDescriptionFocused: Bool

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 16) {
                HStack(spacing: 14) {
                    ZStack {
                        UbernaturalOrbitalAura(
                            primaryColor: Theme.kingdomGold,
                            secondaryColor: Theme.kingdomGoldBright,
                            diameter: 70,
                            lineWidth: 1.5
                        )
                        ClanEmblemView(emblem: clan.emblem, size: 56)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(clan.name.uppercased())
                            .font(.system(.title3, design: .rounded).weight(.black))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .tracking(0.8)

                        Text("ID: \(clan.id)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)

                        HStack(spacing: 6) {
                            Text("\(AppLanguageManager.shared.localized("LVL")) \(clan.level)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Theme.kingdomGoldBright)
                                .foregroundStyle(Color(hex: "1B1206"))
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                            Text("\(clan.xp) / \(clan.level * 2500) XP")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .monospacedDigit()
                        }
                    }

                    Spacer()

                    Label("\(clan.trophies)", systemImage: "trophy.fill")
                        .font(.system(.headline, design: .monospaced).weight(.black))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .monospacedDigit()
                }

                if isEditingDescription {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("EDIT CLAN DESCRIPTION")
                                .font(.system(size: 10, design: .monospaced).weight(.bold))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Text("\(editedDescription.count)/150")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(editedDescription.count > 150 ? Theme.danger : Theme.textMuted)
                        }

                        ZStack(alignment: .topLeading) {
                            if editedDescription.isEmpty {
                                Text("Enter clan description...")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textMuted)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 12)
                            }

                            TextEditor(text: Binding(
                                get: { editedDescription },
                                set: { if $0.count <= 150 { editedDescription = $0 } }
                            ))
                            .focused($isDescriptionFocused)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .padding(8)
                            .frame(height: 76)
                            .scrollContentBackground(.hidden)
                            .background(Theme.royalObsidian)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .toolbar {
                                ToolbarItemGroup(placement: .keyboard) {
                                    Spacer()
                                    Button(AppLanguageManager.shared.localized("Done")) {
                                        isDescriptionFocused = false
                                    }
                                }
                            }
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1)
                        )

                        if let descriptionError {
                            Text(LocalizedStringKey(descriptionError))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.danger)
                        }

                        HStack(spacing: 8) {
                            Button("SAVE") {
                                let clean = editedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard let safe = UGCText.clanDescription(clean) else {
                                    descriptionError = "Description must be under 150 characters with no links or offensive words."
                                    return
                                }
                                descriptionError = nil
                                viewModel.updateClanDescription(description: safe)
                                isEditingDescription = false
                            }
                            .buttonStyle(TavernMossButtonStyle(colors: [Theme.mossBright, Theme.mossDark], verticalPadding: 9))

                            Button("CANCEL") {
                                descriptionError = nil
                                isEditingDescription = false
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, verticalPadding: 9, biome: .tavernMoss))
                        }
                    }
                    .padding(.vertical, 4)
                } else {
                    HStack(alignment: .top) {
                        Text(clan.description)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(3)

                        Spacer()

                        if clan.leaderId == FirebaseService.shared.currentCharacter?.id {
                            Button(action: {
                                editedDescription = clan.description
                                isEditingDescription = true
                            }) {
                                Image(systemName: "pencil")
                                    .font(.caption.bold())
                                    .foregroundStyle(Theme.kingdomGoldBright)
                                    .frame(width: 44, height: 44)
                                    .background(Theme.royalObsidian)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.4), lineWidth: 1))
                                    .contentShape(Circle())
                            }
                            .buttonStyle(TactileButtonStyle())
                            .accessibilityLabel("Edit clan description")
                        }
                    }
                }

                HStack {
                    Spacer()
                    if clan.leaderId == FirebaseService.shared.currentCharacter?.id {
                        Button(action: { showSettings = true }) {
                            HStack(spacing: 6) {
                                Image(systemName: "gearshape.fill")
                                Text("CLAN SETTINGS")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                            }
                            .foregroundStyle(Color(hex: "1B1206"))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Theme.kingdomGoldBright)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactileButtonStyle())
                    } else {
                        Button(action: { showLeaveConfirm = true }) {
                            HStack(spacing: 6) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                Text("LEAVE CLAN")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(Theme.danger.opacity(0.85))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactileButtonStyle())
                    }
                }

                ClanTreasuryCard(clan: clan, viewModel: viewModel)
                    .uberEntrance(index: 2)
                    .uberScrollDepth()
                ClanBuffsCard(clan: clan, viewModel: viewModel)
                    .uberEntrance(index: 3)
                    .uberScrollDepth()
                ClanRaidBossCard(clan: clan)
                    .uberEntrance(index: 4)
                    .uberScrollDepth()
                ClanTavernSceneCard(clan: clan, selectedMember: $selectedMemberForDetail)
                    .uberEntrance(index: 5)
                    .uberScrollDepth()

                Divider().background(Theme.border)

                VStack(alignment: .leading, spacing: 12) {
                    Text("CLAN MEMBERS (\(clan.members.count)/\(clan.maxMembers))")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .tracking(1)

                    let _ = FirebaseService.shared.blockedUsersRevision
                    ForEach(clan.members) { member in
                        let isMe = member.id == FirebaseService.shared.currentCharacter?.id
                        let isBlocked = !isMe && BlockedUsersStore.isBlocked(member.id)
                        HStack(spacing: 12) {
                            Circle()
                                .fill(member.characterClass.themeColor.opacity(0.18))
                                .frame(width: 36, height: 36)
                                .overlay(
                                    Image(systemName: member.characterClass.iconName)
                                        .font(.caption.bold())
                                        .foregroundStyle(member.characterClass.themeColor)
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Text(isBlocked ? AppLanguageManager.shared.localized("Blocked Player") : member.username)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(isMe ? Theme.kingdomGoldBright : (isBlocked ? Theme.textMuted : Theme.textPrimary))
                                        .lineLimit(1)
                                    if isMe {
                                        Text("YOU")
                                            .font(.system(size: 8, weight: .black, design: .monospaced))
                                            .foregroundStyle(Color(hex: "1B1206"))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Theme.kingdomGoldBright)
                                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    }
                                }
                                Text("\(AppLanguageManager.shared.localized("LVL")) \(member.level) · \(member.characterClass.localizedName)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(member.repsContributed) \(AppLanguageManager.shared.localized("reps"))")
                                    .font(.system(.caption, design: .monospaced).weight(.bold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .monospacedDigit()

                                HStack(spacing: 4) {
                                    Text(LocalizedStringKey(member.role.rawValue))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(Theme.kingdomGold)

                                    if clan.leaderId == FirebaseService.shared.currentCharacter?.id && !isMe {
                                        Menu {
                                            Button("Transfer Leadership") {
                                                viewModel.changeMemberRole(memberId: member.id, newRole: .leader)
                                            }
                                            Button("Set Officer Rank") {
                                                viewModel.changeMemberRole(memberId: member.id, newRole: .officer)
                                            }
                                            Button("Set Member Rank") {
                                                viewModel.changeMemberRole(memberId: member.id, newRole: .member)
                                            }
                                        } label: {
                                            Image(systemName: "arrow.up.and.down.circle.fill")
                                                .foregroundStyle(Theme.kingdomGoldBright)
                                                .font(.subheadline)
                                                .frame(width: 44, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .accessibilityLabel("Change member role")
                                    }

                                    if !isMe {
                                        PlayerSafetyMenu(
                                            targetUid: member.id,
                                            displayName: member.username,
                                            contextLabel: "Clan Member"
                                        )
                                    }
                                }
                            }
                        }
                        .tavernCard(cornerRadius: 12, padding: 10, accentColor: isMe ? Theme.kingdomGoldBright : member.characterClass.themeColor, showMoss: false)
                    }
                }
            }
            .royalCard(cornerRadius: 20, padding: 16, accentColor: Theme.kingdomGold)
            .uberSheen(cornerRadius: 20, color: Theme.kingdomGoldBright, period: 6.0)
            .padding(.horizontal)
            .padding(.top, 12)
            .uberEntrance(index: 1)

            // Clan War panel
            VStack(alignment: .leading, spacing: 14) {
                Text("CLAN WARS")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .tracking(1.5)
                    .padding(.horizontal)

                if let war = clan.activeWar {
                    VStack(spacing: 14) {
                        if war.phase == .searching {
                            HStack(spacing: 12) {
                                ProgressView().tint(Theme.kingdomGoldBright)
                                Text("SEARCHING FOR OPPONENT...")
                                    .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                            }

                            HStack {
                                LiveCountdownView(targetDate: war.phaseEndsAt, prefix: "Max wait:")
                                Spacer()
                            }

                            Text("If no opponent is found within 45 seconds, a bot rival will be assigned automatically.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)

                            if clan.leaderId == FirebaseService.shared.currentCharacter?.id {
                                Button("CANCEL SEARCH", action: viewModel.cancelWarSearch)
                                    .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, verticalPadding: 10, biome: .tavernMoss))
                                    .disabled(viewModel.isWarActionInFlight)
                                    .opacity(viewModel.isWarActionInFlight ? 0.55 : 1.0)
                            }
                        } else if war.phase == .preparation {
                            HStack {
                                Text(clan.name.uppercased()).font(.system(.caption, design: .monospaced).weight(.black))
                                Spacer()
                                Text("VS").font(.caption).foregroundStyle(Theme.textMuted)
                                Spacer()
                                HStack(spacing: 4) {
                                    Text(war.opponentClanName?.uppercased() ?? "UNKNOWN").font(.system(.caption, design: .monospaced).weight(.black))
                                    if let oppId = war.opponentClanId, !oppId.isEmpty, !oppId.hasPrefix("bot_") {
                                        PlayerSafetyMenu(
                                            targetUid: "",
                                            displayName: war.opponentClanName ?? "Clan",
                                            contextLabel: "Clan",
                                            targetType: "clan",
                                            targetClanId: oppId
                                        )
                                    }
                                }
                            }
                            .foregroundStyle(Theme.textPrimary)

                            Text("PREPARATION PHASE")
                                .font(.system(.subheadline, design: .monospaced).weight(.black))
                                .foregroundStyle(Theme.kingdomGoldBright)

                            LiveCountdownView(targetDate: war.phaseEndsAt, prefix: "War starts in:")
                        } else {
                            HStack {
                                Text(clan.name.uppercased()).font(.system(.caption, design: .monospaced).weight(.black))
                                Spacer()
                                Text("VS").font(.caption).foregroundStyle(Theme.textMuted)
                                Spacer()
                                HStack(spacing: 4) {
                                    Text(war.opponentClanName?.uppercased() ?? "UNKNOWN").font(.system(.caption, design: .monospaced).weight(.black))
                                    if let oppId = war.opponentClanId, !oppId.isEmpty, !oppId.hasPrefix("bot_") {
                                        PlayerSafetyMenu(
                                            targetUid: "",
                                            displayName: war.opponentClanName ?? "Clan",
                                            contextLabel: "Clan",
                                            targetType: "clan",
                                            targetClanId: oppId
                                        )
                                    }
                                }
                            }
                            .foregroundStyle(Theme.textPrimary)

                            HStack(spacing: 14) {
                                Text("\(war.myClanScore)")
                                    .font(.system(.title3, design: .monospaced).weight(.black))
                                    .foregroundStyle(Theme.mossBright)
                                    .monospacedDigit()

                                CombatHealthBarView(
                                    currentHP: war.myClanScore,
                                    maxHP: max(1, war.myClanScore + war.opponentClanScore),
                                    colors: [Theme.mossBright, Theme.kingdomGoldBright],
                                    height: 12
                                )
                                .overlay {
                                    Image(systemName: "bolt.fill")
                                        .font(.system(size: 11, weight: .black))
                                        .foregroundStyle(Theme.kingdomGoldBright)
                                        .shadow(color: .black, radius: 3)
                                }

                                Text("\(war.opponentClanScore)")
                                    .font(.system(.title3, design: .monospaced).weight(.black))
                                    .foregroundStyle(Theme.danger)
                                    .monospacedDigit()
                            }

                            if let mvp = clan.members.max(by: { $0.warScoreContributed < $1.warScoreContributed }), mvp.warScoreContributed > 0 {
                                let mvpName = BlockedUsersStore.isBlocked(mvp.id) ? AppLanguageManager.shared.localized("Hidden Player") : mvp.username
                                HStack {
                                    Image(systemName: "star.fill")
                                        .foregroundStyle(Theme.kingdomGoldBright)
                                        .font(.caption)
                                    Text("MVP: \(mvpName) (\(mvp.warScoreContributed) pts)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(Theme.textSecondary)
                                    Spacer()
                                }
                            }

                            HStack {
                                LiveCountdownView(targetDate: war.phaseEndsAt, prefix: "Ends in:")
                                Spacer()
                                let myMember = clan.members.first { $0.id == FirebaseService.shared.currentCharacter?.id }
                                let attacksUsed = myMember?.warAttacksUsed ?? 0

                                VStack(alignment: .trailing, spacing: 6) {
                                    Text("Attacks: \(attacksUsed)/3")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(attacksUsed >= 3 ? Theme.danger : Theme.textSecondary)

                                    Button(action: { showWarBattle = true }) {
                                        Text("BATTLE (WAR)")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .padding(.horizontal, 14)
                                            .frame(minHeight: 44)
                                            .background(attacksUsed >= 3 ? Color.gray.opacity(0.2) : Theme.danger)
                                            .foregroundStyle(attacksUsed >= 3 ? Theme.textMuted : .white)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                    .buttonStyle(TactileButtonStyle())
                                    .disabled(attacksUsed >= 3)
                                }
                            }
                        }
                    }
                    .tavernCard(cornerRadius: 16, padding: 16, accentColor: Theme.danger, showMoss: false)
                    .padding(.horizontal)
                } else {
                    VStack(spacing: 14) {
                        Text("No active Clan War right now.")
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)

                        if clan.leaderId == FirebaseService.shared.currentCharacter?.id {
                            Button("INITIATE CLAN WAR", action: viewModel.startWar)
                                .buttonStyle(KingdomGoldButtonStyle())
                                .disabled(viewModel.isWarActionInFlight)
                                .opacity(viewModel.isWarActionInFlight ? 0.55 : 1.0)
                        } else {
                            Text("Only the Clan Leader can initiate wars.")
                                .font(.caption)
                                .foregroundStyle(Theme.textMuted)
                        }
                    }
                    .tavernCard(cornerRadius: 16, padding: 16, accentColor: Theme.kingdomGold, showMoss: false)
                    .padding(.horizontal)
                }
            }

            Spacer().frame(height: 160)
        }
        .fullScreenCover(isPresented: $showWarBattle) {
            NavigationStack {
                BattleArenaView(initialPvPType: .clanWar)
            }
        }
        .sheet(isPresented: $showSettings) {
            ClanSettingsView(viewModel: viewModel, clan: clan)
        }
        .alert("Leave \(clan.name)?", isPresented: $showLeaveConfirm) {
            Button("Leave Clan", role: .destructive) {
                viewModel.leaveClan()
                HapticManager.medium()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You will lose access to clan buffs and war rewards until you join another guild.")
        }
    }
}

// 3. Leaderboards View list
struct LeaderboardListView: View {
    @ObservedObject var viewModel: ClanVM
    @ObservedObject private var firebaseService = FirebaseService.shared

    private var activeClassTab: CharacterClass? {
        CharacterClass(rawValue: viewModel.leaderboardType)
    }

    var body: some View {
        let _ = firebaseService.blockedUsersRevision
        let visibleClans = viewModel.leaderboardClans.filter { !BlockedUsersStore.isBlocked($0.leaderId) }
        let visiblePlayers = viewModel.leaderboardPlayers.filter { !BlockedUsersStore.isBlocked($0.id) }
        let isClans = viewModel.leaderboardType == "clans"
        let isEmptyList = isClans ? visibleClans.isEmpty : visiblePlayers.isEmpty
        let isInitialLoading = viewModel.isCurrentLeaderboardLoading && isEmptyList

        VStack(spacing: 12) {
            // Horizontal Category Picker (44pt HIG targets)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    LeaderboardTabBtn(title: AppLanguageManager.shared.localized("GLOBAL"), id: "global", activeId: viewModel.leaderboardType) {
                        viewModel.leaderboardType = "global"
                    }
                    LeaderboardTabBtn(title: AppLanguageManager.shared.localized("PVP 1V1"), id: "pvp_1v1", activeId: viewModel.leaderboardType) {
                        viewModel.leaderboardType = "pvp_1v1"
                    }
                    LeaderboardTabBtn(title: AppLanguageManager.shared.localized("FRIENDS"), id: "friends", activeId: viewModel.leaderboardType) {
                        viewModel.leaderboardType = "friends"
                    }
                    LeaderboardTabBtn(title: AppLanguageManager.shared.localized("CLANS"), id: "clans", activeId: viewModel.leaderboardType) {
                        viewModel.leaderboardType = "clans"
                    }

                    ForEach(CharacterClass.allCases) { cls in
                        LeaderboardTabBtn(title: cls.localizedName.uppercased(), id: cls.rawValue, activeId: viewModel.leaderboardType) {
                            viewModel.leaderboardType = cls.rawValue
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.top, 6)

            if let err = viewModel.currentLeaderboardError, !isEmptyList {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                        .foregroundStyle(Theme.warning)
                    Text(err)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.warning.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal)
            }

            // List of Players / Clans
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 10) {
                    if isInitialLoading {
                        VStack(spacing: 12) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Theme.kingdomGoldBright))
                                .scaleEffect(1.2)
                            Text("Loading rankings...")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                        }
                        .padding(.top, 60)
                    } else if isEmptyList {
                        VStack(spacing: 16) {
                            Image(systemName: isClans ? "shield" : (viewModel.leaderboardType == "friends" ? "person.2" : "trophy"))
                                .font(.system(size: 40))
                                .foregroundStyle(Theme.textMuted.opacity(0.45))

                            if let err = viewModel.currentLeaderboardError {
                                Text(err)
                                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                                    .foregroundStyle(Theme.warning)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            } else {
                                Text("No rankings yet")
                                    .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                    .foregroundStyle(Theme.textMuted)
                                Text("Be the first to compete!")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(Theme.textMuted.opacity(0.7))
                            }

                            Button(action: {
                                HapticManager.selection()
                                Task { await viewModel.refreshCurrentLeaderboard() }
                            }) {
                                Label("Refresh", systemImage: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.kingdomGoldBright)
                                    .padding(.horizontal, 20)
                                    .frame(minHeight: 44)
                                    .background(Theme.kingdomGold.opacity(0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.kingdomGold.opacity(0.4), lineWidth: 1))
                            }
                            .buttonStyle(TactileButtonStyle())
                        }
                        .padding(.top, 44)
                    } else if isClans {
                        ForEach(Array(visibleClans.enumerated()), id: \.element.id) { index, clan in
                            let isMyClan = clan.id == firebaseService.userClan?.id
                            HStack(spacing: 12) {
                                RankIndicator(rank: index + 1)

                                ClanEmblemView(emblem: clan.emblem, size: 38)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(clan.name)
                                            .font(.system(.subheadline, design: .rounded).weight(.black))
                                            .foregroundStyle(isMyClan ? Theme.kingdomGoldBright : Theme.textPrimary)
                                            .lineLimit(1)
                                        if isMyClan {
                                            Text("YOURS")
                                                .font(.system(size: 8, weight: .black, design: .monospaced))
                                                .foregroundStyle(Color(hex: "1B1206"))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(Theme.kingdomGoldBright)
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        }
                                    }
                                    Label("\(clan.members.count)/\(clan.maxMembers)", systemImage: "person.2.fill")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Theme.textSecondary)
                                        .monospacedDigit()
                                }

                                Spacer(minLength: 6)

                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("\(AppLanguageManager.shared.localized("LVL")) \(clan.level)")
                                        .font(.system(.caption, design: .monospaced).weight(.bold))
                                        .foregroundStyle(Theme.textPrimary)
                                        .monospacedDigit()

                                    Label("\(clan.trophies)", systemImage: "trophy.fill")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(Theme.kingdomGoldBright)
                                        .monospacedDigit()
                                }

                                if !isMyClan {
                                    PlayerSafetyMenu(
                                        targetUid: clan.leaderId,
                                        displayName: clan.name,
                                        contextLabel: "Clan",
                                        targetType: "clan",
                                        targetClanId: clan.id
                                    )
                                }
                            }
                            .tavernCard(
                                cornerRadius: 16,
                                padding: 12,
                                accentColor: isMyClan ? Theme.kingdomGoldBright : (index < 3 ? Theme.kingdomGold.opacity(0.7) : nil),
                                showMoss: false
                            )
                            .uberEntrance(index: min(index, 7), trigger: viewModel.leaderboardType)
                        }
                    } else {
                        ForEach(Array(visiblePlayers.enumerated()), id: \.element.id) { index, player in
                            let isMe = player.id == firebaseService.currentCharacter?.id
                            let displayClass = activeClassTab ?? player.selectedClass
                            let displayLevel: Int = {
                                if let cls = activeClassTab {
                                    return player.level(for: cls)
                                } else if viewModel.leaderboardType == "pvp_1v1" {
                                    return player.level
                                } else {
                                    // Global & Friends sort by maxClassLevel across all classes
                                    return player.maxClassLevel
                                }
                            }()

                            HStack(spacing: 11) {
                                RankIndicator(rank: index + 1)

                                LeaderboardPlayerAvatar(
                                    avatarName: player.avatarName,
                                    characterClass: displayClass,
                                    rank: index + 1,
                                    isMe: isMe
                                )

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 5) {
                                        Text(player.username)
                                            .font(.system(.subheadline, design: .rounded).weight(.black))
                                            .foregroundStyle(isMe ? Theme.kingdomGoldBright : Theme.textPrimary)
                                            .lineLimit(1)
                                        if isMe {
                                            Text("YOU")
                                                .font(.system(size: 8, weight: .black, design: .monospaced))
                                                .foregroundStyle(Color(hex: "1B1206"))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(Theme.kingdomGoldBright)
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        }
                                    }
                                    Text(displayClass.localizedName.uppercased())
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(displayClass.themeColor)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 6)

                                VStack(alignment: .trailing, spacing: 3) {
                                    Text("\(AppLanguageManager.shared.localized("LVL")) \(displayLevel)")
                                        .font(.system(.caption, design: .monospaced).weight(.bold))
                                        .foregroundStyle(Theme.textPrimary)
                                        .monospacedDigit()

                                    if viewModel.leaderboardType == "pvp_1v1" {
                                        Label("\(player.unwrappedPvPTrophies)", systemImage: "trophy.fill")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(Theme.kingdomGoldBright)
                                            .monospacedDigit()
                                    } else if let cls = activeClassTab {
                                        Label("\(player.trophies(for: cls))", systemImage: "trophy.fill")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(cls.themeColor)
                                            .monospacedDigit()
                                    } else {
                                        Text("\(player.stats.totalReps) \(AppLanguageManager.shared.localized("reps"))")
                                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(Theme.textSecondary)
                                            .monospacedDigit()
                                    }
                                }

                                if !isMe {
                                    PlayerSafetyMenu(
                                        targetUid: player.id,
                                        displayName: player.username,
                                        contextLabel: "Player"
                                    )
                                }
                            }
                            .tavernCard(
                                cornerRadius: 16,
                                padding: 12,
                                accentColor: isMe ? Theme.kingdomGoldBright : (index < 3 ? Theme.kingdomGold.opacity(0.7) : nil),
                                showMoss: false
                            )
                            .uberEntrance(index: min(index, 7), trigger: viewModel.leaderboardType)
                        }
                    }

                    Spacer()
                        .frame(height: 112) // Clearance for floating tab bar
                }
                .padding(.horizontal)
            }
            .refreshable {
                await viewModel.refreshCurrentLeaderboard()
            }
        }
        .onAppear {
            if viewModel.leaderboardType != "clans" {
                firebaseService.fetchLeaderboards(for: [viewModel.leaderboardType])
            }
        }
    }
}

/// Reusable circular hero avatar for all leaderboard rows (Global, PvP, Class, Friends, World Boss).
struct LeaderboardPlayerAvatar: View {
    let avatarName: String?
    let characterClass: CharacterClass
    var rank: Int = 99
    var isMe: Bool = false
    var size: CGFloat = 38

    private var ringColor: Color {
        if isMe { return Theme.kingdomGoldBright }
        switch rank {
        case 1: return Theme.kingdomGoldBright
        case 2: return Color(hex: "C8D0DC")
        case 3: return Color(hex: "E08E45")
        default: return characterClass.themeColor.opacity(0.45)
        }
    }

    var body: some View {
        let resolvedName = (avatarName?.isEmpty == false ? avatarName : nil) ?? characterClass.defaultAvatarName
        ZStack {
            if let uiImg = loadLocalAvatar(named: resolvedName) {
                Image(platformImage: uiImg)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(characterClass.themeColor.opacity(0.2))
                    .frame(width: size, height: size)
                Image(systemName: characterClass.emblemSymbol)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(characterClass.themeColor)
            }
        }
        .overlay(Circle().stroke(ringColor, lineWidth: (isMe || rank <= 3) ? 1.8 : 1.2))
    }
}

struct LeaderboardTabBtn: View {
    let title: String
    let id: String
    let activeId: String
    let action: () -> Void

    var body: some View {
        let isSelected = id == activeId
        Button(action: {
            HapticManager.selection()
            action()
        }) {
            Text(title)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(isSelected ? Theme.kingdomGoldBright : Theme.cardBackground.opacity(0.9))
                .foregroundStyle(isSelected ? Color(hex: "1B1206") : Theme.textSecondary)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isSelected ? Theme.kingdomGoldBright : Theme.border, lineWidth: 1)
                )
        }
        .buttonStyle(TactileButtonStyle())
    }
}

struct RankIndicator: View {
    let rank: Int
    
    var body: some View {
        ZStack {
            if rank <= 3 {
                Circle()
                    .fill(rankColor(for: rank))
                    .frame(width: 32, height: 32)
                    .shadow(color: rankColor(for: rank).opacity(0.35), radius: 5)
                
                Text("\(rank)")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(rank == 1 ? Color.black : Color.white)
            } else {
                Text("\(rank)")
                    .font(.system(.caption, design: .monospaced))
                    .fontWeight(.black)
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Theme.secondaryCard.opacity(0.5))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.border, lineWidth: 1))
            }
        }
    }
    
    private func rankColor(for rank: Int) -> Color {
        switch rank {
        case 1: return Theme.warning // Gold
        case 2: return Color(hex: "B4B4B4") // Silver
        case 3: return Color(hex: "CD7F32") // Bronze
        default: return Color.clear
        }
    }
}
struct ClanDashboardView_Previews: PreviewProvider {
    static var previews: some View {
        ClanDashboardView(currentTab: .constant(3))
    }
}

struct WarResultOverlay: View {
    let result: ClanWarResult
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.86).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    Text("WAR RESULTS")
                        .font(.system(size: 30, weight: .black, design: .monospaced))
                        .foregroundStyle(result.won ? Theme.kingdomGoldBright : Theme.danger)

                    Text(LocalizedStringKey(result.won ? "VICTORY!" : "DEFEAT"))
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)

                    HStack(spacing: 36) {
                        VStack {
                            Text("Us").font(.caption).foregroundStyle(Theme.textSecondary)
                            Text("\(result.myScore)")
                                .font(.title.weight(.black))
                                .foregroundStyle(result.won ? Theme.kingdomGoldBright : .white)
                                .monospacedDigit()
                        }

                        Text("VS").font(.headline).foregroundStyle(Theme.textSecondary)

                        VStack {
                            Text("Them").font(.caption).foregroundStyle(Theme.textSecondary)
                            Text("\(result.oppScore)")
                                .font(.title.weight(.black))
                                .foregroundStyle(!result.won ? Theme.kingdomGoldBright : .white)
                                .monospacedDigit()
                        }
                    }
                    .tavernCard(cornerRadius: 14, padding: 14, showMoss: false)

                    VStack(spacing: 10) {
                        Text("REWARDS")
                            .font(.headline)
                            .foregroundStyle(Theme.textSecondary)

                        HStack(spacing: 18) {
                            if result.xpEarned > 0 {
                                Label("+\(result.xpEarned) XP", systemImage: "star.fill")
                                    .foregroundStyle(Theme.success)
                            }

                            Label("\(result.trophiesChange > 0 ? "+" : "")\(result.trophiesChange)", systemImage: "trophy.fill")
                                .foregroundStyle(Theme.kingdomGoldBright)
                        }
                        .font(.system(.body, design: .monospaced).weight(.bold))

                        if result.clanLeveledUp {
                            Text("CLAN LEVELED UP!")
                                .font(.subheadline.weight(.black))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .royalCard(cornerRadius: 14, padding: 14, accentColor: Theme.kingdomGold)

                    if let loot = result.lootRewarded {
                        VStack(spacing: 4) {
                            Text("WAR CHEST LOOT")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)

                            Text(LocalizedStringKey(loot.name))
                                .font(.headline.weight(.bold))
                                .foregroundStyle(loot.rarity.color)
                        }
                        .frame(maxWidth: .infinity)
                        .royalCard(cornerRadius: 14, padding: 14, accentColor: loot.rarity.color)
                    }

                    Button("CLAIM", action: onClose)
                        .buttonStyle(KingdomGoldButtonStyle())
                }
                .royalCard(cornerRadius: 24, padding: 24, accentColor: result.won ? Theme.kingdomGoldBright : Theme.danger)
                .padding(24)
                .readableContainer(maxWidth: 480)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

// 5. Live Countdown Timer View
struct LiveCountdownView: View {
    let targetDate: Date
    let prefix: String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let remaining = max(0, targetDate.timeIntervalSince(context.date))
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.caption2)
                Text("\(AppLanguageManager.shared.localized(prefix)) \(formatTime(remaining))")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .monospacedDigit()
            }
            .foregroundColor(remaining < 3600 ? Theme.danger : Theme.textSecondary)
        }
    }

    private func formatTime(_ interval: TimeInterval) -> String {
        if interval <= 0 { return "00:00:00" }
        let h = Int(interval) / 3600
        let m = (Int(interval) % 3600) / 60
        let s = Int(interval) % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}

// MARK: - Clan Castle Treasury Widget

struct ClanTreasuryCard: View {
    let clan: Clan
    let viewModel: ClanVM
    @State private var isDepositing: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "banknote.fill")
                    .foregroundColor(Theme.healerColor)
                    .font(.title3)
                
                Text("CASTLE TREASURY")
                    .font(.system(.subheadline, design: .monospaced))
                    .fontWeight(.black)
                    .foregroundColor(.white)
                    .tracking(1)
                
                Spacer()
                
                Text("\(clan.treasuryGold ?? 0) / 100,000 g")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.healerColor)
            }
            
            // Progress Bar
            let treasury = Double(clan.treasuryGold ?? 0)
            let progress = min(1.0, treasury / 100000.0)
            RPGAnimatedProgressBar(
                progress: progress,
                colors: [Theme.goldBright, Theme.gold],
                height: 8
            )
            
            // Deposit Buttons
            HStack(spacing: 12) {
                let playerGold = FirebaseService.shared.currentCharacter?.gold ?? 0
                
                Button(action: {
                    guard !isDepositing, playerGold >= 100 else { return }
                    isDepositing = true
                    HapticManager.medium()
                    viewModel.depositGold(amount: 100)
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(900))
                        isDepositing = false
                    }
                }) {
                    Text("+100 GOLD")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(playerGold >= 100 ? Theme.gold.opacity(0.22) : Color.white.opacity(0.05))
                        .foregroundColor(playerGold >= 100 ? Theme.goldBright : Theme.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(playerGold >= 100 ? Theme.gold.opacity(0.5) : Color.clear, lineWidth: 1))
                }
                .disabled(isDepositing || playerGold < 100)
                .opacity(isDepositing ? 0.65 : 1.0)
                .buttonStyle(TactileButtonStyle())
                
                Button(action: {
                    guard !isDepositing, playerGold >= 500 else { return }
                    isDepositing = true
                    HapticManager.medium()
                    viewModel.depositGold(amount: 500)
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(900))
                        isDepositing = false
                    }
                }) {
                    Text("+500 GOLD")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(playerGold >= 500 ? Theme.gold.opacity(0.22) : Color.white.opacity(0.05))
                        .foregroundColor(playerGold >= 500 ? Theme.goldBright : Theme.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(playerGold >= 500 ? Theme.gold.opacity(0.5) : Color.clear, lineWidth: 1))
                }
                .disabled(isDepositing || playerGold < 500)
                .opacity(isDepositing ? 0.65 : 1.0)
                .buttonStyle(TactileButtonStyle())
            }
        }
        .obsidianCard(cornerRadius: 18, padding: 16, accentColor: Theme.gold)
        .dndBorder(color: Theme.gold.opacity(0.5), length: 12, lineWidth: 1.4)
    }
}

// MARK: - Clan Active Buffs Widget

struct ClanBuffsCard: View {
    let clan: Clan
    @ObservedObject var viewModel: ClanVM
    @State private var activatingBuff: ClanBuffType? = nil
    @State private var buffFeedback: String? = nil

    private var xpPct: Int { Int(((clan.xpMultiplier - 1.0) * 100).rounded()) }
    private var dmgPct: Int { Int(((clan.damageMultiplier - 1.0) * 100).rounded()) }
    private var raidHP: Int { clan.bonusRaidHP }

    private var canActivateBuffs: Bool {
        guard let myId = FirebaseService.shared.currentCharacter?.id else { return false }
        if clan.leaderId == myId { return true }
        return clan.members.first(where: { $0.id == myId })?.role == .officer
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "sparkles")
                    .foregroundStyle(Theme.kingdomGoldBright)
                    .font(.title3)

                Text("GUILD BUFFS")
                    .font(.system(.subheadline, design: .monospaced).weight(.black))
                    .foregroundStyle(.white)
                    .tracking(1)
            }

            VStack(spacing: 8) {
                buffRow(
                    icon: "bolt.fill",
                    color: Theme.kingdomGoldBright,
                    title: "TAVERN'S BLESSING",
                    value: "+\(xpPct)% XP",
                    unlocked: true
                )
                buffRow(
                    icon: dmgPct > 0 ? "flame.fill" : "lock.fill",
                    color: dmgPct > 0 ? Theme.danger : Theme.textMuted,
                    title: "WAR CRY (BOSS & DUNGEON)",
                    value: dmgPct > 0 ? "+\(dmgPct)% DMG" : "REQUIRES LVL 3",
                    unlocked: dmgPct > 0
                )
                buffRow(
                    icon: raidHP > 0 ? "shield.fill" : "lock.fill",
                    color: raidHP > 0 ? Theme.mossBright : Theme.textMuted,
                    title: "CITADEL FORTITUDE",
                    value: raidHP > 0 ? "+\(raidHP) RAID HP" : "REQUIRES LVL 5",
                    unlocked: raidHP > 0
                )
            }

            Divider().background(Theme.border)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("TREASURY BLESSINGS (24H)")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .tracking(1)
                    Spacer()
                    if !canActivateBuffs {
                        Text("OFFICERS+")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)
                    }
                }

                if let buffFeedback {
                    Text(buffFeedback)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.kingdomGoldBright)
                }

                ForEach(ClanBuffType.allCases) { buff in
                    let isActive = clan.isBuffActive(buff)
                    let remaining = clan.buffRemainingText(buff)
                    let treasury = clan.treasuryGold ?? 0
                    let canAfford = treasury >= buff.cost

                    HStack(spacing: 10) {
                        Image(systemName: buff.icon)
                            .foregroundStyle(isActive ? Theme.mossBright : Theme.kingdomGoldBright)
                            .font(.caption.weight(.bold))
                            .frame(width: 22)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(LocalizedStringKey(buff.title))
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(.white)
                                Text(LocalizedStringKey(buff.bonusLabel))
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.kingdomGoldBright)
                            }
                            Text(LocalizedStringKey(buff.description))
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                        }

                        Spacer()

                        if isActive, let remaining {
                            Text(remaining)
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.mossBright)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(Theme.mossBright.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else if canActivateBuffs {
                            Button(action: {
                                HapticManager.medium()
                                activatingBuff = buff
                                buffFeedback = nil
                                viewModel.activateBuff(buff) { ok, err in
                                    activatingBuff = nil
                                    if ok {
                                        buffFeedback = AppLanguageManager.shared.localizedFormat(
                                            "%@ activated for 24h!",
                                            AppLanguageManager.shared.localized(buff.title)
                                        )
                                    } else {
                                        buffFeedback = err ?? AppLanguageManager.shared.localized("Could not activate blessing.")
                                    }
                                }
                            }) {
                                Text(activatingBuff == buff ? "..." : "\(buff.cost)g")
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                                    .foregroundStyle(canAfford ? Theme.royalObsidian : Theme.textMuted)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 44)
                                    .background(canAfford ? Theme.kingdomGoldBright : Color.white.opacity(0.08))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .disabled(!canAfford || activatingBuff != nil)
                            .buttonStyle(TactileButtonStyle())
                        } else {
                            Text("\(buff.cost)g")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                        }
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .tavernCard(cornerRadius: 16, padding: 14, accentColor: Theme.kingdomGold, showMoss: true)
    }

    @ViewBuilder
    private func buffRow(icon: String, color: Color, title: String, value: String, unlocked: Bool) -> some View {
        HStack {
            Image(systemName: icon)
                .foregroundStyle(color)
                .font(.caption.weight(.bold))
            Text(LocalizedStringKey(title))
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(unlocked ? .white : Theme.textMuted)
            Spacer()
            Text(LocalizedStringKey(value))
                .font(.system(size: 11, weight: .black, design: .monospaced))
                .foregroundStyle(unlocked ? Theme.success : Theme.textMuted)
        }
        .padding(10)
        .background(Color.white.opacity(unlocked ? 0.06 : 0.02))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Clan Daily Raid Boss Widget

struct ClanRaidBossCard: View {
    let clan: Clan
    @ObservedObject private var firebaseService = FirebaseService.shared
    @State private var claimFeedback: String? = nil
    @State private var isClaimingChest: Bool = false

    private let dailyTargetReps = 500
    private let minContributionReps = 10
    private var completedCycles: Int { clan.totalReps / dailyTargetReps }
    private var claimedCycles: Int { firebaseService.currentCharacter?.claimedClanBossCycles(for: clan.id) ?? 0 }
    private var unclaimedCycles: Int {
        guard let uid = firebaseService.currentCharacter?.id else { return 0 }
        return clan.unclaimedBossCycles(for: uid, claimedCycles: claimedCycles)
    }
    private var myRepsContributed: Int {
        guard let uid = firebaseService.currentCharacter?.id else { return 0 }
        return clan.members.first(where: { $0.id == uid })?.repsContributed ?? 0
    }
    private var cycleReps: Int { clan.totalReps % dailyTargetReps }
    private var bossMaxHP: Int { dailyTargetReps * 400 }
    private var bossRemainingHP: Int { max(0, bossMaxHP - (cycleReps * 400)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "flame.circle.fill")
                    .foregroundStyle(Theme.danger)
                    .font(.title3)

                Text("GUILD DAILY BOSS RAID")
                    .font(.system(.subheadline, design: .monospaced).weight(.black))
                    .foregroundStyle(.white)
                    .tracking(1)
            }

            HStack(spacing: 14) {
                Image("boss_ice_colossus")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.danger.opacity(0.5), lineWidth: 1.2)
                    )

                VStack(alignment: .leading, spacing: 6) {
                    Text("ICE DRAGON OVERLORD")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)

                    Text("HP: \(bossRemainingHP) / \(bossMaxHP)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()

                    CombatHealthBarView(
                        currentHP: bossRemainingHP,
                        maxHP: max(1, bossMaxHP),
                        colors: [Theme.danger, Color(hex: "F97316")],
                        height: 8
                    )
                }
            }

            HStack {
                Text("Cycle Clan Reps:")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("\(cycleReps) / \(dailyTargetReps) Reps")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.kingdomGoldBright)
                    .monospacedDigit()
            }

            if unclaimedCycles > 0 {
                if myRepsContributed < minContributionReps {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(Theme.warning)
                        Text("Contribute \(minContributionReps)+ guild reps to unlock (\(myRepsContributed)/\(minContributionReps))")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.warning)
                    }
                    .padding(.vertical, 6)
                } else {
                    Button(action: {
                        guard !isClaimingChest else { return }
                        isClaimingChest = true
                        firebaseService.claimClanBossCycleReward { claimed in
                            isClaimingChest = false
                            guard claimed else { return }
                            HapticManager.success()
                            claimFeedback = AppLanguageManager.shared.localized("+500 XP · +150 Gold Claimed!")
                        }
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "shippingbox.fill")
                            Text("CLAIM BOSS CHEST (\(unclaimedCycles)) · +500 XP +150g")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .disabled(isClaimingChest)
                    .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 11))
                    .overlay {
                        RoyalSheenOverlay(cornerRadius: 16, ambientPeriodSeconds: 2.6)
                    }
                }
            } else {
                Text("Next Boss Chest in \(dailyTargetReps - cycleReps) guild reps (+500 XP · +150g)")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(Theme.textMuted)
            }

            if let fb = claimFeedback {
                Text(fb)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.success)
            }
        }
        .tavernCard(cornerRadius: 18, padding: 16, accentColor: Theme.danger, showMoss: false)
    }
}

// MARK: - Clan Tavern Scene Components

struct TavernFireplace: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flameScale: CGFloat = 1.0
    @State private var sparks: [SparkParticle] = []

    struct SparkParticle: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var scale: CGFloat
        var opacity: Double
    }

    var body: some View {
        ZStack {
            HStack(spacing: -3) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(hex: "4E342E"))
                    .frame(width: 20, height: 5)
                    .rotationEffect(.degrees(-15))
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(hex: "3E2723"))
                    .frame(width: 20, height: 5)
                    .rotationEffect(.degrees(15))
            }
            .offset(y: 10)

            Circle()
                .fill(Color.orange.opacity(0.32))
                .frame(width: 44, height: 44)
                .scaleEffect(flameScale)

            Text("🔥")
                .font(.title2)
                .scaleEffect(flameScale)
                .offset(y: 2)

            ForEach(sparks) { spark in
                Circle()
                    .fill(Color(hex: "FFB300").opacity(spark.opacity))
                    .frame(width: spark.scale, height: spark.scale)
                    .offset(x: spark.x, y: spark.y)
            }
        }
        .task {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                flameScale = 1.12
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { break }
                let newSpark = SparkParticle(
                    x: CGFloat.random(in: -8...8),
                    y: 8,
                    scale: CGFloat.random(in: 1.5...3.0),
                    opacity: 1.0
                )
                sparks.append(newSpark)
                if sparks.count > 10 {
                    sparks.removeFirst()
                }
                if let idx = sparks.firstIndex(where: { $0.id == newSpark.id }) {
                    withAnimation(.easeOut(duration: 0.75)) {
                        sparks[idx].y = -CGFloat.random(in: 22...42)
                        sparks[idx].x += CGFloat.random(in: -10...10)
                        sparks[idx].opacity = 0.0
                    }
                }
            }
        }
    }
}

struct ClanTavernSceneCard: View {
    let clan: Clan
    @Binding var selectedMember: ClanMember?
    @ObservedObject private var firebaseService = FirebaseService.shared

    var body: some View {
        let _ = firebaseService.blockedUsersRevision
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "house.fill")
                    .foregroundColor(Theme.primary)
                Text("COZY CLAN TAVERN")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
                    .tracking(1.5)
                Spacer()
                Text("Tap avatar for details")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(Theme.textMuted)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            
            GeometryReader { geo in
                let halfSpan = max(68, (geo.size.width * 0.5) - 34)
                let stepX = min(28, halfSpan * 0.28)
                ZStack {
                    // Alternating wooden floor panels
                    VStack(spacing: 0) {
                        ForEach(0..<8) { row in
                            HStack(spacing: 0) {
                                ForEach(0..<4) { col in
                                    Rectangle()
                                        .fill(Color(hex: (row + col) % 2 == 0 ? "17100B" : "1E1510"))
                                        .overlay(
                                            Rectangle()
                                                .stroke(Color.black.opacity(0.2), lineWidth: 0.5)
                                        )
                                }
                            }
                        }
                    }
                    .frame(height: 200)
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Theme.border, lineWidth: 1.5)
                    )

                    // Hearth brick fireplace at Top Center
                    VStack {
                        ZStack {
                            // Hearth stone back
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(hex: "374151")) // stone dark gray
                                .frame(width: 60, height: 38)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black, lineWidth: 1))

                            TavernFireplace()
                        }
                        .offset(y: 8)
                        Spacer()
                    }

                    let activeMembers = clan.members.filter { $0.repsContributed > 0 }
                    let inactiveMembers = clan.members.filter { $0.repsContributed == 0 }

                    // Active tavern circular table
                    ZStack {
                        Circle()
                            .fill(Color(hex: "3E2723")) // mahogany brown
                            .frame(width: 66, height: 66)
                            .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
                            .overlay(Circle().stroke(Color(hex: "271712"), lineWidth: 4))
                        Text("🍻")
                            .font(.body)
                    }
                    .offset(y: 15)

                    // Place active members around the table
                    ForEach(0..<activeMembers.count, id: \.self) { idx in
                        let member = activeMembers[idx]
                        let angle = Double(idx) * (2.0 * .pi / Double(max(1, activeMembers.count))) + (.pi / 4.0)
                        let radius: Double = min(56.0, Double(halfSpan) * 0.65)
                        let x = cos(angle) * radius
                        let y = sin(angle) * radius + 15.0

                        Button(action: { selectedMember = member }) {
                            VStack(spacing: 2) {
                                ZStack(alignment: .bottomTrailing) {
                                    memberAvatarView(member: member, isActive: true)

                                    // Active indicator spark
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 7))
                                        .foregroundColor(Theme.warning)
                                        .padding(2.5)
                                        .background(Circle().fill(Color.black))
                                }

                                Text(BlockedUsersStore.isBlocked(member.id) ? AppLanguageManager.shared.localized("Blocked Player") : member.username)
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundColor(Theme.textPrimary)
                                    .lineLimit(1)
                                    .frame(width: 44)
                            }
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Circle())
                        }
                        .buttonStyle(TactileButtonStyle())
                        .offset(x: CGFloat(x), y: CGFloat(y))
                    }

                    // Place inactive members sleeping in the corners
                    ForEach(0..<inactiveMembers.count, id: \.self) { idx in
                        let member = inactiveMembers[idx]
                        let colStep = CGFloat(min(idx / 2, 2)) * stepX
                        let x: CGFloat = idx % 2 == 0 ? (-halfSpan + colStep) : (halfSpan - colStep)
                        let y: CGFloat = -45 + CGFloat(min(idx / 2, 3) * 24)

                        Button(action: { selectedMember = member }) {
                            VStack(spacing: 2) {
                                ZStack(alignment: .topTrailing) {
                                    memberAvatarView(member: member, isActive: false)
                                        .opacity(0.65)

                                    // sleeping Zzz bubble
                                    Text("💤")
                                        .font(.system(size: 7))
                                        .offset(x: 4, y: -4)
                                }

                                Text(BlockedUsersStore.isBlocked(member.id) ? AppLanguageManager.shared.localized("Blocked Player") : member.username)
                                    .font(.system(size: 7))
                                    .foregroundColor(Theme.textSecondary)
                                    .lineLimit(1)
                                    .frame(width: 44)
                            }
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Circle())
                        }
                        .buttonStyle(TactileButtonStyle())
                        .offset(x: x, y: y)
                    }
                }
                .frame(width: geo.size.width, height: 200)
            }
            .frame(height: 200)
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .background(Theme.cardBackground.opacity(0.85))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border, lineWidth: 1))
        .dndBorder(color: Theme.accent.opacity(0.3), length: 12, lineWidth: 1)
        .shadow(color: Color.black.opacity(0.2), radius: 8, y: 4)
    }
    
    @ViewBuilder
    private func memberAvatarView(member: ClanMember, isActive: Bool) -> some View {
        let avatar = avatarName(for: member)
        ZStack {
            if let uiImage = loadLocalAvatar(named: avatar) {
                Image(platformImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 32, height: 32)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(member.characterClass.themeColor.opacity(0.15))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.caption2)
                            .foregroundColor(member.characterClass.themeColor)
                    )
            }
        }
        .overlay(Circle().stroke(isActive ? Color.green.opacity(0.8) : member.characterClass.themeColor.opacity(0.4), lineWidth: 1.5))
        .glow(color: isActive ? Color.green.opacity(0.4) : member.characterClass.themeColor.opacity(0.2), radius: 3)
    }
    
    private func avatarName(for member: ClanMember) -> String {
        switch member.characterClass {
        case .archer: return "avatar_archer"
        case .mage: return "avatar_mage"
        case .swordsman: return "avatar_knight"
        case .healer: return "avatar_healer"
        }
    }
}

struct ClanTavernMemberDetailModal: View {
    let member: ClanMember
    let onClose: () -> Void
    @State private var isSafetyActionInFlight: Bool = false
    private var isBlocked: Bool { BlockedUsersStore.isBlocked(member.id) }
    private var displayUsername: String { isBlocked ? AppLanguageManager.shared.localized("Blocked Player") : member.username }
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()
                .onTapGesture { onClose() }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    HStack {
                        Spacer()
                        RPGCloseButton(action: onClose)
                    }

                    // Avatar
                    ZStack {
                        let avatar = member.characterClass.defaultAvatarName
                        if let uiImage = loadLocalAvatar(named: avatar) {
                            Image(platformImage: uiImage)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 76, height: 76)
                                .clipShape(Circle())
                        }
                        Circle()
                            .stroke(member.characterClass.themeColor, lineWidth: 2)
                            .frame(width: 80, height: 80)
                            .glow(color: member.characterClass.themeColor.opacity(0.45), radius: 7)
                    }

                    VStack(spacing: 4) {
                        Text(displayUsername.uppercased())
                            .font(.system(.title3, design: .rounded).weight(.black))
                            .foregroundColor(isBlocked ? Theme.textMuted : Theme.textPrimary)

                        Text(AppLanguageManager.shared.localizedFormat("RANK: %@", AppLanguageManager.shared.localized(member.role.rawValue).uppercased()))
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(member.characterClass.themeColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(member.characterClass.themeColor.opacity(0.14))
                            .clipShape(Capsule())
                    }

                    Divider()
                        .background(Theme.border)

                    // Contribution stats
                    VStack(alignment: .leading, spacing: 12) {
                        detailRow(title: "CHARACTER CLASS", value: member.characterClass.localizedName, color: member.characterClass.themeColor)
                        detailRow(title: "CHARACTER LEVEL", value: AppLanguageManager.shared.localizedFormat("Level %lld", member.level), color: Theme.textPrimary)
                        detailRow(title: "TOTAL REPS CONTRIBUTED", value: "\(member.repsContributed)", color: Theme.success)
                        detailRow(title: "WAR SCORE CONTRIBUTION", value: "\(member.warScoreContributed)", color: Theme.warning)
                    }
                    .padding(.horizontal, 4)

                    if member.id != FirebaseService.shared.currentCharacter?.id {
                        Divider()
                            .background(Theme.border)
                        HStack(spacing: 10) {
                            Button {
                                guard !isSafetyActionInFlight else { return }
                                isSafetyActionInFlight = true
                                HapticManager.medium()
                                FirebaseService.shared.submitUserReport(
                                    targetUid: member.id,
                                    reason: "Inappropriate clan member content (\(member.username))"
                                ) { ok, err in
                                    DispatchQueue.main.async {
                                        isSafetyActionInFlight = false
                                        FirebaseService.shared.lastActionError = ok
                                            ? AppLanguageManager.shared.localized("Report submitted. Thank you.")
                                            : (err ?? AppLanguageManager.shared.localized("Could not submit report."))
                                        onClose()
                                    }
                                }
                            } label: {
                                Label("Report", systemImage: "flag.fill")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.warning)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Theme.warning.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(TactileButtonStyle())
                            .disabled(isSafetyActionInFlight)
                            .opacity(isSafetyActionInFlight ? 0.55 : 1.0)

                            Button {
                                guard !isSafetyActionInFlight else { return }
                                isSafetyActionInFlight = true
                                HapticManager.warning()
                                FirebaseService.shared.blockUser(uid: member.id)
                                FirebaseService.shared.lastActionError = AppLanguageManager.shared.localizedFormat("Blocked %@.", member.username)
                                onClose()
                            } label: {
                                Label("Block", systemImage: "nosign")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.danger)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Theme.danger.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(TactileButtonStyle())
                            .disabled(isSafetyActionInFlight)
                            .opacity(isSafetyActionInFlight ? 0.55 : 1.0)
                        }
                    }
                }
                .obsidianCard(cornerRadius: 24, padding: 22, accentColor: member.characterClass.themeColor)
                .dndBorder(color: member.characterClass.themeColor.opacity(0.45), length: 14, lineWidth: 1.5)
                .frame(maxWidth: 340)
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
    
    private func detailRow(title: String, value: String, color: Color) -> some View {
        HStack {
            Text(LocalizedStringKey(title))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(color)
        }
    }
}
