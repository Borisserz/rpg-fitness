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
    case livingASCII = "living_ascii"
    case hybrid = "hybrid"
    case classic = "classic"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .livingASCII: return "ASCII"
        case .hybrid: return "Hybrid"
        case .classic: return "Art"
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

/// Event bus allowing combat VFX (`ORFXStrikeFeed`) or workout state to ripple cleanly through the active ASCII backdrop.
@MainActor
final class ASCIIBackgroundEventBus: ObservableObject {
    static let shared = ASCIIBackgroundEventBus()

    @Published var lastStrikeTimestamp: TimeInterval = 0
    @Published var strikeIntensity: Double = 1.0
    @Published var activeMood: ASCIIBackgroundMood = .idle
    @Published private(set) var isSuspendedForCamera: Bool = false
    private var activeCameraCount: Int = 0

    nonisolated deinit {}
    private init() {}

    func triggerStrike(intensity: Double = 1.0) {
        lastStrikeTimestamp = Date().timeIntervalSinceReferenceDate
        strikeIntensity = max(0.6, min(2.0, intensity))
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

    private let asciiClipCache: NSCache<NSString, ASCIIClipCacheBox> = {
        let cache = NSCache<NSString, ASCIIClipCacheBox>()
        cache.countLimit = 3
        cache.totalCostLimit = 48 * 1024 * 1024 // 48 MB ceiling so 2-3 tabs stay cached without thrashing
        return cache
    }()
    private var particleCache: [BackgroundType: [AmbientSeed]] = [:]
    private let imageCache: NSCache<NSString, PlatformImage> = {
        let cache = NSCache<NSString, PlatformImage>()
        cache.countLimit = 12
        return cache
    }()
    private var isLoadingScenes = false
    private var pendingClips = Set<ASCIITextureKey>()
    private var cacheGeneration: UInt64 = 0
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
                // Evict cached animated ASCII bitmaps and bump generation so in-flight
                // detached renders do not repopulate the cache right after a memory warning.
                self.cacheGeneration &+= 1
                self.asciiClipCache.removeAllObjects()
                self.pendingClips.removeAll()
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
                let frameImage = renderer.image { ctx in
                    UIColor.clear.setFill()
                    ctx.fill(CGRect(origin: .zero, size: canvasSize))

                    var attrs: [NSAttributedString.Key: Any] = [.font: font]
                    for y in 0..<rowCount {
                        let gRow = scene.glyphRows[y]
                        let cRow = y < scene.rgbRows.count ? scene.rgbRows[y] : []
                        let colCount = min(scene.cols, gRow.count)
                        let ny = Double(y) / Double(max(1, scene.rows))
                        let scan: CGFloat = y.isMultiple(of: 2) ? 0.90 : 1.08
                        let py = CGFloat(y) * cellH

                        for x in 0..<colCount {
                            guard let baseRank = asciiRampRank(for: gRow[x]) else { continue }
                            let nx = Double(x) / Double(max(1, scene.cols))
                            let wave = asciiWaveOffset(nx: nx, ny: ny, phase: phase, type: type)
                            let animRank = max(0, min(maxRank, Int((Double(baseRank) + wave * 1.45).rounded())))

                            let rgb = x < cRow.count ? cRow[x] : ASCIIRGB(r: 0.2, g: 0.25, b: 0.35)
                            let resolvedRGB: ASCIIRGB
                            if look == .cashmere {
                                switch animRank {
                                case 6...7: resolvedRGB = ASCIIRGB(r: 0.937, g: 0.890, b: 0.827) // #EFE3D3 Oat highlight
                                case 4...5: resolvedRGB = ASCIIRGB(r: 0.984, g: 0.749, b: 0.141) // #FBBF24 Warm amber
                                case 2...3: resolvedRGB = ASCIIRGB(r: 0.063, g: 0.725, b: 0.506) // #10B981 Athletic emerald
                                default:    resolvedRGB = ASCIIRGB(r: 0.42,  g: 0.45,  b: 0.52)  // Slate midtone
                                }
                            } else {
                                resolvedRGB = rgb
                            }
                            let glint = CGFloat(0.88 + 0.26 * (0.5 + 0.5 * sin(phase + nx * 5.0 - ny * 4.0)))
                            let gain = scan * glint
                            let isBright = animRank >= 5
                            let rQ = Int((min(1.0, max(0.0, resolvedRGB.r * gain)) * 31.0).rounded())
                            let gQ = Int((min(1.0, max(0.0, resolvedRGB.g * gain)) * 31.0).rounded())
                            let bQ = Int((min(1.0, max(0.0, resolvedRGB.b * gain)) * 31.0).rounded())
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
                frames.append(frameImage)
            }
        }
        let bytesPerFrame = Int(canvasSize.width * spec.renderScale) * Int(canvasSize.height * spec.renderScale) * 4
        return (frames, max(1, bytesPerFrame * frames.count))
        #else
        return ([], 0)
        #endif
    }

    private static func makeParticles(for type: BackgroundType) -> [AmbientSeed] {
        let count: Int
        switch type {
        case .arena, .tavern, .shop, .trainingRuins: count = 20
        case .general, .clanHall, .mountain: count = 18
        default: count = 14
        }

        return (0..<count).map { i in
            let fracX = CGFloat(((i * 37 + 19) % 100)) / 100.0
            let phase = Double((i * 53 + 11) % 100) / 100.0
            let duration = 9.0 + Double(i % 7) * 2.1

            switch type {
            case .tavern:
                return AmbientSeed(
                    index: i, startX: 0.12 + fracX * 0.78, phase: phase,
                    cycleDuration: duration * 0.9,
                    swayAmplitude: CGFloat(10 + (i % 4) * 5), swayFrequency: 1.2 + Double(i % 3) * 0.4,
                    size: CGSize(width: CGFloat(3 + i % 4), height: CGFloat(3 + i % 4)),
                    primaryColor: Color(hex: "FBBF24"), secondaryColor: Theme.mossBright,
                    glowOpacity: 0.28, baseOpacity: 0.75, kind: i % 3 == 0 ? .leaf : .ember
                )
            case .arena:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 6.5 + Double(i % 5) * 1.4,
                    swayAmplitude: CGFloat(14 + (i % 5) * 4), swayFrequency: 1.9 + Double(i % 4) * 0.5,
                    size: CGSize(width: CGFloat(2.5 + Double(i % 3)), height: CGFloat(4.5 + Double(i % 4))),
                    primaryColor: Color(hex: "FBBF24"), secondaryColor: Color(hex: "EF4444"),
                    glowOpacity: 0.25, baseOpacity: 0.85, kind: .ember
                )
            case .trainingRuins:
                let isLeaf = i % 2 == 0
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: isLeaf ? 14.0 + Double(i % 4) * 2.5 : duration,
                    swayAmplitude: CGFloat(12 + (i % 4) * 5), swayFrequency: 1.4 + Double(i % 3) * 0.3,
                    size: CGSize(width: CGFloat(isLeaf ? 7 : 4 + i % 4), height: CGFloat(isLeaf ? 7 : 4 + i % 4)),
                    primaryColor: Theme.mossBright, secondaryColor: Color(hex: "34D399"),
                    glowOpacity: isLeaf ? 0.12 : 0.24, baseOpacity: 0.78, kind: isLeaf ? .leaf : .spore
                )
            case .clanHall:
                return AmbientSeed(
                    index: i, startX: 0.14 + fracX * 0.72, phase: phase,
                    cycleDuration: duration * 1.2,
                    swayAmplitude: CGFloat(8 + (i % 3) * 4), swayFrequency: 0.9 + Double(i % 3) * 0.25,
                    size: CGSize(width: CGFloat(3 + i % 4), height: CGFloat(3 + i % 4)),
                    primaryColor: Theme.kingdomGoldBright, secondaryColor: Theme.kingdomGold,
                    glowOpacity: 0.28, baseOpacity: 0.75, kind: i % 4 == 0 ? .sparkle : .dustMote
                )
            case .shop:
                let isSparkle = i % 3 != 0
                return AmbientSeed(
                    index: i, startX: 0.15 + fracX * 0.75, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(10 + (i % 3) * 4), swayFrequency: 1.5,
                    size: CGSize(width: CGFloat(isSparkle ? 7 + i % 5 : 4 + i % 3), height: CGFloat(isSparkle ? 7 + i % 5 : 4 + i % 3)),
                    primaryColor: i % 2 == 0 ? Theme.kingdomGoldBright : Theme.kingdomGold,
                    secondaryColor: Color(hex: "F97316"),
                    glowOpacity: 0.26, baseOpacity: 0.85, kind: isSparkle ? .sparkle : .ember
                )
            case .mountain:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 11.0 + Double(i % 5) * 2.0,
                    swayAmplitude: CGFloat(12 + (i % 4) * 5), swayFrequency: 1.3,
                    size: CGSize(width: CGFloat(3 + i % 3), height: CGFloat(3 + i % 3)),
                    primaryColor: Color(hex: "67E8F9"), secondaryColor: Color.white.opacity(0.85),
                    glowOpacity: 0.16, baseOpacity: 0.70, kind: .snowAsh
                )
            case .castle:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration * 0.9,
                    swayAmplitude: CGFloat(10 + (i % 4) * 4), swayFrequency: 1.7,
                    size: CGSize(width: CGFloat(3 + i % 3), height: CGFloat(4 + i % 3)),
                    primaryColor: Theme.kingdomGold, secondaryColor: Color(hex: "EF4444"),
                    glowOpacity: 0.24, baseOpacity: 0.78, kind: .ember
                )
            case .village:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: 13.0 + Double(i % 5) * 2.0,
                    swayAmplitude: CGFloat(14 + (i % 4) * 4), swayFrequency: 1.5,
                    size: CGSize(width: CGFloat(6 + i % 4), height: CGFloat(6 + i % 4)),
                    primaryColor: Color(hex: "FDE68A"), secondaryColor: Theme.mossBright,
                    glowOpacity: 0.10, baseOpacity: 0.72, kind: .leaf
                )
            case .forest:
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(16 + (i % 5) * 4), swayFrequency: 1.3,
                    size: CGSize(width: CGFloat(4 + i % 4), height: CGFloat(4 + i % 4)),
                    primaryColor: Theme.mossBright, secondaryColor: Color(hex: "67E8F9"),
                    glowOpacity: 0.26, baseOpacity: 0.85, kind: .spore
                )
            case .general:
                let isLeaf = i % 3 == 0
                return AmbientSeed(
                    index: i, startX: fracX, phase: phase,
                    cycleDuration: duration,
                    swayAmplitude: CGFloat(14 + (i % 4) * 5), swayFrequency: 1.4,
                    size: CGSize(width: CGFloat(isLeaf ? 7 : 4 + i % 4), height: CGFloat(isLeaf ? 7 : 4 + i % 4)),
                    primaryColor: Theme.mossBright, secondaryColor: Theme.kingdomGold,
                    glowOpacity: isLeaf ? 0.12 : 0.24, baseOpacity: 0.80, kind: isLeaf ? .leaf : .spore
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
    @AppStorage("rpg_ascii_bg_mode_v4") private var storedModeRaw: String = ASCIIBackgroundMode.hybrid.rawValue
    @AppStorage("rpg_ascii_bg_look_v4") private var storedLookRaw: String = ASCIIBackgroundLook.ascii.rawValue

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(backgroundType: BackgroundType = .general, isAnimated: Bool = true) {
        self.backgroundType = backgroundType
        self.isAnimated = isAnimated
    }

    private var activeMode: ASCIIBackgroundMode {
        ASCIIBackgroundMode(rawValue: storedModeRaw) ?? .hybrid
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
                    TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: false)) { timeline in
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
            ZStack {
                baseArtworkLayer(size: geo.size, time: time, parallaxOffset: parallaxOffset)

                if activeMode != .classic {
                    digitizedASCIILayer(size: geo.size, time: time, parallaxOffset: parallaxOffset)
                }

                if shouldRunTimeline {
                    CanvasAtmosphericLayer(
                        type: backgroundType,
                        particles: cache.particles(for: backgroundType),
                        stars: BackgroundAssetCache.stars,
                        hotspots: activeMode == .classic ? [] : (cache.asciiScene(for: backgroundType)?.hotspots ?? []),
                        look: activeLook,
                        enableASCIIAlive: activeMode != .classic,
                        strikeTimestamp: eventBus.lastStrikeTimestamp,
                        strikeIntensity: eventBus.strikeIntensity,
                        mood: eventBus.activeMood,
                        time: time
                    )
                }

                readabilityOverlay
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func baseArtworkLayer(size: CGSize, time: TimeInterval, parallaxOffset: CGSize) -> some View {
        let animateParallax = shouldRunTimeline
        let panX: CGFloat = animateParallax ? (CGFloat(sin(time * 0.21) * 7.0) + parallaxOffset.width * 0.6) : 0
        let panY: CGFloat = animateParallax ? (CGFloat(cos(time * 0.16) * 5.0) + parallaxOffset.height * 0.6) : 0
        let zoom: CGFloat = animateParallax ? CGFloat(1.06 + 0.012 * sin(time * 0.14)) : 1.03

        if let uiImage = cache.image(named: backgroundType.rawValue) {
            let artworkOpacity: Double = {
                switch activeMode {
                case .livingASCII: return 0.12
                case .hybrid: return 0.30
                case .classic: return 1.0
                }
            }()

            ZStack {
                Theme.background
                Image(platformImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(zoom)
                    .offset(x: panX, y: panY)
                    .opacity(artworkOpacity)
                    .clipped()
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
                    Color.black.opacity(activeMode == .livingASCII ? 0.42 : 0.38),
                    Color.black.opacity(activeMode == .livingASCII ? 0.08 : 0.06),
                    Color.black.opacity(activeMode == .livingASCII ? 0.18 : 0.16),
                    Color.black.opacity(activeMode == .livingASCII ? 0.56 : 0.54)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [Color.clear, Color.black.opacity(0.36)],
                center: .center,
                startRadius: 150,
                endRadius: 520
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
        let resolvedName = BattleAvatar.canonicalName(name) ?? "avatar_knight"
        return BattleAvatar.loadPlatformImage(named: resolvedName)
            ?? BattleAvatar.loadPlatformImage(named: "avatar_knight")
    }
}

// MARK: - Lightweight Living ASCII + Atmospheric Canvas (Zero Per-Frame Shadow Passes)

private struct CanvasAtmosphericLayer: View {
    let type: BackgroundType
    let particles: [AmbientSeed]
    let stars: [StarSeed]
    let hotspots: [ASCIIHotspot]
    let look: ASCIIBackgroundLook
    let enableASCIIAlive: Bool
    let strikeTimestamp: TimeInterval
    let strikeIntensity: Double
    let mood: ASCIIBackgroundMood
    let time: TimeInterval

    var body: some View {
        Canvas { context, canvasSize in
            drawSceneAtmosphere(in: &context, size: canvasSize, time: time)
            if enableASCIIAlive && !hotspots.isEmpty {
                drawLivingASCIIHotspots(in: &context, size: canvasSize, time: time)
                drawCRTScanSweep(in: &context, size: canvasSize, time: time)
            }
            drawCombatShockwave(in: &context, size: canvasSize, time: time)
            drawParticles(in: &context, size: canvasSize, time: time)
        }
        .ignoresSafeArea()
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
        switch type {
        case .general, .mountain:
            drawStarfield(in: &context, size: size, time: time, maxYFraction: 0.42)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.18),
                radius: size.width * 0.65,
                color: (type == .mountain ? Color(hex: "34D399") : Color(hex: "22D3EE")).opacity(0.08 + 0.04 * sin(time * 0.6))
            )

        case .tavern:
            let hearthFlicker = 0.5 + 0.3 * sin(time * 3.1) + 0.2 * cos(time * 5.7)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.78, y: size.height * 0.56),
                radius: max(size.width, size.height) * 0.42,
                color: Color(hex: "F97316").opacity(0.14 + 0.10 * hearthFlicker)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.28, y: size.height * 0.22),
                radius: size.width * 0.45,
                color: Color(hex: "FBBF24").opacity(0.10 + 0.06 * sin(time * 2.3 + 1.0))
            )

        case .trainingRuins, .forest, .village:
            let pulse = 0.5 + 0.5 * sin(time * 1.4)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.75, y: size.height * 0.15),
                radius: size.width * 0.55,
                color: Theme.mossBright.opacity(0.08 + 0.05 * pulse)
            )
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.24, y: size.height * 0.74),
                radius: size.width * 0.35,
                color: Color(hex: "F59E0B").opacity(0.07 + 0.05 * pulse)
            )

        case .arena:
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.5, y: size.height * 0.90),
                radius: size.width * 0.55,
                color: Color(hex: "EF4444").opacity(0.10 + 0.06 * sin(time * 2.4))
            )

        case .clanHall, .shop, .castle:
            let goldPulse = 0.5 + 0.5 * sin(time * 1.8)
            drawRadialGlow(
                in: &context,
                center: CGPoint(x: size.width * 0.50, y: size.height * 0.35),
                radius: size.width * 0.45,
                color: Theme.kingdomGold.opacity(0.09 + 0.06 * goldPulse)
            )
        }
    }

    private func drawStarfield(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, maxYFraction: CGFloat) {
        for star in stars {
            let twinkle = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * star.speed + star.phase))
            let pt = CGPoint(x: star.x * size.width, y: star.y * size.height * maxYFraction)
            let rect = CGRect(x: pt.x, y: pt.y, width: star.size, height: star.size)
            var path = Path()
            path.addEllipse(in: rect)
            context.fill(path, with: .color(Color.white.opacity(twinkle * 0.72)))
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
                let horizontalDrift = CGFloat(u) * (size.width + 80) - 40
                let flutter = CGFloat(sin(time * seed.swayFrequency + seed.phase * 10.0)) * seed.swayAmplitude
                xBase = horizontalDrift
                yBase = ((seed.startX * 0.75 + 0.12) * size.height) + flutter + CGFloat(u) * 85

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
                var leaf = Path()
                leaf.addEllipse(in: CGRect(x: xBase - seed.size.width * 0.5, y: yBase - seed.size.height * 0.31, width: seed.size.width, height: seed.size.height * 0.62))
                context.fill(leaf, with: .color(color))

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
