import SwiftUI

struct RPGOnboardingView: View {
    let onComplete: () -> Void
    @State private var currentSlide: Int = 0
    @State private var isTransitioning: Bool = false
    @State private var transitionOpacity: Double = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // NPC dialogue content with interactive RPG choices and responses
    private let dialogues: [NPCDialogue] = [
        NPCDialogue(
            name: "Аларик",
            role: "Мастер Гильдии",
            message: "Приветствую тебя, путник! В нашей Таверне реальная физическая сила превращается в магию и опыт героя. Готов ли ты совершить свой первый подвиг?",
            themeColor: Theme.cyan,
            avatarIcon: "shield.lefthalf.filled",
            portraitAsset: "avatar_knight",
            featureText: "Синхронизация Apple Health и автоматический опыт за шаги",
            choiceIconA: "shield.lefthalf.filled",
            choiceIconB: "dollarsign.circle.fill",
            choiceA: "[Склонить голову] «Я готов к тренировкам, Мастер!»",
            choiceB: "[Спросить] «Какая награда ждёт впереди?»",
            replyA: "«Славный дух! Твои ежедневные усилия окупятся сполна. Ступай же к первым квестам!»",
            replyB: "«Золото, слава и эпические артефакты! Упорство здесь куёт сильнейших чемпионов.»"
        ),
        NPCDialogue(
            name: "Каэлин",
            role: "Мастер Классов",
            message: "Выбери свой боевой путь: сокрушай мечом, рази из лука, твори заклинания или исцеляй союзников. Каждый подход в реальной жизни — это удар по врагу здесь!",
            themeColor: Theme.archerColor,
            avatarIcon: "scope",
            portraitAsset: "avatar_archer",
            featureText: "4 уникальных класса с личными упражнениями и прокачкой",
            choiceIconA: "bolt.shield.fill",
            choiceIconB: "scope",
            choiceA: "[Сжать рукоять] «Я стану доблестным Мечником!»",
            choiceB: "[Натянуть тетиву] «Мой выбор — меткость Лучника!»",
            replyA: "«Мощь авангарда! Каждое подтягивание обрушит сокрушительный удар на броню монстров.»",
            replyB: "«Меткий взгляд! Приседания зарядят твой колчан сокрушительными критическими выстрелами.»"
        ),
        NPCDialogue(
            name: "Магистр Вариус",
            role: "Хранитель Катакомб",
            message: "В древних руинах таятся грозные боссы. Камера телефона отследит твою технику в реаль времени — чистые повторения нанесут прямой критический урон!",
            themeColor: Theme.danger,
            avatarIcon: "eye.fill",
            portraitAsset: "boss_shadow_reaper",
            featureText: "AI-камера в реальном времени, комбо-множитель и рейды",
            choiceIconA: "flame.fill",
            choiceIconB: "camera.viewfinder",
            choiceA: "[Приготовиться] «Монстры пожалеют, что проснулись!»",
            choiceB: "[Уточнить] «Как лучше поставить телефон?»",
            replyA: "«Вот это боевой настрой! Держи ритм подходов, чтобы разогнать комбо до x2.0!»",
            replyB: "«Поставь телефон в 2 метрах напротив себя — искусственный интеллект считает всё сам.»"
        ),
        NPCDialogue(
            name: "Герцог Бранбран",
            role: "Геральд Арены",
            message: "Слышишь рёв толпы? На Арене Славы тебя ждут живые PvP-дуэли 1 на 1 и битвы 3 на 3, а также клановые войны за место среди легенд!",
            themeColor: Theme.primary,
            avatarIcon: "crown.fill",
            portraitAsset: "avatar_crown",
            featureText: "Рейтинговые PvP дуэли, кланы, таверна и мировой босс",
            choiceIconA: "crown.fill",
            choiceIconB: "person.3.fill",
            choiceA: "[Бросить перчатку] «Я займу трон в таблице лидеров!»",
            choiceB: "[О гильдиях] «В клане побеждать интереснее.»",
            replyA: "«Арена любит отважных гладиаторов! Зарабатывай трофеи и поднимайся в топ лиг!»",
            replyB: "«Истинно так! Вместе с кланом легче одолеть Мирового Босса и разделить сокровища.»"
        ),
        NPCDialogue(
            name: "Гримли",
            role: "Хозяин Таверны",
            message: "За каждую каплю пота я отсыплю тебе золота и редкого снаряжения! Моя лавка полна клинков, амулетов и доспехов. Заходи в Таверну — приключение начинается!",
            themeColor: Theme.gold,
            avatarIcon: "bag.fill",
            portraitAsset: "avatar_potion",
            featureText: "Арсенал снаряжения, созвездия навыков и ежедневные квесты",
            choiceIconA: "bag.fill",
            choiceIconB: "sparkles",
            choiceA: "[Сделка] «Покажи лучшие товары, Гримли!»",
            choiceB: "[Поднять кубок] «За встречу в таверне!»",
            replyA: "«Лучшие мифические клинки уже ждут своего владельца! Вперёд на первую разминку!»",
            replyB: "«За твою силу, герой! Шагай в портал и выбери своё истинное призвание!»"
        )
    ]

