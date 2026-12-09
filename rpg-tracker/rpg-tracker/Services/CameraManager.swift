import SwiftUI
@preconcurrency import AVFoundation
import Vision
import Combine

// MARK: - CameraManager

@MainActor
final class CameraManager: ObservableObject {
    @Published var joints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
    /// Updated right before `joints` so `CameraTrackingVM`'s `$joints` sink reads fresh confidences without double `@Published` churn.
    var jointConfidences: [VNHumanBodyPoseObservation.JointName: Float] = [:]
    @Published var videoAspectRatio: CGFloat = 720.0 / 1280.0
    @Published var isAuthorized = false
    @Published var authorizationStatus: AVAuthorizationStatus = .notDetermined
    @Published var isSimulator = false
    @Published var isFrontCamera = true
    @Published var isInterrupted = false
    @Published var cameraError: String? = nil

    let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "com.rpgfitness.cameraSession", qos: .userInitiated)
    private let cameraQueue = DispatchQueue(label: "com.rpgfitness.cameraQueue", qos: .userInitiated)
    private var cameraDelegate: CameraDelegate?
    private nonisolated(unsafe) var isSessionConfigured = false
    private var isSessionActive = false
    private var isSwitchingCamera = false
    private var interruptionObservers: [NSObjectProtocol] = []
    private weak var previewLayer: AVCaptureVideoPreviewLayer?
    private var activeDevice: AVCaptureDevice?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var previewRotationObservation: NSKeyValueObservation?
    private var runtimeRecoveryAttempts = 0

    init() {
        let center = NotificationCenter.default
        let interrupted = center.addObserver(
            forName: AVCaptureSession.wasInterruptedNotification,
            object: session,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isInterrupted = true
                self.jointConfidences = [:]
                self.joints = [:]
            }
        }
        let resumed = center.addObserver(
            forName: AVCaptureSession.interruptionEndedNotification,
            object: session,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isInterrupted = false
                self.runtimeRecoveryAttempts = 0
            }
        }
        let runtimeError = center.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            let avError = note.userInfo?[AVCaptureSessionErrorKey] as? AVError
            Task { @MainActor [weak self] in
                guard let self, self.isSessionActive else { return }
                let isMediaServicesReset = (avError?.code == .mediaServicesWereReset)
                let maxAttempts = isMediaServicesReset ? 5 : 3
                guard self.runtimeRecoveryAttempts < maxAttempts else { return }
                let attempt = self.runtimeRecoveryAttempts
                self.runtimeRecoveryAttempts += 1
                if isMediaServicesReset {
                    let sessionRef = self.session
                    let outputRef = self.videoOutput
                    self.activeDevice = nil
                    self.sessionQueue.async { [weak self] in
                        guard let self else { return }
                        outputRef.setSampleBufferDelegate(nil, queue: nil)
                        if sessionRef.isRunning {
                            sessionRef.stopRunning()
                        }
                        sessionRef.beginConfiguration()
                        for input in sessionRef.inputs {
                            sessionRef.removeInput(input)
                        }
                        for output in sessionRef.outputs {
                            sessionRef.removeOutput(output)
                        }
                        sessionRef.commitConfiguration()
                        self.isSessionConfigured = false
                    }
                }
                let delayMs: UInt64 = isMediaServicesReset
                    ? (200 * (1 << min(attempt, 4)))
                    : 500
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard self.isSessionActive else { return }
                self.startOrConfigureSession()
            }
        }
        let thermalChanged = center.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isSessionActive, let device = self.activeDevice else { return }
                self.sessionQueue.async {
                    Self.applyThermalFrameRate(for: device)
                }
            }
        }
        interruptionObservers = [interrupted, resumed, runtimeError, thermalChanged]
    }

    deinit {
        for token in interruptionObservers {
            NotificationCenter.default.removeObserver(token)
        }
        let sessionRef = session
        let outputRef = videoOutput
        let queue = sessionQueue
        queue.async {
            outputRef.setSampleBufferDelegate(nil, queue: nil)
            if sessionRef.isRunning {
                sessionRef.stopRunning()
            }
        }
    }

    func attachPreviewLayer(_ layer: AVCaptureVideoPreviewLayer) {
        guard previewLayer !== layer else { return }
        previewLayer = layer
        setupRotationCoordinator()
    }

    private func setupRotationCoordinator() {
        previewRotationObservation?.invalidate()
        previewRotationObservation = nil
        rotationCoordinator = nil

        guard let device = activeDevice, let layer = previewLayer else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        rotationCoordinator = coordinator

        let initialPreviewAngle = coordinator.videoRotationAngleForHorizonLevelPreview
        let isFront = device.position == .front
        applyPreviewRotation(initialPreviewAngle)
        applyCaptureRotation(initialPreviewAngle, isFront: isFront)

        // Drive BOTH preview and capture from videoRotationAngleForHorizonLevelPreview so the
        // Vision skeleton overlay stays aligned with the live preview across tilted iPhone and iPad orientations.
        previewRotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] coord, _ in
            let angle = coord.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor [weak self] in
                self?.applyPreviewRotation(angle)
                self?.applyCaptureRotation(angle, isFront: isFront)
            }
        }
    }

    private func initialPreviewAngle(for position: AVCaptureDevice.Position) -> CGFloat {
        if let layer = previewLayer,
           let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) {
            return AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
                .videoRotationAngleForHorizonLevelPreview
        }
        if previewLayer != nil, let coordinator = rotationCoordinator {
            return coordinator.videoRotationAngleForHorizonLevelPreview
        }
        return 90
    }

    private func applyPreviewRotation(_ angle: CGFloat) {
        guard let conn = previewLayer?.connection, conn.isVideoRotationAngleSupported(angle) else { return }
        conn.videoRotationAngle = angle
    }

    private func applyCaptureRotation(_ angle: CGFloat, isFront: Bool) {
        let outputRef = videoOutput
        sessionQueue.async {
            Self.configureVideoConnection(output: outputRef, isFront: isFront, rotationAngle: angle)
        }
    }

    func checkPermission() {
        #if targetEnvironment(simulator)
        isSimulator = true
        isAuthorized = true
        authorizationStatus = .authorized
        return
        #else
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        authorizationStatus = status

        switch status {
        case .authorized:
            isAuthorized = true
            startOrConfigureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.authorizationStatus = granted ? .authorized : .denied
                    self.isAuthorized = granted
                    if granted { self.startOrConfigureSession() }
                }
            }
        default:
            isAuthorized = false
        }
        #endif
    }

    func switchCamera() {
        guard !isSwitchingCamera else { return }
        isSwitchingCamera = true
        let targetFront = !isFrontCamera
        let desiredPosition: AVCaptureDevice.Position = targetFront ? .front : .back
        let initialAngle = initialPreviewAngle(for: desiredPosition)
        let sessionRef = session
        let outputRef = videoOutput
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.isSessionConfigured,
                  let newDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: desiredPosition),
                  let newInput = try? AVCaptureDeviceInput(device: newDevice) else {
                Task { @MainActor [weak self] in
                    self?.isSwitchingCamera = false
                }
                return
            }
            let existingInputs = sessionRef.inputs
            sessionRef.beginConfiguration()
            for existing in existingInputs {
                sessionRef.removeInput(existing)
            }
            let switched: Bool
            if sessionRef.canAddInput(newInput) {
                Self.configureHardwareFocus(for: newDevice)
                sessionRef.addInput(newInput)
                Self.configureVideoConnection(output: outputRef, isFront: targetFront, rotationAngle: initialAngle)
                switched = true
            } else {
                for existing in existingInputs where sessionRef.canAddInput(existing) {
                    sessionRef.addInput(existing)
                }
                switched = false
            }
            sessionRef.commitConfiguration()
            if switched {
                Self.applyThermalFrameRate(for: newDevice)
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                if switched {
                    self.isFrontCamera = targetFront
                    self.jointConfidences = [:]
                    self.joints = [:]
                    self.activeDevice = newDevice
                    self.setupRotationCoordinator()
                }
                self.isSwitchingCamera = false
            }
        }
    }

    func startOrConfigureSession() {
        isInterrupted = false
        cameraError = nil
        let desiredPosition: AVCaptureDevice.Position = isFrontCamera ? .front : .back
        let initialAngle = initialPreviewAngle(for: desiredPosition)
        isSessionActive = true
        let delegate: CameraDelegate
        if let existing = cameraDelegate {
            delegate = existing
        } else {
            let created = CameraDelegate { [weak self] newJoints, newConfs, aspect in
                Task { @MainActor [weak self] in
                    guard let self, self.isSessionActive else { return }
                    if self.runtimeRecoveryAttempts != 0 {
                        self.runtimeRecoveryAttempts = 0
                    }
                    if abs(self.videoAspectRatio - aspect) > 0.02 {
                        self.videoAspectRatio = aspect
                    }
                    self.jointConfidences = newConfs
                    self.joints = newJoints
                }
            }
            self.cameraDelegate = created
            delegate = created
        }

        let sessionRef = session
        let outputRef = videoOutput
        let frameQueue = cameraQueue

        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.isSessionConfigured {
                outputRef.setSampleBufferDelegate(delegate, queue: frameQueue)
                if !sessionRef.isRunning {
                    sessionRef.startRunning()
                }
                Task { @MainActor [weak self] in
                    guard let self, self.isSessionActive else { return }
                    self.cameraError = nil
                    if let device = self.activeDevice {
                        self.sessionQueue.async {
                            Self.applyThermalFrameRate(for: device)
                        }
                    }
                    // Re-sync preview & capture rotation angles on resume (e.g. after background rotation on iPad).
                    if let coordinator = self.rotationCoordinator {
                        let angle = coordinator.videoRotationAngleForHorizonLevelPreview
                        let isFront = (self.activeDevice?.position ?? (self.isFrontCamera ? .front : .back)) == .front
                        self.applyPreviewRotation(angle)
                        self.applyCaptureRotation(angle, isFront: isFront)
                    } else if self.activeDevice != nil {
                        self.setupRotationCoordinator()
                    }
                }
                return
            }

            sessionRef.beginConfiguration()
            for existingInput in sessionRef.inputs {
                sessionRef.removeInput(existingInput)
            }
            for existingOutput in sessionRef.outputs {
                sessionRef.removeOutput(existingOutput)
            }
            // Keep AVAudioSession under ORFXAssetStore (.ambient + .mixWithOthers) so camera startup never interrupts Spotify/Apple Music.
            sessionRef.automaticallyConfiguresApplicationAudioSession = false
            sessionRef.sessionPreset = .hd1280x720

            guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: desiredPosition)
                    ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                sessionRef.commitConfiguration()
                #if targetEnvironment(simulator)
                Task { @MainActor [weak self] in
                    guard let self, self.isSessionActive else { return }
                    self.isSimulator = true
                }
                #else
                Task { @MainActor [weak self] in
                    guard let self, self.isSessionActive else { return }
                    self.cameraError = "No compatible camera was found on this device. Make sure no other app is locking the camera and tap Retry."
                }
                #endif
                return
            }

            guard let videoInput = try? AVCaptureDeviceInput(device: videoDevice),
                  sessionRef.canAddInput(videoInput) else {
                sessionRef.commitConfiguration()
                #if targetEnvironment(simulator)
                Task { @MainActor [weak self] in
                    guard let self, self.isSessionActive else { return }
                    self.isSimulator = true
                }
                #else
                Task { @MainActor [weak self] in
                    guard let self, self.isSessionActive else { return }
                    self.cameraError = "Camera hardware could not be initialized. Close other camera apps and tap Retry."
                }
                #endif
                return
            }

            Self.configureHardwareFocus(for: videoDevice)
            sessionRef.addInput(videoInput)

            outputRef.alwaysDiscardsLateVideoFrames = true
            outputRef.setSampleBufferDelegate(delegate, queue: frameQueue)

            if sessionRef.canAddOutput(outputRef) {
                sessionRef.addOutput(outputRef)
                Self.configureVideoConnection(output: outputRef, isFront: videoDevice.position == .front, rotationAngle: initialAngle)
            }

            sessionRef.commitConfiguration()
            // Apply thermal frame rate cap AFTER commitConfiguration() so sessionPreset = .hd1280x720 does not overwrite it.
            Self.applyThermalFrameRate(for: videoDevice)
            self.isSessionConfigured = true
            sessionRef.startRunning()
            Task { @MainActor [weak self] in
                guard let self, self.isSessionActive else { return }
                self.cameraError = nil
                self.activeDevice = videoDevice
                self.isFrontCamera = videoDevice.position == .front
                self.setupRotationCoordinator()
            }
        }
    }

    func stopSession() {
        isSessionActive = false
        let sessionRef = session
        let outputRef = videoOutput
        if !jointConfidences.isEmpty { jointConfidences = [:] }
        if !joints.isEmpty { joints = [:] }
        sessionQueue.async {
            outputRef.setSampleBufferDelegate(nil, queue: nil)
            if sessionRef.isRunning {
                sessionRef.stopRunning()
            }
        }
    }

    private nonisolated static func configureHardwareFocus(for device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            applyThermalFrameRateLocked(for: device)
        } catch {
            return
        }
    }

    private nonisolated static func applyThermalFrameRate(for device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            applyThermalFrameRateLocked(for: device)
        } catch {
            return
        }
    }

    nonisolated static func captureConfiguration(for thermalState: ProcessInfo.ThermalState) -> (sensorFps: Double, visionStride: Int) {
        switch thermalState {
        case .serious, .critical:
            // Cap sensor at 15 fps with stride 2 -> 7.5 fps Vision inference (never double-throttle to 5 fps).
            return (sensorFps: 15.0, visionStride: 2)
        default:
            // 20 fps sensor with stride 2 -> 10 fps Vision inference.
            return (sensorFps: 20.0, visionStride: 2)
        }
    }

    private nonisolated static func applyThermalFrameRateLocked(for device: AVCaptureDevice) {
        // Cap sensor frame rate to 20 fps (15 fps under thermal stress) to reduce thermal/battery load.
        let targetFps = captureConfiguration(for: ProcessInfo.processInfo.thermalState).sensorFps
        if device.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= targetFps && targetFps <= $0.maxFrameRate }) {
            let duration = CMTime(value: 1, timescale: CMTimeScale(targetFps))
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
        }
    }

    private nonisolated static func configureVideoConnection(
        output: AVCaptureVideoDataOutput,
        isFront: Bool,
        rotationAngle: CGFloat = 90
    ) {
        guard let connection = output.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(rotationAngle) {
            connection.videoRotationAngle = rotationAngle
        } else if connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        if connection.isVideoMirroringSupported {
            connection.isVideoMirrored = isFront
        }
    }
}

