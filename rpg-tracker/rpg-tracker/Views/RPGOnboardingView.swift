import SwiftUI
import AuthenticationServices

struct RPGOnboardingView: View {
    private enum OnboardingSheet: Identifiable {
        case legal(LegalDocumentRef)
        case returningSignIn

        var id: String {
            switch self {
            case .legal(let doc): return "legal_\(doc.id)"
            case .returningSignIn: return "returningSignIn"
            }
        }
    }

    let onComplete: () -> Void
    @State private var currentSlide: Int = 0
    @State private var isTransitioning: Bool = false
    @State private var activeSheet: OnboardingSheet? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let dialogues: [NPCDialogue] = [
        NPCDialogue(
            name: "Alaric",
            role: "Guild Master",
            message: "Welcome, traveler! Inside our mossy Tavern, real workouts forge real power. Ready for your first quest?",
            themeColor: Theme.mossBright,
            avatarIcon: "shield.lefthalf.filled",
            portraitAsset: "avatar_knight",
            featureText: "Apple Health sync turns daily steps into hero XP",
            biome: .tavernMoss,
            choiceIconA: "shield.lefthalf.filled",
            choiceIconB: Theme.goldCoinIcon,
            choiceA: "I am ready to train, Master!",
            choiceB: "What rewards await?",
            replyA: "True grit! Every daily effort pays off in steel and honor.",
            replyB: "Gold, glory, and mythic gear forged for real effort."
        ),
        NPCDialogue(
            name: "Kaelin",
            role: "Class Mentor",
            message: "Pick your path: pull-ups fuel the Vanguard blade, squats launch Ranger arrows, push-ups cast Arcane fire, and dips heal allies.",
            themeColor: Theme.archerColor,
            avatarIcon: "scope",
            portraitAsset: "avatar_archer",
            featureText: "4 hero classes matched to real bodyweight exercises",
            biome: .tavernMoss,
            choiceIconA: "bolt.shield.fill",
            choiceIconB: "scope",
            choiceA: "I'll wield the Vanguard's Sword (Pull-ups)",
            choiceB: "I choose the Ranger's Bow (Squats)",
            replyA: "Crushing vanguard power! Every pull-up shatters enemy armor.",
            replyB: "Sharp eye! Deep squats charge piercing critical volleys.",
            preferredClassA: .swordsman,
            preferredClassB: .archer
        ),
        NPCDialogue(
            name: "Magister Varius",
            role: "Ruin Warden",
            message: "Set your phone 2 meters away. Our AI reticle tracks your form in real time—clean reps land critical strikes!",
            themeColor: Theme.danger,
            avatarIcon: "camera.viewfinder",
            portraitAsset: "boss_shadow_reaper",
            featureText: "Real-time AI pose reticle, combo multiplier & boss raids",
            biome: .combatObsidian,
            choiceIconA: "flame.fill",
            choiceIconB: "camera.viewfinder",
            choiceA: "Bring on the monsters!",
            choiceB: "How do I aim the camera?",
            replyA: "Hold your tempo to build combos up to x2.0!",
            replyB: "Keep your full body inside the reticle frame — AI counts automatically."
        ),
        NPCDialogue(
            name: "Duke Branbran",
            role: "Royal Herald",
            message: "Hear the Kingdom Arena roar! Challenge friends 1v1, enter 3v3 co-op battles, and rise with your Clan in Castle Wars.",
            themeColor: Theme.kingdomGold,
            avatarIcon: "crown.fill",
            portraitAsset: "avatar_crown",
            featureText: "1v1 duels, 3v3 co-op, Clan Halls & World Bosses",
            biome: .royalKingdom,
            choiceIconA: "crown.fill",
            choiceIconB: "person.3.fill",
            choiceA: "I will claim the Arena throne!",
            choiceB: "We conquer faster as a Clan.",
            replyA: "Bold words, champion! Climb the league trophies to prove it.",
            replyB: "Indeed! Shared Clan buffs empower every workout."
        ),
        NPCDialogue(
            name: "Grimly",
            role: "Tavern Keeper",
            message: "For every drop of sweat, my Armory holds blades, armor, and relics. Step through the doors — your legend begins!",
            themeColor: Theme.gold,
            avatarIcon: "bag.fill",
            portraitAsset: "avatar_potion",
            featureText: "Armory gear upgrades, Constellations & daily streaks",
            biome: .tavernMoss,
            choiceIconA: "bag.fill",
            choiceIconB: "sparkles",
            choiceA: "Show me your finest gear, Grimly!",
            choiceB: "Let's enter the Tavern!",
            replyA: "Mythic blades await those who earn them. Warm up!",
            replyB: "To your strength, hero! Choose your class ahead!"
        )
    ]

