import SwiftUI

// MARK: - Rarity Pixel Chest Stages, Spark Palettes & 20 RPG Backdrops

enum BossChestStage: String, Sendable {
    case closed
    case cracked
    case open
}

enum ChestSparkTier: Int, Sendable {
    case tapCrack = 1
    case finalOpen = 2

    var particleCount: Int {
        switch self {
        case .tapCrack:  return 18
        case .finalOpen: return 34
        }
    }

    var lifetime: TimeInterval {
        switch self {
        case .tapCrack:  return 0.56
        case .finalOpen: return 0.88
        }
    }

    var speedScale: Double {
        switch self {
        case .tapCrack:  return 1.0
        case .finalOpen: return 1.38
        }
    }
}

struct ChestTapSparkPalette: Equatable, Sendable {
    let primaryHex: String
    let coreHex: String
    let emberHex: String

    var primary: Color { Color(hex: primaryHex) }
    var core: Color { Color(hex: coreHex) }
    var ember: Color { Color(hex: emberHex) }

    static func palette(for rarity: ItemRarity) -> ChestTapSparkPalette {
        switch rarity {
        case .common:
            return ChestTapSparkPalette(primaryHex: "CBD5E1", coreHex: "F8FAFC", emberHex: "94A3B8")
        case .rare:
            return ChestTapSparkPalette(primaryHex: "60A5FA", coreHex: "DBEAFE", emberHex: "3B82F6")
        case .epic:
            return ChestTapSparkPalette(primaryHex: "A78BFA", coreHex: "EDE9FE", emberHex: "7C3AED")
        case .legendary:
            return ChestTapSparkPalette(primaryHex: "FBBF24", coreHex: "FFF0B5", emberHex: "D97706")
        case .mythical:
            return ChestTapSparkPalette(primaryHex: "EF4444", coreHex: "FCD34D", emberHex: "B91C1C")
        }
    }
}

struct BossLootBackdrop: Identifiable, Equatable, Sendable {
    let id: Int
    let assetName: String
    let titleEN: String
    let titleRU: String
    let preferredRarities: [ItemRarity]
}

enum BossLootBackdropCatalog {
    static let all: [BossLootBackdrop] = [
        BossLootBackdrop(id: 1,  assetName: "bg_loot_01", titleEN: "Royal Vault",         titleRU: "Королевская сокровищница", preferredRarities: [.legendary, .epic]),
        BossLootBackdrop(id: 2,  assetName: "bg_loot_02", titleEN: "Emerald Deepwoods",   titleRU: "Изумрудная чаща",          preferredRarities: [.common, .rare]),
        BossLootBackdrop(id: 3,  assetName: "bg_loot_03", titleEN: "Guild Tavern Hearth", titleRU: "Очаг таверны гильдии",     preferredRarities: [.common, .rare]),
        BossLootBackdrop(id: 4,  assetName: "bg_loot_04", titleEN: "Twilight Colosseum",  titleRU: "Сумеречный Колизей",       preferredRarities: [.legendary, .mythical]),
        BossLootBackdrop(id: 5,  assetName: "bg_loot_05", titleEN: "Arcane Crystal Cave", titleRU: "Пещера кристаллов",        preferredRarities: [.epic, .rare]),
        BossLootBackdrop(id: 6,  assetName: "bg_loot_06", titleEN: "Aurora Peaks",        titleRU: "Пики Сияния",              preferredRarities: [.rare, .epic]),
        BossLootBackdrop(id: 7,  assetName: "bg_loot_07", titleEN: "Dragon Obsidian Lair",titleRU: "Логово дракона",           preferredRarities: [.mythical, .legendary]),
        BossLootBackdrop(id: 8,  assetName: "bg_loot_08", titleEN: "Mossy Rune Ruins",    titleRU: "Мшистые руины",            preferredRarities: [.common, .rare]),
        BossLootBackdrop(id: 9,  assetName: "bg_loot_09", titleEN: "Nordic Rune Altar",   titleRU: "Северный алтарь",          preferredRarities: [.rare, .legendary]),
        BossLootBackdrop(id: 10, assetName: "bg_loot_10", titleEN: "Autumn Ember Pass",   titleRU: "Осенний перевал",          preferredRarities: [.legendary, .common]),
        BossLootBackdrop(id: 11, assetName: "bg_loot_11", titleEN: "Blood-Moon Crypt",    titleRU: "Склеп Кровавой луны",      preferredRarities: [.mythical, .epic]),
        BossLootBackdrop(id: 12, assetName: "bg_loot_12", titleEN: "Sapphire Grotto",     titleRU: "Сапфировый грот",          preferredRarities: [.rare, .epic]),
        BossLootBackdrop(id: 13, assetName: "bg_loot_13", titleEN: "Catacomb Reliquary",  titleRU: "Реликварий катакомб",      preferredRarities: [.epic, .common]),
        BossLootBackdrop(id: 14, assetName: "bg_loot_14", titleEN: "Solar Cloud Citadel", titleRU: "Солнечная цитадель",       preferredRarities: [.legendary, .mythical]),
        BossLootBackdrop(id: 15, assetName: "bg_loot_15", titleEN: "Frozen Moon Falls",   titleRU: "Ледяной водопад",          preferredRarities: [.rare, .common]),
        BossLootBackdrop(id: 16, assetName: "bg_loot_16", titleEN: "Amethyst Vault",      titleRU: "Аметистовый свод",         preferredRarities: [.epic, .mythical]),
        BossLootBackdrop(id: 17, assetName: "bg_loot_17", titleEN: "Fairy Glade Falls",   titleRU: "Водопад поляны фей",       preferredRarities: [.common, .rare]),
        BossLootBackdrop(id: 18, assetName: "bg_loot_18", titleEN: "Crimson Torii Shrine",titleRU: "Храм багровых торий",      preferredRarities: [.mythical, .epic]),
        BossLootBackdrop(id: 19, assetName: "bg_loot_19", titleEN: "Sky-Island Terrace",  titleRU: "Терраса небесного замка",  preferredRarities: [.legendary, .epic]),
        BossLootBackdrop(id: 20, assetName: "bg_loot_20", titleEN: "Royal Throne Alcove", titleRU: "Королевский тронный зал",  preferredRarities: [.legendary, .mythical]),
    ]

