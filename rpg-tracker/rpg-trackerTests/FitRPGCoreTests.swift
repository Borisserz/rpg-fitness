import XCTest
import SwiftUI
import UIKit
import FirebaseFunctions
@testable import rpg_tracker

@MainActor
final class FitRPGCoreTests: XCTestCase {

    func testFindItemResolvesAllSlotsAndRejectsUnknown() {
        XCTAssertEqual(EquipmentItem.findItem(by: "w_arch_1")?.slot, .weapon)
        XCTAssertEqual(EquipmentItem.findItem(by: "a_mage_1")?.slot, .armor)
        XCTAssertEqual(EquipmentItem.findItem(by: "rng_com_1")?.slot, .ring)
        XCTAssertEqual(EquipmentItem.findItem(by: "amu_com_1")?.slot, .amulet)
        XCTAssertNil(EquipmentItem.findItem(by: "nonexistent_item_999"))
    }

    func testCharacterDecodesStrippedPublicLeaderboardPayload() throws {
        let json = """
        {
            "id": "u_pub_1",
            "username": "ShadowArcher",
            "selectedClass": "Archer",
            "avatarName": "avatar_archer",
            "currentLevel": 7,
            "pvpTrophies": 1250,
            "pvpWins": 9,
            "classTrophies": { "Archer": 1250 },
            "stats": { "totalSquats": 140, "totalPushups": 10, "totalPullups": 0, "totalDips": 0 },
            "progressions": { "Archer": { "level": 7, "xp": 40, "totalReps": 140, "storyStage": 4 } }
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(Character.self, from: json)
        XCTAssertEqual(decoded.id, "u_pub_1")
        XCTAssertEqual(decoded.username, "ShadowArcher")
        XCTAssertEqual(decoded.selectedClass, .archer)
        XCTAssertEqual(decoded.level, 7)
        XCTAssertEqual(decoded.stats.totalReps, 150)
        XCTAssertEqual(decoded.unwrappedPvPTrophies, 1250)
    }

    func testClanDecodesStrippedLeaderboardAndActiveBuffs() throws {
        let futureMs = Date().timeIntervalSince1970 * 1000 + 3_600_000
        let json = """
        {
            "id": "clan_1",
            "name": "Iron Guild",
            "emblem": "shield.fill",
            "trophies": 1420,
            "totalReps": 800,
            "level": 3,
            "xp": 120,
            "leaderId": "u1",
            "activeBuffs": { "xp_surge": \(futureMs) },
            "members": [
                { "id": "u1", "username": "Boris", "level": 5, "characterClass": "Swordsman", "role": "Leader" }
            ]
        }
        """.data(using: .utf8)!

        let clan = try JSONDecoder().decode(Clan.self, from: json)
        XCTAssertEqual(clan.id, "clan_1")
        XCTAssertEqual(clan.level, 3)
        XCTAssertTrue(clan.isBuffActive(.xpSurge))
        XCTAssertFalse(clan.isBuffActive(.goldRush))
    }

    func testCharacterStatPointAllocateAndRollback() {
        var hero = Character(id: "u1", username: "Hero", selectedClass: .swordsman, statPoints: 2)
        hero.allocateStatPoint(stat: "STR")
        XCTAssertEqual(hero.statPoints, 1)
        XCTAssertEqual(hero.baseStrength, 11)

        hero.rollbackStatPoint(stat: "STR")
        XCTAssertEqual(hero.statPoints, 2)
        XCTAssertEqual(hero.baseStrength, 10)
    }

    func testDailyQuestServerClaimRecognition() {
        let todayUtc = DailyQuestProgressStore.utcDayKey()
        let hero = Character(
            id: "u1",
            username: "Hero",
            selectedClass: .archer,
            claimedDailyQuests: [todayUtc: ["q_squat_15"]]
        )
        XCTAssertTrue(DailyQuestProgressStore.isClaimed(questId: "q_squat_15", character: hero))
        XCTAssertFalse(DailyQuestProgressStore.isClaimed(questId: "q_push_10", character: hero))
    }

    func testHeroNameRejectsSlursLinksAndShortNames() {
        XCTAssertEqual(UGCText.heroName("  Ada  "), "Ada")
        XCTAssertNil(UGCText.heroName("A"))
        XCTAssertNil(UGCText.heroName("bad fuck name"))
        XCTAssertNil(UGCText.heroName("see https://x.test"))
        XCTAssertEqual(UGCText.clanName("Iron Guild"), "Iron Guild")
        XCTAssertEqual(UGCText.clanDescription(""), "")
        XCTAssertNil(UGCText.clanDescription("mail a@b.co"))
        XCTAssertEqual(UGCText.clanEmblem("shield.fill"), "shield.fill")
    }

    func testCharacterRoundTripPreservesStreaksAndConstellations() throws {
        var hero = Character(id: "u_streak", username: "Valkyrie", selectedClass: .mage)
        hero.unlockedConstellationIds = ["node_str_1", "node_int_2"]
        hero.currentStreak = 7
        hero.bestStreak = 14
        let workoutAt = Date(timeIntervalSince1970: 1_760_000_000)
        hero.lastWorkoutDate = workoutAt

        let encoded = try JSONEncoder().encode(hero)
        let decoded = try JSONDecoder().decode(Character.self, from: encoded)
        XCTAssertEqual(decoded.unwrappedConstellations, ["node_str_1", "node_int_2"])
        XCTAssertEqual(decoded.unwrappedStreak, 7)
        XCTAssertEqual(decoded.unwrappedBestStreak, 14)
        XCTAssertNotNil(decoded.lastWorkoutDate)
    }

    func testDailyQuestProgressStoreSyncsIntoDailyQuestStore() {
        let squatQuest = DailyQuest(
            id: "q_squat_15",
            title: "Leg Day Warrior",
            description: "Perform 15 squats",
            icon: "figure.run",
            iconColor: .green,
            xpReward: 80,
            goldReward: 20,
            targetCount: 15,
            questType: .squats
        )
        let before = DailyQuestStore.shared.currentValue(for: squatQuest)
        DailyQuestProgressStore.recordExercise(for: .archer, amount: 15)
        let after = DailyQuestStore.shared.currentValue(for: squatQuest)
        XCTAssertEqual(after - before, 15, "DailyQuestProgressStore updates must immediately reflect in DailyQuestStore UI")
    }

    func testCharacterDecodingPreservesAltClassLevelWhenCurrentLevelIsHigher() throws {
        // P0: Switching from Lv 5 Swordsman to Lv 1 Archer must NOT inflate Archer to Lv 5
        let json = """
        {
            "id": "u_alt",
            "username": "AltHero",
            "selectedClass": "Archer",
            "currentLevel": 5,
            "progressions": {
                "Swordsman": { "level": 5, "xp": 40, "totalReps": 120, "storyStage": 3 },
                "Archer": { "level": 1, "xp": 10, "totalReps": 2, "storyStage": 1 }
            }
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(Character.self, from: json)
        XCTAssertEqual(decoded.selectedClass, .archer)
        XCTAssertEqual(decoded.level, 1, "Alt class level must remain 1 instead of being overwritten by max currentLevel")
        XCTAssertEqual(decoded.progressions["Swordsman"]?.level, 5)
    }

    func testFitRPGHeroDocumentValidationRejectsSiblingOrDeletedDocs() {
        XCTAssertTrue(FirebaseService.isFitRPGHeroDocument(["id": "u1", "selectedClass": "Mage"]))
        XCTAssertFalse(FirebaseService.isFitRPGHeroDocument(["dailyStepGoal": 10000]))
        XCTAssertFalse(FirebaseService.isFitRPGHeroDocument(["id": "u1", "fitrpgDeletedAt": 123456]))
        XCTAssertFalse(FirebaseService.isFitRPGHeroDocument(["id": "u1", "selectedClass": "InvalidClass"]))
    }

    func testDailyQuestEngineUsesUTCDayBoundary() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let startOfDay = utc.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 0, minute: 5))!
        let endOfSameUtcDay = utc.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 23, minute: 55))!
        let nextUtcDay = utc.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 0, minute: 5))!

        let q1 = DailyQuestEngine.dailyQuests(for: startOfDay).map(\.id)
        let q2 = DailyQuestEngine.dailyQuests(for: endOfSameUtcDay).map(\.id)
        let q3 = DailyQuestEngine.dailyQuests(for: nextUtcDay).map(\.id)

        XCTAssertEqual(q1, q2, "Quests must remain identical throughout the same UTC calendar day")
        XCTAssertNotEqual(q1, q3, "Quests should roll over at UTC midnight")
        XCTAssertGreaterThanOrEqual(DailyQuestEngine.secondsUntilReset, 0)
        XCTAssertLessThanOrEqual(DailyQuestEngine.secondsUntilReset, 86400)
    }

    @MainActor
    func testDailyQuestMix20CapsEachExerciseAt10() {
        let store = DailyQuestStore.shared
        let prev = store.todayProgress
        defer { store.applyProgressSnapshotForTesting(prev) }

        store.resetForAccountSwitch()
        store.record(.squats, amount: 25)
        let mixQuest = DailyQuest(
            id: "q_mix_20",
            title: "Combo Warrior",
            description: "Do 10 pushups + 10 squats",
            icon: "bolt.fill",
            iconColor: .yellow,
            xpReward: 180,
            goldReward: 45,
            targetCount: 20,
            questType: .generic
        )
        XCTAssertEqual(DailyQuestEngine.currentCount(for: mixQuest), 10, "25 squats + 0 pushups must cap squats at 10 for q_mix_20")
    }

    func testBattleEngineCritAndImmediateBossVictory() {
        let engine = BattleEngine.shared
        defer { engine.endBattle() }

        let hero = Character(id: "u_boss_test", username: "Tester", selectedClass: .swordsman)
        let boss = Boss(
            id: "goblin_king",
            name: "Goblin King",
            description: "Test Boss",
            difficulty: .easy,
            maxHealth: 1,
            currentHealth: 1,
            attackPower: 5,
            avatarName: "boss_goblin_brute",
            isGlobalWorldBoss: false,
            attackInterval: 5.0,
            skills: [],
            xpReward: 100,
            goldReward: 25,
            lootDropChance: 0.2,
            possibleLootRarity: [.common]
        )
        engine.startBossRaid(bossTemplate: boss, player: hero)
        // Force remaining HP to 1 so one critical rep kills immediately
        engine.activeBoss?.currentHealth = 1

        engine.registerPlayerRepetition(isCorrectForm: true, isCritical: true)
        XCTAssertEqual(engine.activeBoss?.currentHealth, 0)
        XCTAssertEqual(engine.activeBattle?.status, .completed, "Killing boss on a rep must complete battle immediately without waiting for timer")
        XCTAssertEqual(engine.activeBattle?.winnerId, hero.id)
    }

    func testClientWritableUserKeysExcludeServerProtectedFields() {
        let keys = FirebaseService.clientWritableUserKeys
        XCTAssertTrue(keys.contains("id"))
        XCTAssertTrue(keys.contains("avatarName"))
        XCTAssertFalse(keys.contains("username"), "username is server-authoritative via updateFitRPGUsername CF")
        XCTAssertFalse(keys.contains("usernameLower"), "usernameLower is server-authoritative via updateFitRPGUsername CF")
        XCTAssertFalse(keys.contains("clanId"), "clanId is server-authoritative via Clan Cloud Functions")
        XCTAssertFalse(keys.contains("selectedClass"), "selectedClass is server-authoritative via switchFitRPGClass CF")
        XCTAssertFalse(keys.contains("gold"))
        XCTAssertFalse(keys.contains("currentLevel"))
        XCTAssertFalse(keys.contains("energy"))
        XCTAssertFalse(keys.contains("ownedEquipmentIds"))
        XCTAssertFalse(keys.contains("progressions"))
    }

    func testDigitizedBackgroundsContainAll10CleanScenes() throws {
        let url = try XCTUnwrap(
            Bundle(for: FirebaseService.self).url(forResource: "rpg_ascii_backgrounds", withExtension: "json")
                ?? Bundle.main.url(forResource: "rpg_ascii_backgrounds", withExtension: "json")
        )
        let data = try Data(contentsOf: url)
        let obj = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let scenes = try XCTUnwrap(obj["scenes"] as? [String: [String: Any]])
        XCTAssertEqual(scenes.count, 10)
        let forbidden = CharacterSet(charactersIn: "|/\\-;@%")
        let expectedNames: [String] = [
            BackgroundType.general.rawValue,
            BackgroundType.village.rawValue,
            BackgroundType.castle.rawValue,
            BackgroundType.forest.rawValue,
            BackgroundType.mountain.rawValue,
            BackgroundType.tavern.rawValue,
            BackgroundType.arena.rawValue,
            BackgroundType.trainingRuins.rawValue,
            BackgroundType.clanHall.rawValue,
            BackgroundType.shop.rawValue
        ]
        for name in expectedNames {
            let scene = try XCTUnwrap(scenes[name], "Missing scene \(name)")
            let glyphs = try XCTUnwrap(scene["glyphs"] as? [String])
            XCTAssertFalse(glyphs.isEmpty)
            for row in glyphs {
                XCTAssertNil(row.rangeOfCharacter(from: forbidden), "Scene \(name) contained stick/@ glyph")
            }
        }
    }

    func testClassSelectionVMSwitchesClassesAndWeapons() {
        FirebaseService.shared.currentCharacter = nil
        let vm = ClassSelectionVM()
        for cls in CharacterClass.allCases {
            vm.selectedClass = cls
            XCTAssertEqual(vm.selectedClass, cls)
            XCTAssertEqual(vm.selectedWeapon?.classRestriction, cls)
            XCTAssertEqual(vm.selectedArmor?.classRestriction, cls)
        }
    }

    func testUserFacingCallableErrorSurfacesAppCheckInDebug() {
        let err = NSError(
            domain: FunctionsErrorDomain,
            code: FunctionsErrorCode.unauthenticated.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Unauthenticated"]
        )
        let msg = FirebaseService.userFacingCallableError(err, fallback: "Failed")
        XCTAssertTrue(msg.contains("App Check"), "Expected explicit App Check message in DEBUG, got: \(msg)")
    }

    func testASCIIBackgroundLookCashmereAndStrikeBus() {
        XCTAssertTrue(ASCIIBackgroundLook.allCases.contains(.cashmere))
        XCTAssertEqual(ASCIIBackgroundLook.cashmere.title, "Cashmere")
        XCTAssertEqual(ASCIIBackgroundLook.cashmere.remap(character: "#"), "#")
        XCTAssertEqual(ASCIIBackgroundLook.dots.remap(character: "#"), "⣿")

        let bus = ASCIIBackgroundEventBus.shared
        bus.triggerStrike(intensity: 5.0)
        XCTAssertGreaterThan(bus.lastStrikeTimestamp, 0)
        XCTAssertEqual(bus.strikeIntensity, 2.0, "Strike intensity should clamp at 2.0")
    }

    func testORFXAudioAssetsUseCompressedM4A() throws {
        let manifestURL = try XCTUnwrap(
            Bundle(for: FirebaseService.self).url(forResource: "orfx_manifest", withExtension: "json")
                ?? Bundle.main.url(forResource: "orfx_manifest", withExtension: "json")
        )
        let data = try Data(contentsOf: manifestURL)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let effects = try XCTUnwrap(root["effects"] as? [String: [String: Any]])
        var stems = Set<String>()
        for (_, spec) in effects {
            if let routes = spec["audioRoutes"] as? [[String: Any]] {
                for r in routes {
                    if let stem = r["wavStem"] as? String, !stem.isEmpty {
                        stems.insert(stem)
                    }
                }
            }
        }
        XCTAssertFalse(stems.isEmpty, "Manifest should declare ORFX audio stems")
        for stem in stems {
            let m4a = Bundle.main.url(forResource: stem, withExtension: "m4a")
                ?? Bundle(for: FirebaseService.self).url(forResource: stem, withExtension: "m4a")
            XCTAssertNotNil(m4a, "Expected compressed AAC .m4a audio for stem \(stem)")
        }
    }

    func testExtractSearchPlayerDictionariesReadsPlayersKey() {
        let payload: [String: Any] = [
            "players": [
                ["id": "u_search_1", "username": "NovaKnight", "selectedClass": "Swordsman"]
            ]
        ]
        let list = FirebaseService.extractSearchPlayerDictionaries(from: payload)
        XCTAssertEqual(list?.count, 1)
        XCTAssertEqual(list?.first?["id"] as? String, "u_search_1")

        let legacyPayload: [String: Any] = [
            "results": [
                ["id": "u_legacy_1", "username": "OldClient", "selectedClass": "Archer"]
            ]
        ]
        XCTAssertEqual(FirebaseService.extractSearchPlayerDictionaries(from: legacyPayload)?.count, 1)
    }

    func testServerStampedSurrenderPayloadOmitsStatusAndSkipsClanWarPvPSettle() {
        var serverBattle = Battle(
            id: "b_srv_1",
            type: .duel1v1,
            status: .active,
            localTeam: [],
            opponentTeam: [],
            createdAt: Date()
        )
        serverBattle.createdByServer = true
        let serverPayload = MultiplayerService.surrenderUpdatePayload(for: serverBattle, uid: "u1")
        XCTAssertEqual(serverPayload.keys.sorted(), ["surrenderedBy"])
        XCTAssertEqual(serverPayload["surrenderedBy"] as? String, "u1")
        XCTAssertTrue(MultiplayerService.shouldSettlePvPOnSurrender(for: serverBattle))

        var legacyBattle = Battle(
            id: "b_leg_1",
            type: .duel1v1,
            status: .active,
            localTeam: [],
            opponentTeam: [],
            createdAt: Date()
        )
        legacyBattle.createdByServer = false
        let legacyPayload = MultiplayerService.surrenderUpdatePayload(for: legacyBattle, uid: "u1")
        XCTAssertEqual(legacyPayload["status"] as? String, BattleStatus.completed.rawValue)
        XCTAssertEqual(legacyPayload["surrenderedBy"] as? String, "u1")

        var clanWarBattle = Battle(
            id: "cwar_1",
            type: .clanWar,
            status: .active,
            localTeam: [],
            opponentTeam: [],
            createdAt: Date()
        )
        clanWarBattle.createdByServer = true
        XCTAssertEqual(MultiplayerService.surrenderUpdatePayload(for: clanWarBattle, uid: "u1").keys.sorted(), ["surrenderedBy"])
        XCTAssertFalse(MultiplayerService.shouldSettlePvPOnSurrender(for: clanWarBattle))
    }

    func testASCIIBackgroundRenderSpecUsesSingleFrameWhenStatic() {
        let staticSpec = ASCIIBackgroundRenderSpec.forMode(animated: false)
        XCTAssertEqual(staticSpec.frameCount, 1, "Static ASCII backgrounds must render only 1 frame to prevent ~46 MB RAM waste")
        XCTAssertLessThanOrEqual(staticSpec.renderScale, 1.0)

        let animatedSpec = ASCIIBackgroundRenderSpec.forMode(animated: true)
        XCTAssertEqual(animatedSpec.frameCount, 10)
        XCTAssertLessThanOrEqual(animatedSpec.renderScale, 1.0)
    }

    func testORFXAssetStoreBoundsConcurrencyAndAvoidsSyncBodyDecode() {
        XCTAssertLessThanOrEqual(ORFXAssetStore.maxConcurrentWarmups, 2)
        XCTAssertGreaterThanOrEqual(ORFXAssetStore.frameCacheCountLimit, 14)

        let store = ORFXAssetStore.shared
        store.clearTransientCaches()
        XCTAssertTrue(
            store.cachedFrames(for: .swordsmanArcSlash).isEmpty,
            "cachedFrames(for:) must return empty on cache miss without synchronous PNG decode on @MainActor"
        )
    }

    func testDailyQuestResetForAccountSwitchClearsLocalProgress() {
        DailyQuestProgressStore.recordExercise(for: .archer, amount: 12)
        XCTAssertGreaterThanOrEqual(DailyQuestProgressStore.count(for: .squats), 12)

        DailyQuestProgressStore.resetForAccountSwitch()
        XCTAssertEqual(DailyQuestProgressStore.count(for: .squats), 0)
        XCTAssertEqual(DailyQuestStore.shared.todayProgress.squats, 0)
    }

    func testSyncCharacterPayloadOmitsServerManagedFields() {
        var hero = Character(id: "u_nocl", username: "SoloHero", selectedClass: .archer)
        hero.clanId = "clan_123"
        hero.gold = 9999
        hero.energy = 100
        let payload = FirebaseService.buildSyncCharacterPayload(for: hero)
        XCTAssertNotNil(payload)
        XCTAssertNil(payload?["clanId"], "clanId is strictly server-managed via Clan Cloud Functions")
        XCTAssertNil(payload?["username"], "username is strictly server-managed via updateFitRPGUsername CF")
        XCTAssertNil(payload?["usernameLower"], "usernameLower is strictly server-managed")
        XCTAssertNil(payload?["gold"], "gold is strictly server-managed")
        XCTAssertNil(payload?["energy"], "energy is strictly server-managed")
        XCTAssertEqual(payload?["id"] as? String, "u_nocl")
    }

    func testDailyQuestProgressStoreUsesMaxForStepsAndCalories() {
        DailyQuestProgressStore.resetForAccountSwitch()
        DailyQuestProgressStore.record(.steps, amount: 3000)
        DailyQuestProgressStore.record(.steps, amount: 3000)
        DailyQuestProgressStore.record(.steps, amount: 4200)
        XCTAssertEqual(DailyQuestProgressStore.count(for: .steps), 4200, "Repeated HealthKit step syncs must take max, not double-add")

        DailyQuestProgressStore.record(.calories, amount: 250)
        DailyQuestProgressStore.record(.calories, amount: 250)
        XCTAssertEqual(DailyQuestProgressStore.count(for: .calories), 250, "Repeated HealthKit calorie syncs must take max, not double-add")
        DailyQuestProgressStore.resetForAccountSwitch()
    }

    func testBossRaidPlayerMaxHPScalesWithLevelNotEnergy() {
        let hpLv5 = BossRaidCameraView.computePlayerMaxHP(level: 5, clanBonusHP: 20)
        let hpLv1 = BossRaidCameraView.computePlayerMaxHP(level: 1, clanBonusHP: 0)
        XCTAssertGreaterThan(hpLv5, hpLv1)
        XCTAssertEqual(hpLv5, 195)
        XCTAssertEqual(hpLv1, 115)
    }

    func testUGCTextBlocksSeparatorAndLeetspeakProfanityBypasses() {
        XCTAssertNil(UGCText.heroName("f.u.c.k"))
        XCTAssertNil(UGCText.heroName("b1tchHero"))
        XCTAssertNil(UGCText.clanName("n1gg3r squad"))
        XCTAssertEqual(UGCText.heroName("ShadowKnight"), "ShadowKnight")
        XCTAssertEqual(UGCText.heroName("ВоинСвета"), "ВоинСвета")
    }

    func testSocialAuthDetectsAppleAndGoogleCancellationErrors() {
        let appleCancel = NSError(domain: "com.apple.AuthenticationServices.AuthorizationError", code: 1001)
        let googleCancel = NSError(domain: "com.google.GIDSignIn", code: -5)
        let networkFail = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)

        XCTAssertTrue(SocialAuthService.isCancellationError(appleCancel))
        XCTAssertTrue(SocialAuthService.isCancellationError(googleCancel))
        XCTAssertFalse(SocialAuthService.isCancellationError(networkFail))
    }

    func testCharacterDecodesLastActiveMsFromPublicProfile() throws {
        let expectedMs: Double = 1_765_000_000_000
        let json = """
        {
            "id": "u_online_1",
            "username": "FrostMage",
            "selectedClass": "Mage",
            "lastActiveMs": \(expectedMs)
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(Character.self, from: json)
        let lastActive = try XCTUnwrap(decoded.lastActive)
        XCTAssertEqual(lastActive.timeIntervalSince1970, expectedMs / 1000.0, accuracy: 0.01)
    }

    func testHealthSyncResultTracksDailyTotalsAndFailureFlag() {
        let res = HealthSyncResult(
            steps: 500,
            activeCalories: 40,
            workoutMinutes: 10,
            dailyTotalSteps: 6200,
            dailyTotalCalories: 320,
            xpGained: 0,
            energyGained: 0,
            goldGained: 0,
            didFailServerSync: true
        )
        XCTAssertEqual(res.dailyTotalSteps, 6200)
        XCTAssertEqual(res.dailyTotalCalories, 320)
        XCTAssertTrue(res.didFailServerSync)
    }

    func testSharedWidgetStorePersistsLanguageCode() {
        let previous = SharedWidgetStore.loadLanguageCode()
        defer {
            if let previous {
                SharedWidgetStore.saveLanguageCode(previous, reloadTimelines: false)
            }
        }
        SharedWidgetStore.saveLanguageCode("ru", reloadTimelines: false)
        XCTAssertEqual(SharedWidgetStore.loadLanguageCode(), "ru")
        SharedWidgetStore.saveLanguageCode("en", reloadTimelines: false)
        XCTAssertEqual(SharedWidgetStore.loadLanguageCode(), "en")
    }

    func testPrivacyInfoManifestDeclaresRequiredKeysAndNoTracking() throws {
        let bundle = Bundle(for: FirebaseService.self)
        let url = try XCTUnwrap(
            bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy")
                ?? Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
            "PrivacyInfo.xcprivacy must be bundled in the app target"
        )
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertTrue((plist["NSPrivacyTrackingDomains"] as? [String] ?? []).isEmpty)

        let apiTypes = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let declaredCategories = Set(apiTypes.compactMap { $0["NSPrivacyAccessedAPIType"] as? String })
        XCTAssertTrue(declaredCategories.contains("NSPrivacyAccessedAPICategoryUserDefaults"))

        let collected = try XCTUnwrap(plist["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let productInteraction = collected.first {
            ($0["NSPrivacyCollectedDataType"] as? String) == "NSPrivacyCollectedDataTypeProductInteraction"
        }
        XCTAssertEqual(
            productInteraction?["NSPrivacyCollectedDataTypeLinked"] as? Bool,
            false,
            "ProductInteraction must be marked Linked=false to match Crashlytics/Analytics declaration"
        )
    }

    func testORFXSpriteSheetsMatchDownscaledManifestBounds() throws {
        XCTAssertLessThanOrEqual(ORFXAssetStore.maxConcurrentAudioPlayers, 8)

        let bundle = Bundle(for: FirebaseService.self)
        let url = try XCTUnwrap(
            bundle.url(forResource: "orfx_manifest", withExtension: "json")
                ?? Bundle.main.url(forResource: "orfx_manifest", withExtension: "json")
        )
        let data = try Data(contentsOf: url)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let effects = try XCTUnwrap(root["effects"] as? [String: [String: Any]])
        XCTAssertEqual(effects.count, 19)

        for (code, spec) in effects {
            let frameW = try XCTUnwrap(spec["frameW"] as? Int)
            let frameH = try XCTUnwrap(spec["frameH"] as? Int)
            let pngStem = try XCTUnwrap(spec["pngStem"] as? String)
            let frames = try XCTUnwrap(spec["frames"] as? [[String: Any]])
            XCTAssertLessThanOrEqual(frameW, 192, "\(code) frameW must be <= 192px after 2x downscale")
            XCTAssertLessThanOrEqual(frameH, 192, "\(code) frameH must be <= 192px after 2x downscale")
            let pngURL = try XCTUnwrap(
                bundle.url(forResource: pngStem, withExtension: "png")
                    ?? Bundle.main.url(forResource: pngStem, withExtension: "png"),
                "Missing PNG for \(code)"
            )
            let img = try XCTUnwrap(UIImage(contentsOfFile: pngURL.path)?.cgImage)
            for frame in frames {
                let x = try XCTUnwrap(frame["x"] as? Int)
                let y = try XCTUnwrap(frame["y"] as? Int)
                let w = try XCTUnwrap(frame["w"] as? Int)
                let h = try XCTUnwrap(frame["h"] as? Int)
                XCTAssertLessThanOrEqual(x + w, img.width, "\(code) frame exceeds sheet width")
                XCTAssertLessThanOrEqual(y + h, img.height, "\(code) frame exceeds sheet height")
            }
        }
    }

    func testDungeonBossWaveScalingPreventsHighLevelOneShotting() {
        // Level 1 hero (~260 CP) and Level 10 hero (~944 CP) should both need ~10 / 16 / 24 reps at 1.0x combo.
        for (level, cp) in [(1, 260), (10, 944), (25, 2200)] {
            let powerMult = max(1.0, Double(cp) / 100.0)
            let w1 = DungeonBoss.wave(1, charLevel: level, combatPower: cp)
            let w2 = DungeonBoss.wave(2, charLevel: level, combatPower: cp)
            let w3 = DungeonBoss.wave(3, charLevel: level, combatPower: cp)

            let reps1 = Double(w1.maxHP) / (Double(w1.repDamage) * powerMult)
            let reps2 = Double(w2.maxHP) / (Double(w2.repDamage) * powerMult)
            let reps3 = Double(w3.maxHP) / (Double(w3.repDamage) * powerMult)

            XCTAssertGreaterThanOrEqual(reps1, 9.5, "Wave 1 too squishy at Lv\(level)")
            XCTAssertGreaterThanOrEqual(reps2, 15.5, "Wave 2 too squishy at Lv\(level)")
            XCTAssertGreaterThanOrEqual(reps3, 23.5, "Wave 3 too squishy at Lv\(level)")
        }
    }

    func testClanWarResilientDecodingAndPerClanBossClaims() throws {
        // Partial ClanWar map (e.g. missing phase/phaseEndsAt) must decode safely without failing the whole Clan.
        let clanJson = """
        {
            "id": "clan_resilient",
            "name": "Iron Vanguard",
            "fitrpgModerationStatus": "hidden",
            "activeWar": {
                "opponentClanScore": 100
            }
        }
        """.data(using: .utf8)!
        let clan = try JSONDecoder().decode(Clan.self, from: clanJson)
        XCTAssertEqual(clan.fitrpgModerationStatus, "hidden")
        XCTAssertEqual(clan.activeWar?.phase, .finished)
        XCTAssertEqual(clan.activeWar?.opponentClanScore, 100)

        // Per-clan boss chest claim tracking matches backend readClanBossClaimedCycles
        let charJson = """
        {
            "id": "u_switch",
            "username": "GuildHopper",
            "selectedClass": "Swordsman",
            "claimedClanBossCycles": 4,
            "fitrpgRewardBudget": {
                "clanBossClaimedByClan": {
                    "clan_old": 4
                }
            }
        }
        """.data(using: .utf8)!
        let character = try JSONDecoder().decode(Character.self, from: charJson)
        XCTAssertEqual(character.claimedClanBossCycles(for: "clan_old"), 4)
        XCTAssertEqual(character.claimedClanBossCycles(for: "clan_new"), 0)
    }

    func testAccountDeletionDefersServerAuthDeleteOnlyForAppleCode() {
        XCTAssertFalse(FirebaseService.shouldDeferServerAuthDelete(appleAuthCode: nil))
        XCTAssertFalse(FirebaseService.shouldDeferServerAuthDelete(appleAuthCode: ""))
        XCTAssertFalse(FirebaseService.shouldDeferServerAuthDelete(appleAuthCode: "   "))
        XCTAssertTrue(FirebaseService.shouldDeferServerAuthDelete(appleAuthCode: "c12345.apple.code"))
    }

    func testInfoPlistDeclaresRemoteNotificationAndOmitsUnusedHealthWriteKey() {
        let info = Bundle.main.infoDictionary ?? [:]
        let modes = info["UIBackgroundModes"] as? [String] ?? []
        XCTAssertTrue(modes.contains("remote-notification"), "FCM requires remote-notification background mode")
        XCTAssertNotNil(info["NSHealthShareUsageDescription"], "Read-only HealthKit requires NSHealthShareUsageDescription")
        XCTAssertNil(info["NSHealthUpdateUsageDescription"], "Read-only HealthKit app must not declare unused write usage description")
    }

    func testConstellationCatalogParityAndCaps() {
        let totalNodes = CharacterClass.allCases.reduce(0) { $0 + ConstellationCatalog.nodes(for: $1).count }
        XCTAssertEqual(totalNodes, 25)
        XCTAssertEqual(ConstellationCatalog.nodes(for: .archer).count, 7)
        XCTAssertEqual(ConstellationCatalog.nodes(for: .mage).count, 6)
        XCTAssertEqual(ConstellationCatalog.nodes(for: .swordsman).count, 6)
        XCTAssertEqual(ConstellationCatalog.nodes(for: .healer).count, 6)

        // Root node bonus is active even when unlockedConstellations is empty
        let baseArcher = ConstellationCatalog.computeBonuses(for: .archer, unlockedIds: [])
        XCTAssertEqual(baseArcher.critChance, 0.02, accuracy: 0.0001)

        // Cross-class nodes do not leak into active class bonuses
        let mageWithArcherNodes = ConstellationCatalog.computeBonuses(
            for: .mage,
            unlockedIds: ["archer_1", "archer_2", "mage_1"]
        )
        XCTAssertEqual(mageWithArcherNodes.damageBonus, 0.08, accuracy: 0.0001)
        XCTAssertEqual(mageWithArcherNodes.critChance, 0.0, accuracy: 0.0001)

        // Character convenience computed property mirrors catalog
        var char = Character(id: "u_star", username: "StarHero", selectedClass: .healer)
        char.unlockedConstellationIds = ["healer_1", "healer_2", "healer_4", "healer_5"]
        XCTAssertEqual(char.constellationBonuses.bonusMaxHP, 105)
        XCTAssertEqual(char.constellationBonuses.damageReduction, 0.12, accuracy: 0.0001)
        XCTAssertEqual(char.constellationBonuses.xpBonus, 0.12, accuracy: 0.0001)
    }

    func testClanUnclaimedBossCyclesRespectsJoinedAtBaseline() throws {
        let clanJson = """
        {
            "id": "clan_new",
            "name": "Iron Vanguard",
            "totalReps": 2000,
            "members": [
                {
                    "id": "u_joiner",
                    "username": "Newbie",
                    "level": 5,
                    "characterClass": "Archer",
                    "role": "Member",
                    "repsContributed": 25,
                    "joinedAtClanReps": 1500
                }
            ]
        }
        """.data(using: .utf8)!
        let clan = try JSONDecoder().decode(Clan.self, from: clanJson)
        XCTAssertEqual(clan.members.first?.joinedAtClanReps, 1500)
        // 2000/500 = 4 completed cycles; joined at 1500 -> baseline 3 -> 1 unclaimed cycle (not 4!)
        XCTAssertEqual(clan.unclaimedBossCycles(for: "u_joiner", claimedCycles: 0), 1)
        XCTAssertEqual(clan.unclaimedBossCycles(for: "u_joiner", claimedCycles: 4), 0)
    }

    @MainActor
    func testDailyQuestStoreGettersRemainPureOnStaleDateKey() {
        let store = DailyQuestStore.shared
        let prev = store.todayProgress
        defer { store.applyProgressSnapshotForTesting(prev) }

        var stale = DailyQuestProgress(dateKey: "1999-01-01")
        stale.squats = 42
        stale.claimedQuestIds = ["q_squats_10"]
        store.applyProgressSnapshotForTesting(stale)

        let quests = DailyQuestEngine.dailyQuests()
        if let first = quests.first {
            XCTAssertEqual(store.currentValue(for: first), 0)
            XCTAssertEqual(store.progress(for: first), 0)
        }
        XCTAssertFalse(store.isClaimed("q_squats_10", character: nil))
        XCTAssertEqual(store.todayProgress.dateKey, "1999-01-01")
    }

    func testRemainingDailyWorkoutBudgetClampsByUsedXPAndGold() {
        XCTAssertEqual(FirebaseService.pveBattleEnergyCost, 10)
        let today = DailyQuestProgressStore.utcDayKey()
        var char = Character(id: "u_budget", username: "Tester", selectedClass: .swordsman)
        char.fitrpgRewardBudget = FitRPGRewardBudget(
            day: today,
            workoutReps: 32,
            workoutXp: 200,
            workoutGold: 51
        )
        let remaining = FirebaseService.remainingDailyWorkoutBudget(for: char, utcDayKey: today)
        XCTAssertEqual(remaining.reps, 18)
        XCTAssertEqual(remaining.xp, 0)
        XCTAssertEqual(remaining.gold, 29)
    }

    func testUserFacingCallableErrorPreservesServerReasonsAndHandlesUnavailable() {
        let rateErr = NSError(
            domain: FunctionsErrorDomain,
            code: FunctionsErrorCode.resourceExhausted.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "World boss attack rate limit reached."]
        )
        let rateMsg = FirebaseService.userFacingCallableError(rateErr, fallback: "Generic failure")
        XCTAssertTrue(
            rateMsg.contains("World boss") || rateMsg.contains("лимит"),
            "Expected server rate limit reason preserved, got: \(rateMsg)"
        )

        let permErr = NSError(
            domain: FunctionsErrorDomain,
            code: FunctionsErrorCode.permissionDenied.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Only the Guild Master can kick Officers."]
        )
        XCTAssertEqual(
            FirebaseService.userFacingCallableError(permErr, fallback: "Generic failure"),
            "Only the Guild Master can kick Officers."
        )

        let unavailableErr = NSError(
            domain: FunctionsErrorDomain,
            code: FunctionsErrorCode.unavailable.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "The Internet connection appears to be offline."]
        )
        XCTAssertEqual(
            FirebaseService.userFacingCallableError(unavailableErr, fallback: "Network offline fallback"),
            "Network offline fallback"
        )
    }

    func testDailyCapAndWorldBossOutcomeHelpers() {
        let capErr = NSError(
            domain: FunctionsErrorDomain,
            code: FunctionsErrorCode.resourceExhausted.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Daily story stage reward limit reached."]
        )
        XCTAssertTrue(FirebaseService.isDailyCapError(capErr))

        let otherErr = NSError(
            domain: FunctionsErrorDomain,
            code: FunctionsErrorCode.unavailable.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Network timeout"]
        )
        XCTAssertFalse(FirebaseService.isDailyCapError(otherErr))

        let parsed = FirebaseService.parseWorldBossAttackOutcome([
            "damage": 1420,
            "graceWindow": true,
            "consolationXp": 95,
            "consolationGold": 32,
        ])
        XCTAssertEqual(
            parsed,
            WorldBossAttackOutcome(damage: 1420, graceWindow: true, consolationXp: 95, consolationGold: 32)
        )
        XCTAssertNil(FirebaseService.parseWorldBossAttackOutcome(["damage": 0]))

        var char = Character(id: "u_boss", username: "Raider", selectedClass: .archer)
        let now = Date()
        char.worldBossAttackCount = 20
        char.worldBossAttackWindowStart = now.addingTimeInterval(-600)
        XCTAssertEqual(char.worldBossAttacksRemaining(now: now), 0)
        char.worldBossAttackWindowStart = now.addingTimeInterval(-3700)
        XCTAssertEqual(char.worldBossAttacksRemaining(now: now), Character.worldBossAttacksPerHour)
    }

    func testLivingBackgroundAssetRoutingAndBurstBus() {
        XCTAssertEqual(BackgroundType.mountain.artworkAssetName, "rpg_bg_wilderness")
        XCTAssertEqual(BackgroundType.castle.artworkAssetName, "bg_clan_hall")
        XCTAssertEqual(BackgroundType.village.artworkAssetName, "bg_tavern")
        XCTAssertEqual(BackgroundType.forest.artworkAssetName, "bg_green_forest")
        XCTAssertEqual(BackgroundType.tavern.artworkAssetName, "bg_tavern")

        let bus = ASCIIBackgroundEventBus.shared
        bus.triggerBurst(.forgeHammer, intensity: 4.0)
        XCTAssertEqual(bus.burstKind, .forgeHammer)
        XCTAssertEqual(bus.burstIntensity, 2.0, accuracy: 0.001)

        bus.triggerBurst(.windGust, intensity: 0.1)
        XCTAssertEqual(bus.burstKind, .windGust)
        XCTAssertEqual(bus.burstIntensity, 0.6, accuracy: 0.001)
    }

    func testTabCompanionProfilesCoverAllFiveTabs() {
        var seenAssets: Set<String> = []
        for tab in 0..<5 {
            let profile = TabCompanionProfile.profile(for: tab)
            XCTAssertEqual(profile.tabIndex, tab)
            XCTAssertFalse(profile.assetName.isEmpty)
            XCTAssertFalse(profile.hintsEN.isEmpty)
            XCTAssertFalse(profile.hintsRU.isEmpty)
            XCTAssertEqual(profile.hintsEN.count, profile.hintsRU.count)
            seenAssets.insert(profile.assetName)
        }
        XCTAssertEqual(seenAssets.count, 5)
        XCTAssertEqual(TabCompanionProfile.profile(for: 1).frameAssets.count, 3)
        XCTAssertEqual(TabCompanionProfile.profile(for: 2).frameAssets.count, 4)
        XCTAssertEqual(TabCompanionProfile.profile(for: 4).frameAssets.count, 4)

        for kind in SubscreenCompanionKind.allCases {
            XCTAssertGreaterThanOrEqual(kind.frameAssets.count, 2)
            XCTAssertFalse(kind.hintsEN.isEmpty)
            XCTAssertEqual(kind.hintsEN.count, kind.hintsRU.count)
        }

        let flameSword = EquipmentItem.findWeapon(by: "wpn_epi_3")
        XCTAssertEqual(flameSword?.getAssetImageName(), "pixel_weapon_flame_sword")
        XCTAssertEqual(flameSword?.isPixelArtIcon, true)

        // Verify 40-stage meadow winding road climbs bottom -> top and all 8 mob species are wired
        let p1 = MeadowWorldGeometry.stagePoint(for: 1, width: 400)
        let p40 = MeadowWorldGeometry.stagePoint(for: 40, width: 400)
        XCTAssertGreaterThan(p1.y, p40.y)
        XCTAssertEqual(MeadowMobSpecies.allCases.count, 8)
        for sp in MeadowMobSpecies.allCases {
            XCTAssertFalse(sp.idleFrames.isEmpty)
            XCTAssertFalse(sp.phrasesRU.isEmpty)
            XCTAssertFalse(sp.phrasesEN.isEmpty)
        }
        XCTAssertGreaterThanOrEqual(MeadowMobPlacement.allPlacements.count, 20)

        // Verify all 5 rarity pixel chests (closed/cracked/open), spark palettes, 20 RPG backdrops, and 4 Awakened Cat poses
        var distinctSparkHexes: Set<String> = []
        for rarity in ItemRarity.allCases {
            for stage in [BossChestStage.closed, .cracked, .open] {
                let name = BossLootChestSpec.chestAssetName(rarity: rarity, stage: stage)
                XCTAssertTrue(name.hasPrefix("chest_pixel_"))
            }
            let catPose = BossLootChestSpec.catPresenterAsset(rarity: rarity)
            XCTAssertTrue(catPose.hasPrefix("cat_loot_presenter_"))

            let sparkPalette = ChestTapSparkPalette.palette(for: rarity)
            XCTAssertFalse(sparkPalette.primaryHex.isEmpty)
            distinctSparkHexes.insert(sparkPalette.primaryHex)

            let bgIdx = BossLootBackdropCatalog.backdropIndex(for: "Infernal Titan", rarity: rarity, seedOffset: 2)
            XCTAssertTrue(BossLootBackdropCatalog.all.indices.contains(bgIdx))
        }
        XCTAssertEqual(distinctSparkHexes.count, ItemRarity.allCases.count)
        XCTAssertEqual(BossLootBackdropCatalog.all.count, 20)
        XCTAssertEqual(Set(BossLootBackdropCatalog.all.map(\.assetName)).count, 20)
        XCTAssertGreaterThan(ChestSparkTier.finalOpen.particleCount, ChestSparkTier.tapCrack.particleCount)
        XCTAssertEqual(BossLootChestSpec.cardBiome(for: .common), .tavernMoss)
        XCTAssertEqual(BossLootChestSpec.cardBiome(for: .rare), .tavernMoss)
        XCTAssertEqual(BossLootChestSpec.cardBiome(for: .legendary), .royalKingdom)

        // Verify Clash-style chest physics curves settle strictly to rest with zero scale/offset drift
        let dropStart = ClashChestMotionCurve.dropTransform(progress: 0.0)
        XCTAssertLessThan(dropStart.scaleX, 0.5)
        XCTAssertEqual(ClashChestMotionCurve.dropTransform(progress: 1.0), .rest)
        XCTAssertEqual(ClashChestMotionCurve.crackBounceTransform(progress: 1.0), .rest)
        XCTAssertEqual(ClashChestMotionCurve.openPopTransform(progress: 1.0), .rest)

        let rumble = ClashChestMotionCurve.chargeRumbleTransform(progress: 0.85)
        XCTAssertGreaterThan(rumble.scaleX, 1.15)
        XCTAssertLessThan(rumble.scaleY, 0.85)
        XCTAssertEqual(ClashChestMotionCurve.cardSpinAngle(progress: 0.0), 0.0, accuracy: 0.001)
        XCTAssertEqual(ClashChestMotionCurve.cardSpinAngle(progress: 1.0), 1080.0, accuracy: 0.001)
    }

    func testNotificationChallengeTicketValidation() {
        let duelTicket = MatchmakingTicket(
            id: "t1",
            uid: "friend1",
            playerClass: .swordsman,
            playerLevel: 5,
            playerAvatar: "avatar_knight",
            playerName: "FriendOne",
            status: .waitingForFriend,
            battleId: nil,
            teamType: .duel1v1,
            team: nil,
            targetUid: "me1",
            pendingInvites: nil
        )
        XCTAssertEqual(
            MultiplayerService.evaluateNotificationChallenge(
                ticket: duelTicket,
                myUid: "me1",
                expectedType: "duel",
                blockedUIDs: []
            ),
            .duel
        )
        XCTAssertEqual(
            MultiplayerService.evaluateNotificationChallenge(
                ticket: duelTicket,
                myUid: "me1",
                expectedType: "duel",
                blockedUIDs: ["friend1"]
            ),
            .expired
        )
        XCTAssertEqual(
            MultiplayerService.evaluateNotificationChallenge(
                ticket: nil,
                myUid: "me1",
                expectedType: "duel",
                blockedUIDs: []
            ),
            .expired
        )

        let teamTicket = MatchmakingTicket(
            id: "t2",
            uid: "friend1",
            playerClass: .mage,
            playerLevel: 7,
            playerAvatar: "avatar_mage",
            playerName: "Host",
            status: .searchingTeammates,
            battleId: nil,
            teamType: .team3v3,
            team: nil,
            targetUid: nil,
            pendingInvites: ["me1"]
        )
        XCTAssertEqual(
            MultiplayerService.evaluateNotificationChallenge(
                ticket: teamTicket,
                myUid: "me1",
                expectedType: "teamInvite",
                blockedUIDs: []
            ),
            .teamInvite
        )
        XCTAssertEqual(
            MultiplayerService.evaluateNotificationChallenge(
                ticket: teamTicket,
                myUid: "otherUser",
                expectedType: "teamInvite",
                blockedUIDs: []
            ),
            .expired
        )
    }

    // MARK: - Wave 0 P0 Regression Tests (BattleEngine & DungeonVM)

    func testBattleEngineBossRaidWithoutSessionIdFailsSettlementSafely() {
        let engine = BattleEngine.shared
        defer { engine.endBattle() }

        let hero = Character(id: "u_boss_nosession", username: "Tester", selectedClass: .swordsman)
        let boss = Boss(
            id: "goblin_king",
            name: "Goblin King",
            description: "Test Boss",
            difficulty: .easy,
            maxHealth: 1,
            currentHealth: 1,
            attackPower: 5,
            avatarName: "boss_goblin_brute",
            isGlobalWorldBoss: false,
            attackInterval: 5.0,
            skills: [],
            xpReward: 100,
            goldReward: 25,
            lootDropChance: 0.2,
            possibleLootRarity: [.common]
        )
        engine.startBossRaid(bossTemplate: boss, player: hero, sessionId: nil)
        engine.activeBoss?.currentHealth = 1
        engine.registerPlayerRepetition(isCorrectForm: true, isCritical: true)

        XCTAssertEqual(
            engine.raidRewardSettlement,
            .failed,
            "Without a server-stamped sessionId, BattleEngine must fail settlement immediately instead of calling resolvePvEBattle without sessionId"
        )
    }

    func testDungeonVictoryDefersLifetimeStatsToServerWhileDefeatSyncsLocally() {
        XCTAssertFalse(
            DungeonVM.shouldSyncLifetimeStatsLocally(forServerSettledVictory: true),
            "Victory settles reps atomically via resolvePvEBattle CF and must NOT double-count via local syncCharacter"
        )
        XCTAssertTrue(
            DungeonVM.shouldSyncLifetimeStatsLocally(forServerSettledVictory: false),
            "Defeat / early exit does not call resolvePvEBattle CF and should preserve reps locally"
        )
    }

    // MARK: - Wave 1 Regression Tests

    func testShouldEmitLevelUpEventRequiresSameUserAndSameClass() {
        var archer = Character(id: "u1", username: "Hero", selectedClass: .archer)
        archer.progressions[CharacterClass.archer.rawValue] = ClassProgression(level: 2, xp: 0, totalReps: 0)

        var archerLeveled = archer
        archerLeveled.progressions[CharacterClass.archer.rawValue] = ClassProgression(level: 3, xp: 0, totalReps: 0)
        XCTAssertTrue(
            FirebaseService.shouldEmitLevelUpEvent(previous: archer, updated: archerLeveled),
            "Same hero & same class increasing level must emit level-up"
        )

        var swordsmanHigher = Character(id: "u1", username: "Hero", selectedClass: .swordsman)
        swordsmanHigher.progressions[CharacterClass.swordsman.rawValue] = ClassProgression(level: 7, xp: 0, totalReps: 0)
        XCTAssertFalse(
            FirebaseService.shouldEmitLevelUpEvent(previous: archer, updated: swordsmanHigher),
            "Switching to a higher-level class must NOT emit a false level-up banner"
        )

        var otherUser = Character(id: "u2", username: "Other", selectedClass: .archer)
        otherUser.progressions[CharacterClass.archer.rawValue] = ClassProgression(level: 10, xp: 0, totalReps: 0)
        XCTAssertFalse(
            FirebaseService.shouldEmitLevelUpEvent(previous: archer, updated: otherUser),
            "Switching accounts must NOT emit a false level-up banner"
        )
    }

    func testValidateEquipItemRejectsUnownedWrongSlotAndWrongClass() {
        var archer = Character(id: "u_eq", username: "Robin", selectedClass: .archer)
        let swordsmanWeapon = EquipmentItem.allShopWeapons.first { $0.classRestriction == .swordsman }
        XCTAssertNotNil(swordsmanWeapon)
        if let sw = swordsmanWeapon {
            archer.ownedEquipmentIds.append(sw.id)
            XCTAssertNotNil(
                FirebaseService.validateEquipEligibility(itemId: sw.id, slot: .weapon, for: archer),
                "Equipping a Swordsman-only weapon on an Archer must be rejected before optimistic mutation"
            )
            XCTAssertNotNil(
                FirebaseService.validateEquipEligibility(itemId: sw.id, slot: .armor, for: archer),
                "Equipping a weapon into armor slot must be rejected"
            )
        }
        XCTAssertNotNil(
            FirebaseService.validateEquipEligibility(itemId: "nonexistent_item_xyz", slot: .weapon, for: archer),
            "Unowned / unknown item must be rejected"
        )
    }

    func testHealthKitProcessedWorkoutStorageKeyIsScopedByUid() {
        let keyA = HealthKitService.processedWorkoutsStorageKey(for: "uid_alpha")
        let keyB = HealthKitService.processedWorkoutsStorageKey(for: "uid_beta")
        XCTAssertNotEqual(keyA, keyB, "Processed HealthKit workout UUIDs must be namespaced per user UID")
        XCTAssertTrue(keyA.contains("uid_alpha"))
    }

    func testLoadLocalAvatarReturnsNilForUnknownAssetInsteadOfKnightFallback() {
        XCTAssertNil(
            EmptyView().loadLocalAvatar(named: "nonexistent_avatar_asset_xyz"),
            "Unknown avatar names must return nil so callers fall back to the hero's class icon instead of Knight"
        )
    }

    func testDungeonVMPauseClearsIdleWarningAndPreventsImmediateStrike() {
        let vm = DungeonVM()
        vm.idleWarning = true
        vm.setPaused(true)
        XCTAssertFalse(vm.idleWarning, "Pausing DungeonVM for Flee dialog must clear active idle warning")
        vm.setPaused(false)
        XCTAssertFalse(vm.idleWarning, "Resuming DungeonVM must not immediately re-trigger idle warning")
    }

    func testCharacterLeaderboardMaxAndPerClassLevelHelpers() {
        var hero = Character(id: "u_lb", username: "MultiClass", selectedClass: .mage)
        hero.currentLevel = 15
        hero.progressions[CharacterClass.archer.rawValue] = ClassProgression(level: 15, xp: 40, totalReps: 600)
        hero.progressions[CharacterClass.mage.rawValue] = ClassProgression(level: 2, xp: 10, totalReps: 25)
        hero.pvpTrophies = 310
        hero.classTrophies = [CharacterClass.archer.rawValue: 480]

        XCTAssertEqual(hero.level, 2, "Active class level should remain Mage level 2")
        XCTAssertEqual(hero.maxClassLevel, 15, "Global leaderboard level must reflect highest class level (15), not alt class level (2)")
        XCTAssertEqual(hero.level(for: .archer), 15, "Archer tab must display Archer class level")
        XCTAssertEqual(hero.level(for: .mage), 2, "Mage tab must display Mage class level")
        XCTAssertEqual(hero.reps(for: .archer), 600)
        XCTAssertEqual(hero.trophies(for: .archer), 480)
        XCTAssertEqual(hero.trophies(for: .mage), 310, "Active class without explicit classTrophies entry falls back to pvpTrophies")
        XCTAssertEqual(hero.trophies(for: .healer), 0, "Inactive class without trophies must return 0")
    }

    @MainActor
    func testHapticManagerRespectsUserDefaultsToggle() {
        let original = UserDefaults.standard.object(forKey: HapticManager.enabledKey)
        defer {
            if let original {
                UserDefaults.standard.set(original, forKey: HapticManager.enabledKey)
            } else {
                UserDefaults.standard.removeObject(forKey: HapticManager.enabledKey)
            }
        }
        UserDefaults.standard.removeObject(forKey: HapticManager.enabledKey)
        XCTAssertTrue(HapticManager.isEnabled, "Haptics should default to enabled when unset")
        HapticManager.isEnabled = false
        XCTAssertFalse(HapticManager.isEnabled, "Disabling haptics should persist to UserDefaults")
        HapticManager.isEnabled = true
        XCTAssertTrue(HapticManager.isEnabled)
    }

    func testCharacterDecodesLegacyDocumentWithMissingStoryStageStatsAndBadOptionalTypes() throws {
        // Simulates a legacy or shared-ecosystem Firestore user doc missing `id`, `storyStage`,
        // partial `stats`, and mismatched optional field types that previously crashed decoding
        // and kicked returning players back to ClassSelectionView on every cold launch.
        let legacyJSON: [String: Any] = [
            "username": "OldHero",
            "selectedClass": "Swordsman",
            "currentLevel": 7,
            "stats": ["totalPullups": 42], // missing totalSquats/totalPushups/totalDips
            "progressions": [
                "Swordsman": ["level": 7, "xp": 120] // missing totalReps & storyStage
            ],
            "claimedDailyQuests": ["2026-01-01": true], // wrong legacy shape
            "lastActive": "not-a-timestamp",
        ]
        let data = try JSONSerialization.data(withJSONObject: legacyJSON)
        let decoded = try JSONDecoder().decode(Character.self, from: data)

        XCTAssertEqual(decoded.username, "OldHero")
        XCTAssertEqual(decoded.selectedClass, .swordsman)
        XCTAssertEqual(decoded.level, 7)
        XCTAssertEqual(decoded.stats.totalPullups, 42)
        XCTAssertEqual(decoded.stats.totalSquats, 0)
        XCTAssertEqual(decoded.storyStage, 1)
    }
}
