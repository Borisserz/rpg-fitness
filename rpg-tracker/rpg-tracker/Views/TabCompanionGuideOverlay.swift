import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Tab Companion Model

enum TabCompanionMotionStyle: Sendable {
    case wizardFloat
    case sageBreath
    case flameFlicker
    case slimeBounce
}

struct TabCompanionProfile: Identifiable, Sendable {
    let tabIndex: Int
    let assetName: String
    let frameAssets: [String]
    let accentHex: String
    let motionStyle: TabCompanionMotionStyle
    let nameEN: String
    let nameRU: String
    let hintsEN: [String]
    let hintsRU: [String]

    var id: Int { tabIndex }

    func activeFrameAsset(at time: TimeInterval, isHinting: Bool) -> String {
        guard frameAssets.count > 1 else { return assetName }
        switch motionStyle {
        case .sageBreath:
            // Periodically raise staff (f1) and point forward at buttons (f2)
            let cycle = isHinting ? 2.8 : 5.6
            let u = (time.truncatingRemainder(dividingBy: cycle) + cycle).truncatingRemainder(dividingBy: cycle) / cycle
            if isHinting {
                if u < 0.16 { return frameAssets[1] }
                if u < 0.78 { return frameAssets[2] }
                return frameAssets[0]
            } else {
                if u > 0.62 && u < 0.70 { return frameAssets[1] }
                if u >= 0.70 && u < 0.94 { return frameAssets[2] }
                return frameAssets[0]
            }
        case .flameFlicker, .slimeBounce:
            // Periodically roll pixel eyes (right -> up -> left -> down -> right)
            let cycle = isHinting ? 2.2 : 4.8
            let u = (time.truncatingRemainder(dividingBy: cycle) + cycle).truncatingRemainder(dividingBy: cycle) / cycle
            if isHinting {
                let idx = Int(u * Double(frameAssets.count)) % frameAssets.count
                return frameAssets[idx]
            } else {
                if u < 0.56 { return frameAssets[0] }
                let rollProgress = (u - 0.56) / 0.44
                let idx = min(frameAssets.count - 1, Int(rollProgress * Double(frameAssets.count)))
                return frameAssets[idx]
            }
        case .wizardFloat:
            let idx = Int(time * 3.0) % frameAssets.count
            return frameAssets[idx]
        }
    }

