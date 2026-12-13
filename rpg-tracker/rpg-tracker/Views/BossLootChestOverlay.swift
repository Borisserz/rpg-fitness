import SwiftUI

// MARK: - Rarity Pixel Chest Stages, Spark Palettes & 20 RPG Backdrops

enum BossChestStage: String, Sendable {
    case closed
    case cracked
    case open
}

/// Lifecycle of the Clash-style chest opening choreography.
enum BossChestPhase: Equatable, Sendable {
    case dropping       // Parabolic fly-in arc -> heavy landing slam -> elastic settle
    case readyClosed    // Idle anticipation breathing waiting for Tap 1
    case readyCracked   // Cracked lid leaking rarity glow + tight pressure tremor waiting for Tap 2
    case chargingOpen   // High-frequency escalating squash & rumble right before lid snaps open
    case revealingCard  // Lid burst open + glowing chest mouth + 3D spinning Mystery (?) Relic Card + speed-lines
    case revealed       // Final reveal: Awakened Cat + unveiled pixel item + Unified RPG Trophy Plaque
}

/// Pure deterministic animation curves modeled on Clash Royale's Legendary Chest choreography.
/// All curves strictly guarantee exact rest values at completion (zero scale/offset drift).
struct ClashChestPose: Equatable, Sendable {
    let scaleX: CGFloat
    let scaleY: CGFloat
    let offsetX: CGFloat
    let offsetY: CGFloat
    let angleDegrees: Double

    static let rest = ClashChestPose(scaleX: 1.0, scaleY: 1.0, offsetX: 0, offsetY: 0, angleDegrees: 0)
}

enum ClashChestMotionCurve {
    /// Parabolic fly-in arc (`0.00..0.52`), heavy landing slam (`0.52..0.68`), elastic rebound (`0.68..1.00`).
    static func dropTransform(progress rawT: Double) -> ClashChestPose {
        let t = max(0.0, min(1.0, rawT))
        if t >= 1.0 { return .rest }

        if t < 0.52 {
            // Arc up and forward from small into center
            let p = t / 0.52
            let scale = 0.24 + 0.84 * sin(p * .pi * 0.5)
            let arcY = -108.0 * sin(p * .pi) + 26.0 * (1.0 - p)
            let tilt = -8.0 * sin(p * .pi)
            return ClashChestPose(
                scaleX: CGFloat(scale * (1.0 - 0.06 * sin(p * .pi))),
                scaleY: CGFloat(scale * (1.0 + 0.08 * sin(p * .pi))),
                offsetX: 0,
                offsetY: CGFloat(arcY),
                angleDegrees: tilt
            )
        } else if t < 0.68 {
            // Heavy ground impact squash
            let p = (t - 0.52) / 0.16
            let squash = sin(p * .pi)
            return ClashChestPose(
                scaleX: CGFloat(1.0 + 0.24 * squash),
                scaleY: CGFloat(1.0 - 0.24 * squash),
                offsetX: 0,
                offsetY: CGFloat(8.0 * squash),
                angleDegrees: 0
            )
        } else {
            // Elastic recoil hop -> damped settle to exact rest
            let p = (t - 0.68) / 0.32
            let decay = pow(1.0 - p, 1.7)
            let bounce = sin(p * .pi * 1.5) * decay
            return ClashChestPose(
                scaleX: CGFloat(1.0 - 0.09 * bounce),
                scaleY: CGFloat(1.0 + 0.11 * bounce),
                offsetX: 0,
                offsetY: CGFloat(-16.0 * max(0.0, sin(p * .pi)) * decay),
                angleDegrees: 2.5 * sin(p * .pi * 2.0) * decay
            )
        }
    }

    /// Tap 1 crack recoil: deep coiled squash (`0..0.18`), vertical pop + rapid side-to-side rattle (`0.18..1.0`).
    static func crackBounceTransform(progress rawT: Double) -> ClashChestPose {
        let t = max(0.0, min(1.0, rawT))
        if t >= 1.0 { return .rest }

        if t < 0.18 {
            let p = t / 0.18
            let s = sin(p * .pi * 0.5)
            return ClashChestPose(
                scaleX: CGFloat(1.0 + 0.22 * s),
                scaleY: CGFloat(1.0 - 0.22 * s),
                offsetX: 0,
                offsetY: CGFloat(7.0 * s),
                angleDegrees: -3.5 * s
            )
        } else {
            let p = (t - 0.18) / 0.82
            let decay = pow(1.0 - p, 1.35)
            let hop = sin(min(1.0, p * 1.6) * .pi) * (p < 0.625 ? 1.0 : 0.0)
            let rattle = sin(p * .pi * 7.0) * decay
            let sx = 1.0 - 0.13 * hop + 0.07 * sin(p * .pi * 3.0) * decay
            let sy = 1.0 + 0.16 * hop - 0.07 * sin(p * .pi * 3.0) * decay
            return ClashChestPose(
                scaleX: CGFloat(sx),
                scaleY: CGFloat(sy),
                offsetX: CGFloat(rattle * 6.5),
                offsetY: CGFloat(-24.0 * hop),
                angleDegrees: rattle * 11.5
            )
        }
    }

