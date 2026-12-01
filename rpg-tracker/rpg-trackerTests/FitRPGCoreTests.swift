import XCTest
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

    func testClientWritableUserKeysExcludeServerProtectedFields() {
        let keys = FirebaseService.clientWritableUserKeys
        XCTAssertTrue(keys.contains("id"))
        XCTAssertTrue(keys.contains("username"))
        XCTAssertTrue(keys.contains("usernameLower"))
        XCTAssertTrue(keys.contains("selectedClass"))
        XCTAssertTrue(keys.contains("avatarName"))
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
}