    static func profile(for tab: Int) -> TabCompanionProfile {
        switch tab {
        case 0:
            return TabCompanionProfile(
                tabIndex: 0,
                assetName: "companion_wizard_blue",
                frameAssets: ["companion_wizard_blue"],
                accentHex: "60A5FA",
                motionStyle: .wizardFloat,
                nameEN: "ARCANE GUIDE",
                nameRU: "МАГ-НАСТАВНИК",
                hintsEN: [
                    "Scroll to Tavern Bounties below to earn bonus XP & gold!",
                    "Tap an Active Hero Class card to switch your combat path.",
                    "Tap Sync on Apple Health to turn daily steps into XP!"
                ],
                hintsRU: [
                    "Листай к Заданиям таверны ниже — за них дают XP и золото!",
                    "Нажми на карточку класса героя, чтобы сменить путь развития.",
                    "Жми Синхронизацию Apple Health, чтобы шаги приносили опыт!"
                ]
            )
        case 1:
            return TabCompanionProfile(
                tabIndex: 1,
                assetName: "companion_sage_green",
                frameAssets: ["companion_sage_green_f0", "companion_sage_green_f1", "companion_sage_green_f2"],
                accentHex: "10B981",
                motionStyle: .sageBreath,
                nameEN: "FOREST SAGE",
                nameRU: "ЛЕСНОЙ ДРУИД",
                hintsEN: [
                    "Tap the GO button above or pick any exercise card!",
                    "Turn the Session Target dial to choose your rep goal.",
                    "Each exercise levels up a different RPG hero class!"
                ],
                hintsRU: [
                    "Жми кнопку GO сверху или выбери упражнение ниже!",
                    "Покрути диск цели сессии, чтобы задать число повторений.",
                    "Каждое упражнение качает отдельный класс героя!"
                ]
            )
        case 2:
            return TabCompanionProfile(
                tabIndex: 2,
                assetName: "companion_flame_spirit",
                frameAssets: ["companion_flame_spirit_f0", "companion_flame_spirit_f1", "companion_flame_spirit_f2", "companion_flame_spirit_f3"],
                accentHex: "FBBF24",
                motionStyle: .flameFlicker,
                nameEN: "IGNIS",
                nameRU: "ОГОНЁК АРЕНЫ",
                hintsEN: [
                    "Tap 1v1 Speed Duel for a 60s live battle, or Story Campaign!",
                    "Try Boss Raid — every rep deals direct damage to the boss.",
                    "Switch to 1v1 Leaderboard at the top to check your rank!"
                ],
                hintsRU: [
                    "Жми Дуэль 1 на 1 для быстрой битвы или Сюжетную кампанию!",
                    "Попробуй Рейд на босса — каждое повторение наносит урон боссу.",
                    "Открой Рейтинг 1 на 1 сверху, чтобы увидеть свою позицию!"
                ]
            )
        case 3:
            return TabCompanionProfile(
                tabIndex: 3,
                assetName: "companion_wizard_royal",
                frameAssets: ["companion_wizard_royal"],
                accentHex: "F87171",
                motionStyle: .wizardFloat,
                nameEN: "GUILD HERALD",
                nameRU: "ГЛАШАТАЙ КЛАНА",
                hintsEN: [
                    "Tap Create a New Clan or press Join on any guild below!",
                    "Use Leaderboards & Friends tabs above to challenge allies.",
                    "Guild members unlock passive XP buffs and clan wars!"
                ],
                hintsRU: [
                    "Нажми Создать клан или Вступить у любой гильдии ниже!",
                    "Вкладки Рейтинг и Друзья сверху — для вызова союзников.",
                    "В клане открываются пассивные баффы и войны гильдий!"
                ]
            )
        default:
            return TabCompanionProfile(
                tabIndex: 4,
                assetName: "companion_slime_cyan",
                frameAssets: ["companion_slime_cyan_f0", "companion_slime_cyan_f1", "companion_slime_cyan_f2", "companion_slime_cyan_f3"],
                accentHex: "22D3EE",
                motionStyle: .slimeBounce,
                nameEN: "FROST SLIME",
                nameRU: "ЛЕДЯНОЙ СЛАЙМ",
                hintsEN: [
                    "Tap Attack World Boss to strike the global Titan with reps!",
                    "Every completed set chips down the server boss HP bar.",
                    "Check back after training to claim raid rewards!"
                ],
                hintsRU: [
                    "Жми атаку босса, чтобы внести свой урон в общий рейд!",
                    "Каждое повторение здесь снимает HP у мирового Титана.",
                    "Возвращайся после тренировки за наградами рейда!"
                ]
            )
        }
    }
}

// MARK: - Passive Global Touch Activity Tracker (Zero Interference)

#if canImport(UIKit)
private final class PassthroughTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onTouchActivity: (() -> Void)?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        requiresExclusiveTouchType = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        onTouchActivity?()
        state = .failed
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

private struct TouchActivityObserverView: UIViewRepresentable {
    let onActivity: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onActivity: onActivity)
    }

    func makeUIView(context: Context) -> ObserverHostView {
        let view = ObserverHostView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.onAttachToWindow = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: ObserverHostView, context: Context) {
        context.coordinator.onActivity = onActivity
    }

    static func dismantleUIView(_ uiView: ObserverHostView, coordinator: Coordinator) {
        coordinator.detach()
    }

    final class ObserverHostView: UIView {
        var onAttachToWindow: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onAttachToWindow?(window)
        }
    }

    final class Coordinator {
        var onActivity: () -> Void
        private weak var attachedWindow: UIWindow?
        private var recognizer: PassthroughTouchRecognizer?

        init(onActivity: @escaping () -> Void) {
            self.onActivity = onActivity
        }

        func attach(to window: UIWindow?) {
            if attachedWindow === window { return }
            detach()
            guard let window else { return }
            let rec = PassthroughTouchRecognizer(target: nil, action: nil)
            rec.onTouchActivity = { [weak self] in
                Task { @MainActor in
                    // Delay slightly so SwiftUI touch-down / tap handlers on the companion
                    // always stamp `lastCompanionTapDate` before external-touch dismissal runs.
                    try? await Task.sleep(for: .milliseconds(60))
                    self?.onActivity()
                }
            }
            window.addGestureRecognizer(rec)
            attachedWindow = window
            recognizer = rec
        }

        func detach() {
            if let rec = recognizer, let win = attachedWindow {
                win.removeGestureRecognizer(rec)
            }
            recognizer = nil
            attachedWindow = nil
        }
    }
}
#endif

