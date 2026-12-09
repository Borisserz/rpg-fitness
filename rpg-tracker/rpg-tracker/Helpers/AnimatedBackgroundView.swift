import AVFoundation
import Combine
import SwiftUI
#if canImport(CoreMotion)
import CoreMotion
#endif
#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#elseif canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
#endif

enum BackgroundType: String, Codable, Sendable {
    case general = "rpg_bg_wilderness"
    case village = "bg_village"
    case castle = "bg_castle"
    case forest = "bg_green_forest"
    case mountain = "bg_valley_mountains"

    // Tab & Screen Specific DND/RPG Environs
    case tavern = "bg_tavern"
    case arena = "bg_arena"
    case trainingRuins = "bg_training_ruins"
    case clanHall = "bg_clan_hall"
    case shop = "bg_shop"
}

// MARK: - ASCII Magic Backdrop Modes & Looks (ascii-magic.com / ascii-magic-art)

enum ASCIIBackgroundMode: String, CaseIterable, Identifiable, Sendable {
    case classic = "classic"
    case hybrid = "hybrid"
    case livingASCII = "living_ascii"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Living"
        case .hybrid: return "Hybrid"
        case .livingASCII: return "ASCII"
        }
    }
}

extension BackgroundType {
    var shaderBiomeId: Int {
        switch self {
        case .tavern: return 0
        case .trainingRuins, .forest: return 1
        case .shop: return 2
        case .arena: return 3
        case .clanHall, .castle: return 4
        case .general, .mountain, .village: return 5
        }
    }

    /// Resolves sharp high-resolution artwork assets (upgrading blurry legacy thumbnails to matching 1024px+ paintings while preserving rawValue keys for JSON telemetry/tests).
    var artworkAssetName: String {
        switch self {
        case .mountain: return "rpg_bg_wilderness"
        case .castle:   return "bg_clan_hall"
        case .village:  return "bg_tavern"
        default:        return rawValue
        }
    }
}

enum ASCIIBackgroundLook: String, CaseIterable, Identifiable, Sendable {
    case ascii = "ascii"
    case cashmere = "cashmere"
    case dots = "dots"
    case binary = "binary"
    case runic = "runic"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ascii: return "ASCII"
        case .cashmere: return "Cashmere"
        case .dots: return "Dots"
        case .binary: return "Binary"
        case .runic: return "Runic"
        }
    }

    nonisolated func remap(character ch: Swift.Character) -> String {
        guard ch != " " else { return " " }
        switch self {
        case .ascii, .cashmere:
            return String(ch)
        case .dots:
            switch ch {
            case ".": return "⠁"
            case ",": return "⠂"
            case ":": return "⠃"
            case "+": return "⠇"
            case "*": return "⠏"
            case "o": return "⠟"
            case "x", "O": return "⠿"
            case "#": return "⣿"
            default: return "⠏"
            }
        case .binary:
            switch ch {
            case ".", ",": return "·"
            case ":", "+": return "0"
            case "*", "o", "x", "O", "#": return "1"
            default: return "0"
            }
        case .runic:
            switch ch {
            case ".": return "·"
            case ",": return ":"
            case ":": return "×"
            case "+": return "+"
            case "*": return "ᚦ"
            case "o": return "ᚱ"
            case "x", "O": return "◈"
            case "#": return "ᛟ"
            default: return "✦"
            }
        }
    }

    var pulseGlyphs: [String] {
        switch self {
        case .ascii, .cashmere: return ["*", "+", ":", "·", "x", "#"]
        case .dots: return ["⣿", "⠿", "⠟", "⠏", "⠇", "⠃"]
        case .binary: return ["1", "0", "1", "·", "0", "1"]
        case .runic: return ["✦", "◈", "ᛟ", "ᚱ", "+", "·"]
        }
    }
}

// MARK: - Reactive Gameplay & Gyroscope Backdrop Telemetry

enum ASCIIBackgroundMood: Sendable, Equatable {
    case idle
    case lowHealth
    case victory
}

enum BackgroundBurstKind: Sendable, Equatable {
    case strike
    case celebration
    case windGust
    case forgeHammer
}

/// Event bus allowing combat VFX (`ORFXStrikeFeed`), quests, and workouts to ripple through living RPG scenes.
@MainActor
final class ASCIIBackgroundEventBus: ObservableObject {
    static let shared = ASCIIBackgroundEventBus()

    @Published var lastStrikeTimestamp: TimeInterval = 0
    @Published var strikeIntensity: Double = 1.0
    @Published var burstTimestamp: TimeInterval = 0
    @Published var burstKind: BackgroundBurstKind = .strike
    @Published var burstIntensity: Double = 1.0
    @Published var activeMood: ASCIIBackgroundMood = .idle
    @Published private(set) var isSuspendedForCamera: Bool = false
    private var activeCameraCount: Int = 0

    nonisolated deinit {}
    private init() {}

    func triggerStrike(intensity: Double = 1.0) {
        let now = Date().timeIntervalSinceReferenceDate
        let clamped = max(0.6, min(2.0, intensity))
        lastStrikeTimestamp = now
        strikeIntensity = clamped
        burstTimestamp = now
        burstKind = .strike
        burstIntensity = clamped
    }

    func triggerBurst(_ kind: BackgroundBurstKind, intensity: Double = 1.2) {
        let now = Date().timeIntervalSinceReferenceDate
        let clamped = max(0.6, min(2.0, intensity))
        burstTimestamp = now
        burstKind = kind
        burstIntensity = clamped
        if kind == .strike {
            lastStrikeTimestamp = now
            strikeIntensity = clamped
        }
    }

    func setCameraActive(_ active: Bool) {
        if active {
            activeCameraCount += 1
        } else {
            activeCameraCount = max(0, activeCameraCount - 1)
        }
        let suspended = activeCameraCount > 0
        if isSuspendedForCamera != suspended {
            isSuspendedForCamera = suspended
        }
    }
}

/// Shared CoreMotion gyroscope tilt coordinator — Apple recommends a single CMMotionManager app-wide.
@MainActor
private final class MotionParallaxTracker: ObservableObject {
    static let shared = MotionParallaxTracker()

    @Published private(set) var offset: CGSize = .zero

    #if canImport(CoreMotion)
    nonisolated(unsafe) private let motionManager = CMMotionManager()
    #endif
    private var activeSubscribers: Int = 0
    private var isRunning = false

    private init() {}

    nonisolated deinit {
        #if canImport(CoreMotion)
        motionManager.stopDeviceMotionUpdates()
        #endif
    }

    func registerActive() {
        activeSubscribers += 1
        updateRunningState()
    }

    func unregisterActive() {
        activeSubscribers = max(0, activeSubscribers - 1)
        updateRunningState()
    }

    private func updateRunningState() {
        let shouldRun = activeSubscribers > 0
        #if canImport(CoreMotion)
        guard shouldRun else {
            if isRunning {
                motionManager.stopDeviceMotionUpdates()
                isRunning = false
                offset = .zero
            }
            return
        }
        guard !isRunning, motionManager.isDeviceMotionAvailable else { return }
        isRunning = true
        motionManager.deviceMotionUpdateInterval = 1.0 / 15.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let attitude = data?.attitude else { return }
            let dx = max(-7.0, min(7.0, attitude.roll * 12.0))
            let dy = max(-6.0, min(6.0, (attitude.pitch - 0.55) * 10.0))
            self.offset = CGSize(width: dx, height: dy)
        }
        #else
        if !shouldRun { offset = .zero }
        #endif
    }
}

/// Memory-bounded render budget for digitized ASCII backgrounds (1 static frame when paused/static).
struct ASCIIBackgroundRenderSpec: Equatable, Sendable {
    let frameCount: Int
    let renderScale: CGFloat

    static func forMode(animated: Bool) -> ASCIIBackgroundRenderSpec {
        ASCIIBackgroundRenderSpec(
            frameCount: animated ? 10 : 1,
            renderScale: animated ? 0.85 : 1.0
        )
    }
}

// MARK: - Digitized ASCII Scene Models (Zero Per-Frame Allocation)

private nonisolated struct ASCIIPackPayload: Decodable, Sendable {
    let version: Int
    let scenes: [String: ASCIIRawScene]
}

private nonisolated struct ASCIIRawScene: Decodable, Sendable {
    let cols: Int
    let rows: Int
    let glyphs: [String]
    let colors: [String]
    let hotspots: [[Int]]
}

private struct ASCIIRGB: Sendable {
    let r: CGFloat
    let g: CGFloat
    let b: CGFloat
}

private struct ASCIIHotspot: Sendable {
    let x: Int
    let y: Int
    let normX: CGFloat
    let normY: CGFloat
    let intensity: Double
    let baseChar: Swift.Character
    let color: Color
    let phase: Double
}

private struct DecodedASCIIScene: Sendable {
    let cols: Int
    let rows: Int
    let glyphRows: [[Swift.Character]]
    let rgbRows: [[ASCIIRGB]]
    let hotspots: [ASCIIHotspot]
}

// MARK: - Static Seed, JSON & Texture Caches

private struct AmbientSeed {
    let index: Int
    let startX: CGFloat
    let phase: Double
    let cycleDuration: Double
    let swayAmplitude: CGFloat
    let swayFrequency: Double
    let size: CGSize
    let primaryColor: Color
    let secondaryColor: Color
    let glowOpacity: Double
    let baseOpacity: Double
    let kind: ParticleKind

    enum ParticleKind {
        case ember
        case spore
        case leaf
        case sparkle
        case dustMote
        case snowAsh
    }
}

private struct StarSeed {
    let x: CGFloat
    let y: CGFloat
    let size: CGFloat
    let phase: Double
    let speed: Double
}

private nonisolated enum WarpKind: Sendable {
    case chromaticFlame(risePx: Float, turbulencePx: Float, magicCool: Bool)
    case fluidWaterfall(flowPx: Float, ripplePx: Float)
    case windFoliage(swayPx: Float, anchorTop: Bool, greenGate: Bool)
    case clothBanner(swayPx: Float, poleLeft: Bool)
    case characterLife(gesture: CharacterGestureKind, anchorY: Float, dxAmp: Float, dyAmp: Float)
}

private nonisolated enum CharacterGestureKind: Sendable {
    case gentleBreath
    case mugToast
    case mapNod
    case headNod
    case combatSpar
    case hammerStrike
}

private nonisolated struct LivingPatchSpec: Sendable {
    let normRect: CGRect
    let kind: WarpKind
    let phase: Double
    let loopDuration: TimeInterval
    let frameCount: Int

    nonisolated init(
        normRect: CGRect,
        kind: WarpKind,
        phase: Double = 0.0,
        loopDuration: TimeInterval = 4.0,
        frameCount: Int = 24
    ) {
        self.normRect = normRect
        self.kind = kind
        self.phase = phase
        self.loopDuration = loopDuration
        self.frameCount = frameCount
    }
}

private nonisolated final class LivingPatch: Identifiable, @unchecked Sendable {
    let id: Int
    let frames: [CGImage]
    let normRect: CGRect
    let loopDuration: TimeInterval
    let phase: Double

    nonisolated init(id: Int, frames: [CGImage], normRect: CGRect, loopDuration: TimeInterval, phase: Double) {
        self.id = id
        self.frames = frames
        self.normRect = normRect
        self.loopDuration = loopDuration
        self.phase = phase
    }
}

private nonisolated final class ProceduralVFXAtlasBox: NSObject, @unchecked Sendable {
    let warmFireFrames: [CGImage]
    let magicFireFrames: [CGImage]
    let causticFrames: [CGImage]

    nonisolated init(warmFireFrames: [CGImage], magicFireFrames: [CGImage], causticFrames: [CGImage]) {
        self.warmFireFrames = warmFireFrames
        self.magicFireFrames = magicFireFrames
        self.causticFrames = causticFrames
    }
}

private nonisolated final class LivingSceneBundleBox: NSObject, @unchecked Sendable {
    let baseImage: PlatformImage
    let patches: [LivingPatch]

    nonisolated init(baseImage: PlatformImage, patches: [LivingPatch]) {
        self.baseImage = baseImage
        self.patches = patches
    }
}

private struct ASCIITextureKey: Hashable, Sendable {
    let type: BackgroundType
    let look: ASCIIBackgroundLook
    let animated: Bool

    var cacheKey: NSString {
        "\(type.rawValue)|\(look.rawValue)|\(animated ? 1 : 0)" as NSString
    }
}

private final class ASCIIClipCacheBox: NSObject {
    let frames: [PlatformImage]
    init(_ frames: [PlatformImage]) {
        self.frames = frames
    }
}

@MainActor
private final class BackgroundAssetCache: ObservableObject {
    static let shared = BackgroundAssetCache()

    static let stars: [StarSeed] = {
        (0..<36).map { i in
            let rx = ((i * 29) + 17) % 98 + 1
            let ry = ((i * 43) + 7) % 96 + 2
            return StarSeed(
                x: CGFloat(rx) / 100.0,
                y: CGFloat(ry) / 100.0,
                size: 1.2 + CGFloat(i % 4) * 0.45,
                phase: Double(i) * 0.85,
                speed: 1.3 + Double(i % 5) * 0.45
            )
        }
    }()

    @Published private(set) var decodedScenes: [String: DecodedASCIIScene] = [:]
    @Published private(set) var clipRevision: Int = 0
    @Published private(set) var livingRevision: Int = 0
    @Published private(set) var vfxRevision: Int = 0

    private let asciiClipCache: NSCache<NSString, ASCIIClipCacheBox> = {
        let cache = NSCache<NSString, ASCIIClipCacheBox>()
        cache.countLimit = 3
        cache.totalCostLimit = 48 * 1024 * 1024 // 48 MB ceiling so 2-3 tabs stay cached without thrashing
        return cache
    }()
    private let livingBundleCache: NSCache<NSString, LivingSceneBundleBox> = {
        let cache = NSCache<NSString, LivingSceneBundleBox>()
        cache.countLimit = 2
        cache.totalCostLimit = 36 * 1024 * 1024
        return cache
    }()
    private var proceduralVFXAtlas: ProceduralVFXAtlasBox?
    private var isBuildingVFXAtlas = false
    private var particleCache: [BackgroundType: [AmbientSeed]] = [:]
    private let imageCache: NSCache<NSString, PlatformImage> = {
        let cache = NSCache<NSString, PlatformImage>()
        cache.countLimit = 12
        return cache
    }()
    private var isLoadingScenes = false
    private var pendingClips = Set<ASCIITextureKey>()
    private var cacheGeneration: UInt64 = 0
    private var pendingPatches = Set<BackgroundType>()
    nonisolated(unsafe) private var memoryWarningObserver: NSObjectProtocol?

