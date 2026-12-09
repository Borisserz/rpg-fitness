import Foundation
import Vision
import CoreGraphics
import Combine

// MARK: - Agnostic Joint Mapping

enum AgnosticJointName: Sendable {
    case neck, root
    case shoulder, elbow, wrist
    case hip, knee, ankle
}

enum MovementMetric: Sendable {
    case angle(AgnosticJointName, AgnosticJointName, AgnosticJointName)
    case distance(AgnosticJointName, AgnosticJointName)
    case projectionY(AgnosticJointName, AgnosticJointName)
    /// Euclidean distance normalized by torso height (shoulder→hip)
    case normalizedDistance(AgnosticJointName, AgnosticJointName)
    /// Y-projection normalized by torso height
    case normalizedProjectionY(AgnosticJointName, AgnosticJointName)
    indirect case fallback(primary: MovementMetric, secondary: MovementMetric)
}

struct PhaseThresholds: Sendable {
    let relaxed: Double
    let contracted: Double
    let hysteresis: Double
}

struct PhaseTexts: Sendable {
    let contracting: String
    let contracted: String
    let extending: String
    let relaxed: String
}

struct BiomechanicsProfile: Sendable {
    let exerciseName: String
    let metric: MovementMetric
    let thresholds: PhaseThresholds
    let maxOccludedFrames: Int
    let texts: PhaseTexts
    let postureRule: PostureValidationRule

    init(
        exerciseName: String,
        metric: MovementMetric,
        thresholds: PhaseThresholds,
        maxOccludedFrames: Int,
        texts: PhaseTexts,
        postureRule: PostureValidationRule = .none
    ) {
        self.exerciseName = exerciseName
        self.metric = metric
        self.thresholds = thresholds
        self.maxOccludedFrames = maxOccludedFrames
        self.texts = texts
        self.postureRule = postureRule
    }
}

enum PostureValidationRule: Sendable {
    case none
    /// Validates downward hip displacement during squats to block standing butt-kicks and ankle-cropped waist bows.
    case squatHipDescent
    /// Blocks standing air curls when hip is visible (upright torso) and upward curls when hip is cropped out.
    case pushupHorizontalTorso
    /// Blocks overhead/horizontal air curls when hip is visible and upward curls when hip is cropped out.
    case dipUprightTorso
    /// Validates anchored bar pull-ups across the rep cycle: shoulders must rise meaningfully while wrists stay stationary on the bar.
    case pullupAnchoredBar
}

// MARK: - Side Selector
struct SideSelector {
    private var leftScore: Float = 0
    private var rightScore: Float = 0
    private let smoothingAlpha: Float = 0.25
    private let switchHysteresis: Float = 0.3

    private(set) var preferLeft: Bool = true

    mutating func update(points: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint]) {
        let leftJoints: [VNHumanBodyPoseObservation.JointName] =
            [.leftShoulder, .leftElbow, .leftWrist, .leftHip, .leftKnee, .leftAnkle]
        let rightJoints: [VNHumanBodyPoseObservation.JointName] =
            [.rightShoulder, .rightElbow, .rightWrist, .rightHip, .rightKnee, .rightAnkle]

        let rawLeft  = leftJoints.compactMap  { points[$0]?.confidence }.reduce(0, +)
        let rawRight = rightJoints.compactMap { points[$0]?.confidence }.reduce(0, +)

        leftScore  = smoothingAlpha * rawLeft  + (1 - smoothingAlpha) * leftScore
        rightScore = smoothingAlpha * rawRight + (1 - smoothingAlpha) * rightScore

        if preferLeft && rightScore > leftScore + switchHysteresis {
            preferLeft = false
        } else if !preferLeft && leftScore > rightScore + switchHysteresis {
            preferLeft = true
        }
    }
}

// MARK: - Biomechanics Math