    private var activeBackgroundType: BackgroundType {
        switch currentSlide {
        case 0: return .general
        case 1: return .trainingRuins
        case 2: return .castle
        case 3: return .arena
        case 4: return .tavern
        default: return .general
        }
    }

    var body: some View {
        ZStack {
            // Animated living scenery synced cleanly with each narrator chapter
            AnimatedBackgroundView(backgroundType: activeBackgroundType)
                .id(activeBackgroundType)
                .transition(.opacity.animation(.easeInOut(duration: 0.7)))

            if !isTransitioning {
                VStack(spacing: 0) {
                    // Header chrome with Skip action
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
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                                    currentSlide = dialogues.count - 1
                                }
                            }) {
                                Text("ПРОПУСТИТЬ")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(Theme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Theme.cardSurface.opacity(0.72))
                                    .clipShape(Capsule())
                                    .overlay(
                                        Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(TactileButtonStyle())
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)

                    // 5-Chapter Kinetic Rune Progress Stepper
                    HStack(spacing: 6) {
                        ForEach(0..<dialogues.count, id: \.self) { idx in
                            Capsule()
                                .fill(
                                    idx <= currentSlide
                                    ? dialogues[currentSlide].themeColor
                                    : Color.white.opacity(0.14)
                                )
                                .frame(height: idx == currentSlide ? 5 : 4)
                                .glow(color: idx == currentSlide ? dialogues[currentSlide].themeColor.opacity(0.6) : .clear, radius: 5)
                                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: currentSlide)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)

                    // Paged NPC Dialogues
                    TabView(selection: $currentSlide) {
                        ForEach(0..<dialogues.count, id: \.self) { idx in
                            NPCSpeechView(dialogue: dialogues[idx], isActive: currentSlide == idx)
                                .tag(idx)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))

                    // Bottom Action Bar
                    VStack(spacing: 10) {
                        if currentSlide < dialogues.count - 1 {
                            HStack(spacing: 12) {
                                if currentSlide > 0 {
                                    Button(action: {
                                        HapticManager.light()
                                        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
                                            currentSlide -= 1
                                        }
                                    }) {
                                        Image(systemName: "chevron.left")
                                            .font(.system(size: 16, weight: .bold))
                                            .frame(width: 50, height: 50)
                                            .foregroundColor(Theme.textPrimary)
                                            .background(ObsidianSurfaceBackground(cornerRadius: 15, opacity: 0.85))
                                    }
                                    .buttonStyle(TactileButtonStyle())
                                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                                }

                                Button(action: {
                                    withAnimation(.spring(response: 0.40, dampingFraction: 0.84)) {
                                        currentSlide += 1
                                    }
                                }) {
                                    HStack(spacing: 8) {
                                        Text("ДАЛЕЕ")
                                            .tracking(1.4)
                                        Image(systemName: "arrow.right")
                                            .font(.system(size: 14, weight: .heavy))
                                    }
                                }
                                .buttonStyle(
                                    RPGPrimaryButtonStyle(
                                        colors: [dialogues[currentSlide].themeColor == Theme.cyan ? Color(hex: "0284C7") : dialogues[currentSlide].themeColor, Theme.accent],
                                        cornerRadius: 16,
                                        textColor: .white,
                                        verticalPadding: 15
                                    )
                                )
                            }
                            .padding(.horizontal, 22)
                            .padding(.bottom, 26)
                        } else {
                            Button(action: startTavernTransition) {
                                HStack(spacing: 10) {
                                    Image(systemName: "door.left.hand.open")
                                        .font(.system(size: 17, weight: .bold))
                                    Text("ВОЙТИ В ТАВЕРНУ")
                                        .tracking(1.6)
                                }
                            }
                            .buttonStyle(
                                RPGPrimaryButtonStyle(
                                    colors: [Theme.gold, Color(hex: "EA580C")],
                                    cornerRadius: 18,
                                    textColor: .white,
                                    verticalPadding: 17
                                )
                            )
                            .padding(.horizontal, 22)
                            .padding(.bottom, 28)
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        }
                    }
                }
            }

            if isTransitioning {
                MagicalTunnelView()
                    .opacity(transitionOpacity)
                    .zIndex(100)
            }
        }
        .hideNavigationBar()
    }

    private func startTavernTransition() {
        HapticManager.heavy()
        withAnimation(.easeInOut(duration: reduceMotion ? 0.25 : 0.45)) {
            isTransitioning = true
            transitionOpacity = 1.0
        }

        let delay = reduceMotion ? 0.5 : 2.1
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            HapticManager.success()
            withAnimation(.easeInOut(duration: 0.4)) {
                onComplete()
            }
        }
    }
}