    private init() {
        #if canImport(UIKit)
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                // Evict cached animated bitmaps and bump generation so in-flight
                // detached renders do not repopulate the cache right after a memory warning.
                self.cacheGeneration &+= 1
                self.asciiClipCache.removeAllObjects()
                self.livingBundleCache.removeAllObjects()
                self.proceduralVFXAtlas = nil
                self.isBuildingVFXAtlas = false
                self.pendingClips.removeAll()
                self.pendingPatches.removeAll()
            }
        }
        #endif
    }

    nonisolated deinit {
        if let observer = memoryWarningObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func particles(for type: BackgroundType) -> [AmbientSeed] {
        if let cached = particleCache[type] {
            return cached
        }
        let generated = Self.makeParticles(for: type)
        particleCache[type] = generated
        return generated
    }

    func image(named name: String) -> PlatformImage? {
        let key = name as NSString
        if let cached = imageCache.object(forKey: key) {
            return cached
        }
        if let loaded = loadBundledImage(named: name) {
            imageCache.setObject(loaded, forKey: key)
            return loaded
        }
        return nil
    }

    func vfxAtlas() -> ProceduralVFXAtlasBox? {
        if let atlas = proceduralVFXAtlas {
            return atlas
        }
        guard !isBuildingVFXAtlas else { return nil }
        isBuildingVFXAtlas = true
        Task.detached(priority: .utility) {
            let built = Self.buildProceduralVFXAtlas()
            await MainActor.run {
                let cache = BackgroundAssetCache.shared
                cache.isBuildingVFXAtlas = false
                cache.proceduralVFXAtlas = built
                cache.vfxRevision &+= 1
            }
        }
        return nil
    }

    func livingBundle(for type: BackgroundType, sourceImage: PlatformImage) -> LivingSceneBundleBox? {
        let key = type.rawValue as NSString
        if let cached = livingBundleCache.object(forKey: key) {
            return cached
        }
        guard !pendingPatches.contains(type) else { return nil }
        pendingPatches.insert(type)

        let specs = Self.patchSpecs(for: type)
        guard !specs.isEmpty else {
            let plain = LivingSceneBundleBox(baseImage: sourceImage, patches: [])
            livingBundleCache.setObject(plain, forKey: key, cost: 1)
            pendingPatches.remove(type)
            return plain
        }

        Task.detached(priority: .utility) {
            let (built, costBytes) = Self.buildLivingSceneBundle(from: sourceImage, specs: specs)
            await MainActor.run {
                let cache = BackgroundAssetCache.shared
                cache.pendingPatches.remove(type)
                cache.livingBundleCache.setObject(built, forKey: key, cost: costBytes)
                cache.livingRevision &+= 1
            }
        }
        return nil
    }

    private nonisolated static func patchSpecs(for type: BackgroundType) -> [LivingPatchSpec] {
        switch type {
        case .tavern, .village:
            return [
                // Calibrated to bg_tavern_grid: articulated seated party breathing, cheering & studying map while chairs stay locked
                LivingPatchSpec(normRect: CGRect(x: 0.240, y: 0.485, width: 0.165, height: 0.205), kind: .characterLife(gesture: .mugToast, anchorY: 0.88, dxAmp: 5.5, dyAmp: 7.5), phase: 0.0, loopDuration: 4.4),
                LivingPatchSpec(normRect: CGRect(x: 0.388, y: 0.490, width: 0.148, height: 0.175), kind: .characterLife(gesture: .headNod, anchorY: 0.85, dxAmp: 4.0, dyAmp: 5.8), phase: 1.2, loopDuration: 4.2),
                LivingPatchSpec(normRect: CGRect(x: 0.542, y: 0.490, width: 0.140, height: 0.175), kind: .characterLife(gesture: .headNod, anchorY: 0.85, dxAmp: 3.8, dyAmp: 5.5), phase: 2.5, loopDuration: 4.8),
                LivingPatchSpec(normRect: CGRect(x: 0.648, y: 0.495, width: 0.168, height: 0.200), kind: .characterLife(gesture: .mapNod, anchorY: 0.85, dxAmp: 4.8, dyAmp: 6.6), phase: 0.7, loopDuration: 4.6),
                // Stone hearth chromatic fire & table candle (bricks/wood stay locked)
                LivingPatchSpec(normRect: CGRect(x: 0.855, y: 0.490, width: 0.140, height: 0.175), kind: .chromaticFlame(risePx: 11.0, turbulencePx: 6.5, magicCool: false), phase: 0.2, loopDuration: 2.2),
                LivingPatchSpec(normRect: CGRect(x: 0.482, y: 0.605, width: 0.058, height: 0.080), kind: .chromaticFlame(risePx: 5.5, turbulencePx: 3.0, magicCool: false), phase: 1.4, loopDuration: 2.0)
            ]

        case .arena:
            return [
                // Real painted foreground flames strictly inside chromatic flame mask (stone braziers rock-solid!)
                LivingPatchSpec(normRect: CGRect(x: 0.220, y: 0.675, width: 0.118, height: 0.120), kind: .chromaticFlame(risePx: 11.0, turbulencePx: 6.5, magicCool: false), phase: 0.0, loopDuration: 2.0),
                LivingPatchSpec(normRect: CGRect(x: 0.735, y: 0.670, width: 0.118, height: 0.125), kind: .chromaticFlame(risePx: 11.0, turbulencePx: 6.5, magicCool: false), phase: 1.0, loopDuration: 2.0),
                // Coliseum sword & mace duelists with grounded feet sparring in counter-phase (3.0s)
                LivingPatchSpec(normRect: CGRect(x: 0.422, y: 0.635, width: 0.102, height: 0.135), kind: .characterLife(gesture: .combatSpar, anchorY: 0.83, dxAmp: 6.5, dyAmp: 5.5), phase: 0.0, loopDuration: 3.0),
                LivingPatchSpec(normRect: CGRect(x: 0.518, y: 0.640, width: 0.102, height: 0.135), kind: .characterLife(gesture: .combatSpar, anchorY: 0.83, dxAmp: 6.5, dyAmp: 5.5), phase: 1.5, loopDuration: 3.0),
                // Battlements banners pinned at pole edges rippling smoothly in sunset wind
                LivingPatchSpec(normRect: CGRect(x: 0.300, y: 0.175, width: 0.110, height: 0.080), kind: .clothBanner(swayPx: 6.5, poleLeft: true), phase: 0.4, loopDuration: 2.8),
                LivingPatchSpec(normRect: CGRect(x: 0.402, y: 0.215, width: 0.140, height: 0.072), kind: .clothBanner(swayPx: 6.0, poleLeft: true), phase: 1.6, loopDuration: 2.8)
            ]

        case .trainingRuins, .forest:
            return [
                // Cascading turquoise waterfall + shimmering pool caustics (wet mossy rocks rock-solid!)
                LivingPatchSpec(normRect: CGRect(x: 0.805, y: 0.425, width: 0.092, height: 0.230), kind: .fluidWaterfall(flowPx: 26.0, ripplePx: 4.2), phase: 0.0, loopDuration: 2.2),
                LivingPatchSpec(normRect: CGRect(x: 0.665, y: 0.635, width: 0.295, height: 0.215), kind: .fluidWaterfall(flowPx: 9.0, ripplePx: 5.8), phase: 0.5, loopDuration: 3.4),
                // Grounded crouching swordmaster breathing calmly
                LivingPatchSpec(normRect: CGRect(x: 0.432, y: 0.585, width: 0.115, height: 0.120), kind: .characterLife(gesture: .gentleBreath, anchorY: 0.80, dxAmp: 2.8, dyAmp: 5.2), phase: 0.8, loopDuration: 4.0),
                // Root-pinned hanging moss vines, canopy & painted grass swaying smoothly in laminar forest breeze
                LivingPatchSpec(normRect: CGRect(x: 0.788, y: 0.045, width: 0.098, height: 0.175), kind: .windFoliage(swayPx: 10.0, anchorTop: true, greenGate: true), phase: 0.2, loopDuration: 4.2),
                LivingPatchSpec(normRect: CGRect(x: 0.295, y: 0.290, width: 0.145, height: 0.150), kind: .windFoliage(swayPx: 8.5, anchorTop: false, greenGate: true), phase: 1.7, loopDuration: 4.2),
                LivingPatchSpec(normRect: CGRect(x: 0.500, y: 0.835, width: 0.480, height: 0.160), kind: .windFoliage(swayPx: 9.5, anchorTop: false, greenGate: true), phase: 2.6, loopDuration: 4.2)
            ]

        case .shop:
            return [
                // Blacksmith hammer raise & anvil strike synced strictly with Forge spark period (3.3s)
                LivingPatchSpec(normRect: CGRect(x: 0.542, y: 0.312, width: 0.105, height: 0.135), kind: .characterLife(gesture: .hammerStrike, anchorY: 0.80, dxAmp: 6.5, dyAmp: 9.5), phase: 0.0, loopDuration: 3.3),
                // Fiery blacksmith forge & wall torches calibrated to bg_shop_grid
                LivingPatchSpec(normRect: CGRect(x: 0.632, y: 0.352, width: 0.105, height: 0.102), kind: .chromaticFlame(risePx: 9.5, turbulencePx: 5.0, magicCool: false), phase: 0.3, loopDuration: 2.0),
                LivingPatchSpec(normRect: CGRect(x: 0.415, y: 0.255, width: 0.055, height: 0.095), kind: .chromaticFlame(risePx: 6.5, turbulencePx: 3.5, magicCool: false), phase: 1.1, loopDuration: 2.2),
                LivingPatchSpec(normRect: CGRect(x: 0.768, y: 0.265, width: 0.060, height: 0.100), kind: .chromaticFlame(risePx: 6.5, turbulencePx: 3.5, magicCool: false), phase: 2.0, loopDuration: 2.2),
                // Adventurer & dwarf shopkeeper lively conversation gestures
                LivingPatchSpec(normRect: CGRect(x: 0.455, y: 0.555, width: 0.165, height: 0.170), kind: .characterLife(gesture: .headNod, anchorY: 0.82, dxAmp: 4.5, dyAmp: 6.2), phase: 0.9, loopDuration: 4.2),
                LivingPatchSpec(normRect: CGRect(x: 0.600, y: 0.480, width: 0.185, height: 0.180), kind: .characterLife(gesture: .headNod, anchorY: 0.82, dxAmp: 4.6, dyAmp: 6.2), phase: 2.1, loopDuration: 4.5),
                // Enchanted Frost & Sun armor auras ascending calmly
                LivingPatchSpec(normRect: CGRect(x: 0.765, y: 0.380, width: 0.125, height: 0.210), kind: .chromaticFlame(risePx: 6.5, turbulencePx: 3.5, magicCool: true), phase: 0.6, loopDuration: 2.8),
                LivingPatchSpec(normRect: CGRect(x: 0.880, y: 0.380, width: 0.115, height: 0.215), kind: .chromaticFlame(risePx: 6.5, turbulencePx: 3.5, magicCool: false), phase: 1.9, loopDuration: 2.8)
            ]

        case .clanHall, .castle:
            return [
                // Calibrated strictly to bg_clan_hall_grid: knights conversing, hearth fireplace, true wall sconces & hanging banners
                LivingPatchSpec(normRect: CGRect(x: 0.255, y: 0.535, width: 0.130, height: 0.145), kind: .characterLife(gesture: .headNod, anchorY: 0.82, dxAmp: 3.8, dyAmp: 5.5), phase: 0.4, loopDuration: 4.4),
                LivingPatchSpec(normRect: CGRect(x: 0.600, y: 0.640, width: 0.175, height: 0.170), kind: .characterLife(gesture: .headNod, anchorY: 0.84, dxAmp: 4.2, dyAmp: 5.8), phase: 1.9, loopDuration: 4.6),
                LivingPatchSpec(normRect: CGRect(x: 0.855, y: 0.665, width: 0.085, height: 0.115), kind: .chromaticFlame(risePx: 8.5, turbulencePx: 4.5, magicCool: false), phase: 0.3, loopDuration: 2.1),
                LivingPatchSpec(normRect: CGRect(x: 0.435, y: 0.405, width: 0.045, height: 0.065), kind: .chromaticFlame(risePx: 5.0, turbulencePx: 2.6, magicCool: false), phase: 0.8, loopDuration: 2.0),
                LivingPatchSpec(normRect: CGRect(x: 0.535, y: 0.405, width: 0.045, height: 0.065), kind: .chromaticFlame(risePx: 5.0, turbulencePx: 2.6, magicCool: false), phase: 1.5, loopDuration: 2.0),
                LivingPatchSpec(normRect: CGRect(x: 0.480, y: 0.600, width: 0.050, height: 0.085), kind: .chromaticFlame(risePx: 4.8, turbulencePx: 2.4, magicCool: false), phase: 2.2, loopDuration: 2.2),
                LivingPatchSpec(normRect: CGRect(x: 0.205, y: 0.228, width: 0.075, height: 0.165), kind: .windFoliage(swayPx: 4.2, anchorTop: true, greenGate: false), phase: 0.5, loopDuration: 4.4),
                LivingPatchSpec(normRect: CGRect(x: 0.615, y: 0.225, width: 0.085, height: 0.170), kind: .windFoliage(swayPx: 4.2, anchorTop: true, greenGate: false), phase: 2.1, loopDuration: 4.4)
            ]

        case .general, .mountain:
            return [
                // Wilderness mountain cliff waterfall ribbon & calm moonlit lake shimmer (trimmed cleanly off dark silhouette pines)
                LivingPatchSpec(normRect: CGRect(x: 0.772, y: 0.706, width: 0.068, height: 0.145), kind: .fluidWaterfall(flowPx: 20.0, ripplePx: 3.4), phase: 0.0, loopDuration: 2.2),
                LivingPatchSpec(normRect: CGRect(x: 0.715, y: 0.836, width: 0.145, height: 0.095), kind: .fluidWaterfall(flowPx: 2.0, ripplePx: 5.0), phase: 0.5, loopDuration: 3.4),
                // Wind-swept cliff pines & gnarled cliff-top pine silhouettes
                LivingPatchSpec(normRect: CGRect(x: 0.200, y: 0.435, width: 0.240, height: 0.210), kind: .windFoliage(swayPx: 8.0, anchorTop: false, greenGate: false), phase: 0.3, loopDuration: 4.6),
                LivingPatchSpec(normRect: CGRect(x: 0.820, y: 0.420, width: 0.170, height: 0.210), kind: .windFoliage(swayPx: 8.5, anchorTop: false, greenGate: false), phase: 1.8, loopDuration: 4.8)
            ]
        }
    }

    private nonisolated static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        if edge0 == edge1 { return x >= edge1 ? 1.0 : 0.0 }
        if edge0 < edge1 {
            let t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
            return t * t * (3.0 - 2.0 * t)
        } else {
            let t = max(0.0, min(1.0, (edge0 - x) / (edge0 - edge1)))
            return t * t * (3.0 - 2.0 * t)
        }
    }

    private nonisolated static func buildLivingSceneBundle(from source: PlatformImage, specs: [LivingPatchSpec]) -> (LivingSceneBundleBox, Int) {
        #if canImport(UIKit)
        guard let cgSource = source.cgImage else {
            return (LivingSceneBundleBox(baseImage: source, patches: []), 1)
        }
        let sw = CGFloat(cgSource.width)
        let sh = CGFloat(cgSource.height)
        let cs = CGColorSpaceCreateDeviceRGB()
        var totalCost = 0

        let patches: [LivingPatch] = specs.enumerated().compactMap { idx, spec in
            let x0 = max(0, spec.normRect.minX * sw)
            let y0 = max(0, spec.normRect.minY * sh)
            let cropW = min(sw - x0, spec.normRect.width * sw)
            let cropH = min(sh - y0, spec.normRect.height * sh)
            let cropRect = CGRect(x: x0, y: y0, width: cropW, height: cropH).integral
            guard cropRect.width > 8, cropRect.height > 8,
                  let cropped = cgSource.cropping(to: cropRect) else { return nil }

            // Cap buffer dimensions at <= 216 px per axis with transparent un-moved rim so static stone remains 1024px sharp
            let maxSide = max(cropRect.width, cropRect.height)
            let downScale = maxSide > 216 ? (216.0 / maxSide) : 1.0
            let pw = max(12, Int((cropRect.width * downScale).rounded()))
            let ph = max(12, Int((cropRect.height * downScale).rounded()))
            let scaleAdj = Float(downScale)

            guard let srcCtx = CGContext(
                data: nil,
                width: pw,
                height: ph,
                bitsPerComponent: 8,
                bytesPerRow: pw * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            srcCtx.interpolationQuality = .high
            srcCtx.draw(cropped, in: CGRect(x: 0, y: 0, width: pw, height: ph))
            guard let srcRaw = srcCtx.data else { return nil }

            let byteCount = pw * ph * 4
            let srcData = Data(bytes: srcRaw, count: byteCount)
            var frames: [CGImage] = []
            frames.reserveCapacity(spec.frameCount)

            srcData.withUnsafeBytes { rawBuf in
                guard let srcPtr = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }

                for f in 0..<spec.frameCount {
                    guard let dstCtx = CGContext(
                        data: nil,
                        width: pw,
                        height: ph,
                        bitsPerComponent: 8,
                        bytesPerRow: pw * 4,
                        space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    ), let dstRaw = dstCtx.data else { continue }

                    let dstPtr = dstRaw.bindMemory(to: UInt8.self, capacity: byteCount)
                    let phaseFrac = Float(f) / Float(max(1, spec.frameCount))
                    let theta = phaseFrac * 2.0 * Float.pi
                    let wf = Float(max(1, pw - 1))
                    let hf = Float(max(1, ph - 1))

                    for y in 0..<ph {
                        let ny = Float(y) / hf
                        let borderY = smoothstep(0.0, 0.14, ny) * smoothstep(1.0, 0.86, ny)

                        for x in 0..<pw {
                            let nx = Float(x) / wf
                            let borderX = smoothstep(0.0, 0.14, nx) * smoothstep(1.0, 0.86, nx)
                            let borderEnv = borderX * borderY

                            let off = (y * pw + x) * 4
                            let sr0 = Float(srcPtr[off])
                            let sg0 = Float(srcPtr[off + 1])
                            let sb0 = Float(srcPtr[off + 2])

                            var sampleX = Float(x)
                            var sampleY = Float(y)
                            var lumaGain: Float = 1.0
                            var activeMask: Float = 0.0

                            switch spec.kind {
                            case .chromaticFlame(let risePx, let turbPx, let magicCool):
                                let fireWarmth: Float
                                if magicCool {
                                    let cool = max(0.0, sb0 - sr0 * 0.72 - 12.0) / 80.0
                                    let luma = max(0.0, sb0 - 105.0) / 105.0
                                    fireWarmth = min(1.0, cool * luma)
                                } else {
                                    let warm = max(0.0, sr0 - sb0 - 34.0) / 92.0
                                    let hot = max(0.0, sr0 - 135.0) / 100.0
                                    fireWarmth = min(1.0, warm * hot)
                                }
                                activeMask = borderEnv * fireWarmth
                                let w = activeMask * scaleAdj
                                if activeMask > 0.004 {
                                    let heightUp = smoothstep(0.95, 0.12, ny)
                                    let wave1 = sinf(theta + ny * 9.5 + nx * 4.8)
                                    let wave2 = cosf(theta * 2.0 - ny * 13.5 + nx * 7.2)
                                    let dx = (wave1 * 0.62 + wave2 * 0.38) * turbPx * heightUp * w
                                    let dy = (0.48 + 0.52 * sinf(theta - ny * 6.5)) * risePx * w
                                    sampleX -= dx
                                    sampleY += dy
                                    lumaGain = 1.0 + 0.14 * wave1 * fireWarmth * borderEnv
                                }

                            case .fluidWaterfall(let flowPx, let ripplePx):
                                let luma = 0.299 * sr0 + 0.587 * sg0 + 0.114 * sb0
                                let aquaExcess = sb0 + sg0 * 0.35 - sr0 * 1.05
                                let brightGate = Self.smoothstep(54.0, 108.0, luma)
                                let waterHue = Self.smoothstep(22.0, 74.0, aquaExcess) * brightGate
                                let coolNeutral = Self.smoothstep(-20.0, 6.0, sb0 - sr0)
                                let foam = Self.smoothstep(445.0, 610.0, sr0 + sg0 + sb0) * coolNeutral
                                let softX = Self.smoothstep(0.0, 0.22, nx) * Self.smoothstep(1.0, 0.78, nx)
                                let softY = Self.smoothstep(0.0, 0.20, ny) * Self.smoothstep(1.0, 0.80, ny)
                                activeMask = max(waterHue, foam) * softX * softY
                                let waterW = activeMask * scaleAdj
                                if activeMask > 0.004 {
                                    // Dual counter-phased vertical water flow blended by sin^2(pi*p) for seamless loop
                                    let pA = phaseFrac
                                    let pB = fmodf(phaseFrac + 0.5, 1.0)
                                    let blendB = sinf(pA * Float.pi)
                                    let wB = blendB * blendB
                                    let sway = sinf(theta + ny * 10.0 + nx * 4.5) * ripplePx * waterW

                                    let yA = max(0.0, min(hf, Float(y) - pA * flowPx * waterW))
                                    let yB = max(0.0, min(hf, Float(y) - pB * flowPx * waterW))
                                    let xS = max(0.0, min(wf, Float(x) - sway))

                                    let cA = Self.sampleBilinearRGB(srcPtr, pw: pw, ph: ph, fx: xS, fy: yA)
                                    let cB = Self.sampleBilinearRGB(srcPtr, pw: pw, ph: ph, fx: xS, fy: yB)
                                    let glint = 1.0 + 0.10 * sinf(theta + ny * 12.0 - nx * 6.5) * waterW
                                    let aF = smoothstep(0.0, 0.25, max(waterHue, foam)) * softX * softY
                                    let rr = (cA.r * (1.0 - wB) + cB.r * wB) * glint
                                    let gg = (cA.g * (1.0 - wB) + cB.g * wB) * glint
                                    let bb = (cA.b * (1.0 - wB) + cB.b * wB) * glint
                                    dstPtr[off]     = UInt8(max(0, min(255, rr * aF)))
                                    dstPtr[off + 1] = UInt8(max(0, min(255, gg * aF)))
                                    dstPtr[off + 2] = UInt8(max(0, min(255, bb * aF)))
                                    dstPtr[off + 3] = UInt8(max(0, min(255, aF * 255.0)))
                                    continue
                                }

                            case .windFoliage(let swayPx, let anchorTop, let greenGate):
                                let stemFactor = anchorTop
                                    ? powf(smoothstep(0.06, 0.86, ny), 1.35)
                                    : powf(smoothstep(0.94, 0.12, ny), 1.35)
                                let leafGate: Float = greenGate
                                    ? max(0.0, min(1.0, (sg0 - sr0 * 0.68 + 28.0) / 65.0))
                                    : 1.0
                                activeMask = borderEnv * stemFactor * leafGate
                                let w = activeMask * scaleAdj
                                if activeMask > 0.004 {
                                    let gust = 0.72 * sinf(theta + ny * 3.8 - nx * 2.8) + 0.28 * cosf(theta * 2.0 - ny * 5.6 + nx * 3.4)
                                    sampleX -= gust * swayPx * w
                                    sampleY -= fabsf(gust) * swayPx * 0.20 * w
                                }

                            case .clothBanner(let swayPx, let poleLeft):
                                let poleDist = poleLeft ? smoothstep(0.06, 0.80, nx) : smoothstep(0.94, 0.20, nx)
                                let clothMask = max(0.0, min(1.0, (max(sr0, max(sg0, sb0)) - min(sr0, min(sg0, sb0)) - 18.0) / 52.0))
                                activeMask = borderEnv * powf(poleDist, 1.2) * clothMask
                                let w = activeMask * scaleAdj
                                if activeMask > 0.004 {
                                    let ripple = sinf(theta - nx * 8.0 + ny * 2.6)
                                    sampleY -= ripple * swayPx * w
                                    sampleX -= cosf(theta - nx * 6.5) * swayPx * 0.28 * w
                                    lumaGain = 1.0 + 0.11 * cosf(theta - nx * 8.0) * w
                                }

                            case .characterLife(let gesture, let anchorY, let dxAmp, let dyAmp):
                                // Anatomical capsule centered inside figure so walls/columns outside stay strictly 0
                                let cx = (nx - 0.50) / 0.44
                                let cy = (ny - 0.46) / 0.46
                                let radial = max(0.0, 1.0 - (cx * cx + cy * cy))
                                let bodyEnvelope = powf(smoothstep(0.0, 0.90, radial), 0.75)
                                let anchorW = smoothstep(anchorY, max(0.05, anchorY - 0.30), ny)
                                activeMask = borderEnv * anchorW * bodyEnvelope
                                let w = activeMask * scaleAdj
                                if activeMask > 0.004 {
                                    let breath = sinf(theta)
                                    var dx: Float = 0.0
                                    var dy: Float = breath * dyAmp * 0.52 * w
                                    switch gesture {
                                    case .gentleBreath:
                                        dx = cosf(theta) * dxAmp * 0.35 * w
                                    case .mugToast:
                                        let lift = powf(0.5 - 0.5 * cosf(theta), 1.4)
                                        let rArm = smoothstep(0.32, 0.80, nx) * smoothstep(0.84, 0.36, ny)
                                        let chest = smoothstep(0.75, 0.22, ny)
                                        dx = (-dxAmp * lift * rArm) * w
                                        dy = (-dyAmp * lift * rArm + breath * dyAmp * 0.38 * chest) * w
                                    case .mapNod:
                                        let headBox = smoothstep(0.70, 0.22, ny) * smoothstep(0.86, 0.34, nx)
                                        let nod = sinf(theta) * 0.68 + sinf(theta * 2.0) * 0.22
                                        dx = -dxAmp * nod * headBox * w
                                        dy = (dyAmp * nod * headBox + breath * dyAmp * 0.36) * w
                                    case .headNod:
                                        let headBox = smoothstep(0.68, 0.20, ny)
                                        let nod = 0.5 - 0.5 * cosf(theta)
                                        dx = dxAmp * sinf(theta) * 0.50 * headBox * w
                                        dy = dyAmp * nod * 0.68 * headBox * w + breath * dyAmp * 0.36 * w
                                    case .combatSpar:
                                        let stance = sinf(theta) * 0.78 + sinf(theta * 2.0) * 0.22
                                        let swordArm = smoothstep(0.76, 0.16, ny)
                                        dx = dxAmp * stance * swordArm * w
                                        dy = -fabsf(stance) * dyAmp * 0.55 * swordArm * w
                                    case .hammerStrike:
                                        // Smooth anticipation raise (0..38%) -> fast anvil impact (38..52%) -> calm settle
                                        let p = fmodf(phaseFrac, 1.0)
                                        let swingY: Float
                                        let swingX: Float
                                        if p < 0.38 {
                                            let u = p / 0.38
                                            swingY = -sinf(u * Float.pi * 0.5) * 1.0
                                            swingX = -sinf(u * Float.pi * 0.5) * 0.48
                                        } else if p < 0.52 {
                                            let u = (p - 0.38) / 0.14
                                            let sq = u * u
                                            swingY = -1.0 + sq * 2.0
                                            swingX = -0.48 + sq * 0.96
                                        } else {
                                            let u = (p - 0.52) / 0.48
                                            swingY = 1.0 * cosf(u * Float.pi * 0.5)
                                            swingX = 0.48 * cosf(u * Float.pi * 0.5)
                                        }
                                        let armFocus = smoothstep(0.82, 0.16, ny) * smoothstep(0.88, 0.24, nx)
                                        dx = swingX * dxAmp * armFocus * w
                                        dy = swingY * dyAmp * armFocus * w
                                    }
                                    sampleX -= dx
                                    sampleY -= dy
                                }
                            }

                            if activeMask <= 0.004 {
                                dstPtr[off]     = 0
                                dstPtr[off + 1] = 0
                                dstPtr[off + 2] = 0
                                dstPtr[off + 3] = 0
                                continue
                            }

                            let clampedX = max(0.0, min(wf, sampleX))
                            let clampedY = max(0.0, min(hf, sampleY))
                            let sampled = Self.sampleBilinearRGB(srcPtr, pw: pw, ph: ph, fx: clampedX, fy: clampedY)
                            let patchAlpha = smoothstep(0.0, 0.26, activeMask / max(0.001, borderEnv)) * borderEnv
                            dstPtr[off]     = UInt8(max(0, min(255, sampled.r * lumaGain * patchAlpha)))
                            dstPtr[off + 1] = UInt8(max(0, min(255, sampled.g * lumaGain * patchAlpha)))
                            dstPtr[off + 2] = UInt8(max(0, min(255, sampled.b * lumaGain * patchAlpha)))
                            dstPtr[off + 3] = UInt8(max(0, min(255, patchAlpha * 255.0)))
                        }
                    }

                    if let frameCG = dstCtx.makeImage() {
                        frames.append(frameCG)
                        totalCost += byteCount
                    }
                }
            }

            guard !frames.isEmpty else { return nil }
            return LivingPatch(
                id: idx,
                frames: frames,
                normRect: spec.normRect,
                loopDuration: spec.loopDuration,
                phase: spec.phase
            )
        }

        return (LivingSceneBundleBox(baseImage: source, patches: patches), max(1, totalCost))
        #else
        return (LivingSceneBundleBox(baseImage: source, patches: []), 1)
        #endif
    }

    private nonisolated static func sampleBilinearRGB(
        _ ptr: UnsafePointer<UInt8>,
        pw: Int,
        ph: Int,
        fx: Float,
        fy: Float
    ) -> (r: Float, g: Float, b: Float) {
        let x0 = Int(fx)
        let y0 = Int(fy)
        let x1 = min(pw - 1, x0 + 1)
        let y1 = min(ph - 1, y0 + 1)
        let tx = fx - Float(x0)
        let ty = fy - Float(y0)

        let o00 = (y0 * pw + x0) * 4
        let o10 = (y0 * pw + x1) * 4
        let o01 = (y1 * pw + x0) * 4
        let o11 = (y1 * pw + x1) * 4

        let w00 = (1.0 - tx) * (1.0 - ty)
        let w10 = tx * (1.0 - ty)
        let w01 = (1.0 - tx) * ty
        let w11 = tx * ty

        let r = Float(ptr[o00]) * w00 + Float(ptr[o10]) * w10 + Float(ptr[o01]) * w01 + Float(ptr[o11]) * w11
        let g = Float(ptr[o00 + 1]) * w00 + Float(ptr[o10 + 1]) * w10 + Float(ptr[o01 + 1]) * w01 + Float(ptr[o11 + 1]) * w11
        let b = Float(ptr[o00 + 2]) * w00 + Float(ptr[o10 + 2]) * w10 + Float(ptr[o01 + 2]) * w01 + Float(ptr[o11 + 2]) * w11
        return (r, g, b)
    }

    private nonisolated static func noiseHash3(_ ix: Int, _ iy: Int, _ iz: Int) -> Float {
        var h = (ix &* 374761393) &+ (iy &* 668265263) &+ (iz &* 2147483647)
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0x7FFF) / 32767.0
    }

    private nonisolated static func valueNoise3(_ x: Float, _ y: Float, _ z: Float) -> Float {
        let fx = floorf(x)
        let fy = floorf(y)
        let fz = floorf(z)
        let ix = Int(fx)
        let iy = Int(fy)
        let iz = Int(fz)
        let u = x - fx
        let v = y - fy
        let w = z - fz
        let su = u * u * (3.0 - 2.0 * u)
        let sv = v * v * (3.0 - 2.0 * v)
        let sw = w * w * (3.0 - 2.0 * w)

        let n000 = noiseHash3(ix, iy, iz)
        let n100 = noiseHash3(ix + 1, iy, iz)
        let n010 = noiseHash3(ix, iy + 1, iz)
        let n110 = noiseHash3(ix + 1, iy + 1, iz)
        let n001 = noiseHash3(ix, iy, iz + 1)
        let n101 = noiseHash3(ix + 1, iy, iz + 1)
        let n011 = noiseHash3(ix, iy + 1, iz + 1)
        let n111 = noiseHash3(ix + 1, iy + 1, iz + 1)

        let nx00 = n000 + (n100 - n000) * su
        let nx10 = n010 + (n110 - n010) * su
        let nx01 = n001 + (n101 - n001) * su
        let nx11 = n011 + (n111 - n011) * su
        let nxy0 = nx00 + (nx10 - nx00) * sv
        let nxy1 = nx01 + (nx11 - nx01) * sv
        return nxy0 + (nxy1 - nxy0) * sw
    }

    private nonisolated static func seamlessFBM(_ x: Float, _ y: Float, _ loopAngle: Float, _ radius: Float) -> Float {
        let z1 = radius * cosf(loopAngle)
        let z2 = radius * sinf(loopAngle)
        var sum: Float = 0.0
        var amp: Float = 0.55
        var freq: Float = 1.0
        var norm: Float = 0.0
        for oct in 0..<3 {
            let ox = Float(oct) * 5.3 + z1 * (1.0 + Float(oct) * 0.6)
            let oy = Float(oct) * 9.1
            let n = valueNoise3(x * freq + ox, y * freq + oy, z2 * (1.0 + Float(oct) * 0.5))
            sum += amp * n
            norm += amp
            amp *= 0.5
            freq *= 2.05
        }
        return sum / max(0.001, norm)
    }

    private nonisolated static func buildProceduralVFXAtlas() -> ProceduralVFXAtlasBox {
        let cs = CGColorSpaceCreateDeviceRGB()
        let frameCount = 24
        let fireW = 56
        let fireH = 76
        func mixF(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

        func buildFireFrames(cool: Bool) -> [CGImage] {
            var out: [CGImage] = []
            out.reserveCapacity(frameCount)
            for f in 0..<frameCount {
                let p = Float(f) / Float(frameCount)
                let ctx = CGContext(
                    data: nil, width: fireW, height: fireH,
                    bitsPerComponent: 8, bytesPerRow: fireW * 4,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
                guard let ptr = ctx?.data?.bindMemory(to: UInt8.self, capacity: fireW * fireH * 4) else { continue }
                for y in 0..<fireH {
                    let ny = Float(y) / Float(fireH - 1)       // 0 top -> 1 bottom
                    let hUp = 1.0 - ny                          // 0 bottom -> 1 top
                    let halfWidth: Float = 0.14 + 0.34 * (1.0 - powf(hUp, 0.72))
                    let vertFade = smoothstep(0.0, 0.22, ny) * smoothstep(0.0, 0.18, hUp)
                    let scrollAngle = (p + hUp * 1.15) * 2.0 * Float.pi
                    for x in 0..<fireW {
                        let nx = Float(x) / Float(fireW - 1) - 0.5
                        let curlX = sinf(scrollAngle + hUp * 4.5) * 0.08 * hUp
                        let dist = fabsf(nx - curlX) / max(0.05, halfWidth)
                        let radial = max(0.0, 1.0 - dist * dist)
                        let fbm = seamlessFBM((nx + 0.5) * 4.2, ny * 3.4 + p * 2.2, scrollAngle, 1.1)
                        let density = max(0.0, min(1.0, radial * vertFade * (0.48 + fbm * 0.95) - hUp * 0.14))
                        let alpha = min(1.0, density * density * 1.55)
                        let rF: Float
                        let gF: Float
                        let bF: Float
                        if cool {
                            rF = mixF(56.0, 236.0, smoothstep(0.35, 0.92, density))
                            gF = mixF(130.0, 254.0, smoothstep(0.15, 0.85, density))
                            bF = mixF(230.0, 255.0, smoothstep(0.05, 0.70, density))
                        } else {
                            rF = mixF(230.0, 255.0, smoothstep(0.05, 0.65, density))
                            gF = mixF(78.0, 244.0, smoothstep(0.18, 0.88, density))
                            bF = mixF(14.0, 205.0, smoothstep(0.55, 0.98, density))
                        }
                        let off = (y * fireW + x) * 4
                        ptr[off]     = UInt8(max(0, min(255, rF * alpha)))
                        ptr[off + 1] = UInt8(max(0, min(255, gF * alpha)))
                        ptr[off + 2] = UInt8(max(0, min(255, bF * alpha)))
                        ptr[off + 3] = UInt8(max(0, min(255, alpha * 255.0)))
                    }
                }
                if let img = ctx?.makeImage() { out.append(img) }
            }
            return out
        }

        let cW = 80
        let cH = 56
        var causticOut: [CGImage] = []
        causticOut.reserveCapacity(frameCount)
        for f in 0..<frameCount {
            let p = Float(f) / Float(frameCount)
            let angA = p * 2.0 * Float.pi
            let angB = (p + 0.35) * 2.0 * Float.pi
            let ctx = CGContext(
                data: nil, width: cW, height: cH,
                bitsPerComponent: 8, bytesPerRow: cW * 4,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            guard let ptr = ctx?.data?.bindMemory(to: UInt8.self, capacity: cW * cH * 4) else { continue }
            for y in 0..<cH {
                let vy = (Float(y) / Float(cH - 1)) * 2.0 - 1.0
                for x in 0..<cW {
                    let vx = (Float(x) / Float(cW - 1)) * 2.0 - 1.0
                    let r2 = vx * vx + vy * vy
                    let mask = smoothstep(1.0, 0.30, sqrtf(r2))
                    let n1 = seamlessFBM((vx + 1.0) * 2.8, (vy + 1.0) * 2.4, angA, 0.95)
                    let n2 = seamlessFBM((vx + 1.0) * 3.1 + 4.0, (vy + 1.0) * 2.7 + 7.0, angB, 0.95)
                    let ridge1 = powf(max(0.0, 1.0 - fabsf(2.0 * n1 - 1.0)), 3.2)
                    let ridge2 = powf(max(0.0, 1.0 - fabsf(2.0 * n2 - 1.0)), 3.2)
                    let intensity = min(1.0, (ridge1 * 0.60 + ridge2 * 0.55) * mask)
                    let alpha = intensity * 0.72
                    let off = (y * cW + x) * 4
                    ptr[off]     = UInt8(max(0, min(255, 195.0 * alpha)))
                    ptr[off + 1] = UInt8(max(0, min(255, 248.0 * alpha)))
                    ptr[off + 2] = UInt8(max(0, min(255, 255.0 * alpha)))
                    ptr[off + 3] = UInt8(max(0, min(255, alpha * 255.0)))
                }
            }
            if let img = ctx?.makeImage() { causticOut.append(img) }
        }

        return ProceduralVFXAtlasBox(
            warmFireFrames: buildFireFrames(cool: false),
            magicFireFrames: buildFireFrames(cool: true),
            causticFrames: causticOut
        )
    }

    func asciiScene(for type: BackgroundType) -> DecodedASCIIScene? {
        if let scene = decodedScenes[type.rawValue] {
            return scene
        }
        ensureScenesLoaded()
        return nil
    }

    func asciiFrame(for type: BackgroundType, look: ASCIIBackgroundLook, time: TimeInterval, animated: Bool) -> PlatformImage? {
        // Prefer an already-cached animated clip for static renders to avoid redundant work.
        if !animated {
            let animKey = ASCIITextureKey(type: type, look: look, animated: true)
            if let animFrames = asciiClipCache.object(forKey: animKey.cacheKey)?.frames, let first = animFrames.first {
                return first
            }
        }
        let key = ASCIITextureKey(type: type, look: look, animated: animated)
        if let frames = asciiClipCache.object(forKey: key.cacheKey)?.frames, !frames.isEmpty {
            let idx = animated ? (abs(Int((time * 10.0).rounded(.down))) % frames.count) : 0
            return frames[idx]
        }
        ensureClipLoaded(for: key)
        // While animated clip renders, display cached static frame if available.
        if animated {
            let staticKey = ASCIITextureKey(type: type, look: look, animated: false)
            if let first = asciiClipCache.object(forKey: staticKey.cacheKey)?.frames.first {
                return first
            }
        }
        return nil
    }

    private func ensureScenesLoaded() {
        guard decodedScenes.isEmpty, !isLoadingScenes else { return }
        isLoadingScenes = true
        let jsonURL = Bundle.main.url(forResource: "rpg_ascii_backgrounds", withExtension: "json")
        Task.detached(priority: .userInitiated) {
            let loaded = Self.loadAllDecodedScenes(from: jsonURL)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.decodedScenes = loaded
                self.isLoadingScenes = false
                let queued = self.pendingClips
                self.pendingClips.removeAll()
                for key in queued {
                    self.ensureClipLoaded(for: key)
                }
            }
        }
    }

    private func ensureClipLoaded(for key: ASCIITextureKey) {
        if asciiClipCache.object(forKey: key.cacheKey) != nil || pendingClips.contains(key) { return }
        guard let scene = decodedScenes[key.type.rawValue] else {
            pendingClips.insert(key)
            ensureScenesLoaded()
            return
        }
        pendingClips.insert(key)
        let generation = cacheGeneration
        let spec = ASCIIBackgroundRenderSpec.forMode(animated: key.animated)
        Task.detached(priority: .userInitiated) {
            let (clip, totalBytes) = Self.renderASCIIVideoFrames(
                scene: scene,
                type: key.type,
                look: key.look,
                spec: spec
            )
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.pendingClips.remove(key)
                guard self.cacheGeneration == generation else { return }
                if !clip.isEmpty {
                    self.asciiClipCache.setObject(ASCIIClipCacheBox(clip), forKey: key.cacheKey, cost: totalBytes)
                    self.clipRevision &+= 1
                }
            }
        }
    }

    nonisolated private static func loadAllDecodedScenes(from url: URL?) -> [String: DecodedASCIIScene] {
        guard let url,
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(ASCIIPackPayload.self, from: data) else {
            return [:]
        }

        var result: [String: DecodedASCIIScene] = [:]
        result.reserveCapacity(payload.scenes.count)

        for (key, raw) in payload.scenes {
            let glyphRows: [[Swift.Character]] = raw.glyphs.map { Array($0) }
            let rgbRows: [[ASCIIRGB]] = raw.colors.map { hexLine in
                let chars: [Swift.Character] = Array(hexLine)
                var rowColors: [ASCIIRGB] = []
                rowColors.reserveCapacity(raw.cols)
                var idx = 0
                while idx + 2 < chars.count {
                    let r = CGFloat(hexNibble(chars[idx])) / 15.0
                    let g = CGFloat(hexNibble(chars[idx + 1])) / 15.0
                    let b = CGFloat(hexNibble(chars[idx + 2])) / 15.0
                    rowColors.append(ASCIIRGB(r: r, g: g, b: b))
                    idx += 3
                }
                while rowColors.count < raw.cols {
                    rowColors.append(ASCIIRGB(r: 0.1, g: 0.14, b: 0.2))
                }
                return rowColors
            }

            var hotspots: [ASCIIHotspot] = []
            hotspots.reserveCapacity(raw.hotspots.count)
            for (hIdx, item) in raw.hotspots.enumerated() where item.count >= 3 {
                let x = max(0, min(raw.cols - 1, item[0]))
                let y = max(0, min(raw.rows - 1, item[1]))
                let intensity = Double(max(1, min(9, item[2]))) / 9.0
                let baseChar: Swift.Character = (y < glyphRows.count && x < glyphRows[y].count) ? glyphRows[y][x] : "*"
                let rgb = (y < rgbRows.count && x < rgbRows[y].count) ? rgbRows[y][x] : ASCIIRGB(r: 0.9, g: 0.8, b: 0.5)
                let color = Color(
                    .sRGB,
                    red: Double(min(1.0, rgb.r * 1.15)),
                    green: Double(min(1.0, rgb.g * 1.15)),
                    blue: Double(min(1.0, rgb.b * 1.15)),
                    opacity: 1.0
                )
                hotspots.append(
                    ASCIIHotspot(
                        x: x,
                        y: y,
                        normX: (CGFloat(x) + 0.5) / CGFloat(max(1, raw.cols)),
                        normY: (CGFloat(y) + 0.5) / CGFloat(max(1, raw.rows)),
                        intensity: intensity,
                        baseChar: baseChar,
                        color: color,
                        phase: Double(hIdx) * 0.41
                    )
                )
            }

            result[key] = DecodedASCIIScene(
                cols: raw.cols,
                rows: raw.rows,
                glyphRows: glyphRows,
                rgbRows: rgbRows,
                hotspots: hotspots
            )
        }

        return result
    }

    nonisolated private static func hexNibble(_ ch: Swift.Character) -> Int {
        switch ch {
        case "0"..."9": return Int((ch.asciiValue ?? 48) - 48)
        case "a"..."f": return 10 + Int((ch.asciiValue ?? 97) - 97)
        case "A"..."F": return 10 + Int((ch.asciiValue ?? 65) - 65)
        default: return 1
        }
    }

    nonisolated private static func asciiWaveOffset(
        nx: Double,
        ny: Double,
        phase: Double,
        type: BackgroundType
    ) -> Double {
        switch type {
        case .tavern, .arena, .castle:
            return sin(phase - ny * 7.5 + sin(nx * 6.0) * 1.4)
                + 0.55 * cos(phase * 2.0 + nx * 11.0 - ny * 4.0)
        case .trainingRuins, .forest, .village:
            return sin(phase + nx * 7.0 - ny * 5.0)
                + 0.50 * cos(phase - nx * 9.0 + ny * 3.0)
        case .clanHall, .shop:
            let dist = hypot(nx - 0.5, ny - 0.45)
            return sin(phase - dist * 10.0)
                + 0.50 * cos(phase * 2.0 + nx * 9.0)
        case .mountain, .general:
            return sin(phase + (nx + ny) * 6.0)
                + 0.45 * cos(phase * 2.0 - nx * 8.0)
        }
    }

    nonisolated private static func asciiRampRank(for ch: Swift.Character) -> Int? {
        switch ch {
        case " ": return nil
        case ".": return 0
        case ",": return 1
        case ":": return 2
        case "+": return 3
        case "*": return 4
        case "o": return 5
        case "x", "O": return 6
        case "#": return 7
        default: return 3
        }
    }

    nonisolated private static func renderASCIIVideoFrames(
        scene: DecodedASCIIScene,
        type: BackgroundType,
        look: ASCIIBackgroundLook,
        spec: ASCIIBackgroundRenderSpec
    ) -> ([PlatformImage], Int) {
        #if canImport(UIKit)
        let frameCount = max(1, spec.frameCount)
        let cellW: CGFloat = 9.0
        let cellH: CGFloat = 15.0
        let canvasSize = CGSize(width: CGFloat(scene.cols) * cellW, height: CGFloat(scene.rows) * cellH)
        let format = UIGraphicsImageRendererFormat()
        format.scale = spec.renderScale
        format.opaque = false
        format.preferredRange = .standard

        let renderer = UIGraphicsImageRenderer(size: canvasSize, format: format)
        let font = UIFont.monospacedSystemFont(ofSize: 12.5, weight: .bold)

        let baseRamp: [Swift.Character] = [".", ",", ":", "+", "*", "o", "x", "#"]
        let rampStrings: [NSString] = baseRamp.map { look.remap(character: $0) as NSString }
        let rowCount = min(scene.rows, scene.glyphRows.count)
        let maxRank = rampStrings.count - 1

        var frames: [PlatformImage] = []
        frames.reserveCapacity(frameCount)
        // Quantized UIColor cache eliminates ~50,000 per-clip UIColor allocations.
        var colorCache: [Int: UIColor] = [:]
        colorCache.reserveCapacity(512)

        for frameIndex in 0..<frameCount {
            autoreleasepool {
                let phase = (Double(frameIndex) / Double(frameCount)) * 2.0 * .pi
                let frameImage = renderASCIIFrameImage(
                    renderer: renderer,
                    canvasSize: canvasSize,
                    scene: scene,
                    type: type,
                    look: look,
                    font: font,
                    rampStrings: rampStrings,
                    rowCount: rowCount,
                    maxRank: maxRank,
                    cellW: cellW,
                    cellH: cellH,
                    phase: phase,
                    colorCache: &colorCache
                )
                frames.append(frameImage)
            }
        }
        let bytesPerFrame = Int(canvasSize.width * spec.renderScale) * Int(canvasSize.height * spec.renderScale) * 4
        return (frames, max(1, bytesPerFrame * frames.count))
        #else
        return ([], 0)
        #endif
    }

    #if canImport(UIKit)
    nonisolated private static func resolvedASCIIColorRGB(
        look: ASCIIBackgroundLook,
        animRank: Int,
        fallback: ASCIIRGB
    ) -> ASCIIRGB {
        guard look == .cashmere else { return fallback }
        switch animRank {
        case 6...7: return ASCIIRGB(r: 0.937, g: 0.890, b: 0.827) // #EFE3D3 Oat highlight
        case 4...5: return ASCIIRGB(r: 0.984, g: 0.749, b: 0.141) // #FBBF24 Warm amber
        case 2...3: return ASCIIRGB(r: 0.063, g: 0.725, b: 0.506) // #10B981 Athletic emerald
        default:    return ASCIIRGB(r: 0.42,  g: 0.45,  b: 0.52)  // Slate midtone
        }
    }

    nonisolated private static func quantizeASCIIChannel(_ value: CGFloat) -> Int {
        let clamped: CGFloat = min(1.0, max(0.0, value))
        return Int((clamped * 31.0).rounded())
    }

    nonisolated private static func renderASCIIFrameImage(
        renderer: UIGraphicsImageRenderer,
        canvasSize: CGSize,
        scene: DecodedASCIIScene,
        type: BackgroundType,
        look: ASCIIBackgroundLook,
        font: UIFont,
        rampStrings: [NSString],
        rowCount: Int,
        maxRank: Int,
        cellW: CGFloat,
        cellH: CGFloat,
        phase: Double,
        colorCache: inout [Int: UIColor]
    ) -> PlatformImage {
        let image: UIImage = renderer.image { ctx in
            UIColor.clear.setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            var attrs: [NSAttributedString.Key: Any] = [.font: font]
            for y in 0..<rowCount {
                let gRow = scene.glyphRows[y]
                let cRow: [ASCIIRGB] = y < scene.rgbRows.count ? scene.rgbRows[y] : []
                let colCount = min(scene.cols, gRow.count)
                let ny = Double(y) / Double(max(1, scene.rows))
                let scan: CGFloat = y.isMultiple(of: 2) ? 0.90 : 1.08
                let py = CGFloat(y) * cellH

                for x in 0..<colCount {
                    guard let baseRank = asciiRampRank(for: gRow[x]) else { continue }
                    let nx = Double(x) / Double(max(1, scene.cols))
                    let wave = asciiWaveOffset(nx: nx, ny: ny, phase: phase, type: type)
                    let animRank = max(0, min(maxRank, Int((Double(baseRank) + wave * 1.45).rounded())))

                    let rawRGB = x < cRow.count ? cRow[x] : ASCIIRGB(r: 0.2, g: 0.25, b: 0.35)
                    let resolvedRGB = resolvedASCIIColorRGB(look: look, animRank: animRank, fallback: rawRGB)
                    let glintValue = 0.88 + 0.26 * (0.5 + 0.5 * sin(phase + nx * 5.0 - ny * 4.0))
                    let gain: CGFloat = scan * CGFloat(glintValue)
                    let isBright = animRank >= 5
                    let rQ = quantizeASCIIChannel(resolvedRGB.r * gain)
                    let gQ = quantizeASCIIChannel(resolvedRGB.g * gain)
                    let bQ = quantizeASCIIChannel(resolvedRGB.b * gain)
                    let colorKey = (rQ << 11) | (gQ << 6) | (bQ << 1) | (isBright ? 1 : 0)

                    let color: UIColor
                    if let cached = colorCache[colorKey] {
                        color = cached
                    } else {
                        let created = UIColor(
                            red: CGFloat(rQ) / 31.0,
                            green: CGFloat(gQ) / 31.0,
                            blue: CGFloat(bQ) / 31.0,
                            alpha: isBright ? 0.98 : 0.88
                        )
                        colorCache[colorKey] = created
                        color = created
                    }

                    attrs[.foregroundColor] = color
                    let point = CGPoint(x: CGFloat(x) * cellW + 0.5, y: py)
                    rampStrings[animRank].draw(at: point, withAttributes: attrs)
                }
            }
        }
        return image
    }
    #endif

    private static func makeParticles(for type: BackgroundType) -> [AmbientSeed] {
        let count: Int
        switch type {
        case .arena, .tavern, .shop, .trainingRuins: count = 16
        case .general, .clanHall, .mountain: count = 14
        default: count = 12
        }

        return (0..<count).map { i in
            let fracX = CGFloat(((i * 37 + 19) % 100)) / 100.0
            let phase = Double((i * 53 + 11) % 100) / 100.0
            let duration = 14.0 + Double(i % 7) * 2.4

            switch type {
            case .tavern:
                return AmbientSeed(
                    index: i, startX: 0.16 + fracX * 0.72, phase: phase,
                    cycleDuration: duration * 1.05,
                    swayAmplitude: CGFloat(7 + (i % 4) * 3), swayFrequency: 0.55 + Double(i % 3) * 0.18,
                    size: CGSize(width: CGFloat(2.5 + Double(i % 3)), height: CGFloat(2.5 + Double(i % 3))),
                    primaryColor: Color(hex: "FBBF24"), secondaryColor: Color(hex: "F59E0B"),
                    glowOpacity: 0.24, baseOpacity: 0.58, kind: i % 3 == 0 ? .dustMote : .ember
                )
            case .arena:
                return AmbientSeed(
                    index: i, startX: 0.12 + fracX * 0.76, phase: phase,
                    cycleDuration: 12.5 + Double(i % 5) * 1.8,
                    swayAmplitude: CGFloat(8 + (i % 4) * 3), swayFrequency: 0.65 + Double(i % 3) * 0.2,
                    size: CGSize(width: CGFloat(2.2 + Double(i % 3) * 0.6), height: CGFloat(2.2 + Double(i % 3) * 0.6)),
                    primaryColor: Color(hex: "FDE68A"), secondaryColor: Color(hex: "FB923C"),
                    glowOpacity: 0.20, baseOpacity: 0.55, kind: i % 3 == 0 ? .dustMote : .ember
                )
            case .trainingRuins:
                let isLeaf = i % 3 == 0
                let w: CGFloat = isLeaf ? CGFloat(8 + (i % 4)) : CGFloat(3 + i % 3)
                let h: CGFloat = isLeaf ? CGFloat(5.5 + Double(i % 3)) : CGFloat(3 + i % 3)
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: isLeaf ? 16.5 + Double(i % 5) * 2.5 : duration,
                    swayAmplitude: CGFloat(10 + (i % 4) * 4), swayFrequency: 0.55 + Double(i % 3) * 0.18,
                    size: CGSize(width: w, height: h),
                    primaryColor: i % 2 == 0 ? Color(hex: "BEF264") : Color(hex: "86EFAC"),
                    secondaryColor: Color(hex: "FDE68A"),
                    glowOpacity: isLeaf ? 0.10 : 0.22, baseOpacity: isLeaf ? 0.62 : 0.68, kind: isLeaf ? .leaf : .spore
                )
            case .clanHall:
                return AmbientSeed(
                    index: i, startX: 0.16 + fracX * 0.68, phase: phase,
                    cycleDuration: duration * 1.2,
                    swayAmplitude: CGFloat(6 + (i % 3) * 3), swayFrequency: 0.45 + Double(i % 3) * 0.15,
                    size: CGSize(width: CGFloat(2.5 + Double(i % 3)), height: CGFloat(2.5 + Double(i % 3))),
                    primaryColor: Color(hex: "FDE68A"), secondaryColor: Color(hex: "93C5FD"),
                    glowOpacity: 0.22, baseOpacity: 0.56, kind: i % 4 == 0 ? .sparkle : .dustMote
                )
            case .shop:
                let isSparkle = i % 4 == 0
                let w: CGFloat = isSparkle ? CGFloat(5 + i % 4) : CGFloat(3 + i % 2)
                let h: CGFloat = w
                return AmbientSeed(
                    index: i, startX: 0.20 + fracX * 0.65, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(7 + (i % 3) * 3), swayFrequency: 0.65,
                    size: CGSize(width: w, height: h),
                    primaryColor: i % 2 == 0 ? Theme.kingdomGoldBright : Color(hex: "FDBA74"),
                    secondaryColor: Color(hex: "F97316"),
                    glowOpacity: 0.20, baseOpacity: 0.60, kind: isSparkle ? .sparkle : .ember
                )
            case .mountain:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 15.0 + Double(i % 5) * 2.2,
                    swayAmplitude: CGFloat(8.0 + Double(i % 4) * 3.5), swayFrequency: 0.55,
                    size: CGSize(width: CGFloat(2.5 + Double(i % 3) * 0.8), height: CGFloat(2.5 + Double(i % 3) * 0.8)),
                    primaryColor: Color(hex: "A5F3FC"), secondaryColor: Color.white.opacity(0.80),
                    glowOpacity: 0.14, baseOpacity: 0.56, kind: .snowAsh
                )
            case .castle:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration * 1.1,
                    swayAmplitude: CGFloat(7 + (i % 3) * 3), swayFrequency: 0.6,
                    size: CGSize(width: CGFloat(3 + i % 2), height: CGFloat(3 + i % 2)),
                    primaryColor: Theme.kingdomGoldBright, secondaryColor: Color(hex: "FDBA74"),
                    glowOpacity: 0.20, baseOpacity: 0.55, kind: .ember
                )
            case .village:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 16.0 + Double(i % 5) * 2.2,
                    swayAmplitude: CGFloat(9 + (i % 4) * 3), swayFrequency: 0.6,
                    size: CGSize(width: CGFloat(6 + i % 3), height: CGFloat(5 + i % 3)),
                    primaryColor: Color(hex: "FDE68A"), secondaryColor: Theme.mossBright,
                    glowOpacity: 0.08, baseOpacity: 0.58, kind: .leaf
                )
            case .forest:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration * 1.1,
                    swayAmplitude: CGFloat(10 + (i % 4) * 3), swayFrequency: 0.55,
                    size: CGSize(width: CGFloat(3.5 + Double(i % 3)), height: CGFloat(3.5 + Double(i % 3))),
                    primaryColor: Color(hex: "86EFAC"), secondaryColor: Color(hex: "A5F3FC"),
                    glowOpacity: 0.20, baseOpacity: 0.65, kind: .spore
                )
            case .general:
                let isLeaf = i % 3 == 0
                let w: CGFloat = isLeaf ? 6.5 : CGFloat(3 + i % 3)
                let h: CGFloat = isLeaf ? 5.5 : CGFloat(3 + i % 3)
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration * 1.1,
                    swayAmplitude: CGFloat(9 + (i % 4) * 3), swayFrequency: 0.6,
                    size: CGSize(width: w, height: h),
                    primaryColor: Color(hex: "A5F3FC"), secondaryColor: Theme.kingdomGoldBright,
                    glowOpacity: isLeaf ? 0.10 : 0.20, baseOpacity: 0.60, kind: isLeaf ? .leaf : .spore
                )
            }
        }
    }
}

