import SwiftUI

// MARK: - Rarity Pixel Chest Stages & Cat Presenter Poses

enum BossChestStage: String, Sendable {
    case closed
    case cracked
    case open
}

struct BossLootChestSpec: Sendable {
    let rarity: ItemRarity
    let bossName: String
    let xpEarned: Int
    let goldEarned: Int
    let droppedItem: EquipmentItem?
    let catPoseIndex: Int

    /// Maps loot rarity to a crisp pixel chest asset (`chest_pixel_<rarity>_<stage>`).
    static func chestAssetName(rarity: ItemRarity, stage: BossChestStage) -> String {
        "chest_pixel_\(rarity.assetKey)_\(stage.rawValue)"
    }

    /// Maps rarity/seed to one of the 4 hand-inked Awakened Cat presenter poses (`cat_loot_presenter_1..4`).
    static func catPresenterAsset(rarity: ItemRarity, poseSeed: Int = 0) -> String {
        if poseSeed > 0 {
            let idx = ((poseSeed - 1) % 4) + 1
            return "cat_loot_presenter_\(idx)"
        }
        switch rarity {
        case .common:    return "cat_loot_presenter_1"
        case .rare:      return "cat_loot_presenter_2"
        case .epic:      return "cat_loot_presenter_3"
        case .legendary, .mythical: return "cat_loot_presenter_4"
        }
    }

    static func accentColor(for rarity: ItemRarity) -> Color {
        switch rarity {
        case .common:    return Color(hex: "CBD5E1")
        case .rare:      return Color(hex: "60A5FA")
        case .epic:      return Color(hex: "A78BFA")
        case .legendary: return Color(hex: "FBBF24")
        case .mythical:  return Color(hex: "EF4444")
        }
    }
}

// MARK: - Restrained Painterly Chest Glow (No Spinning Dashed Circles / Zero AI-Slop)

struct RestrainedChestAuraView: View {
    let rarity: ItemRarity
    let stage: BossChestStage

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color {
        BossLootChestSpec.accentColor(for: rarity)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let breath = reduceMotion ? 0.5 : (0.5 + 0.5 * sin(t * 2.1))
            let intensity: Double = {
                switch stage {
                case .closed:  return 0.16 + breath * 0.06
                case .cracked: return 0.28 + breath * 0.08
                case .open:    return 0.40 + breath * 0.08
                }
            }()

            ZStack {
                // Warm grounded floor light pool underneath the chest
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                tint.opacity(intensity * 0.95),
                                Color(hex: "EFE3D3").opacity(intensity * 0.32),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 6,
                            endRadius: 96
                        )
                    )
                    .frame(width: 196, height: 64)
                    .offset(y: 48)
                    .blur(radius: 10)

