import AVFoundation
import Combine
import SwiftUI
import UIKit

// MARK: - Open-RPGFXS Curated Effect Catalog

/// Curated CC0-1.0 attack, skill, heal, and boss elemental VFX codes from `open-RPGFXS`.
enum ORFXEffectCode: String, CaseIterable, Sendable {
    // Archer
    case archerArrow = "ORFX-01-001-03"
    case archerVolley = "ORFX-01-019-03"
    case archerFireArrow = "ORFX-01-025-03"

    // Mage
    case mageFireball = "ORFX-04-001-03"
    case mageLightningBurst = "ORFX-04-007-05"
    case mageChainLightning = "ORFX-04-009-03"

    // Swordsman
    case swordsmanArcSlash = "ORFX-03-004-03"
    case swordsmanFireSlash = "ORFX-03-002-03"
    case swordsmanFireCross = "ORFX-03-010-03"
    case swordsmanCluster = "ORFX-03-005-05"

    // Healer
    case healerPurifyWave = "ORFX-09-003-05"
    case healerHolyCross = "ORFX-07-002-05"

    // Boss Elements & Universal Impacts
    case elementFire = "ORFX-04-008-05"
    case elementIce = "ORFX-04-005-05"
    case elementShadow = "ORFX-03-003-05"
    case elementEarth = "ORFX-02-002-05"
    case elementVolcanic = "ORFX-04-004-05"
    case elementNature = "ORFX-06-002-03"
    case shockwave = "ORFX-09-004-05"

    /// Resolves a curated signature VFX for any hero class + crit variation.
    static func forClass(
        _ characterClass: CharacterClass,
        isCritical: Bool,
        variation: Int = 0
    ) -> ORFXEffectCode {
        let index = abs(variation)
        switch characterClass {
        case .archer:
            if isCritical {
                return index % 2 == 0 ? .archerVolley : .archerFireArrow
            }
            return index % 4 == 3 ? .archerFireArrow : .archerArrow

        case .mage:
            if isCritical {
                return index % 2 == 0 ? .mageChainLightning : .mageLightningBurst
            }
            return .mageFireball

        case .swordsman:
            if isCritical {
                return index % 2 == 0 ? .swordsmanFireCross : .swordsmanCluster
            }
            return index % 2 == 0 ? .swordsmanArcSlash : .swordsmanFireSlash

        case .healer:
            return isCritical ? .healerHolyCross : .healerPurifyWave
        }
    }

    /// Maps boss elements to distinct elemental counter-attack effects.
    static func forBossElement(_ element: RaidBoss.BossElement) -> ORFXEffectCode {
        switch element {
        case .fire: return .elementFire
        case .ice: return .elementIce
        case .shadow: return .elementShadow
        case .dark: return .elementShadow
        case .earth: return .elementEarth
        case .volcanic: return .elementVolcanic
        case .nature: return .elementNature
        }
    }

    /// Maps Dungeon Run wave enemies to escalating elemental counter-attacks.
    static func forDungeonWave(_ wave: Int) -> ORFXEffectCode {
        switch wave {
        case 1: return .elementEarth
        case 2: return .elementIce
        default: return .elementVolcanic
        }
    }

    /// Essential effects to warm up at arena entry for zero-hitch first strikes.
    static func combatWarmupSet(for characterClass: CharacterClass, extra: [ORFXEffectCode] = []) -> [ORFXEffectCode] {
        var set: [ORFXEffectCode] = [
            forClass(characterClass, isCritical: false, variation: 0),
            forClass(characterClass, isCritical: false, variation: 1),
            forClass(characterClass, isCritical: true, variation: 0),
            forClass(characterClass, isCritical: true, variation: 1),
            .shockwave
        ]
        set.append(contentsOf: extra)
        return Array(Set(set))
    }

    var accentColor: Color {
        switch self {
        case .archerArrow, .archerVolley: return Theme.archerColor
        case .archerFireArrow: return Color(red: 1.0, green: 0.56, blue: 0.18)
        case .mageFireball: return Color(red: 1.0, green: 0.42, blue: 0.16)
        case .mageLightningBurst, .mageChainLightning: return Theme.mageColor
        case .swordsmanArcSlash, .swordsmanCluster: return Theme.swordsmanColor
        case .swordsmanFireSlash, .swordsmanFireCross: return Theme.kingdomGoldBright
        case .healerPurifyWave, .healerHolyCross: return Theme.healerColor
        case .elementFire, .elementVolcanic: return Color(red: 1.0, green: 0.36, blue: 0.12)
        case .elementIce: return Color(red: 0.35, green: 0.78, blue: 1.0)
        case .elementShadow: return Color(red: 0.68, green: 0.44, blue: 0.96)
        case .elementEarth: return Theme.kingdomGold
        case .elementNature: return Theme.mossBright
        case .shockwave: return Theme.kingdomGoldBright
        }
    }