/// Isolates 15 Hz CoreMotion observation to animated instances only so static modal sheets never re-render.
private struct ParallaxDrivenBackgroundScene<Content: View>: View {
    @ObservedObject private var parallaxTracker = MotionParallaxTracker.shared
    let content: (CGSize) -> Content

    var body: some View {
        content(parallaxTracker.offset)
    }
}

struct AnimatedBackgroundView: View {
    let backgroundType: BackgroundType
    /// Set to `false` behind live camera feeds, dense shops, or leaderboards to save GPU/battery and maintain sharp readability.
    var isAnimated: Bool = true

    @ObservedObject private var cache = BackgroundAssetCache.shared
    @ObservedObject private var eventBus = ASCIIBackgroundEventBus.shared
    @State private var isParallaxSubscribed = false
    @AppStorage("rpg_ascii_bg_mode_v5") private var storedModeRaw: String = ASCIIBackgroundMode.classic.rawValue
    @AppStorage("rpg_ascii_bg_look_v4") private var storedLookRaw: String = ASCIIBackgroundLook.ascii.rawValue

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(backgroundType: BackgroundType = .general, isAnimated: Bool = true) {
        self.backgroundType = backgroundType
        self.isAnimated = isAnimated
    }

    private var activeMode: ASCIIBackgroundMode {
        ASCIIBackgroundMode(rawValue: storedModeRaw) ?? .classic
    }

