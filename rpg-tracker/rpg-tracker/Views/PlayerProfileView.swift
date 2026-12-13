import SwiftUI
import AuthenticationServices
import FirebaseAuth
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

private enum ProfileAlert: Identifiable {
    case signOut
    case deleteStep1
    case deleteStep2
    case switchAccount(provider: String)

    var id: String {
        switch self {
        case .signOut: return "signOut"
        case .deleteStep1: return "deleteStep1"
        case .deleteStep2: return "deleteStep2"
        case .switchAccount(let provider): return "switchAccount_\(provider)"
        }
    }

    var titleKey: LocalizedStringKey {
        switch self {
        case .signOut: return "Sign Out?"
        case .deleteStep1: return "Delete Account?"
        case .deleteStep2: return "Confirm Permanent Deletion"
        case .switchAccount: return "Existing Cloud Account Found"
        }
    }
}

struct PlayerProfileView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @ObservedObject var authManager = AuthManager.shared
    @ObservedObject var languageManager = AppLanguageManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var notificationManager = NotificationManager.shared

    private enum ProfileSheet: Identifiable {
        case armoryShop(EquipmentSlot)
        case avatarSelector
        case share(RPGShareCardPayload)
        case legal(LegalDocumentRef)
        case blockedPlayers

        var id: String {
            switch self {
            case .armoryShop(let slot): return "armoryShop_\(slot.rawValue)"
            case .avatarSelector: return "avatarSelector"
            case .share(let payload): return "share_\(payload.id)"
            case .legal(let doc): return "legal_\(doc.id)"
            case .blockedPlayers: return "blockedPlayers"
            }
        }
    }

    private enum ProfileCover: Identifiable {
        case inventory(EquipmentSlot)
        case constellations

        var id: String {
            switch self {
            case .inventory(let slot): return "inventory_\(slot.rawValue)"
            case .constellations: return "constellations"
            }
        }
    }

    @State private var selectedSection: Int = 0 // 0: HERO, 1: SETTINGS
    @State private var profileToastMessage: String? = nil
    @State private var toastDismissTask: Task<Void, Never>? = nil
    @State private var isEditingUsername = false
    @State private var isSavingUsername = false
    @State private var isSwitchingClass = false
    @State private var usernameInput = ""
    @State private var usernameError: String? = nil
    @FocusState private var isUsernameFieldFocused: Bool
    @State private var activeSheet: ProfileSheet? = nil
    @State private var activeCover: ProfileCover? = nil

    // Account Linking & Deletion State
    @State private var isAuthBusy = false
    @State private var authErrorMessage: String? = nil
    @State private var activeAlert: ProfileAlert? = nil

    @AppStorage("rpg_ascii_bg_mode_v5") private var asciiModeRaw: String = ASCIIBackgroundMode.classic.rawValue
    @AppStorage("rpg_ascii_bg_look_v4") private var asciiLookRaw: String = ASCIIBackgroundLook.ascii.rawValue
    @ObservedObject private var audioEngine = FitRPGAudioEngine.shared
    @AppStorage(HapticManager.enabledKey) private var hapticsEnabled: Bool = true
    @AppStorage("fitrpg_hide_companion_guide") private var isCompanionHidden: Bool = false

    init(character: Character) {
        // Direct observation of FirebaseService handles reactivity; signature kept for compatibility.
    }

    private var character: Character {
        firebaseService.currentCharacter ?? Character(id: "local", username: "FitnessHero", selectedClass: .archer)
    }

    var equippedWeapon: EquipmentItem? {
        character.equippedWeapon
    }

    var equippedArmor: EquipmentItem? {
        character.equippedArmor
    }

    var defense: Int {
        character.totalDefense
    }

    var strength: Int {
        character.baseStrength
    }

    var dexterity: Int {
        character.baseDexterity
    }

    var vitality: Int {
        character.baseVitality
    }

    var intelligence: Int {
        character.baseIntelligence
    }

    private var linkedProviderIDs: [String] {
        authManager.currentUser?.providerData.map(\.providerID) ?? []
    }

    private var languageIndexBinding: Binding<Int> {
        Binding(
            get: { AppLanguageOption.allCases.firstIndex(of: languageManager.selectedOption) ?? 0 },
            set: { idx in
                guard AppLanguageOption.allCases.indices.contains(idx) else { return }
                languageManager.selectedOption = AppLanguageOption.allCases[idx]
            }
        )
    }

    private var asciiModeIndexBinding: Binding<Int> {
        Binding(
            get: {
                let current = ASCIIBackgroundMode(rawValue: asciiModeRaw) ?? .classic
                return ASCIIBackgroundMode.allCases.firstIndex(of: current) ?? 0
            },
            set: { idx in
                guard ASCIIBackgroundMode.allCases.indices.contains(idx) else { return }
                asciiModeRaw = ASCIIBackgroundMode.allCases[idx].rawValue
            }
        )
    }

    private var asciiLookIndexBinding: Binding<Int> {
        Binding(
            get: {
                let current = ASCIIBackgroundLook(rawValue: asciiLookRaw) ?? .ascii
                return ASCIIBackgroundLook.allCases.firstIndex(of: current) ?? 0
            },
            set: { idx in
                guard ASCIIBackgroundLook.allCases.indices.contains(idx) else { return }
                asciiLookRaw = ASCIIBackgroundLook.allCases[idx].rawValue
            }
        )
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(
                backgroundType: .clanHall,
                isAnimated: asciiModeRaw != ASCIIBackgroundMode.classic.rawValue
            )

            VStack(spacing: 0) {
                // Top bar
                HStack {
                    Button(action: {
                        HapticManager.selection()
                        let localizedClass = character.selectedClass.localizedName
                        activeSheet = .share(RPGShareCardPayload(
                            headline: "HERO LEDGER",
                            subtitle: AppLanguageManager.shared.localizedFormat("%@ · Level %d", localizedClass, character.level),
                            heroName: character.username,
                            heroClass: character.selectedClass,
                            level: character.level,
                            metricValue: "\(character.combatPower)",
                            metricLabel: "COMBAT POWER",
                            funComparison: AppLanguageManager.shared.localizedFormat(
                                "%d lifetime reps · Best Streak %dd",
                                character.stats.totalReps,
                                character.unwrappedBestStreak
                            ),
                            xpGained: character.xp,
                            goldGained: character.gold,
                            streakDays: character.unwrappedStreak
                        ))
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 13, weight: .bold))
                            Text("Share Hero")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                        }
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Theme.royalObsidian.opacity(0.9))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())

                    Spacer()
                    RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)
                }
                .padding(.horizontal)
                .padding(.top, 16)
                .padding(.bottom, 10)
                .readableContainer()

                PillSegmentPicker(
                    selection: $selectedSection,
                    items: ["HERO", "SETTINGS"],
                    accentColor: Theme.kingdomGoldBright
                )
                .padding(.horizontal)
                .padding(.bottom, 10)
                .readableContainer()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        if selectedSection == 0 {
                            heroSectionContent
                        } else {
                            settingsSectionContent
                        }
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 112)
                    .readableContainer()
                }
                .scrollDismissesKeyboard(.interactively)
            }

            if let msg = profileToastMessage {
                VStack {
                    FloatingToastView(message: msg)
                        .padding(.top, 50)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(100)
            }

            SubscreenPixelCompanionView(kind: .profileSlimePotion, bottomPadding: 24)
                .zIndex(80)
        }
        .onAppear {
            notificationManager.refreshAuthorizationAndScheduleIfGranted()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                notificationManager.refreshAuthorizationAndScheduleIfGranted()
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .armoryShop(let slot):
                ArmoryShopView(initialSlot: slot)
            case .avatarSelector:
                AvatarSelectorView(
                    initialAvatar: character.avatarName ?? character.selectedClass.defaultAvatarName,
                    accentColor: Theme.kingdomGoldBright
                ) { newAvatar in
                    guard newAvatar != character.avatarName else { return }
                    Task {
                        await FirebaseService.shared.updateAvatar(newAvatar)
                    }
                    showProfileToast(AppLanguageManager.shared.localized("Avatar updated!"))
                }
            case .share(let payload):
                RPGShareReceiptSheet(payload: payload)
            case .legal(let doc):
                NavigationStack {
                    LegalDocumentView(documentName: doc.name)
                        .navigationTitle(LocalizedStringKey(doc.title))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { activeSheet = nil }
                            }
                        }
                }
            case .blockedPlayers:
                BlockedPlayersSheet(onClose: { activeSheet = nil })
            }
        }
        .fullScreenCover(item: $activeCover) { cover in
            switch cover {
            case .inventory(let slot):
                InventoryView(initialSlot: slot)
            case .constellations:
                ConstellationSkillTreeView()
            }
        }
        .alert(
            activeAlert?.titleKey ?? "",
            isPresented: Binding(
                get: { activeAlert != nil },
                set: { if !$0 { activeAlert = nil } }
            ),
            presenting: activeAlert
        ) { alert in
            switch alert {
            case .signOut:
                Button("Sign Out", role: .destructive) {
                    Task {
                        isAuthBusy = true
                        defer { isAuthBusy = false }
                        do {
                            try await SocialAuthService.shared.signOut()
                            dismiss()
                        } catch {
                            authErrorMessage = error.localizedDescription
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}

            case .deleteStep1:
                Button("Continue", role: .destructive) {
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(180))
                        activeAlert = .deleteStep2
                    }
                }
                Button("Cancel", role: .cancel) {}

            case .deleteStep2:
                Button("Delete Forever", role: .destructive) {
                    performAccountDeletion()
                }
                Button("Keep Hero", role: .cancel) {}

            case .switchAccount(let provider):
                Button("Switch Account", role: .destructive) {
                    if provider == "Apple" {
                        performSocialLink { try await SocialAuthService.shared.signInWithApple(forceExistingSignIn: true) }
                    } else if provider == "Google" {
                        performSocialLink { try await SocialAuthService.shared.signInWithGoogle(forceExistingSignIn: true) }
                    }
                }
                Button("Keep Guest Hero", role: .cancel) {}
            }
        } message: { alert in
            switch alert {
            case .signOut:
                Text("You will be signed out of your linked account on this device.")
            case .deleteStep1:
                Text("This permanently removes your hero, inventory, quest history, and clan membership.")
            case .deleteStep2:
                Text("You may be asked to re-verify your Apple or Google account before deletion completes.")
            case .switchAccount:
                Text("This account already exists in the cloud. Switching will sign you into your existing cloud account and replace the current guest hero on this device.")
            }
        }
    }

    // MARK: - Hero Tab Content
    @ViewBuilder
    private var heroSectionContent: some View {
        // Profile Main Card
        VStack(spacing: 16) {
            Button(action: { activeSheet = .avatarSelector }) {
                ZStack {
                    UbernaturalOrbitalAura(
                        primaryColor: character.selectedClass.themeColor,
                        secondaryColor: Theme.kingdomGoldBright,
                        diameter: 112,
                        lineWidth: 1.8
                    )

                    ZStack(alignment: .bottomTrailing) {
                        ZStack {
                            if let avatar = character.avatarName, let uiImage = loadLocalAvatar(named: avatar) {
                                Image(platformImage: uiImage)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 92, height: 92)
                                    .clipShape(Circle())
                            } else {
                                Circle()
                                    .fill(character.selectedClass.themeColor.opacity(0.18))
                                    .frame(width: 92, height: 92)
                                    .overlay(
                                        Image(systemName: character.selectedClass.emblemSymbol)
                                            .font(.system(size: 40, weight: .bold))
                                            .foregroundStyle(character.selectedClass.themeColor)
                                    )
                            }
                        }
                        .overlay(
                            Circle()
                                .stroke(
                                    LinearGradient(
                                        colors: [Theme.kingdomGoldBright, Theme.kingdomGold.opacity(0.45)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 2.5
                                )
                        )

                        Circle()
                            .fill(Theme.kingdomGoldBright)
                            .frame(width: 28, height: 28)
                            .overlay(
                                Image(systemName: "pencil")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hex: "1B1206"))
                            )
                            .offset(x: 2, y: 2)
                    }
                }
                .frame(minWidth: 100, minHeight: 100)
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel("Change Hero Avatar")

            VStack(spacing: 8) {
                if isEditingUsername {
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            TextField("Enter username...", text: Binding(
                                get: { usernameInput },
                                set: { if $0.count <= 18 { usernameInput = $0 } }
                            ))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .submitLabel(.done)
                            .focused($isUsernameFieldFocused)
                            .onSubmit { saveEditedUsername() }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(Theme.royalObsidian.opacity(0.85))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(Theme.textPrimary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(
                                        usernameError != nil ? Theme.danger : Theme.kingdomGold.opacity(0.6),
                                        lineWidth: 1.2
                                    )
                            )
                            .frame(maxWidth: 210)
                            .disabled(isSavingUsername)
                            .onChange(of: usernameInput) { _, _ in
                                usernameError = nil
                            }

                            Button(action: saveEditedUsername) {
                                Group {
                                    if isSavingUsername {
                                        ProgressView().tint(Theme.kingdomGoldBright)
                                    } else {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title2)
                                            .foregroundStyle(Theme.success)
                                    }
                                }
                                .frame(width: 44, height: 44)
                            }
                            .buttonStyle(TactileButtonStyle())
                            .disabled(isSavingUsername)
                            .accessibilityLabel("Save username")

                            Button(action: {
                                isUsernameFieldFocused = false
                                usernameError = nil
                                isEditingUsername = false
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Theme.danger)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(TactileButtonStyle())
                            .disabled(isSavingUsername)
                            .accessibilityLabel("Cancel editing username")
                        }

                        Text("\(usernameInput.count)/18")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)
                            .monospacedDigit()
                    }

                    if let err = usernameError {
                        Text(LocalizedStringKey(err))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.danger)
                            .multilineTextAlignment(.center)
                    }
                } else {
                    HStack(spacing: 6) {
                        Text(character.username)
                            .font(.title2.weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Button(action: {
                            usernameInput = character.username
                            usernameError = nil
                            isEditingUsername = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                isUsernameFieldFocused = true
                            }
                        }) {
                            Image(systemName: "pencil.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(TactileButtonStyle())
                        .accessibilityLabel("Edit username")
                    }
                }

                Text(character.selectedClass.localizedName.uppercased())
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(character.selectedClass.themeColor)
                    .tracking(1.5)
            }

            HStack(spacing: 10) {
                Text("LEVEL \(character.level)")
                    .font(.system(.caption, design: .monospaced).weight(.black))
                    .foregroundStyle(Color(hex: "1B1206"))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Theme.kingdomGoldBright)
                    .clipShape(Capsule())

                if character.unwrappedStreak > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                        Text(AppLanguageManager.shared.localizedFormat("%dd Streak", character.unwrappedStreak))
                    }
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(Theme.warning)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.warning.opacity(0.14))
                    .clipShape(Capsule())
                }
            }

            // Copyable Hero ID for friend search
            if character.id != "local" {
                Button {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = character.id
                    #endif
                    HapticManager.selection()
                    showProfileToast(AppLanguageManager.shared.localized("Hero ID copied!"))
                } label: {
                    HStack(spacing: 6) {
                        Text("ID: \(String(character.id.prefix(10)))…")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.kingdomGoldBright)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Theme.royalObsidian.opacity(0.75))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(TactileButtonStyle())
                .accessibilityLabel("Copy Hero ID")
            }
        }
        .royalCard(cornerRadius: 22, padding: 20, accentColor: Theme.kingdomGold)
        .uberSheen(cornerRadius: 22, color: Theme.kingdomGoldBright, period: 6.0)
        .padding(.horizontal)
        .uberEntrance(index: 0)
        .uberScrollDepth()

        // Equipped Gear Card (Royal Guild Vault — rows are tappable!)
        VStack(alignment: .leading, spacing: 12) {
            Text("EQUIPPED GEAR")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1.2)

            let equippedRing = character.equippedRing
            let equippedAmulet = character.equippedAmulet

            VStack(spacing: 12) {
                Button {
                    if equippedArmor != nil { activeCover = .inventory(.armor) } else { activeSheet = .armoryShop(.armor) }
                } label: {
                    ProfileGearRow(
                        fallbackIcon: "shield.fill",
                        label: "ARMOR",
                        item: equippedArmor,
                        emptyText: "No Armor Equipped",
                        emptySubtext: "Defense stats minimized",
                        accentColor: equippedArmor?.rarity.color ?? Theme.textMuted
                    )
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                Divider().background(Theme.kingdomGold.opacity(0.2))

                Button {
                    if equippedWeapon != nil { activeCover = .inventory(.weapon) } else { activeSheet = .armoryShop(.weapon) }
                } label: {
                    ProfileGearRow(
                        fallbackIcon: character.selectedClass.iconName,
                        label: "WEAPON",
                        item: equippedWeapon,
                        emptyText: "No Weapon Equipped",
                        emptySubtext: "Combat Power not boosted",
                        accentColor: equippedWeapon?.rarity.color ?? Theme.textMuted
                    )
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                Divider().background(Theme.kingdomGold.opacity(0.2))

                Button {
                    if equippedRing != nil { activeCover = .inventory(.ring) } else { activeSheet = .armoryShop(.ring) }
                } label: {
                    ProfileGearRow(
                        fallbackIcon: "circle.dotted",
                        label: "RING",
                        item: equippedRing,
                        emptyText: "No Ring Equipped",
                        emptySubtext: "Visit shop to boost power",
                        accentColor: equippedRing?.rarity.color ?? Theme.textMuted
                    )
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                Divider().background(Theme.kingdomGold.opacity(0.2))

                Button {
                    if equippedAmulet != nil { activeCover = .inventory(.amulet) } else { activeSheet = .armoryShop(.amulet) }
                } label: {
                    ProfileGearRow(
                        fallbackIcon: "sparkles",
                        label: "AMULET",
                        item: equippedAmulet,
                        emptyText: "No Amulet Equipped",
                        emptySubtext: "Visit shop to boost power",
                        accentColor: equippedAmulet?.rarity.color ?? Theme.textMuted
                    )
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))
            }
            .royalCard(cornerRadius: 18, padding: 14, accentColor: Theme.kingdomGold)

            Button(action: {
                HapticManager.medium()
                activeSheet = .armoryShop(.weapon)
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "cart.fill")
                    Text("OPEN ARMORY SHOP")
                }
            }
            .buttonStyle(KingdomGoldButtonStyle())

            HStack(spacing: 10) {
                Button(action: {
                    HapticManager.medium()
                    activeCover = .inventory(.weapon)
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "backpack.fill")
                        Text("BAG")
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }
                .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, verticalPadding: 13, biome: .royalKingdom))

                Button(action: {
                    HapticManager.medium()
                    activeCover = .constellations
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text("CONSTELLATIONS")
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }
                .buttonStyle(TavernMossButtonStyle(colors: [Theme.mossBright, Theme.mossDark], accent: Theme.kingdomGold, verticalPadding: 13))
            }
        }
        .padding(.horizontal)

        // Class Mastery (2x2 Grid — honest server-confirmed toast)
        VStack(alignment: .leading, spacing: 12) {
            Text("CLASS MASTERY")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1.2)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                ForEach(CharacterClass.allCases) { charClass in
                    let isSelected = character.selectedClass == charClass
                    let prog = character.progressions[charClass.rawValue]
                    let lvl = prog?.level ?? 1
                    let reps = prog?.totalReps ?? 0

                    Button(action: {
                        guard !isSwitchingClass,
                              let char = firebaseService.currentCharacter,
                              char.selectedClass != charClass else { return }
                        HapticManager.selection()
                        isSwitchingClass = true
                        firebaseService.switchPrimaryClass(charClass) { ok, err in
                            isSwitchingClass = false
                            if ok {
                                HapticManager.success()
                                showProfileToast(AppLanguageManager.shared.localizedFormat("Class changed to %@!", charClass.localizedName))
                            } else {
                                HapticManager.warning()
                                showProfileToast(err ?? AppLanguageManager.shared.localized("Couldn't switch class. Try again."))
                            }
                        }
                    }) {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(charClass.themeColor.opacity(isSelected ? 0.25 : 0.1))
                                    .frame(width: 44, height: 44)

                                CharacterClassGlyph(charClass: charClass, size: 20)
                            }

                            VStack(spacing: 2) {
                                Text(charClass.localizedName.uppercased())
                                    .font(.system(.caption, design: .monospaced).weight(.black))
                                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                                    .lineLimit(1)

                                Text("\(AppLanguageManager.shared.localized("LVL")) \(lvl) · \(reps) \(AppLanguageManager.shared.localized("reps"))")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(isSelected ? Theme.kingdomGoldBright : Theme.textMuted)
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .tavernCard(
                            cornerRadius: 14,
                            padding: 4,
                            accentColor: isSelected ? charClass.themeColor : nil,
                            showMoss: isSelected
                        )
                        .scaleEffect(isSelected ? 1.02 : 0.98)
                    }
                    .buttonStyle(TactileButtonStyle())
                    .disabled(isSwitchingClass)
                }
            }
        }
        .padding(.horizontal)

        // RPG Stats Panel
        VStack(alignment: .leading, spacing: 14) {
            Text("CHARACTER ATTRIBUTES")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                AttributeCard(name: "Strength (STR)", value: strength, icon: "figure.strengthtraining.traditional", color: Theme.swordsmanColor)
                AttributeCard(name: "Dexterity (DEX)", value: dexterity, icon: "figure.run", color: Theme.archerColor)
                AttributeCard(name: "Vitality (VIT)", value: vitality, icon: "heart.fill", color: Theme.healerColor)
                AttributeCard(name: "Intelligence (INT)", value: intelligence, icon: "sparkles", color: Theme.mageColor)
                AttributeCard(name: "Defense (DEF)", value: defense, icon: "shield.fill", color: Theme.success)
                AttributeCard(name: "Power (PWR)", value: character.combatPower, icon: "bolt.fill", color: Theme.kingdomGoldBright)
            }
        }
        .padding(.horizontal)

        // Workout History Details Card
        VStack(alignment: .leading, spacing: 12) {
            Text("WORKOUT METRICS")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1)

            VStack(spacing: 10) {
                RepHistoryRow(name: "Squats (Archer)", count: character.stats.totalSquats, color: Theme.archerColor)
                RepHistoryRow(name: "Push-ups (Mage)", count: character.stats.totalPushups, color: Theme.mageColor)
                RepHistoryRow(name: "Pull-ups (Swordsman)", count: character.stats.totalPullups, color: Theme.swordsmanColor)
                RepHistoryRow(name: "Dips (Healer)", count: character.stats.totalDips, color: Theme.healerColor)
            }
        }
        .padding(.horizontal)

        // Achievements
        VStack(alignment: .leading, spacing: 14) {
            Text("ACHIEVEMENTS")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    AchievementBadge(title: "First Rep", desc: "Start journey", icon: "bolt.fill", unlocked: character.stats.totalReps >= 1)
                    AchievementBadge(title: "Squat Adept", desc: "50 squats", icon: "figure.walk", unlocked: character.stats.totalSquats >= 50)
                    AchievementBadge(title: "Push Master", desc: "100 pushups", icon: "crown.fill", unlocked: character.stats.totalPushups >= 100)
                    AchievementBadge(title: "Gladiator", desc: "First PvP win", icon: "bolt.shield.fill", unlocked: character.unwrappedPvPWins >= 1)
                }
            }
        }
        .padding(.horizontal)
    }

    // MARK: - Settings Tab Content
    @ViewBuilder
    private var settingsSectionContent: some View {
        // Health Sync Section
        HealthSyncTabView()
            .padding(.horizontal)

        // Language Switcher
        VStack(alignment: .leading, spacing: 12) {
            Text("LANGUAGE / ЯЗЫК")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1)

            PillSegmentPicker(
                selection: languageIndexBinding,
                items: ["System", "English", "Русский"],
                accentColor: Theme.kingdomGoldBright
            )
        }
        .padding(.horizontal)

        // Backdrop Mode Style
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                UbernaturalPulseBeacon(color: Theme.mossBright, size: 6)
                Text("BACKDROP STYLE")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                    .tracking(1)
            }

            PillSegmentPicker(
                selection: asciiModeIndexBinding,
                items: ASCIIBackgroundMode.allCases.map(\.title),
                accentColor: Theme.cyan
            )

            if asciiModeRaw != ASCIIBackgroundMode.classic.rawValue {
                PillSegmentPicker(
                    selection: asciiLookIndexBinding,
                    items: ASCIIBackgroundLook.allCases.map(\.title),
                    accentColor: Theme.mossBright
                )
            }
        }
        .padding(.horizontal)

        // Audio & Haptics Preferences
        VStack(alignment: .leading, spacing: 12) {
            Text("AUDIO & HAPTICS")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1)

            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.kingdomGold.opacity(0.16))
                            .frame(width: 38, height: 38)
                        Image(systemName: audioEngine.masterEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(audioEngine.masterEnabled ? Theme.kingdomGoldBright : Theme.textMuted)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("SOUND & AUDIO")
                            .font(.system(.caption, design: .monospaced).weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                            .tracking(0.8)
                        Text("Cinematic combat, boss roars, UI & ambience")
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Spacer()

                    Toggle("", isOn: $audioEngine.masterEnabled)
                        .labelsHidden()
                        .tint(Theme.kingdomGoldBright)
                        .onChange(of: audioEngine.masterEnabled) { _, enabled in
                            HapticManager.selection()
                            if enabled {
                                audioEngine.play(.uiTap)
                            }
                        }
                }

                if audioEngine.masterEnabled {
                    Divider().background(Theme.border)

                    VStack(spacing: 10) {
                        audioCategoryRow(
                            bus: .combat,
                            isEnabled: $audioEngine.combatEnabled,
                            volume: $audioEngine.combatVolume,
                            accent: Theme.kingdomGoldBright
                        )
                        audioCategoryRow(
                            bus: .bossVoice,
                            isEnabled: $audioEngine.bossVoiceEnabled,
                            volume: $audioEngine.bossVoiceVolume,
                            accent: Theme.danger
                        )
                        audioCategoryRow(
                            bus: .ui,
                            isEnabled: $audioEngine.uiEnabled,
                            volume: $audioEngine.uiVolume,
                            accent: Theme.cyan
                        )
                        audioCategoryRow(
                            bus: .ambience,
                            isEnabled: $audioEngine.ambienceEnabled,
                            volume: $audioEngine.ambienceVolume,
                            accent: Theme.mossBright
                        )
                    }
                    .padding(.top, 2)
                }

                Divider().background(Theme.border)

                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.mossBright.opacity(0.16))
                            .frame(width: 38, height: 38)
                        Image(systemName: hapticsEnabled ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(hapticsEnabled ? Theme.mossBright : Theme.textMuted)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("HAPTIC FEEDBACK")
                            .font(.system(.caption, design: .monospaced).weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                            .tracking(0.8)
                        Text("Tactile vibration for reps, hits & buttons")
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Spacer()

                    Toggle("", isOn: $hapticsEnabled)
                        .labelsHidden()
                        .tint(Theme.mossBright)
                        .onChange(of: hapticsEnabled) { _, enabled in
                            if enabled {
                                HapticManager.selection()
                            }
                        }
                }

                Divider().background(Theme.border)

                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.cyan.opacity(0.16))
                            .frame(width: 38, height: 38)
                        Image(systemName: isCompanionHidden ? "eye.slash.fill" : "sparkles")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(isCompanionHidden ? Theme.textMuted : Theme.cyan)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("GUIDE COMPANION")
                            .font(.system(.caption, design: .monospaced).weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                            .tracking(0.8)
                        Text("Show or hide the floating pixel companion")
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Spacer()

                    Toggle(
                        "",
                        isOn: Binding(
                            get: { !isCompanionHidden },
                            set: { showCompanion in
                                isCompanionHidden = !showCompanion
                                HapticManager.selection()
                            }
                        )
                    )
                    .labelsHidden()
                    .tint(Theme.cyan)
                }
                .frame(minHeight: 44)
            }
            .royalCard(cornerRadius: 16, padding: 12, accentColor: Theme.kingdomGold)
        }
        .padding(.horizontal)

        // Account Linking & Account Deletion (App Store Guidelines)
        AccountSecuritySection(
            isAnonymous: authManager.isAnonymous,
            email: authManager.currentUserEmail,
            linkedProviders: linkedProviderIDs,
            isBusy: isAuthBusy,
            errorMessage: authErrorMessage,
            onAppleCompletion: { result in
                performSocialLink { try await SocialAuthService.shared.handleAppleButtonCompletion(result) }
            },
            onGoogleSignIn: { performSocialLink { try await SocialAuthService.shared.signInWithGoogle() } },
            onSignOut: { activeAlert = .signOut },
            onDeleteAccount: { activeAlert = .deleteStep1 }
        )
        .padding(.horizontal)

        // Legal, Safety, Notifications & Medical Disclaimer (App Store 1.2, 5.1.1, 5.1.3)
        VStack(alignment: .leading, spacing: 12) {
            Text("LEGAL, SAFETY & SUPPORT")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1)

            VStack(spacing: 0) {
                Button {
                    Task { @MainActor in
                        let settings = await UNUserNotificationCenter.current().notificationSettings()
                        if settings.authorizationStatus == .notDetermined {
                            notificationManager.requestAuthorization()
                        } else {
                            #if canImport(UIKit)
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                            #endif
                        }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: notificationManager.isAuthorized ? "bell.fill" : "bell.badge.fill")
                            .foregroundStyle(notificationManager.isAuthorized ? Theme.success : Theme.kingdomGoldBright)
                            .frame(width: 24)
                        Text("Workout & Duel Notifications")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text(LocalizedStringKey(notificationManager.isAuthorized ? "ON" : "OFF"))
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundStyle(notificationManager.isAuthorized ? Theme.success : Theme.warning)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background((notificationManager.isAuthorized ? Theme.success : Theme.warning).opacity(0.14))
                            .clipShape(Capsule())
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(14)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                Divider().background(Theme.border)

                Button {
                    activeSheet = .legal(LegalDocumentRef(name: "privacy", title: "Privacy Policy"))
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "hand.raised.fill")
                            .foregroundStyle(Theme.cyan)
                            .frame(width: 24)
                        Text("Privacy Policy")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(14)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                Divider().background(Theme.border)

                Button {
                    activeSheet = .legal(LegalDocumentRef(name: "terms", title: "Terms of Use"))
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text.fill")
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .frame(width: 24)
                        Text("Terms of Use (EULA)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(14)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                Divider().background(Theme.border)

                Button {
                    activeSheet = .legal(LegalDocumentRef(name: "support", title: "Support & Contact"))
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "questionmark.circle.fill")
                            .foregroundStyle(Theme.mossBright)
                            .frame(width: 24)
                        Text("Support & Contact")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(14)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                Divider().background(Theme.border)

                Button {
                    HapticManager.selection()
                    AppReviewManager.openAppStoreReview()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "star.fill")
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .frame(width: 24)
                        Text("Rate FitRPG")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(Theme.textMuted)
                    }
                    .padding(14)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactileButtonStyle(scale: 0.985))

                let _ = firebaseService.blockedUsersRevision
                if !BlockedUsersStore.blockedUIDs.isEmpty {
                    Divider().background(Theme.border)
                    Button {
                        activeSheet = .blockedPlayers
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "nosign")
                                .foregroundStyle(Theme.danger)
                                .frame(width: 24)
                            Text("Blocked Players (\(BlockedUsersStore.blockedUIDs.count))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(Theme.textMuted)
                        }
                        .padding(14)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TactileButtonStyle(scale: 0.985))
                }
            }
            .tavernCard(cornerRadius: 16, padding: 0, accentColor: Theme.kingdomGold.opacity(0.6), showMoss: false)

            // Medical & Fitness Disclaimer (Guideline 5.1.3)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "heart.text.square.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textMuted)
                    .padding(.top, 2)
                Text("FitRPG is for entertainment and fitness motivation only. It is not medical advice. Consult a physician before starting any exercise program and stop if you experience pain or dizziness.")
                    .font(.caption)
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(Theme.tavernWoodDark.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // App Version & Build footer (FoodTracker approved pattern)
            let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
            let appBuild = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "3"
            Text("FitRPG v\(appVersion) (\(appBuild))")
                .font(.caption2.monospaced())
                .foregroundStyle(Theme.textMuted.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
        }
        .padding(.horizontal)
    }

    private func saveEditedUsername() {
        guard !isSavingUsername else { return }
        guard let cleanName = UGCText.heroName(usernameInput) else {
            usernameError = AppLanguageManager.shared.localized("Use 2–18 letters or numbers. No links or profanity.")
            HapticManager.warning()
            return
        }
        guard cleanName != character.username else {
            isUsernameFieldFocused = false
            usernameError = nil
            isEditingUsername = false
            return
        }
        usernameError = nil
        isSavingUsername = true
        firebaseService.updateUsername(cleanName) { ok, err in
            isSavingUsername = false
            if ok {
                isUsernameFieldFocused = false
                usernameError = nil
                isEditingUsername = false
                HapticManager.success()
                showProfileToast(AppLanguageManager.shared.localized("Hero name updated!"))
            } else {
                usernameError = err ?? AppLanguageManager.shared.localized("Could not update hero name.")
                HapticManager.warning()
            }
        }
    }

    private func performSocialLink(_ action: @escaping () async throws -> Void) {
        authErrorMessage = nil
        isAuthBusy = true
        Task {
            defer { isAuthBusy = false }
            do {
                try await action()
                HapticManager.success()
                showProfileToast(AppLanguageManager.shared.localized("Account linked securely!"))
            } catch AuthError.accountAlreadyExists(let provider, let wasAnonymous) {
                HapticManager.warning()
                if wasAnonymous {
                    activeAlert = .switchAccount(provider: provider)
                } else {
                    authErrorMessage = AuthError.accountAlreadyExists(provider: provider, wasAnonymous: false).localizedDescription
                }
            } catch {
                if SocialAuthService.isCancellationError(error) { return }
                HapticManager.warning()
                authErrorMessage = error.localizedDescription
            }
        }
    }

    private func performAccountDeletion() {
        authErrorMessage = nil
        isAuthBusy = true
        Task {
            defer { isAuthBusy = false }
            do {
                let warning = try await firebaseService.deleteAccountAndData()
                HapticManager.success()
                if let warning, !warning.isEmpty {
                    firebaseService.lastActionError = warning
                }
                dismiss()
            } catch {
                if SocialAuthService.isCancellationError(error) { return }
                HapticManager.warning()
                authErrorMessage = error.localizedDescription
            }
        }
    }

    private func showProfileToast(_ msg: String) {
        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
            profileToastMessage = msg
        }
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                profileToastMessage = nil
            }
        }
    }

    @ViewBuilder
    private func audioCategoryRow(
        bus: AudioBus,
        isEnabled: Binding<Bool>,
        volume: Binding<Float>,
        accent: Color
    ) -> some View {
        let doubleVolume = Binding<Double>(
            get: { Double(volume.wrappedValue) },
            set: { volume.wrappedValue = Float($0) }
        )
        HStack(spacing: 10) {
            Button {
                HapticManager.selection()
                isEnabled.wrappedValue.toggle()
                if isEnabled.wrappedValue {
                    audioEngine.playTestPreview(for: bus)
                }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill((isEnabled.wrappedValue ? accent : Theme.textMuted).opacity(0.14))
                        .frame(width: 30, height: 30)
                    Image(systemName: isEnabled.wrappedValue ? bus.systemIcon : "speaker.slash")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(isEnabled.wrappedValue ? accent : Theme.textMuted)
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(LocalizedStringKey(bus.title))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(isEnabled.wrappedValue ? Theme.textPrimary : Theme.textMuted)
                    Spacer()
                    Text("\(Int((isEnabled.wrappedValue ? volume.wrappedValue : 0) * 100))%")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                }

                Slider(
                    value: doubleVolume,
                    in: 0...1,
                    onEditingChanged: { editing in
                        if !editing && isEnabled.wrappedValue {
                            audioEngine.playTestPreview(for: bus)
                        }
                    }
                )
                .tint(isEnabled.wrappedValue ? accent : Theme.textMuted)
                .disabled(!isEnabled.wrappedValue)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Account Linking & Deletion Section
private struct AccountSecuritySection: View {
    let isAnonymous: Bool
    let email: String?
    let linkedProviders: [String]
    let isBusy: Bool
    let errorMessage: String?
    let onAppleCompletion: (Result<ASAuthorization, Error>) -> Void
    let onGoogleSignIn: () -> Void
    let onSignOut: () -> Void
    let onDeleteAccount: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ACCOUNT & CLOUD SAVE")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.textSecondary)
                .tracking(1)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill((isAnonymous ? Theme.warning : Theme.success).opacity(0.16))
                            .frame(width: 42, height: 42)
                        Image(systemName: isAnonymous ? "person.crop.circle.badge.exclamationmark" : "checkmark.shield.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(isAnonymous ? Theme.warning : Theme.success)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(LocalizedStringKey(isAnonymous ? "Guest Hero (Device Only)" : "Cloud Account Linked"))
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.textPrimary)

                        if let email, !email.isEmpty {
                            Text(email)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        } else if !linkedProviders.isEmpty {
                            Text(Self.formattedProviderNames(linkedProviders))
                                .font(.system(size: 12, design: .rounded).weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        } else {
                            Text("Link Apple or Google to keep progress across devices.")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }

                    Spacer()
                }

                VStack(spacing: 10) {
                    if linkedProviders.contains("apple.com") {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.success)
                            Text("Apple Linked")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(Theme.tavernWoodDark.opacity(0.8))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Theme.success.opacity(0.45), lineWidth: 1)
                        )
                    } else {
                        SignInWithAppleButton(.signIn) { request in
                            SocialAuthService.shared.configureAppleButtonRequest(request)
                        } onCompletion: { result in
                            onAppleCompletion(result)
                        }
                        .signInWithAppleButtonStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .disabled(isBusy)
                    }

                    if linkedProviders.contains("google.com") {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.success)
                            Text("Google Linked")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(Theme.tavernWoodDark.opacity(0.8))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Theme.success.opacity(0.45), lineWidth: 1)
                        )
                    } else {
                        Button(action: onGoogleSignIn) {
                            HStack(spacing: 6) {
                                Image(systemName: "g.circle.fill")
                                Text("Google Sign-In")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, verticalPadding: 11, biome: .royalKingdom))
                        .disabled(isBusy)
                    }
                }

                if isBusy {
                    HStack(spacing: 8) {
                        ProgressView()
                            .tint(Theme.kingdomGoldBright)
                        Text("Processing account request...")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                if let err = errorMessage {
                    Text(err)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(Theme.danger)
                }

                Divider().background(Theme.border)

                HStack(spacing: 12) {
                    if !isAnonymous {
                        Button("Sign Out", action: onSignOut)
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.textSecondary, verticalPadding: 11, biome: .royalKingdom, withMoss: false))
                            .disabled(isBusy)
                    }

                    Button(role: .destructive, action: onDeleteAccount) {
                        HStack(spacing: 6) {
                            Image(systemName: "trash.fill")
                            Text("Delete Account")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, verticalPadding: 11, biome: .combatObsidian, withMoss: false))
                    .accessibilityIdentifier("profile_delete_account_button")
                    .disabled(isBusy)
                }
            }
            .royalCard(cornerRadius: 18, padding: 16, accentColor: Theme.kingdomGold)
        }
    }

    static func formattedProviderNames(_ providerIDs: [String]) -> String {
        let names = providerIDs.map { id -> String in
            switch id {
            case "apple.com": return "Apple"
            case "google.com": return "Google"
            case "password": return "Email"
            default: return id
            }
        }
        return Array(NSOrderedSet(array: names)).compactMap { $0 as? String }.joined(separator: " · ")
    }
}