// MARK: - NPC Speech View Component

private struct NPCSpeechView: View {
    let dialogue: NPCDialogue
    let isActive: Bool

    @State private var orbitRotation: Double = 0
    @State private var portraitFloat: Bool = false
    @State private var isTypewritingComplete = false
    @State private var selectedChoiceIndex: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 18) {
                Spacer(minLength: 10)

                // Animated Character Portrait + Sigil Rings
                ZStack {
                    // Ambient backing halo
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [dialogue.themeColor.opacity(0.32), Color.clear],
                                center: .center,
                                startRadius: 12,
                                endRadius: 88
                            )
                        )
                        .frame(width: 176, height: 176)
                        .scaleEffect(portraitFloat ? 1.08 : 0.94)

                    // Outer dashed orbital rune ring
                    Circle()
                        .strokeBorder(
                            AngularGradient(
                                colors: [dialogue.themeColor.opacity(0.75), Color.clear, dialogue.themeColor.opacity(0.35), Color.clear],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 10])
                        )
                        .frame(width: 148, height: 148)
                        .rotationEffect(.degrees(orbitRotation))

                    // Inner portrait medallion with real character illustration
                    ZStack {
                        Circle()
                            .fill(Theme.cardBackground)
                            .frame(width: 118, height: 118)

                        if let portraitImg = loadLocalAvatar(named: dialogue.portraitAsset) {
                            Image(platformImage: portraitImg)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 114, height: 114)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: dialogue.avatarIcon)
                                .font(.system(size: 42, weight: .semibold))
                                .foregroundColor(dialogue.themeColor)
                        }
                    }
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [dialogue.themeColor, Color.white.opacity(0.4), dialogue.themeColor.opacity(0.5)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2.5
                            )
                    )
                    .shadow(color: dialogue.themeColor.opacity(0.45), radius: 16, x: 0, y: 6)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: dialogue.avatarIcon)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 30, height: 30)
                            .background(
                                Circle()
                                    .fill(dialogue.themeColor)
                                    .overlay(Circle().stroke(Theme.background, lineWidth: 2.5))
                            )
                            .offset(x: 2, y: 2)
                    }
                }
                .offset(y: portraitFloat && !reduceMotion ? -6 : 0)
                .padding(.top, 4)

                // NPC Speech Card (Dark Obsidian Fantasy Frame)
                VStack(alignment: .leading, spacing: 14) {
                    // Speaker Tag Bar
                    HStack(spacing: 8) {
                        Text(dialogue.name.uppercased())
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundColor(dialogue.themeColor)

                        Text("·")
                            .foregroundColor(Theme.textMuted)

                        Text(dialogue.role.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(Theme.textSecondary)
                            .lineLimit(1)

                        Spacer()

                        if !isTypewritingComplete {
                            HStack(spacing: 4) {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 8))
                                Text("ТАП")
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                            }
                            .foregroundColor(dialogue.themeColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(dialogue.themeColor.opacity(0.14))
                            .clipShape(Capsule())
                        }
                    }

                    // Kinetic Typewriter Copy
                    TypewriterText(
                        text: dialogue.message,
                        accentColor: dialogue.themeColor,
                        isActive: isActive,
                        isComplete: $isTypewritingComplete
                    )
                    .frame(minHeight: 74, alignment: .topLeading)

                    // Interactive Dialogue Choices
                    if isTypewritingComplete {
                        VStack(spacing: 9) {
                            if selectedChoiceIndex == nil {
                                choiceButton(icon: dialogue.choiceIconA, title: dialogue.choiceA, index: 0)
                                choiceButton(icon: dialogue.choiceIconB, title: dialogue.choiceB, index: 1)
                            } else {
                                // Show player response pill + NPC reply bubble
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(selectedChoiceIndex == 0 ? dialogue.choiceA : dialogue.choiceB)
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundColor(dialogue.themeColor)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(dialogue.themeColor.opacity(0.14))
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    HStack(alignment: .top, spacing: 10) {
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(dialogue.themeColor)
                                            .frame(width: 3)

                                        Text(selectedChoiceIndex == 0 ? dialogue.replyA : dialogue.replyB)
                                            .font(.system(size: 13, weight: .medium, design: .rounded))
                                            .foregroundColor(Theme.textPrimary.opacity(0.92))
                                            .italic()
                                            .lineSpacing(3)
                                    }
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.white.opacity(0.05))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .obsidianCard(cornerRadius: 22, padding: 20, accentColor: dialogue.themeColor)
                .dndBorder(color: dialogue.themeColor.opacity(0.55), length: 16, lineWidth: 1.8)
                .padding(.horizontal, 20)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !isTypewritingComplete {
                        HapticManager.light()
                        withAnimation(.easeOut(duration: 0.15)) {
                            isTypewritingComplete = true
                        }
                    }
                }

                // Feature Capability Pill
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(dialogue.themeColor)
                    Text(dialogue.featureText)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(ObsidianSurfaceBackground(cornerRadius: 14, accentColor: dialogue.themeColor, opacity: 0.72))
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 16)
        }
        .onAppear {
            startPortraitLoops()
        }
        .onChange(of: isActive) { _, active in
            if active {
                selectedChoiceIndex = nil
            }
        }
    }

    @ViewBuilder
    private func choiceButton(icon: String, title: String, index: Int) -> some View {
        Button(action: {
            HapticManager.selection()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                selectedChoiceIndex = index
            }
        }) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(dialogue.themeColor)
                    .frame(width: 24, height: 24)
                    .background(dialogue.themeColor.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text(title)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.textPrimary)
                    .multilineTextAlignment(.leading)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(dialogue.themeColor)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(dialogue.themeColor.opacity(0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(dialogue.themeColor.opacity(0.40), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(TactileButtonStyle())
    }

    private func startPortraitLoops() {
        guard !reduceMotion else { return }
        orbitRotation = 0
        portraitFloat = false
        withAnimation(.linear(duration: 14.0).repeatForever(autoreverses: false)) {
            orbitRotation = 360
        }
        withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
            portraitFloat = true
        }
    }
}