enum BiomechanicsMath {
    static func extractAgnosticJoints(
        from points: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint],
        preferLeft: Bool? = nil
    ) -> [AgnosticJointName: CGPoint] {
        var agnostic: [AgnosticJointName: CGPoint] = [:]

        let isLeft: Bool
        if let forced = preferLeft {
            isLeft = forced
        } else {
            let lScore = [points[.leftShoulder], points[.leftElbow], points[.leftWrist],
                          points[.leftHip], points[.leftKnee], points[.leftAnkle]]
                .compactMap { $0?.confidence }.reduce(0, +)
            let rScore = [points[.rightShoulder], points[.rightElbow], points[.rightWrist],
                          points[.rightHip], points[.rightKnee], points[.rightAnkle]]
                .compactMap { $0?.confidence }.reduce(0, +)
            isLeft = lScore >= rScore
        }

        let threshold: Float = 0.2

        func add(_ name: AgnosticJointName,
                 left: VNHumanBodyPoseObservation.JointName,
                 right: VNHumanBodyPoseObservation.JointName) {
            let target = isLeft ? left : right
            if let pt = points[target], pt.confidence > threshold {
                agnostic[name] = CGPoint(x: pt.location.x, y: pt.location.y)
            }
        }

        add(.shoulder, left: .leftShoulder, right: .rightShoulder)
        add(.elbow,    left: .leftElbow,    right: .rightElbow)
        add(.wrist,    left: .leftWrist,    right: .rightWrist)
        add(.hip,      left: .leftHip,      right: .rightHip)
        add(.knee,     left: .leftKnee,     right: .rightKnee)
        add(.ankle,    left: .leftAnkle,    right: .rightAnkle)

        if let neck = points[.neck] ?? points[.nose], neck.confidence > threshold {
            agnostic[.neck] = CGPoint(x: neck.location.x, y: neck.location.y)
        }
        if let root = points[.root], root.confidence > threshold {
            agnostic[.root] = CGPoint(x: root.location.x, y: root.location.y)
        }

        return agnostic
    }

    static func torsoHeight(joints: [AgnosticJointName: CGPoint], aspectRatio: Double = 1.0) -> Double? {
        guard let sh = joints[.shoulder], let hip = joints[.hip] else { return nil }
        let h = distance(p1: sh, p2: hip, aspectRatio: aspectRatio)
        return h > 0.04 ? h : nil
    }

    static func distance(p1: CGPoint, p2: CGPoint, aspectRatio: Double = 1.0) -> Double {
        let safeAspect = (aspectRatio.isFinite && aspectRatio > 0.1) ? aspectRatio : 1.0
        return hypot((p1.x - p2.x) * safeAspect, p1.y - p2.y)
    }

    static func angleBetween(p1: CGPoint, p2: CGPoint, p3: CGPoint, aspectRatio: Double = 1.0) -> Double {
        let safeAspect = (aspectRatio.isFinite && aspectRatio > 0.1) ? aspectRatio : 1.0
        let v1 = CGVector(dx: (p1.x - p2.x) * safeAspect, dy: p1.y - p2.y)
        let v2 = CGVector(dx: (p3.x - p2.x) * safeAspect, dy: p3.y - p2.y)

        let dotProduct = (v1.dx * v2.dx) + (v1.dy * v2.dy)
        let magnitude1 = hypot(v1.dx, v1.dy)
        let magnitude2 = hypot(v2.dx, v2.dy)
        guard magnitude1 > 0, magnitude2 > 0 else { return 0.0 }

        let cosineAngle = max(-1.0, min(1.0, dotProduct / (magnitude1 * magnitude2)))
        return acos(cosineAngle) * (180.0 / .pi)
    }

    /// Signed vertical projection (p2.y - p1.y).
    /// With flipped Vision coordinates (y=0 top, y=1 bottom), for (.wrist, .shoulder),
    /// hands overhead produce positive values (~+1.1 torso), chin-at-bar (~+0.2),
    /// and hands hanging DOWN at sides produce negative values (~-1.1) — preventing false positives.
    static func projectedDistanceY(p1: CGPoint, p2: CGPoint) -> Double {
        return p2.y - p1.y
    }

    static func amplitudePercentage(current: Double, relaxed: Double, contracted: Double) -> Double {
        let totalRange = contracted - relaxed
        guard totalRange != 0 else { return 0.0 }
        let progress = (current - relaxed) / totalRange
        return max(0.0, min(100.0, progress * 100.0))
    }
}

// MARK: - Exercise Registry

enum RPGExerciseRegistry: Sendable {
    static func profile(for characterClass: CharacterClass) -> BiomechanicsProfile {
        switch characterClass {
        case .archer:
            // Squats
            return BiomechanicsProfile(exerciseName: "Squats",
                metric: .fallback(primary: .angle(.hip, .knee, .ankle), secondary: .angle(.shoulder, .hip, .knee)),
                thresholds: PhaseThresholds(relaxed: 165.0, contracted: 90.0, hysteresis: 15.0),
                maxOccludedFrames: 10,
                texts: PhaseTexts(contracting: "Going down...", contracted: "Deep squat! Push up", extending: "Stand tall", relaxed: "Ready stance"),
                postureRule: .squatHipDescent)
        case .mage:
            // Push-ups
            return BiomechanicsProfile(exerciseName: "Push-ups",
                metric: .angle(.shoulder, .elbow, .wrist),
                thresholds: PhaseThresholds(relaxed: 160.0, contracted: 90.0, hysteresis: 15.0),
                maxOccludedFrames: 8,
                texts: PhaseTexts(contracting: "Lower your body...", contracted: "Chest low! Press up", extending: "Lock out", relaxed: "Arms straight"),
                postureRule: .pushupHorizontalTorso)
        case .swordsman:
            // Pull-ups (Vertical Pull)
            // Vision y is normalized, 0 at top, 1 at bottom (since we flipped it in CameraManager: 1 - location.y)
            // Relaxed=0.85 (hysteresis 0.15 => >=0.70) supports wide-grip dead hangs while still rejecting arms down (< 0).
            return BiomechanicsProfile(exerciseName: "Pull-ups",
                metric: .normalizedProjectionY(.wrist, .shoulder),
                thresholds: PhaseThresholds(relaxed: 0.85, contracted: 0.25, hysteresis: 0.15),
                maxOccludedFrames: 8,
                texts: PhaseTexts(contracting: "Pull up!", contracted: "Chin over bar!", extending: "Lower down slowly", relaxed: "Hang straight"),
                postureRule: .pullupAnchoredBar)
        case .healer:
            // Dips
            return BiomechanicsProfile(exerciseName: "Dips",
                metric: .angle(.shoulder, .elbow, .wrist),
                thresholds: PhaseThresholds(relaxed: 160.0, contracted: 90.0, hysteresis: 15.0),
                maxOccludedFrames: 8,
                texts: PhaseTexts(contracting: "Lower into the dip...", contracted: "Push back up!", extending: "Extend arms", relaxed: "Ready stance"),
                postureRule: .dipUprightTorso)
        }
    }
}

// MARK: - Movement Phase & Tracking State

enum MovementPhase: Sendable {
    case relaxed, contracting, contracted, extending, unknown
}

struct TrackingState: Sendable {
    var phase: MovementPhase = .unknown
    var repsCount: Int = 0
    var currentAmplitude: Double = 0.0

