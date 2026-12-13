@preconcurrency import AVFoundation
import Combine
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Audio Buses

enum AudioBus: String, CaseIterable, Sendable, Identifiable {
    case combat
    case bossVoice
    case ui
    case ambience

    var id: String { rawValue }

    var title: String {
        switch self {
        case .combat: return "Combat SFX"
        case .bossVoice: return "Boss Roars"
        case .ui: return "UI & Rewards"
        case .ambience: return "Screen Ambience"
        }
    }

    var systemIcon: String {
        switch self {
        case .combat: return "bolt.fill"
        case .bossVoice: return "waveform.path.ecg"
        case .ui: return "sparkles"
        case .ambience: return "wind"
        }
    }
}

// MARK: - Boss Voice Archetypes & Cues

enum BossVoiceArchetype: String, CaseIterable, Sendable {
    case dragon
    case colossus
    case brute
    case vampireUndead
    case abyssalVoid
    case leviathan

    var fileSlug: String {
        switch self {
        case .dragon: return "dragon"
        case .colossus: return "colossus"
        case .brute: return "brute"
        case .vampireUndead: return "vampire_undead"
        case .abyssalVoid: return "abyssal_void"
        case .leviathan: return "leviathan"
        }
    }

    /// Maps all 23 RaidBoss and 18 WorldBossEntry bosses to 6 voice archetypes.
    static func forBoss(id: String, imageName: String) -> BossVoiceArchetype {
        let lowerId = id.lowercased()
        let lowerImg = imageName.lowercased()

        if lowerId.contains("leviathan") || lowerId.contains("kraken") || lowerId.contains("thunder") || lowerId.contains("hydra") {
            return .leviathan
        }
        if lowerId.contains("vampire") || lowerId.contains("malakor") || lowerId.contains("blood") || lowerId.contains("bone") || lowerId.contains("valkyrie") {
            return .vampireUndead
        }
        if lowerId.contains("abyssal") || lowerId.contains("void") || lowerId.contains("shadow") || lowerId.contains("dark") || lowerId.contains("eclipse") || lowerId.contains("soul") || lowerId.contains("omega") {
            return .abyssalVoid
        }
        if lowerId.contains("dragon") || lowerId.contains("cinder_overlord") || lowerId.contains("ember_warden") || lowerId.contains("wyrm") {
            return .dragon
        }
        if lowerId.contains("goblin") || lowerId.contains("orc") || lowerId.contains("cinder_hound") || lowerId.contains("blight") {
            return .brute
        }
        if lowerId.contains("gorgon") || lowerId.contains("colossus") || lowerId.contains("krag") || lowerId.contains("juggernaut") || lowerId.contains("volcanic") || lowerId.contains("glacier") || lowerId.contains("obsidian") || lowerId.contains("forge") || lowerId.contains("petrifier") {
            return .colossus
        }

        // Image-based fallback for custom/future boss IDs
        if lowerImg.contains("dragon") { return .dragon }
        if lowerImg.contains("leviathan") { return .leviathan }
        if lowerImg.contains("vampire") { return .vampireUndead }
        if lowerImg.contains("world_eater") || lowerImg.contains("shadow_reaper") || lowerImg.contains("dark_lord") { return .abyssalVoid }
        if lowerImg.contains("goblin") { return .brute }
        return .colossus
    }

    /// Deterministic subtle pitch variation (-120...+120 cents) so each of the 41 bosses feels distinct.
    static func pitchOffsetCents(forBossId id: String) -> Float {
        var hash: UInt64 = 5381
        for byte in id.utf8 {
            hash = ((hash &<< 5) &+ hash) &+ UInt64(byte)
        }
        let bucket = Int(hash % 241) - 120
        return Float(bucket)
    }
}

enum BossVoiceCue: String, CaseIterable, Sendable {
    case intro
    case telegraph
    case enrage
    case death
}

// MARK: - Biome Ambiences

enum AmbienceBiome: String, CaseIterable, Sendable {
    case tavern
    case trainingRuins
    case arena
    case clanHall
    case mountain

    static func from(_ bg: BackgroundType) -> AmbienceBiome {
        switch bg {
        case .tavern, .village:
            return .tavern
        case .trainingRuins, .forest:
            return .trainingRuins
        case .arena:
            return .arena
        case .clanHall, .castle, .shop:
            return .clanHall
        case .mountain, .general:
            return .mountain
        }
    }

    var soundCue: SoundCue {
        switch self {
        case .tavern: return .ambTavern
        case .trainingRuins: return .ambTrainingRuins
        case .arena: return .ambArena
        case .clanHall: return .ambClanHall
        case .mountain: return .ambMountain
        }
    }
}

// MARK: - Complete Sound Cue Catalog