// MARK: - Tab Companion Guide Overlay

struct TabCompanionGuideOverlay: View {
    let currentTab: Int
    let isActive: Bool

    @ObservedObject private var languageManager = AppLanguageManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("fitrpg_hide_companion_guide") private var isCompanionHidden: Bool = false

    @State private var lastInteractionDate: Date = Date()
    @State private var isHintVisible: Bool = false
    @State private var hintIndex: Int = 0
    @State private var tapBounceCount: Int = 0
    @State private var lastCompanionTapDate: Date = .distantPast

    private let afkThresholdSeconds: TimeInterval = 15.0

    private var profile: TabCompanionProfile {
        TabCompanionProfile.profile(for: currentTab)
    }

    private var isRussian: Bool {
        languageManager.selectedOption.languageCode == "ru"
    }

    private var activeHints: [String] {
        isRussian ? profile.hintsRU : profile.hintsEN
    }

    private var currentHintText: String {
        let hints = activeHints
        guard !hints.isEmpty else { return "" }
        return hints[hintIndex % hints.count]
    }

    private var companionName: String {
        isRussian ? profile.nameRU : profile.nameEN
    }

    private var accentColor: Color {
        Color(hex: profile.accentHex)
    }

    var body: some View {
        if isCompanionHidden {
            EmptyView()
        } else {
            ZStack(alignment: .bottomTrailing) {
                #if canImport(UIKit)
                TouchActivityObserverView {
                    handleExternalTouch()
                }
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                #endif

                VStack(alignment: .trailing, spacing: 8) {
                    if isHintVisible {
                        speechBubble
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .scale(scale: 0.86, anchor: .bottomTrailing).combined(with: .opacity),
                                        removal: .scale(scale: 0.92, anchor: .bottomTrailing).combined(with: .opacity)
                                    )
                            )
                    }

                    companionAvatarButton
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            lastCompanionTapDate = Date()
                        }
                )
                .padding(.trailing, 14)
                .padding(.bottom, 94)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .onChange(of: currentTab) { _, _ in
                lastInteractionDate = Date()
                hintIndex = 0
                if isHintVisible {
                    withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                        isHintVisible = false
                    }
                }
            }
            .onChange(of: isActive) { _, active in
                if active {
                    lastInteractionDate = Date()
                } else if isHintVisible {
                    withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                        isHintVisible = false
                    }
                }
            }
            .task(id: currentTab) {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-preview_companion_hint") {
                    try? await Task.sleep(for: .seconds(1.4))
                    if !Task.isCancelled && isActive {
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            isHintVisible = true
                        }
                    }
                    return
                }
                #endif

                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1.0))
                    guard !Task.isCancelled, isActive, !isHintVisible else { continue }
                    if Date().timeIntervalSince(lastInteractionDate) >= afkThresholdSeconds {
                        HapticManager.light()
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            isHintVisible = true
                        }
                    }
                }
            }
        }
    }

    private func handleExternalTouch() {
        // Ignore the touch that directly tapped the companion itself within 0.35s
        if Date().timeIntervalSince(lastCompanionTapDate) < 0.35 {
            return
        }
        lastInteractionDate = Date()
        if isHintVisible {
            withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                isHintVisible = false
            }
        }
    }

    private var speechBubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 7, height: 7)

                Text(companionName)
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(hex: "EFE3D3"))
                    .tracking(1.2)

                Spacer(minLength: 8)

                Button {
                    lastCompanionTapDate = Date()
                    lastInteractionDate = Date()
                    HapticManager.light()
                    withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                        isHintVisible = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hex: "EFE3D3").opacity(0.65))
                        .frame(width: 24, height: 24)
                        .background(Color(hex: "121317").opacity(0.9))
                        .clipShape(Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Button {
                lastCompanionTapDate = Date()
                lastInteractionDate = Date()
                HapticManager.light()
                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                    hintIndex = (hintIndex + 1) % max(1, activeHints.count)
                }
            } label: {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accentColor)
                        .padding(.top, 2)

                    Text(currentHintText)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.94))
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(1.5)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: 238, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color(hex: "17181D").opacity(0.95))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(Color(hex: "EFE3D3").opacity(0.24), lineWidth: 1.0)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 10, x: 0, y: 6)
    }

    private var companionAvatarButton: some View {
        Button {
            lastCompanionTapDate = Date()
            lastInteractionDate = Date()
            HapticManager.light()
            tapBounceCount += 1
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                if isHintVisible {
                    hintIndex = (hintIndex + 1) % max(1, activeHints.count)
                } else {
                    isHintVisible = true
                }
            }
        } label: {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !isActive)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let motion = computeMotion(time: t)

                ZStack {
                    // Subtle warm-oat / biome aura ring when hinting
                    Circle()
                        .fill(accentColor.opacity(isHintVisible ? 0.18 + 0.08 * sin(t * 4.2) : 0.09))
                        .frame(width: 54, height: 54)
                        .blur(radius: 6)

                    // Ground shadow compressing in sync with vertical bounce
                    Ellipse()
                        .fill(Color.black.opacity(0.48))
                        .frame(width: 30 * motion.shadowScale, height: 8 * motion.shadowScale)
                        .offset(y: 23)
                        .blur(radius: 1.5)

                    // Tiny ambient companion particles (ember / leaf / rune / droplet)
                    if !reduceMotion {
                        Canvas { ctx, canvasSize in
                            let cx = canvasSize.width * 0.5
                            let cy = canvasSize.height * 0.5
                            for i in 0..<2 {
                                let p = (t * 0.42 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
                                let px = cx + CGFloat(sin(t * 2.1 + Double(i) * 3.0) * 16.0)
                                let py = cy + 12 - CGFloat(p * 34.0)
                                let a = sin(p * .pi) * (isHintVisible ? 0.78 : 0.45)
                                let sz: CGFloat = i == 0 ? 3.0 : 2.2
                                ctx.fill(
                                    Path(ellipseIn: CGRect(x: px - sz * 0.5, y: py - sz * 0.5, width: sz, height: sz)),
                                    with: .color(accentColor.opacity(a))
                                )
                            }
                        }
                        .frame(width: 62, height: 62)
                        .allowsHitTesting(false)
                    }

                    // Crisp 16x16 nearest-neighbor pixel sprite (multi-frame eye-roll & staff-point)
                    let currentFrame = reduceMotion ? profile.assetName : profile.activeFrameAsset(at: t, isHinting: isHintVisible)
                    let isPointingForward = currentFrame.hasSuffix("_f2") && profile.motionStyle == .sageBreath
                    Image(currentFrame)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                        .scaleEffect(x: motion.scaleX, y: motion.scaleY, anchor: .bottom)
                        .rotationEffect(.degrees(isPointingForward ? -5.0 : motion.tiltDeg))
                        .offset(x: isPointingForward ? -3.0 : 0.0, y: motion.offsetY)
                        .shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 2)
                }
                .frame(width: 60, height: 60)
                .background(
                    Circle()
                        .fill(Color(hex: "17181D").opacity(0.76))
                        .overlay(
                            Circle()
                                .stroke(
                                    isHintVisible ? accentColor.opacity(0.72) : Color(hex: "EFE3D3").opacity(0.24),
                                    lineWidth: isHintVisible ? 1.5 : 1.0
                                )
                        )
                        .frame(width: 56, height: 56)
                )
                .contentShape(Circle())
            }
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel(companionName)
        .accessibilityHint(currentHintText)
    }

    private struct CompanionMotion {
        let offsetY: CGFloat
        let scaleX: CGFloat
        let scaleY: CGFloat
        let tiltDeg: Double
        let shadowScale: CGFloat
    }

    private func computeMotion(time t: TimeInterval) -> CompanionMotion {
        if reduceMotion {
            return CompanionMotion(offsetY: 0, scaleX: 1, scaleY: 1, tiltDeg: 0, shadowScale: 1)
        }
        let excitement: Double = isHintVisible ? 1.45 : 1.0
        switch profile.motionStyle {
        case .wizardFloat:
            let bob = sin(t * 2.3 * excitement) * 3.6
            let tilt = sin(t * 1.45) * 2.6 * excitement
            let shadow = 1.0 - max(0, -bob) * 0.03
            return CompanionMotion(
                offsetY: CGFloat(bob) - 1.5,
                scaleX: CGFloat(1.0 + sin(t * 2.3) * 0.02),
                scaleY: CGFloat(1.0 - sin(t * 2.3) * 0.02),
                tiltDeg: tilt,
                shadowScale: CGFloat(shadow)
            )
        case .sageBreath:
            let breath = sin(t * 2.5 * excitement)
            let hop = isHintVisible ? -abs(sin(t * 3.4)) * 3.5 : 0.0
            return CompanionMotion(
                offsetY: CGFloat(hop),
                scaleX: CGFloat(1.0 - breath * 0.03),
                scaleY: CGFloat(1.0 + breath * 0.035),
                tiltDeg: sin(t * 1.6) * 2.2 * excitement,
                shadowScale: CGFloat(1.0 + breath * 0.04)
            )
        case .flameFlicker:
            let wave1 = sin(t * 4.2 * excitement)
            let wave2 = cos(t * 6.1)
            let bob = (wave1 * 0.7 + wave2 * 0.3) * 3.8 - 1.5
            return CompanionMotion(
                offsetY: CGFloat(bob),
                scaleX: CGFloat(1.0 + wave1 * 0.05),
                scaleY: CGFloat(1.0 - wave1 * 0.055 + wave2 * 0.025),
                tiltDeg: wave2 * 3.0 * excitement,
                shadowScale: CGFloat(0.95 - wave1 * 0.06)
            )
        case .slimeBounce:
            // Elastic arcade jelly hop with landing squash & mid-air stretch
            let phase = (t * 0.62 * excitement).truncatingRemainder(dividingBy: 1.0)
            let hopArc = sin(phase * .pi)
            let lift = pow(hopArc, 0.75) * (isHintVisible ? 7.5 : 5.2)
            let squash = phase < 0.14 || phase > 0.86 ? 1.0 : 0.0
            let sx = 1.0 + squash * 0.09 - hopArc * 0.06
            let sy = 1.0 - squash * 0.11 + hopArc * 0.07
            return CompanionMotion(
                offsetY: CGFloat(-lift),
                scaleX: CGFloat(sx),
                scaleY: CGFloat(sy),
                tiltDeg: sin(t * 1.8) * 2.0,
                shadowScale: CGFloat(max(0.68, 1.0 - lift * 0.04))
            )
        }
    }
}