    fileprivate var missingFramesCount: Int = 0
    fileprivate var lastValidMetricValue: Double? = nil
    fileprivate var smoothedMetricValue: Double? = nil
    fileprivate var recentRawMetrics: [Double] = []
    fileprivate var lastRepTimestamp: TimeInterval? = nil
    fileprivate var usingSecondaryFallback: Bool = false
    fileprivate var secondaryFallbackStreak: Int = 0
    fileprivate var primaryReturnStreak: Int = 0
    fileprivate var repStartShoulderY: Double? = nil
    fileprivate var repStartWristY: Double? = nil
    fileprivate var maxShoulderRiseRatio: Double = 0.0
    fileprivate var maxWristShiftRatio: Double = 0.0
    fileprivate var standingHipY: Double? = nil
    fileprivate var standingThighRatio: Double? = nil
    fileprivate var hasValidSquatHipDescent: Bool = false
    fileprivate var pressStartShoulderY: Double? = nil
    fileprivate var pressStartWristY: Double? = nil
    fileprivate var pressTopSpanY: Double? = nil
    fileprivate var pressWristShiftStreak: Int = 0
    fileprivate var recentHipYs: [Double] = []
    fileprivate var recentShoulderYs: [Double] = []
    fileprivate var recentWristYs: [Double] = []
    fileprivate var recentThighRatios: [Double] = []
}

// MARK: - RepetitionTracker

struct RepetitionTracker {
    private let profile: BiomechanicsProfile
    private(set) var state: TrackingState

    private let emaAlphaMin: Double = 0.15
    private let emaAlphaMax: Double = 0.80
    private let minRepInterval: TimeInterval
    /// Consecutive frames primary metric must be missing before switching into secondary fallback.
    private let secondaryFallbackSwitchFrames: Int = 5

    init(profile: BiomechanicsProfile, minRepInterval: TimeInterval = 0.70) {
        self.profile = profile
        self.state = TrackingState()
        self.minRepInterval = minRepInterval
    }

    /// Resets the in-progress repetition, smoothing/median buffers, and anchor baselines while preserving `repsCount`.
    mutating func resetCurrentRep() {
        let preservedReps = state.repsCount
        let preservedLastRepTimestamp = state.lastRepTimestamp
        state = TrackingState()
        state.repsCount = preservedReps
        state.lastRepTimestamp = preservedLastRepTimestamp
    }

    private struct FilteredAnchors {
        let hipY: Double?
        let shoulderY: Double?
        let wristY: Double?
        let thighRatio: Double?
        let rawThighRatio: Double?
    }

    private static func median3(_ buffer: inout [Double], next value: Double) -> Double {
        buffer.append(value)
        if buffer.count > 3 {
            buffer.removeFirst()
        }
        if buffer.count == 3 {
            return buffer.sorted()[1]
        }
        return value
    }

    private mutating func resetAnchorMedianBuffers() {
        state.recentHipYs.removeAll()
        state.recentShoulderYs.removeAll()
        state.recentWristYs.removeAll()
        state.recentThighRatios.removeAll()
    }

    private mutating func updateFilteredAnchors(
        joints: [AgnosticJointName: CGPoint],
        aspectRatio: Double
    ) -> FilteredAnchors {
        let hipY = joints[.hip].map { Self.median3(&state.recentHipYs, next: $0.y) }
        let shoulderY = joints[.shoulder].map { Self.median3(&state.recentShoulderYs, next: $0.y) }
        let wristY = joints[.wrist].map { Self.median3(&state.recentWristYs, next: $0.y) }
        let thighRatio: Double?
        let rawThighRatio: Double?
        if let hip = joints[.hip],
           let knee = joints[.knee],
           let torso = BiomechanicsMath.torsoHeight(joints: joints, aspectRatio: aspectRatio),
           torso > 0 {
            let raw = (knee.y - hip.y) / torso
            rawThighRatio = raw
            thighRatio = Self.median3(&state.recentThighRatios, next: raw)
        } else {
            rawThighRatio = nil
            thighRatio = nil
        }
        return FilteredAnchors(hipY: hipY, shoulderY: shoulderY, wristY: wristY, thighRatio: thighRatio, rawThighRatio: rawThighRatio)
    }