    private var activeBackgroundType: BackgroundType {
        switch currentSlide {
        case 0: return .tavern
        case 1: return .trainingRuins
        case 2: return .castle
        case 3: return .arena
        case 4: return .tavern
        default: return .general
        }
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: activeBackgroundType)

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(dialogues[currentSlide].themeColor)
                            .glow(color: dialogues[currentSlide].themeColor, radius: 6)

                        Text("FITRPG")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .tracking(2.0)
                            .foregroundColor(Theme.textPrimary)
                    }

                    Spacer()

                    if currentSlide < dialogues.count - 1 {
                        Button(action: {
                            HapticManager.light()
                            FitRPGAudioEngine.shared.play(.uiTap)
                            withAnimation(reduceMotion ? nil : Theme.Motion.card) {
                                currentSlide = dialogues.count - 1
                            }
                        }) {
                            Text("SKIP")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(Theme.tavernWoodDark.opacity(0.85))
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule().stroke(Theme.mossBright.opacity(0.32), lineWidth: 1)
                                )
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(TactileButtonStyle())
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)

                // Stepper
                HStack(spacing: 6) {
                    ForEach(0..<dialogues.count, id: \.self) { idx in
                        Capsule()
                            .fill(
                                idx <= currentSlide
                                ? dialogues[currentSlide].themeColor
                                : Color.white.opacity(0.16)
                            )
                            .frame(height: idx == currentSlide ? 5 : 4)
                            .animation(reduceMotion ? nil : Theme.Motion.snappy, value: currentSlide)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)

                TabView(selection: $currentSlide) {
                    ForEach(0..<dialogues.count, id: \.self) { idx in
                        NPCSpeechView(dialogue: dialogues[idx], isActive: currentSlide == idx)
                            .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                // Bottom Action Bar
                VStack(spacing: 10) {
                    let current = dialogues[currentSlide]
                    if currentSlide < dialogues.count - 1 {
                        HStack(spacing: 12) {
                            if currentSlide > 0 {
                                Button(action: {
                                    HapticManager.light()
                                    FitRPGAudioEngine.shared.play(.uiTap)
                                    withAnimation(reduceMotion ? nil : Theme.Motion.card) {
                                        currentSlide -= 1
                                    }
                                }) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 16, weight: .bold))
                                        .frame(width: 50, height: 50)
                                        .foregroundColor(Theme.textPrimary)
                                        .background(
                                            ObsidianSurfaceBackground(cornerRadius: 15, opacity: 0.90, biome: current.biome)
                                        )
                                }
                                .buttonStyle(TactileButtonStyle())
                                .accessibilityLabel("Previous")
                            }

                            Button(action: {
                                HapticManager.selection()
                                FitRPGAudioEngine.shared.play(.uiTap)
                                withAnimation(reduceMotion ? nil : Theme.Motion.card) {
                                    currentSlide += 1
                                }
                            }) {
                                HStack(spacing: 8) {
                                    Text("NEXT")
                                        .tracking(1.3)
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 14, weight: .heavy))
                                }
                            }
                            .buttonStyle(
                                RPGPrimaryButtonStyle(
                                    colors: current.biome == .royalKingdom
                                        ? [Theme.kingdomGold, Theme.kingdomBronze]
                                        : [current.themeColor, Theme.tavernWoodHighlight],
                                    cornerRadius: 16,
                                    textColor: .white,
                                    verticalPadding: 15,
                                    biome: current.biome
                                )
                            )
                        }
                        .padding(.horizontal, 22)

                        returningSignInButton
                            .padding(.bottom, 18)
                    } else {
                        VStack(spacing: 10) {
                            VStack(spacing: 4) {
                                Text("By continuing you agree to our")
                                    .foregroundStyle(Theme.textMuted)
                                    .multilineTextAlignment(.center)
                                HStack(spacing: 6) {
                                    Button {
                                        HapticManager.selection()
                                        activeSheet = .legal(LegalDocumentRef(name: "terms", title: "Terms of Use"))
                                    } label: {
                                        Text("Terms of Use")
                                            .frame(minHeight: 44)
                                            .padding(.horizontal, 4)
                                            .contentShape(Rectangle())
                                    }
                                    .foregroundStyle(Theme.kingdomGoldBright)
                                    Text("&")
                                        .foregroundStyle(Theme.textMuted)
                                    Button {
                                        HapticManager.selection()
                                        activeSheet = .legal(LegalDocumentRef(name: "privacy", title: "Privacy Policy"))
                                    } label: {
                                        Text("Privacy Policy")
                                            .frame(minHeight: 44)
                                            .padding(.horizontal, 4)
                                            .contentShape(Rectangle())
                                    }
                                    .foregroundStyle(Theme.kingdomGoldBright)
                                }
                            }
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 22)

                            Button(action: enterTavern) {
                                HStack(spacing: 10) {
                                    Image(systemName: "flame.fill")
                                        .font(.system(size: 15, weight: .bold))
                                    Text("ENTER THE TAVERN")
                                        .tracking(1.4)
                                }
                            }
                            .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 16))
                            .disabled(isTransitioning)
                            .padding(.horizontal, 22)

                            returningSignInButton
                                .padding(.bottom, 18)
                        }
                    }
                }
            }
            .readableContainer()
        }
        .hideNavigationBar()
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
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
            case .returningSignIn:
                ReturningHeroSignInSheet {
                    activeSheet = nil
                    enterTavern()
                }
            }
        }
    }

    private var returningSignInButton: some View {
        Button {
            HapticManager.selection()
            activeSheet = .returningSignIn
        } label: {
            Text("Already have a hero? Sign in")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.kingdomGoldBright.opacity(0.92))
                .underline()
                .padding(.vertical, 6)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isTransitioning)
    }

    private func enterTavern() {
        guard !isTransitioning else { return }
        isTransitioning = true
        HapticManager.success()
        FitRPGAudioEngine.shared.play(.appLaunchStinger)
        onComplete()
    }
}