    private var activeLook: ASCIIBackgroundLook {
        ASCIIBackgroundLook(rawValue: storedLookRaw) ?? .ascii
    }

    private var shouldRunTimeline: Bool {
        isAnimated && !reduceMotion && scenePhase == .active && !eventBus.isSuspendedForCamera
    }

    var body: some View {
        Group {
            if shouldRunTimeline {
                ParallaxDrivenBackgroundScene { parallaxOffset in
                    TimelineView(.animation(minimumInterval: activeMode == .classic ? (1.0 / 30.0) : (1.0 / 12.0), paused: false)) { timeline in
                        backgroundScene(
                            time: timeline.date.timeIntervalSinceReferenceDate,
                            parallaxOffset: parallaxOffset
                        )
                    }
                }
            } else {
                backgroundScene(time: 0, parallaxOffset: .zero)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: backgroundType)
        .onAppear {
            syncParallaxSubscription(shouldRunTimeline)
        }
        .onChange(of: shouldRunTimeline) { _, active in
            syncParallaxSubscription(active)
        }
        .onDisappear {
            syncParallaxSubscription(false)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func syncParallaxSubscription(_ active: Bool) {
        guard active != isParallaxSubscribed else { return }
        isParallaxSubscribed = active
        if active {
            MotionParallaxTracker.shared.registerActive()
        } else {
            MotionParallaxTracker.shared.unregisterActive()
        }
    }

    @ViewBuilder
    private func backgroundScene(time: TimeInterval, parallaxOffset: CGSize) -> some View {
        GeometryReader { geo in
            let animateParallax = shouldRunTimeline
            let layout = computeWorldLayout(size: geo.size, time: time, animate: animateParallax, parallaxOffset: parallaxOffset)

            ZStack {
                baseArtworkLayer(size: geo.size, time: time, layout: layout)

                if activeMode != .classic {
                    digitizedASCIILayer(size: geo.size, time: time, parallaxOffset: parallaxOffset)
                }

                if shouldRunTimeline {
                    let _ = cache.vfxRevision
                    CanvasAtmosphericLayer(
                        type: backgroundType,
                        particles: cache.particles(for: backgroundType),
                        stars: BackgroundAssetCache.stars,
                        hotspots: activeMode == .classic ? [] : (cache.asciiScene(for: backgroundType)?.hotspots ?? []),
                        vfxAtlas: cache.vfxAtlas(),
                        look: activeLook,
                        enableASCIIAlive: activeMode != .classic,
                        strikeTimestamp: eventBus.lastStrikeTimestamp,
                        strikeIntensity: eventBus.strikeIntensity,
                        burstTimestamp: eventBus.burstTimestamp,
                        burstKind: eventBus.burstKind,
                        burstIntensity: eventBus.burstIntensity,
                        mood: eventBus.activeMood,
                        worldOrigin: layout.worldOrigin,
                        worldSize: layout.worldSize,
                        time: time
                    )
                }

                readabilityOverlay
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    private struct WorldLayout {
        let sourceImage: PlatformImage?
        let fillWidth: CGFloat
        let fillHeight: CGFloat
        let panX: CGFloat
        let panY: CGFloat
        let worldSize: CGSize
        let worldOrigin: CGPoint
    }

    private func computeWorldLayout(size: CGSize, time: TimeInterval, animate: Bool, parallaxOffset: CGSize) -> WorldLayout {
        guard let uiImage = cache.image(named: backgroundType.artworkAssetName) else {
            return WorldLayout(sourceImage: nil, fillWidth: size.width, fillHeight: size.height, panX: 0, panY: 0, worldSize: size, worldOrigin: .zero)
        }
        let imgAspect = uiImage.size.width / max(1.0, uiImage.size.height)
        let baseZoom: Double = (backgroundType == .arena) ? 1.032 : 1.065
        let zoom: CGFloat = animate ? CGFloat(baseZoom + 0.007 * sin(time * 0.08)) : CGFloat(baseZoom - 0.02)
        let fillHeight = max(size.height, size.width / imgAspect) * zoom
        let fillWidth = fillHeight * imgAspect
        let maxPanX = max(0.0, (fillWidth - size.width) * 0.48)
        let maxPanY = max(0.0, (fillHeight - size.height) * 0.44)

        let cinematicPanFrac: CGFloat = {
            guard animate else {
                switch backgroundType {
                case .tavern, .village: return -0.18
                case .trainingRuins: return -0.30
                case .shop: return -0.16
                case .general, .mountain: return -0.44
                default: return 0.0
                }
            }
            switch backgroundType {
            case .tavern, .village:
                return CGFloat(sin(time * 0.065) * 0.16 - 0.18)
            case .trainingRuins:
                return CGFloat(sin(time * 0.06 - 0.4) * 0.14 - 0.30)
            case .shop:
                return CGFloat(sin(time * 0.065) * 0.14 - 0.16)
            case .clanHall, .castle:
                return CGFloat(sin(time * 0.06) * 0.12 - 0.04)
            case .arena:
                return CGFloat(sin(time * 0.05) * 0.05)
            case .general, .mountain:
                return CGFloat(sin(time * 0.055) * 0.10 - 0.44)
            default:
                return CGFloat(sin(time * 0.06) * 0.12)
            }
        }()

        let rawPanX = cinematicPanFrac * maxPanX + parallaxOffset.width * 0.55
        let rawPanY = (animate ? CGFloat(cos(time * 0.075) * 2.5) : 0) + parallaxOffset.height * 0.40
        let panX = max(-maxPanX, min(maxPanX, rawPanX))
        let panY = max(-maxPanY, min(maxPanY, rawPanY))
        let origin = CGPoint(x: (size.width - fillWidth) * 0.5 + panX, y: (size.height - fillHeight) * 0.5 + panY)
        return WorldLayout(sourceImage: uiImage, fillWidth: fillWidth, fillHeight: fillHeight, panX: panX, panY: panY, worldSize: CGSize(width: fillWidth, height: fillHeight), worldOrigin: origin)
    }

    @ViewBuilder
    private func baseArtworkLayer(size: CGSize, time: TimeInterval, layout: WorldLayout) -> some View {
        let animateParallax = shouldRunTimeline

        let _ = cache.livingRevision
        if let uiImage = layout.sourceImage {
            let artworkOpacity: Double = {
                switch activeMode {
                case .livingASCII: return 0.12
                case .hybrid: return 0.35
                case .classic: return 1.0
                }
            }()

            let videoURL: URL? = {
                #if canImport(UIKit)
                return Bundle.main.url(forResource: "\(backgroundType.artworkAssetName)_loop", withExtension: "mp4")
                #else
                return nil
                #endif
            }()

            let bundle = animateParallax ? cache.livingBundle(for: backgroundType, sourceImage: uiImage) : nil
            let renderedBase = bundle?.baseImage ?? uiImage
            let patches = bundle?.patches ?? []

            ZStack {
                Theme.background
                #if canImport(UIKit)
                if let videoURL, activeMode != .livingASCII {
                    BundledLoopVideoBackdropView(url: videoURL, isPlaying: animateParallax)
                        .id(videoURL)
                        .frame(width: size.width, height: size.height)
                        .opacity(artworkOpacity)
                        .clipped()
                } else {
                    ZStack(alignment: .topLeading) {
                        Image(platformImage: renderedBase)
                            .resizable()
                            .frame(width: layout.fillWidth, height: layout.fillHeight)

                        if animateParallax && activeMode != .livingASCII && !patches.isEmpty {
                            LivingWarpCanvasLayer(
                                patches: patches,
                                canvasSize: layout.worldSize,
                                time: time
                            )
                        }
                    }
                    .frame(width: layout.fillWidth, height: layout.fillHeight)
                    .offset(x: layout.panX, y: layout.panY)
                    .opacity(artworkOpacity)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                }
                #else
                ZStack(alignment: .topLeading) {
                    Image(platformImage: renderedBase)
                        .resizable()
                        .frame(width: layout.fillWidth, height: layout.fillHeight)
                }
                .frame(width: layout.fillWidth, height: layout.fillHeight)
                .offset(x: layout.panX, y: layout.panY)
                .opacity(artworkOpacity)
                .frame(width: size.width, height: size.height)
                .clipped()
                #endif
            }
        } else {
            ZStack {
                Theme.background
                RadialGradient(
                    colors: [
                        (backgroundType.biome == .royalKingdom ? Theme.kingdomGold : Theme.mossMid).opacity(0.28),
                        Theme.primary.opacity(0.12),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 0,
                    endRadius: 480
                )
            }
        }
    }

    @ViewBuilder
    private func digitizedASCIILayer(size: CGSize, time: TimeInterval, parallaxOffset: CGSize) -> some View {
        let animateParallax = shouldRunTimeline
        let panX: CGFloat = animateParallax ? (CGFloat(sin(time * 0.21) * 7.0) + parallaxOffset.width * 1.3) : 0
        let panY: CGFloat = animateParallax ? (CGFloat(cos(time * 0.16) * 5.0) + parallaxOffset.height * 1.3) : 0
        let zoom: CGFloat = animateParallax ? CGFloat(1.06 + 0.012 * sin(time * 0.14)) : 1.03

        let _ = cache.clipRevision
        if let asciiImage = cache.asciiFrame(for: backgroundType, look: activeLook, time: time, animated: shouldRunTimeline) {
            Image(platformImage: asciiImage)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .scaleEffect(zoom)
                .offset(x: panX, y: panY)
                .opacity(activeMode == .livingASCII ? 0.98 : 0.94)
                .clipped()
        }
    }

    private var readabilityOverlay: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black.opacity(activeMode == .classic ? 0.28 : (activeMode == .livingASCII ? 0.42 : 0.36)),
                    Color.black.opacity(activeMode == .classic ? 0.03 : 0.08),
                    Color.black.opacity(activeMode == .classic ? 0.06 : 0.16),
                    Color.black.opacity(activeMode == .classic ? 0.36 : 0.54)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color.clear, Color.black.opacity(activeMode == .classic ? 0.22 : 0.36)],
                center: .center,
                startRadius: 180,
                endRadius: 560
            )
        }
    }
}

// MARK: - Asset Loading (Assets.car + Bundle Fallback)

fileprivate func loadBundledImage(named name: String) -> PlatformImage? {
    #if canImport(UIKit)
    if let img = UIImage(named: name, in: .main, compatibleWith: nil) {
        return img
    }
    if let path = Bundle.main.path(forResource: name, ofType: "png"),
       let img = UIImage(contentsOfFile: path) {
        return img
    }
    return nil
    #elseif canImport(AppKit)
    if let img = NSImage(named: name) {
        return img
    }
    if let path = Bundle.main.path(forResource: name, ofType: "png"),
       let img = NSImage(contentsOfFile: path) {
        return img
    }
    return nil
    #endif
}

extension Image {
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #elseif canImport(AppKit)
        self.init(nsImage: platformImage)
        #endif
    }
}

extension View {
    func loadLocalAvatar(named name: String) -> PlatformImage? {
        guard let resolvedName = BattleAvatar.canonicalName(name) else { return nil }
        return BattleAvatar.loadPlatformImage(named: resolvedName)
    }
}

// MARK: - 2.5D Boundary-Locked Warp Canvas & Veo 3 Video Player

private struct LivingWarpCanvasLayer: View {
    let patches: [LivingPatch]
    let canvasSize: CGSize
    let time: TimeInterval

    var body: some View {
        Canvas { context, _ in
            for patch in patches {
                let count = patch.frames.count
                guard count > 0 else { continue }
                let rect = CGRect(
                    x: patch.normRect.minX * canvasSize.width,
                    y: patch.normRect.minY * canvasSize.height,
                    width: patch.normRect.width * canvasSize.width,
                    height: patch.normRect.height * canvasSize.height
                )

                if count == 1 {
                    context.draw(Image(decorative: patch.frames[0], scale: 1.0), in: rect)
                    continue
                }

                let rawCycle = ((time + patch.phase) / max(0.5, patch.loopDuration)).truncatingRemainder(dividingBy: 1.0)
                let u = rawCycle < 0 ? rawCycle + 1.0 : rawCycle
                let exactIdx = u * Double(count)
                let i0 = Int(exactIdx.rounded(.down)) % count
                let i1 = (i0 + 1) % count
                let frac = exactIdx - floor(exactIdx)

                context.draw(Image(decorative: patch.frames[i0], scale: 1.0), in: rect)
                if frac > 0.02 {
                    var blended = context
                    blended.opacity = frac
                    blended.draw(Image(decorative: patch.frames[i1], scale: 1.0), in: rect)
                }
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .allowsHitTesting(false)
    }
}

#if canImport(UIKit)
private struct BundledLoopVideoBackdropView: UIViewRepresentable {
    let url: URL
    let isPlaying: Bool

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView(url: url)
        view.setPlaying(isPlaying)
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.setPlaying(isPlaying)
    }

    static func dismantleUIView(_ uiView: PlayerContainerView, coordinator: ()) {
        uiView.teardown()
    }

    final class PlayerContainerView: UIView {
        private let playerLayer = AVPlayerLayer()
        private let queuePlayer = AVQueuePlayer()
        private var looper: AVPlayerLooper?

        init(url: URL) {
            super.init(frame: .zero)
            backgroundColor = .clear
            queuePlayer.isMuted = true
            queuePlayer.preventsDisplaySleepDuringVideoPlayback = false
            queuePlayer.automaticallyWaitsToMinimizeStalling = false
            let item = AVPlayerItem(url: url)
            looper = AVPlayerLooper(player: queuePlayer, templateItem: item)
            playerLayer.player = queuePlayer
            playerLayer.videoGravity = .resizeAspectFill
            layer.addSublayer(playerLayer)
        }

        func teardown() {
            queuePlayer.pause()
            looper?.disableLooping()
            looper = nil
            queuePlayer.removeAllItems()
            playerLayer.player = nil
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            playerLayer.frame = bounds
        }

        func setPlaying(_ playing: Bool) {
            if playing {
                if queuePlayer.timeControlStatus != .playing {
                    queuePlayer.play()
                }
            } else {
                queuePlayer.pause()
            }
        }
    }
}
#endif

// MARK: - Lightweight Living ASCII + Atmospheric Canvas (Zero Per-Frame Shadow Passes)

private struct CanvasAtmosphericLayer: View {
    let type: BackgroundType
    let particles: [AmbientSeed]
    let stars: [StarSeed]
    let hotspots: [ASCIIHotspot]
    let vfxAtlas: ProceduralVFXAtlasBox?
    let look: ASCIIBackgroundLook
    let enableASCIIAlive: Bool
    let strikeTimestamp: TimeInterval
    let strikeIntensity: Double
    let burstTimestamp: TimeInterval
    let burstKind: BackgroundBurstKind
    let burstIntensity: Double
    let mood: ASCIIBackgroundMood
    let worldOrigin: CGPoint
    let worldSize: CGSize
    let time: TimeInterval

    private func worldPoint(_ normX: CGFloat, _ normY: CGFloat) -> CGPoint {
        CGPoint(x: worldOrigin.x + normX * worldSize.width, y: worldOrigin.y + normY * worldSize.height)
    }

    private var activeBurstEnergy: Double {
        let age = time - burstTimestamp
        guard burstTimestamp > 0, age >= 0, age < 1.35 else { return 0.0 }
        return (1.0 - age / 1.35) * burstIntensity
    }

    var body: some View {
        Canvas { context, canvasSize in
            drawSceneAtmosphere(in: &context, size: canvasSize, time: time)
            if enableASCIIAlive && !hotspots.isEmpty {
                drawLivingASCIIHotspots(in: &context, size: canvasSize, time: time)
                drawCRTScanSweep(in: &context, size: canvasSize, time: time)
            }
            drawCombatShockwave(in: &context, size: canvasSize, time: time)
            drawParticles(in: &context, size: canvasSize, time: time)
            drawForegroundLivingDetails(in: &context, size: canvasSize, time: time)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func drawCombatShockwave(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let strikeAge = time - strikeTimestamp
        if strikeTimestamp > 0, strikeAge >= 0, strikeAge < 0.48 {
            let p = CGFloat(strikeAge / 0.48)
            let maxR = max(size.width, size.height) * 0.72
            let radius = 36 + maxR * p
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.42)
            let ringRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            let ringAlpha = Double(1.0 - p) * 0.34 * min(1.5, strikeIntensity)
            let ringColor: Color = mood == .victory ? Theme.kingdomGoldBright : Theme.warning
            context.stroke(Path(ellipseIn: ringRect), with: .color(ringColor.opacity(ringAlpha)), lineWidth: 2.2)
        }
        if mood == .lowHealth {
            let dangerAlpha = 0.06 + 0.04 * (0.5 + 0.5 * sin(time * 3.8))
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.danger.opacity(dangerAlpha)))
        }
    }

    private func drawLivingASCIIHotspots(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let pulseGlyphs = look.pulseGlyphs
        let panX = CGFloat(sin(time * 0.21) * 7.0)
        let panY = CGFloat(cos(time * 0.16) * 5.0)
        let waveFront = (time * 0.22).truncatingRemainder(dividingBy: 1.4) - 0.2
        let smallFont = Font.system(size: 11.5, weight: .bold, design: .monospaced)
        let largeFont = Font.system(size: 13.0, weight: .bold, design: .monospaced)
        var resolvedCache: [String: GraphicsContext.ResolvedText] = [:]
        resolvedCache.reserveCapacity(16)

        for (index, spot) in hotspots.enumerated() {
            // Directional wave sweep synchronized with biome mood
            let waveCoord: Double = {
                switch type {
                case .clanHall, .shop, .castle:
                    return Double(spot.normX * 0.55 + spot.normY * 0.45)
                case .arena, .tavern:
                    return Double(1.0 - spot.normY)
                default:
                    return Double(spot.normX)
                }
            }()

            let dist = abs(waveCoord - waveFront)
            let waveBoost = max(0.0, 1.0 - dist * 5.5)
            let shimmer = 0.5 + 0.5 * sin(time * (2.1 + spot.intensity * 1.4) + spot.phase)
            let activation = shimmer * 0.55 + waveBoost * 0.65

            // Only paint currently energized glyphs so CPU stays under ~70 draws per frame
            guard activation > 0.62 else { continue }

            let gx = spot.normX * size.width + panX
            let gy = spot.normY * size.height + panY

            let glyphStep = Int((time * 4.0 + spot.phase * 3.0).rounded(.down))
            let symbol = waveBoost > 0.35
                ? pulseGlyphs[abs(glyphStep + index) % pulseGlyphs.count]
                : look.remap(character: spot.baseChar)

            let isLarge = waveBoost > 0.4
            let cacheKey = (isLarge ? "L:" : "S:") + symbol
            var resolved: GraphicsContext.ResolvedText
            if let cached = resolvedCache[cacheKey] {
                resolved = cached
            } else {
                let fresh = context.resolve(Text(symbol).font(isLarge ? largeFont : smallFont))
                resolvedCache[cacheKey] = fresh
                resolved = fresh
            }
            let alpha = min(0.95, 0.28 + activation * 0.58 * spot.intensity)
            resolved.shading = .color(spot.color.opacity(alpha))

            context.draw(resolved, at: CGPoint(x: gx, y: gy), anchor: .center)
        }
    }

    private func drawCRTScanSweep(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        // Subtle CRT scan band sweeping smoothly across the digitized canvas
        let sweepFrac = CGFloat((time * 0.11).truncatingRemainder(dividingBy: 1.25) - 0.125)
        let sweepY = sweepFrac * size.height
        let bandRect = CGRect(x: 0, y: sweepY - 34, width: size.width, height: 68)

        let bandColor: Color = {
            switch type.biome {
            case .tavernMoss: return Theme.mossBright
            case .royalKingdom: return Theme.kingdomGoldBright
            case .combatObsidian: return Theme.danger
            }
        }()

        context.fill(
            Path(bandRect),
            with: .linearGradient(
                Gradient(colors: [Color.clear, bandColor.opacity(0.055), Color.clear]),
                startPoint: CGPoint(x: 0, y: bandRect.minY),
                endPoint: CGPoint(x: 0, y: bandRect.maxY)
            )
        )
    }

    private func drawSceneAtmosphere(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let burst = activeBurstEnergy
        switch type {
        case .general, .mountain:
            drawStarfield(in: &context, size: size, time: time, maxYFraction: 0.42)
            // Slow majestic Aurora Borealis curtains across night sky
            for band in 0..<2 {
                let bColor: Color = band == 0 ? Color(hex: "34D399") : Color(hex: "818CF8")
                let phaseShift = Double(band) * 2.1
                var ribbon = Path()
                let baseY = size.height * (band == 0 ? 0.14 : 0.21)
                ribbon.move(to: CGPoint(x: -20, y: baseY + CGFloat(sin(time * 0.28 + phaseShift) * 14)))
                for step in 1...6 {
                    let fx = CGFloat(step) / 6.0
                    let x = fx * (size.width + 40) - 20
                    let y = baseY + CGFloat(sin(time * 0.34 + Double(fx) * 4.0 + phaseShift) * 20)
                    ribbon.addLine(to: CGPoint(x: x, y: y))
                }
                ribbon.addLine(to: CGPoint(x: size.width + 20, y: baseY + 75))
                ribbon.addLine(to: CGPoint(x: -20, y: baseY + 75))
                ribbon.closeSubpath()
                context.fill(
                    ribbon,
                    with: .linearGradient(
                        Gradient(colors: [bColor.opacity(0.11 + burst * 0.08), bColor.opacity(0.02), Color.clear]),
                        startPoint: CGPoint(x: size.width * 0.5, y: baseY - 25),
                        endPoint: CGPoint(x: size.width * 0.5, y: baseY + 80)
                    )
                )
            }
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.18),
                radius: size.width * 0.65,
                color: (type == .mountain ? Color(hex: "34D399") : Color(hex: "22D3EE")).opacity(0.07 + 0.03 * sin(time * 0.4) + burst * 0.10)
            )
            // Peaceful waterfall mist, additive caustics & cliff lantern pin-glows on rpg_bg_wilderness
            drawWaterCaustics(
                in: &context,
                center: worldPoint(0.818, 0.865),
                size: CGSize(width: worldSize.width * 0.17, height: worldSize.height * 0.095),
                time: time,
                phase: 0.4,
                opacity: 0.34
            )
            let wildMist = worldPoint(0.812, 0.825)
            for m in 0..<2 {
                let mp = (time * 0.18 + Double(m) * 0.5).truncatingRemainder(dividingBy: 1.0)
                drawRadialGlow(
                    in: &context,
                    center: CGPoint(x: wildMist.x + CGFloat(sin(time * 0.8 + Double(m)) * 8), y: wildMist.y - CGFloat(mp) * 26),
                    radius: 18 + CGFloat(mp) * 16,
                    color: Color(hex: "A5F3FC").opacity(sin(mp * .pi) * 0.16)
                )
            }
            for (lx, ly, ph) in [(0.268 as CGFloat, 0.805 as CGFloat, 0.4), (0.342, 0.785, 1.8), (0.580, 0.768, 3.1), (0.800, 0.638, 4.4)] {
                let g = 0.72 + 0.28 * sin(time * 1.45 + ph)
                drawRadialGlow(in: &context, center: worldPoint(lx, ly), radius: 20 * CGFloat(g), color: Color(hex: "FBBF24").opacity(0.20 * g))
            }

        case .tavern, .village:
            let celebrationBoost = (burstKind == .celebration ? burst * 0.18 : 0.0)
            let hearthPulse = 0.72 + 0.18 * sin(time * 1.45) + 0.10 * cos(time * 2.3)
            // Fireplace blaze at right stone hearth (worldPoint(0.935, 0.586) on bg_tavern)
            drawLivingFlame(in: &context, origin: worldPoint(0.935, 0.586), scale: 1.15, time: time, phase: 0.2, sparkBoost: celebrationBoost)
            drawRadialGlow(
                in: &context,
                center: worldPoint(0.88, 0.62),
                radius: max(size.width, size.height) * 0.42,
                color: Color(hex: "F97316").opacity(0.11 + 0.06 * hearthPulse + celebrationBoost * 0.5)
            )
            // Foreground & back table candle flames + wall torches calibrated to bg_tavern
            drawLivingFlame(in: &context, origin: worldPoint(0.513, 0.648), scale: 0.34, time: time, phase: 1.1, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.214, 0.568), scale: 0.28, time: time, phase: 2.3, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.631, 0.366), scale: 0.30, time: time, phase: 3.0, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.428, 0.432), scale: 0.22, time: time, phase: 1.8, sparkBoost: 0.0)
            drawRadialGlow(in: &context, center: worldPoint(0.261, 0.025), radius: 42, color: Color(hex: "FBBF24").opacity(0.16 + 0.05 * hearthPulse))

            // Gentle soft rising steam curls from fireplace kettle & main table mugs
            let steamOrigins = [worldPoint(0.576, 0.618), worldPoint(0.376, 0.592), worldPoint(0.905, 0.495)]
            for (idx, originPt) in steamOrigins.enumerated() {
                for wisp in 0..<2 {
                    let prog = (time * 0.14 + Double(idx) * 0.33 + Double(wisp) * 0.5).truncatingRemainder(dividingBy: 1.0)
                    let sx = originPt.x + CGFloat(sin(time * 0.95 + Double(wisp) * 2.0 + Double(prog) * 3.5) * (4 + Double(prog) * 7))
                    let sy = originPt.y - CGFloat(prog) * 56.0
                    let sa = sin(prog * .pi) * (0.11 + celebrationBoost * 0.10)
                    drawRadialGlow(
                        in: &context,
                        center: CGPoint(x: sx, y: sy),
                        radius: 8 + CGFloat(prog) * 11,
                        color: Color(hex: "FEF3C7").opacity(sa)
                    )
                }
            }

        case .trainingRuins, .forest:
            let windBoost = (burstKind == .windGust ? burst : 0.0)
            let calmPulse = 0.5 + 0.5 * sin(time * 0.72)
            // Volumetric sun shafts aligned with bg_training_ruins diagonal sun angle
            for beamIndex in 0..<3 {
                let bx = size.width * (0.28 + CGFloat(beamIndex) * 0.22)
                let shimmer = 0.040 + 0.028 * sin(time * 0.36 + Double(beamIndex) * 1.4) + windBoost * 0.03
                var beam = Path()
                beam.move(to: CGPoint(x: bx + size.width * 0.24, y: -40))
                beam.addLine(to: CGPoint(x: bx + size.width * 0.36, y: -40))
                beam.addLine(to: CGPoint(x: bx - size.width * 0.14, y: size.height * 0.78))
                beam.addLine(to: CGPoint(x: bx - size.width * 0.30, y: size.height * 0.78))
                beam.closeSubpath()
                context.fill(
                    beam,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(hex: "FEF08A").opacity(shimmer * 1.25),
                            Color(hex: "A7F3D0").opacity(shimmer * 0.35),
                            Color.clear
                        ]),
                        startPoint: CGPoint(x: bx + size.width * 0.30, y: 0),
                        endPoint: CGPoint(x: bx - size.width * 0.22, y: size.height * 0.75)
                    )
                )
            }
            if type == .trainingRuins {
                // Ancient ruins magic rune circles & carved arch radiance
                drawRadialGlow(in: &context, center: worldPoint(0.367, 0.637), radius: size.width * 0.18, color: Color(hex: "38BDF8").opacity(0.08 + 0.06 * calmPulse + windBoost * 0.10))
                drawRadialGlow(in: &context, center: worldPoint(0.183, 0.725), radius: size.width * 0.16, color: Color(hex: "FBBF24").opacity(0.07 + 0.05 * (1.0 - calmPulse)))
                drawRadialGlow(in: &context, center: worldPoint(0.115, 0.478), radius: size.width * 0.12, color: Color(hex: "FDE047").opacity(0.08 + 0.05 * calmPulse))

                // Additive procedural water caustics strictly over turquoise pool & waterfall plunge
                let lakePt = worldPoint(0.815, 0.755)
                let splashPt = worldPoint(0.848, 0.625)
                drawWaterCaustics(
                    in: &context,
                    center: lakePt,
                    size: CGSize(width: worldSize.width * 0.20, height: worldSize.height * 0.105),
                    time: time,
                    phase: 0.0,
                    opacity: 0.40 + windBoost * 0.14
                )
                drawWaterCaustics(
                    in: &context,
                    center: worldPoint(0.850, 0.525),
                    size: CGSize(width: worldSize.width * 0.065, height: worldSize.height * 0.155),
                    time: time * 1.45,
                    phase: 0.6,
                    opacity: 0.36
                )
                for ring in 0..<2 {
                    let rp = (time * 0.22 + Double(ring) * 0.5).truncatingRemainder(dividingBy: 1.0)
                    let rw = 26 + CGFloat(rp) * 92
                    let rh = 10 + CGFloat(rp) * 30
                    let rippleRect = CGRect(x: lakePt.x - rw * 0.5, y: lakePt.y - rh * 0.5, width: rw, height: rh)
                    context.stroke(
                        Path(ellipseIn: rippleRect),
                        with: .color(Color(hex: "BAE6FD").opacity(sin(rp * .pi) * 0.22)),
                        lineWidth: 1.15
                    )
                }
                for mist in 0..<3 {
                    let mp = (time * 0.20 + Double(mist) * 0.33).truncatingRemainder(dividingBy: 1.0)
                    let mx = splashPt.x + CGFloat(sin(time * 0.8 + Double(mist) * 2.1) * 12)
                    let my = splashPt.y - CGFloat(mp) * 32
                    drawRadialGlow(
                        in: &context,
                        center: CGPoint(x: mx, y: my),
                        radius: 18 + CGFloat(mp) * 18,
                        color: Color(hex: "ECFEFF").opacity(sin(mp * .pi) * 0.15)
                    )
                }
            }
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.74, y: size.height * 0.14),
                radius: size.width * 0.52,
                color: Theme.mossBright.opacity(0.06 + 0.03 * calmPulse)
            )

        case .arena:
            // Rock-solid masonry preserved: additive procedural FBM fire plumes + sword/mace clash glint!
            let heatBoost = burst * 0.25
            drawRadialGlow(
                in: &context,
                center: worldPoint(0.671, 0.305),
                radius: size.width * 0.48,
                color: Color(hex: "FBBF24").opacity(0.09 + 0.04 * sin(time * 0.42) + heatBoost * 0.35)
            )
            // Subtle sunlit arena dust drift across coliseum battle sand
            drawRadialGlow(
                in: &context,
                center: worldPoint(0.50 + CGFloat(sin(time * 0.22) * 0.03), 0.72),
                radius: size.width * 0.32,
                color: Color(hex: "FDE68A").opacity(0.07 + 0.03 * sin(time * 0.65))
            )
            // Left & right foreground braziers + upper wall torches
            drawLivingFlame(in: &context, origin: worldPoint(0.277, 0.755), scale: 1.10, time: time, phase: 0.3, sparkBoost: heatBoost)
            drawLivingFlame(in: &context, origin: worldPoint(0.788, 0.745), scale: 1.10, time: time, phase: 1.9, sparkBoost: heatBoost)
            drawLivingFlame(in: &context, origin: worldPoint(0.092, 0.647), scale: 0.68, time: time, phase: 2.7, sparkBoost: 0.0)
            for (tx, ty, tp) in [(0.382 as CGFloat, 0.515 as CGFloat, 0.8), (0.485, 0.465, 2.0), (0.545, 0.450, 3.1), (0.652, 0.440, 4.2)] {
                drawLivingFlame(in: &context, origin: worldPoint(tx, ty), scale: 0.20, time: time, phase: tp, sparkBoost: 0.0)
            }
            // Sword vs mace steel spark synced with 3.0s counter-phase combatSpar lunge
            let sparPhase = (time / 3.0).truncatingRemainder(dividingBy: 1.0)
            let clashDelta = min(abs(sparPhase - 0.25), abs(sparPhase - 0.75))
            if clashDelta < 0.09 {
                let flare = (1.0 - clashDelta / 0.09)
                let clashPt = worldPoint(0.518, 0.678)
                drawRadialGlow(in: &context, center: clashPt, radius: 18 * CGFloat(flare), color: Color(hex: "FEF9C3").opacity(0.55 * flare))
            }

        case .clanHall, .castle:
            let goldPulse = 0.5 + 0.5 * sin(time * 0.85)
            // Cathedral stained-glass center light shafts
            let rays: [(CGFloat, Color)] = [(0.42, Color(hex: "38BDF8")), (0.50, Color(hex: "FBBF24")), (0.58, Color(hex: "F43F5E"))]
            for (rx, rCol) in rays {
                var shaft = Path()
                shaft.move(to: CGPoint(x: size.width * (rx - 0.03), y: size.height * 0.20))
                shaft.addLine(to: CGPoint(x: size.width * (rx + 0.03), y: size.height * 0.20))
                shaft.addLine(to: CGPoint(x: size.width * (rx + 0.11), y: size.height * 0.84))
                shaft.addLine(to: CGPoint(x: size.width * (rx - 0.11), y: size.height * 0.84))
                shaft.closeSubpath()
                context.fill(
                    shaft,
                    with: .linearGradient(
                        Gradient(colors: [rCol.opacity(0.08 + 0.035 * goldPulse), rCol.opacity(0.015), Color.clear]),
                        startPoint: CGPoint(x: size.width * rx, y: size.height * 0.20),
                        endPoint: CGPoint(x: size.width * rx, y: size.height * 0.84)
                    )
                )
            }
            // Calibrated strictly to bg_clan_hall_grid sconces, banquet candelabras & right stone fireplace
            drawLivingFlame(in: &context, origin: worldPoint(0.453, 0.432), scale: 0.34, time: time, phase: 0.4, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.558, 0.432), scale: 0.34, time: time, phase: 1.7, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.200, 0.555), scale: 0.36, time: time, phase: 2.5, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.795, 0.555), scale: 0.36, time: time, phase: 0.9, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.500, 0.618), scale: 0.32, time: time, phase: 2.9, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.500, 0.692), scale: 0.32, time: time, phase: 3.6, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.902, 0.725), scale: 0.85, time: time, phase: 1.2, sparkBoost: 0.0)
            // Soft arcane rune shimmer on side columns (calibrated to x=0.165 and x=0.815)
            for i in 0..<3 {
                let runeGlow = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * 0.95 - Double(i) * 0.9))
                drawRadialGlow(in: &context, center: worldPoint(0.165, 0.30 + CGFloat(i) * 0.075), radius: 14, color: Color(hex: "38BDF8").opacity(0.16 * runeGlow))
                drawRadialGlow(in: &context, center: worldPoint(0.815, 0.31 + CGFloat(i) * 0.075), radius: 14, color: Color(hex: "38BDF8").opacity(0.16 * runeGlow))
            }

        case .shop:
            let goldPulse = 0.5 + 0.5 * sin(time * 0.9)
            let extraForge = (burstKind == .forgeHammer ? burst : 0.0)
            let anvilPt = worldPoint(0.635, 0.455)
            // Blacksmith hearth fire & wall torches calibrated to bg_shop_grid
            drawLivingFlame(in: &context, origin: worldPoint(0.678, 0.409), scale: 0.92, time: time, phase: 0.5, sparkBoost: extraForge * 0.4)
            drawLivingFlame(in: &context, origin: worldPoint(0.437, 0.313), scale: 0.40, time: time, phase: 1.6, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.799, 0.325), scale: 0.40, time: time, phase: 2.8, sparkBoost: 0.0)
            drawLivingFlame(in: &context, origin: worldPoint(0.120, 0.340), scale: 0.40, time: time, phase: 3.4, sparkBoost: 0.0)
            // Gentle glowing enchanted armor suits & warm forge ambient wash
            drawRadialGlow(in: &context, center: anvilPt, radius: size.width * 0.28, color: Color(hex: "F97316").opacity(0.09 + 0.04 * goldPulse + extraForge * 0.16))
            drawLivingFlame(in: &context, origin: worldPoint(0.835, 0.525), scale: 0.65, time: time, phase: 1.2, sparkBoost: 0.0, coolMagic: true)
            drawLivingFlame(in: &context, origin: worldPoint(0.945, 0.525), scale: 0.65, time: time, phase: 2.4, sparkBoost: 0.0, coolMagic: false)

            // Phase-locked anvil sparks firing strictly at p = 0.52 (exact blacksmith hammer strike moment in 3.3s loop!)
            let hammerCycle = (time / 3.3).truncatingRemainder(dividingBy: 1.0)
            let postHit = (hammerCycle >= 0.52) ? (hammerCycle - 0.52) : (hammerCycle + 0.48)
            if postHit < 0.34 || extraForge > 0.1 {
                let dt = CGFloat(min(0.42, extraForge > 0.1 ? (1.0 - burst) * 0.45 : (postHit / 0.34) * 0.42))
                let fade = Double(max(0.0, 1.0 - dt / 0.42)) * (extraForge > 0.1 ? 0.92 : 0.72)
                drawRadialGlow(in: &context, center: anvilPt, radius: 24 * (1.0 - dt * 1.4), color: Color(hex: "FEF08A").opacity(fade * 0.65))
                for s in 0..<12 {
                    let angle = -0.35 - Double(s % 6) * 0.44 - Double((s * 17) % 10) * 0.04
                    let speed = CGFloat(60 + (s * 29) % 90)
                    let vx = cos(angle) * Double(speed)
                    let vy = sin(angle) * Double(speed)
                    let px = anvilPt.x + CGFloat(vx) * dt * 1.8
                    let py = anvilPt.y + CGFloat(vy) * dt * 1.6 + 150.0 * dt * dt
                    let sz = CGFloat(2.0 + Double(s % 3) * 0.65)
                    context.fill(
                        Path(ellipseIn: CGRect(x: px - sz * 0.5, y: py - sz * 0.5, width: sz, height: sz)),
                        with: .color(Color(hex: s % 2 == 0 ? "FEF08A" : "F97316").opacity(fade))
                    )
                }
            }
        }
    }

    private func drawWaterCaustics(
        in context: inout GraphicsContext,
        center: CGPoint,
        size: CGSize,
        time: TimeInterval,
        phase: Double,
        opacity: Double
    ) {
        guard let frames = vfxAtlas?.causticFrames, !frames.isEmpty else { return }
        let u = ((time * 0.38 + phase).truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)
        let exact = u * Double(frames.count)
        let i0 = Int(exact.rounded(.down)) % frames.count
        let i1 = (i0 + 1) % frames.count
        let frac = exact - floor(exact)
        let rect = CGRect(x: center.x - size.width * 0.5, y: center.y - size.height * 0.5, width: size.width, height: size.height)

        var addCtx = context
        addCtx.blendMode = .plusLighter
        addCtx.opacity = opacity * (1.0 - frac * 0.5)
        addCtx.draw(Image(decorative: frames[i0], scale: 1.0), in: rect)
        if frac > 0.05 {
            addCtx.opacity = opacity * frac * 0.85
            addCtx.draw(Image(decorative: frames[i1], scale: 1.0), in: rect)
        }
    }

    private func drawLivingFlame(
        in context: inout GraphicsContext,
        origin: CGPoint,
        scale: CGFloat,
        time: TimeInterval,
        phase: Double,
        sparkBoost: Double,
        coolMagic: Bool = false
    ) {
        let swayBreath = sin(time * 2.1 + phase) * 0.55 + cos(time * 3.1 + phase * 1.4) * 0.45
        let haloR = (30.0 + CGFloat(swayBreath) * 4.0) * scale
        drawRadialGlow(
            in: &context,
            center: CGPoint(x: origin.x, y: origin.y - 10 * scale),
            radius: haloR,
            color: Color(hex: coolMagic ? "38BDF8" : "F97316").opacity(0.18 + 0.05 * swayBreath + sparkBoost * 0.14)
        )

        let spriteFrames = coolMagic ? vfxAtlas?.magicFireFrames : vfxAtlas?.warmFireFrames
        if let frames = spriteFrames, !frames.isEmpty {
            let u = (((time * 0.52) + phase * 0.15).truncatingRemainder(dividingBy: 1.0) + 1.0).truncatingRemainder(dividingBy: 1.0)
            let exact = u * Double(frames.count)
            let i0 = Int(exact.rounded(.down)) % frames.count
            let i1 = (i0 + 1) % frames.count
            let frac = exact - floor(exact)
            let fw = 36.0 * scale
            let fh = 48.0 * scale
            let rect = CGRect(x: origin.x - fw * 0.5, y: origin.y - fh * 0.84, width: fw, height: fh)

            var flameCtx = context
            flameCtx.blendMode = .plusLighter
            flameCtx.opacity = min(0.95, 0.68 + sparkBoost * 0.22) * (1.0 - frac * 0.45)
            flameCtx.draw(Image(decorative: frames[i0], scale: 1.0), in: rect)
            if frac > 0.05 {
                flameCtx.opacity = min(0.95, 0.68 + sparkBoost * 0.22) * frac * 0.85
                flameCtx.draw(Image(decorative: frames[i1], scale: 1.0), in: rect)
            }
        }

        // Calm ascending curl-drifted embers from flame tip
        for e in 0..<3 {
            let p = (time * 0.46 + phase * 0.3 + Double(e) * 0.33).truncatingRemainder(dividingBy: 1.0)
            let ex = origin.x + CGFloat(sin(time * 1.9 + Double(e) * 2.4 + phase) * 7.5) * scale
            let ey = origin.y - CGFloat(10.0 + p * 38.0) * scale
            let ea = sin(p * .pi) * (0.56 + sparkBoost * 0.28)
            let es = CGFloat(1.7) * max(0.7, scale * 0.8)
            context.fill(
                Path(ellipseIn: CGRect(x: ex - es * 0.5, y: ey - es * 0.5, width: es, height: es)),
                with: .color(Color(hex: coolMagic ? "BAE6FD" : "FEF08A").opacity(ea))
            )
        }
    }

    private func drawForegroundLivingDetails(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let burst = activeBurstEnergy

        switch type {
        case .trainingRuins, .forest:
            // Soft misty sun-dappled haze & serene drifting forest wisps (painted foliage itself sways naturally via windFoliage warp)
            let windBoost = 1.0 + (burstKind == .windGust ? burst * 0.45 : 0.0)
            for wisp in 0..<4 {
                let p = (time * 0.085 * windBoost + Double(wisp) * 0.25).truncatingRemainder(dividingBy: 1.0)
                let gx = size.width * (0.14 + CGFloat(wisp) * 0.23) + CGFloat(sin(time * 0.45 + Double(wisp)) * 18.0)
                let gy = size.height * (0.86 - CGFloat(p) * 0.14)
                drawRadialGlow(
                    in: &context,
                    center: CGPoint(x: gx, y: gy),
                    radius: 34 + CGFloat(sin(p * .pi) * 18.0),
                    color: Color(hex: wisp % 2 == 0 ? "A7F3D0" : "ECFEFF").opacity(sin(p * .pi) * 0.075)
                )
            }

            // Serene pale-gold forest wisps gliding calmly through sunlight
            for w in 0..<3 {
                let t = time * (0.14 + Double(w) * 0.035) + Double(w) * 2.4
                let wx = size.width * (0.20 + 0.60 * CGFloat(0.5 + 0.45 * sin(t)))
                let wy = size.height * (0.26 + 0.48 * CGFloat(0.5 + 0.42 * cos(t * 1.15 + Double(w))))
                let glowA = 0.24 + 0.24 * sin(time * 1.2 + Double(w) * 2.0)
                drawRadialGlow(in: &context, center: CGPoint(x: wx, y: wy), radius: 13, color: Color(hex: w == 0 ? "FDE68A" : "A5F3FC").opacity(glowA))
                context.fill(Path(ellipseIn: CGRect(x: wx - 1.8, y: wy - 1.8, width: 3.6, height: 3.6)), with: .color(Color.white.opacity(0.65)))
            }

        case .arena:
            // Two distant coliseum birds soaring slowly across upper sunset clouds
            for bird in 0..<2 {
                let prog = (time * (0.036 + Double(bird) * 0.012) + Double(bird) * 0.48).truncatingRemainder(dividingBy: 1.0)
                let bx = CGFloat(-30) + CGFloat(prog) * (size.width + 60)
                let by = size.height * (0.09 + CGFloat(bird) * 0.038) + CGFloat(sin(time * 0.55 + Double(bird)) * 8.0)
                let flap = CGFloat(sin(time * 2.1 + Double(bird) * 2.2) * 3.2)
                let span: CGFloat = CGFloat(8 - bird * 2)
                var wing = Path()
                wing.move(to: CGPoint(x: bx - span, y: by + flap))
                wing.addQuadCurve(to: CGPoint(x: bx, y: by), control: CGPoint(x: bx - span * 0.5, y: by - 2.6 - flap * 0.35))
                wing.addQuadCurve(to: CGPoint(x: bx + span, y: by + flap), control: CGPoint(x: bx + span * 0.5, y: by - 2.6 - flap * 0.35))
                context.stroke(wing, with: .color(Color(hex: "24110D").opacity(0.42)), lineWidth: 1.4)
            }

        case .tavern, .village, .general, .mountain, .clanHall, .castle, .shop:
            break
        }
    }

    private func drawStarfield(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, maxYFraction: CGFloat) {
        for star in stars {
            let twinkle = 0.45 + 0.55 * (0.5 + 0.5 * sin(time * star.speed * 0.55 + star.phase))
            let pt = CGPoint(x: star.x * size.width, y: star.y * size.height * maxYFraction)
            let rect = CGRect(x: pt.x, y: pt.y, width: star.size, height: star.size)
            var path = Path()
            path.addEllipse(in: rect)
            context.fill(path, with: .color(Color.white.opacity(twinkle * 0.62)))
        }
    }

    private func drawRadialGlow(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [color, color.opacity(0.35), Color.clear]),
                center: center,
                startRadius: 0,
                endRadius: radius
            )
        )
    }

    private func drawParticles(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for seed in particles {
            let raw = (seed.phase + time / seed.cycleDuration).truncatingRemainder(dividingBy: 1.0)
            let u = raw < 0 ? raw + 1.0 : raw

            let edgeIn = min(1.0, u / 0.10)
            let edgeOut = min(1.0, (1.0 - u) / 0.14)
            let envelope = edgeIn * edgeOut

            let xBase: CGFloat
            let yBase: CGFloat

            switch seed.kind {
            case .ember, .spore, .dustMote:
                let sway = CGFloat(sin(time * seed.swayFrequency + seed.phase * 12.0)) * seed.swayAmplitude
                xBase = seed.startX * size.width + sway
                yBase = (1.0 - CGFloat(u)) * (size.height + 60) - 30

            case .leaf, .snowAsh:
                if seed.kind == .leaf {
                    let dropProgress = CGFloat(u)
                    let breezeDrift = CGFloat(sin(time * seed.swayFrequency + seed.phase * 9.0)) * (seed.swayAmplitude * 1.5)
                    xBase = ((seed.startX * 1.15 - 0.1) * size.width) + breezeDrift - dropProgress * 95.0
                    yBase = dropProgress * (size.height + 90) - 45
                } else {
                    let horizontalDrift = CGFloat(u) * (size.width + 80) - 40
                    let flutter = CGFloat(sin(time * seed.swayFrequency + seed.phase * 10.0)) * seed.swayAmplitude
                    xBase = horizontalDrift
                    yBase = ((seed.startX * 0.75 + 0.12) * size.height) + flutter + CGFloat(u) * 85
                }

            case .sparkle:
                xBase = seed.startX * size.width
                yBase = (0.18 + CGFloat(seed.phase) * 0.64) * size.height
            }

            let pulseWave = 0.72 + 0.28 * sin(time * (1.8 + seed.swayFrequency * 0.4) + seed.phase * 9.0)
            let finalOpacity: Double = seed.kind == .sparkle
                ? seed.baseOpacity * pow(max(0, sin(time * 2.2 + seed.phase * 17.0)), 3.0)
                : seed.baseOpacity * envelope * pulseWave

            guard finalOpacity > 0.03 else { continue }

            let color = (seed.index.isMultiple(of: 2) ? seed.primaryColor : seed.secondaryColor).opacity(min(0.92, finalOpacity))

            if seed.glowOpacity > 0.15 {
                let haloR = max(seed.size.width, seed.size.height) * 1.9
                let haloRect = CGRect(x: xBase - haloR, y: yBase - haloR, width: haloR * 2, height: haloR * 2)
                context.fill(Path(ellipseIn: haloRect), with: .color(color.opacity(seed.glowOpacity * 0.45)))
            }

            let rect = CGRect(
                x: xBase - seed.size.width * 0.5,
                y: yBase - seed.size.height * 0.5,
                width: seed.size.width,
                height: seed.size.height
            )

            switch seed.kind {
            case .sparkle:
                let r = seed.size.width * (0.8 + 0.35 * sin(time * 3.0 + seed.phase))
                var star = Path()
                star.move(to: CGPoint(x: xBase, y: yBase - r))
                star.addQuadCurve(to: CGPoint(x: xBase + r, y: yBase), control: CGPoint(x: xBase + r * 0.16, y: yBase - r * 0.16))
                star.addQuadCurve(to: CGPoint(x: xBase, y: yBase + r), control: CGPoint(x: xBase + r * 0.16, y: yBase + r * 0.16))
                star.addQuadCurve(to: CGPoint(x: xBase - r, y: yBase), control: CGPoint(x: xBase - r * 0.16, y: yBase + r * 0.16))
                star.addQuadCurve(to: CGPoint(x: xBase, y: yBase - r), control: CGPoint(x: xBase - r * 0.16, y: yBase - r * 0.16))
                context.fill(star, with: .color(color))

            case .leaf:
                let spin = time * (1.8 + seed.swayFrequency * 0.6) + seed.phase * 10.0
                let lw = seed.size.width * 1.15
                let lh = max(4.5, seed.size.height * (0.45 + 0.55 * abs(cos(spin * 0.7))))
                var leaf = Path()
                leaf.move(to: CGPoint(x: -lw * 0.6, y: 0))
                leaf.addQuadCurve(to: CGPoint(x: lw * 0.65, y: 0), control: CGPoint(x: 0, y: -lh * 0.85))
                leaf.addQuadCurve(to: CGPoint(x: -lw * 0.6, y: 0), control: CGPoint(x: 0, y: lh * 0.85))
                leaf.closeSubpath()
                let angle = CGFloat(spin) * 0.45
                let transform = CGAffineTransform(translationX: xBase, y: yBase).rotated(by: angle)
                context.fill(leaf.applying(transform), with: .color(color))

            case .ember, .spore, .dustMote, .snowAsh:
                var dot = Path()
                dot.addEllipse(in: rect)
                context.fill(dot, with: .color(color))
            }
        }
    }
}