enum SoundCue: String, CaseIterable, Sendable {
    // Boss Voices (6 archetypes x 4 cues = 24)
    case bossDragonIntro = "boss_dragon_intro"
    case bossDragonTelegraph = "boss_dragon_telegraph"
    case bossDragonEnrage = "boss_dragon_enrage"
    case bossDragonDeath = "boss_dragon_death"

    case bossColossusIntro = "boss_colossus_intro"
    case bossColossusTelegraph = "boss_colossus_telegraph"
    case bossColossusEnrage = "boss_colossus_enrage"
    case bossColossusDeath = "boss_colossus_death"

    case bossBruteIntro = "boss_brute_intro"
    case bossBruteTelegraph = "boss_brute_telegraph"
    case bossBruteEnrage = "boss_brute_enrage"
    case bossBruteDeath = "boss_brute_death"

    case bossVampireUndeadIntro = "boss_vampire_undead_intro"
    case bossVampireUndeadTelegraph = "boss_vampire_undead_telegraph"
    case bossVampireUndeadEnrage = "boss_vampire_undead_enrage"
    case bossVampireUndeadDeath = "boss_vampire_undead_death"

    case bossAbyssalVoidIntro = "boss_abyssal_void_intro"
    case bossAbyssalVoidTelegraph = "boss_abyssal_void_telegraph"
    case bossAbyssalVoidEnrage = "boss_abyssal_void_enrage"
    case bossAbyssalVoidDeath = "boss_abyssal_void_death"

    case bossLeviathanIntro = "boss_leviathan_intro"
    case bossLeviathanTelegraph = "boss_leviathan_telegraph"
    case bossLeviathanEnrage = "boss_leviathan_enrage"
    case bossLeviathanDeath = "boss_leviathan_death"

    // Combat & Match Flow (10)
    case combatHealChime = "combat_heal_chime"
    case combatCritLayer = "combat_crit_layer"
    case combatWeaknessCrack = "combat_weakness_crack"
    case combatComboUp = "combat_combo_up"
    case combatPlayerHit = "combat_player_hit"
    case combatLowHPPulse = "combat_low_hp_pulse"
    case countdownTick = "countdown_tick"
    case countdownFight = "countdown_fight"
    case combatDefeatToll = "combat_defeat_toll"
    case dungeonWaveGong = "dungeon_wave_gong"

    // Loot Chest (8)
    case chestDropSlam = "chest_drop_slam"
    case chestTapCrack = "chest_tap_crack"
    case chestChargeRiser = "chest_charge_riser"
    case chestBurstOpen = "chest_burst_open"
    case chestCardSpin = "chest_card_spin"
    case chestRevealStandard = "chest_reveal_standard"
    case chestRevealEpic = "chest_reveal_epic"
    case catPresenterChirp = "cat_presenter_chirp"

    // Hero, Launch & Outcomes (8)
    case victoryFanfare = "victory_fanfare"
    case levelUpFanfare = "level_up_fanfare"
    case duelChallengeHorn = "duel_challenge_horn"
    case appLaunchStinger = "app_launch_stinger"
    case classSelectArcher = "class_select_archer"
    case classSelectMage = "class_select_mage"
    case classSelectSwordsman = "class_select_swordsman"
    case classSelectHealer = "class_select_healer"

    // UI & Progression (7)
    case uiTap = "ui_tap"
    case uiErrorSoft = "ui_error_soft"
    case uiConstellationStar = "ui_constellation_star"
    case uiShopCoins = "ui_shop_coins"
    case uiEquipClank = "ui_equip_clank"
    case uiQuestClaim = "ui_quest_claim"
    case cameraTargetLock = "camera_target_lock"

    // 5 Tab Companions (5)
    case companionArcaneGuide = "companion_arcane_guide"
    case companionForestSage = "companion_forest_sage"
    case companionIgnis = "companion_ignis"
    case companionGuildHerald = "companion_guild_herald"
    case companionFrostSlime = "companion_frost_slime"

    // 5 Biome Ambiences (5)
    case ambTavern = "amb_tavern"
    case ambTrainingRuins = "amb_training_ruins"
    case ambArena = "amb_arena"
    case ambClanHall = "amb_clan_hall"
    case ambMountain = "amb_mountain"

    var resourceName: String { rawValue }

    static func bossVoice(archetype: BossVoiceArchetype, cue: BossVoiceCue) -> SoundCue {
        let key = "boss_\(archetype.fileSlug)_\(cue.rawValue)"
        return SoundCue(rawValue: key) ?? .bossColossusIntro
    }