// MARK: - Blocked Players Sheet
private struct BlockedPlayersSheet: View {
    let onClose: () -> Void
    @ObservedObject private var firebaseService = FirebaseService.shared
    @State private var resolvedNames: [String: String] = [:]

    var body: some View {
        let _ = firebaseService.blockedUsersRevision
        let uids = Array(BlockedUsersStore.blockedUIDs).sorted()

        NavigationStack {
            Group {
                if uids.isEmpty {
                    ContentUnavailableView(
                        "No Blocked Players",
                        systemImage: "checkmark.shield",
                        description: Text("Players you block will appear here.")
                    )
                } else {
                    List {
                        ForEach(uids, id: \.self) { uid in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(resolvedNames[uid] ?? "Player ••••\(String(uid.suffix(6)))")
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Text("ID: ••••\(String(uid.suffix(6)))")
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Unblock") {
                                    HapticManager.selection()
                                    firebaseService.unblockUser(uid: uid)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Blocked Players")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
            .task(id: uids) {
                guard !uids.isEmpty else { return }
                let fetched = await firebaseService.fetchCharacters(byUids: uids)
                for char in fetched {
                    resolvedNames[char.id] = char.username
                }
            }
        }
    }
}

// MARK: - Avatar Selector View
struct AvatarSelectorView: View {
    let initialAvatar: String
    let accentColor: Color
    let onConfirm: (String) -> Void
    @State private var draftAvatar: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(initialAvatar: String, accentColor: Color, onConfirm: @escaping (String) -> Void) {
        self.initialAvatar = initialAvatar
        self.accentColor = accentColor
        self.onConfirm = onConfirm
        self._draftAvatar = State(initialValue: initialAvatar)
    }

    let avatarOptions = [
        "avatar_knight", "avatar_mage", "avatar_archer", "avatar_healer",
        "avatar_dragon", "avatar_phoenix", "avatar_dumbbell", "avatar_shield",
        "avatar_potion", "avatar_crown"
    ]

    let columnLayout = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .clanHall, isAnimated: false)

            VStack(spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ROYAL PORTRAITS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGold)
                            .tracking(2)
                        Text("CHOOSE YOUR AVATAR")
                            .font(.system(.headline, design: .monospaced).weight(.black))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Spacer()
                    RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                ScrollView {
                    LazyVGrid(columns: columnLayout, spacing: 18) {
                        ForEach(avatarOptions, id: \.self) { avatar in
                            let isSelected = draftAvatar == avatar
                            Button(action: {
                                HapticManager.selection()
                                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                    draftAvatar = avatar
                                }
                            }) {
                                ZStack {
                                    if let uiImage = loadLocalAvatar(named: avatar) {
                                        Image(platformImage: uiImage)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 82, height: 82)
                                            .clipShape(Circle())
                                    } else {
                                        Image(systemName: "person.crop.circle.fill")
                                            .resizable()
                                            .frame(width: 82, height: 82)
                                            .foregroundStyle(Theme.textMuted)
                                    }
                                }
                                .padding(5)
                                .background(Theme.royalObsidian.opacity(0.9))
                                .clipShape(Circle())
                                .overlay(
                                    Circle()
                                        .stroke(isSelected ? accentColor : Theme.border, lineWidth: isSelected ? 3 : 1.5)
                                )
                                .overlay {
                                    if isSelected {
                                        RoyalSheenOverlay(cornerRadius: 46, ambientPeriodSeconds: 3.4)
                                            .clipShape(Circle())
                                    }
                                }
                                .scaleEffect(isSelected ? 1.05 : 0.96)
                            }
                            .buttonStyle(TactileButtonStyle())
                            .accessibilityLabel(avatar.replacingOccurrences(of: "avatar_", with: ""))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }

                Button("CONFIRM SELECTION") {
                    HapticManager.success()
                    onConfirm(draftAvatar)
                    dismiss()
                }
                .buttonStyle(KingdomGoldButtonStyle())
                .padding(.horizontal, 20)
                .padding(.bottom, 22)
            }
            .readableContainer()
        }
    }
}