                // Soft atmospheric backdrop glow (restrained, warm, never harsh neon)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(hex: "EFE3D3").opacity(intensity * 0.55),
                                tint.opacity(intensity * 0.48),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 8,
                            endRadius: 94
                        )
                    )
                    .frame(width: 188, height: 188)
                    .blur(radius: 16)

                // Soft vertical treasure beam rising out of the cracked/opened lid
                if stage != .closed {
                    LinearGradient(
                        colors: [
                            Color(hex: "FEF3C7").opacity(stage == .open ? 0.34 : 0.18),
                            tint.opacity(stage == .open ? 0.20 : 0.08),
                            Color.clear
                        ],
                        startPoint: .bottom,
                        endPoint: .top
                    )
                    .frame(width: stage == .open ? 104 : 68, height: stage == .open ? 150 : 74)
                    .mask(
                        LinearGradient(
                            colors: [.clear, .white, .white, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .offset(y: stage == .open ? -56 : -26)
                    .blur(radius: 10)
                    .transition(.opacity)
                }

                // Subtle rising warm dust motes (calm, 6 particles max)
                if !reduceMotion {
                    Canvas { ctx, size in
                        let cx = size.width * 0.5
                        let cy = size.height * 0.55
                        let count = stage == .open ? 7 : 4
                        for i in 0..<count {
                            let speed = stage == .open ? 0.36 : 0.22
                            let p = (t * speed + Double(i) * (1.0 / Double(count))).truncatingRemainder(dividingBy: 1.0)
                            let spread: Double = stage == .open ? 56.0 : 38.0
                            let x = cx + CGFloat(sin(t * 1.4 + Double(i) * 2.3) * spread)
                            let y = cy + 20 - CGFloat(p * (stage == .open ? 120.0 : 78.0))
                            let a = sin(p * .pi) * (stage == .open ? 0.65 : 0.36)
                            let s: CGFloat = (i % 2 == 0) ? 2.6 : 1.8
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: x - s * 0.5, y: y - s * 0.5, width: s, height: s)),
                                with: .color((i % 2 == 0 ? Color(hex: "EFE3D3") : tint).opacity(a))
                            )
                        }
                    }
                    .frame(width: 210, height: 200)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Crisp RPG Pixel Chest Sprite View

struct RarityPixelChestView: View {
    let rarity: ItemRarity
    let stage: BossChestStage
    var size: CGFloat = 138
    var shakeAngle: Double = 0
    var scaleX: CGFloat = 1.0
    var scaleY: CGFloat = 1.0

    var body: some View {
        let auraScale = max(0.55, min(1.15, size / 144.0))

        Image(BossLootChestSpec.chestAssetName(rarity: rarity, stage: stage))
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .bottom)
            .rotationEffect(.degrees(shakeAngle))
            .shadow(color: Color.black.opacity(0.65), radius: 10, x: 0, y: 8)
            .background(
                RestrainedChestAuraView(rarity: rarity, stage: stage)
                    .scaleEffect(auraScale)
            )
    }
}

// MARK: - Full Boss Victory Chest & Awakened Cat Prize Reveal Popup

struct BossLootChestOverlay: View {
    let bossName: String
    let xpEarned: Int
    let goldEarned: Int
    let droppedItem: EquipmentItem?
    var initialOpened: Bool = false
    var forcedPoseSeed: Int = 0
    let onEquip: ((EquipmentItem) -> Void)?
    let onDismiss: () -> Void

    @ObservedObject private var languageManager = AppLanguageManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tapsCount: Int = 0
    @State private var stage: BossChestStage = .closed
    @State private var shakeAngle: Double = 0
    @State private var chestScaleX: CGFloat = 1.0
    @State private var chestScaleY: CGFloat = 1.0
    @State private var dropInOffset: CGFloat = -70
    @State private var dropInOpacity: Double = 0
    @State private var itemPopped: Bool = false
    @State private var catVisible: Bool = false
    @State private var didEquip: Bool = false

    private var chestRarity: ItemRarity {
        droppedItem?.rarity ?? .legendary
    }

    private var accent: Color {
        BossLootChestSpec.accentColor(for: chestRarity)
    }

    private var isRussian: Bool {
        languageManager.selectedOption.languageCode == "ru"
    }

    private var catAssetName: String {
        BossLootChestSpec.catPresenterAsset(rarity: chestRarity, poseSeed: forcedPoseSeed)
    }

    private var catLine: String {
        if isRussian {
            switch chestRarity {
            case .common:    return "Неплохая добыча — пригодится в походе!"
            case .rare:      return "Редкая находка! Взгляни на характеристики."
            case .epic:      return "Эпический артефакт! Сила героя растёт."
            case .legendary: return "Легендарный трофей! Босс повержен не зря!"
            case .mythical:  return "МИФИЧЕСКАЯ РЕЛИКВИЯ! Такого боятся титаны!"
            }
        } else {
            switch chestRarity {
            case .common:    return "Solid spoils — every piece sharpens your edge."
            case .rare:      return "A rare find! Take a close look at those stats."
            case .epic:      return "An epic relic unveiled! Your hero grows stronger."
            case .legendary: return "Legendary treasure! Well earned, champion!"
            case .mythical:  return "MYTHICAL RELIC! Even titans fear this power!"
            }
        }
    }