    var baseRenderSize: CGFloat {
        switch self {
        case .archerVolley, .mageChainLightning, .healerHolyCross, .elementNature:
            return 240
        case .elementVolcanic, .elementIce, .elementFire, .mageFireball, .mageLightningBurst:
            return 225
        default:
            return 205
        }
    }

    var hasProjectileFlight: Bool {
        switch self {
        case .swordsmanArcSlash, .swordsmanFireSlash, .swordsmanFireCross, .swordsmanCluster, .shockwave:
            return false
        default:
            return true
        }
    }
}

// MARK: - Manifest & Frame Sidecar Models

private struct ORFXManifestRoot: Decodable, Sendable {
    let source: String
    let license: String
    let effects: [String: ORFXEffectManifestSpec]
}

struct ORFXEffectManifestSpec: Decodable, Sendable {
    let code: String
    let pngStem: String
    let frameW: Int
    let frameH: Int
    let totalDurationMs: Double
    let frames: [ORFXFrameSpec]
    let audioRoutes: [ORFXAudioRouteSpec]
}

struct ORFXFrameSpec: Decodable, Sendable {
    let x: Int
    let y: Int
    let w: Int
    let h: Int
    let startMs: Double
    let durationMs: Double
}

struct ORFXAudioRouteSpec: Decodable, Sendable {
    let audioCode: String
    let wavStem: String
    let startMs: Double
    let gain: Double
}

// MARK: - @MainActor Sprite Sheet Cache & Audio Mixer

private final class ORFXFrameCacheBox: NSObject {
    let frames: [UIImage]
    init(_ frames: [UIImage]) {
        self.frames = frames
    }
}

private struct ORFXPreparedAudioBox: @unchecked Sendable {
    let player: AVAudioPlayer
}

private final class ORFXBackgroundAudioLoader: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.fitrpg.orfx.audio", qos: .userInitiated)
    private let wavDataCache: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 4 * 1024 * 1024 // 4 MB ceiling
        return cache
    }()
    private var didConfigureAudioSession = false

    func resetSession() {
        queue.async { [weak self] in
            self?.didConfigureAudioSession = false
        }
    }

    func clearCache() {
        queue.async { [weak self] in
            self?.wavDataCache.removeAllObjects()
            self?.didConfigureAudioSession = false
        }
    }

    func storeCachedWavPairs(_ pairs: [(String, Data)]) {
        guard !pairs.isEmpty else { return }
        queue.async { [weak self] in
            guard let self else { return }
            for (stem, data) in pairs {
                self.wavDataCache.setObject(data as NSData, forKey: stem as NSString, cost: data.count)
            }
        }
    }

    func preparePlayer(stem: String, volume: Float) async -> ORFXPreparedAudioBox? {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                if !self.didConfigureAudioSession {
                    self.didConfigureAudioSession = true
                    try? AVAudioSession.sharedInstance().setCategory(
                        .ambient,
                        mode: .default,
                        options: [.mixWithOthers]
                    )
                    try? AVAudioSession.sharedInstance().setActive(true)
                }

                let data: Data
                if let cached = self.wavDataCache.object(forKey: stem as NSString) {
                    data = cached as Data
                } else if let url = Bundle.main.url(forResource: stem, withExtension: "m4a")
                            ?? Bundle.main.url(forResource: stem, withExtension: "wav"),
                          let loaded = try? Data(contentsOf: url) {
                    self.wavDataCache.setObject(loaded as NSData, forKey: stem as NSString, cost: loaded.count)
                    data = loaded
                } else {
                    continuation.resume(returning: nil)
                    return
                }

                guard let player = try? AVAudioPlayer(data: data) else {
                    continuation.resume(returning: nil)
                    return
                }
                player.volume = volume
                player.enableRate = true
                player.rate = Float.random(in: 0.96...1.04)
                player.prepareToPlay()
                continuation.resume(returning: ORFXPreparedAudioBox(player: player))
            }
        }
    }
}