    mutating func process(
        joints: [AgnosticJointName: CGPoint],
        timestamp: TimeInterval? = nil,
        aspectRatio: Double = 1.0
    ) -> TrackingState {
        var usedFallback = false
        guard isPostureValid(joints: joints, aspectRatio: aspectRatio),
              let rawMetricValue = extractMetricValue(profile.metric, from: joints, aspectRatio: aspectRatio, usedSecondary: &usedFallback) else {
            return handleOcclusion()
        }

        var effectiveMetricValue = rawMetricValue
        if usedFallback != state.usingSecondaryFallback {
            if usedFallback {
                // Require multiple consecutive primary-missing frames before switching to secondary fallback
                // so a 1-4 frame ankle drop mid-squat does not wipe an in-progress rep.
                state.secondaryFallbackStreak += 1
                state.primaryReturnStreak = 0
                if state.secondaryFallbackStreak < secondaryFallbackSwitchFrames {
                    return handleOcclusion()
                }
                state.secondaryFallbackStreak = 0
                state.usingSecondaryFallback = true
                state.smoothedMetricValue = nil
                state.recentRawMetrics.removeAll()
                state.phase = .unknown
                resetAnchorMedianBuffers()
                resetPullupAnchorBaseline()
                resetSquatHipBaseline()
                resetPressAnchorBaseline()
            } else {
                // Symmetric hysteresis on secondary -> primary return so a brief 1-4 frame ankle flicker
                // mid-squat preserves the active secondary hip-fallback cycle instead of wiping `phase`.
                state.primaryReturnStreak += 1
                state.secondaryFallbackStreak = 0
                if state.primaryReturnStreak < secondaryFallbackSwitchFrames {
                    if let secondaryValue = extractSecondaryMetricValue(profile.metric, from: joints, aspectRatio: aspectRatio) {
                        effectiveMetricValue = secondaryValue
                    } else {
                        return handleOcclusion()
                    }
                } else {
                    state.primaryReturnStreak = 0
                    state.usingSecondaryFallback = false
                    state.smoothedMetricValue = nil
                    state.recentRawMetrics.removeAll()
                    state.phase = .unknown
                    resetAnchorMedianBuffers()
                    resetPullupAnchorBaseline()
                    resetSquatHipBaseline()
                    resetPressAnchorBaseline()
                }
            }
        } else {
            state.secondaryFallbackStreak = 0
            state.primaryReturnStreak = 0
        }

        let filteredAnchors = updateFilteredAnchors(joints: joints, aspectRatio: aspectRatio)

        // Camera-angle-invariant vertical foreshortening blend for front-facing camera angles:
        // When facing straight at the camera, knees (squats) and elbows (push-ups/dips) move along Z-axis
        // so 2D joint angles stay ~140-175° even at full depth. Blending with normalized vertical projection
        // enables reliable front-facing AND sideways tracking without loosening any posture anti-cheat rules.
        effectiveMetricValue = applyFrontFacingProjectionBlend(
            rawAngle: effectiveMetricValue,
            joints: joints,
            filteredAnchors: filteredAnchors,
            aspectRatio: aspectRatio
        )

        state.missingFramesCount = 0
        state.lastValidMetricValue = effectiveMetricValue

        // 3-frame median pre-filter blocks single-frame Vision spikes before EMA smoothing.
        let filteredValue = Self.median3(&state.recentRawMetrics, next: effectiveMetricValue)

        let smoothed: Double
        if let prev = state.smoothedMetricValue {
            let alpha = adaptiveAlpha(current: filteredValue, previous: prev)
            smoothed = alpha * filteredValue + (1.0 - alpha) * prev
        } else {
            smoothed = filteredValue
        }
        state.smoothedMetricValue = smoothed

        state.currentAmplitude = BiomechanicsMath.amplitudePercentage(
            current: smoothed,
            relaxed: profile.thresholds.relaxed,
            contracted: profile.thresholds.contracted
        )

        updatePullupAnchorsBeforePhase(joints: joints, filteredAnchors: filteredAnchors, aspectRatio: aspectRatio)
        updateSquatHipDescentBeforePhase(joints: joints, filteredAnchors: filteredAnchors, aspectRatio: aspectRatio)
        updatePhase(with: smoothed, joints: joints, filteredAnchors: filteredAnchors, aspectRatio: aspectRatio, timestamp: timestamp)
        return state
    }

    private func adaptiveAlpha(current: Double, previous: Double) -> Double {
        let totalRange = abs(profile.thresholds.contracted - profile.thresholds.relaxed)
        guard totalRange > 0 else { return 0.4 }

        let delta = abs(current - previous)
        let normalizedVelocity = min(1.0, delta / (totalRange * 0.15))

        return emaAlphaMin + normalizedVelocity * (emaAlphaMax - emaAlphaMin)
    }

    private func isPostureValid(joints: [AgnosticJointName: CGPoint], aspectRatio: Double) -> Bool {
        let safeAspect = (aspectRatio.isFinite && aspectRatio > 0.1) ? aspectRatio : 1.0
        switch profile.postureRule {
        case .none, .squatHipDescent:
            return true
        case .pushupHorizontalTorso:
            guard let sh = joints[.shoulder] else { return true }
            if let hip = joints[.hip] {
                // When hip is visible, reject clearly upright standing torsos (blocks standing air bicep curls)
                // while allowing head-on foreshortened push-ups where hip projects near/above shoulder.
                let dx = abs(sh.x - hip.x) * safeAspect
                let signedDy = hip.y - sh.y
                let dy = abs(signedDy)
                let torso = hypot(dx, dy)
                guard torso > 0.04 else { return true }
                let isStandingUpright = signedDy > 0.18 && (signedDy / torso) > 0.85 && (dx / torso) < 0.35
                return !isStandingUpright
            }
            // Hip cropped out of frame: reject upward bicep curls where wrist rises above shoulder
            // or meaningfully above elbow (allow 0.04 floor-level tolerance at deep push-up bottom).
            if let wrist = joints[.wrist] {
                if wrist.y < sh.y - 0.04 { return false }
                if let elbow = joints[.elbow] {
                    let upperArm = BiomechanicsMath.distance(p1: sh, p2: elbow, aspectRatio: safeAspect)
                    if wrist.y < elbow.y - (0.15 * max(0.05, upperArm)) { return false }
                }
            }
            return true
        case .dipUprightTorso:
            guard let sh = joints[.shoulder] else { return true }
            if let hip = joints[.hip] {
                // When hip is visible, dips require an upright torso; allow deep chest dips where
                // shoulder dips slightly below the wrist bar (tolerance 0.08 * torso).
                let dy = hip.y - sh.y
                let dx = abs(hip.x - sh.x) * safeAspect
                let torso = hypot(dx, dy)
                guard torso > 0.04 else { return true }
                if dy <= 0 || dy / torso < 0.45 { return false }
                if let wrist = joints[.wrist], wrist.y < sh.y - (0.08 * torso) { return false }
                return true
            }
            // Hip cropped out of frame: require hands pressing downward below shoulders (matching push-up 0.04 tolerance)
            // and not curling upward above elbows.
            if let wrist = joints[.wrist] {
                if wrist.y < sh.y - 0.04 { return false }
                if let elbow = joints[.elbow] {
                    let upperArm = BiomechanicsMath.distance(p1: sh, p2: elbow, aspectRatio: safeAspect)
                    if wrist.y < elbow.y - (0.15 * max(0.05, upperArm)) { return false }
                }
            }
            return true
        case .pullupAnchoredBar:
            return true
        }
    }

    private mutating func resetPressAnchorBaseline() {
        state.pressStartShoulderY = nil
        state.pressStartWristY = nil
        state.pressTopSpanY = nil
        state.pressWristShiftStreak = 0
    }