struct AttributeCard: View {
    let name: String
    let value: Int
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 42, height: 42)
                .background(color.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(name.uppercased()))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text("\(value)")
                    .font(.system(.title3, design: .monospaced).weight(.black))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
            }
        }
        .tavernCard(cornerRadius: 14, padding: 12, accentColor: color, showMoss: false)
    }
}

struct RepHistoryRow: View {
    let name: String
    let count: Int
    let color: Color

    var body: some View {
        HStack {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text(LocalizedStringKey(name))
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(Theme.textPrimary)

            Spacer()

            Text("\(count) \(AppLanguageManager.shared.localized("reps"))")
                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                .foregroundStyle(Theme.kingdomGoldBright)
                .monospacedDigit()
        }
        .tavernCard(cornerRadius: 12, padding: 14, accentColor: color, showMoss: false)
    }
}

struct AchievementBadge: View {
    let title: String
    let desc: String
    let icon: String
    let unlocked: Bool

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(unlocked ? Theme.kingdomGold.opacity(0.16) : Color.black.opacity(0.24))
                    .frame(width: 54, height: 54)
                    .overlay(
                        Circle()
                            .stroke(
                                unlocked ? Theme.kingdomGoldBright : Theme.border,
                                lineWidth: unlocked ? 2 : 1
                            )
                    )