struct CloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.minY + rect.height * 0.2),
            control: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.4)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + rect.width * 0.65, y: rect.minY),
            control: CGPoint(x: rect.minX + rect.width * 0.45, y: rect.minY + rect.height * 0.1)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.minX + rect.width * 0.85, y: rect.minY + rect.height * 0.3)
        )
        path.closeSubpath()
        return path
    }
}

/// Static/Reduce-motion aware twinkling stars overlay.
struct StarsOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if !reduceMotion && scenePhase == .active {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { timeline in
                    starsCanvas(t: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                starsCanvas(t: 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func starsCanvas(t: TimeInterval) -> some View {
        Canvas { context, size in
            for i in 0..<32 {
                let px = CGFloat(((i * 31 + 11) % 98) + 1) / 100.0 * size.width
                let py = CGFloat(((i * 47 + 5) % 96) + 2) / 100.0 * size.height * 0.42
                let sz = CGFloat(1.2 + Double(i % 3) * 0.5)
                let twinkle = reduceMotion ? 0.6 : (0.3 + 0.7 * (0.5 + 0.5 * sin(t * 1.6 + Double(i))))
                var p = Path()
                p.addEllipse(in: CGRect(x: px, y: py, width: sz, height: sz))
                context.fill(p, with: .color(Color.white.opacity(twinkle * 0.72)))
            }
        }
    }
}