    var body: some View {
        ZStack {
            // Deep OLED charcoal backdrop (Apple HUD Luxury Athletic)
            Color(hex: "0E0F12").opacity(0.93)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                // Header rarity pill & boss subtitle
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(accent)
                            .frame(width: 7, height: 7)
                        Text(isRussian ? "\(chestRarity.rawValue.uppercased()) СУНДУК БОССА" : "\(chestRarity.rawValue.uppercased()) BOSS CHEST")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(accent)
                            .tracking(1.6)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color(hex: "17181D"))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(accent.opacity(0.38), lineWidth: 1))

                    Text(bossName.uppercased())
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: "EFE3D3").opacity(0.68))
                        .tracking(1.2)
                }
                .padding(.top, 12)

                if stage != .open {
                    // PHASE 1 & 2: Interactive Pixel Chest Drop & Tap-to-Open
                    Spacer(minLength: 10)

                    Button(action: handleChestTap) {
                        RarityPixelChestView(
                            rarity: chestRarity,
                            stage: stage,
                            size: 152,
                            shakeAngle: shakeAngle,
                            scaleX: chestScaleX,
                            scaleY: chestScaleY
                        )
                        .offset(y: dropInOffset)
                        .opacity(dropInOpacity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isRussian ? "Открыть сундук босса" : "Open boss chest")

                    VStack(spacing: 6) {
                        let remaining = max(1, 2 - tapsCount)
                        Text(isRussian
                             ? (remaining == 2 ? "НАЖМИ НА СУНДУК" : "ЕЩЁ ОДИН ТАП!")
                             : (remaining == 2 ? "TAP CHEST TO UNLOCK" : "ONE MORE TAP!"))
                            .font(.system(size: 14, weight: .black, design: .rounded))
                            .foregroundStyle(Color(hex: "EFE3D3"))
                            .tracking(1.0)

                        HStack(spacing: 6) {
                            ForEach(0..<2, id: \.self) { idx in
                                Capsule()
                                    .fill(idx < tapsCount ? accent : Color(hex: "EFE3D3").opacity(0.22))
                                    .frame(width: 24, height: 5)
                            }
                        }
                    }

                    Spacer(minLength: 20)
                } else {
                    // PHASE 3: Awakened Cat Presenter (left) + Opened Chest & Rising Pixel Prize (right)
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        let catBob = reduceMotion ? 0.0 : sin(t * 2.2) * 3.0
                        let itemFloat = reduceMotion ? 0.0 : sin(t * 2.6 + 1.0) * 3.5

                        HStack(alignment: .bottom, spacing: 18) {
                            // Awakened Grey Cat presenting the drop in rarity-matched pose
                            Image(catAssetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 162, height: 192)
                                .shadow(color: Color.black.opacity(0.65), radius: 12, x: 0, y: 8)
                                .offset(x: catVisible ? 0 : -28, y: CGFloat(catBob))
                                .opacity(catVisible ? 1 : 0)

                            // Right column: Prize springing directly up out of the opened pixel chest
                            VStack(spacing: 6) {
                                // Floating Prize Pedestal bursting up from chest
                                ZStack {
                                    Circle()
                                        .fill(
                                            RadialGradient(
                                                colors: [accent.opacity(0.28), Color.clear],
                                                center: .center,
                                                startRadius: 6,
                                                endRadius: 52
                                            )
                                        )
                                        .frame(width: 102, height: 102)

                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(Color(hex: "121317"))
                                        .frame(width: 82, height: 82)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .stroke(accent.opacity(0.72), lineWidth: 1.6)
                                        )
                                        .shadow(color: accent.opacity(0.24), radius: 10, x: 0, y: 5)

                                    if let item = droppedItem {
                                        ItemIconView(item: item, fallbackIcon: item.getIconName())
                                            .frame(width: 66, height: 66)
                                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    } else {
                                        Image("pixel_item_gold_potion")
                                            .interpolation(.none)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 56, height: 56)
                                    }
                                }
                                .frame(width: 86, height: 86)
                                .scaleEffect(itemPopped ? 1.0 : 0.25)
                                .offset(y: itemPopped ? CGFloat(itemFloat) : 68)
                                .opacity(itemPopped ? 1.0 : 0.0)

                                // Opened pixel chest clearly visible right below the popped prize
                                RarityPixelChestView(
                                    rarity: chestRarity,
                                    stage: .open,
                                    size: 76
                                )

                                Text(droppedItem?.rarity.rawValue.uppercased() ?? "BOUNTY")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(accent)
                                    .tracking(1.4)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3)
                                    .background(accent.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                            .frame(width: 124)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 204)

                    // Cat Presenter Quote + Matte Charcoal Reward Details Card
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            Image(systemName: "quote.opening")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color(hex: "10B981"))
                            Text(catLine)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(hex: "EFE3D3"))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color(hex: "121317"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(hex: "EFE3D3").opacity(0.16), lineWidth: 1)
                        )

                        if let item = droppedItem {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.name)
                                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)
                                    HStack(spacing: 10) {
                                        if item.combatPowerBonus > 0 {
                                            Text("+\(item.combatPowerBonus) PWR")
                                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                                .foregroundStyle(Color(hex: "10B981"))
                                        }
                                        if item.defense > 0 {
                                            Text("+\(item.defense) DEF")
                                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                                .foregroundStyle(Color(hex: "60A5FA"))
                                        }
                                        Text(item.slot.rawValue.uppercased())
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(Color(hex: "EFE3D3").opacity(0.55))
                                    }
                                }
                                Spacer()
                                if onEquip != nil {
                                    Button {
                                        guard !didEquip else { return }
                                        didEquip = true
                                        HapticManager.success()
                                        onEquip?(item)
                                    } label: {
                                        Text(didEquip ? (isRussian ? "НАДЕТО" : "EQUIPPED") : (isRussian ? "НАДЕТЬ" : "EQUIP"))
                                            .font(.system(size: 12, weight: .black, design: .rounded))
                                            .foregroundStyle(didEquip ? Color(hex: "10B981") : Color(hex: "0E0F12"))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(didEquip ? Color(hex: "10B981").opacity(0.18) : Color(hex: "EFE3D3"))
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // XP & Gold numeric HUD strip
                        HStack(spacing: 12) {
                            HStack(spacing: 6) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hex: "10B981"))
                                Text("+\(xpEarned) XP")
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color(hex: "121317"))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                            HStack(spacing: 6) {
                                Image(systemName: Theme.goldCoinIcon)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Color(hex: "FBBF24"))
                                Text("+\(goldEarned) G")
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color(hex: "121317"))
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }

                        // Primary CTA (PastelTheme Oat `#EFE3D3` with `#0E0F12` dark text)
                        Button(action: {
                            HapticManager.light()
                            onDismiss()
                        }) {
                            Text(isRussian ? "ЗАБРАТЬ НАГРАДУ" : "COLLECT REWARDS")
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: "0E0F12"))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color(hex: "EFE3D3"))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(Color(hex: "17181D"))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color(hex: "EFE3D3").opacity(0.20), lineWidth: 1.0)
                    )
                    .padding(.horizontal, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .readableContainer()
        }
        .onAppear {
            if initialOpened {
                tapsCount = 2
                stage = .open
                dropInOffset = 0
                dropInOpacity = 1
                itemPopped = true
                catVisible = true
            } else {
                withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.72)) {
                    dropInOffset = 0
                    dropInOpacity = 1
                }
            }
        }
    }

    private func handleChestTap() {
        guard stage != .open else { return }
        tapsCount += 1

        if tapsCount == 1 {
            HapticManager.medium()
            stage = .cracked
            runAnticipationShake()
        } else {
            HapticManager.heavy()
            HapticManager.success()
            withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.68)) {
                stage = .open
                chestScaleX = 1.0
                chestScaleY = 1.0
                shakeAngle = 0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.64)) {
                    itemPopped = true
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.78)) {
                    catVisible = true
                }
            }
        }
    }

    private func runAnticipationShake() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 0.07)) {
            chestScaleX = 1.12; chestScaleY = 0.88; shakeAngle = -7
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
            withAnimation(.easeInOut(duration: 0.07)) {
                chestScaleX = 0.94; chestScaleY = 1.08; shakeAngle = 7
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.easeInOut(duration: 0.07)) {
                chestScaleX = 1.06; chestScaleY = 0.95; shakeAngle = -4
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.21) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                chestScaleX = 1.0; chestScaleY = 1.0; shakeAngle = 0
            }
        }
    }
}