// MARK: - Sub-screen Animated Multi-Frame Pixel Companions (Shop, Skill Tree, Story Map, Profile)

enum SubscreenCompanionKind: String, CaseIterable, Sendable {
    case shopHero
    case constellationWisp
    case campaignWen
    case profileSlimePotion

    var frameAssets: [String] {
        switch self {
        case .shopHero:
            return ["sprite_hero_f0", "sprite_hero_f1", "sprite_hero_f2", "sprite_hero_f3"]
        case .constellationWisp:
            return ["sprite_wisp_f0", "sprite_wisp_f1", "sprite_wisp_f2", "sprite_wisp_f3"]
        case .campaignWen:
            return ["sprite_wen_f0", "sprite_wen_f1", "sprite_wen_f2"]
        case .profileSlimePotion:
            return ["sprite_slime_potion_f0", "sprite_slime_potion_f1"]
        }
    }

    var fps: Double {
        switch self {
        case .shopHero: return 4.5
        case .constellationWisp: return 5.5
        case .campaignWen: return 4.0
        case .profileSlimePotion: return 2.8
        }
    }

    var accentHex: String {
        switch self {
        case .shopHero: return "FBBF24"
        case .constellationWisp: return "22D3EE"
        case .campaignWen: return "10B981"
        case .profileSlimePotion: return "34D399"
        }
    }

