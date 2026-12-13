import XCTest
@testable import rpg_tracker

@MainActor
final class FitRPGAudioEngineTests: XCTestCase {

    func testSliderToLinearGainQuadraticCurveAndClamping() {
        XCTAssertEqual(FitRPGAudioEngine.sliderToLinearGain(0.0), 0.0, accuracy: 0.0001)
        XCTAssertEqual(FitRPGAudioEngine.sliderToLinearGain(0.001), 0.0, accuracy: 0.0001)
        XCTAssertEqual(FitRPGAudioEngine.sliderToLinearGain(-0.5), 0.0, accuracy: 0.0001)
        XCTAssertEqual(FitRPGAudioEngine.sliderToLinearGain(0.5), 0.25, accuracy: 0.0001)
        XCTAssertEqual(FitRPGAudioEngine.sliderToLinearGain(1.0), 1.0, accuracy: 0.0001)
        XCTAssertEqual(FitRPGAudioEngine.sliderToLinearGain(1.5), 1.0, accuracy: 0.0001)
    }

    func testEffectiveGainRespectsMasterAndBusToggles() {
        XCTAssertEqual(
            FitRPGAudioEngine.effectiveGain(master: 1.0, bus: 0.5, masterEnabled: true, busEnabled: true),
            0.25,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            FitRPGAudioEngine.effectiveGain(master: 1.0, bus: 0.8, masterEnabled: false, busEnabled: true),
            0.0,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            FitRPGAudioEngine.effectiveGain(master: 1.0, bus: 0.8, masterEnabled: true, busEnabled: false),
            0.0,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            FitRPGAudioEngine.effectiveGain(master: 0.5, bus: 0.5, masterEnabled: true, busEnabled: true),
            0.0625,
            accuracy: 0.0001
        )
    }

    func testAllRaidAndWorldBossesMapToVoiceArchetypesAndValidPitchOffsets() {
        XCTAssertEqual(RaidBoss.all.count, 23)
        XCTAssertEqual(WorldBossCatalog.all.count, 18)

        for boss in RaidBoss.all {
            let archetype = BossVoiceArchetype.forBoss(id: boss.id, imageName: boss.imageName)
            for cue in BossVoiceCue.allCases {
                let soundCue = SoundCue.bossVoice(archetype: archetype, cue: cue)
                XCTAssertEqual(soundCue.bus, .bossVoice)
                XCTAssertTrue(soundCue.ducksAmbience)
            }
            let pitchA = FitRPGAudioEngine.self == FitRPGAudioEngine.self
                ? BossVoiceArchetype.pitchOffsetCents(forBossId: boss.id)
                : 0
            let pitchB = BossVoiceArchetype.pitchOffsetCents(forBossId: boss.id)
            XCTAssertEqual(pitchA, pitchB)
            XCTAssertGreaterThanOrEqual(pitchA, -120)
            XCTAssertLessThanOrEqual(pitchA, 120)
        }

        for entry in WorldBossCatalog.all {
            let archetype = BossVoiceArchetype.forBoss(id: entry.id, imageName: entry.avatarName)
            for cue in BossVoiceCue.allCases {
                let soundCue = SoundCue.bossVoice(archetype: archetype, cue: cue)
                XCTAssertEqual(soundCue.bus, .bossVoice)
            }
            let pitch = BossVoiceArchetype.pitchOffsetCents(forBossId: entry.id)
            XCTAssertGreaterThanOrEqual(pitch, -120)
            XCTAssertLessThanOrEqual(pitch, 120)
        }

        // Spot check semantic archetype mappings
        XCTAssertEqual(BossVoiceArchetype.forBoss(id: "boss_dragon", imageName: "boss_ancient_dragon"), .dragon)
        XCTAssertEqual(BossVoiceArchetype.forBoss(id: "wb_tempestus_kraken", imageName: "boss_storm_leviathan"), .leviathan)
        XCTAssertEqual(BossVoiceArchetype.forBoss(id: "wb_malakor_crimson", imageName: "boss_crimson_vampire"), .vampireUndead)
        XCTAssertEqual(BossVoiceArchetype.forBoss(id: "wb_omega_world_eater", imageName: "boss_abyssal_world_eater"), .abyssalVoid)
        XCTAssertEqual(BossVoiceArchetype.forBoss(id: "goblin_brute", imageName: "boss_goblin_brute"), .brute)
        XCTAssertEqual(BossVoiceArchetype.forBoss(id: "gorgon_behemoth", imageName: "boss_gorgon_behemoth"), .colossus)
    }