// MARK: - Kinetic Typewriter Component

struct TypewriterText: View {
    let text: String
    var accentColor: Color = Theme.gold
    var isActive: Bool = true
    @Binding var isComplete: Bool

    @State private var visibleCount: Int = 0
    @State private var animateTask: Task<Void, Never>? = nil
    @State private var cursorVisible: Bool = true

    var body: some View {
        Group {
            if isComplete {
                Text(text)
                    .font(.system(.callout, design: .rounded))
                    .foregroundColor(Theme.textPrimary.opacity(0.95))
            } else {
                let prefix = String(text.prefix(visibleCount))
                HStack(spacing: 0) {
                    Text(prefix)
                        .font(.system(.callout, design: .rounded))
                        .foregroundColor(Theme.textPrimary.opacity(0.95))
                    + Text(cursorVisible ? " ▌" : "")
                        .font(.system(.callout, design: .monospaced))
                        .foregroundColor(accentColor)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .lineSpacing(4.5)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onAppear {
            if isActive { startTyping() }
        }
        .onChange(of: isActive) { _, active in
            if active {
                startTyping()
            } else {
                animateTask?.cancel()
            }
        }
        .onChange(of: text) { _, _ in
            if isActive { startTyping() }
        }
        .onChange(of: isComplete) { _, finished in
            if finished {
                animateTask?.cancel()
                visibleCount = text.count
            }
        }
        .onDisappear {
            animateTask?.cancel()
        }
    }

    private func startTyping() {
        animateTask?.cancel()
        visibleCount = 0
        isComplete = false
        let total = text.count
        animateTask = Task {
            var count = 0
            while count < total {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 24_000_000) // ~42fps smooth 3-char chunks
                if Task.isCancelled { return }
                count = min(total, count + 3)
                await MainActor.run {
                    self.visibleCount = count
                    if count % 18 == 0 {
                        self.cursorVisible.toggle()
                    }
                }
            }
            if !Task.isCancelled {
                await MainActor.run {
                    self.isComplete = true
                    HapticManager.light()
                }
            }
        }
    }
}

// MARK: - NPCDialogue Model

struct NPCDialogue {
    let name: String
    let role: String
    let message: String
    let themeColor: Color
    let avatarIcon: String
    let portraitAsset: String
    let featureText: String

    let choiceIconA: String
    let choiceIconB: String
    let choiceA: String
    let choiceB: String
    let replyA: String
    let replyB: String
}

// MARK: - Portal Leaf Tunnel Warp Transition

private struct MagicalTunnelView: View {
    @State private var ringExpansion: CGFloat = 0.08
    @State private var leaves: [TunnelLeaf] = []

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [Color(hex: "25163B"), Color(hex: "080510")],
                center: .center,
                startRadius: 20,
                endRadius: 550
            )
            .ignoresSafeArea()

            StarsOverlay()
                .opacity(0.85)

            ForEach(0..<5, id: \.self) { i in
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Theme.gold.opacity(0.35), Theme.archerColor.opacity(0.12), Color.clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2.5
                    )
                    .scaleEffect(ringExpansion * CGFloat(i + 1) * 0.72)
                    .opacity(max(0, 1.0 - Double(ringExpansion * 0.25)))
            }

            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                Canvas { context, size in
                    let elapsed = timeline.date.timeIntervalSinceReferenceDate
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)