    var nameEN: String {
        switch self {
        case .shopHero: return "ARMORY MERCHANT"
        case .constellationWisp: return "STAR WISP"
        case .campaignWen: return "ISLAND SCOUT"
        case .profileSlimePotion: return "ELIXIR FLASK"
        }
    }

    var nameRU: String {
        switch self {
        case .shopHero: return "ТОРГОВЕЦ ЛАВКИ"
        case .constellationWisp: return "ЗВЁЗДНЫЙ ДУХ"
        case .campaignWen: return "СЛЕДОПЫТ ОСТРОВОВ"
        case .profileSlimePotion: return "АЛХИМИК-ЭЛИКСИР"
        }
    }

    var hintsEN: [String] {
        switch self {
        case .shopHero:
            return [
                "Switch tabs above for Weapons, Armor, Rings & Amulets!",
                "Toggle MY CLASS at the top to see gear built for your hero."
            ]
        case .constellationWisp:
            return [
                "Tap any glowing star node to unlock permanent passive perks!",
                "Spend spare SP on Direct Stat Training below the constellation."
            ]
        case .campaignWen:
            return [
                "Tap the glowing unlocked island to battle the next stage boss!",
                "Climb higher up the map — every island boosts your rewards!"
            ]
        case .profileSlimePotion:
            return [
                "Open Armory, Inventory, or Constellations to power up your hero!",
                "Tap your avatar above to customize your hero portrait."
            ]
        }
    }