    /// Tap 2 escalating charge-up rumble right before lid snaps open (`0..1`): deepens squash & raises vibration frequency.
    static func chargeRumbleTransform(progress rawT: Double) -> ClashChestPose {
        let t = max(0.0, min(1.0, rawT))
        let build = pow(t, 0.85)
        // Frequency accelerates from ~14 Hz to ~28 Hz for unmistakable pre-burst tension
        let phase = t * 24.0 + t * t * 18.0
        let vib = sin(phase)
        let sx = 1.0 + 0.25 * build + 0.03 * vib * build
        let sy = 1.0 - 0.24 * build - 0.03 * vib * build
        return ClashChestPose(
            scaleX: CGFloat(sx),
            scaleY: CGFloat(sy),
            offsetX: CGFloat(vib * (2.5 + 5.5 * build)),
            offsetY: CGFloat(9.5 * build),
            angleDegrees: vib * (4.0 + 8.5 * build)
        )
    }

    /// Explosive lid-open pop (`0..1`): vertical burst stretch -> landing squash -> exact rest.
    static func openPopTransform(progress rawT: Double) -> ClashChestPose {
        let t = max(0.0, min(1.0, rawT))
        if t >= 1.0 { return .rest }

        if t < 0.36 {
            let p = t / 0.36
            let up = sin(p * .pi)
            return ClashChestPose(
                scaleX: CGFloat(1.0 - 0.16 * up),
                scaleY: CGFloat(1.0 + 0.22 * up),
                offsetX: 0,
                offsetY: CGFloat(-28.0 * up),
                angleDegrees: 0
            )
        } else {
            let p = (t - 0.36) / 0.64
            let decay = pow(1.0 - p, 1.8)
            let bounce = sin(p * .pi * 2.0) * decay
            return ClashChestPose(
                scaleX: CGFloat(1.0 + 0.14 * bounce),
                scaleY: CGFloat(1.0 - 0.13 * bounce),
                offsetX: 0,
                offsetY: CGFloat(5.0 * max(0.0, bounce)),
                angleDegrees: 0
            )
        }
    }

    /// Subtle idle anticipation heartbeat & tremor while waiting for player tap.
    static func idleAnticipationTransform(time t: Double, cracked: Bool) -> ClashChestPose {
        if cracked {
            // Tight, impatient pressurized rattle pulses every ~0.85s
            let cycle = t.truncatingRemainder(dividingBy: 0.85) / 0.85
            let burst = cycle < 0.38 ? sin((cycle / 0.38) * .pi) : 0.0
            let shake = sin(t * 44.0) * burst
            let breath = sin(t * 5.2) * 0.035
            return ClashChestPose(
                scaleX: CGFloat(1.0 + breath + 0.04 * burst),
                scaleY: CGFloat(1.0 - breath - 0.03 * burst),
                offsetX: CGFloat(shake * 3.0),
                offsetY: CGFloat(-2.5 * burst),
                angleDegrees: shake * 5.5
            )
        } else {
            // Periodic playful "hop-wiggle" every ~1.8s like Clash Royale chest waiting for tap
            let cycle = t.truncatingRemainder(dividingBy: 1.85) / 1.85
            if cycle < 0.28 {
                let p = cycle / 0.28
                let env = sin(p * .pi)
                let wiggle = sin(p * .pi * 3.0) * env
                return ClashChestPose(
                    scaleX: CGFloat(1.0 - 0.05 * env),
                    scaleY: CGFloat(1.0 + 0.06 * env),
                    offsetX: 0,
                    offsetY: CGFloat(-7.0 * env),
                    angleDegrees: wiggle * 5.0
                )
            }
            let breathe = sin(t * 2.6) * 0.02
            return ClashChestPose(
                scaleX: CGFloat(1.0 + breathe),
                scaleY: CGFloat(1.0 - breathe),
                offsetX: 0,
                offsetY: 0,
                angleDegrees: 0
            )
        }
    }

