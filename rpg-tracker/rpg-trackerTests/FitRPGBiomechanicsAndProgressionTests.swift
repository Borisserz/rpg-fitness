import XCTest
@testable import rpg_tracker

@MainActor
final class FitRPGBiomechanicsAndProgressionTests: XCTestCase {

    // MARK: - BiomechanicsMath

    func testAngleBetweenRightAndStraightAngles() {
        let right = BiomechanicsMath.angleBetween(
            p1: CGPoint(x: 0, y: 1),
            p2: CGPoint(x: 0, y: 0),
            p3: CGPoint(x: 1, y: 0)
        )
        XCTAssertEqual(right, 90.0, accuracy: 0.01)

        let straight = BiomechanicsMath.angleBetween(
            p1: CGPoint(x: -1, y: 0),
            p2: CGPoint(x: 0, y: 0),
            p3: CGPoint(x: 1, y: 0)
        )
        XCTAssertEqual(straight, 180.0, accuracy: 0.01)
    }

    func testAmplitudePercentageClamping() {
        XCTAssertEqual(BiomechanicsMath.amplitudePercentage(current: 165, relaxed: 165, contracted: 90), 0.0, accuracy: 0.01)
        XCTAssertEqual(BiomechanicsMath.amplitudePercentage(current: 90, relaxed: 165, contracted: 90), 100.0, accuracy: 0.01)
        XCTAssertEqual(BiomechanicsMath.amplitudePercentage(current: 127.5, relaxed: 165, contracted: 90), 50.0, accuracy: 0.01)
        XCTAssertEqual(BiomechanicsMath.amplitudePercentage(current: 200, relaxed: 165, contracted: 90), 0.0, accuracy: 0.01)
    }

    // MARK: - RepetitionTracker (All 4 RPG Classes)

    private func squatJoints(kneeAngleDeg: Double) -> [AgnosticJointName: CGPoint] {
        let rad = kneeAngleDeg * .pi / 180.0
        return [
            .ankle: CGPoint(x: 0.5, y: 0.9),
            .knee: CGPoint(x: 0.5, y: 0.7),
            .hip: CGPoint(x: 0.5 + 0.2 * sin(rad), y: 0.7 + 0.2 * cos(rad)),
            .shoulder: CGPoint(x: 0.5, y: 0.35),
        ]
    }

    private func armJoints(elbowAngleDeg: Double) -> [AgnosticJointName: CGPoint] {
        let rad = elbowAngleDeg * .pi / 180.0
        return [
            .shoulder: CGPoint(x: 0.5, y: 0.3),
            .elbow: CGPoint(x: 0.5, y: 0.5),
            .wrist: CGPoint(x: 0.5 + 0.2 * sin(rad), y: 0.5 - 0.2 * cos(rad)),
        ]
    }

    private func pullupJoints(wristOffsetFactor: Double) -> [AgnosticJointName: CGPoint] {
        // Torso height = 0.25; projectionY(wrist, shoulder) = 0.25 * wristOffsetFactor
        return [
            .shoulder: CGPoint(x: 0.5, y: 0.4),
            .hip: CGPoint(x: 0.5, y: 0.65),
            .wrist: CGPoint(x: 0.5, y: 0.4 - (0.25 * wristOffsetFactor)),
        ]
    }