    /// Picks a curated RPG background aligned with the loot rarity and boss seed (or cycles cleanly across all 20).
    static func backdropIndex(for bossName: String, rarity: ItemRarity, seedOffset: Int = 0) -> Int {
        let matchingIndices = all.indices.filter { all[$0].preferredRarities.contains(rarity) }
        let pool = matchingIndices.isEmpty ? Array(all.indices) : matchingIndices
        let nameHash = bossName.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let idx = abs(nameHash &+ seedOffset) % pool.count
        return pool[idx]
    }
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
        case .common:               return "cat_loot_presenter_1"
        case .rare:                 return "cat_loot_presenter_2"
        case .epic:                 return "cat_loot_presenter_3"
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

    /// Adaptive biome craft dialect: Common/Rare blend weathered tavern timber + brass; Epic/Legendary/Mythical use royal obsidian + hammered gold.
    static func cardBiome(for rarity: ItemRarity) -> RPGBiome {
        switch rarity {
        case .common, .rare:
            return .tavernMoss
        case .epic, .legendary, .mythical:
            return .royalKingdom
        }
    }
}

// MARK: - 60fps GPU Rarity Spark Burst Layer (Fires on Every Chest Tap)

private struct ChestSparkWave: Identifiable {
    let id: Int
    let startTime: TimeInterval
    let tier: ChestSparkTier
}

/// Self-halting 60fps Canvas emitter firing ballistic rarity-colored sparks & rising embers straight from the chest lock/lid.
struct ChestTapSparkBurstView: View {
    let rarity: ItemRarity
    let burstToken: Int
    let burstTier: ChestSparkTier
    /// Optional frozen normalized progress (0...1) used solely for deterministic Simulator preview screenshots.
    var previewFrozenProgress: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var waves: [ChestSparkWave] = []
    @State private var isAnimating: Bool = false

    private var palette: ChestTapSparkPalette {
        ChestTapSparkPalette.palette(for: rarity)
    }