    private mutating func seedPressAnchorBaseline(joints: [AgnosticJointName: CGPoint]) {
        guard profile.postureRule == .pushupHorizontalTorso || profile.postureRule == .dipUprightTorso,
              let sh = joints[.shoulder],
              let wrist = joints[.wrist] else { return }
        let span = wrist.y - sh.y
        guard span >= 0.10 else {
            resetPressAnchorBaseline()
            return
        }
        state.pressStartShoulderY = sh.y
        state.pressStartWristY = wrist.y
        state.pressTopSpanY = span
        state.pressWristShiftStreak = 0
    }

    private mutating func applyFrontFacingProjectionBlend(
        rawAngle: Double,
        joints: [AgnosticJointName: CGPoint],
        filteredAnchors: FilteredAnchors,
        aspectRatio: Double
    ) -> Double {
        switch profile.postureRule {
        case .squatHipDescent:
            // Only apply projection blend after `.relaxed` has been reached so elevated/tilted phones
            // with smaller standing thigh ratios never lock permanently in `.unknown`.
            guard state.phase != .unknown,
                  let thighRatio = filteredAnchors.thighRatio else { return rawAngle }
            if state.phase == .relaxed {
                if let base = state.standingThighRatio {
                    if thighRatio > base {
                        state.standingThighRatio = thighRatio
                        return rawAngle
                    }
                } else if thighRatio > 0.2 {
                    state.standingThighRatio = thighRatio
                    return rawAngle
                }
            }
            guard let standingRatio = state.standingThighRatio, standingRatio > 0.2 else {
                return rawAngle
            }
            let effectiveStanding = min(standingRatio, 0.82)
            // Use current-frame thighRatio for projection so it is median-filtered once by `recentRawMetrics`
            // (avoiding a double-median 2-frame lag on fast squat ascents), while `standingThighRatio`
            // remains protected by the 3-frame median baseline filter above.
            let activeThighRatio = filteredAnchors.rawThighRatio ?? thighRatio
            let normalizedRatio = activeThighRatio / effectiveStanding
            let projectedAngle = max(75.0, min(180.0, 32.0 + normalizedRatio * 144.0))
            return min(rawAngle, projectedAngle)

        case .pushupHorizontalTorso, .dipUprightTorso:
            guard let sh = joints[.shoulder], let wrist = joints[.wrist] else { return rawAngle }
            let currentSpan = wrist.y - sh.y
            // While relaxed, refresh baseline if user extends taller into full lockout.
            if state.phase == .relaxed, currentSpan >= 0.10,
               let prevSpan = state.pressTopSpanY, currentSpan > prevSpan {
                state.pressStartShoulderY = sh.y
                state.pressStartWristY = wrist.y
                state.pressTopSpanY = currentSpan
                state.pressWristShiftStreak = 0
                return rawAngle
            }
            guard let startShY = state.pressStartShoulderY,
                  let startWristY = state.pressStartWristY,
                  let topSpan = state.pressTopSpanY,
                  topSpan >= 0.10 else { return rawAngle }
            // Only blend when hands remain anchored (blocks standing curls where wrists rise & shoulders stay fixed).
            let wristShift = abs(wrist.y - startWristY)
            let shoulderDescent = sh.y - startShY
            let maxAllowedWristShift = max(0.09, 0.32 * topSpan)
            let isInBottomOrAscent = (state.phase == .contracted || state.phase == .extending)
            var effectiveWristY = wrist.y
            if wristShift > maxAllowedWristShift {
                if isInBottomOrAscent {
                    state.pressWristShiftStreak += 1
                    if state.pressWristShiftStreak >= 3 {
                        return rawAngle
                    }
                    // Transient wrist-shift glitch at bottom/ascent: hold the anchored wrist baseline
                    // for up to 2 frames instead of snapping to rawAngle and falsely completing a rep.
                    effectiveWristY = startWristY
                } else {
                    state.pressWristShiftStreak = 0
                    return rawAngle
                }
            } else {
                state.pressWristShiftStreak = 0
            }
            guard shoulderDescent >= 0.04 else {
                return rawAngle
            }
            let effectiveSpan = effectiveWristY - sh.y
            let spanRatio = effectiveSpan / topSpan
            let projectedAngle = max(60.0, min(180.0, 40.0 + spanRatio * 125.0))
            return min(rawAngle, projectedAngle)

        case .none, .pullupAnchoredBar:
            return rawAngle
        }
    }

    private mutating func resetSquatHipBaseline() {
        state.standingHipY = nil
        state.standingThighRatio = nil
        state.hasValidSquatHipDescent = false
    }

    private mutating func seedSquatHipBaseline(filteredAnchors: FilteredAnchors) {
        guard profile.postureRule == .squatHipDescent,
              let hipY = filteredAnchors.hipY else { return }
        state.standingHipY = hipY
        state.hasValidSquatHipDescent = false
        if let ratio = filteredAnchors.thighRatio {
            state.standingThighRatio = ratio > 0.2 ? ratio : nil
        } else {
            state.standingThighRatio = nil
        }
    }

    private mutating func updateSquatHipDescentBeforePhase(
        joints: [AgnosticJointName: CGPoint],
        filteredAnchors: FilteredAnchors,
        aspectRatio: Double
    ) {
        guard profile.postureRule == .squatHipDescent,
              let rawHipY = joints[.hip]?.y else { return }

        guard let baseHipY = state.standingHipY else {
            return
        }

        // If user stands slightly taller while still relaxed, update the standing hip ceiling (smaller y)
        // using the median-filtered hipY so a 1-frame upward Vision glitch cannot ratchet the baseline.
        if state.phase == .relaxed,
           let filteredHipY = filteredAnchors.hipY,
           filteredHipY < baseHipY {
            state.standingHipY = filteredHipY
            return
        }

        let descent = rawHipY - baseHipY
        let minDescent: Double
        if let torso = BiomechanicsMath.torsoHeight(joints: joints, aspectRatio: aspectRatio) {
            minDescent = 0.06 * torso
        } else {
            minDescent = 0.03
        }
        if descent >= minDescent {
            state.hasValidSquatHipDescent = true
        }
    }

