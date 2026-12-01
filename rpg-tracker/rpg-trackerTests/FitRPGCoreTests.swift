import XCTest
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
}