struct ReturningHeroSignInSheet: View {
    let onSignedIn: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isBusy = false
    @State private var errorMessage: String? = nil
    @State private var legalDoc: LegalDocumentRef? = nil

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .tavern, isAnimated: false)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    HStack {
                        Spacer()
                        RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(Theme.kingdomGold.opacity(0.16))
                                .frame(width: 78, height: 78)
                                .overlay(
                                    Circle().stroke(Theme.kingdomGoldBright.opacity(0.6), lineWidth: 1.8)
                                )
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.system(size: 32, weight: .bold))
                                .foregroundStyle(Theme.kingdomGoldBright)
                        }

                        VStack(spacing: 6) {
                            Text("Sign In")
                                .font(.system(.title2, design: .rounded).weight(.black))
                                .foregroundStyle(Theme.textPrimary)

                            Text("Sign in with Apple or Google to restore your saved cloud hero.")
                                .font(.system(.subheadline, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(spacing: 12) {
                            SignInWithAppleButton(.signIn) { request in
                                SocialAuthService.shared.configureAppleButtonRequest(request)
                            } onCompletion: { result in
                                performExistingSignIn {
                                    try await SocialAuthService.shared.handleAppleButtonCompletion(result, forceExistingSignIn: true)
                                }
                            }
                            .signInWithAppleButtonStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .disabled(isBusy)

                            Button {
                                performExistingSignIn {
                                    try await SocialAuthService.shared.signInWithGoogle(forceExistingSignIn: true)
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "g.circle.fill")
                                    Text("Google Sign-In")
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, verticalPadding: 13, biome: .royalKingdom))
                            .disabled(isBusy)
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

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.danger)
                                .multilineTextAlignment(.center)
                        }

                        VStack(spacing: 4) {
                            Text("By continuing you agree to our")
                                .foregroundStyle(Theme.textMuted)
                                .multilineTextAlignment(.center)
                            HStack(spacing: 6) {
                                Button {
                                    HapticManager.selection()
                                    legalDoc = LegalDocumentRef(name: "terms", title: "Terms of Use")
                                } label: {
                                    Text("Terms of Use")
                                        .frame(minHeight: 44)
                                        .padding(.horizontal, 4)
                                        .contentShape(Rectangle())
                                }
                                .foregroundStyle(Theme.kingdomGoldBright)
                                Text("&")
                                    .foregroundStyle(Theme.textMuted)
                                Button {
                                    HapticManager.selection()
                                    legalDoc = LegalDocumentRef(name: "privacy", title: "Privacy Policy")
                                } label: {
                                    Text("Privacy Policy")
                                        .frame(minHeight: 44)
                                        .padding(.horizontal, 4)
                                        .contentShape(Rectangle())
                                }
                                .foregroundStyle(Theme.kingdomGoldBright)
                            }
                        }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .padding(.top, 4)
                    }
                    .royalCard(cornerRadius: 22, padding: 22, accentColor: Theme.kingdomGold)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 28)
                }
                .readableContainer(maxWidth: 480)
            }
        }
        .presentationDetents([.large])
        .sheet(item: $legalDoc) { doc in
            NavigationStack {
                LegalDocumentView(documentName: doc.name)
                    .navigationTitle(LocalizedStringKey(doc.title))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { legalDoc = nil }
                        }
                    }
            }
        }
    }

    private func performExistingSignIn(_ action: @escaping () async throws -> Void) {
        errorMessage = nil
        isBusy = true
        Task { @MainActor in
            defer { isBusy = false }
            do {
                try await action()
                HapticManager.success()
                onSignedIn()
            } catch {
                if SocialAuthService.isCancellationError(error) { return }
                HapticManager.warning()
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct NPCSpeechView: View {
    let dialogue: NPCDialogue
    let isActive: Bool

    @State private var selectedChoiceIndex: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 18) {
                Spacer(minLength: 8)

                // Portrait medallion
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [dialogue.themeColor.opacity(0.28), Color.clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: 82
                            )
                        )
                        .frame(width: 158, height: 158)

                    ZStack {
                        Circle()
                            .fill(Theme.tavernWoodDark)
                            .frame(width: 112, height: 112)

                        if let portraitImg = loadLocalAvatar(named: dialogue.portraitAsset) {
                            Image(platformImage: portraitImg)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 108, height: 108)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: dialogue.avatarIcon)
                                .font(.system(size: 40, weight: .semibold))
                                .foregroundColor(dialogue.themeColor)
                        }
                    }
                    .overlay(
                        Circle()
                            .stroke(
                                dialogue.biome == .royalKingdom ? Theme.kingdomGold : dialogue.themeColor,
                                lineWidth: 2.5
                            )
                    )
                    .shadow(color: dialogue.themeColor.opacity(0.35), radius: 12, x: 0, y: 5)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: dialogue.avatarIcon)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(dialogue.themeColor)
                                    .overlay(Circle().stroke(Theme.background, lineWidth: 2.5))
                            )
                    }
                }
                .padding(.top, 4)

                // Dialogue Plaque
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Text(LocalizedStringKey(dialogue.name))
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundColor(dialogue.themeColor)

                        Text("·")
                            .foregroundColor(Theme.textMuted)

                        Text(LocalizedStringKey(dialogue.role))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(Theme.textSecondary)
                            .lineLimit(1)

                        Spacer()
                    }

                    Text(LocalizedStringKey(dialogue.message))
                        .font(.system(.callout, design: .rounded))
                        .foregroundColor(Theme.textPrimary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 9) {
                        if selectedChoiceIndex == nil {
                            choiceButton(
                                icon: dialogue.choiceIconA,
                                title: dialogue.choiceA,
                                index: 0,
                                preferredClass: dialogue.preferredClassA
                            )
                            choiceButton(
                                icon: dialogue.choiceIconB,
                                title: dialogue.choiceB,
                                index: 1,
                                preferredClass: dialogue.preferredClassB
                            )
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(LocalizedStringKey(selectedChoiceIndex == 0 ? dialogue.choiceA : dialogue.choiceB))
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(dialogue.themeColor)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(dialogue.themeColor.opacity(0.14))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                HStack(alignment: .top, spacing: 10) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(dialogue.themeColor)
                                        .frame(width: 3)

                                    Text(LocalizedStringKey(selectedChoiceIndex == 0 ? dialogue.replyA : dialogue.replyB))
                                        .font(.system(size: 13, weight: .medium, design: .rounded))
                                        .foregroundColor(Theme.textPrimary.opacity(0.94))
                                        .italic()
                                        .lineSpacing(3)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white.opacity(0.05))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .opacity
                            ))
                        }
                    }
                }
                .obsidianCard(cornerRadius: 22, padding: 20, accentColor: dialogue.themeColor, biome: dialogue.biome, showMoss: dialogue.biome == .tavernMoss)
                .dndBorder(color: (dialogue.biome == .royalKingdom ? Theme.kingdomGold : dialogue.themeColor).opacity(0.55), length: 14, lineWidth: 1.6, cornerRadius: 22)
                .padding(.horizontal, 20)

                // Feature Capability Pill
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(dialogue.themeColor)
                    Text(LocalizedStringKey(dialogue.featureText))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    ObsidianSurfaceBackground(cornerRadius: 14, accentColor: dialogue.themeColor, opacity: 0.78, biome: dialogue.biome)
                )
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 16)
        }
        .onChange(of: isActive) { _, active in
            if active {
                selectedChoiceIndex = nil
            }
        }
    }

    @ViewBuilder
    private func choiceButton(icon: String, title: String, index: Int, preferredClass: CharacterClass?) -> some View {
        Button(action: {
            HapticManager.selection()
            if let cls = preferredClass {
                UserDefaults.standard.set(cls.rawValue, forKey: "preferred_starter_class")
            }
            withAnimation(reduceMotion ? nil : Theme.Motion.card) {
                selectedChoiceIndex = index
            }
        }) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(dialogue.themeColor)
                    .frame(width: 28, height: 28)
                    .background(dialogue.themeColor.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Text(LocalizedStringKey(title))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.textPrimary)
                    .multilineTextAlignment(.leading)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(dialogue.themeColor)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(dialogue.themeColor.opacity(0.13))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(dialogue.themeColor.opacity(0.38), lineWidth: 1)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(TactileButtonStyle())
    }
}

struct NPCDialogue {
    let name: String
    let role: String
    let message: String
    let themeColor: Color
    let avatarIcon: String
    let portraitAsset: String
    let featureText: String
    var biome: RPGBiome = .tavernMoss

    let choiceIconA: String
    let choiceIconB: String
    let choiceA: String
    let choiceB: String
    let replyA: String
    let replyB: String
    var preferredClassA: CharacterClass? = nil
    var preferredClassB: CharacterClass? = nil
}
