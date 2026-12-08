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
        // Real pull-up: wrists stay anchored on the bar (y = 0.15) while shoulder & hip rise/lower.
        let torso = 0.25
        let wristY = 0.15
        let shoulderY = wristY + torso * wristOffsetFactor
        return [
            .wrist: CGPoint(x: 0.5, y: wristY),
            .shoulder: CGPoint(x: 0.5, y: shoulderY),
            .hip: CGPoint(x: 0.5, y: shoulderY + torso),
        ]
    }

    private func standingHandWaveJoints(wristOffsetFactor: Double) -> [AgnosticJointName: CGPoint] {
        // Exploit attempt: torso stays static while hands wave up overhead and down to chest.
        let torso = 0.25
        let shoulderY = 0.45
        return [
            .shoulder: CGPoint(x: 0.5, y: shoulderY),
            .hip: CGPoint(x: 0.5, y: shoulderY + torso),
            .wrist: CGPoint(x: 0.5, y: shoulderY - torso * wristOffsetFactor),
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
            _ = tracker.process(joints: standingHandWaveJoints(wristOffsetFactor: factor))
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Arms down at sides waving up/down must NEVER count as a pull-up")
    }

    func testPullupStandingHandWaveRejected() {
        // Raising hands overhead then lowering them to chest while standing still must NOT count as a pull-up.
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .swordsman))
        let waveFactors: [Double] = [1.1, 1.1, 0.7, 0.2, 0.2, 0.7, 1.1, 1.1]
        for factor in waveFactors {
            _ = tracker.process(joints: standingHandWaveJoints(wristOffsetFactor: factor))
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Standing hand-wave with fixed shoulders must NOT count as a pull-up")
    }

    func testSquatSecondaryToPrimaryAnkleFlickerPreservesRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        func hipOnlySquatJoints(hipAngleDeg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = hipAngleDeg * .pi / 180.0
            let hip = CGPoint(x: 0.5, y: 0.55)
            return [
                .shoulder: CGPoint(x: 0.5, y: 0.30),
                .hip: hip,
                .knee: CGPoint(x: hip.x + 0.22 * sin(rad), y: hip.y - 0.22 * cos(rad)),
            ]
        }
        // Enter secondary fallback (5+ frames without ankle) and reach contracted squat
        for angle in [170.0, 170.0, 170.0, 170.0, 170.0, 170.0, 170.0, 130.0, 88.0, 88.0] {
            _ = tracker.process(joints: hipOnlySquatJoints(hipAngleDeg: angle))
        }
        // 1-frame ankle flicker while at bottom must NOT wipe in-progress rep back to primary
        _ = tracker.process(joints: squatJoints(kneeAngleDeg: 88.0))
        for angle in [120.0, 150.0, 170.0, 170.0] {
            _ = tracker.process(joints: hipOnlySquatJoints(hipAngleDeg: angle))
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Single-frame ankle flicker mid-squat must preserve secondary hip-fallback rep")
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

    func testCharacterRemainingFreeTrainingRepsToday() {
        let today = DailyQuestProgressStore.utcDayKey()
        var hero = Character(id: "u_cap", username: "Tester", selectedClass: .archer)
        XCTAssertEqual(hero.remainingFreeTrainingRepsToday(utcDayKey: today), 50)

        hero.fitrpgRewardBudget = FitRPGRewardBudget(day: today, workoutReps: 35, workoutXp: 150, workoutGold: 55)
        XCTAssertEqual(hero.remainingFreeTrainingRepsToday(utcDayKey: today), 15)

        hero.fitrpgRewardBudget = FitRPGRewardBudget(day: today, workoutReps: 32, workoutXp: 200, workoutGold: 80)
        XCTAssertEqual(hero.remainingFreeTrainingRepsToday(utcDayKey: today), 0, "Exhausted XP & Gold cap yields 0 remaining reward reps")

        hero.fitrpgRewardBudget = FitRPGRewardBudget(day: "1999-01-01", workoutReps: 50, workoutXp: 200, workoutGold: 80)
        XCTAssertEqual(hero.remainingFreeTrainingRepsToday(utcDayKey: today), 50, "Prior UTC day budget resets to 50")
    }

    func testVersionManagerForceRequiredRespectsLatestVersion() {
        XCTAssertEqual(
            VersionManager.evaluateRequirement(current: "2.0", minimum: "1.0", latest: "2.0", forceRequired: true),
            .noUpdate,
            "forceRequired must never lock out users already on the latest version"
        )
        XCTAssertEqual(
            VersionManager.evaluateRequirement(current: "1.9", minimum: "1.0", latest: "2.0", forceRequired: true),
            .hardUpdate,
            "forceRequired escalates outdated clients below latestVersion to hardUpdate"
        )
    }

    func testUGCTextCyrillicHomoglyphProfanityRejected() {
        XCTAssertNil(UGCText.heroName("рornKing"))
        XCTAssertNil(UGCText.heroName("fаggоt"))
        XCTAssertNil(UGCText.clanName("сuntSquad"))
        XCTAssertEqual(UGCText.heroName("Борис99"), "Борис99")
    }

    // MARK: - Anti-Cheat, SideSelector Mid-Rep Stability & ORFX Audio

    func testCroppedHipStandingAirCurlRejectedForPushupsAndDips() {
        // Standing air bicep curl with hip cropped out of frame: forearm curls upward above elbow toward shoulder.
        func croppedHipCurl(deg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = deg * .pi / 180.0
            return [
                .shoulder: CGPoint(x: 0.5, y: 0.25),
                .elbow: CGPoint(x: 0.5, y: 0.45),
                .wrist: CGPoint(x: 0.5 + 0.20 * sin(rad), y: 0.45 - 0.20 * cos(rad)),
            ]
        }
        let curlSeq: [Double] = [170, 170, 125, 55, 55, 125, 170, 170]
        for cls in [CharacterClass.mage, CharacterClass.healer] {
            var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: cls))
            for deg in curlSeq {
                _ = tracker.process(joints: croppedHipCurl(deg: deg))
            }
            XCTAssertEqual(
                tracker.state.repsCount,
                0,
                "Standing air bicep curl with cropped hip must be rejected for \(cls.rawValue)"
            )
        }
    }

    func testSquatStandingButtKickRejected() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        // Standing upright on one leg while kicking the other heel backward: hip.y stays flat at 0.50!
        func buttKickJoints(kneeAngleDeg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = kneeAngleDeg * .pi / 180.0
            let knee = CGPoint(x: 0.5, y: 0.70)
            // Hip stays directly above knee (0.5, 0.50); ankle swings backward around knee.
            return [
                .shoulder: CGPoint(x: 0.5, y: 0.25),
                .hip: CGPoint(x: 0.5, y: 0.50),
                .knee: knee,
                .ankle: CGPoint(x: knee.x + 0.20 * sin(rad), y: knee.y - 0.20 * cos(rad)),
            ]
        }
        let seq: [Double] = [170, 170, 140, 110, 85, 85, 115, 145, 170, 170]
        for deg in seq {
            _ = tracker.process(joints: buttKickJoints(kneeAngleDeg: deg))
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Standing butt-kick with flat hip must NOT count as a squat")
    }

    func testSquatAnkleCroppedWaistBowRejected() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        // Ankle cropped out (secondary hip-angle fallback): user bows at waist while hip stays high at y = 0.55.
        func waistBowJoints(hipAngleDeg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = hipAngleDeg * .pi / 180.0
            let hip = CGPoint(x: 0.5, y: 0.55)
            // Knee stays directly below hip; shoulder pivots forward/down around hip.
            return [
                .hip: hip,
                .knee: CGPoint(x: 0.5, y: 0.77),
                .shoulder: CGPoint(x: hip.x + 0.25 * sin(rad), y: hip.y + 0.25 * cos(rad)),
            ]
        }
        let seq: [Double] = [170, 170, 170, 170, 170, 170, 170, 130, 85, 85, 125, 155, 170, 170]
        for deg in seq {
            _ = tracker.process(joints: waistBowJoints(hipAngleDeg: deg))
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Ankle-cropped waist bow with non-descending hip must NOT count as a squat")
    }

    func testSideSelectorFreezeMidRepPreservesInProgressRep() {
        let engine = AITrackerEngine()
        engine.setExercise(.archer)

        func makeDualSideFrame(
            leftAngle: Double,
            rightAngle: Double,
            leftConf: Float,
            rightConf: Float
        ) -> (joints: [VNHumanBodyPoseObservation.JointName: CGPoint], confs: [VNHumanBodyPoseObservation.JointName: Float]) {
            let l = squatJoints(kneeAngleDeg: leftAngle)
            let r = squatJoints(kneeAngleDeg: rightAngle)
            let joints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [
                .leftShoulder: l[.shoulder]!, .leftHip: l[.hip]!, .leftKnee: l[.knee]!, .leftAnkle: l[.ankle]!,
                .rightShoulder: r[.shoulder]!, .rightHip: r[.hip]!, .rightKnee: r[.knee]!, .rightAnkle: r[.ankle]!,
            ]
            let confs: [VNHumanBodyPoseObservation.JointName: Float] = [
                .leftShoulder: leftConf, .leftHip: leftConf, .leftKnee: leftConf, .leftAnkle: leftConf,
                .rightShoulder: rightConf, .rightHip: rightConf, .rightKnee: rightConf, .rightAnkle: rightConf,
            ]
            return (joints, confs)
        }

        var t: TimeInterval = 10.0
        // Establish left side as active while standing relaxed (slight confidence edge on left)
        for _ in 0..<3 {
            t += 0.12
            let f = makeDualSideFrame(leftAngle: 170, rightAngle: 170, leftConf: 0.55, rightConf: 0.50)
            engine.processFrame(joints: f.joints, confidences: f.confs, timestamp: t)
        }
        // Begin descending on left side into .contracting
        for deg in [140.0, 125.0] {
            t += 0.12
            let f = makeDualSideFrame(leftAngle: deg, rightAngle: 170, leftConf: 0.55, rightConf: 0.50)
            engine.processFrame(joints: f.joints, confidences: f.confs, timestamp: t)
        }
        // Mid-rep: right side confidence spikes to 0.99 while right leg reads 170° (standing).
        // Without mid-rep freeze, SideSelector flips to right before left reaches bottom, aborting the rep.
        for deg in [115.0, 105.0, 95.0, 85.0, 85.0, 115.0, 145.0, 170.0, 170.0] {
            t += 0.12
            let f = makeDualSideFrame(leftAngle: deg, rightAngle: 170, leftConf: 0.25, rightConf: 0.99)
            engine.processFrame(joints: f.joints, confidences: f.confs, timestamp: t)
        }

        XCTAssertEqual(engine.repsCount, 1, "Mid-rep side confidence spike must not flip SideSelector and abort an in-progress rep")
    }

    func testORFXAssetStoreStopAllAudioDoesNotCrash() {
        let store = ORFXAssetStore.shared
        store.stopAllAudio()
        store.clearTransientCaches()
        store.stopAllAudio()
        XCTAssertTrue(store.cachedFrames(for: .swordsmanArcSlash).isEmpty)
    }

    // MARK: - Front-Facing Camera Geometry (All 4 Exercises)

    func testFrontFacingSquatFullBodyCountsRep() {
        // User stands facing straight at camera: knees move forward along Z-axis, so 2D hip-knee-ankle angle stays ~170-180°
        // while hips drop vertically toward knee height.
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        let aspect = 720.0 / 1280.0
        func frontSquat(depth: Double) -> [AgnosticJointName: CGPoint] {
            // depth: 0.0 = standing, 1.0 = parallel squat
            let hipY = 0.50 + 0.17 * depth
            let shoulderY = 0.25 + 0.17 * depth
            let kneeX = 0.45 - 0.015 * depth
            return [
                .shoulder: CGPoint(x: 0.45, y: shoulderY),
                .hip: CGPoint(x: 0.45, y: hipY),
                .knee: CGPoint(x: kneeX, y: 0.70),
                .ankle: CGPoint(x: 0.45, y: 0.90),
            ]
        }
        let depths: [Double] = [0.0, 0.0, 0.3, 0.7, 1.0, 1.0, 0.6, 0.2, 0.0, 0.0]
        var t: TimeInterval = 10.0
        for d in depths {
            t += 0.15
            _ = tracker.process(joints: frontSquat(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Front-facing full-body squat must count 1 rep even when 2D knee angle stays ~170°")
    }

    func testFrontFacingSquatAnkleCroppedCountsRep() {
        // Front-facing squat with ankles below bottom of frame (secondary fallback active).
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        let aspect = 720.0 / 1280.0
        func frontSquatNoAnkle(depth: Double) -> [AgnosticJointName: CGPoint] {
            let hipY = 0.52 + 0.17 * depth
            let shoulderY = 0.27 + 0.17 * depth
            return [
                .shoulder: CGPoint(x: 0.45, y: shoulderY),
                .hip: CGPoint(x: 0.45, y: hipY),
                .knee: CGPoint(x: 0.44, y: 0.72),
            ]
        }
        // 6 standing frames to enter secondary fallback, then full squat cycle
        let depths: [Double] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.4, 0.85, 1.0, 1.0, 0.5, 0.0, 0.0]
        var t: TimeInterval = 20.0
        for d in depths {
            t += 0.15
            _ = tracker.process(joints: frontSquatNoAnkle(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Front-facing ankle-cropped squat must count 1 rep")
    }

    func testFrontFacingDipCountsRep() {
        // Facing straight at camera on parallel bars: wrists stay anchored on bars while shoulders & hips drop straight down,
        // elbows go back along Z-axis so 2D elbow stays slightly below shoulder (~145° 2D angle).
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .healer))
        let aspect = 720.0 / 1280.0
        func frontDip(depth: Double) -> [AgnosticJointName: CGPoint] {
            let shY = 0.30 + 0.16 * depth
            let hipY = shY + 0.28
            let elbowY = 0.44 + 0.05 * depth
            return [
                .shoulder: CGPoint(x: 0.38, y: shY),
                .hip: CGPoint(x: 0.41, y: hipY),
                .elbow: CGPoint(x: 0.36, y: elbowY),
                .wrist: CGPoint(x: 0.37, y: 0.58),
            ]
        }
        let depths: [Double] = [0.0, 0.0, 0.35, 0.75, 1.0, 1.0, 0.6, 0.2, 0.0, 0.0]
        var t: TimeInterval = 30.0
        for d in depths {
            t += 0.15
            _ = tracker.process(joints: frontDip(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Front-facing parallel-bar dip must count 1 rep")
    }

    func testFrontFacingPushupTuckedElbowsCountsRep() {
        // Head-on push-up with elbows tucked straight back along Z-axis (2D elbow stays between shoulder and wrist).
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .mage))
        let aspect = 720.0 / 1280.0
        func frontPushup(depth: Double) -> [AgnosticJointName: CGPoint] {
            let shY = 0.36 + 0.16 * depth
            let elbowY = 0.50 + 0.06 * depth
            return [
                .shoulder: CGPoint(x: 0.40, y: shY),
                .hip: CGPoint(x: 0.42, y: 0.32 + 0.06 * depth), // Head-on plank: hip near/above shoulder
                .elbow: CGPoint(x: 0.38, y: elbowY),
                .wrist: CGPoint(x: 0.39, y: 0.66),
            ]
        }
        let depths: [Double] = [0.0, 0.0, 0.35, 0.75, 1.0, 1.0, 0.6, 0.2, 0.0, 0.0]
        var t: TimeInterval = 40.0
        for d in depths {
            t += 0.15
            _ = tracker.process(joints: frontPushup(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Front-facing push-up with tucked elbows must count 1 rep")
    }

    // MARK: - Wave 1B Vision & Camera Tracking TDD Tests

    func testElevatedPhoneFrontFacingSquatDoesNotLockInUnknownAndCountsRep() {
        // Elevated/tilted camera: standing thighRatio = 0.60 (0.15 / 0.25) with 2D knee angle ~175°,
        // dropping to thighRatio = 0.28 (0.07 / 0.25) at bottom with clear hip descent.
        // Previously locked permanently in `.unknown` because 65 + 0.60 * 125 = 140° < 150° relaxed threshold.
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        let aspect = 720.0 / 1280.0
        func elevatedSquat(depth: Double) -> [AgnosticJointName: CGPoint] {
            let hipY = 0.50 + 0.08 * depth
            let shoulderY = 0.25 + 0.08 * depth
            let kneeX = 0.45 - 0.01 * depth
            return [
                .shoulder: CGPoint(x: 0.45, y: shoulderY),
                .hip: CGPoint(x: 0.45, y: hipY),
                .knee: CGPoint(x: kneeX, y: 0.65),
                .ankle: CGPoint(x: 0.45, y: 0.85),
            ]
        }
        let depths: [Double] = [0.0, 0.0, 0.35, 0.75, 1.0, 1.0, 0.6, 0.2, 0.0, 0.0]
        var t: TimeInterval = 50.0
        for d in depths {
            t += 0.15
            _ = tracker.process(joints: elevatedSquat(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertNotEqual(tracker.state.phase, .unknown, "Elevated-phone front-facing squat must not stay locked in .unknown")
        XCTAssertEqual(tracker.state.repsCount, 1, "Elevated-phone front-facing squat (0.60 -> 0.28 thighRatio) must count 1 rep")
    }

    func testDeepHipCroppedDipWithinToleranceCountsRep() {
        // Hip cropped out of frame; at deep dip bottom shoulder dips slightly below wrist (by 0.02, within 0.04 tolerance)
        // while elbow stays behind/near wrist (not an upward bicep curl).
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .healer))
        func deepCroppedDip(depth: Double) -> [AgnosticJointName: CGPoint] {
            // depth 0: straight arm (170°), sh.y = 0.24, elbow.y = 0.42, wrist.y = 0.60
            // depth 1: deep bottom (~88°), sh.y = 0.58, elbow.y = 0.56, wrist.y = 0.56 (wrist.y == sh.y - 0.02)
            let sh = CGPoint(x: 0.50, y: 0.24 + 0.34 * depth)
            let elbow = CGPoint(x: 0.50 - 0.16 * depth, y: 0.42 + 0.14 * depth)
            let wrist = CGPoint(x: 0.50, y: 0.60 - 0.04 * depth)
            return [
                .shoulder: sh,
                .elbow: elbow,
                .wrist: wrist,
            ]
        }
        let depths: [Double] = [0.0, 0.0, 0.4, 0.8, 1.0, 1.0, 0.6, 0.2, 0.0, 0.0]
        var t: TimeInterval = 60.0
        for d in depths {
            t += 0.15
            _ = tracker.process(joints: deepCroppedDip(depth: d), timestamp: t)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Deep hip-cropped dip with shoulder slightly below wrist (within 0.04) must count 1 rep")
    }

    func testFrontFacingPushupWithMinorWristJitterCountsRep() {
        // Head-on tucked-elbow push-up (topSpan = 0.30) with minor floor wrist jitter of 0.085
        // (previously rejected by 0.25 * 0.30 = 0.075 cap; must pass under 0.32 * 0.30 = 0.096 cap).
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .mage))
        let aspect = 720.0 / 1280.0
        func jitteredPushup(depth: Double) -> [AgnosticJointName: CGPoint] {
            let shY = 0.36 + 0.18 * depth
            let wristY = 0.66 - 0.085 * depth // 0.085 wrist jitter at bottom
            let elbowY = (shY + wristY) * 0.5
            return [
                .shoulder: CGPoint(x: 0.40, y: shY),
                .hip: CGPoint(x: 0.42, y: 0.32 + 0.06 * depth),
                .elbow: CGPoint(x: 0.39, y: elbowY),
                .wrist: CGPoint(x: 0.40, y: wristY),
            ]
        }
        let depths: [Double] = [0.0, 0.0, 0.35, 0.75, 1.0, 1.0, 0.6, 0.2, 0.0, 0.0]
        var t: TimeInterval = 70.0
        for d in depths {
            t += 0.15
            _ = tracker.process(joints: jitteredPushup(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Front-facing push-up with minor 0.085 wrist jitter must still count 1 rep")
    }

    func testCameraThermalPolicyNeverDropsBelowSevenPointFiveFPS() {
        let states: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]
        for state in states {
            let cfg = CameraManager.captureConfiguration(for: state)
            let effectiveFps = cfg.sensorFps / Double(max(1, cfg.visionStride))
            XCTAssertGreaterThanOrEqual(
                effectiveFps,
                7.5,
                "Thermal state \(state.rawValue) must maintain >= 7.5 effective Vision FPS (got \(effectiveFps))"
            )
        }
    }

    // MARK: - Wave 3A & 3B Vision, Camera & HealthKit Tests

    func testSingleFramePullupWristGlitchDoesNotFailValidRep() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .swordsman))
        var t: TimeInterval = 100.0
        // Establish dead hang
        for factor in [1.1, 1.1, 1.1, 0.7] {
            t += 0.15
            _ = tracker.process(joints: pullupJoints(wristOffsetFactor: factor), timestamp: t)
        }
        // Single-frame Vision wrist glitch at top (wrist.y jumps +0.40 = 1.6x torso, well above 0.35 cap)
        t += 0.15
        var glitched = pullupJoints(wristOffsetFactor: 0.2)
        glitched[.wrist] = CGPoint(x: 0.5, y: 0.55)
        _ = tracker.process(joints: glitched, timestamp: t)

        // Continue normal pull-up to top and back to dead hang
        for factor in [0.2, 0.2, 0.2, 0.7, 1.1, 1.1, 1.1] {
            t += 0.15
            _ = tracker.process(joints: pullupJoints(wristOffsetFactor: factor), timestamp: t)
        }
        XCTAssertEqual(tracker.state.repsCount, 1, "Single-frame Vision wrist glitch must be filtered out and not fail a valid pull-up")
    }

    func testSingleFrameSquatStandingHipGlitchDoesNotCorruptAnchorBaseline() {
        var tracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .archer))
        var t: TimeInterval = 110.0
        // Stand relaxed (hip.y ~ 0.503)
        for _ in 0..<3 {
            t += 0.15
            _ = tracker.process(joints: squatJoints(kneeAngleDeg: 170.0), timestamp: t)
        }
        // Single-frame hip ceiling glitch (hip.y jumps way up to 0.15 while standing)
        t += 0.15
        var glitched = squatJoints(kneeAngleDeg: 170.0)
        glitched[.hip] = CGPoint(x: 0.5, y: 0.15)
        _ = tracker.process(joints: glitched, timestamp: t)

        // Now perform a standing butt-kick (flat hip at 0.50, knee bends to 85°) — must STILL be rejected
        // because standingHipY was NOT corrupted to 0.15 by the 1-frame glitch.
        func buttKickJoints(kneeAngleDeg: Double) -> [AgnosticJointName: CGPoint] {
            let rad = kneeAngleDeg * .pi / 180.0
            let knee = CGPoint(x: 0.5, y: 0.70)
            return [
                .shoulder: CGPoint(x: 0.5, y: 0.25),
                .hip: CGPoint(x: 0.5, y: 0.50),
                .knee: knee,
                .ankle: CGPoint(x: knee.x + 0.20 * sin(rad), y: knee.y - 0.20 * cos(rad)),
            ]
        }
        for deg in [170.0, 140.0, 110.0, 85.0, 85.0, 115.0, 145.0, 170.0, 170.0] {
            t += 0.15
            _ = tracker.process(joints: buttKickJoints(kneeAngleDeg: deg), timestamp: t)
        }
        XCTAssertEqual(tracker.state.repsCount, 0, "Single-frame standing hip glitch must not corrupt standingHipY and allow butt-kicks")
    }

    func testResetCurrentRepPreservesRepsCountAndClearsInProgressPhase() {
        let engine = AITrackerEngine()
        engine.setExercise(.archer)

        func feedSquat(deg: Double, t: TimeInterval) {
            let j = squatJoints(kneeAngleDeg: deg)
            engine.processFrame(
                joints: [
                    .leftAnkle: j[.ankle]!,
                    .leftKnee: j[.knee]!,
                    .leftHip: j[.hip]!,
                    .leftShoulder: j[.shoulder]!,
                ],
                timestamp: t
            )
        }

        var t: TimeInterval = 200.0
        // Complete 1 valid squat
        for deg in [170.0, 170.0, 140.0, 115.0, 85.0, 85.0, 115.0, 145.0, 170.0, 170.0] {
            t += 0.15
            feedSquat(deg: deg, t: t)
        }
        XCTAssertEqual(engine.repsCount, 1)

        // Descend halfway/bottom of rep 2 (enter .contracted)
        for deg in [140.0, 110.0, 85.0, 85.0] {
            t += 0.15
            feedSquat(deg: deg, t: t)
        }
        XCTAssertEqual(engine.currentPhase, .contracted)

        // Simulate camera switch mid-rep
        engine.resetCurrentRep()
        XCTAssertEqual(engine.repsCount, 1, "resetCurrentRep must preserve completed repsCount")
        XCTAssertEqual(engine.currentPhase, .unknown, "resetCurrentRep must reset phase to .unknown")
        XCTAssertEqual(engine.movementAmplitude, 0.0, accuracy: 0.001)

        // Standing back up immediately after camera switch must NOT complete a phantom rep 2
        for deg in [130.0, 160.0, 170.0, 170.0] {
            t += 0.15
            feedSquat(deg: deg, t: t)
        }
        XCTAssertEqual(engine.repsCount, 1, "Standing up after resetCurrentRep must not count a phantom rep")
    }

    func testFrontFacingPushupAndDipTransientWristShiftAtBottomDoesNotFalselyCompleteRep() {
        let aspect = 720.0 / 1280.0

        // Front-facing push-up: reach bottom (.contracted), inject 2 consecutive transient wrist-shift frames
        // exceeding threshold while chest stays at bottom — must NOT snap to rawAngle and complete rep early.
        var pushupTracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .mage))
        func frontPushup(depth: Double, wristOffsetY: Double = 0.0) -> [AgnosticJointName: CGPoint] {
            let shY = 0.36 + 0.16 * depth
            let wristY = 0.66 + wristOffsetY
            let elbowY = (shY + 0.66) * 0.5
            return [
                .shoulder: CGPoint(x: 0.40, y: shY),
                .hip: CGPoint(x: 0.42, y: 0.32 + 0.06 * depth),
                .elbow: CGPoint(x: 0.39, y: elbowY),
                .wrist: CGPoint(x: 0.40, y: wristY),
            ]
        }
        var t: TimeInterval = 300.0
        for d in [0.0, 0.0, 0.35, 0.75, 1.0, 1.0, 1.0] {
            t += 0.15
            _ = pushupTracker.process(joints: frontPushup(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(pushupTracker.state.phase, .contracted)

        // 2 transient frames where wrist.y shifts by +0.18 (well over 0.096 cap) while still at bottom
        for _ in 0..<2 {
            t += 0.15
            _ = pushupTracker.process(joints: frontPushup(depth: 1.0, wristOffsetY: 0.18), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(pushupTracker.state.repsCount, 0, "2-frame transient wrist shift at bottom must not falsely complete push-up rep")

        // Now press back up cleanly -> completes exactly 1 rep
        for d in [1.0, 0.6, 0.2, 0.0, 0.0, 0.0] {
            t += 0.15
            _ = pushupTracker.process(joints: frontPushup(depth: d), timestamp: t, aspectRatio: aspect)
        }
        XCTAssertEqual(pushupTracker.state.repsCount, 1, "Push-up must complete cleanly once user presses back up")

        // Front-facing dip: same 2-frame transient wrist-shift stability check at bottom
        var dipTracker = RepetitionTracker(profile: RPGExerciseRegistry.profile(for: .healer))
        func frontDip(depth: Double, wristOffsetY: Double = 0.0) -> [AgnosticJointName: CGPoint] {
            let shY = 0.30 + 0.16 * depth
            let hipY = shY + 0.28
            let elbowY = 0.44 + 0.05 * depth
            return [
                .shoulder: CGPoint(x: 0.38, y: shY),
                .hip: CGPoint(x: 0.41, y: hipY),
                .elbow: CGPoint(x: 0.36, y: elbowY),
                .wrist: CGPoint(x: 0.37, y: 0.58 + wristOffsetY),
            ]
        }
        var tDip: TimeInterval = 400.0
        for d in [0.0, 0.0, 0.35, 0.75, 1.0, 1.0, 1.0] {
            tDip += 0.15
            _ = dipTracker.process(joints: frontDip(depth: d), timestamp: tDip, aspectRatio: aspect)
        }
        XCTAssertEqual(dipTracker.state.phase, .contracted)
        for _ in 0..<2 {
            tDip += 0.15
            _ = dipTracker.process(joints: frontDip(depth: 1.0, wristOffsetY: 0.18), timestamp: tDip, aspectRatio: aspect)
        }
        XCTAssertEqual(dipTracker.state.repsCount, 0, "2-frame transient wrist shift at bottom must not falsely complete dip rep")
        for d in [1.0, 0.6, 0.2, 0.0, 0.0, 0.0] {
            tDip += 0.15
            _ = dipTracker.process(joints: frontDip(depth: d), timestamp: tDip, aspectRatio: aspect)
        }
        XCTAssertEqual(dipTracker.state.repsCount, 1, "Dip must complete cleanly once user presses back up")
    }

    func testHealthKitCreditedIntervalDeduplicationSubtractsOverlap() {
        let base = Date(timeIntervalSince1970: 1_785_000_000)
        // Apple Watch credited 10:00..10:30 (30 min)
        let credited = [
            HealthKitService.CreditedWorkoutInterval(start: base, end: base.addingTimeInterval(30 * 60))
        ]
        // Strava imports overlapping 10:00..10:45 (45 min) -> only 15 uncredited minutes
        let strava = [
            HealthKitService.CreditedWorkoutInterval(start: base, end: base.addingTimeInterval(45 * 60))
        ]
        let uncredited = HealthKitService.uncreditedDurationSeconds(newIntervals: strava, creditedIntervals: credited)
        XCTAssertEqual(uncredited, 15 * 60, accuracy: 0.01, "Overlapping Strava workout must subtract already-credited Apple Watch time")

        // Completely duplicated interval -> 0 uncredited seconds
        let duplicate = [
            HealthKitService.CreditedWorkoutInterval(start: base.addingTimeInterval(5 * 60), end: base.addingTimeInterval(25 * 60))
        ]
        XCTAssertEqual(HealthKitService.uncreditedDurationSeconds(newIntervals: duplicate, creditedIntervals: credited), 0, accuracy: 0.01)
    }
}