@MainActor
final class ORFXAssetStore {
    static let shared = ORFXAssetStore()

    /// Maximum concurrent PNG sprite-sheet decodes during warm-up (prevents 3v3 RAM spikes).
    static let maxConcurrentWarmups: Int = 2
    /// Holds a full 3v3 class + element set without eviction thrash (~2–3 MB per effect).
    static let frameCacheCountLimit: Int = 16
    /// Maximum simultaneous AVAudioPlayer instances during intense 3v3 / raid bursts.
    static let maxConcurrentAudioPlayers: Int = 8

    private let specsByCode: [String: ORFXEffectManifestSpec]
    private let frameCache: NSCache<NSString, ORFXFrameCacheBox> = {
        let cache = NSCache<NSString, ORFXFrameCacheBox>()
        cache.countLimit = ORFXAssetStore.frameCacheCountLimit
        cache.totalCostLimit = 48 * 1024 * 1024 // 48 MB ceiling
        return cache
    }()
    private let audioLoader = ORFXBackgroundAudioLoader()
    private var inFlightWarmups: Set<String> = []
    private var pendingWarmupQueue: [ORFXEffectCode] = []
    private var activeWarmupCount: Int = 0
    private var cacheGeneration: UInt64 = 0
    private var activePlayers: [ObjectIdentifier: AVAudioPlayer] = [:]
    private var activePlayerOrder: [ObjectIdentifier] = []
    private var pendingAudioTasks: [UUID: Task<Void, Never>] = [:]
    private var activePlayerReleaseTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    nonisolated(unsafe) private var memoryWarningObserver: NSObjectProtocol?
    nonisolated(unsafe) private var audioResetObserver: NSObjectProtocol?
    nonisolated(unsafe) private var audioInterruptionObserver: NSObjectProtocol?