                Image(systemName: icon)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(unlocked ? Theme.kingdomGoldBright : Theme.textMuted)
            }

            Text(LocalizedStringKey(title))
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(unlocked ? Theme.textPrimary : Theme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(LocalizedStringKey(desc))
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(width: 112)
        .royalCard(cornerRadius: 14, padding: 12, accentColor: unlocked ? Theme.kingdomGold : nil)
        .opacity(unlocked ? 1 : 0.6)
    }
}

struct ProfileGearRow: View {
    let fallbackIcon: String
    let label: String
    let item: EquipmentItem?
    let emptyText: String
    let emptySubtext: String
    let accentColor: Color

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accentColor.opacity(0.14))
                    .frame(width: 50, height: 50)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(accentColor.opacity(0.45), lineWidth: 1.2)
                    )

                ItemIconView(item: item, fallbackIcon: fallbackIcon)
                    .frame(width: 42, height: 42)
                    .foregroundStyle(accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 4) {
                if let item = item {
                    HStack(spacing: 6) {
                        Text(LocalizedStringKey(item.name))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)

                        Text(LocalizedStringKey(item.rarity.rawValue.uppercased()))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(item.rarity.color.opacity(0.2))
                            .foregroundStyle(item.rarity.color)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }

                    HStack(spacing: 8) {
                        if item.combatPowerBonus > 0 {
                            Text("+\(item.combatPowerBonus) PWR")
                                .foregroundStyle(Theme.kingdomGoldBright)
                        }
                        if item.defense > 0 {
                            Text("+\(item.defense) DEF")
                                .foregroundStyle(Theme.success)
                        }
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                } else {
                    Text(LocalizedStringKey(emptyText))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)

                    Text(LocalizedStringKey(emptySubtext))
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(Theme.textMuted)
        }
        .contentShape(Rectangle())
    }
}