    var bus: AudioBus {
        if rawValue.hasPrefix("boss_") { return .bossVoice }
        if rawValue.hasPrefix("amb_") { return .ambience }
        switch self {
        case .combatHealChime, .combatCritLayer, .combatWeaknessCrack, .combatComboUp,
             .combatPlayerHit, .combatLowHPPulse, .countdownTick, .countdownFight,
             .combatDefeatToll, .dungeonWaveGong, .victoryFanfare:
            return .combat
        default:
            return .ui
        }
    }

    var defaultGain: Float {
        switch bus {
        case .ambience: return 0.72
        case .bossVoice: return 0.95
        case .combat: return 0.90
        case .ui: return 0.82
        }
    }

    var pitchJitterCents: Float {
        switch self {
        case .combatCritLayer, .combatWeaknessCrack, .combatPlayerHit, .combatHealChime, .uiTap, .uiShopCoins:
            return 60.0
        case .bossDragonTelegraph, .bossColossusTelegraph, .bossBruteTelegraph,
             .bossVampireUndeadTelegraph, .bossAbyssalVoidTelegraph, .bossLeviathanTelegraph:
            return 45.0
        default:
            return 0.0
        }
    }

    var cooldownMs: Int {
        switch self {
        case .appLaunchStinger, .cameraTargetLock: return 2500
        case .combatLowHPPulse: return 1350
        case .combatPlayerHit, .combatCritLayer, .combatHealChime, .combatWeaknessCrack: return 60
        case .uiTap: return 40
        default: return 35
        }
    }

    var ducksAmbience: Bool {
        if bus == .bossVoice { return true }
        switch self {
        case .chestBurstOpen, .chestRevealEpic, .chestRevealStandard,
             .victoryFanfare, .levelUpFanfare, .duelChallengeHorn,
             .combatDefeatToll, .dungeonWaveGong, .countdownFight:
            return true
        default:
            return false
        }
    }

    var duckHoldSeconds: TimeInterval {
        switch self {
        case .victoryFanfare, .chestRevealEpic: return 2.4
        case .levelUpFanfare, .duelChallengeHorn, .combatDefeatToll: return 1.8
        case .bossDragonIntro, .bossColossusIntro, .bossBruteIntro,
             .bossVampireUndeadIntro, .bossAbyssalVoidIntro, .bossLeviathanIntro,
             .bossDragonEnrage, .bossColossusEnrage, .bossBruteEnrage,
             .bossVampireUndeadEnrage, .bossAbyssalVoidEnrage, .bossLeviathanEnrage,
             .bossDragonDeath, .bossColossusDeath, .bossBruteDeath,
             .bossVampireUndeadDeath, .bossAbyssalVoidDeath, .bossLeviathanDeath:
            return 2.0
        default:
            return 1.0
        }
    }
}

// MARK: - Sendable Buffer Wrapper & Background Decoder

private final class SendablePCMBufferBox: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    let byteCost: Int

    init(buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
        let channels = Int(buffer.format.channelCount)
        let frames = Int(buffer.frameLength)
        self.byteCost = max(1, channels * frames * MemoryLayout<Float>.size)
    }
}

private final class FitRPGAudioDecoder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.fitrpg.audio.decode", qos: .userInitiated)
    private let cache: NSCache<NSString, SendablePCMBufferBox> = {
        let c = NSCache<NSString, SendablePCMBufferBox>()
        c.totalCostLimit = 8 * 1024 * 1024 // 8 MB RAM ceiling
        return c
    }()
    private let targetFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!

    func clearCache() {
        queue.async { [weak self] in
            self?.cache.removeAllObjects()
        }
    }

    func loadBuffer(for resourceName: String) async -> AVAudioPCMBuffer? {
        await withCheckedContinuation { continuation in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                if let cached = self.cache.object(forKey: resourceName as NSString) {
                    continuation.resume(returning: cached.buffer)
                    return
                }
                guard let url = Self.resolveAudioURL(for: resourceName),
                      let file = try? AVAudioFile(forReading: url) else {
                    continuation.resume(returning: nil)
                    return
                }
                let frameCount = AVAudioFrameCount(file.length)
                guard frameCount > 0,
                      let rawBuffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount) else {
                    continuation.resume(returning: nil)
                    return
                }
                do {
                    try file.read(into: rawBuffer)
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                let finalBuffer: AVAudioPCMBuffer
                if rawBuffer.format.sampleRate == self.targetFormat.sampleRate,
                   rawBuffer.format.channelCount == self.targetFormat.channelCount,
                   rawBuffer.format.commonFormat == .pcmFormatFloat32 {
                    finalBuffer = rawBuffer
                } else if let converted = Self.convert(rawBuffer, to: self.targetFormat) {
                    finalBuffer = converted
                } else {
                    continuation.resume(returning: nil)
                    return
                }

                let box = SendablePCMBufferBox(buffer: finalBuffer)
                self.cache.setObject(box, forKey: resourceName as NSString, cost: box.byteCost)
                continuation.resume(returning: finalBuffer)
            }
        }
    }

    private static func resolveAudioURL(for stem: String) -> URL? {
        Bundle.main.url(forResource: stem, withExtension: "m4a")
            ?? Bundle.main.url(forResource: stem, withExtension: "m4a", subdirectory: "Audio")
            ?? Bundle.main.url(forResource: stem, withExtension: "m4a", subdirectory: "Resources/Audio")
    }

    private static func convert(_ input: AVAudioPCMBuffer, to outputFormat: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let converter = AVAudioConverter(from: input.format, to: outputFormat) else { return nil }
        let ratio = outputFormat.sampleRate / max(1.0, input.format.sampleRate)
        let capacity = AVAudioFrameCount(ceil(Double(input.frameLength) * ratio)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return nil }

        var consumed = false
        var convError: NSError?
        converter.convert(to: output, error: &convError) { _, outStatus in
            if consumed {
                outStatus.pointee = .endOfStream
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return input
        }
        return convError == nil && output.frameLength > 0 ? output : nil
    }
}