    private init() {
        if let url = Bundle.main.url(forResource: "orfx_manifest", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(ORFXManifestRoot.self, from: data) {
            self.specsByCode = decoded.effects
        } else {
            self.specsByCode = [:]
        }

        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.clearTransientCaches()
            }
        }
        audioResetObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.audioLoader.resetSession()
                self?.stopAllAudio()
            }
        }
        audioInterruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let typeVal = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeVal) else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.audioLoader.resetSession()
                if type == .began {
                    self.stopAllAudio()
                }
            }
        }
    }

    nonisolated deinit {
        if let obs = memoryWarningObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = audioResetObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = audioInterruptionObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func clearTransientCaches() {
        cacheGeneration &+= 1
        frameCache.removeAllObjects()
        audioLoader.clearCache()
        inFlightWarmups.removeAll()
        pendingWarmupQueue.removeAll()
        stopAllAudio()
    }

    func stopAllAudio() {
        for (_, task) in pendingAudioTasks {
            task.cancel()
        }
        pendingAudioTasks.removeAll()
        for (_, task) in activePlayerReleaseTasks {
            task.cancel()
        }
        activePlayerReleaseTasks.removeAll()
        for (_, player) in activePlayers {
            player.stop()
        }
        activePlayers.removeAll()
        activePlayerOrder.removeAll()
    }

    func spec(for code: ORFXEffectCode) -> ORFXEffectManifestSpec? {
        specsByCode[code.rawValue]
    }

    func playbackDurationSeconds(for code: ORFXEffectCode) -> TimeInterval {
        guard let spec = spec(for: code), spec.totalDurationMs > 0 else { return 0.9 }
        let flightLead: Double = code.hasProjectileFlight ? 0.14 : 0.04
        return min(2.6, (spec.totalDurationMs / 1000.0) + flightLead + 0.18)
    }

    private nonisolated static func decodeDownscaledFrames(
        spec: ORFXEffectManifestSpec,
        maxDim: CGFloat = 192
    ) -> ([UIImage], Int) {
        guard
            let url = Bundle.main.url(forResource: spec.pngStem, withExtension: "png"),
            let sheetImage = UIImage(contentsOfFile: url.path),
            let cgSheet = sheetImage.cgImage
        else {
            return ([], 0)
        }

        var result: [UIImage] = []
        result.reserveCapacity(spec.frames.count)
        var totalBytes = 0

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        format.preferredRange = .standard

        // Hoist renderer outside the per-frame loop so uniform sprite-sheet frames reuse one renderer per effect.
        var cachedRenderer: (size: CGSize, renderer: UIGraphicsImageRenderer)? = nil

        for frame in spec.frames {
            autoreleasepool {
                let cropRect = CGRect(x: frame.x, y: frame.y, width: frame.w, height: frame.h)
                guard let cropped = cgSheet.cropping(to: cropRect) else { return }
                let srcW = CGFloat(cropped.width)
                let srcH = CGFloat(cropped.height)
                guard srcW > 0, srcH > 0 else { return }
                let ratio = min(1.0, maxDim / max(srcW, srcH))
                let dstSize = CGSize(
                    width: max(1, (srcW * ratio).rounded()),
                    height: max(1, (srcH * ratio).rounded())
                )
                let renderer: UIGraphicsImageRenderer
                if let existing = cachedRenderer, existing.size == dstSize {
                    renderer = existing.renderer
                } else {
                    let created = UIGraphicsImageRenderer(size: dstSize, format: format)
                    cachedRenderer = (dstSize, created)
                    renderer = created
                }
                // Re-render into an independent small bitmap so the backing sprite sheet is freed immediately.
                let owned = renderer.image { ctx in
                    ctx.cgContext.interpolationQuality = .none
                    UIImage(cgImage: cropped).draw(in: CGRect(origin: .zero, size: dstSize))
                }
                result.append(owned)
                totalBytes += Int(dstSize.width) * Int(dstSize.height) * 4
            }
        }
        return (result, max(1, totalBytes))
    }

    /// Non-blocking cache-only lookup for SwiftUI `View.body` — never decodes 36 MB PNGs on `@MainActor`.
    func cachedFrames(for code: ORFXEffectCode) -> [UIImage] {
        frameCache.object(forKey: code.rawValue as NSString)?.frames ?? []
    }

    func frames(for code: ORFXEffectCode) -> [UIImage] {
        let key = code.rawValue as NSString
        if let cached = frameCache.object(forKey: key) {
            return cached.frames
        }
        guard let spec = spec(for: code) else { return [] }
        let (decoded, cost) = Self.decodeDownscaledFrames(spec: spec)
        if !decoded.isEmpty {
            frameCache.setObject(ORFXFrameCacheBox(decoded), forKey: key, cost: cost)
        }
        return decoded
    }

    func frameIndex(for code: ORFXEffectCode, elapsedMs: Double) -> Int? {
        guard let spec = spec(for: code), !spec.frames.isEmpty else { return nil }
        guard elapsedMs >= 0, elapsedMs < spec.totalDurationMs else { return nil }

        // Binary search on monotonically increasing startMs for O(log N) frame lookup
        var low = 0
        var high = spec.frames.count - 1
        var matched = 0
        while low <= high {
            let mid = (low + high) / 2
            if spec.frames[mid].startMs <= elapsedMs {
                matched = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return matched
    }

    /// Asynchronously warms up requested effects off the main thread with bounded concurrency (`maxConcurrentWarmups`).
    func warmUp(codes: [ORFXEffectCode]) {
        for code in codes {
            let key = code.rawValue
            if frameCache.object(forKey: key as NSString) != nil || inFlightWarmups.contains(key) {
                continue
            }
            guard spec(for: code) != nil else { continue }
            inFlightWarmups.insert(key)
            pendingWarmupQueue.append(code)
        }
        drainWarmupQueue()
    }

    private func drainWarmupQueue() {
        while activeWarmupCount < Self.maxConcurrentWarmups, !pendingWarmupQueue.isEmpty {
            let code = pendingWarmupQueue.removeFirst()
            let key = code.rawValue
            guard frameCache.object(forKey: key as NSString) == nil,
                  let spec = spec(for: code) else {
                inFlightWarmups.remove(key)
                continue
            }
            activeWarmupCount += 1
            let generation = cacheGeneration
            Task.detached(priority: .userInitiated) {
                let (decoded, cost) = Self.decodeDownscaledFrames(spec: spec)
                var wavPairs: [(String, Data)] = []
                for route in spec.audioRoutes {
                    if let url = Bundle.main.url(forResource: route.wavStem, withExtension: "m4a")
                        ?? Bundle.main.url(forResource: route.wavStem, withExtension: "wav"),
                       let data = try? Data(contentsOf: url) {
                        wavPairs.append((route.wavStem, data))
                    }
                }
                await MainActor.run { [decoded, cost, wavPairs] in
                    let store = ORFXAssetStore.shared
                    store.activeWarmupCount = max(0, store.activeWarmupCount - 1)
                    store.inFlightWarmups.remove(key)
                    // Discard stale decodes that finished after a memory warning / cache clear.
                    guard store.cacheGeneration == generation else {
                        store.drainWarmupQueue()
                        return
                    }
                    if !decoded.isEmpty {
                        store.frameCache.setObject(ORFXFrameCacheBox(decoded), forKey: key as NSString, cost: cost)
                    }
                    store.audioLoader.storeCachedWavPairs(wavPairs)
                    store.drainWarmupQueue()
                }
            }
        }
    }

    func playAudio(for code: ORFXEffectCode, volumeMultiplier: Float = 1.0) {
        let combatGain = FitRPGAudioEngine.shared.effectiveCombatGain
        guard combatGain > 0.001, let spec = spec(for: code), !spec.audioRoutes.isEmpty else { return }
        let generation = cacheGeneration

        for route in spec.audioRoutes {
            let delayMs = max(0, route.startMs)
            let stem = route.wavStem
            let volume = min(1.0, max(0.04, Float(route.gain) * volumeMultiplier * combatGain))
            let taskId = UUID()

            pendingAudioTasks[taskId] = Task { @MainActor [weak self] in
                defer { self?.pendingAudioTasks.removeValue(forKey: taskId) }
                if delayMs >= 8 {
                    try? await Task.sleep(for: .milliseconds(Int(delayMs)))
                }
                guard let self, !Task.isCancelled, self.cacheGeneration == generation else { return }
                await self.triggerSingleWav(stem: stem, volume: volume, generation: generation)
            }
        }
    }

    private func triggerSingleWav(stem: String, volume: Float, generation: UInt64) async {
        guard let box = await audioLoader.preparePlayer(stem: stem, volume: volume) else { return }
        guard !Task.isCancelled, cacheGeneration == generation else { return }
        let player = box.player

        // Evict oldest active player if we hit the simultaneous cap to prevent clipping / channel exhaustion.
        while activePlayers.count >= Self.maxConcurrentAudioPlayers, !activePlayerOrder.isEmpty {
            let oldestKey = activePlayerOrder.removeFirst()
            activePlayerReleaseTasks.removeValue(forKey: oldestKey)?.cancel()
            if let oldest = activePlayers.removeValue(forKey: oldestKey) {
                oldest.stop()
            }
        }

        guard player.play() else { return }

        let key = ObjectIdentifier(player)
        activePlayers[key] = player
        activePlayerOrder.append(key)

        let releaseMs = Int((player.duration * 1000.0) + 180.0)
        activePlayerReleaseTasks[key] = Task { @MainActor [weak self] in
            defer { self?.activePlayerReleaseTasks.removeValue(forKey: key) }
            try? await Task.sleep(for: .milliseconds(max(250, releaseMs)))
            guard !Task.isCancelled else { return }
            self?.activePlayers.removeValue(forKey: key)
            self?.activePlayerOrder.removeAll { $0 == key }
        }
    }
}

// MARK: - Normalized Combat Strike Event Model

struct ORFXCombatStrike: Identifiable, Sendable {
    let id = UUID()
    let effectCode: ORFXEffectCode
    let actorClass: CharacterClass?
    let startUnit: UnitPoint
    let endUnit: UnitPoint
    let isCritical: Bool
    let isIncomingToPlayer: Bool
    let createdAt: Date

    init(
        effectCode: ORFXEffectCode,
        actorClass: CharacterClass? = nil,
        startUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.72),
        endUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.22),
        isCritical: Bool = false,
        isIncomingToPlayer: Bool = false,
        createdAt: Date = Date()
    ) {
        self.effectCode = effectCode
        self.actorClass = actorClass
        self.startUnit = startUnit
        self.endUnit = endUnit
        self.isCritical = isCritical
        self.isIncomingToPlayer = isIncomingToPlayer
        self.createdAt = createdAt
    }

    static func playerStrike(
        characterClass: CharacterClass,
        isCritical: Bool,
        seed: Int,
        startUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.74),
        endUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.21)
    ) -> ORFXCombatStrike {
        let xJitter = Double(((seed * 53) % 16) - 8) / 100.0
        let hitJitter = Double(((seed * 37) % 10) - 5) / 100.0
        let resolvedStart = UnitPoint(x: min(0.85, max(0.15, startUnit.x + xJitter)), y: startUnit.y)
        let resolvedEnd = UnitPoint(x: min(0.85, max(0.15, endUnit.x + hitJitter)), y: endUnit.y)
        return ORFXCombatStrike(
            effectCode: ORFXEffectCode.forClass(characterClass, isCritical: isCritical, variation: seed),
            actorClass: characterClass,
            startUnit: resolvedStart,
            endUnit: resolvedEnd,
            isCritical: isCritical,
            isIncomingToPlayer: false
        )
    }

    static func bossStrike(
        element: RaidBoss.BossElement,
        startUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.20),
        endUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.76)
    ) -> ORFXCombatStrike {
        ORFXCombatStrike(
            effectCode: ORFXEffectCode.forBossElement(element),
            actorClass: nil,
            startUnit: startUnit,
            endUnit: endUnit,
            isCritical: false,
            isIncomingToPlayer: true
        )
    }
}