// MARK: - FrameCounter

nonisolated final class FrameCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func incrementAndCheck(stride: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return count % stride == 0
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        count = 0
    }
}

// MARK: - VisionProcessor

nonisolated final class VisionProcessor: @unchecked Sendable {
    private let bodyRequest = VNDetectHumanBodyPoseRequest()

    func process(
        sampleBuffer: CMSampleBuffer
    ) throws -> (joints: [VNHumanBodyPoseObservation.JointName: CGPoint], confidences: [VNHumanBodyPoseObservation.JointName: Float]) {
        let handler = VNImageRequestHandler(cmSampleBuffer: sampleBuffer, orientation: .up, options: [:])
        try handler.perform([bodyRequest])

        let bodyObservation = Self.selectPrimaryBody(from: bodyRequest.results)
        var normalizedJoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        var confidences: [VNHumanBodyPoseObservation.JointName: Float] = [:]

        if let body = bodyObservation,
           let recognizedPoints = try? body.recognizedPoints(.all) {
            // Lower threshold to 0.2 to handle movement blur better
            for (key, point) in recognizedPoints where point.confidence > 0.2 {
                normalizedJoints[key] = CGPoint(x: point.location.x, y: 1.0 - point.location.y)
                confidences[key] = point.confidence
            }
        }

        return (normalizedJoints, confidences)
    }

    /// Selects the largest, most-centered person in frame so gym bystanders don't hijack pose tracking.
    private static func selectPrimaryBody(from results: [VNHumanBodyPoseObservation]?) -> VNHumanBodyPoseObservation? {
        guard let results, !results.isEmpty else { return nil }
        if results.count == 1 { return results[0] }
        return results.max { lhs, rhs in
            observationProminence(lhs) < observationProminence(rhs)
        }
    }

    private static func observationProminence(_ obs: VNHumanBodyPoseObservation) -> Double {
        guard let pts = try? obs.recognizedPoints(.all) else { return 0 }
        let valid = pts.values.filter { $0.confidence > 0.25 }
        guard !valid.isEmpty else { return 0 }
        var minX = 1.0, maxX = 0.0, minY = 1.0, maxY = 0.0
        for p in valid {
            minX = min(minX, p.location.x)
            maxX = max(maxX, p.location.x)
            minY = min(minY, p.location.y)
            maxY = max(maxY, p.location.y)
        }
        let area = max(0.001, (maxX - minX) * (maxY - minY))
        let cx = (minX + maxX) * 0.5
        let cy = (minY + maxY) * 0.5
        let centerDist = hypot(cx - 0.5, cy - 0.5)
        return area / (1.0 + centerDist * 2.0)
    }
}