    func testSquatRepetitionCycleCountsReps() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        let sequence: [Double] = [170, 170, 140, 115, 85, 85, 115, 145, 170, 170]
        for angle in sequence {
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle))
        }
        XCTAssertEqual(tracker.state.repsCount, 1)

        for angle in sequence {
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle))
        }
        XCTAssertEqual(tracker.state.repsCount, 2)
    }

    func testPushupAndDipRepetitionCyclesCountReps() {
        for cls in [CharacterClass.mage, CharacterClass.healer] {
            var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: cls))
            let sequence: [Double] = [170, 170, 130, 85, 85, 130, 170, 170]
            for angle in sequence {
                _ = tracker.process(joints: armJoints(elbowAngleDeg: angle))
            }
            XCTAssertEqual(tracker.state.repsCount, 1, "Expected 1 rep for \(cls.rawValue)")
        }
    }

    func testPullupRepetitionCycleCountsReps() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .swordsman))
        let sequence: [Double] = [1.2, 1.2, 0.7, 0.2, 0.2, 0.7, 1.2, 1.2]
        for factor in sequence {
            _ = tracker.process(joints: pullupJoints(wristOffsetFactor: factor))
        }
        XCTAssertEqual(tracker.state.repsCount, 1)
    }

    func testAITrackerEngineOcclusionMarksInvalidForm() {
        let engine = AITrackerEngine()
        engine.setExercise(.mage)
        for _ in 0..<12 {
            engine.processFrame(joints: [.nose: CGPoint(x: 0.5, y: 0.2)])
        }
        XCTAssertTrue(engine.isPersonDetected)
        XCTAssertFalse(engine.isCorrectForm)
    }

    // MARK: - Character Progression & Combat Power

    func testCharacterLevelUpAndEnergyRefill() {
        var hero = Character(id: "u1", username: "Hero", selectedClass: .archer, energy: 30, maxEnergy: 100, basePower: 100, statPoints: 0)
        // Level 1 -> 2 costs 150 XP; Level 2 -> 3 costs 300 XP (total 450 XP)
        let leveled = hero.addXP(460)
        XCTAssertTrue(leveled)
        XCTAssertEqual(hero.level, 3)
        XCTAssertEqual(hero.xp, 10)
        XCTAssertEqual(hero.statPoints, 6)
        XCTAssertEqual(hero.maxEnergy, 110)
        XCTAssertEqual(hero.energy, 110)
        XCTAssertEqual(hero.basePower, 130)
    }

    func testCharacterCombatPowerIncludesGearAndStats() {
        var hero = Character(id: "u1", username: "Hero", selectedClass: .swordsman)
        let baseCP = hero.combatPower
        hero.ownedEquipmentIds.append("w_swor_1")
        hero.equipWeapon(itemId: "w_swor_1")
        XCTAssertGreaterThan(hero.combatPower, baseCP)

        let afterWeaponCP = hero.combatPower
        hero.statPoints = 1
        hero.allocateStatPoint(stat: "STR")
        XCTAssertGreaterThan(hero.combatPower, afterWeaponCP)
    }

    func testStoryStageAdvancesMonotonically() {
        var hero = Character(id: "u1", username: "Hero", selectedClass: .mage)
        XCTAssertEqual(hero.storyStage, 1)
        hero.advanceStoryStage(completedStage: 3)
        XCTAssertEqual(hero.storyStage, 4)
        hero.advanceStoryStage(completedStage: 2)
        XCTAssertEqual(hero.storyStage, 4)
    }

    // MARK: - Daily Quests & Economy Caps

    func testDailyQuestsAreDeterministicForSameDay() {
        let day = Date(timeIntervalSince1970: 1_785_000_000)
        let q1 = DailyQuestEngine.dailyQuests(for: day).map(\.id)
        let q2 = DailyQuestEngine.dailyQuests(for: day).map(\.id)
        XCTAssertEqual(q1.count, 4)
        XCTAssertEqual(q1, q2)
    }

    func testEconomyCapsClampBounds() {
        let pve = FitRPGEconomyCaps.clampPvE(xp: 9999, gold: -20)
        XCTAssertEqual(pve.xp, FitRPGEconomyCaps.pveXP)
        XCTAssertEqual(pve.gold, 0)

        let act = FitRPGEconomyCaps.clampActivity(xp: 500, gold: 500)
        XCTAssertEqual(act.xp, FitRPGEconomyCaps.activityXP)
        XCTAssertEqual(act.gold, FitRPGEconomyCaps.activityGold)
    }
}