// MARK: - Shared Combat VFX Feed Controller

/// Owns active strike lifetimes and asset warmup so battle views need zero duplicated timer boilerplate.
@MainActor
final class ORFXStrikeFeed: ObservableObject {
    @Published private(set) var strikes: [ORFXCombatStrike] = []

    nonisolated deinit {}

    func warmUp(for characterClass: CharacterClass, extra: [ORFXEffectCode] = []) {
        let codes = ORFXEffectCode.combatWarmupSet(for: characterClass, extra: extra)
        ORFXAssetStore.shared.warmUp(codes: codes)
    }

    func warmUp(forClasses classes: [CharacterClass], extra: [ORFXEffectCode] = []) {
        var codes: [ORFXEffectCode] = extra
        for cls in Set(classes) {
            codes.append(contentsOf: ORFXEffectCode.combatWarmupSet(for: cls))
        }
        ORFXAssetStore.shared.warmUp(codes: Array(Set(codes)))
    }

    func warmUpAllClassesAndElements() {
        warmUp(forClasses: [.archer, .mage, .swordsman, .healer])
    }

    func fire(_ strike: ORFXCombatStrike) {
        ASCIIBackgroundEventBus.shared.triggerStrike(intensity: strike.isCritical ? 1.4 : 1.0)
        strikes.append(strike)
        // Cap concurrent sprite instances to preserve frame budget on rapid combos
        if strikes.count > 8 {
            strikes.removeFirst(strikes.count - 8)
        }
        let strikeID = strike.id
        let lifetime = ORFXAssetStore.shared.playbackDurationSeconds(for: strike.effectCode)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(lifetime))
            guard !Task.isCancelled else { return }
            self?.strikes.removeAll { $0.id == strikeID }
        }
    }

    func firePlayerAttack(
        characterClass: CharacterClass,
        isCritical: Bool,
        seed: Int,
        startUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.74),
        endUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.21)
    ) {
        fire(ORFXCombatStrike.playerStrike(
            characterClass: characterClass,
            isCritical: isCritical,
            seed: seed,
            startUnit: startUnit,
            endUnit: endUnit
        ))
    }

    func fireBossAttack(
        element: RaidBoss.BossElement,
        startUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.20),
        endUnit: UnitPoint = UnitPoint(x: 0.5, y: 0.76)
    ) {
        fire(ORFXCombatStrike.bossStrike(
            element: element,
            startUnit: startUnit,
            endUnit: endUnit
        ))
    }

    func clear() {
        strikes.removeAll()
    }
}