    var hintsRU: [String] {
        switch self {
        case .shopHero:
            return [
                "Переключай вкладки сверху: Оружие, Броня, Кольца и Амулеты!",
                "Включи «Мой класс» сверху, чтобы видеть вещи своего класса."
            ]
        case .constellationWisp:
            return [
                "Нажми на светящуюся звезду, чтобы открыть пассивный перк!",
                "Свободные очки SP можно вложить в характеристики ниже."
            ]
        case .campaignWen:
            return [
                "Жми на открытый остров, чтобы сразиться со следующим боссом!",
                "Поднимайся выше по карте — награды растут с каждым уровнем!"
            ]
        case .profileSlimePotion:
            return [
                "Загляни в Лавку, Инвентарь или Созвездия для усиления героя!",
                "Нажми на аватар сверху, чтобы сменить портрет персонажа."
            ]
        }
    }
}

struct SubscreenPixelCompanionView: View {
    let kind: SubscreenCompanionKind
    var bottomPadding: CGFloat = 24

    @ObservedObject private var languageManager = AppLanguageManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("fitrpg_hide_companion_guide") private var isCompanionHidden: Bool = false

    @State private var isHintVisible: Bool = false
    @State private var hintIndex: Int = 0
    @State private var lastInteractionDate: Date = Date()
    @State private var lastCompanionTapDate: Date = .distantPast

    private var isRussian: Bool {
        languageManager.selectedOption.languageCode == "ru"
    }

    private var activeHints: [String] {
        isRussian ? kind.hintsRU : kind.hintsEN
    }

    private var currentHint: String {
        let h = activeHints
        return h.isEmpty ? "" : h[hintIndex % h.count]
    }

    private var accentColor: Color {
        Color(hex: kind.accentHex)
    }