    /// 3D Mystery Relic Card Y-axis spin angle (`0° -> 1080°`, 3 full dramatic spins ending strictly face-on at 0° mod 360°).
    static func cardSpinAngle(progress rawT: Double) -> Double {
        let t = max(0.0, min(1.0, rawT))
        // Slow launch -> fast dizzying spin -> crisp deceleration into face-on reveal
        let eased = t < 0.5
            ? 2.0 * t * t
            : 1.0 - pow(-2.0 * t + 2.0, 2.2) / 2.0
        return eased * 1080.0
    }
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
                with: .color(palette.core.opacity(ft * (tier == .finalOpen ? 0.62 : 0.42)))
            )
        }

        // 2. Fast directional forged sparks spraying wide radially outside the chest seam & lock
        let fastCount = tier == .finalOpen ? Int(Double(count) * 0.65) : count
        for i in 0..<fastCount {
            let h1 = abs((waveId &* 131) &+ (i &* 97) &+ 17)
            let h2 = abs((waveId &* 53) &+ (i &* 193) &+ 41)
            let baseAngle = (Double(i) / Double(max(1, fastCount))) * (.pi * 2.0)
            let jitter = (Double(h1 % 100) / 100.0 - 0.5) * 0.36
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
            var halo = sub
            halo.scaleBy(x: 1.5, y: 1.9)
            halo.fill(sparkPath, with: .color(palette.primary.opacity(lifeFade * 0.34)))
            sub.fill(sparkPath, with: .color(sparkColor.opacity(lifeFade * 0.96)))
        }

        // 3. Secondary floating ember petals / twinkling star-sparks on final chest open
        if tier == .finalOpen {
            let emberCount = count - fastCount
            for j in 0..<emberCount {
                let h = abs((waveId &* 89) &+ (j &* 149) &+ 73)
                let spreadX = (Double(h % 140) - 70.0)
                let sway = sin(t * 7.5 + Double(j) * 1.4) * 11.0
                let rise = (74.0 + Double((h / 7) % 86)) * pow(t, 0.72)
                let px = cx + CGFloat(spreadX * (0.35 + 0.65 * t) + sway)
                let py = cy + 6 - CGFloat(rise)
                let alpha = sin(min(1.0, t) * .pi) * 0.94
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

// MARK: - Clash-Style Spinning Mystery Relic Card & Radial Speed-Lines

/// Radiant speed-lines streaking outward behind the 3D spinning Mystery (?) Relic Card (inspired by Clash Royale Legendary reveal).
private struct MysteryCardSpeedLinesView: View {
    let rarity: ItemRarity
    let progress: Double

    private var palette: ChestTapSparkPalette {
        ChestTapSparkPalette.palette(for: rarity)
    }

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width * 0.5
            let cy = size.height * 0.5
            let intensity = sin(min(1.0, max(0.0, progress)) * .pi)
            guard intensity > 0.02 else { return }

            let rayCount = 16
            for i in 0..<rayCount {
                let seed = Double(i * 47 + 19)
                let angle = (Double(i) / Double(rayCount)) * (.pi * 2.0) + sin(seed) * 0.14
                let cycle = (progress * 2.6 + Double(i) * 0.17).truncatingRemainder(dividingBy: 1.0)
                let innerR = 36.0 + cycle * 42.0
                let len = 26.0 + (1.0 - cycle) * 48.0
                let alpha = sin(cycle * .pi) * intensity * 0.85

                let x0 = cx + CGFloat(cos(angle) * innerR)
                let y0 = cy + CGFloat(sin(angle) * innerR)
                let x1 = cx + CGFloat(cos(angle) * (innerR + len))
                let y1 = cy + CGFloat(sin(angle) * (innerR + len))

                var p = Path()
                p.move(to: CGPoint(x: x0, y: y0))
                p.addLine(to: CGPoint(x: x1, y: y1))
                let col = (i % 3 == 0) ? palette.core : palette.primary
                ctx.stroke(p, with: .color(col.opacity(alpha)), style: StrokeStyle(lineWidth: i.isMultiple(of: 2) ? 2.4 : 1.4, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Faceted RPG Mystery Relic Card (`?`) that shoots out of the opened chest mouth and spins in 3D before flashing into the dropped item.
private struct ClashSpinningMysteryCardView: View {
    let rarity: ItemRarity
    let spinProgress: Double
    let flashOpacity: Double

    private var accent: Color {
        BossLootChestSpec.accentColor(for: rarity)
    }

    private var palette: ChestTapSparkPalette {
        ChestTapSparkPalette.palette(for: rarity)
    }

    var body: some View {
        let angle = ClashChestMotionCurve.cardSpinAngle(progress: spinProgress)
        let launchT = min(1.0, spinProgress / 0.28)
        let easeOut = 1.0 - pow(1.0 - launchT, 3.0)
        let cardScale = 0.28 + 0.78 * easeOut + 0.06 * sin(spinProgress * .pi)

        ZStack {
            MysteryCardSpeedLinesView(rarity: rarity, progress: spinProgress)
                .frame(width: 300, height: 260)

            // Soft rarity halo behind the spinning card
            Circle()
                .fill(
                    RadialGradient(
                        colors: [palette.core.opacity(0.45), accent.opacity(0.28), Color.clear],
                        center: .center,
                        startRadius: 8,
                        endRadius: 86
                    )
                )
                .frame(width: 176, height: 176)

            // 3D Faceted Mystery Card (`?`)
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.royalPlum, Theme.royalObsidian, accent.opacity(0.32)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 98, height: 122)
                    .overlay(
                        RoyalFiligreeOverlay(cornerRadius: 20, goldColor: Theme.kingdomGoldBright)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [palette.core, accent, Theme.kingdomGold],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2.6
                            )
                    )
                    .shadow(color: accent.opacity(0.55), radius: 16, y: 6)

                Text("?")
                    .font(.system(size: 52, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [palette.core, Theme.kingdomGoldBright, accent],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color.black.opacity(0.7), radius: 4, y: 2)

                // White-gold climax flash right before item swap
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(palette.core)
                    .frame(width: 98, height: 122)
                    .opacity(flashOpacity)
            }
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
            .scaleEffect(cardScale)
        }
    }
}

// MARK: - 20 RPG Atmospheric Backdrop Layer

struct BossLootAtmosphereBackdropView: View {
    let backdrop: BossLootBackdrop
    let rarity: ItemRarity
    var edgePulseOpacity: Double = 0.0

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

                // Restrained Clash-style rarity rim pulse during card spin climax
                if edgePulseOpacity > 0.01 {
                    RoundedRectangle(cornerRadius: 0)
                        .strokeBorder(accent.opacity(edgePulseOpacity * 0.55), lineWidth: 16)
                        .blur(radius: 18)
                }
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
    var chargeBoost: Double = 0.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color {
        BossLootChestSpec.accentColor(for: rarity)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let breath = reduceMotion ? 0.5 : (0.5 + 0.5 * sin(t * 2.1))
            let baseIntensity: Double = {
                switch stage {
                case .closed:  return 0.18 + breath * 0.06
                case .cracked: return 0.34 + breath * 0.10
                case .open:    return 0.46 + breath * 0.08
                }
            }()
            let intensity = min(0.85, baseIntensity + chargeBoost * 0.35)

            ZStack {
                // Warm grounded floor light pool underneath the chest
                Ellipse()
                    .fill(
                        RadialGradient(
                            colors: [
                                tint.opacity(intensity * 0.95),
                                Color(hex: "EFE3D3").opacity(intensity * 0.34),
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
                                Color(hex: "EFE3D3").opacity(intensity * 0.58),
                                tint.opacity(intensity * 0.50),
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
                if stage != .closed || chargeBoost > 0.05 {
                    LinearGradient(
                        colors: [
                            Color(hex: "FEF3C7").opacity((stage == .open ? 0.42 : 0.24) + chargeBoost * 0.28),
                            tint.opacity((stage == .open ? 0.26 : 0.12) + chargeBoost * 0.20),
                            Color.clear
                        ],
                        startPoint: .bottom,
                        endPoint: .top
                    )
                    .frame(width: stage == .open ? 108 : 74, height: stage == .open ? 164 : 92)
                    .mask(
                        LinearGradient(
                            colors: [.clear, .white, .white, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .offset(y: stage == .open ? -60 : -28)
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

// MARK: - Crisp RPG Pixel Chest Sprite View (with Clash-Style Ground Shadow & Seam Light Leak)

struct RarityPixelChestView: View {
    let rarity: ItemRarity
    let stage: BossChestStage
    var size: CGFloat = 138
    var shakeAngle: Double = 0
    var scaleX: CGFloat = 1.0
    var scaleY: CGFloat = 1.0
    var offsetX: CGFloat = 0
    var offsetY: CGFloat = 0
    var seamGlowIntensity: Double = 0.0

    private var palette: ChestTapSparkPalette {
        ChestTapSparkPalette.palette(for: rarity)
    }

    var body: some View {
        let auraScale = max(0.55, min(1.15, size / 144.0))
        // Ground contact shadow shrinks and softens as the chest hops into the air
        let airFactor = max(0.0, min(1.0, Double(-offsetY) / 95.0))

        ZStack {
            // Grounded oval contact shadow (stays anchored on the floor while chest hops above it)
            Ellipse()
                .fill(Color.black.opacity(0.62 * (1.0 - airFactor * 0.45)))
                .frame(width: size * CGFloat(0.76 - airFactor * 0.24), height: size * CGFloat(0.18 - airFactor * 0.04))
                .offset(y: size * 0.44)
                .blur(radius: CGFloat(4.0 + airFactor * 5.0))

            // Pixel chest sprite with full Clash-style squash/stretch, tilt & hop transform
            ZStack {
                Image(BossLootChestSpec.chestAssetName(rarity: rarity, stage: stage))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)

                // Glowing rarity light pouring directly out of the cracked / wide-open chest mouth
                if seamGlowIntensity > 0.02 {
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [
                                    palette.core.opacity(min(1.0, seamGlowIntensity * 0.95)),
                                    palette.primary.opacity(min(0.85, seamGlowIntensity * 0.72)),
                                    Color.clear
                                ],
                                center: .center,
                                startRadius: 4,
                                endRadius: size * (stage == .open ? 0.56 : 0.42)
                            )
                        )
                        .frame(
                            width: size * (stage == .open ? 1.10 : 0.92),
                            height: size * (stage == .open ? 0.62 : 0.28)
                        )
                        .offset(y: stage == .open ? -size * 0.06 : -size * 0.02)
                        .blur(radius: stage == .open ? 7 : 5)
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(x: scaleX, y: scaleY, anchor: .bottom)
            .rotationEffect(.degrees(shakeAngle))
            .offset(x: offsetX, y: offsetY)
            .shadow(color: Color.black.opacity(0.68), radius: 10, x: 0, y: 8)
            .background(
                RestrainedChestAuraView(
                    rarity: rarity,
                    stage: stage,
                    chargeBoost: seamGlowIntensity
                )
                .scaleEffect(auraScale)
            )
        }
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

// MARK: - Full Boss Victory Chest (Clash Royale Physics + Rarity Sparks + 20 RPG Backdrops + Unified RPG Trophy Plaque)

struct BossLootChestOverlay: View {
    let bossName: String
    let xpEarned: Int
    let goldEarned: Int
    let droppedItem: EquipmentItem?
    var initialOpened: Bool = false
    var forcedPoseSeed: Int = 0
    var forcedBackdropIndex: Int? = nil
    var previewFrozenSparkProgress: Double? = nil
    /// Optional preview override (`0...1`) to freeze the Clash-style spinning Mystery (?) Relic Card mid-burst for Simulator QA.
    var previewFrozenSpinProgress: Double? = nil
    /// Optional DEBUG storyboard step (`1...10`) freezing exact choreography keyframes for frame-by-frame mockup sheets.
    var previewStoryboardStep: Int? = nil
    let onEquip: ((EquipmentItem) -> Void)?
    let onDismiss: () -> Void

    @ObservedObject private var languageManager = AppLanguageManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var phase: BossChestPhase = .dropping
    @State private var tapsCount: Int = 0
    @State private var stage: BossChestStage = .closed

    // Driven smoothly by 60fps TimelineView based on active choreography phase start time
    @State private var phaseStartTime: TimeInterval = 0
    @State private var crackAnimStartTime: TimeInterval? = nil
    @State private var openPopStartTime: TimeInterval? = nil
    @State private var animationTask: Task<Void, Never>? = nil

    @State private var itemPopped: Bool = false
    @State private var catVisible: Bool = false
    @State private var didEquip: Bool = false
    @State private var didDismiss: Bool = false
    @State private var sparkBurstToken: Int = 0
    @State private var sparkBurstTier: ChestSparkTier = .tapCrack
    @State private var backdropIndex: Int = 0
    @State private var revealFlashOpacity: Double = 0.0

    private var chestRarity: ItemRarity {
        droppedItem?.rarity ?? .common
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
        guard droppedItem != nil else {
            return isRussian
                ? "Отличная победа! Забирай опыт и золото!"
                : "Great victory! Claim your XP and gold!"
        }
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

    private var chestBannerTitle: String {
        if droppedItem == nil {
            return isRussian ? "СУНДУК НАГРАДЫ" : "BOUNTY CHEST"
        }
        return isRussian ? "\(localizedRarityTitle) СУНДУК" : "\(localizedRarityTitle) BOSS CHEST"
    }

    private func localizedSlotTitle(for slot: EquipmentSlot) -> String {
        if isRussian {
            switch slot {
            case .weapon: return "ОРУЖИЕ"
            case .armor:  return "БРОНЯ"
            case .ring:   return "КОЛЬЦО"
            case .amulet: return "АМУЛЕТ"
            }
        }
        return slot.rawValue.uppercased()
    }

    private func canEquipItem(_ item: EquipmentItem) -> Bool {
        guard let requiredClass = item.classRestriction else { return true }
        return FirebaseService.shared.currentCharacter?.selectedClass == requiredClass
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
            // 20 Curated Dark-Fantasy RPG Backdrops (+ subtle rarity rim pulse during spinning card reveal)
            BossLootAtmosphereBackdropView(
                backdrop: currentBackdrop,
                rarity: chestRarity,
                edgePulseOpacity: phase == .revealingCard ? 0.72 : 0.0
            )

            VStack(spacing: 12) {
                heraldicTopBar
                    .padding(.top, 8)
                    .padding(.horizontal, 16)

                if phase != .revealed {
                    // CLASH-STYLE INTERACTIVE CHEST ARENA (Drop -> Idle Anticipation -> Crack Shake -> Charge Rumble -> Lid Burst + 3D Spinning Mystery Card)
                    clashChestInteractiveStage
                } else {
                    // FINAL REVEAL: Awakened Cat + Unveiled Pixel Relic + Opened Chest + Unified RPG Trophy Plaque
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            openedShowcaseHeader

                            unifiedRPGTrophyPlaque
                                .padding(.horizontal, 16)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .readableContainer()

            // Brief crisp white-gold flash right on the instant the 3D card unveils the dropped item
            if revealFlashOpacity > 0.01 && !reduceMotion {
                ChestTapSparkPalette.palette(for: chestRarity).core
                    .opacity(revealFlashOpacity * 0.28)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .onAppear(perform: configureInitialState)
        .onDisappear {
            animationTask?.cancel()
            animationTask = nil
        }
    }

    // MARK: - Clash-Style Interactive Chest Stage (60fps Procedural Physics)

    private var clashChestInteractiveStage: some View {
        let shouldTick = !reduceMotion && previewFrozenSpinProgress == nil && previewFrozenSparkProgress == nil && previewStoryboardStep == nil

        return TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !shouldTick)) { timeline in
            let now = timeline.date.timeIntervalSinceReferenceDate
            let pose = evaluateChestPose(at: now)
            let seamGlow = evaluateSeamGlow(at: now)
            let spinProgress = evaluateSpinProgress(at: now)

            Button(action: handleInteractiveStageTap) {
                VStack(spacing: 10) {
                    Spacer(minLength: 8)

                    ZStack {
                        // Spinning Mystery Relic Card (?) bursting straight UP out of the opened chest mouth
                        if phase == .revealingCard {
                            let riseEase = 1.0 - pow(1.0 - min(1.0, spinProgress / 0.30), 3.0)
                            let cardY = 20.0 - 148.0 * riseEase
                            let cardFlash = spinProgress > 0.86 ? ((spinProgress - 0.86) / 0.14) : 0.0

                            ClashSpinningMysteryCardView(
                                rarity: chestRarity,
                                spinProgress: spinProgress,
                                flashOpacity: cardFlash
                            )
                            .offset(y: CGFloat(cardY))
                            .allowsHitTesting(false)
                            .zIndex(5)
                        }

                        // Interactive Pixel Chest with full Clash Royale squash/stretch, hop & shake
                        RarityPixelChestView(
                            rarity: chestRarity,
                            stage: stage,
                            size: 162,
                            shakeAngle: pose.angleDegrees,
                            scaleX: pose.scaleX,
                            scaleY: pose.scaleY,
                            offsetX: pose.offsetX,
                            offsetY: pose.offsetY + (phase == .revealingCard ? 54 : 0),
                            seamGlowIntensity: seamGlow
                        )
                        .zIndex(3)

                        // 60fps Rarity Color Sparks radiating from chest lock & mouth
                        ChestTapSparkBurstView(
                            rarity: chestRarity,
                            burstToken: sparkBurstToken,
                            burstTier: sparkBurstTier,
                            previewFrozenProgress: previewFrozenSparkProgress
                        )
                        .frame(width: 340, height: 340)
                        .offset(y: phase == .revealingCard ? 54 : 0)
                        .allowsHitTesting(false)
                        .zIndex(4)
                    }
                    .frame(height: 310)

                    // Bottom Forged Lock Seals & Tap Prompt (hides cleanly during final card spin burst)
                    if phase == .readyClosed || phase == .readyCracked || phase == .dropping {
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
                        .transition(.opacity)
                    } else if phase == .revealingCard {
                        Text(isRussian ? "НАЖМИ, ЧТОБЫ ОТКРЫТЬ СРАЗУ" : "TAP TO REVEAL")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright.opacity(0.75))
                            .tracking(1.3)
                            .padding(.top, 12)
                    }

                    Spacer(minLength: 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isRussian ? "Открыть сундук босса" : "Open boss chest")
        }
    }

    private func evaluateChestPose(at now: TimeInterval) -> ClashChestPose {
        guard !reduceMotion else { return .rest }

        if let step = previewStoryboardStep {
            switch step {
            case 1: return ClashChestMotionCurve.dropTransform(progress: 0.26)
            case 2: return ClashChestMotionCurve.dropTransform(progress: 0.60)
            case 3: return ClashChestMotionCurve.idleAnticipationTransform(time: 0.24, cracked: false)
            case 4: return ClashChestMotionCurve.crackBounceTransform(progress: 0.14)
            case 5: return ClashChestMotionCurve.crackBounceTransform(progress: 0.36)
            case 6: return ClashChestMotionCurve.chargeRumbleTransform(progress: 0.88)
            case 7: return ClashChestMotionCurve.openPopTransform(progress: 0.20)
            case 8: return ClashChestMotionCurve.openPopTransform(progress: 0.72)
            case 9: return .rest
            default: return .rest
            }
        }

        if previewFrozenSpinProgress != nil {
            return ClashChestMotionCurve.openPopTransform(progress: 0.28)
        }
        if previewFrozenSparkProgress != nil && phase == .readyCracked {
            return ClashChestMotionCurve.crackBounceTransform(progress: 0.34)
        }

        switch phase {
        case .dropping:
            let p = (now - phaseStartTime) / 0.72
            return ClashChestMotionCurve.dropTransform(progress: p)

        case .readyClosed:
            return ClashChestMotionCurve.idleAnticipationTransform(time: now - phaseStartTime, cracked: false)

        case .readyCracked:
            if let crackStart = crackAnimStartTime {
                let p = (now - crackStart) / 0.46
                if p < 1.0 {
                    return ClashChestMotionCurve.crackBounceTransform(progress: p)
                }
            }
            return ClashChestMotionCurve.idleAnticipationTransform(time: now - phaseStartTime, cracked: true)

        case .chargingOpen:
            let p = (now - phaseStartTime) / 0.36
            return ClashChestMotionCurve.chargeRumbleTransform(progress: p)

        case .revealingCard:
            if let popStart = openPopStartTime {
                let p = (now - popStart) / 0.48
                if p < 1.0 {
                    return ClashChestMotionCurve.openPopTransform(progress: p)
                }
            }
            return .rest

        case .revealed:
            return .rest
        }
    }

    private func evaluateSeamGlow(at now: TimeInterval) -> Double {
        if let step = previewStoryboardStep {
            switch step {
            case 1, 2, 3: return 0.0
            case 4:       return 0.42
            case 5:       return 0.72
            case 6:       return 0.96
            case 7:       return 1.05
            case 8:       return 0.72
            case 9:       return 0.55
            default:      return 0.28
            }
        }
        if let frozenSpin = previewFrozenSpinProgress {
            return max(0.35, 1.0 - frozenSpin * 0.45)
        }
        if previewFrozenSparkProgress != nil && phase == .readyCracked {
            return 0.72
        }

        switch phase {
        case .dropping, .readyClosed:
            return 0.0
        case .readyCracked:
            let pulse = reduceMotion ? 0.5 : (0.5 + 0.5 * sin((now - phaseStartTime) * 6.0))
            return 0.45 + 0.25 * pulse
        case .chargingOpen:
            let p = max(0.0, min(1.0, (now - phaseStartTime) / 0.36))
            return 0.65 + 0.35 * p
        case .revealingCard:
            let p = max(0.0, min(1.0, (now - phaseStartTime) / 1.15))
            return max(0.30, 1.05 - p * 0.70)
        case .revealed:
            return 0.28
        }
    }

    private func evaluateSpinProgress(at now: TimeInterval) -> Double {
        if let frozen = previewFrozenSpinProgress {
            return max(0.0, min(1.0, frozen))
        }
        guard phase == .revealingCard else { return 0.0 }
        return max(0.0, min(1.0, (now - phaseStartTime) / 1.15))
    }

    // MARK: - Choreography State Machine

    private func configureInitialState() {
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

        let now = Date().timeIntervalSinceReferenceDate

        if let step = previewStoryboardStep {
            switch step {
            case 1, 2:
                tapsCount = 0; stage = .closed; phase = .dropping
            case 3:
                tapsCount = 0; stage = .closed; phase = .readyClosed
            case 4, 5:
                tapsCount = 1; stage = .cracked; phase = .readyCracked
                sparkBurstToken = 1; sparkBurstTier = .tapCrack
            case 6:
                tapsCount = 2; stage = .cracked; phase = .chargingOpen
                sparkBurstToken = 1; sparkBurstTier = .tapCrack
            case 7, 8, 9:
                tapsCount = 2; stage = .open; phase = .revealingCard
                sparkBurstToken = 2; sparkBurstTier = .finalOpen
                if step == 9 { revealFlashOpacity = 0.65 }
            default:
                tapsCount = 2; stage = .open; phase = .revealed
                itemPopped = true; catVisible = true
                sparkBurstToken = 2; sparkBurstTier = .finalOpen
            }
            phaseStartTime = now
            return
        }

        if let frozenSpin = previewFrozenSpinProgress {
            tapsCount = 2
            stage = .open
            phase = .revealingCard
            phaseStartTime = now - frozenSpin * 1.15
            openPopStartTime = now - 0.14
            sparkBurstToken = 2
            sparkBurstTier = .finalOpen
            return
        }

        if initialOpened {
            tapsCount = 2
            stage = .open
            phase = .revealed
            itemPopped = true
            catVisible = true
            if previewFrozenSparkProgress != nil {
                sparkBurstToken = 2
                sparkBurstTier = .finalOpen
            }
            return
        }

        if previewFrozenSparkProgress != nil {
            tapsCount = 1
            stage = .cracked
            phase = .readyCracked
            phaseStartTime = now
            crackAnimStartTime = now - 0.16
            sparkBurstToken = 1
            sparkBurstTier = .tapCrack
            return
        }

        if reduceMotion {
            phase = .readyClosed
            phaseStartTime = now
            return
        }

        // Launch Clash Royale parabolic fly-in arc & heavy landing slam!
        phase = .dropping
        phaseStartTime = now
        animationTask?.cancel()
        animationTask = Task { @MainActor in
            // Heavy landing slam haptic right at t = 0.56 * 0.72s (~400ms)
            try? await Task.sleep(for: .milliseconds(390))
            guard !Task.isCancelled else { return }
            HapticManager.heavy()
            FitRPGAudioEngine.shared.play(.chestDropSlam)
            try? await Task.sleep(for: .milliseconds(330))
            guard !Task.isCancelled else { return }
            if phase == .dropping {
                phase = .readyClosed
                phaseStartTime = Date().timeIntervalSinceReferenceDate
            }
        }
    }

    private func handleInteractiveStageTap() {
        switch phase {
        case .dropping:
            // Allow impatient tap during drop-in to immediately fire Tap 1 crack!
            animationTask?.cancel()
            triggerTapOneCrack()

        case .readyClosed:
            triggerTapOneCrack()

        case .readyCracked:
            triggerTapTwoChargeAndOpen()

        case .chargingOpen:
            // Already bursting open in <0.35s — let the climax hit
            break

        case .revealingCard:
            // Instant skip to final unveiled item & Trophy Plaque (never block impatient input)
            animationTask?.cancel()
            transitionToFinalReveal()

        case .revealed:
            break
        }
    }

    private func triggerTapOneCrack() {
        let now = Date().timeIntervalSinceReferenceDate
        tapsCount = 1
        stage = .cracked
        phase = .readyCracked
        phaseStartTime = now
        crackAnimStartTime = now
        sparkBurstTier = .tapCrack
        sparkBurstToken += 1
        HapticManager.medium()
        FitRPGAudioEngine.shared.play(.chestTapCrack)
    }

    private func triggerTapTwoChargeAndOpen() {
        tapsCount = 2
        animationTask?.cancel()

        if reduceMotion {
            stage = .open
            HapticManager.success()
            transitionToFinalReveal()
            return
        }

        // 1. Escalating Clash-style charge-up squash & high-frequency rumble (360ms)
        phase = .chargingOpen
        phaseStartTime = Date().timeIntervalSinceReferenceDate
        HapticManager.light()
        FitRPGAudioEngine.shared.play(.chestChargeRiser)

        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            HapticManager.medium()

            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            HapticManager.medium()

            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }

            // 2. EXPLOSIVE LID BURST + 34 RARITY SPARKS + 3D SPINNING MYSTERY CARD (?)
            let burstNow = Date().timeIntervalSinceReferenceDate
            stage = .open
            phase = .revealingCard
            phaseStartTime = burstNow
            openPopStartTime = burstNow
            sparkBurstTier = .finalOpen
            sparkBurstToken += 1
            HapticManager.heavy()
            FitRPGAudioEngine.shared.play(.chestBurstOpen)

            // Subtle spin rhythm ticks while card whips around
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled else { return }
            HapticManager.light()
            FitRPGAudioEngine.shared.play(.chestCardSpin)

            try? await Task.sleep(for: .milliseconds(730))
            guard !Task.isCancelled else { return }

            // 3. CLIMAX WHITE-GOLD REVEAL FLASH -> UNVEIL ITEM + AWAKENED CAT + TROPHY PLAQUE!
            transitionToFinalReveal()
        }
    }

    private func transitionToFinalReveal() {
        stage = .open
        HapticManager.success()
        let isHighRarity = (chestRarity == .epic || chestRarity == .legendary || chestRarity == .mythical)
        FitRPGAudioEngine.shared.play(isHighRarity ? .chestRevealEpic : .chestRevealStandard)

        if !reduceMotion {
            revealFlashOpacity = 1.0
            withAnimation(.easeOut(duration: 0.34)) {
                revealFlashOpacity = 0.0
            }
        }

        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.72)) {
            phase = .revealed
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
            withAnimation(reduceMotion ? nil : .spring(response: 0.50, dampingFraction: 0.64)) {
                itemPopped = true
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.78)) {
                catVisible = true
                FitRPGAudioEngine.shared.play(.catPresenterChirp, volumeMultiplier: 0.85)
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

                    Text(chestBannerTitle)
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .tracking(1.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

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
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: "EFE3D3").opacity(0.80))
                    .tracking(1.4)
                    .shadow(color: Color.black.opacity(0.8), radius: 3, y: 1)
            }

            #if DEBUG
            // Compact 1-tap RPG background switcher (cycles all 20 RPG realms in Debug QA)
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
            #endif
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
                            size: 74,
                            seamGlowIntensity: 0.30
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
                    .overlay {
                        // Final-open celebratory sparks erupting right out of the opened chest (overlay prevents 400pt horizontal overflow)
                        ChestTapSparkBurstView(
                            rarity: chestRarity,
                            burstToken: sparkBurstToken,
                            burstTier: sparkBurstTier,
                            previewFrozenProgress: previewFrozenSparkProgress
                        )
                        .frame(width: 220, height: 220)
                        .offset(y: 12)
                        .allowsHitTesting(false)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 208)
    }

    // MARK: - Unified RPG Trophy Plaque (Adaptive Tavern Timber/Moss + Royal Gold Filigree + Sculpted Gold CTA)

    private var unifiedRPGTrophyPlaque: some View {
        VStack(alignment: .leading, spacing: 0) {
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

                if let item = droppedItem {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .center, spacing: 10) {
                            Text(AppLanguageManager.shared.localized(item.name))
                                .font(.system(size: 17, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .layoutPriority(1)

                            Spacer(minLength: 4)

                            Text(localizedSlotTitle(for: item.slot))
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
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        HStack(alignment: .center, spacing: 8) {
                            HStack(spacing: 6) {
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
                            }
                            .layoutPriority(1)

                            Spacer(minLength: 4)

                            if onEquip != nil && canEquipItem(item) {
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
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(didEquip ? Color(hex: "10B981") : Color(hex: "140F06"))
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 44)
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
                                    .contentShape(Rectangle())
                                }
                                .fixedSize(horizontal: true, vertical: false)
                                .buttonStyle(TactileButtonStyle(scale: 0.95, withHaptic: false))
                            }
                        }
                    }
                }

                ornamentalBrassDivider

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

                Button {
                    guard !didDismiss else { return }
                    didDismiss = true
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
}