    func testAmbienceBiomeCoversAllBackgroundTypes() {
        let allTypes: [BackgroundType] = [
            .general, .village, .castle, .forest, .mountain,
            .tavern, .arena, .trainingRuins, .clanHall, .shop
        ]
        for bg in allTypes {
            let biome = AmbienceBiome.from(bg)
            XCTAssertEqual(biome.soundCue.bus, .ambience)
            XCTAssertFalse(biome.soundCue.ducksAmbience)
        }
        XCTAssertEqual(AmbienceBiome.from(.tavern), .tavern)
        XCTAssertEqual(AmbienceBiome.from(.trainingRuins), .trainingRuins)
        XCTAssertEqual(AmbienceBiome.from(.arena), .arena)
        XCTAssertEqual(AmbienceBiome.from(.clanHall), .clanHall)
        XCTAssertEqual(AmbienceBiome.from(.mountain), .mountain)
    }

    func testSoundCueBusesDuckingAndBundlePresence() {
        XCTAssertEqual(SoundCue.combatHealChime.bus, .combat)
        XCTAssertEqual(SoundCue.combatCritLayer.bus, .combat)
        XCTAssertEqual(SoundCue.victoryFanfare.bus, .combat)
        XCTAssertTrue(SoundCue.victoryFanfare.ducksAmbience)

        XCTAssertEqual(SoundCue.chestDropSlam.bus, .ui)
        XCTAssertEqual(SoundCue.chestBurstOpen.bus, .ui)
        XCTAssertTrue(SoundCue.chestBurstOpen.ducksAmbience)
        XCTAssertTrue(SoundCue.levelUpFanfare.ducksAmbience)
        XCTAssertFalse(SoundCue.uiTap.ducksAmbience)
        XCTAssertEqual(SoundCue.cameraTargetLock.bus, .ui)
        XCTAssertFalse(SoundCue.cameraTargetLock.ducksAmbience)
        XCTAssertGreaterThanOrEqual(SoundCue.cameraTargetLock.cooldownMs, 2000)
        XCTAssertNil(SoundCue(rawValue: "ui_tab_switch"))
        XCTAssertEqual(SoundCue.allCases.count, 67)

        // Verify all 67 mastered .m4a files are bundled in the app target
        for cue in SoundCue.allCases {
            let url = Bundle.main.url(forResource: cue.resourceName, withExtension: "m4a")
                ?? Bundle.main.url(forResource: cue.resourceName, withExtension: "m4a", subdirectory: "Audio")
                ?? Bundle.main.url(forResource: cue.resourceName, withExtension: "m4a", subdirectory: "Resources/Audio")
            XCTAssertNotNil(url, "Missing bundled audio asset for \(cue.resourceName).m4a")
        }
    }

    func testLaunchStingerCooldownAndCompanionSoundCues() {
        XCTAssertGreaterThanOrEqual(SoundCue.appLaunchStinger.cooldownMs, 2000)

        var seenCues: Set<SoundCue> = []
        for tab in 0..<5 {
            let cue = TabCompanionProfile.profile(for: tab).soundCue
            XCTAssertEqual(cue.bus, .ui)
            seenCues.insert(cue)
        }
        XCTAssertEqual(seenCues.count, 5)
    }
}