    private mutating func resetPullupAnchorBaseline() {
        state.repStartShoulderY = nil
        state.repStartWristY = nil
        state.maxShoulderRiseRatio = 0.0
        state.maxWristShiftRatio = 0.0
    }

    private mutating func seedPullupAnchorBaseline(filteredAnchors: FilteredAnchors) {
        guard profile.postureRule == .pullupAnchoredBar,
              let shY = filteredAnchors.shoulderY,
              let wristY = filteredAnchors.wristY else { return }
        state.repStartShoulderY = shY
        state.repStartWristY = wristY
        state.maxShoulderRiseRatio = 0.0
        state.maxWristShiftRatio = 0.0
    }

    private mutating func updatePullupAnchorsBeforePhase(
        joints: [AgnosticJointName: CGPoint],
        filteredAnchors: FilteredAnchors,
        aspectRatio: Double
    ) {
        guard profile.postureRule == .pullupAnchoredBar,
              let shY = filteredAnchors.shoulderY,
              let wristY = filteredAnchors.wristY,
              let torso = BiomechanicsMath.torsoHeight(joints: joints, aspectRatio: aspectRatio),
              torso > 0 else { return }

        guard let startShY = state.repStartShoulderY,
              let startWristY = state.repStartWristY else {
            return
        }

        // If user relaxes slightly deeper into a dead hang while still relaxed, lower the hang floor baseline.
        if state.phase == .relaxed && shY > startShY {
            state.repStartShoulderY = shY
            state.repStartWristY = wristY
            return
        }

        let shoulderRise = (startShY - shY) / torso
        let wristShift = abs(wristY - startWristY) / torso
        if shoulderRise > state.maxShoulderRiseRatio {
            state.maxShoulderRiseRatio = shoulderRise
        }
        if wristShift > state.maxWristShiftRatio {
            state.maxWristShiftRatio = wristShift
        }
    }

    private mutating func handleOcclusion() -> TrackingState {
        state.missingFramesCount += 1
        if state.missingFramesCount > profile.maxOccludedFrames {
            state.phase = .unknown
            state.currentAmplitude = 0.0
            state.lastValidMetricValue = nil
            state.smoothedMetricValue = nil
            state.recentRawMetrics.removeAll()
            resetAnchorMedianBuffers()
            resetPullupAnchorBaseline()
            resetSquatHipBaseline()
            resetPressAnchorBaseline()
        }
        return state
    }

    private mutating func updatePhase(
        with value: Double,
        joints: [AgnosticJointName: CGPoint],
        filteredAnchors: FilteredAnchors,
        aspectRatio: Double,
        timestamp: TimeInterval?
    ) {
        let t = profile.thresholds
        let isDecreasing = t.contracted < t.relaxed

        let reachedContracted = isDecreasing
            ? (value <= t.contracted + t.hysteresis)
            : (value >= t.contracted - t.hysteresis)
        let reachedRelaxed = isDecreasing
            ? (value >= t.relaxed - t.hysteresis)
            : (value <= t.relaxed + t.hysteresis)

        switch state.phase {
        case .unknown:
            // Must observe a true relaxed starting position before tracking a rep
            if reachedRelaxed {
                state.phase = .relaxed
                seedPullupAnchorBaseline(filteredAnchors: filteredAnchors)
                seedSquatHipBaseline(filteredAnchors: filteredAnchors)
                seedPressAnchorBaseline(joints: joints)
            }
        case .relaxed:
            if !reachedRelaxed {
                state.phase = .contracting
            }
        case .contracting:
            if reachedContracted {
                if profile.postureRule != .squatHipDescent || state.hasValidSquatHipDescent {
                    state.phase = .contracted
                }
            } else if reachedRelaxed {
                state.phase = .relaxed
                seedPullupAnchorBaseline(filteredAnchors: filteredAnchors)
                seedSquatHipBaseline(filteredAnchors: filteredAnchors)
                seedPressAnchorBaseline(joints: joints)
            }
        case .contracted:
            if !reachedContracted { state.phase = .extending }
        case .extending:
            if reachedRelaxed {
                state.phase = .relaxed
                let allowedByPosture: Bool
                switch profile.postureRule {
                case .pullupAnchoredBar:
                    allowedByPosture = state.maxShoulderRiseRatio >= 0.15 && state.maxWristShiftRatio <= 0.35
                case .squatHipDescent:
                    allowedByPosture = state.hasValidSquatHipDescent
                default:
                    allowedByPosture = true
                }
                seedPullupAnchorBaseline(filteredAnchors: filteredAnchors)
                seedSquatHipBaseline(filteredAnchors: filteredAnchors)
                seedPressAnchorBaseline(joints: joints)

                let allowedByDebounce: Bool
                if let now = timestamp, let last = state.lastRepTimestamp {
                    allowedByDebounce = (now - last) >= minRepInterval
                } else {
                    allowedByDebounce = true
                }
                if allowedByPosture && allowedByDebounce {
                    state.repsCount += 1
                    if let now = timestamp {
                        state.lastRepTimestamp = now
                    }
                }
            } else if reachedContracted {
                state.phase = .contracted
            }
        }
    }

    private func extractSecondaryMetricValue(
        _ metric: MovementMetric,
        from joints: [AgnosticJointName: CGPoint],
        aspectRatio: Double
    ) -> Double? {
        guard case .fallback(_, let secondary) = metric else { return nil }
        var unused = false
        return extractMetricValue(secondary, from: joints, aspectRatio: aspectRatio, usedSecondary: &unused)
    }