    var body: some View {
        if isCompanionHidden {
            EmptyView()
        } else {
            ZStack(alignment: .bottomTrailing) {
                #if canImport(UIKit)
                TouchActivityObserverView {
                    handleExternalTouch()
                }
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
                #endif

                VStack(alignment: .trailing, spacing: 8) {
                    if isHintVisible {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(accentColor)
                                    .frame(width: 7, height: 7)
                                Text(isRussian ? kind.nameRU : kind.nameEN)
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(Color(hex: "EFE3D3"))
                                    .tracking(1.1)
                                Spacer(minLength: 8)
                                Button {
                                    lastCompanionTapDate = Date()
                                    lastInteractionDate = Date()
                                    HapticManager.light()
                                    withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                                        isHintVisible = false
                                    }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color(hex: "EFE3D3").opacity(0.65))
                                        .frame(width: 24, height: 24)
                                        .background(Color(hex: "121317").opacity(0.9))
                                        .clipShape(Circle())
                                        .frame(width: 44, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                lastCompanionTapDate = Date()
                                lastInteractionDate = Date()
                                HapticManager.light()
                                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                    hintIndex = (hintIndex + 1) % max(1, activeHints.count)
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 7) {
                                    Image(systemName: "hand.tap.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(accentColor)
                                        .padding(.top, 2)
                                    Text(currentHint)
                                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Color.white.opacity(0.94))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: 236, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(Color(hex: "17181D").opacity(0.95))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(Color(hex: "EFE3D3").opacity(0.24), lineWidth: 1.0)
                        )
                        .shadow(color: Color.black.opacity(0.45), radius: 10, x: 0, y: 6)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.88, anchor: .bottomTrailing).combined(with: .opacity))
                    }

                    Button {
                        lastCompanionTapDate = Date()
                        lastInteractionDate = Date()
                        HapticManager.light()
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            if isHintVisible {
                                hintIndex = (hintIndex + 1) % max(1, activeHints.count)
                            } else {
                                isHintVisible = true
                            }
                        }
                    } label: {
                        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || scenePhase != .active)) { timeline in
                            let t = timeline.date.timeIntervalSinceReferenceDate
                            let frames = kind.frameAssets
                            let idx = reduceMotion ? 0 : (Int(t * kind.fps) % max(1, frames.count))
                            let bob = reduceMotion ? 0.0 : sin(t * 2.6) * 2.8

                            ZStack {
                                Circle()
                                    .fill(accentColor.opacity(isHintVisible ? 0.22 : 0.11))
                                    .frame(width: 52, height: 52)
                                    .blur(radius: 6)

                                Ellipse()
                                    .fill(Color.black.opacity(0.45))
                                    .frame(width: 28, height: 7)
                                    .offset(y: 22)
                                    .blur(radius: 1.5)

                                Image(frames[idx])
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 46, height: 46)
                                    .offset(y: CGFloat(bob))
                                    .shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 2)
                            }
                            .frame(width: 58, height: 58)
                            .background(
                                Circle()
                                    .fill(Color(hex: "17181D").opacity(0.80))
                                    .overlay(
                                        Circle()
                                            .stroke(
                                                isHintVisible ? accentColor.opacity(0.75) : Color(hex: "EFE3D3").opacity(0.26),
                                                lineWidth: isHintVisible ? 1.5 : 1.0
                                            )
                                    )
                                    .frame(width: 54, height: 54)
                            )
                            .contentShape(Circle())
                        }
                    }
                    .buttonStyle(TactileButtonStyle())
                    .accessibilityLabel(isRussian ? kind.nameRU : kind.nameEN)
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            lastCompanionTapDate = Date()
                        }
                )
                .padding(.trailing, 14)
                .padding(.bottom, bottomPadding)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    lastInteractionDate = Date()
                }
            }
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-preview_companion_hint") {
                    try? await Task.sleep(for: .seconds(1.2))
                    if !Task.isCancelled {
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            isHintVisible = true
                        }
                    }
                    return
                }
                #endif
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1.0))
                    guard !Task.isCancelled, scenePhase == .active, !isHintVisible else { continue }
                    if Date().timeIntervalSince(lastInteractionDate) >= 15.0 {
                        HapticManager.light()
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            isHintVisible = true
                        }
                    }
                }
            }
        }
    }

    private func handleExternalTouch() {
        if Date().timeIntervalSince(lastCompanionTapDate) < 0.35 {
            return
        }
        lastInteractionDate = Date()
        if isHintVisible {
            withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                isHintVisible = false
            }
        }
    }
}
