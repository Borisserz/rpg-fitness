import XCTest
import SwiftUI
import UIKit
import FirebaseFunctions
import FirebaseFirestore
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

    func testClientWritableUserKeysExcludeServerProtectedFields() {
        let keys = FirebaseService.clientWritableUserKeys
        XCTAssertTrue(keys.contains("id"))
        XCTAssertTrue(keys.contains("avatarName"))
        XCTAssertFalse(keys.contains("username"), "username is server-authoritative via updateFitRPGUsername CF")
        XCTAssertFalse(keys.contains("usernameLower"), "usernameLower is server-authoritative via updateFitRPGUsername CF")
        XCTAssertFalse(keys.contains("clanId"), "clanId is server-authoritative via Clan Cloud Functions")
        XCTAssertFalse(keys.contains("selectedClass"), "selectedClass is server-authoritative via switchFitRPGClass CF")
        XCTAssertFalse(keys.contains("stats"), "stats is server-authoritative via awardActivityRewards / battle CFs")
        XCTAssertFalse(keys.contains("gold"))
        XCTAssertFalse(keys.contains("currentLevel"))
        XCTAssertFalse(keys.contains("energy"))
        XCTAssertFalse(keys.contains("ownedEquipmentIds"))
        XCTAssertFalse(keys.contains("progressions"))

        var hero = Character(id: "u_stats_guard", username: "StatsGuard", selectedClass: .archer)
        hero.stats.totalSquats = 123
        let payload = FirebaseService.buildSyncCharacterPayload(for: hero)
        XCTAssertNil(payload?["stats"], "buildSyncCharacterPayload must NEVER include server-protected stats")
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

    func testInfoPlistDeclaresRemoteNotificationAndOmitsUnusedHealthWriteKey() throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let modes = info["UIBackgroundModes"] as? [String] ?? []
        XCTAssertTrue(modes.contains("remote-notification"), "FCM requires remote-notification background mode")
        XCTAssertNotNil(info["NSHealthShareUsageDescription"], "Read-only HealthKit requires NSHealthShareUsageDescription")
        let updateDescription = try XCTUnwrap(
            info["NSHealthUpdateUsageDescription"] as? String,
            "Apple App Store Connect static validation requires NSHealthUpdateUsageDescription when HealthKit entitlement is enabled"
        )
        let lower = updateDescription.lowercased()
        XCTAssertTrue(
            lower.contains("does not write") || lower.contains("read-only") || lower.contains("solely to read") || lower.contains("не записывает"),
            "NSHealthUpdateUsageDescription must explicitly state read-only / does not write to Apple Health, got: \(updateDescription)"
        )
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

    // MARK: - Wave 0 P0 Regression Tests (DungeonVM)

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

    // MARK: - Wave 1B Multiplayer, Dungeon, Live Activity, Client Permission & Compliance Tests

    func testPvPRewardsEarlySurrenderReturnsZeroXPAndZeroGold() {
        let early = FitRPGEconomyCaps.pvpRewards(outcome: "early_surrender")
        XCTAssertEqual(early.xp, 0, "early_surrender must award 0 XP (not fall through to Draw)")
        XCTAssertEqual(early.gold, 0, "early_surrender must award 0 Gold (not fall through to Draw)")

        let win = FitRPGEconomyCaps.pvpRewards(outcome: "win")
        XCTAssertEqual(win.xp, FitRPGEconomyCaps.pvpWinXP)
        XCTAssertEqual(win.gold, FitRPGEconomyCaps.pvpWinGold)

        let loss = FitRPGEconomyCaps.pvpRewards(outcome: "loss")
        XCTAssertEqual(loss.xp, FitRPGEconomyCaps.pvpLossXP)
        XCTAssertEqual(loss.gold, FitRPGEconomyCaps.pvpLossGold)

        let draw = FitRPGEconomyCaps.pvpRewards(outcome: "draw")
        XCTAssertEqual(draw.xp, FitRPGEconomyCaps.pvpDrawXP)
        XCTAssertEqual(draw.gold, FitRPGEconomyCaps.pvpDrawGold)
    }

    @MainActor
    func testDungeonVMCombatPauseAndLocalStatsRepDeltaClamping() {
        let vm = DungeonVM()
        XCTAssertFalse(vm.isCombatPaused)
        vm.idleWarning = true
        vm.setCombatPaused(true)
        XCTAssertTrue(vm.isCombatPaused)
        XCTAssertFalse(vm.idleWarning)
        vm.setCombatPaused(false)
        XCTAssertFalse(vm.isCombatPaused)

        XCTAssertEqual(DungeonVM.clampedLocalStatsRepDelta(350), 200, "Local non-victory stats sync must clamp delta to <= 200")
        XCTAssertEqual(DungeonVM.clampedLocalStatsRepDelta(200), 200)
        XCTAssertEqual(DungeonVM.clampedLocalStatsRepDelta(42), 42)
        XCTAssertEqual(DungeonVM.clampedLocalStatsRepDelta(-10), 0)
    }

    @MainActor
    func testMultiplayerForceEndBattleTimeoutReturnsFalseBefore59sAndTrueWhenCompleted() {
        let svc = MultiplayerService.shared
        let prevBattle = svc.activeBattle
        defer { svc.activeBattle = prevBattle }

        let me = BattlePlayer(id: "u_me", name: "Me", characterClass: .archer, health: 100, maxHealth: 100)
        let opp = BattlePlayer(id: "bot_1", name: "Bot", characterClass: .mage, health: 100, maxHealth: 100)

        // Fresh active battle (< 59s elapsed): must return false so caller keeps retrying.
        svc.activeBattle = Battle(
            id: "b_fresh_\(UUID().uuidString)",
            type: .clanWar,
            status: .active,
            localTeam: [me],
            opponentTeam: [opp],
            createdByServer: true,
            createdAt: Date(),
            secondsRemaining: 0
        )
        XCTAssertFalse(svc.forceEndBattleTimeout(), "forceEndBattleTimeout must return false before 59s elapsed")
        XCTAssertEqual(svc.activeBattle?.status, .active)

        // Already completed battle: must return true.
        svc.activeBattle?.status = .completed
        XCTAssertTrue(svc.forceEndBattleTimeout(), "forceEndBattleTimeout must return true when battle is already completed")

        // Active battle past 59s elapsed: must settle and return true.
        svc.activeBattle = Battle(
            id: "b_expired_\(UUID().uuidString)",
            type: .clanWar,
            status: .active,
            localTeam: [me],
            opponentTeam: [opp],
            createdByServer: true,
            createdAt: Date().addingTimeInterval(-65),
            secondsRemaining: 0
        )
        XCTAssertTrue(svc.forceEndBattleTimeout(), "forceEndBattleTimeout must return true once >= 59s elapsed")
        XCTAssertEqual(svc.activeBattle?.status, .completed)
    }

    @MainActor
    func testAcceptDuelPreservesIncomingDuelBannerWhenInsufficientEnergy() {
        let fb = FirebaseService.shared
        let mp = MultiplayerService.shared
        let prevChar = fb.currentCharacter
        let prevDuel = mp.incomingDuel
        let prevErr = mp.matchmakingError
        defer {
            fb.currentCharacter = prevChar
            mp.incomingDuel = prevDuel
            mp.matchmakingError = prevErr
        }

        let lowEnergyHero = Character(id: "u_low_en", username: "TiredHero", selectedClass: .archer, energy: 4, maxEnergy: 100)
        fb.currentCharacter = lowEnergyHero

        let invite = MatchmakingTicket(
            id: "ticket_duel_low_en",
            uid: "friend_1",
            playerClass: .mage,
            playerLevel: 5,
            playerAvatar: "avatar_mage",
            playerName: "Rival",
            status: .waitingForFriend,
            battleId: "fduel_1",
            teamType: .duel1v1,
            team: nil,
            targetUid: lowEnergyHero.id
        )
        mp.incomingDuel = invite
        mp.matchmakingError = nil

        mp.acceptDuel(invite)

        XCTAssertNotNil(mp.incomingDuel, "acceptDuel must NOT clear incomingDuel when player lacks energy")
        XCTAssertNotNil(mp.matchmakingError, "acceptDuel must surface an insufficient energy error")
    }

    @MainActor
    func testLiveActivityManagerSerializesEndAndAwaitsStaleEndBeforeRequest() async {
        var events: [String] = []
        var staleIds = ["stale_1"]
        var requestedCount = 0

        let manager = LiveActivityManager(
            areActivitiesEnabled: { true },
            existingActivityIds: { staleIds },
            requestActivity: { _, _ in
                requestedCount += 1
                let id = "act_\(requestedCount)"
                events.append("request:\(id)")
                staleIds.append(id)
                return id
            },
            updateActivity: { id, _ in
                events.append("update:\(id)")
            },
            endActivity: { id in
                try? await Task.sleep(nanoseconds: 20_000_000)
                events.append("end:\(id)")
                staleIds.removeAll { $0 == id }
            }
        )

        let token = manager.startLiveActivity(
            bossName: "Goblin Brute",
            bossImage: "boss_goblin_brute",
            exerciseName: "Squats",
            initialReps: 0,
            bossCurrentHP: 100,
            bossMaxHP: 100,
            endDate: Date().addingTimeInterval(60)
        )
        XCTAssertNotNil(token)

        // Queue an update, then immediately end before the update can run.
        manager.updateLiveActivity(repCount: 5, bossCurrentHP: 80, bossMaxHP: 100, endDate: Date().addingTimeInterval(60))
        await manager.endLiveActivity(activityId: token)

        // Stale activity must be ended before any request could ever happen, and ending immediately after start
        // must cancel both the queued update AND the unstarted request (never resurrecting an ended Live Activity).
        XCTAssertEqual(events.first, "end:stale_1", "startLiveActivity must await ending stale activities first")
        XCTAssertFalse(events.contains(where: { $0.hasPrefix("update:") }), "endLiveActivity must invalidate in-flight updates")
        XCTAssertFalse(events.contains(where: { $0.hasPrefix("request:") }), "Immediate end after start must prevent zombie Activity.request")

        // Second scenario: let start complete, then queue update + end -> end runs after start, update is skipped.
        events.removeAll()
        staleIds = ["stale_2"]
        let token2 = manager.startLiveActivity(
            bossName: "Ancient Dragon",
            bossImage: "boss_ancient_dragon",
            exerciseName: "Push-ups",
            initialReps: 0,
            bossCurrentHP: 500,
            bossMaxHP: 500,
            endDate: Date().addingTimeInterval(60)
        )
        await manager.flushPendingOperationsForTesting()
        XCTAssertEqual(events, ["end:stale_2", "request:act_1"], "Stale activity must finish ending BEFORE new Activity.request")

        manager.updateLiveActivity(repCount: 1, bossCurrentHP: 480, bossMaxHP: 500, endDate: Date().addingTimeInterval(60))
        await manager.endLiveActivity(activityId: token2)
        XCTAssertEqual(events, ["end:stale_2", "request:act_1", "end:act_1"], "Serialized end must skip invalidated in-flight update and end active activity")
    }

    func testUpdateAvatarPayloadContainsOnlyAvatarNameAndNeverStats() {
        let payload = FirebaseService.buildUpdateAvatarPayload("avatar_mage")
        XCTAssertEqual(Set(payload.keys), Set(["avatarName"]))
        XCTAssertEqual(payload["avatarName"] as? String, "avatar_mage")
        XCTAssertNil(payload["stats"], "updateAvatar must NEVER include stats in the Firestore write")
    }

    func testPlaceholderBattleUsesServerTimestampAndDecodesMissingCreatedAt() throws {
        let me = BattlePlayer(id: "u1", name: "Hero", characterClass: .swordsman, health: 110, maxHealth: 110)
        var battle = Battle(id: "fduel_test", type: .duel1v1, status: .searching, localTeam: [me], opponentTeam: [])
        battle.ensureParticipantUids()

        let encoded = try MultiplayerService.encodePlaceholderBattle(battle)
        XCTAssertTrue(encoded["createdAt"] is FieldValue, "Placeholder battle must stamp createdAt with FieldValue.serverTimestamp()")

        // Latency-compensated local Firestore snapshot before server timestamp resolves has createdAt = null/missing
        let rawJSON: [String: Any] = [
            "id": "fduel_test",
            "type": BattleType.duel1v1.rawValue,
            "status": BattleStatus.searching.rawValue,
            "localTeam": [[
                "id": "u1",
                "name": "Hero",
                "characterClass": CharacterClass.swordsman.rawValue,
                "health": 110,
                "maxHealth": 110,
                "reps": 0,
                "shield": 0
            ]],
            "opponentTeam": [],
            "participantUids": ["u1"],
            "createdAt": NSNull()
        ]
        let data = try JSONSerialization.data(withJSONObject: rawJSON)
        let decoded = try JSONDecoder().decode(Battle.self, from: data)
        XCTAssertEqual(decoded.id, "fduel_test")
        XCTAssertEqual(decoded.localTeam.count, 1)
    }

    func testAccountDeletionPipelineRunsDeleteAuthBeforeClearLocalSessionAndPreservesUIOnAuthFailure() async throws {
        var steps: [String] = []
        let warning = try await FirebaseService.runAccountDeletionPipeline(
            appleAuthCode: "c123.code",
            cleanup: { _ in
                steps.append("cleanup")
                return (authDeleteSafe: true, authDeletedOnServer: false)
            },
            revokeAppleToken: { _ in
                steps.append("revokeApple")
                return "warn"
            },
            clearLocalSession: { notice in
                XCTAssertEqual(notice, "warn")
                steps.append("clearLocal")
            },
            deleteOrSignOutAuth: { _ in
                steps.append("deleteAuth")
            },
            signOutSharedAccount: {
                steps.append("signOutShared")
            }
        )
        XCTAssertEqual(warning, "warn")
        XCTAssertEqual(
            steps,
            ["cleanup", "revokeApple", "deleteAuth", "clearLocal"],
            "Must follow FoodTracker order: cleanup -> revokeApple -> deleteAuth -> clearLocal"
        )

        // If deleteOrSignOutAuth throws, clearLocalSession must NOT run so PlayerProfileView stays mounted to show the error.
        struct AuthDeleteError: Error {}
        var failSteps: [String] = []
        do {
            _ = try await FirebaseService.runAccountDeletionPipeline(
                appleAuthCode: "c123.code",
                cleanup: { _ in
                    failSteps.append("cleanup")
                    return (authDeleteSafe: true, authDeletedOnServer: false)
                },
                revokeAppleToken: { _ in
                    failSteps.append("revokeApple")
                    return nil
                },
                clearLocalSession: { _ in
                    failSteps.append("clearLocal")
                },
                deleteOrSignOutAuth: { _ in
                    failSteps.append("deleteAuth")
                    throw AuthDeleteError()
                },
                signOutSharedAccount: {
                    failSteps.append("signOutShared")
                }
            )
            XCTFail("Expected AuthDeleteError to propagate")
        } catch is AuthDeleteError {
            XCTAssertEqual(
                failSteps,
                ["cleanup", "revokeApple", "deleteAuth"],
                "Must NOT wipe local session if Auth deletion fails"
            )
        }
    }

    // MARK: - Wave 2C Tests

    func testClampedRepLogCountBounds() {
        XCTAssertEqual(FirebaseService.clampedRepLogCount(-10), 0)
        XCTAssertEqual(FirebaseService.clampedRepLogCount(0), 0)
        XCTAssertEqual(FirebaseService.clampedRepLogCount(1), 1)
        XCTAssertEqual(FirebaseService.clampedRepLogCount(42), 42)
        XCTAssertEqual(FirebaseService.clampedRepLogCount(200), 200)
        XCTAssertEqual(FirebaseService.clampedRepLogCount(999), 200)
    }

    func testHealthKitUTCDayStartAndLookbackWindow() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = utc.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10, minute: 30, second: 0))!
        let expectedMidnightUTC = utc.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 0, minute: 0, second: 0))!

        XCTAssertEqual(HealthKitService.computeUTCDayStart(for: now), expectedMidnightUTC)

        // First sync of the day (lastSync == nil) must start at UTC midnight, matching dailyTotalSteps.
        let firstSyncStart = HealthKitService.computeSyncWindowStart(lastSync: nil, now: now)
        XCTAssertEqual(firstSyncStart, expectedMidnightUTC)

        // Subsequent sync applies a 15-minute lookback buffer for late-synced Apple Watch workouts.
        let tenMinAgo = now.addingTimeInterval(-600)
        let bufferedStart = HealthKitService.computeSyncWindowStart(lastSync: tenMinAgo, now: now)
        XCTAssertEqual(bufferedStart, tenMinAgo.addingTimeInterval(-HealthKitService.lookbackBufferSeconds))

        // Lookback is still clamped to max 24 hours.
        let threeDaysAgo = now.addingTimeInterval(-3 * 86_400)
        let clampedStart = HealthKitService.computeSyncWindowStart(lastSync: threeDaysAgo, now: now)
        XCTAssertEqual(clampedStart, now.addingTimeInterval(-86_400))
    }

    func testHealthKitCumulativeDayDeltaCapturesLateWatchSamplesWithoutDoubleRewarding() {
        let day1 = "2026-12-08"
        let day2 = "2026-12-09"

        // First sync of day1: 4,000 steps and 180 kcal already recorded today.
        let first = HealthKitService.computeCumulativeDayDelta(
            freshDaySteps: 4_000,
            freshDayCalories: 180,
            previouslyRewardedDayKey: nil,
            previouslyRewardedSteps: 0,
            previouslyRewardedCalories: 0,
            currentUTCDayKey: day1
        )
        XCTAssertEqual(first.deltaSteps, 4_000)
        XCTAssertEqual(first.deltaCalories, 180)

        // Repeated sync immediately after with no new data: MUST NOT double-reward.
        let repeatSync = HealthKitService.computeCumulativeDayDelta(
            freshDaySteps: 4_000,
            freshDayCalories: 180,
            previouslyRewardedDayKey: day1,
            previouslyRewardedSteps: 4_000,
            previouslyRewardedCalories: 180,
            currentUTCDayKey: day1
        )
        XCTAssertEqual(repeatSync.deltaSteps, 0)
        XCTAssertEqual(repeatSync.deltaCalories, 0)

        // Apple Watch sample from 10m earlier arrives late: fresh utcDayStart...now sum grows to 4,650 steps / 225 kcal.
        let lateWatchSync = HealthKitService.computeCumulativeDayDelta(
            freshDaySteps: 4_650,
            freshDayCalories: 225,
            previouslyRewardedDayKey: day1,
            previouslyRewardedSteps: 4_000,
            previouslyRewardedCalories: 180,
            currentUTCDayKey: day1
        )
        XCTAssertEqual(lateWatchSync.deltaSteps, 650, "Late-synced Apple Watch steps must be captured via cumulative UTC-day delta")
        XCTAssertEqual(lateWatchSync.deltaCalories, 45, "Late-synced Apple Watch calories must be captured via cumulative UTC-day delta")

        // New UTC day rollover resets baseline cleanly.
        let nextDay = HealthKitService.computeCumulativeDayDelta(
            freshDaySteps: 500,
            freshDayCalories: 30,
            previouslyRewardedDayKey: day1,
            previouslyRewardedSteps: 4_650,
            previouslyRewardedCalories: 225,
            currentUTCDayKey: day2
        )
        XCTAssertEqual(nextDay.deltaSteps, 500)
        XCTAssertEqual(nextDay.deltaCalories, 30)
    }

    func testHealthKitRewardedDayTotalsRoundTripInUserDefaults() {
        let suiteName = "fitrpg.test.hk.rewarded.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        HealthKitService.commitRewardedDayTotals(
            steps: 3_200,
            calories: 140,
            dayKey: "2026-12-08",
            uid: "user_a",
            defaults: defaults
        )
        let loaded = HealthKitService.loadRewardedDayTotals(for: "user_a", defaults: defaults)
        XCTAssertEqual(loaded.dayKey, "2026-12-08")
        XCTAssertEqual(loaded.steps, 3_200)
        XCTAssertEqual(loaded.calories, 140)

        // Lower total on same day must not regress stored high-water mark.
        HealthKitService.commitRewardedDayTotals(
            steps: 2_000,
            calories: 100,
            dayKey: "2026-12-08",
            uid: "user_a",
            defaults: defaults
        )
        let afterLower = HealthKitService.loadRewardedDayTotals(for: "user_a", defaults: defaults)
        XCTAssertEqual(afterLower.steps, 3_200)
        XCTAssertEqual(afterLower.calories, 140)

        // New UTC day replaces previous day's totals.
        HealthKitService.commitRewardedDayTotals(
            steps: 400,
            calories: 20,
            dayKey: "2026-12-09",
            uid: "user_a",
            defaults: defaults
        )
        let afterRollover = HealthKitService.loadRewardedDayTotals(for: "user_a", defaults: defaults)
        XCTAssertEqual(afterRollover.dayKey, "2026-12-09")
        XCTAssertEqual(afterRollover.steps, 400)
        XCTAssertEqual(afterRollover.calories, 20)

        // Different UID is isolated.
        let otherUser = HealthKitService.loadRewardedDayTotals(for: "user_b", defaults: defaults)
        XCTAssertNil(otherUser.dayKey)
        XCTAssertEqual(otherUser.steps, 0)
        XCTAssertEqual(otherUser.calories, 0)
    }

    func testUTCDayKeyFormattingAndBoundaryStability() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let jan5 = utc.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 0, minute: 0, second: 1))!
        let jan5Late = utc.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 23, minute: 59, second: 59))!
        let jan6 = utc.date(from: DateComponents(year: 2026, month: 1, day: 6, hour: 0, minute: 0, second: 0))!
        let dec31 = utc.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12, minute: 0, second: 0))!

        XCTAssertEqual(DailyQuestProgressStore.utcDayKey(for: jan5), "2026-01-05")
        XCTAssertEqual(DailyQuestProgressStore.utcDayKey(for: jan5Late), "2026-01-05")
        XCTAssertEqual(DailyQuestProgressStore.utcDayKey(for: jan6), "2026-01-06")
        XCTAssertEqual(DailyQuestProgressStore.utcDayKey(for: dec31), "2026-12-31")
    }

    // MARK: - Wave 3A & 3B Core Mechanics Regression Tests

    func testBossTemplatesComplyWithEconomyCaps() {
        XCTAssertFalse(Boss.templates.isEmpty)
        for boss in Boss.templates {
            XCTAssertLessThanOrEqual(boss.xpReward, FitRPGEconomyCaps.pveXP, "\(boss.id) xpReward exceeds pveXP cap")
            XCTAssertLessThanOrEqual(boss.goldReward, FitRPGEconomyCaps.pveGold, "\(boss.id) goldReward exceeds pveGold cap")
            XCTAssertLessThanOrEqual(boss.lootDropChance, 0.35, "\(boss.id) lootDropChance exceeds server 0.35 cap")
        }
    }

    func testCharacterBuyItemDuplicateGuardAndCombatPowerFilteringAndClamp() {
        let weapon = try! XCTUnwrap(EquipmentItem.findWeapon(by: "wpn_com_1"))
        var hero = Character(
            id: "u_buy",
            username: "Shopper",
            selectedClass: .archer,
            gold: 500,
            ownedEquipmentIds: []
        )
        hero.buyItem(weapon)
        XCTAssertEqual(hero.gold, 500 - weapon.cost)
        XCTAssertEqual(hero.ownedEquipmentIds.filter { $0 == weapon.id }.count, 1)

        // Second purchase of already-owned item must NOT deduct gold or duplicate ID
        hero.buyItem(weapon)
        XCTAssertEqual(hero.gold, 500 - weapon.cost)
        XCTAssertEqual(hero.ownedEquipmentIds.filter { $0 == weapon.id }.count, 1)

        // Class-restricted gear for another class must NOT add combat power
        let baseCP = hero.combatPower
        let swordsmanWeapon = try! XCTUnwrap(EquipmentItem.findWeapon(by: "wpn_leg_3"))
        XCTAssertEqual(swordsmanWeapon.classRestriction, .swordsman)
        hero.equippedWeaponId = swordsmanWeapon.id
        XCTAssertEqual(hero.combatPower, baseCP, "Swordsman-only weapon must contribute 0 CP when equipped on Archer")

        let archerWeapon = try! XCTUnwrap(EquipmentItem.findWeapon(by: "wpn_leg_1"))
        XCTAssertEqual(archerWeapon.classRestriction, .archer)
        hero.equippedWeaponId = archerWeapon.id
        XCTAssertGreaterThan(hero.combatPower, baseCP, "Matching class weapon must add CP")

        // Clamp upper bound at 10_000 and lower bound at 50
        var maxed = Character(
            id: "u_max",
            username: "Titan",
            selectedClass: .swordsman,
            level: 200,
            basePower: 5000,
            baseStrength: 500
        )
        XCTAssertEqual(maxed.combatPower, 10_000)
        maxed.basePower = -10_000
        XCTAssertEqual(maxed.combatPower, 50)
    }

    func testCharacterNormalizeProgressionPreservesMaxClassLevel() {
        var hero = Character(
            id: "u_multi",
            username: "MultiClass",
            selectedClass: .archer,
            progressions: [
                CharacterClass.swordsman.rawValue: ClassProgression(level: 7, xp: 0, totalReps: 200, storyStage: 4),
                CharacterClass.archer.rawValue: ClassProgression(level: 1, xp: 200, totalReps: 10, storyStage: 1),
                CharacterClass.mage.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1),
                CharacterClass.healer.rawValue: ClassProgression(level: 1, xp: 0, totalReps: 0, storyStage: 1)
            ]
        )
        let leveled = hero.normalizeProgression()
        XCTAssertTrue(leveled)
        XCTAssertEqual(hero.level, 2)
        XCTAssertEqual(hero.currentLevel, 7, "currentLevel must reflect max across all 4 class progressions")
    }

    func testBattleDeriveClientWinnerIdWhenMyUidIsOnOpponentTeam() {
        let host = BattlePlayer(id: "u_host", name: "Host", characterClass: .swordsman, health: 100, maxHealth: 100, reps: 10)
        let guest = BattlePlayer(id: "u_guest", name: "Guest", characterClass: .archer, health: 100, maxHealth: 100, reps: 18)

        // Guest (on opponentTeam) wins by reps
        var guestWin = Battle(
            id: "b_opp_win",
            type: .duel1v1,
            status: .completed,
            localTeam: [host],
            opponentTeam: [guest]
        )
        guestWin.deriveClientWinnerId(preferringMyUid: "u_guest")
        XCTAssertEqual(guestWin.winnerId, "u_guest", "Caller on opponentTeam with more reps must be derived as winner")

        // Host (on localTeam) wins by reps when called from guest perspective
        let hostAhead = BattlePlayer(id: "u_host", name: "Host", characterClass: .swordsman, health: 100, maxHealth: 100, reps: 25)
        var hostWin = Battle(
            id: "b_local_win",
            type: .duel1v1,
            status: .completed,
            localTeam: [hostAhead],
            opponentTeam: [guest]
        )
        hostWin.deriveClientWinnerId(preferringMyUid: "u_guest")
        XCTAssertEqual(hostWin.winnerId, "u_host", "When caller is on opponentTeam and localTeam has more reps, localTeam must win")

        // Equal reps and HP -> draw
        let guestTied = BattlePlayer(id: "u_guest", name: "Guest", characterClass: .archer, health: 100, maxHealth: 100, reps: 10)
        var tied = Battle(
            id: "b_draw",
            type: .duel1v1,
            status: .completed,
            localTeam: [host],
            opponentTeam: [guestTied]
        )
        tied.deriveClientWinnerId(preferringMyUid: "u_guest")
        XCTAssertEqual(tied.winnerId, "draw")
    }
}