// MARK: - Multi-Stage Projectile + Sprite Sheet VFX Overlay

struct ORFXCombatOverlay: View {
    let strikes: [ORFXCombatStrike]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(strikes) { strike in
                    ORFXStrikeView(
                        effectCode: strike.effectCode,
                        actorClass: strike.actorClass,
                        startPoint: CGPoint(
                            x: strike.startUnit.x * geo.size.width,
                            y: strike.startUnit.y * geo.size.height
                        ),
                        endPoint: CGPoint(
                            x: strike.endUnit.x * geo.size.width,
                            y: strike.endUnit.y * geo.size.height
                        ),
                        isCritical: strike.isCritical,
                        isIncomingToPlayer: strike.isIncomingToPlayer,
                        createdAt: strike.createdAt
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

struct ORFXStrikeView: View {
    let effectCode: ORFXEffectCode
    let actorClass: CharacterClass?
    let startPoint: CGPoint
    let endPoint: CGPoint
    let isCritical: Bool
    let isIncomingToPlayer: Bool
    let createdAt: Date

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flightProgress: CGFloat = 0.0
    @State private var impactHaloScale: CGFloat = 0.45
    @State private var impactHaloOpacity: Double = 0.0
    @State private var reducedMotionOpacity: Double = 0.0
    @State private var didPlayAudio = false

    private var accentColor: Color {
        actorClass?.themeColor ?? effectCode.accentColor
    }

    private var flightLeadMs: Double {
        if reduceMotion || !effectCode.hasProjectileFlight { return 0.0 }
        return 135.0
    }

    var body: some View {
        let dx = endPoint.x - startPoint.x
        let dy = endPoint.y - startPoint.y
        let angleDegrees = atan2(dy, dx) * 180 / .pi + 90
        let renderSize = min(effectCode.baseRenderSize * (isCritical ? 1.24 : 1.0), 210)

        Group {
            if reduceMotion {
                let frames = ORFXAssetStore.shared.cachedFrames(for: effectCode)
                ZStack {
                    if impactHaloOpacity > 0.01 {
                        Circle()
                            .stroke(
                                (isCritical ? Theme.kingdomGoldBright : effectCode.accentColor).opacity(0.75),
                                lineWidth: isCritical ? 3.0 : 2.0
                            )
                            .frame(width: renderSize * 0.62, height: renderSize * 0.62)
                            .opacity(impactHaloOpacity)
                            .position(endPoint)
                    }
                    if !frames.isEmpty {
                        let peakFrame = frames[frames.count / 2]
                        Image(uiImage: peakFrame)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .frame(width: renderSize, height: renderSize)
                            .shadow(color: effectCode.accentColor.opacity(isCritical ? 0.55 : 0.32), radius: isCritical ? 10 : 6)
                            .opacity(reducedMotionOpacity)
                            .position(endPoint)
                    }
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                    let frames = ORFXAssetStore.shared.cachedFrames(for: effectCode)
                    let elapsedMs = max(0.0, timeline.date.timeIntervalSince(createdAt) * 1000.0)
                    let spriteElapsedMs = elapsedMs - flightLeadMs
                    let frameIdx = ORFXAssetStore.shared.frameIndex(for: effectCode, elapsedMs: spriteElapsedMs)

                    ZStack {
                        // Phase 1: Crisp directional projectile streak before detonation
                        if effectCode.hasProjectileFlight && flightProgress < 0.98 {
                            let curX = startPoint.x + dx * flightProgress
                            let curY = startPoint.y + dy * flightProgress
                            ORFXProjectileTrail(
                                actorClass: actorClass,
                                accentColor: isIncomingToPlayer ? effectCode.accentColor : accentColor,
                                isCritical: isCritical,
                                isIncomingToPlayer: isIncomingToPlayer
                            )
                            .rotationEffect(.degrees(angleDegrees))
                            .position(x: curX, y: curY)
                            .opacity(Double(max(0, 1.0 - max(0, (flightProgress - 0.72) / 0.26))))
                        }

                        // Luminous impact shockwave halo at target (visible especially on Crits & Boss Strikes)
                        if impactHaloOpacity > 0.01 {
                            ZStack {
                                Circle()
                                    .stroke(
                                        (isCritical ? Theme.kingdomGoldBright : effectCode.accentColor).opacity(0.85),
                                        lineWidth: isCritical ? 3.5 : 2.2
                                    )
                                    .frame(width: renderSize * 0.56, height: renderSize * 0.56)

                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [
                                                effectCode.accentColor.opacity(isCritical ? 0.36 : 0.22),
                                                .clear
                                            ],
                                            center: .center,
                                            startRadius: 4,
                                            endRadius: renderSize * 0.42
                                        )
                                    )
                                    .frame(width: renderSize * 0.84, height: renderSize * 0.84)
                            }
                            .scaleEffect(impactHaloScale)
                            .opacity(impactHaloOpacity)
                            .position(endPoint)
                        }

                        // Phase 2: Authoritative Open-RPGFXS transparent sprite frame playback
                        if let frameIdx, frames.indices.contains(frameIdx) {
                            Image(uiImage: frames[frameIdx])
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: renderSize, height: renderSize)
                                .shadow(color: effectCode.accentColor.opacity(isCritical ? 0.65 : 0.38), radius: isCritical ? 14 : 8)
                                .position(endPoint)
                        }
                    }
                }
            }
        }
        .onAppear {
            if ORFXAssetStore.shared.cachedFrames(for: effectCode).isEmpty {
                ORFXAssetStore.shared.warmUp(codes: [effectCode])
            }
            if !didPlayAudio {
                didPlayAudio = true
                ORFXAssetStore.shared.playAudio(for: effectCode, volumeMultiplier: isCritical ? 1.0 : 0.86)
            }

            if reduceMotion {
                flightProgress = 1.0
                impactHaloScale = 1.0
                reducedMotionOpacity = 0.92
                triggerImpactHalo(delayMs: 0)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(220))
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeOut(duration: 0.28)) {
                        reducedMotionOpacity = 0.0
                    }
                }
            } else if !effectCode.hasProjectileFlight {
                flightProgress = 1.0
                triggerImpactHalo(delayMs: 0)
            } else {
                withAnimation(.easeOut(duration: flightLeadMs / 1000.0)) {
                    flightProgress = 1.0
                }
                triggerImpactHalo(delayMs: Int(flightLeadMs))
            }
        }
        .allowsHitTesting(false)
    }

    private func triggerImpactHalo(delayMs: Int) {
        Task { @MainActor in
            if delayMs > 0 {
                try? await Task.sleep(for: .milliseconds(delayMs))
            }
            guard !Task.isCancelled else { return }
            impactHaloOpacity = isCritical ? 0.95 : 0.7
            if reduceMotion {
                // Skip scale animation under Reduce Motion; fade opacity gently only.
                impactHaloScale = 1.0
                withAnimation(.easeOut(duration: 0.28)) {
                    impactHaloOpacity = 0.0
                }
            } else {
                withAnimation(.easeOut(duration: 0.36)) {
                    impactHaloScale = isCritical ? 1.38 : 1.12
                    impactHaloOpacity = 0.0
                }
            }
        }
    }
}