// MARK: - CameraDelegate

nonisolated final class CameraDelegate: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    private let onUpdate: @Sendable ([VNHumanBodyPoseObservation.JointName: CGPoint], [VNHumanBodyPoseObservation.JointName: Float], CGFloat) -> Void
    private let bodyFrameCounter = FrameCounter()
    private let visionProcessor = VisionProcessor()

    init(onUpdate: @escaping @Sendable ([VNHumanBodyPoseObservation.JointName: CGPoint], [VNHumanBodyPoseObservation.JointName: Float], CGFloat) -> Void) {
        self.onUpdate = onUpdate
        super.init()
    }

    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Keep effective Vision inference >= 7.5 fps under thermal pressure (never compound 15 fps + stride 3 = 5 fps).
        let stride = CameraManager.captureConfiguration(for: ProcessInfo.processInfo.thermalState).visionStride
        guard bodyFrameCounter.incrementAndCheck(stride: stride) else { return }

        autoreleasepool {
            var aspect: CGFloat = 720.0 / 1280.0
            if let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
                let w = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
                let h = CGFloat(CVPixelBufferGetHeight(pixelBuffer))
                if w > 0, h > 0 {
                    aspect = w / h
                }
            }

            do {
                let result = try visionProcessor.process(sampleBuffer: sampleBuffer)
                onUpdate(result.joints, result.confidences, aspect)
            } catch {
                if (error as NSError).code != -10810 {
                    #if DEBUG
                    print("⚠️ Vision request failed: \(error.localizedDescription)")
                    #endif
                }
            }
        }
    }
}