    private func extractMetricValue(
        _ metric: MovementMetric,
        from joints: [AgnosticJointName: CGPoint],
        aspectRatio: Double = 1.0,
        usedSecondary: inout Bool
    ) -> Double? {
        switch metric {
        case .angle(let j1, let j2, let j3):
            guard let p1 = joints[j1], let p2 = joints[j2], let p3 = joints[j3] else { return nil }
            return BiomechanicsMath.angleBetween(p1: p1, p2: p2, p3: p3, aspectRatio: aspectRatio)

        case .distance(let j1, let j2):
            guard let p1 = joints[j1], let p2 = joints[j2] else { return nil }
            return BiomechanicsMath.distance(p1: p1, p2: p2, aspectRatio: aspectRatio)

        case .projectionY(let j1, let j2):
            guard let p1 = joints[j1], let p2 = joints[j2] else { return nil }
            return BiomechanicsMath.projectedDistanceY(p1: p1, p2: p2)

        case .normalizedDistance(let j1, let j2):
            guard let p1 = joints[j1], let p2 = joints[j2] else { return nil }
            guard let torso = BiomechanicsMath.torsoHeight(joints: joints, aspectRatio: aspectRatio) else {
                return nil
            }
            let raw = BiomechanicsMath.distance(p1: p1, p2: p2, aspectRatio: aspectRatio)
            return raw / torso

        case .normalizedProjectionY(let j1, let j2):
            guard let p1 = joints[j1], let p2 = joints[j2] else { return nil }
            guard let torso = BiomechanicsMath.torsoHeight(joints: joints, aspectRatio: aspectRatio) else {
                return nil
            }
            let raw = BiomechanicsMath.projectedDistanceY(p1: p1, p2: p2)
            return raw / torso

        case .fallback(let primary, let secondary):
            var dummy = false
            if let primaryVal = extractMetricValue(primary, from: joints, aspectRatio: aspectRatio, usedSecondary: &dummy) {
                usedSecondary = false
                return primaryVal
            }
            if let secondaryVal = extractMetricValue(secondary, from: joints, aspectRatio: aspectRatio, usedSecondary: &dummy) {
                usedSecondary = true
                return secondaryVal
            }
            return nil
        }
    }
}

// MARK: - AITrackerEngine

@MainActor
final class AITrackerEngine: ObservableObject {
    @Published private(set) var repsCount: Int = 0
    @Published private(set) var feedbackMessage: String = "Initializing AI..."
    @Published private(set) var isCorrectForm: Bool = true
    @Published private(set) var isPersonDetected: Bool = false
    @Published private(set) var movementAmplitude: Double = 0.0

    private var profile: BiomechanicsProfile?
    private var repetitionTracker: RepetitionTracker?
    private var sideSelector = SideSelector()

    init() { }

    deinit { }

    func setExercise(_ characterClass: CharacterClass) {
        self.profile = RPGExerciseRegistry.profile(for: characterClass)
        self.sideSelector = SideSelector()
        
        if let profile = self.profile {
            self.repetitionTracker = RepetitionTracker(profile: profile)
            self.feedbackMessage = profile.texts.relaxed
        }
    }

    func processFrame(
        joints rawJoints: [VNHumanBodyPoseObservation.JointName: CGPoint]?,
        confidences: [VNHumanBodyPoseObservation.JointName: Float] = [:],
        timestamp: TimeInterval? = nil,
        aspectRatio: Double = 1.0
    ) {
        guard var tracker = repetitionTracker, let profile = self.profile else { return }
        guard let rawJoints = rawJoints, !rawJoints.isEmpty else {
            if self.isPersonDetected {
                self.isPersonDetected = false
            }
            let state = tracker.process(joints: [:], timestamp: timestamp, aspectRatio: aspectRatio)
            repetitionTracker = tracker
            syncStateToUI(state: state, profile: profile)
            return
        }

        if !self.isPersonDetected {
            self.isPersonDetected = true
        }

        // Score side preference over the exercise's required joints using real Vision confidences when available
        // so a near camera-facing right limb beats a dimly guessed occluded left limb.
        // Freeze left/right switching mid-rep so transient limb occlusion cannot corrupt EMA or anchor baselines.
        switch tracker.state.phase {
        case .relaxed, .unknown:
            sideSelector.updateSidePreference(points: rawJoints, confidences: confidences, for: profile.metric)
        case .contracting, .contracted, .extending:
            break
        }

        let agnosticJoints = BiomechanicsMath.extractAgnosticJoints(
            from: rawJoints,
            preferLeft: sideSelector.preferLeft
        )

        let effectiveTimestamp = timestamp ?? Date().timeIntervalSinceReferenceDate
        let state = tracker.process(joints: agnosticJoints, timestamp: effectiveTimestamp, aspectRatio: aspectRatio)
        repetitionTracker = tracker
        syncStateToUI(state: state, profile: profile)
    }

    private func syncStateToUI(state: TrackingState, profile: BiomechanicsProfile) {
        if self.repsCount != state.repsCount {
            self.repsCount = state.repsCount
        }
        let normalizedAmp = max(0.0, min(1.0, state.currentAmplitude / 100.0))
        if abs(self.movementAmplitude - normalizedAmp) > 0.015 {
            self.movementAmplitude = normalizedAmp
        }

        let newFeedback: String
        let nextCorrectForm: Bool
        switch state.phase {
        case .relaxed:
            newFeedback = profile.texts.relaxed
            nextCorrectForm = true
        case .contracting:
            newFeedback = profile.texts.contracting
            nextCorrectForm = true
        case .contracted:
            newFeedback = profile.texts.contracted
            nextCorrectForm = true
        case .extending:
            newFeedback = profile.texts.extending
            nextCorrectForm = true
        case .unknown:
            let isActuallyOccluded = state.lastValidMetricValue == nil || state.missingFramesCount > profile.maxOccludedFrames
            if isActuallyOccluded {
                newFeedback = "Body parts occluded. Adjust camera!"
                nextCorrectForm = false
            } else {
                newFeedback = "Get into starting position"
                nextCorrectForm = true
            }
        }

        if self.isCorrectForm != nextCorrectForm {
            self.isCorrectForm = nextCorrectForm
        }
        if self.feedbackMessage != newFeedback {
            self.feedbackMessage = newFeedback
        }
    }