private struct ORFXProjectileTrail: View {
    let actorClass: CharacterClass?
    let accentColor: Color
    let isCritical: Bool
    let isIncomingToPlayer: Bool

    var body: some View {
        switch actorClass {
        case .archer:
            ArrowProjectileShape()
                .fill(
                    LinearGradient(
                        colors: [.white, accentColor, Theme.kingdomGoldBright],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: isCritical ? 18 : 13, height: isCritical ? 50 : 40)
                .shadow(color: accentColor.opacity(0.75), radius: 8)

        case .mage:
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [.white, accentColor, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: isCritical ? 16 : 12, height: isCritical ? 54 : 42)
                .shadow(color: accentColor.opacity(0.85), radius: 10)

        case .healer:
            ZStack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [.white, Theme.healerColor, .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 10, height: 42)
                Image(systemName: "sparkle")
                    .font(.system(size: isCritical ? 22 : 16, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(y: -14)
            }
            .shadow(color: Theme.healerColor.opacity(0.8), radius: 8)

        case .swordsman:
            EmptyView()

        case nil:
            // Boss or elemental incoming projectile spear
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [.white, accentColor, .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: isIncomingToPlayer ? 15 : 12, height: isIncomingToPlayer ? 52 : 40)
                .shadow(color: accentColor.opacity(0.9), radius: 10)
        }
    }
}

// MARK: - Backwards-Compatible Spell Effect Wrapper (Used by CameraTracking & DungeonRun)

struct CombatSpellEffect: Identifiable, Sendable {
    let id = UUID()
    let type: CharacterClass
    let startPoint: CGPoint
    let endPoint: CGPoint
    let isCritical: Bool
    let variation: Int
    let createdAt: Date

    init(
        type: CharacterClass,
        startPoint: CGPoint,
        endPoint: CGPoint,
        isCritical: Bool = false,
        variation: Int = 0,
        createdAt: Date = Date()
    ) {
        self.type = type
        self.startPoint = startPoint
        self.endPoint = endPoint
        self.isCritical = isCritical
        self.variation = variation
        self.createdAt = createdAt
    }
}

struct SpellEffectView: View {
    let effect: CombatSpellEffect

    var body: some View {
        ORFXStrikeView(
            effectCode: ORFXEffectCode.forClass(effect.type, isCritical: effect.isCritical, variation: effect.variation),
            actorClass: effect.type,
            startPoint: effect.startPoint,
            endPoint: effect.endPoint,
            isCritical: effect.isCritical,
            isIncomingToPlayer: false,
            createdAt: effect.createdAt
        )
        .allowsHitTesting(false)
    }
}