// MARK: - CameraPreview

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var onAttachLayer: ((AVCaptureVideoPreviewLayer) -> Void)? = nil

    class VideoPreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> VideoPreviewView {
        let view = VideoPreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        onAttachLayer?(view.videoPreviewLayer)
        return view
    }

    func updateUIView(_ uiView: VideoPreviewView, context: Context) {
        onAttachLayer?(uiView.videoPreviewLayer)
    }
}

// MARK: - PoseOverlayView

struct PoseOverlayView: View {
    let joints: [VNHumanBodyPoseObservation.JointName: CGPoint]
    let themeColor: Color
    var videoAspect: CGFloat = 720.0 / 1280.0

    private static let lines: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
        (.neck, .leftShoulder), (.neck, .rightShoulder), (.leftShoulder, .rightShoulder),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip), (.leftHip, .rightHip),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
        (.neck, .nose), (.nose, .leftEye), (.nose, .rightEye),
        (.leftEye, .leftEar), (.rightEye, .rightEar)
    ]

    private func project(_ point: CGPoint, into size: CGSize) -> CGPoint {
        guard size.width > 0, size.height > 0 else { return .zero }
        let safeVideoAspect = (videoAspect.isFinite && videoAspect > 0.1) ? videoAspect : (720.0 / 1280.0)
        let viewAspect = size.width / size.height
        let renderedWidth: CGFloat
        let renderedHeight: CGFloat
        if viewAspect > safeVideoAspect {
            renderedWidth = size.width
            renderedHeight = size.width / safeVideoAspect
        } else {
            renderedHeight = size.height
            renderedWidth = size.height * safeVideoAspect
        }
        let offsetX = (size.width - renderedWidth) * 0.5
        let offsetY = (size.height - renderedHeight) * 0.5
        return CGPoint(
            x: offsetX + point.x * renderedWidth,
            y: offsetY + point.y * renderedHeight
        )
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            var skeletonPath = Path()
            for line in Self.lines {
                if let p1 = joints[line.0], let p2 = joints[line.1] {
                    skeletonPath.move(to: project(p1, into: size))
                    skeletonPath.addLine(to: project(p2, into: size))
                }
            }
            context.stroke(
                skeletonPath,
                with: .color(themeColor.opacity(0.8)),
                style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
            )

            // Single-pass glow + crisp white core circles (avoids 19 per-joint GPU shadow passes)
            let glowColor = themeColor.opacity(0.38)
            for point in joints.values {
                let projected = project(point, into: size)
                let glowRect = CGRect(x: projected.x - 7, y: projected.y - 7, width: 14, height: 14)
                context.fill(Path(ellipseIn: glowRect), with: .color(glowColor))
                let dotRect = CGRect(x: projected.x - 4, y: projected.y - 4, width: 8, height: 8)
                context.fill(Path(ellipseIn: dotRect), with: .color(.white))
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}
