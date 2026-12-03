import XCTest
import Vision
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

        // P0: 9:16 portrait normalized frame — a true 90-degree horizontal-torso push-up elbow
        // has dx stretched by 1 / aspectRatio in normalized space; aspect correction must recover 90 deg.
        let portraitAspect = 720.0 / 1280.0
        let shoulder = CGPoint(x: 0.5 - 0.15 / portraitAspect, y: 0.5)
        let elbow = CGPoint(x: 0.5, y: 0.5)
        let wrist = CGPoint(x: 0.5, y: 0.65)
        let corrected = BiomechanicsMath.angleBetween(
            p1: shoulder,
            p2: elbow,
            p3: wrist,
            aspectRatio: portraitAspect
        )
        XCTAssertEqual(corrected, 90.0, accuracy: 0.5)
    }

    func testPortraitPushupCountsRepWithAspectRatioCorrection() {
        let aspect = 720.0 / 1280.0
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .mage))
        // Upper arm horizontal (left of elbow), forearm swings from straight (170°) down to 90° (vertical) and back.
        func portraitPushupJoints(deg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = deg * .pi / 180.0
            let len = 0.15
            // Upper arm along -X in physical space; forearm at angle `deg` from -X
            let dxPhys = -len * cos(rad)
            let dyPhys = len * sin(rad)
            return [
                .shoulder: CGPoint(x: 0.5 - len / aspect, y: 0.5),
                .elbow: CGPoint(x: 0.5, y: 0.5),
                .wrist: CGPoint(x: 0.5 + dxPhys / aspect, y: 0.5 + dyPhys),
            ]
        }
        let seq: [Double] = [170, 170, 130, 90, 90, 130, 170, 170]
        for deg in seq {
            _ = tracker.process(joints: portraitPushupJoints(deg: deg), aspectRatio: aspect)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "True 90-degree push-up in 9:16 portrait must register 1 rep")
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

    func testPullupArmsDownDoesNotCountFalsePositiveRep() {
        // Vision Y=0 is top, Y=1 is bottom. Arms hanging DOWN at sides have wrist.y > shoulder.y.
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .swordsman))
        let armsDownFactors: [Double] = [-1.2, -1.2, -0.5, -0.1, -0.1, -0.5, -1.2, -1.2]
        for factor in armsDownFactors {
            _ = tracker.process(joints: pullupJoints(wristOffsetFactor: factor))
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Arms down at sides waving up/down must NEVER count as a pull-up")
    }

    func testPullupWithoutHipTriggersOcclusionInsteadOfRawFallback() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .swordsman))
        // Only shoulder + wrist, NO hip -> torsoHeight is nil -> must treat as occluded
        for _ in 0..<10 {
            let state = tracker.process(joints: [
                .shoulder: CGPoint(x: 0.5, y: 0.4),
                .wrist: CGPoint(x: 0.5, y: 0.2),
            ])
            XCTAssertEqual(state.repsCount, 0)
        }
        XCTAssertEqual(tracker.state.phase, .unknown)
    }

    func testEnteringFrameContractedDoesNotCountPhantomRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        // Enter frame crouched (85 deg) then stand up (170 deg) without ever being relaxed first
        for angle in [85.0, 85.0, 120.0, 150.0, 170.0, 170.0] {
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle))
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Standing up from initial crouched frame must not count a phantom rep")
    }

    func testEmptyFramesTriggerOcclusionAndPreventStalePhantomRep() {
        let engine = AITrackerEngine()
        engine.setExercise(.archer)
        // Reach contracted squat
        for angle in [170.0, 170.0, 130.0, 85.0, 85.0] {
            let j = squatJoints(kneeAngleDeg: angle)
            engine.processFrame(joints: [
                .leftAnkle: j[.ankle]!,
                .leftKnee: j[.knee]!,
                .leftHip: j[.hip]!,
                .leftShoulder: j[.shoulder]!,
            ])
        }
        // Step out of frame for 12 empty frames
        for _ in 0..<12 {
            engine.processFrame(joints: [:])
        }
        // Re-enter standing upright -> must NOT count a rep
        for _ in 0..<4 {
            let j = squatJoints(kneeAngleDeg: 170.0)
            engine.processFrame(joints: [
                .leftAnkle: j[.ankle]!,
                .leftKnee: j[.knee]!,
                .leftHip: j[.hip]!,
                .leftShoulder: j[.shoulder]!,
            ])
        }
        XCTAssertEqual(engine.repsCount, 0, "Leaving frame mid-squat and returning standing must not count a phantom rep")
    }

    func testRapidJitterDebounceBlocksSubHumanRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        var t: TimeInterval = 100.0
        // Normal first rep (~1.2s)
        for angle in [170.0, 170.0, 130.0, 85.0, 85.0, 130.0, 170.0, 170.0] {
            t += 0.15
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle), timestamp: t)
        }
        XCTAssertEqual(tracker.state.repsCount, 1)

        // Sub-human 0.16s jitter cycle immediately after -> must be rejected by debounce
        for angle in [170.0, 130.0, 85.0, 85.0, 130.0, 170.0, 170.0] {
            t += 0.02
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle), timestamp: t)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Sub-human 0.16s jitter cycle must be ignored")
    }

    func testSideSelectorUsesConfidenceOverBinaryPresenceForRightSide() {
        var selector = SideSelector()
        let pts: [VNHumanBodyPoseObservation.JointName: CGPoint] = [
            .leftShoulder: CGPoint(x: 0.4, y: 0.3),
            .leftElbow: CGPoint(x: 0.4, y: 0.45),
            .leftWrist: CGPoint(x: 0.4, y: 0.6),
            .rightShoulder: CGPoint(x: 0.6, y: 0.3),
            .rightElbow: CGPoint(x: 0.6, y: 0.45),
            .rightWrist: CGPoint(x: 0.6, y: 0.6),
        ]
        let confs: [VNHumanBodyPoseObservation.JointName: Float] = [
            .leftShoulder: 0.25, .leftElbow: 0.25, .leftWrist: 0.25,
            .rightShoulder: 0.95, .rightElbow: 0.95, .rightWrist: 0.95,
        ]
        let pushupMetric = RPGExerciseRegistry.profile(for: .mage).metric
        for _ in 0..<6 {
            selector.updateSidePreference(points: pts, confidences: confs, for: pushupMetric)
        }
        XCTAssertFalse(selector.preferLeft, "Right side with 0.95 confidence must beat occluded left side with 0.25 confidence")
    }

    func testStandingAirCurlRejectedForPushupWhenHipVisible() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .mage))
        func standingCurl(deg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = deg * .pi / 180.0
            return [
                .shoulder: CGPoint(x: 0.5, y: 0.25),
                .hip: CGPoint(x: 0.5, y: 0.58), // Vertical standing torso
                .elbow: CGPoint(x: 0.5, y: 0.42),
                .wrist: CGPoint(x: 0.5 + 0.18 * sin(rad), y: 0.42 - 0.18 * cos(rad)),
            ]
        }
        for deg in [170.0, 170.0, 130.0, 85.0, 85.0, 130.0, 170.0, 170.0] {
            _ = tracker.process(joints: standingCurl(deg: deg))
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Standing air bicep curls must NOT count as push-ups when torso is upright")
    }

    func testSquatBriefAnkleDropDoesNotWipeInProgressRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        // Stand relaxed -> descend to bottom -> lose ankle for 2 frames at bottom -> ascend back to standing
        for angle in [170.0, 170.0, 130.0, 88.0, 88.0] {
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle))
        }
        for _ in 0..<2 {
            var noAnkle = squatJoints(kneeAngleDeg: 88.0)
            noAnkle.removeValue(forKey: .ankle)
            _ = tracker.process(joints: noAnkle)
        }
        for angle in [115.0, 145.0, 170.0, 170.0] {
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle))
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "A 2-frame ankle flicker mid-squat must preserve phase and count the rep")
    }

    func testHeadOnForeshortenedPushupCountsRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .mage))
        func headOnPushup(deg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = deg * .pi / 180.0
            return [
                .shoulder: CGPoint(x: 0.5, y: 0.45),
                .hip: CGPoint(x: 0.5, y: 0.36), // Facing camera: hips project above/near shoulders
                .elbow: CGPoint(x: 0.5, y: 0.55),
                .wrist: CGPoint(x: 0.5 + 0.16 * sin(rad), y: 0.55 - 0.16 * cos(rad)),
            ]
        }
        for deg in [170.0, 170.0, 130.0, 88.0, 88.0, 130.0, 170.0, 170.0] {
            _ = tracker.process(joints: headOnPushup(deg: deg))
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Head-on foreshortened push-ups must count reps")
    }

    func testDeepChestDipCountsRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .healer))
        func deepDip(deg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = deg * .pi / 180.0
            return [
                .shoulder: CGPoint(x: 0.5, y: 0.42),
                .hip: CGPoint(x: 0.5, y: 0.72), // Upright torso (0.30)
                .elbow: CGPoint(x: 0.5, y: 0.52),
                // Deep bottom: wrist slightly above shoulder within 0.08 * torso tolerance
                .wrist: CGPoint(x: 0.5 + 0.12 * sin(rad), y: 0.52 - 0.12 * cos(rad)),
            ]
        }
        for deg in [170.0, 170.0, 130.0, 88.0, 88.0, 130.0, 170.0, 170.0] {
            _ = tracker.process(joints: deepDip(deg: deg))
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Deep chest dips within tolerance must count reps")
    }

    func testCombatPowerParityWithServerFormula() {
        // Must match functions/src/economyHelpers.test.ts 1:1
        var swordsman = Character(id: "u1", username: "Knight", selectedClass: .swordsman)
        swordsman.basePower = 235
        swordsman.baseStrength = 25
        swordsman.baseDexterity = 10
        swordsman.baseIntelligence = 10
        swordsman.baseVitality = 15
        swordsman.equippedWeaponId = "w_swor_1"
        swordsman.equippedArmorId = "a_swor_1"
        swordsman.progressions[CharacterClass.swordsman.rawValue] = ClassProgression(level: 10, xp: 0, totalReps: 0, storyStage: 1)
        XCTAssertEqual(swordsman.combatPower, 944)

        var healer = Character(id: "u2", username: "Cleric", selectedClass: .healer)
        healer.basePower = 235
        healer.baseStrength = 10
        healer.baseDexterity = 10
        healer.baseIntelligence = 15
        healer.baseVitality = 25
        healer.equippedWeaponId = "w_heal_1"
        healer.equippedArmorId = "a_heal_1"
        healer.progressions[CharacterClass.healer.rawValue] = ClassProgression(level: 10, xp: 0, totalReps: 0, storyStage: 1)
        XCTAssertEqual(healer.combatPower, 824)

        let archer = Character(id: "u3", username: "Ranger", selectedClass: .archer)
        XCTAssertEqual(archer.combatPower, 260)
    }

    func testSingleFrameVisionSpikeRejectedByMedianFilter() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        for angle in [170.0, 170.0, 170.0, 80.0, 170.0, 170.0] {
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: angle))
        }
        XCTAssertEqual(tracker.state.repsCount, 0)
        XCTAssertEqual(tracker.state.phase, .relaxed, "Single-frame Vision glitch must be rejected by 3-frame median prefilter")
    }

    func testWideGripPullupAt075RelaxedCountsRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .swordsman))
        for factor in [0.75, 0.75, 0.75, 0.5, 0.25, 0.25, 0.25, 0.5, 0.75, 0.75, 0.75, 0.75] {
            _ = tracker.process(joints: pullupJoints(wristOffsetFactor: factor))
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Wide-grip pull-up starting at 0.75 torso projection must count 1 rep")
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

        // Exact parity with TypeScript backend dailyQuestIdsForUtcDay("2026-12-02")
        var comps = DateComponents()
        comps.year = 2026; comps.month = 12; comps.day = 2; comps.hour = 12
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let parityDate = cal.date(from: comps)!
        XCTAssertEqual(
            DailyQuestEngine.dailyQuests(for: parityDate).map(\.id),
            ["q_shop_1", "q_push_25", "q_pull_12", "q_dungeon_3"]
        )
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