                    for leaf in leaves {
                        let age = (elapsed - leaf.birthTime).truncatingRemainder(dividingBy: leaf.duration)
                        let p = age < 0 ? (age + leaf.duration) / leaf.duration : age / leaf.duration
                        let distance = (max(size.width, size.height) * 0.65) * p
                        let x = center.x + cos(leaf.angle) * distance
                        let y = center.y + sin(leaf.angle) * distance
                        let currentSize = leaf.baseSize * (0.25 + p * 1.45)
                        let opacity = p < 0.12 ? (p / 0.12) : (p > 0.78 ? (1.0 - p) / 0.22 : 1.0)

                        context.drawLayer { ctx in
                            ctx.opacity = opacity
                            ctx.translateBy(x: x, y: y)
                            ctx.rotate(by: .degrees(leaf.rotationSpeed * elapsed * 55))
                            var path = Path()
                            path.addEllipse(in: CGRect(x: -currentSize / 2, y: -currentSize / 2, width: currentSize, height: currentSize * 0.52))
                            ctx.fill(path, with: .color(leaf.color))
                        }
                    }
                }
            }
            .ignoresSafeArea()

            VStack(spacing: 10) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 38))
                    .foregroundColor(Theme.goldBright)
                    .glow(color: Theme.gold, radius: 18)
                Text("ОТКРЫВАЕМ ТАВЕРНУ...")
                    .font(.system(size: 13, weight: .black, design: .monospaced))
                    .tracking(2.5)
                    .foregroundColor(Theme.textPrimary)
            }
        }
        .onAppear {
            let now = Date().timeIntervalSinceReferenceDate
            leaves = (0..<42).map { i in
                let angle = Double(i) * (2.0 * .pi / 42.0) + Double.random(in: -0.15...0.15)
                let colors = [Theme.gold, Theme.archerColor, Theme.cyan, Theme.danger]
                return TunnelLeaf(
                    angle: angle,
                    duration: Double.random(in: 1.4...2.2),
                    birthTime: now - Double.random(in: 0...2.0),
                    baseSize: CGFloat.random(in: 10...20),
                    rotationSpeed: Double.random(in: -2.2...2.2),
                    color: colors[i % colors.count]
                )
            }
            withAnimation(.easeOut(duration: 2.0)) {
                ringExpansion = 3.2
            }
        }
    }
}

private struct TunnelLeaf {
    let angle: Double
    let duration: Double
    let birthTime: Double
    let baseSize: CGFloat
    let rotationSpeed: Double
    let color: Color
}