// MARK: - 4-Bus Cinematic Audio Engine

@MainActor
final class FitRPGAudioEngine: ObservableObject {
    static let shared = FitRPGAudioEngine()

    // MARK: UserDefaults Keys
    static let masterEnabledKey = "fitrpg_audio_master_enabled"
    static let combatEnabledKey = "orfxAudioEnabled" // Preserves legacy ORFX toggle key
    static let bossEnabledKey = "fitrpg_audio_boss_enabled"
    static let uiEnabledKey = "fitrpg_audio_ui_enabled"
    static let ambienceEnabledKey = "fitrpg_audio_ambience_enabled"

    static let combatVolumeKey = "fitrpg_audio_combat_vol"
    static let bossVolumeKey = "fitrpg_audio_boss_vol"
    static let uiVolumeKey = "fitrpg_audio_ui_vol"
    static let ambienceVolumeKey = "fitrpg_audio_ambience_vol"

    // MARK: Published Settings
    @Published var masterEnabled: Bool {
        didSet {
            UserDefaults.standard.set(masterEnabled, forKey: Self.masterEnabledKey)
            syncMixerVolumes()
            if !masterEnabled {
                stopAllAudio()
            } else if ambienceEnabled,
                      let biome = currentAmbienceBiome,
                      !isAmbiencePlaying {
                startAmbience(biome)
            }
        }
    }
    @Published var combatEnabled: Bool {
        didSet {
            UserDefaults.standard.set(combatEnabled, forKey: Self.combatEnabledKey)
            syncMixerVolumes()
            if !combatEnabled { ORFXAssetStore.shared.stopAllAudio() }
        }
    }
    @Published var bossVoiceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(bossVoiceEnabled, forKey: Self.bossEnabledKey)
            syncMixerVolumes()
        }
    }
    @Published var uiEnabled: Bool {
        didSet {
            UserDefaults.standard.set(uiEnabled, forKey: Self.uiEnabledKey)
            syncMixerVolumes()
        }
    }
    @Published var ambienceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(ambienceEnabled, forKey: Self.ambienceEnabledKey)
            syncMixerVolumes()
            if !ambienceEnabled {
                stopAmbienceNodes()
            } else if let biome = currentAmbienceBiome {
                startAmbience(biome)
            }
        }
    }

    @Published var combatVolume: Float {
        didSet {
            let clamped = min(1.0, max(0.0, combatVolume))
            if clamped != combatVolume { combatVolume = clamped; return }
            UserDefaults.standard.set(combatVolume, forKey: Self.combatVolumeKey)
            syncMixerVolumes()
        }
    }
    @Published var bossVoiceVolume: Float {
        didSet {
            let clamped = min(1.0, max(0.0, bossVoiceVolume))
            if clamped != bossVoiceVolume { bossVoiceVolume = clamped; return }
            UserDefaults.standard.set(bossVoiceVolume, forKey: Self.bossVolumeKey)
            syncMixerVolumes()
        }
    }
    @Published var uiVolume: Float {
        didSet {
            let clamped = min(1.0, max(0.0, uiVolume))
            if clamped != uiVolume { uiVolume = clamped; return }
            UserDefaults.standard.set(uiVolume, forKey: Self.uiVolumeKey)
            syncMixerVolumes()
        }
    }
    @Published var ambienceVolume: Float {
        didSet {
            let clamped = min(1.0, max(0.0, ambienceVolume))
            if clamped != ambienceVolume { ambienceVolume = clamped; return }
            UserDefaults.standard.set(ambienceVolume, forKey: Self.ambienceVolumeKey)
            syncMixerVolumes()
        }
    }

    // MARK: Pure Gain Math (Testable)

    /// Quadratic slider-to-linear gain curve so audible change feels uniform across 0...1.
    static func sliderToLinearGain(_ slider: Float) -> Float {
        let clamped = min(1.0, max(0.0, slider))
        if clamped <= 0.001 { return 0.0 }
        return clamped * clamped
    }

    static func effectiveGain(master: Float, bus: Float, masterEnabled: Bool, busEnabled: Bool) -> Float {
        guard masterEnabled, busEnabled else { return 0.0 }
        return sliderToLinearGain(master) * sliderToLinearGain(bus)
    }

    var effectiveCombatGain: Float {
        Self.effectiveGain(master: 1.0, bus: combatVolume, masterEnabled: masterEnabled, busEnabled: combatEnabled)
    }

    // MARK: AVAudioEngine Graph State (Lazy Initialized)
    private let decoder = FitRPGAudioDecoder()
    private let graphFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!

    private var engine: AVAudioEngine?
    private var combatMixer: AVAudioMixerNode?
    private var bossVoiceMixer: AVAudioMixerNode?
    private var uiMixer: AVAudioMixerNode?
    private var ambienceMixer: AVAudioMixerNode?
    private var ambienceDuckMixer: AVAudioMixerNode?

    private struct VoiceSlot {
        let player: AVAudioPlayerNode
        let pitch: AVAudioUnitTimePitch
    }

    private var combatSlots: [VoiceSlot] = []
    private var bossVoiceSlots: [VoiceSlot] = []
    private var uiSlots: [VoiceSlot] = []

    private var combatCursor = 0
    private var bossVoiceCursor = 0
    private var uiCursor = 0

    private var ambienceNodes: [AVAudioPlayerNode] = []
    private var activeAmbienceSlot: Int = 0
    private var currentAmbienceBiome: AmbienceBiome? = nil
    private var ambienceTransitionTask: Task<Void, Never>? = nil
    private var ambienceGeneration: UInt64 = 0

    private var activeDuckCount: Int = 0
    private var duckGeneration: UInt64 = 0
    private var duckRampTask: Task<Void, Never>? = nil
    private var isSessionConfigured: Bool = false
    private var lastPlayedAtByCue: [SoundCue: TimeInterval] = [:]
    private var activeOneShotTasks: [UUID: Task<Void, Never>] = [:]
    private var isExternalAudioSilencingAmbience: Bool = false

    nonisolated(unsafe) private var interruptionObserver: NSObjectProtocol?
    nonisolated(unsafe) private var resetObserver: NSObjectProtocol?
    nonisolated(unsafe) private var secondaryAudioObserver: NSObjectProtocol?
    nonisolated(unsafe) private var memoryObserver: NSObjectProtocol?

    // MARK: Lifecycle

    private init() {
        let defaults = UserDefaults.standard
        self.masterEnabled = defaults.object(forKey: Self.masterEnabledKey) as? Bool ?? true
        self.combatEnabled = defaults.object(forKey: Self.combatEnabledKey) as? Bool ?? true
        self.bossVoiceEnabled = defaults.object(forKey: Self.bossEnabledKey) as? Bool ?? true
        self.uiEnabled = defaults.object(forKey: Self.uiEnabledKey) as? Bool ?? true
        self.ambienceEnabled = defaults.object(forKey: Self.ambienceEnabledKey) as? Bool ?? true

        self.combatVolume = defaults.object(forKey: Self.combatVolumeKey) as? Float ?? 0.85
        self.bossVoiceVolume = defaults.object(forKey: Self.bossVolumeKey) as? Float ?? 0.90
        self.uiVolume = defaults.object(forKey: Self.uiVolumeKey) as? Float ?? 0.75
        self.ambienceVolume = defaults.object(forKey: Self.ambienceVolumeKey) as? Float ?? 0.45

        registerSystemObservers()
    }

    nonisolated deinit {
        if let o = interruptionObserver { NotificationCenter.default.removeObserver(o) }
        if let o = resetObserver { NotificationCenter.default.removeObserver(o) }
        if let o = secondaryAudioObserver { NotificationCenter.default.removeObserver(o) }
        if let o = memoryObserver { NotificationCenter.default.removeObserver(o) }
    }

    private func registerSystemObservers() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if type == .began {
                    self.isSessionConfigured = false
                    self.stopAllAudio()
                } else if type == .ended {
                    self.isSessionConfigured = false
                    self.refreshExternalAudioState()
                    if let biome = self.currentAmbienceBiome,
                       self.masterEnabled,
                       self.ambienceEnabled,
                       !self.isAmbiencePlaying {
                        self.startAmbience(biome)
                    }
                }
            }
        }

        resetObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.teardownEngine()
            }
        }

        secondaryAudioObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.silenceSecondaryAudioHintNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let typeVal = note.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt
            let shouldSilence = typeVal == AVAudioSession.SilenceSecondaryAudioHintType.begin.rawValue
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isExternalAudioSilencingAmbience = shouldSilence || AVAudioSession.sharedInstance().isOtherAudioPlaying
                self.syncMixerVolumes()
                if !self.isExternalAudioSilencingAmbience,
                   self.masterEnabled,
                   self.ambienceEnabled,
                   let biome = self.currentAmbienceBiome,
                   !self.isAmbiencePlaying {
                    self.startAmbience(biome)
                }
            }
        }

        #if canImport(UIKit)
        memoryObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.decoder.clearCache()
            }
        }
        #endif
    }

    // MARK: Public API

    func play(_ cue: SoundCue, volumeMultiplier: Float = 1.0, pitchCentsOffset: Float = 0.0) {
        let bus = cue.bus
        guard bus != .ambience else { return }
        guard isBusAudible(bus) else { return }

        let nowMs = Date().timeIntervalSinceReferenceDate * 1000.0
        if let lastMs = lastPlayedAtByCue[cue], (nowMs - lastMs) < Double(cue.cooldownMs) {
            return
        }
        lastPlayedAtByCue[cue] = nowMs

        let taskId = UUID()
        activeOneShotTasks[taskId] = Task { @MainActor [weak self] in
            defer { self?.activeOneShotTasks.removeValue(forKey: taskId) }
            guard let self else { return }
            guard let buffer = await self.decoder.loadBuffer(for: cue.resourceName) else { return }
            guard !Task.isCancelled, self.isBusAudible(bus) else { return }
            guard self.ensureEngineStarted(), let slot = self.nextSlot(for: bus) else { return }

            let jitter = cue.pitchJitterCents > 0 ? Float.random(in: -cue.pitchJitterCents...cue.pitchJitterCents) : 0
            slot.pitch.pitch = max(-1200, min(1200, pitchCentsOffset + jitter))
            slot.player.volume = min(1.0, max(0.0, cue.defaultGain * volumeMultiplier))

            slot.player.stop()
            guard self.engine?.isRunning == true else { return }
            slot.player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            slot.player.play()

            if cue.ducksAmbience {
                self.pushAmbienceDuck(duration: cue.duckHoldSeconds)
            }
        }
    }

    func playBossVoice(bossId: String, imageName: String, cue: BossVoiceCue) {
        let archetype = BossVoiceArchetype.forBoss(id: bossId, imageName: imageName)
        let soundCue = SoundCue.bossVoice(archetype: archetype, cue: cue)
        let baseOffset = BossVoiceArchetype.pitchOffsetCents(forBossId: bossId)
        let cueOffset: Float = (cue == .enrage) ? 80.0 : 0.0
        play(soundCue, volumeMultiplier: 1.0, pitchCentsOffset: baseOffset + cueOffset)
    }

    func setAmbience(_ biome: AmbienceBiome?) {
        guard biome != currentAmbienceBiome else { return }
        currentAmbienceBiome = biome
        guard let biome else {
            stopAmbienceNodes()
            return
        }
        guard masterEnabled, ambienceEnabled else { return }
        startAmbience(biome)
    }

    func stopAllOneShots() {
        for (_, task) in activeOneShotTasks {
            task.cancel()
        }
        activeOneShotTasks.removeAll()
        for slot in combatSlots + bossVoiceSlots + uiSlots {
            slot.player.stop()
        }
        ORFXAssetStore.shared.stopAllAudio()
    }

    func stopAllAudio() {
        stopAllOneShots()
        stopAmbienceNodes()
        duckGeneration &+= 1
        duckRampTask?.cancel()
        duckRampTask = nil
        activeDuckCount = 0
        ambienceDuckMixer?.outputVolume = 1.0
    }

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            refreshExternalAudioState()
            if let biome = currentAmbienceBiome,
               masterEnabled,
               ambienceEnabled,
               !isAmbiencePlaying {
                startAmbience(biome)
            }
        case .inactive, .background:
            stopAllAudio()
            engine?.pause()
            if phase == .background {
                isSessionConfigured = false
            }
        @unknown default:
            break
        }
    }

    func playTestPreview(for bus: AudioBus) {
        guard isBusAudible(bus) else { return }
        switch bus {
        case .combat:
            play(.combatCritLayer)
        case .bossVoice:
            play(.bossDragonTelegraph)
        case .ui:
            play(.uiQuestClaim)
        case .ambience:
            if let biome = currentAmbienceBiome {
                if !isAmbiencePlaying {
                    startAmbience(biome)
                }
            } else {
                startAmbience(.tavern)
            }
        }
    }

    // MARK: Engine Setup & Mixer Graph

    private var isAmbiencePlaying: Bool {
        ambienceNodes.contains { $0.isPlaying }
    }

    private func isBusAudible(_ bus: AudioBus) -> Bool {
        guard masterEnabled else { return false }
        switch bus {
        case .combat: return combatEnabled && combatVolume > 0.001
        case .bossVoice: return bossVoiceEnabled && bossVoiceVolume > 0.001
        case .ui: return uiEnabled && uiVolume > 0.001
        case .ambience: return ambienceEnabled && ambienceVolume > 0.001 && !isExternalAudioSilencingAmbience
        }
    }

    private func configureFitnessAudioSession() {
        let session = AVAudioSession.sharedInstance()
        if !isSessionConfigured {
            try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
            isSessionConfigured = true
        }
        refreshExternalAudioState()
    }

    private func refreshExternalAudioState() {
        let session = AVAudioSession.sharedInstance()
        isExternalAudioSilencingAmbience = session.isOtherAudioPlaying || session.secondaryAudioShouldBeSilencedHint
        syncMixerVolumes()
    }

    @discardableResult
    private func ensureEngineStarted() -> Bool {
        configureFitnessAudioSession()

        if let engine {
            if !engine.isRunning {
                do {
                    try engine.start()
                } catch {
                    return false
                }
            }
            syncMixerVolumes()
            return engine.isRunning
        }

        let newEngine = AVAudioEngine()
        let mainMixer = newEngine.mainMixerNode

        let combatMix = AVAudioMixerNode()
        let bossMix = AVAudioMixerNode()
        let uiMix = AVAudioMixerNode()
        let ambMix = AVAudioMixerNode()
        let ambDuckMix = AVAudioMixerNode()

        for node in [combatMix, bossMix, uiMix, ambMix, ambDuckMix] {
            newEngine.attach(node)
        }

        newEngine.connect(combatMix, to: mainMixer, format: graphFormat)
        newEngine.connect(bossMix, to: mainMixer, format: graphFormat)
        newEngine.connect(uiMix, to: mainMixer, format: graphFormat)
        newEngine.connect(ambMix, to: ambDuckMix, format: graphFormat)
        newEngine.connect(ambDuckMix, to: mainMixer, format: graphFormat)

        self.combatSlots = buildSlots(count: 6, attachedTo: newEngine, targetMixer: combatMix)
        self.bossVoiceSlots = buildSlots(count: 2, attachedTo: newEngine, targetMixer: bossMix)
        self.uiSlots = buildSlots(count: 4, attachedTo: newEngine, targetMixer: uiMix)

        var ambList: [AVAudioPlayerNode] = []
        for _ in 0..<2 {
            let p = AVAudioPlayerNode()
            newEngine.attach(p)
            newEngine.connect(p, to: ambMix, format: graphFormat)
            ambList.append(p)
        }
        self.ambienceNodes = ambList

        self.combatMixer = combatMix
        self.bossVoiceMixer = bossMix
        self.uiMixer = uiMix
        self.ambienceMixer = ambMix
        self.ambienceDuckMixer = ambDuckMix
        self.engine = newEngine

        syncMixerVolumes()

        newEngine.prepare()
        do {
            try newEngine.start()
            return true
        } catch {
            teardownEngine()
            return false
        }
    }

    private func buildSlots(count: Int, attachedTo engine: AVAudioEngine, targetMixer: AVAudioMixerNode) -> [VoiceSlot] {
        var result: [VoiceSlot] = []
        result.reserveCapacity(count)
        for _ in 0..<count {
            let player = AVAudioPlayerNode()
            let pitch = AVAudioUnitTimePitch()
            engine.attach(player)
            engine.attach(pitch)
            engine.connect(player, to: pitch, format: graphFormat)
            engine.connect(pitch, to: targetMixer, format: graphFormat)
            result.append(VoiceSlot(player: player, pitch: pitch))
        }
        return result
    }

    private func nextSlot(for bus: AudioBus) -> VoiceSlot? {
        switch bus {
        case .combat:
            guard !combatSlots.isEmpty else { return nil }
            let slot = combatSlots[combatCursor % combatSlots.count]
            combatCursor += 1
            return slot
        case .bossVoice:
            guard !bossVoiceSlots.isEmpty else { return nil }
            let slot = bossVoiceSlots[bossVoiceCursor % bossVoiceSlots.count]
            bossVoiceCursor += 1
            return slot
        case .ui:
            guard !uiSlots.isEmpty else { return nil }
            let slot = uiSlots[uiCursor % uiSlots.count]
            uiCursor += 1
            return slot
        case .ambience:
            return nil
        }
    }

    private func syncMixerVolumes() {
        combatMixer?.outputVolume = Self.effectiveGain(master: 1.0, bus: combatVolume, masterEnabled: masterEnabled, busEnabled: combatEnabled)
        bossVoiceMixer?.outputVolume = Self.effectiveGain(master: 1.0, bus: bossVoiceVolume, masterEnabled: masterEnabled, busEnabled: bossVoiceEnabled)
        uiMixer?.outputVolume = Self.effectiveGain(master: 1.0, bus: uiVolume, masterEnabled: masterEnabled, busEnabled: uiEnabled)

        let allowAmbience = masterEnabled && ambienceEnabled && !isExternalAudioSilencingAmbience
        ambienceMixer?.outputVolume = allowAmbience ? Self.sliderToLinearGain(ambienceVolume) : 0.0
        if activeDuckCount == 0 {
            ambienceDuckMixer?.outputVolume = 1.0
        }
    }

    private func teardownEngine() {
        isSessionConfigured = false
        stopAllAudio()
        engine?.stop()
        engine = nil
        combatMixer = nil
        bossVoiceMixer = nil
        uiMixer = nil
        ambienceMixer = nil
        ambienceDuckMixer = nil
        combatSlots.removeAll()
        bossVoiceSlots.removeAll()
        uiSlots.removeAll()
        ambienceNodes.removeAll()
    }

    // MARK: Ambience Crossfade & Ducking

    private func startAmbience(_ biome: AmbienceBiome) {
        refreshExternalAudioState()
        guard masterEnabled, ambienceEnabled, !isExternalAudioSilencingAmbience else { return }
        ambienceGeneration &+= 1
        let gen = ambienceGeneration
        ambienceTransitionTask?.cancel()

        ambienceTransitionTask = Task { @MainActor [weak self] in
            guard let self else { return }
            guard let buffer = await self.decoder.loadBuffer(for: biome.soundCue.resourceName) else { return }
            guard !Task.isCancelled, self.ambienceGeneration == gen else { return }
            guard self.masterEnabled, self.ambienceEnabled, !self.isExternalAudioSilencingAmbience else { return }
            guard self.ensureEngineStarted(), self.ambienceNodes.count == 2 else { return }

            let outgoingIdx = self.activeAmbienceSlot
            let incomingIdx = (outgoingIdx + 1) % 2
            let outgoing = self.ambienceNodes[outgoingIdx]
            let incoming = self.ambienceNodes[incomingIdx]

            incoming.stop()
            incoming.volume = 0.0
            guard self.engine?.isRunning == true else { return }
            incoming.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            incoming.play()
            self.activeAmbienceSlot = incomingIdx

            let steps = 24
            let stepNs: UInt64 = 50_000_000 // 1.2s crossfade
            let targetGain = biome.soundCue.defaultGain
            let hadOutgoing = outgoing.isPlaying
            let outgoingStartVol = outgoing.volume

            for step in 1...steps {
                try? await Task.sleep(nanoseconds: stepNs)
                guard !Task.isCancelled, self.ambienceGeneration == gen else { return }
                let t = Float(step) / Float(steps)
                incoming.volume = sin(t * .pi * 0.5) * targetGain
                if hadOutgoing {
                    outgoing.volume = cos(t * .pi * 0.5) * outgoingStartVol
                }
            }
            if hadOutgoing {
                outgoing.stop()
                outgoing.volume = 0.0
            }
        }
    }

    private func stopAmbienceNodes() {
        ambienceGeneration &+= 1
        ambienceTransitionTask?.cancel()
        ambienceTransitionTask = nil
        for node in ambienceNodes {
            node.stop()
            node.volume = 0.0
        }
    }

    private func pushAmbienceDuck(duration: TimeInterval) {
        let gen = duckGeneration
        activeDuckCount += 1
        rampDuckVolume(to: 0.25, duration: 0.08)

        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0.25, duration)))
            guard let self, self.duckGeneration == gen else { return }
            self.activeDuckCount = max(0, self.activeDuckCount - 1)
            if self.activeDuckCount == 0 {
                self.rampDuckVolume(to: 1.0, duration: 0.45)
            }
        }
    }

    private func rampDuckVolume(to target: Float, duration: TimeInterval) {
        guard let duckMixer = ambienceDuckMixer else { return }
        duckRampTask?.cancel()
        let start = duckMixer.outputVolume
        let steps = max(1, Int(duration / 0.03))
        let stepNs = UInt64((duration / Double(steps)) * 1_000_000_000)

        duckRampTask = Task { @MainActor [weak self] in
            for i in 1...steps {
                try? await Task.sleep(nanoseconds: stepNs)
                guard !Task.isCancelled, let mixer = self?.ambienceDuckMixer else { return }
                let t = Float(i) / Float(steps)
                mixer.outputVolume = start + (target - start) * t
            }
        }
    }
}