    var body: some View {
        Group {
            if let frozen = previewFrozenProgress, !reduceMotion {
                Canvas { ctx, size in
                    drawWave(
                        ctx: &ctx,
                        size: size,
                        waveId: max(1, burstToken),
                        tier: burstTier,
                        progress: max(0.01, min(0.99, frozen))
                    )
                }
            } else if !reduceMotion && isAnimating && !waves.isEmpty {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { timeline in
                    let now = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { ctx, size in
                        for wave in waves {
                            let age = now - wave.startTime
                            guard age >= 0, age <= wave.tier.lifetime else { continue }
                            let p = age / wave.tier.lifetime
                            drawWave(ctx: &ctx, size: size, waveId: wave.id, tier: wave.tier, progress: p)
                        }
                    }
                    .task(id: waves.last?.id) {
                        let waitMs = Int((waves.last?.tier.lifetime ?? 0.85) * 1000.0) + 80
                        try? await Task.sleep(for: .milliseconds(waitMs))
                        let nowTime = Date().timeIntervalSinceReferenceDate
                        waves.removeAll { (nowTime - $0.startTime) >= $0.tier.lifetime }
                        if waves.isEmpty {
                            isAnimating = false
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: burstToken) { _, newVal in
            guard !reduceMotion, newVal > 0 else { return }
            let now = Date().timeIntervalSinceReferenceDate
            waves.removeAll { (now - $0.startTime) >= $0.tier.lifetime }
            waves.append(ChestSparkWave(id: newVal, startTime: now, tier: burstTier))
            if waves.count > 4 {
                waves.removeFirst(waves.count - 4)
            }
            isAnimating = true
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced {
                waves.removeAll()
                isAnimating = false
            }
        }
    }

    private func drawWave(
        ctx: inout GraphicsContext,
        size: CGSize,
        waveId: Int,
        tier: ChestSparkTier,
        progress t: Double
    ) {
        let cx = size.width * 0.5
        let cy = size.height * 0.50
        let count = tier.particleCount
        let speedBoost = tier.speedScale

        // 1. Brief warm lid-seam flare (contained to chest width, never neon full-screen flash)
        if t < 0.24 {
            let ft = 1.0 - (t / 0.24)
            let flareW = size.width * (0.36 + 0.18 * (1.0 - ft))
            let flareH: CGFloat = tier == .finalOpen ? 18 : 11
            let rect = CGRect(x: cx - flareW * 0.5, y: cy - flareH * 0.5 - 4, width: flareW, height: flareH)
            ctx.fill(
                Path(ellipseIn: rect),
                with: .color(palette.core.opacity(ft * (tier == .finalOpen ? 0.58 : 0.40)))
            )
        }

        // 2. Fast directional forged sparks spraying wide radially outside the chest seam & lock
        let fastCount = tier == .finalOpen ? Int(Double(count) * 0.65) : count
        for i in 0..<fastCount {
            let h1 = abs((waveId &* 131) &+ (i &* 97) &+ 17)
            let h2 = abs((waveId &* 53) &+ (i &* 193) &+ 41)
            let baseAngle = (Double(i) / Double(max(1, fastCount))) * (.pi * 2.0)
            let jitter = (Double(h1 % 100) / 100.0 - 0.5) * 0.36
            // Bias slightly upward so sparks fan dramatically outward & past the chest edges
            let angle = baseAngle + jitter - 0.25
            let startRadius = 22.0 + Double(h1 % 22)
            let speed = (185.0 + Double(h2 % 145)) * speedBoost
            let vx = cos(angle) * speed
            let vy = sin(angle) * speed - (tier == .finalOpen ? 58.0 : 34.0)
            let gravity = 220.0

            let dt = t * tier.lifetime
            let drag = 1.0 - 0.22 * t
            let px = cx + CGFloat(cos(angle) * startRadius + vx * dt * drag)
            let py = cy - 4 + CGFloat(sin(angle) * startRadius * 0.8 + vy * dt * drag + 0.5 * gravity * dt * dt)

            let instVx = vx * drag
            let instVy = vy * drag + gravity * dt
            let velAngle = atan2(instVy, instVx)

            let lifeFade = max(0.0, 1.0 - pow(t, 1.45))
            let length = CGFloat((12.0 + Double(h1 % 12)) * (0.45 + 0.55 * lifeFade) * (tier == .finalOpen ? 1.18 : 1.05))
            let thickness = CGFloat((2.6 + Double(h2 % 3) * 0.70) * (0.45 + 0.55 * lifeFade))

            var sparkPath = Path()
            sparkPath.move(to: CGPoint(x: length * 0.65, y: 0))
            sparkPath.addLine(to: CGPoint(x: 0, y: thickness * 0.65))
            sparkPath.addLine(to: CGPoint(x: -length * 0.65, y: 0))
            sparkPath.addLine(to: CGPoint(x: 0, y: -thickness * 0.65))
            sparkPath.closeSubpath()

            var sub = ctx
            sub.translateBy(x: px, y: py)
            sub.rotate(by: .radians(velAngle))

            let sparkColor = (i % 3 == 0) ? palette.core : (i % 3 == 1 ? palette.primary : palette.ember)
            // Soft outer halo in chest rarity color
            var halo = sub
            halo.scaleBy(x: 1.5, y: 1.9)
            halo.fill(sparkPath, with: .color(palette.primary.opacity(lifeFade * 0.34)))
            // Crisp hot spark body
            sub.fill(sparkPath, with: .color(sparkColor.opacity(lifeFade * 0.96)))
        }

        // 3. Secondary floating ember petals / foil sparks on final chest open
        if tier == .finalOpen {
            let emberCount = count - fastCount
            for j in 0..<emberCount {
                let h = abs((waveId &* 89) &+ (j &* 149) &+ 73)
                let spreadX = (Double(h % 140) - 70.0)
                let sway = sin(t * 7.5 + Double(j) * 1.4) * 11.0
                let rise = (74.0 + Double((h / 7) % 86)) * pow(t, 0.72)
                let px = cx + CGFloat(spreadX * (0.35 + 0.65 * t) + sway)
                let py = cy + 6 - CGFloat(rise)
                let alpha = sin(min(1.0, t) * .pi) * 0.92
                let sz = CGFloat(3.4 + Double(j % 3) * 1.4) * CGFloat(max(0.4, 1.0 - t * 0.45))

                var sub = ctx
                sub.translateBy(x: px, y: py)
                sub.rotate(by: .radians(t * 5.2 + Double(j)))
                let rect = CGRect(x: -sz * 0.5, y: -sz * 0.5, width: sz, height: sz)
                let col = j.isMultiple(of: 2) ? palette.core : palette.primary
                sub.fill(Path(roundedRect: rect, cornerRadius: 1.0), with: .color(col.opacity(alpha)))
            }
        }
    }
}

// MARK: - 20 RPG Atmospheric Backdrop Layer

struct BossLootAtmosphereBackdropView: View {
    let backdrop: BossLootBackdrop
    let rarity: ItemRarity

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accent: Color {
        BossLootChestSpec.accentColor(for: rarity)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(hex: "08090D")

                TimelineView(.animation(minimumInterval: 1.0 / 18.0, paused: reduceMotion)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let driftScale = reduceMotion ? 1.03 : (1.035 + 0.02 * sin(t * 0.26))
                    let driftY = reduceMotion ? 0.0 : sin(t * 0.18) * 6.0

                    Image(backdrop.assetName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(driftScale)
                        .offset(y: driftY)
                        .clipped()
                }

                // Calibrated dark atmospheric vignette keeping center crisp while showcasing the RPG art around edges
                LinearGradient(
                    colors: [
                        Color(hex: "08090D").opacity(0.68),
                        Color(hex: "0A0B10").opacity(0.42),
                        Color(hex: "090A0F").opacity(0.56),
                        Color(hex: "07080C").opacity(0.84)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [
                        Color.clear,
                        Color(hex: "07080C").opacity(0.55)
                    ],
                    center: .center,
                    startRadius: min(geo.size.width, geo.size.height) * 0.24,
                    endRadius: max(geo.size.width, geo.size.height) * 0.68
                )

                // Subtle top rarity mood wash
                RadialGradient(
                    colors: [
                        accent.opacity(0.14),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 12,
                    endRadius: geo.size.height * 0.45
                )
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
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
                case .closed:  return 0.18 + breath * 0.06
                case .cracked: return 0.30 + breath * 0.08
                case .open:    return 0.44 + breath * 0.08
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
                            Color(hex: "FEF3C7").opacity(stage == .open ? 0.36 : 0.20),
                            tint.opacity(stage == .open ? 0.24 : 0.10),
                            Color.clear
                        ],
                        startPoint: .bottom,
                        endPoint: .top
                    )
                    .frame(width: stage == .open ? 104 : 68, height: stage == .open ? 156 : 78)
                    .mask(
                        LinearGradient(
                            colors: [.clear, .white, .white, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .offset(y: stage == .open ? -58 : -26)
                    .blur(radius: 10)
                    .transition(.opacity)
                }

                // Subtle rising warm dust motes (calm, 7 particles max)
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
                            let a = sin(p * .pi) * (stage == .open ? 0.68 : 0.38)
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
            .shadow(color: Color.black.opacity(0.68), radius: 10, x: 0, y: 8)
            .background(
                RestrainedChestAuraView(rarity: rarity, stage: stage)
                    .scaleEffect(auraScale)
            )
    }
}

// MARK: - Small Speech Pointer Triangle for Awakened Cat Quote

private struct CatSpeechPointerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Full Boss Victory Chest, Rarity Sparks, 20 RPG Backdrops & Unified RPG Trophy Plaque

struct BossLootChestOverlay: View {
    let bossName: String
    let xpEarned: Int
    let goldEarned: Int
    let droppedItem: EquipmentItem?
    var initialOpened: Bool = false
    var forcedPoseSeed: Int = 0
    var forcedBackdropIndex: Int? = nil
    var previewFrozenSparkProgress: Double? = nil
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
    @State private var sparkBurstToken: Int = 0
    @State private var sparkBurstTier: ChestSparkTier = .tapCrack
    @State private var backdropIndex: Int = 0

    private var chestRarity: ItemRarity {
        droppedItem?.rarity ?? .legendary
    }

    private var accent: Color {
        BossLootChestSpec.accentColor(for: chestRarity)
    }

    private var cardBiome: RPGBiome {
        BossLootChestSpec.cardBiome(for: chestRarity)
    }

    private var isRoyalTier: Bool {
        cardBiome == .royalKingdom
    }

    private var isRussian: Bool {
        languageManager.selectedOption.languageCode == "ru"
    }

    private var catAssetName: String {
        BossLootChestSpec.catPresenterAsset(rarity: chestRarity, poseSeed: forcedPoseSeed)
    }

    private var currentBackdrop: BossLootBackdrop {
        let safeIdx = ((backdropIndex % BossLootBackdropCatalog.all.count) + BossLootBackdropCatalog.all.count) % BossLootBackdropCatalog.all.count
        return BossLootBackdropCatalog.all[safeIdx]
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

    private var localizedRarityTitle: String {
        if isRussian {
            switch chestRarity {
            case .common:    return "ОБЫЧНЫЙ"
            case .rare:      return "РЕДКИЙ"
            case .epic:      return "ЭПИЧЕСКИЙ"
            case .legendary: return "ЛЕГЕНДАРНЫЙ"
            case .mythical:  return "МИФИЧЕСКИЙ"
            }
        }
        return chestRarity.rawValue.uppercased()
    }

    var body: some View {
        ZStack {
            // 20 Curated Dark-Fantasy RPG Backdrops
            BossLootAtmosphereBackdropView(backdrop: currentBackdrop, rarity: chestRarity)

            VStack(spacing: 12) {
                // Top Heraldic Banner + Compact 1-Tap Backdrop Switcher (cycles all 20 RPG backgrounds)
                heraldicTopBar
                    .padding(.top, 8)
                    .padding(.horizontal, 16)

                if stage != .open {
                    // PHASE 1 & 2: Interactive Pixel Chest Drop + Rarity Color Sparks on Tap
                    Spacer(minLength: 10)

                    ZStack {
                        Button(action: handleChestTap) {
                            RarityPixelChestView(
                                rarity: chestRarity,
                                stage: stage,
                                size: 158,
                                shakeAngle: shakeAngle,
                                scaleX: chestScaleX,
                                scaleY: chestScaleY
                            )
                            .offset(y: dropInOffset)
                            .opacity(dropInOpacity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isRussian ? "Открыть сундук босса" : "Open boss chest")

                        ChestTapSparkBurstView(
                            rarity: chestRarity,
                            burstToken: sparkBurstToken,
                            burstTier: sparkBurstTier,
                            previewFrozenProgress: previewFrozenSparkProgress
                        )
                        .frame(width: 320, height: 320)
                    }
                    .frame(height: 250)

                    // Forged Lock Seals + Tap Instruction Plaque
                    VStack(spacing: 9) {
                        let remaining = max(1, 2 - tapsCount)
                        Text(isRussian
                             ? (remaining == 2 ? "НАЖМИ НА СУНДУК" : "ЕЩЁ ОДИН ТАП — ЗАМОК ТРЕСНУЛ!")
                             : (remaining == 2 ? "TAP CHEST TO UNLOCK" : "ONE MORE TAP TO BREAK THE SEAL!"))
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .tracking(1.0)
                            .shadow(color: Color.black.opacity(0.75), radius: 4, y: 2)

                        HStack(spacing: 12) {
                            ForEach(0..<2, id: \.self) { idx in
                                forgedSealDiamond(lit: idx < tapsCount)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Theme.royalObsidian.opacity(0.84))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Theme.kingdomGold.opacity(0.32), lineWidth: 1)
                            )
                    )

                    Spacer(minLength: 24)
                } else {
                    // PHASE 3: Awakened Cat (left) + Relic Pedestal rising out of Opened Chest (right) + Unified RPG Trophy Plaque
                    Spacer(minLength: 4)

                    openedShowcaseHeader

                    unifiedRPGTrophyPlaque
                        .padding(.horizontal, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))

                    Spacer(minLength: 8)
                }
            }
            .readableContainer()
        }
        .onAppear {
            if let forced = forcedBackdropIndex {
                backdropIndex = forced
            } else {
                let randomSalt = Int.random(in: 0..<BossLootBackdropCatalog.all.count)
                backdropIndex = BossLootBackdropCatalog.backdropIndex(
                    for: bossName,
                    rarity: chestRarity,
                    seedOffset: randomSalt
                )
            }

            if initialOpened {
                tapsCount = 2
                stage = .open
                dropInOffset = 0
                dropInOpacity = 1
                itemPopped = true
                catVisible = true
                if previewFrozenSparkProgress != nil {
                    sparkBurstToken = 2
                    sparkBurstTier = .finalOpen
                }
            } else {
                if previewFrozenSparkProgress != nil {
                    tapsCount = 1
                    stage = .cracked
                    sparkBurstToken = 1
                    sparkBurstTier = .tapCrack
                    dropInOffset = 0
                    dropInOpacity = 1
                } else {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.72)) {
                        dropInOffset = 0
                        dropInOpacity = 1
                    }
                }
            }
        }
    }

    // MARK: - Heraldic Top Bar & 20-Background Switcher

    private var heraldicTopBar: some View {
        ZStack {
            VStack(spacing: 5) {
                HStack(spacing: 8) {
                    diamondStud(color: Theme.kingdomGold.opacity(0.85), size: 5)

                    Circle()
                        .fill(accent)
                        .frame(width: 7, height: 7)
                        .shadow(color: accent.opacity(0.8), radius: 4)

                    Text(isRussian ? "\(localizedRarityTitle) СУНДУК" : "\(localizedRarityTitle) BOSS CHEST")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .tracking(1.5)

                    diamondStud(color: Theme.kingdomGold.opacity(0.85), size: 5)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.royalPlum.opacity(0.92), Theme.royalObsidian.opacity(0.95)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [accent.opacity(0.85), Theme.kingdomGold.opacity(0.55), Theme.kingdomBronze.opacity(0.65)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                    }
                )
                .shadow(color: Color.black.opacity(0.55), radius: 8, y: 4)

                Text(bossName.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: "EFE3D3").opacity(0.80))
                    .tracking(1.4)
                    .shadow(color: Color.black.opacity(0.8), radius: 3, y: 1)
            }

            // Compact 1-tap RPG background switcher (cycles all 20 RPG realms)
            HStack {
                Spacer()
                Button {
                    HapticManager.selection()
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                        backdropIndex = (backdropIndex + 1) % BossLootBackdropCatalog.all.count
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(currentBackdrop.id)/\(BossLootBackdropCatalog.all.count)")
                            .font(.system(size: 10, weight: .heavy, design: .monospaced))
                            .monospacedDigit()
                    }
                    .foregroundStyle(Theme.kingdomGoldBright.opacity(0.90))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Theme.royalObsidian.opacity(0.82))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Theme.kingdomGold.opacity(0.38), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isRussian ? "Сменить фон сцены" : "Switch RPG scene backdrop")
            }
        }
    }

    // MARK: - Opened Hero Showcase (Awakened Cat + Relic Frame + Opened Pixel Chest + Sparks)

    private var openedShowcaseHeader: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let catBob = reduceMotion ? 0.0 : sin(t * 2.2) * 3.0
            let itemFloat = reduceMotion ? 0.0 : sin(t * 2.6 + 1.0) * 3.2

            HStack(alignment: .bottom, spacing: 18) {
                // Awakened Grey Cat presenting the drop in rarity-matched pose
                Image(catAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 162, height: 194)
                    .shadow(color: Color.black.opacity(0.75), radius: 14, x: 0, y: 8)
                    .offset(x: catVisible ? 0 : -28, y: CGFloat(catBob))
                    .opacity(catVisible ? 1 : 0)

                // Right column: Relic Item Frame springing directly out of the Opened Pixel Chest
                ZStack {
                    VStack(spacing: 5) {
                        // Relic Item Pedestal with Royal Filigree & Periodic Diagonal Sheen
                        ZStack {
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [accent.opacity(0.32), Color.clear],
                                        center: .center,
                                        startRadius: 6,
                                        endRadius: 56
                                    )
                                )
                                .frame(width: 106, height: 106)

                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Theme.royalPlum.opacity(0.96), Theme.royalObsidian],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 86, height: 86)
                                .overlay(
                                    RoyalFiligreeOverlay(cornerRadius: 18, goldColor: accent)
                                        .opacity(0.92)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(
                                            LinearGradient(
                                                colors: [Theme.kingdomGoldBright.opacity(0.85), accent, Theme.kingdomBronze],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            lineWidth: 1.8
                                        )
                                )
                                .overlay(
                                    RoyalSheenOverlay(cornerRadius: 18, ambientPeriodSeconds: 4.4)
                                )
                                .shadow(color: accent.opacity(0.32), radius: 12, x: 0, y: 6)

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
                        .frame(width: 90, height: 90)
                        .scaleEffect(itemPopped ? 1.0 : 0.25)
                        .offset(y: itemPopped ? CGFloat(itemFloat) : 68)
                        .opacity(itemPopped ? 1.0 : 0.0)

                        // Opened Pixel Chest sitting directly underneath the floating relic
                        RarityPixelChestView(
                            rarity: chestRarity,
                            stage: .open,
                            size: 74
                        )

                        // Faceted Rarity Crest Pill
                        HStack(spacing: 5) {
                            diamondStud(color: accent, size: 4)
                            Text(droppedItem != nil ? localizedRarityTitle : (isRussian ? "ТРОФЕЙ" : "BOUNTY"))
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .tracking(1.3)
                            diamondStud(color: accent, size: 4)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Theme.royalObsidian.opacity(0.92))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(accent.opacity(0.65), lineWidth: 1.0))
                    }
                    .frame(width: 128)

                    // Final-open celebratory sparks erupting right out of the opened chest
                    ChestTapSparkBurstView(
                        rarity: chestRarity,
                        burstToken: sparkBurstToken,
                        burstTier: sparkBurstTier,
                        previewFrozenProgress: previewFrozenSparkProgress
                    )
                    .frame(width: 220, height: 220)
                    .offset(y: 12)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 208)
    }

    // MARK: - Unified RPG Trophy Plaque (Adaptive Tavern Timber/Moss + Royal Gold Filigree + Sculpted Gold CTA)

    private var unifiedRPGTrophyPlaque: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Upward speech pointer aligned directly under the Awakened Cat on the left
            CatSpeechPointerTriangle()
                .fill(isRoyalTier ? Theme.royalPlum : Theme.tavernWood)
                .frame(width: 18, height: 9)
                .overlay(
                    CatSpeechPointerTriangle()
                        .stroke(Theme.kingdomGold.opacity(0.55), lineWidth: 1.0)
                )
                .padding(.leading, 64)
                .offset(y: 1)
                .zIndex(2)

            VStack(spacing: 13) {
                // 1. Awakened Cat Companion Quote Plaque (emerald gem matches cat's pendant)
                HStack(spacing: 9) {
                    diamondStud(color: Color(hex: "10B981"), size: 7)
                        .shadow(color: Color(hex: "10B981").opacity(0.75), radius: 4)

                    Text(catLine)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: "EFE3D3"))
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.black.opacity(0.36))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(
                                    LinearGradient(
                                        colors: [Theme.kingdomGold.opacity(0.38), Color(hex: "10B981").opacity(0.28)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    lineWidth: 1.0
                                )
                        )
                )

                // 2. Dropped Relic Details + Forged 1-Tap EQUIP Button
                if let item = droppedItem {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.name)
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(2)

                            HStack(spacing: 7) {
                                if item.combatPowerBonus > 0 {
                                    statBadgeChip(
                                        icon: "bolt.fill",
                                        text: "+\(item.combatPowerBonus) PWR",
                                        color: Color(hex: "10B981")
                                    )
                                }
                                if item.defense > 0 {
                                    statBadgeChip(
                                        icon: "shield.fill",
                                        text: "+\(item.defense) DEF",
                                        color: Color(hex: "60A5FA")
                                    )
                                }
                                Text(item.slot.rawValue.uppercased())
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.kingdomGoldBright.opacity(0.78))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Theme.kingdomGold.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(Theme.kingdomGold.opacity(0.32), lineWidth: 0.8)
                                    )
                            }
                        }

                        Spacer(minLength: 4)

                        if onEquip != nil {
                            Button {
                                guard !didEquip else { return }
                                didEquip = true
                                HapticManager.success()
                                onEquip?(item)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: didEquip ? "checkmark.seal.fill" : "shield.lefthalf.filled")
                                        .font(.system(size: 11, weight: .bold))
                                    Text(didEquip ? (isRussian ? "НАДЕТО" : "EQUIPPED") : (isRussian ? "НАДЕТЬ" : "EQUIP"))
                                        .font(.system(size: 12, weight: .black, design: .rounded))
                                }
                                .foregroundStyle(didEquip ? Color(hex: "10B981") : Color(hex: "140F06"))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 9)
                                .background(
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(
                                                didEquip
                                                ? LinearGradient(colors: [Color(hex: "10B981").opacity(0.22), Color(hex: "064E3B").opacity(0.32)], startPoint: .top, endPoint: .bottom)
                                                : LinearGradient(colors: [Color(hex: "EFE3D3"), Color(hex: "D7C4AA")], startPoint: .top, endPoint: .bottom)
                                            )
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(didEquip ? Color(hex: "10B981").opacity(0.65) : Theme.kingdomGoldBright.opacity(0.75), lineWidth: 1.1)
                                    }
                                )
                                .shadow(color: Color.black.opacity(0.35), radius: 4, y: 2)
                            }
                            .buttonStyle(TactileButtonStyle(scale: 0.95, withHaptic: false))
                        }
                    }
                }

                // 3. Ornamental Hammered-Brass RPG Divider
                ornamentalBrassDivider

                // 4. Recessed Treasure Bounty Sockets (+XP & +GOLD)
                HStack(spacing: 11) {
                    treasureBountySocket(
                        icon: "star.fill",
                        value: "+\(xpEarned)",
                        label: isRussian ? "ОПЫТ" : "XP",
                        tint: Color(hex: "10B981")
                    )

                    treasureBountySocket(
                        icon: Theme.goldCoinIcon,
                        value: "+\(goldEarned)",
                        label: isRussian ? "ЗОЛОТО" : "GOLD",
                        tint: Theme.kingdomGoldBright
                    )
                }

                // 5. Signature Hammered-Gold RPG Primary CTA (Royal Kingdom Gold + Filigree + Specular Sheen)
                Button {
                    HapticManager.medium()
                    onDismiss()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text(isRussian ? "ЗАБРАТЬ НАГРАДУ" : "COLLECT REWARDS")
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .tracking(0.8)
                    }
                }
                .buttonStyle(
                    RPGPrimaryButtonStyle(
                        cornerRadius: 14,
                        verticalPadding: 14,
                        biome: .royalKingdom,
                        withMoss: false
                    )
                )
            }
            .padding(16)
            .background(
                ZStack {
                    ObsidianSurfaceBackground(
                        cornerRadius: 22,
                        accentColor: accent,
                        opacity: 0.94,
                        biome: cardBiome,
                        showMoss: !isRoyalTier
                    )

                    // Unified RPG Craft: wood grain & iron rivets on Common/Rare, gilded royal filigree on ALL tiers
                    if !isRoyalTier {
                        WeatheredWoodTextureOverlay(cornerRadius: 22, showRivets: true)
                            .opacity(0.70)
                        RoyalFiligreeOverlay(cornerRadius: 22, goldColor: Theme.kingdomBronze.opacity(0.85))
                            .opacity(0.65)
                    } else {
                        RoyalFiligreeOverlay(cornerRadius: 22, goldColor: Theme.kingdomGold)
                            .opacity(0.95)
                        RoyalSheenOverlay(cornerRadius: 22, ambientPeriodSeconds: 6.5)
                            .opacity(0.45)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.black.opacity(0.65), radius: 18, x: 0, y: 10)
        }
    }

    // MARK: - RPG Craft Subcomponents

    private func forgedSealDiamond(lit: Bool) -> some View {
        ZStack {
            Rectangle()
                .fill(lit ? accent : Color(hex: "17181D"))
                .frame(width: 14, height: 14)
                .rotationEffect(.degrees(45))
                .overlay(
                    Rectangle()
                        .stroke(lit ? Theme.kingdomGoldBright : Theme.kingdomGold.opacity(0.45), lineWidth: 1.3)
                        .rotationEffect(.degrees(45))
                )
                .shadow(color: lit ? accent.opacity(0.85) : .clear, radius: 6)

            if lit {
                Circle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 4, height: 4)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.65), value: lit)
    }

    private func diamondStud(color: Color, size: CGFloat) -> some View {
        Rectangle()
            .fill(color)
            .frame(width: size, height: size)
            .rotationEffect(.degrees(45))
    }

    private var ornamentalBrassDivider: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color.clear, Theme.kingdomGold.opacity(0.55)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 1)

            diamondStud(color: accent, size: 6)
                .overlay(
                    Rectangle()
                        .stroke(Theme.kingdomGoldBright.opacity(0.75), lineWidth: 0.7)
                        .rotationEffect(.degrees(45))
                )

            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Theme.kingdomGold.opacity(0.55), Color.clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 1)
        }
        .padding(.vertical, 1)
    }

    private func statBadgeChip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundStyle(color)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(color.opacity(0.32), lineWidth: 0.8)
        )
    }

    private func treasureBountySocket(icon: String, value: String, label: String, tint: Color) -> some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.16))
                    .frame(width: 30, height: 30)
                    .overlay(Circle().stroke(tint.opacity(0.45), lineWidth: 1))
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.white)
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.kingdomGoldBright.opacity(0.68))
                    .tracking(1.1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.black.opacity(0.38))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [tint.opacity(0.42), Theme.kingdomBronze.opacity(0.25)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.0
                        )
                )
        )
    }

    // MARK: - Interactive Tap Choreography (Sparks + Squash/Stretch + Reveal)

    private func handleChestTap() {
        guard stage != .open else { return }
        tapsCount += 1

        if tapsCount == 1 {
            HapticManager.medium()
            stage = .cracked
            sparkBurstTier = .tapCrack
            sparkBurstToken += 1
            runAnticipationShake()
        } else {
            HapticManager.heavy()
            HapticManager.success()
            sparkBurstTier = .finalOpen
            sparkBurstToken += 1
            // Brief anticipation squash before lid pops open
            if !reduceMotion {
                withAnimation(.easeIn(duration: 0.05)) {
                    chestScaleX = 1.16
                    chestScaleY = 0.84
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.0 : 0.05)) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.66)) {
                    stage = .open
                    chestScaleX = 1.0
                    chestScaleY = 1.0
                    shakeAngle = 0
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.64)) {
                    itemPopped = true
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.78)) {
                    catVisible = true
                }
            }
        }
    }

    private func runAnticipationShake() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 0.07)) {
            chestScaleX = 1.14; chestScaleY = 0.86; shakeAngle = -8
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
            withAnimation(.easeInOut(duration: 0.07)) {
                chestScaleX = 0.93; chestScaleY = 1.09; shakeAngle = 8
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