    #if DEBUG
    func simulateRepetition() {
        self.repsCount += 1
        self.isCorrectForm = true
        self.feedbackMessage = "Perfect form! Rep counted +1"
        self.isPersonDetected = true
    }
    #endif

    var currentPhase: MovementPhase {
        repetitionTracker?.state.phase ?? .unknown
    }

    /// Resets the in-progress repetition (phase, EMA/median buffers, SideSelector, anchor baselines)
    /// while preserving `repsCount` — e.g. when switching between front and back cameras mid-set.
    func resetCurrentRep() {
        self.movementAmplitude = 0.0
        self.sideSelector = SideSelector()
        if var tracker = self.repetitionTracker {
            tracker.resetCurrentRep()
            self.repetitionTracker = tracker
        }
        if let profile = self.profile {
            self.feedbackMessage = profile.texts.relaxed
            self.isCorrectForm = true
        }
    }

    func reset() {
        self.repsCount = 0
        self.isPersonDetected = false
        self.movementAmplitude = 0.0
        self.sideSelector = SideSelector()
        if let profile = self.profile {
            self.repetitionTracker = RepetitionTracker(profile: profile)
            self.feedbackMessage = profile.texts.relaxed
        }
    }
}

// SideSelector extension for dictionary checks
extension SideSelector {
    mutating func updateSidePreference(
        points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        confidences: [VNHumanBodyPoseObservation.JointName: Float] = [:],
        for metric: MovementMetric? = nil
    ) {
        let pairs: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)]
        if let metric {
            let needed = Self.requiredAgnosticJoints(for: metric)
            pairs = needed.compactMap { Self.jointPair(for: $0) }
        } else {
            pairs = [
                (.leftShoulder, .rightShoulder), (.leftElbow, .rightElbow), (.leftWrist, .rightWrist),
                (.leftHip, .rightHip), (.leftKnee, .rightKnee), (.leftAnkle, .rightAnkle)
            ]
        }

        let rawLeft: Float
        let rawRight: Float
        if !confidences.isEmpty {
            rawLeft = pairs.reduce(0) { sum, pair in
                sum + (points[pair.0] != nil ? (confidences[pair.0] ?? 0.25) : 0)
            }
            rawRight = pairs.reduce(0) { sum, pair in
                sum + (points[pair.1] != nil ? (confidences[pair.1] ?? 0.25) : 0)
            }
        } else {
            rawLeft = Float(pairs.filter { points[$0.0] != nil }.count)
            rawRight = Float(pairs.filter { points[$0.1] != nil }.count)
        }

        leftScore  = smoothingAlpha * rawLeft  + (1 - smoothingAlpha) * leftScore
        rightScore = smoothingAlpha * rawRight + (1 - smoothingAlpha) * rightScore

        if preferLeft && rightScore > leftScore + switchHysteresis {
            preferLeft = false
        } else if !preferLeft && leftScore > rightScore + switchHysteresis {
            preferLeft = true
        }
    }

    private static func requiredAgnosticJoints(for metric: MovementMetric) -> Set<AgnosticJointName> {
        switch metric {
        case .angle(let a, let b, let c): return [a, b, c]
        case .distance(let a, let b), .projectionY(let a, let b): return [a, b]
        case .normalizedDistance(let a, let b), .normalizedProjectionY(let a, let b): return [a, b, .shoulder, .hip]
        case .fallback(let p, let s): return requiredAgnosticJoints(for: p).union(requiredAgnosticJoints(for: s))
        }
    }

    private static func jointPair(for joint: AgnosticJointName) -> (VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)? {
        switch joint {
        case .shoulder: return (.leftShoulder, .rightShoulder)
        case .elbow: return (.leftElbow, .rightElbow)
        case .wrist: return (.leftWrist, .rightWrist)
        case .hip: return (.leftHip, .rightHip)
        case .knee: return (.leftKnee, .rightKnee)
        case .ankle: return (.leftAnkle, .rightAnkle)
        case .neck, .root: return nil
        }
    }
}

extension BiomechanicsMath {
    static func extractAgnosticJoints(
        from points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        preferLeft: Bool
    ) -> [AgnosticJointName: CGPoint] {
        var agnostic: [AgnosticJointName: CGPoint] = [:]

        func add(_ name: AgnosticJointName,
                 left: VNHumanBodyPoseObservation.JointName,
                 right: VNHumanBodyPoseObservation.JointName) {
            let target = preferLeft ? left : right
            if let pt = points[target] {
                agnostic[name] = pt
            }
        }

        add(.shoulder, left: .leftShoulder, right: .rightShoulder)
        add(.elbow,    left: .leftElbow,    right: .rightElbow)
        add(.wrist,    left: .leftWrist,    right: .rightWrist)
        add(.hip,      left: .leftHip,      right: .rightHip)
        add(.knee,     left: .leftKnee,     right: .rightKnee)
        add(.ankle,    left: .leftAnkle,    right: .rightAnkle)

        if let pt = points[.neck] ?? points[.nose] {
            agnostic[.neck] = pt
        }
        if let pt = points[.root] {
            agnostic[.root] = pt
        }

        return agnostic
    }
}
