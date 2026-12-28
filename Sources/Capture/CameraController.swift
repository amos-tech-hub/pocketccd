@preconcurrency import AVFoundation
import CoreImage
import CoreLocation
import Observation
import Photos
import UIKit
import ImageIO
import UniformTypeIdentifiers

enum CameraIssue: LocalizedError {
    case permissionDenied
    case configurationFailed
    case captureFailed

    var errorDescription: String? {
        switch self {
        case .permissionDenied: "Camera access is required to take photos."
        case .configurationFailed: "The camera could not be configured."
        case .captureFailed: "The photo could not be captured."
        }
    }
}

/// Photo processing and capture completion are separate delegate events.
/// Configuration may be restored only after the whole capture finishes.
struct PhotoCaptureCompletion<Photo> {
    var processed: Result<Photo, Error>?
    var finished = false
    var terminalError: Error?

    var result: Result<Photo, Error>? {
        guard finished else { return nil }
        if let terminalError { return .failure(terminalError) }
        return processed
    }
}

/// One capture in both forms the app needs: the decoded image for the look
/// pipeline, and the camera's own encoded data for the negative archive.
///
/// The decode happens once, here. Before this, the flow was camera JPEG →
/// `UIImage(data:)` → look → JPEG 0.95, so every finished photo was encoded
/// twice and every shutter paid for a full-resolution decode it did not need.
struct CapturedPhoto {
    let image: UIImage
    let originalData: Data?
    let metadata: PhotoFrameMetadata
    var diagnostics: CaptureExposureDiagnostics? = nil
}

/// Archived alongside the original, never embedded in the user's photo UI.
struct CaptureExposureDiagnostics: Codable, Sendable, Equatable {
    static let policyRevision = "flash-clamp-45s-20261124-v6"
    let policyRevision: String
    let appVersion: String
    let appBuild: String
    let requestedFlash: String
    let prioritization: String
    let manualExposure: Bool
    let flashLimitApplied: Bool
    let requestedMaximumSeconds: Double?
    let before: ExposureState?
    let after: ExposureState?
    var exposureStrategy: String? = nil
    var requestedISO: Float? = nil
    var actualExposure: OriginalFrameExposure? = nil
    var requestedShutterHonored: Bool? = nil

    struct ExposureState: Codable, Sendable, Equatable {
        let mode: Int
        let maximumSeconds: Double?
        let shutterSeconds: Double?
        let iso: Float
    }
}

struct PhotoFrameMetadata: Sendable, Codable, Equatable {
    let exif: Data?
    let tiff: Data?
    let gps: Data?
    let isProRAW: Bool?

    var imagingConditions: CaptureImagingConditions {
        guard let exif,
              let values = (try? PropertyListSerialization.propertyList(from: exif, format: nil)) as? [String: Any]
        else { return .init(isProRAW: isProRAW == true) }
        let iso = (values[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue
        let manualWhiteBalance = (values[kCGImagePropertyExifWhiteBalance as String] as? NSNumber)?.intValue == 1
        let brightness = (values[kCGImagePropertyExifBrightnessValue as String] as? NSNumber)?.doubleValue
        return CaptureImagingConditions(iso: iso,
                                        ev100: brightness ?? Self.exposureEV100(values),
                                        allowsSceneWhiteBalance: !manualWhiteBalance,
                                        isProRAW: isProRAW == true)
    }

    /// EV at ISO 100 from the exposure triangle, for frames whose EXIF has no
    /// APEX brightness value. `log2(N²/t) − log2(S/100)`.
    private static func exposureEV100(_ values: [String: Any]) -> Double? {
        guard let seconds = (values[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue,
              let aperture = (values[kCGImagePropertyExifFNumber as String] as? NSNumber)?.doubleValue,
              let iso = (values[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue,
              seconds > 0, aperture > 0, iso > 0
        else { return nil }
        return log2(aperture * aperture / seconds) - log2(iso / 100)
    }

    /// Clean optical telemetry line for Gallery Watermark frames, e.g.
    /// `24mm  f/1.8  1/125s  ISO 64`. Returns `nil` when EXIF is absent.
    var opticalReadout: String? {
        guard let exif,
              let values = (try? PropertyListSerialization.propertyList(from: exif, format: nil)) as? [String: Any]
        else { return nil }
        var parts: [String] = []
        if let focal35 = (values[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? NSNumber)?.intValue, focal35 > 0 {
            parts.append("\(focal35)mm")
        }
        if let aperture = (values[kCGImagePropertyExifFNumber as String] as? NSNumber)?.doubleValue, aperture > 0 {
            parts.append(String(format: "f/%.1f", aperture))
        }
        if let seconds = (values[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue, seconds > 0 {
            if seconds < 0.5 {
                let denom = max(1, Int(round(1.0 / seconds)))
                parts.append("1/\(denom)s")
            } else {
                parts.append(String(format: "%.1fs", seconds))
            }
        }
        if let iso = (values[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.intValue, iso > 0 {
            parts.append("ISO \(iso)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "  ")
    }


    init(_ properties: [String: Any], isProRAW: Bool = false) {
        func encode(_ key: CFString) -> Data? {
            guard let dictionary = properties[key as String] as? [String: Any] else { return nil }
            return try? PropertyListSerialization.data(fromPropertyList: dictionary, format: .binary, options: 0)
        }
        exif = encode(kCGImagePropertyExifDictionary)
        tiff = encode(kCGImagePropertyTIFFDictionary)
        gps = encode(kCGImagePropertyGPSDictionary)
        self.isProRAW = isProRAW ? true : nil
    }
}

enum CameraLens: String, CaseIterable, Identifiable, Equatable {
    case ultraWide = "0.5×"
    case wide = "1×"
    case twoX = "2×"
    case telephoto = "3×"

    var id: Self { self }

    var deviceType: AVCaptureDevice.DeviceType {
        switch self {
        case .ultraWide: .builtInUltraWideCamera
        case .wide, .twoX: .builtInWideAngleCamera
        case .telephoto: .builtInTelephotoCamera
        }
    }

    /// Digital/sensor-crop zoom factor when backed by the main wide camera.
    var fallbackZoomFactor: CGFloat {
        switch self {
        case .ultraWide, .wide: 1
        case .twoX: 2
        case .telephoto: 3
        }
    }

    /// User-facing zoom label that reflects the device's real physical telephoto
    /// optical multiplier (e.g. `3×` on 15 Pro, `4×` on 17 Pro, `5×` on 16 Pro).
    func displayLabel(telephotoMultiplier: Int) -> String {
        switch self {
        case .telephoto: "\(telephotoMultiplier)×"
        default: rawValue
        }
    }

    /// 35 mm equivalent for the fictional body. It is product flavour rather
    /// than a spec sheet: the whole point of these cameras is that they are
    /// not the phone's lenses.
    var focalLengthLabel: String {
        switch self {
        case .ultraWide: "13MM"
        case .wide: "35MM"
        case .twoX: "50MM"
        case .telephoto: "77MM"
        }
    }
}

@MainActor
@Observable
final class CameraController: NSObject {
    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "app.pocketccd.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioDataOutput = AVCaptureAudioDataOutput()
    private let movieOutput = AVCaptureMovieFileOutput()
    let previewPipeline = LivePreviewPipeline()
    nonisolated(unsafe) private var isVideoSessionActive = false
    private let videoRecorder = CCDVideoRecorder()
    private nonisolated static let captureContext = CCDLook.sharedRenderContext
    private var activeInput: AVCaptureDeviceInput? {
        didSet {
            if let device = activeInput?.device {
                rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
            } else {
                rotationCoordinator = nil
            }
        }
    }
    @ObservationIgnored private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?

    /// Uses Apple's `AVCaptureDevice.RotationCoordinator` so hardware sensors
    /// with non-90° natural mounting (such as the iPhone 17 Pro 18MP square
    /// Center Stage front camera) capture upright instead of sideways.
    private func captureRotationAngle() -> CGFloat {
        if let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture, angle.isFinite {
            return angle
        }
        return CaptureTilt.shared.videoRotationAngle(isFrontCamera: cameraPosition == .front)
    }
    private var highlightExposure = HighlightExposureState()
    private var lastAppliedAutoBias: Float = 0
    private var captureContinuation: CheckedContinuation<CapturedPhoto, Error>?
    private var captureCompletion = PhotoCaptureCompletion<CapturedPhoto>()
    private var captureRequestID: Int64?
    private var captureWatchdog: Task<Void, Never>?
    private var sequenceContinuation: CheckedContinuation<[(offset: Int, photo: CapturedPhoto)], Error>?
    private var sequenceIDs: [Int64] = []
    private var sequenceResults: [Int64: CapturedPhoto] = [:]
    private var sequencePending: Set<Int64> = []
    private var sequenceLastError: Error?
    private var movieContinuation: CheckedContinuation<URL, Error>?
    private var movieCaptureWatchdog: Task<Void, Never>?
    private var activeAudioInput: AVCaptureDeviceInput?
    private var sessionObservers: [NSObjectProtocol] = []

    var isConfigured = false
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var prepareWaiters: [CheckedContinuation<Void, Never>] = []
    var isCapturing = false
    var isRecordingVideo = false
    var isCapturingLiveClip = false
    private var isChangingVideoRecording = false
    private var videoStartCancelled = false
    var videoRecordingDuration: TimeInterval = 0
    var isProRAWSupported = false
    var proRAWEnabled = UserDefaults.standard.object(forKey: "proRAWEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(proRAWEnabled, forKey: "proRAWEnabled") }
    }
    var isProRAWActive: Bool {
        proRAWEnabled && isProRAWSupported && cameraPosition == .back
    }
    private var recordingTimerTask: Task<Void, Never>?
    var isAEAFlocked = false
    var cameraPosition: AVCaptureDevice.Position = .back
    var flashMode: AVCaptureDevice.FlashMode = .auto
    var isFlashAvailable = false
    var zoomFactor: CGFloat = 1
    var exposureBias: Float = 0
    var availableLenses: [CameraLens] = [.wide]
    var nativeTelephotoMultiplier: Int = 3
    var hasPhysicalTelephoto: Bool = false
    var selectedLens: CameraLens = .wide
    var proModeEnabled = false
    var manualISO: Float = 100
    var shutterSeconds: Double = 1.0 / 60.0
    var whiteBalanceKelvin: Float = 5200
    var imagingConditions: CaptureImagingConditions {
        guard let device = activeInput?.device else { return .init() }
        return CaptureImagingConditions(iso: Double(device.iso),
                                        ev100: Self.liveEV100(device),
                                        allowsSceneWhiteBalance: device.whiteBalanceMode != .locked)
    }

    /// The same EV the saved frame will derive from its EXIF, taken from the
    /// device's current exposure triangle so preview and export agree.
    private nonisolated static func liveEV100(_ device: AVCaptureDevice) -> Double? {
        let seconds = CMTimeGetSeconds(device.exposureDuration)
        let aperture = Double(device.lensAperture)
        let iso = Double(device.iso)
        guard seconds.isFinite, seconds > 0, aperture > 0, iso > 0 else { return nil }
        return log2(aperture * aperture / seconds) - log2(iso / 100)
    }
    var issue: CameraIssue?
    var interruptionMessage: LocalizedStringResource?

    #if DEBUG
    /// UI tests run on the Simulator, where AVFoundation has no camera. This
    /// launch argument switches prepare/capture to a deterministic stub.
    nonisolated static var isUITestStub: Bool {
        ProcessInfo.processInfo.arguments.contains("-PCCDUITestStubCamera")
    }
    #endif

    func prepare() async {
        #if DEBUG
        if Self.isUITestStub {
            isConfigured = true
            issue = nil
            availableLenses = CameraLens.allCases
            isFlashAvailable = true
            previewPipeline.update(cameraPosition: .back)
            return
        }
        #endif

        if isConfigured {
            issue = nil
            await start()
            return
        }

        // Coalesce concurrent `prepare()` calls (e.g. initial `.task` + `.active`
        // scenePhase on launch). Without this guard, the second call sees
        // `canAddInput == false` and falsely sets `issue = .configurationFailed`.
        if isPreparing {
            await withCheckedContinuation { continuation in
                prepareWaiters.append(continuation)
            }
            return
        }
        isPreparing = true
        defer {
            isPreparing = false
            let waiters = prepareWaiters
            prepareWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }

        #if targetEnvironment(simulator)
        // Simulator exposes capture-device stubs but has no camera hardware.
        // Avoid requesting a permission that cannot unlock a usable preview.
        issue = .configurationFailed
        return
        #else

        guard await requestCameraAccess() else {
            issue = .permissionDenied
            return
        }

        let configured = await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self, session, photoOutput, videoOutput, audioDataOutput, movieOutput, previewPipeline, videoRecorder] in
                session.beginConfiguration()
                defer { session.commitConfiguration() }
                session.sessionPreset = .photo
                self?.isVideoSessionActive = false

                // Clean any partial inputs/outputs left by a prior interrupted attempt
                for existingInput in session.inputs { session.removeInput(existingInput) }
                for existingOutput in session.outputs { session.removeOutput(existingOutput) }

                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                            for: .video,
                                                            position: .back),
                      let input = try? AVCaptureDeviceInput(device: device),
                      session.canAddInput(input),
                      session.canAddOutput(photoOutput),
                      session.canAddOutput(videoOutput) else {
                    continuation.resume(returning: false)
                    return
                }

                session.addInput(input)
                session.addOutput(photoOutput)
                videoOutput.alwaysDiscardsLateVideoFrames = true
                videoOutput.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                ]
                if #available(iOS 26.0, *) {
                    // The look only ever runs at 1280 px. Handing over the full
                    // 12 MP frame costs ~48 MB per frame at 30 fps for data the
                    // pipeline immediately throws away; preview-sized buffers
                    // keep the photo output at full resolution while the video
                    // path stays small. Older systems keep the full-size path.
                    videoOutput.automaticallyConfiguresOutputBufferDimensions = false
                    videoOutput.deliversPreviewSizedOutputBuffers = true
                }
                videoOutput.setSampleBufferDelegate(
                    previewPipeline,
                    queue: DispatchQueue(label: "app.pocketccd.camera.preview", qos: .userInteractive)
                )
                session.addOutput(videoOutput)
                audioDataOutput.setSampleBufferDelegate(
                    videoRecorder,
                    queue: DispatchQueue(label: "app.pocketccd.camera.audio", qos: .userInteractive)
                )
                if session.canAddOutput(audioDataOutput) {
                    session.addOutput(audioDataOutput)
                }
                if session.canAddOutput(movieOutput) {
                    session.addOutput(movieOutput)
                }
                // Keep the full computational-photography pipeline: the CCD
                // render is applied afterwards, but Smart HDR / Deep Fusion has
                // to happen at capture time or highlights are unrecoverable.
                photoOutput.maxPhotoQualityPrioritization = .quality
                let supportsProRAW = photoOutput.isAppleProRAWSupported
                photoOutput.isAppleProRAWEnabled = supportsProRAW
                Task { @MainActor in self?.isProRAWSupported = supportsProRAW }
                if photoOutput.isResponsiveCaptureSupported {
                    photoOutput.isResponsiveCaptureEnabled = true
                }
                if photoOutput.isFastCapturePrioritizationSupported {
                    photoOutput.isFastCapturePrioritizationEnabled = false
                }
                // Zero-shutter-lag can return a pre-roll frame whose exposure
                // predates a fast scene change (e.g. pointing down at a bright
                // floor), which showed up as a blown-out capture. Prefer a
                // freshly exposed frame.
                if photoOutput.isZeroShutterLagSupported {
                    photoOutput.isZeroShutterLagEnabled = false
                }
                continuation.resume(returning: true)
            }
        }

        guard configured else {
            issue = .configurationFailed
            TelemetryService.send("cameraUnavailable", parameters: ["stage": "configure"])
            return
        }
        activeInput = session.inputs.compactMap { $0 as? AVCaptureDeviceInput }.first
        previewPipeline.update(cameraPosition: .back)
        refreshCapabilities()
        issue = nil
        isConfigured = true
        observeSessionEventsIfNeeded()
        await start(allowRebuild: false)
        #endif
    }

    func start(allowRebuild: Bool = true) async {
        #if DEBUG
        if Self.isUITestStub { issue = nil; return }
        #endif
        guard isConfigured else { return }

        // On iOS 18.x, returning from Control Center / Lock Screen / app switch
        // can leave mediaserverd momentarily busy or interrupted for 100–300ms.
        // Retry cleanly before ever surfacing "Camera unavailable".
        for attempt in 0..<3 {
            let state: (running: Bool, interrupted: Bool) = await withCheckedContinuation { continuation in
                sessionQueue.async { [session] in
                    if !session.isRunning { session.startRunning() }
                    continuation.resume(returning: (session.isRunning, session.isInterrupted))
                }
            }
            if state.running {
                issue = nil
                interruptionMessage = nil
                return
            }
            if state.interrupted {
                // System interruption is transient; `interruptionEndedNotification`
                // will resume the session automatically without showing an error.
                issue = nil
                return
            }
            if attempt < 2 {
                try? await Task.sleep(for: .milliseconds(200))
            }
        }

        // Last-resort automatic self-heal: rebuild the session once if iOS 18
        // left it in a wedged state instead of stranding the user on an error.
        if allowRebuild, UIApplication.shared.applicationState == .active {
            await rebuildSession()
            await prepare()
            if await isSessionRunning() {
                issue = nil
                interruptionMessage = nil
                return
            }
        }
        issue = .configurationFailed
        TelemetryService.send("cameraUnavailable", parameters: [
            "stage": "start",
            "allowRebuild": allowRebuild ? "true" : "false",
        ])
    }

    func stop() {
        #if DEBUG
        if Self.isUITestStub { return }
        #endif
        sessionQueue.async { [session] in session.stopRunning() }
    }

    func stopAndWait() async {
        #if DEBUG
        if Self.isUITestStub { return }
        #endif
        await withCheckedContinuation { continuation in
            sessionQueue.async { [session] in
                if session.isRunning { session.stopRunning() }
                continuation.resume()
            }
        }
    }

    /// Restarts the session if a navigation push or a background transition
    /// stopped it, and waits briefly for `isRunning` to become true. Entry
    /// points that fire a shutter right after dismissing a sheet use this so
    /// they do not race the view's own restart.
    func ensureRunning() async {
        guard isConfigured else {
            await prepare()
            return
        }
        if await isSessionRunning() { return }
        await start()
        for _ in 0..<10 {
            if await isSessionRunning() { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Uses the processed uncompressed buffer when available, avoiding a
    /// JPEG/HEIC decode. This is ISP output, not sensor RAW.
    private nonisolated static func decodedCapture(
        from buffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation
    ) -> UIImage? {
        let source = CIImage(cvPixelBuffer: buffer).oriented(orientation)
        guard let cgImage = ImagingColorPipeline.displayImage(source, using: captureContext, wideGamut: true) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private nonisolated static func captureOrientation(from metadata: [String: Any]) -> CGImagePropertyOrientation {
        let raw = (metadata[kCGImagePropertyOrientation as String] as? NSNumber)?.uint32Value
            ?? CGImagePropertyOrientation.right.rawValue
        return CGImagePropertyOrientation(rawValue: raw) ?? .right
    }

    func capture(flashMode overrideFlashMode: AVCaptureDevice.FlashMode? = nil) async throws -> CapturedPhoto {
        guard !isCapturing else { throw CameraIssue.captureFailed }
        isCapturing = true
        defer { isCapturing = false }

        return try await captureOne(flashMode: overrideFlashMode)
    }

    /// Called while the public capture transaction owns `isCapturing`.
    private func captureOne(flashMode overrideFlashMode: AVCaptureDevice.FlashMode?) async throws -> CapturedPhoto {
        #if DEBUG
        if Self.isUITestStub { return Self.stubPhoto() }
        #endif
        // A stopped or interrupted session can silently skip the delegate
        // callback; fail fast instead of locking the shutter forever.
        guard await isSessionRunning() else { throw CameraIssue.captureFailed }

        let resolvedFlashMode: AVCaptureDevice.FlashMode = (cameraPosition == .back && activeInput?.device.hasFlash == true)
            ? (overrideFlashMode ?? flashMode)
            : .off
        let expectsFlash = resolvedFlashMode == .on
            || (resolvedFlashMode == .auto && photoOutput.isFlashScene)
        // Two-tier Zero-ISP RAW capture:
        // 1. Pro iPhones: Apple ProRAW (12-bit linear DNG with clean highlight headroom).
        // 2. Standard & older iPhones with a physical wide sensor: Native 12-bit
        //    Bayer RAW when flash is strictly `.off` and zoom is 1.0x.
        //    AVFoundation REQUIRES `photoQualityPrioritization = .speed` and
        //    `flashMode = .off` for non-ProRAW Bayer RAW — passing `.quality` or
        //    `.auto` flash throws an NSInvalidArgumentException on `sessionQueue`
        //    and stalls the capture continuation forever.
        let useAppleProRAW = isProRAWActive
            && !proModeEnabled
            && !expectsFlash
            && photoOutput.isAppleProRAWEnabled
        // Single-frame 12-bit Bayer RAW on non-Pro iPhones forces `.speed`
        // (no multi-frame alignment/stabilization) and soft single-frame decode,
        // causing indoor motion blur and flat midtones compared to Apple's
        // multi-frame fused capture. Reserve RAW capture exclusively for
        // multi-frame Apple ProRAW on Pro iPhones.
        let canUseBayerRAW = false
        let settings: AVCapturePhotoSettings
        let useBayerRAW: Bool
        if useAppleProRAW,
           let rawFormat = photoOutput.availableRawPhotoPixelFormatTypes.first(where: { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) {
            settings = AVCapturePhotoSettings(rawPixelFormatType: rawFormat)
            useBayerRAW = false
        } else if canUseBayerRAW,
                  let bayerFormat = photoOutput.availableRawPhotoPixelFormatTypes.first(where: { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) {
            settings = AVCapturePhotoSettings(rawPixelFormatType: bayerFormat)
            useBayerRAW = true
        } else {
            settings = AVCapturePhotoSettings()
            useBayerRAW = false
        }
        if !useBayerRAW, cameraPosition == .back, let device = activeInput?.device, device.hasFlash {
            settings.flashMode = resolvedFlashMode
        }
        if useBayerRAW {
            settings.photoQualityPrioritization = .speed
        } else {
            settings.photoQualityPrioritization = Self.qualityPrioritization(manualExposure: proModeEnabled,
                                                                             hardwareFlash: expectsFlash,
                                                                             fastCapture: !useAppleProRAW)
        }

        var flashLimitApplied = false
        var requestedMaxSeconds: Double? = nil
        var flashLimitedDevice: AVCaptureDevice?
        let targetMaxShutter = CMTime(value: 1, timescale: 45)
        // `activeMaxExposureDuration` is sticky hardware state. Restore it on
        // every exit path: the old inline restore was skipped when
        // `requestPhoto` timed out, was cancelled, or threw, leaving the camera
        // permanently capped at 1/45 s and every later frame underexposed.
        defer {
            if let flashLimitedDevice {
                do {
                    try flashLimitedDevice.lockForConfiguration()
                    flashLimitedDevice.activeMaxExposureDuration = .invalid
                    flashLimitedDevice.unlockForConfiguration()
                } catch { }
            }
        }

        if expectsFlash, !proModeEnabled, let device = activeInput?.device,
           device.isExposureModeSupported(.continuousAutoExposure) {
            do {
                try device.lockForConfiguration()
                if let limit = Self.flashExposureLimit(
                    formatMax: device.activeFormat.maxExposureDuration,
                    target: targetMaxShutter
                ) {
                    device.activeMaxExposureDuration = limit
                    flashLimitApplied = true
                    flashLimitedDevice = device
                    requestedMaxSeconds = CMTimeGetSeconds(limit)
                }
                device.unlockForConfiguration()
            } catch { }
        }

        try Task.checkCancellation()
        // If tap-to-focus or continuous AF is actively driving the lens, give
        // it a brief window to settle so the shutter does not fire mid-sweep.
        await waitForFocusToSettle(device: activeInput?.device)
        try Task.checkCancellation()
        let collectDiagnostics = OriginalFrameArchive.isEnabled
        let before = collectDiagnostics ? await exposureState() : nil
        var result = try await requestPhoto(settings)
        let after = collectDiagnostics ? await exposureState() : nil

        if collectDiagnostics {
            let actual = result.originalData.flatMap(OriginalFrameExposure.read)
            let honored = actual.flatMap { exposure in
                exposure.shutterSeconds.flatMap { shutter in
                    requestedMaxSeconds.map { shutter <= ($0 * 1.08) }
                }
            }
            let prioritizationName: String = switch settings.photoQualityPrioritization {
            case .speed: "speed"
            case .balanced: "balanced"
            default: "quality"
            }
            result.diagnostics = CaptureExposureDiagnostics(
                policyRevision: CaptureExposureDiagnostics.policyRevision,
                appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
                appBuild: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown",
                requestedFlash: ShootingIdentity.flashToken(settings.flashMode),
                prioritization: prioritizationName,
                manualExposure: proModeEnabled, flashLimitApplied: flashLimitApplied, requestedMaximumSeconds: requestedMaxSeconds,
                before: before, after: after,
                exposureStrategy: proModeEnabled ? "user-manual" : (flashLimitApplied ? "flash-clamped-auto" : "system-auto"),
                requestedISO: proModeEnabled ? manualISO : nil, actualExposure: actual,
                requestedShutterHonored: honored)
        }
        return result
    }

    private func requestPhoto(_ settings: AVCapturePhotoSettings) async throws -> CapturedPhoto {

        return try await withCheckedThrowingContinuation { continuation in
            captureContinuation = continuation
            captureCompletion = PhotoCaptureCompletion()
            captureRequestID = settings.uniqueID
            captureWatchdog?.cancel()
            captureWatchdog = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled, let self, self.captureRequestID == settings.uniqueID else { return }
                self.finishCapture(.failure(CameraIssue.captureFailed))
            }
            let rotationAngle = captureRotationAngle()
            sessionQueue.async { [photoOutput] in
                if let connection = photoOutput.connection(with: .video),
                   connection.isVideoRotationAngleSupported(rotationAngle) {
                    connection.videoRotationAngle = rotationAngle
                }
                if #available(iOS 18.0, *), photoOutput.isShutterSoundSuppressionSupported {
                    settings.isShutterSoundSuppressionEnabled = true
                } else if self.videoRecorder.isRecording {
                    self.videoRecorder.suppressAudio(for: 0.25)
                }
                photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    private func finishCapture(_ result: Result<CapturedPhoto, Error>) {
        captureWatchdog?.cancel()
        captureWatchdog = nil
        captureRequestID = nil
        captureCompletion = PhotoCaptureCompletion()
        let pending = captureContinuation
        captureContinuation = nil
        pending?.resume(with: result)
    }

    /// Reads `session.isRunning` off the session queue.
    private func isSessionRunning() async -> Bool {
        #if DEBUG
        if Self.isUITestStub { return true }
        #endif
        return await withCheckedContinuation { continuation in
            sessionQueue.async { [session] in
                continuation.resume(returning: session.isRunning)
            }
        }
    }

    func captureSequence(flashModes: [AVCaptureDevice.FlashMode?]) async throws -> [(offset: Int, photo: CapturedPhoto)] {
        #if DEBUG
        if Self.isUITestStub {
            return flashModes.enumerated().map { ($0.offset, Self.stubPhoto()) }
        }
        #endif
        guard flashModes.count > 1 else {
            return [(0, try await capture(flashMode: flashModes.first ?? nil))]
        }
        guard !isCapturing else { throw CameraIssue.captureFailed }
        isCapturing = true
        defer { isCapturing = false }
        guard await isSessionRunning() else { throw CameraIssue.captureFailed }

        // Complete each ambient/flash member before requesting the next one;
        // the hardware flash sequence must finish before metering another frame.
        if flashModes.contains(where: { $0 == .on }) {
            var completed: [(offset: Int, photo: CapturedPhoto)] = []
            var lastError: Error = CameraIssue.captureFailed
            for (index, mode) in flashModes.enumerated() {
                try Task.checkCancellation()
                if index > 0 { try await Task.sleep(for: .milliseconds(380)) }
                do {
                    completed.append((index, try await captureOne(flashMode: mode)))
                } catch is CancellationError {
                    throw CancellationError()
                } catch { lastError = error }
            }
            guard !completed.isEmpty else { throw lastError }
            return completed
        }

        let settings: [AVCapturePhotoSettings] = flashModes.map { mode in
            let setting = AVCapturePhotoSettings()
            if cameraPosition == .back, let device = activeInput?.device, device.hasFlash, let mode {
                setting.flashMode = mode
            }
            setting.photoQualityPrioritization = Self.qualityPrioritization(manualExposure: proModeEnabled)
            return setting
        }
        sequenceIDs = settings.map(\.uniqueID)
        sequenceResults = [:]
        sequencePending = Set(sequenceIDs)
        sequenceLastError = nil

        return try await withCheckedThrowingContinuation { continuation in
            sequenceContinuation = continuation
            captureWatchdog?.cancel()
            captureWatchdog = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled, let self, self.sequenceContinuation != nil else { return }
                self.finishSequenceWithAvailableFrames()
            }
            let rotationAngle = captureRotationAngle()
            sessionQueue.async { [photoOutput] in
                if let connection = photoOutput.connection(with: .video),
                   connection.isVideoRotationAngleSupported(rotationAngle) {
                    connection.videoRotationAngle = rotationAngle
                }
                var delay = 0.0
                for (index, setting) in settings.enumerated() {
                    if index > 0 {
                        let previous = flashModes[index - 1]
                        let current = flashModes[index]
                        // Only flash needs a recharge window. AVFoundation can
                        // queue ambient exposures immediately and pace hardware.
                        if previous == .on || current == .on {
                            delay += 0.38
                        }
                    }
                    let when = DispatchTime.now() + delay
                    self.sessionQueue.asyncAfter(deadline: when) {
                        if #available(iOS 18.0, *), photoOutput.isShutterSoundSuppressionSupported {
                            setting.isShutterSoundSuppressionEnabled = true
                        }
                        photoOutput.capturePhoto(with: setting, delegate: self)
                    }
                }
            }
        }
    }

    /// Salvages whatever frames already arrived instead of discarding the whole
    /// burst when one exposure fails.
    private func finishSequenceWithAvailableFrames() {
        let ordered = sequenceIDs.enumerated().compactMap { offset, id in
            sequenceResults[id].map { (offset: offset, photo: $0) }
        }
        if ordered.isEmpty {
            finishSequence(.failure(sequenceLastError ?? CameraIssue.captureFailed))
        } else {
            finishSequence(.success(ordered))
        }
    }

    private func finishSequence(_ result: Result<[(offset: Int, photo: CapturedPhoto)], Error>) {
        captureWatchdog?.cancel()
        captureWatchdog = nil
        sequenceIDs = []
        sequenceResults = [:]
        sequencePending = []
        sequenceLastError = nil
        let pending = sequenceContinuation
        sequenceContinuation = nil
        pending?.resume(with: result)
    }

    func recordMoment(duration: Duration = .seconds(2)) async throws -> URL {
        guard !isCapturing, !movieOutput.isRecording else { throw CameraIssue.captureFailed }
        isCapturing = true
        defer { isCapturing = false }

        await addMomentAudioIfAuthorized()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PocketMoment-\(UUID().uuidString)")
            .appendingPathExtension("mov")
        let durationComponents = duration.components
        let delaySeconds = max(
            Double(durationComponents.seconds)
                + Double(durationComponents.attoseconds) / 1_000_000_000_000_000_000,
            0
        )

        return try await withCheckedThrowingContinuation { continuation in
            movieContinuation = continuation
            movieCaptureWatchdog?.cancel()
            movieCaptureWatchdog = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled, let self, let pending = movieContinuation else { return }
                movieContinuation = nil
                movieCaptureWatchdog = nil
                sessionQueue.async { [movieOutput] in
                    if movieOutput.isRecording { movieOutput.stopRecording() }
                }
                pending.resume(throwing: CameraIssue.captureFailed)
                await releaseMomentAudioIfNeeded()
            }
            sessionQueue.async { [movieOutput, sessionQueue] in
                movieOutput.startRecording(to: url, recordingDelegate: self)
                sessionQueue.asyncAfter(deadline: .now() + delaySeconds) {
                    if movieOutput.isRecording { movieOutput.stopRecording() }
                }
            }
        }
    }

    func switchCamera() async {
        let newPosition: AVCaptureDevice.Position = cameraPosition == .back ? .front : .back
        let result: AVCaptureDeviceInput? = await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self, session, photoOutput] in
                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                            for: .video,
                                                            position: newPosition),
                      let newInput = try? AVCaptureDeviceInput(device: device) else {
                    continuation.resume(returning: nil)
                    return
                }

                // Read the session's inputs, not a value captured before the
                // await: two quick taps used to remove an already-removed input
                // and then add a second video input, leaving the session black.
                let previousInputs = session.inputs.compactMap { $0 as? AVCaptureDeviceInput }
                    .filter { $0.device.hasMediaType(.video) }
                session.beginConfiguration()
                defer { session.commitConfiguration() }
                for input in previousInputs { session.removeInput(input) }
                guard session.canAddInput(newInput) else {
                    for input in previousInputs where session.canAddInput(input) {
                        session.addInput(input)
                    }
                    continuation.resume(returning: nil)
                    return
                }
                session.addInput(newInput)
                let supportsProRAW = photoOutput.isAppleProRAWSupported
                photoOutput.isAppleProRAWEnabled = supportsProRAW
                Task { @MainActor in self?.isProRAWSupported = supportsProRAW }
                continuation.resume(returning: newInput)
            }
        }

        if let result {
            activeInput = result
            cameraPosition = newPosition
            previewPipeline.update(cameraPosition: newPosition)
            selectedLens = .wide
            zoomFactor = 1
            exposureBias = 0
            isAEAFlocked = false
            proModeEnabled = false
            refreshCapabilities()
        }
    }

    func switchLens(to lens: CameraLens) async {
        guard cameraPosition == .back, availableLenses.contains(lens) else { return }

        // Use dedicated physical telephoto if present; otherwise use the main
        // wide sensor with optical-quality 2× / 3× sensor crop zoom.
        let dedicatedDevice: AVCaptureDevice? = {
            if lens == .telephoto {
                return AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
            }
            return AVCaptureDevice.default(lens.deviceType, for: .video, position: .back)
        }()
        let targetDevice = dedicatedDevice ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        let targetZoom: CGFloat = (lens == .telephoto && dedicatedDevice != nil) ? 1 : lens.fallbackZoomFactor

        guard let targetDevice else { return }

        // Same lens tapped after pinching (e.g. at 1.5× tapping 1×): reset to nominal zoom.
        if lens == selectedLens && activeInput?.device.uniqueID == targetDevice.uniqueID {
            if abs(zoomFactor - targetZoom) > 0.01 {
                applyZoomFactor(targetZoom)
            }
            return
        }

        // Fast path: already on the target physical sensor (e.g. 1× ↔ 2× ↔ 3× on dual-cam iPhones)
        if activeInput?.device.uniqueID == targetDevice.uniqueID {
            selectedLens = lens
            applyZoomFactor(targetZoom)
            return
        }

        let result = await replaceInput(device: targetDevice, position: .back)
        if let result {
            activeInput = result
            previewPipeline.update(cameraPosition: .back)
            selectedLens = lens
            exposureBias = 0
            isAEAFlocked = false
            proModeEnabled = false
            refreshCapabilities()
            applyZoomFactor(targetZoom)
        }
    }

    private func applyZoomFactor(_ target: CGFloat) {
        guard let device = activeInput?.device else { return }
        let clamped = min(max(target, 1), min(device.activeFormat.videoMaxZoomFactor, 5))
        zoomFactor = clamped
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func focus(at point: CGPoint) {
        guard !isCapturing else { return }
        guard let device = activeInput?.device else { return }
        isAEAFlocked = false
        let keepManualExposure = proModeEnabled
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported,
                   device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = point
                    device.focusMode = .autoFocus
                }
                // Re-enable subject-area monitoring so moving the camera or
                // changing shooting distance automatically returns to
                // continuous AF instead of staying locked on the tapped plane.
                device.isSubjectAreaChangeMonitoringEnabled = true
                // Do not move the exposure point with focus. Tapping a dark
                // subject under the reticle used to re-meter for it and blow
                // out the rest of the scene; matrix AE protects highlights.
                if !keepManualExposure,
                   device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    private func resetFocusToContinuous() {
        guard !isCapturing, !isAEAFlocked else { return }
        guard let device = activeInput?.device else { return }
        let keepManualExposure = proModeEnabled
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
                }
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if !keepManualExposure,
                   device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch { }
        }
    }

    /// Waits briefly when the lens motor is mid-focus (e.g. immediately after
    /// tap-to-focus or raising the phone). Already-focused frames return in 0 ms.
    private func waitForFocusToSettle(device: AVCaptureDevice?, timeoutMs: Int = 300) async {
        guard let device else { return }
        let deadline = ContinuousClock.now + .milliseconds(timeoutMs)
        while ContinuousClock.now < deadline {
            let adjusting = await withCheckedContinuation { continuation in
                sessionQueue.async {
                    continuation.resume(returning: device.isAdjustingFocus)
                }
            }
            if !adjusting { return }
            try? await Task.sleep(for: .milliseconds(30))
        }
    }

    func lockFocusAndExposure(at point: CGPoint) {
        guard !isCapturing else { return }
        guard let device = activeInput?.device else { return }
        isAEAFlocked = true
        let keepManualExposure = proModeEnabled
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported,
                   device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = point
                    device.focusMode = .autoFocus
                }
                if !keepManualExposure {
                    if device.isExposurePointOfInterestSupported,
                       device.isExposureModeSupported(.autoExpose) {
                        device.exposurePointOfInterest = point
                        device.exposureMode = .autoExpose
                    } else if device.isExposureModeSupported(.locked) {
                        device.exposureMode = .locked
                    }
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    private var isAutoSwitchingLensFromZoom = false

    func adjustZoom(by scale: CGFloat) {
        guard let device = activeInput?.device else { return }
        let maximum = min(device.activeFormat.videoMaxZoomFactor, 5)
        let target = min(max(zoomFactor * scale, 1), maximum)

        // When pinching in past ~1× from the 0.5× ultra-wide lens, hand off to
        // the sharper 48MP main wide sensor instead of digitally cropping the
        // 12MP f/2.2 ultra-wide lens to 35–50mm.
        if selectedLens == .ultraWide,
           target >= 1.95,
           availableLenses.contains(.wide),
           !isAutoSwitchingLensFromZoom {
            isAutoSwitchingLensFromZoom = true
            let wideZoom = max(1, target / 2.0)
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.switchLens(to: .wide)
                self.applyZoomFactor(wideZoom)
                self.isAutoSwitchingLensFromZoom = false
            }
            return
        }

        zoomFactor = target
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = target
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setExposureBias(_ value: Float) {
        guard let device = activeInput?.device else { return }
        let target = min(max(value, device.minExposureTargetBias), device.maxExposureTargetBias)
        exposureBias = target
        highlightExposure = HighlightExposureState()
        lastAppliedAutoBias = 0
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(target)
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setProMode(_ enabled: Bool) {
        proModeEnabled = enabled
        highlightExposure = HighlightExposureState()
        lastAppliedAutoBias = 0
        guard let device = activeInput?.device else { return }
        let requestedISO = manualISO
        let requestedShutter = shutterSeconds
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(min(max(0, device.minExposureTargetBias), device.maxExposureTargetBias))
                if enabled, device.isExposureModeSupported(.custom) {
                    let iso = min(max(requestedISO, device.activeFormat.minISO), device.activeFormat.maxISO)
                    let duration = self.clampedDuration(seconds: requestedShutter, device: device)
                    device.setExposureModeCustom(duration: duration, iso: iso)
                } else if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setManualISO(_ value: Float) {
        manualISO = value
        applyManualExposure()
    }

    func setShutterSeconds(_ value: Double) {
        shutterSeconds = value
        applyManualExposure()
    }

    func setWhiteBalanceKelvin(_ value: Float) {
        whiteBalanceKelvin = value
        guard let device = activeInput?.device else { return }
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                guard device.isWhiteBalanceModeSupported(.locked) else {
                    device.unlockForConfiguration()
                    return
                }
                let temperature = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                    temperature: value,
                    tint: 0
                )
                var gains = device.deviceWhiteBalanceGains(for: temperature)
                gains.redGain = min(max(gains.redGain, 1), device.maxWhiteBalanceGain)
                gains.greenGain = min(max(gains.greenGain, 1), device.maxWhiteBalanceGain)
                gains.blueGain = min(max(gains.blueGain, 1), device.maxWhiteBalanceGain)
                device.setWhiteBalanceModeLocked(with: gains)
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func setAutoWhiteBalance() {
        guard let device = activeInput?.device else { return }
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
                device.unlockForConfiguration()
            } catch { }
        }
    }

    func save(
        _ image: UIImage,
        capturedAt: Date = .now,
        metadata: PhotoFrameMetadata? = nil,
        look: CCDLook? = nil,
        recipeName: String? = nil
    ) async -> Bool {
        await Self.saveToLibrary(
            image,
            capturedAt: capturedAt,
            metadata: metadata,
            location: LocationTagger.shared.captureLocation(),
            look: look,
            recipeName: recipeName
        )
    }

    nonisolated static func photoCaption(look: CCDLook?, recipeName: String?) -> String? {
        guard let look else { return nil }
        let body = "\(look.badgeCode) · \(String(localized: look.personality))"
        if let recipe = recipeName?.trimmingCharacters(in: .whitespacesAndNewlines), !recipe.isEmpty {
            return "Aurel / \(body) / \(recipe)"
        }
        return "Aurel / \(body)"
    }

    static func saveToLibrary(
        _ image: UIImage,
        capturedAt: Date,
        metadata: PhotoFrameMetadata? = nil,
        location: CLLocation? = nil,
        look: CCDLook? = nil,
        recipeName: String? = nil
    ) async -> Bool {
        var outcome = "failed"
        var reason = "write"
        defer {
            var params: [String: String] = [
                "destination": "photos", "media": "photo", "outcome": outcome, "reason": reason,
            ]
            if let look { params["look"] = look.badgeCode }
            TelemetryService.send("saveResult", parameters: params)
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            reason = "permission"
            return false
        }
        let caption = Self.photoCaption(look: look, recipeName: recipeName)
        let encoded = await Task.detached(priority: .userInitiated) { [image] in
            Self.encodedPhoto(
                image,
                capturedAt: capturedAt,
                location: location,
                exifData: metadata?.exif,
                tiffData: metadata?.tiff,
                sourceGpsData: metadata?.gps,
                caption: caption
            )
        }.value
        guard let encoded else {
            reason = "encode"
            return false
        }
        let fileExtension = encoded.type == .heic ? "heic" : "jpg"
        let filename = PhotoExportNaming.filename(date: capturedAt, look: look, fileExtension: fileExtension)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.creationDate = capturedAt
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = encoded.type.identifier
                options.originalFilename = filename
                request.addResource(with: .photo, data: encoded.data, options: options)
            }
            outcome = "success"
            reason = "none"
            return true
        } catch {
            return false
        }
    }

    /// Encodes the finished photo once, preferring high-quality JPEG (0.95) for
    /// universal Display P3 compatibility and falling back to HEIC (0.92). The
    /// capture-time metadata goes in either way.
    nonisolated static func encodedPhoto(
        _ image: UIImage,
        capturedAt: Date,
        location: CLLocation?,
        exifData: Data?,
        tiffData: Data?,
        sourceGpsData: Data?,
        caption: String? = nil
    ) -> (data: Data, type: UTType)? {
        guard let image = ImagingColorPipeline.exportImage(image),
              let cgImage = image.cgImage else { return nil }
        let base = photoProperties(
            image: image, cgImage: cgImage, capturedAt: capturedAt,
            location: location, exifData: exifData, tiffData: tiffData,
            sourceGpsData: sourceGpsData, caption: caption
        )
        for (type, quality) in [(UTType.jpeg, 0.95), (UTType.heic, 0.92)] {
            let buffer = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                buffer, type.identifier as CFString, 1, nil
            ) else { continue }
            var properties = base
            properties[kCGImageDestinationLossyCompressionQuality] = quality
            CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
            if CGImageDestinationFinalize(destination) { return (buffer as Data, type) }
        }
        return nil
    }

    nonisolated static func photoProperties(
        image: UIImage,
        cgImage: CGImage,
        capturedAt: Date,
        location: CLLocation?,
        exifData: Data?,
        tiffData: Data?,
        sourceGpsData: Data?,
        caption: String? = nil
    ) -> [CFString: Any] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        let timestamp = formatter.string(from: capturedAt)
        var exifProperties = propertyListDictionary(exifData) ?? [:]
        exifProperties[kCGImagePropertyExifDateTimeOriginal as String] = timestamp
        exifProperties[kCGImagePropertyExifDateTimeDigitized as String] = timestamp
        exifProperties[kCGImagePropertyExifPixelXDimension as String] = cgImage.width
        exifProperties[kCGImagePropertyExifPixelYDimension as String] = cgImage.height
        // EXIF ColorSpace = 1 means strictly sRGB; wide-gamut Display P3 images must declare
        // 65535 (Uncalibrated) so viewers honour the embedded Display P3 ICC profile.
        let isWideGamut = cgImage.colorSpace?.name == CGColorSpace.displayP3
        exifProperties[kCGImagePropertyExifColorSpace as String] = isWideGamut ? 65535 : 1
        if let caption {
            exifProperties[kCGImagePropertyExifUserComment as String] = caption
        }

        var properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: exifProperties,
            kCGImagePropertyOrientation: exifOrientation(image.imageOrientation),
            kCGImageDestinationLossyCompressionQuality: 0.95
        ]
        var tiff = propertyListDictionary(tiffData) ?? [:]
        tiff[kCGImagePropertyTIFFOrientation as String] = exifOrientation(image.imageOrientation)
        tiff[kCGImagePropertyTIFFDateTime as String] = timestamp
        if let caption {
            tiff[kCGImagePropertyTIFFImageDescription as String] = caption
            properties[kCGImagePropertyIPTCDictionary] = [
                kCGImagePropertyIPTCCaptionAbstract: caption
            ]
        }
        properties[kCGImagePropertyTIFFDictionary] = tiff
        if let location {
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
            let parts = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: location.timestamp)
            let gps: [CFString: Any] = [
                kCGImagePropertyGPSLatitude: abs(location.coordinate.latitude),
                kCGImagePropertyGPSLatitudeRef: location.coordinate.latitude >= 0 ? "N" : "S",
                kCGImagePropertyGPSLongitude: abs(location.coordinate.longitude),
                kCGImagePropertyGPSLongitudeRef: location.coordinate.longitude >= 0 ? "E" : "W",
                kCGImagePropertyGPSAltitude: location.altitude,
                kCGImagePropertyGPSAltitudeRef: location.altitude < 0 ? 1 : 0,
                kCGImagePropertyGPSDateStamp: String(
                    format: "%04d:%02d:%02d",
                    parts.year ?? 0, parts.month ?? 0, parts.day ?? 0
                ),
                kCGImagePropertyGPSTimeStamp: String(
                    format: "%02d:%02d:%02d",
                    parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0
                )
            ]
            properties[kCGImagePropertyGPSDictionary] = gps
        } else if let sourceGps = propertyListDictionary(sourceGpsData) {
            properties[kCGImagePropertyGPSDictionary] = sourceGps
        }
        return properties
    }

    private nonisolated static func propertyListDictionary(_ data: Data?) -> [String: Any]? {
        guard
            let data,
            let value = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
            let dictionary = value as? [String: Any]
        else { return nil }
        return dictionary
    }

    private nonisolated static func exifOrientation(_ orientation: UIImage.Orientation) -> Int {
        switch orientation {
        case .up: 1
        case .down: 3
        case .left: 8
        case .right: 6
        case .upMirrored: 2
        case .downMirrored: 4
        case .leftMirrored: 5
        case .rightMirrored: 7
        @unknown default: 1
        }
    }

    func saveVideo(at url: URL, capturedAt: Date = .now) async -> Bool {
        var outcome = "failed"
        var reason = "write"
        defer {
            TelemetryService.send("saveResult", parameters: [
                "destination": "photos", "media": "video", "outcome": outcome, "reason": reason,
            ])
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            reason = "permission"
            return false
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                request?.creationDate = capturedAt
            }
            outcome = "success"
            reason = "none"
            return true
        } catch {
            return false
        }
    }

    func saveLivePhoto(
        image: UIImage,
        videoURL: URL,
        capturedAt: Date = .now,
        metadata: PhotoFrameMetadata? = nil,
        look: CCDLook? = nil,
        recipeName: String? = nil,
        stillImageTime: TimeInterval = 0.45
    ) async -> Bool {
        let location = LocationTagger.shared.captureLocation()
        return await Self.saveLivePhotoToLibrary(
            image: image,
            videoURL: videoURL,
            capturedAt: capturedAt,
            location: location,
            metadata: metadata,
            look: look,
            recipeName: recipeName,
            stillImageTime: stillImageTime
        )
    }

    static func saveLivePhotoToLibrary(
        image: UIImage,
        videoURL: URL,
        capturedAt: Date = .now,
        location: CLLocation? = nil,
        metadata: PhotoFrameMetadata? = nil,
        look: CCDLook? = nil,
        recipeName: String? = nil,
        stillImageTime: TimeInterval = 0.45
    ) async -> Bool {
        var outcome = "failed"
        var reason = "write"
        defer {
            var params: [String: String] = [
                "destination": "photos", "media": "livePhoto", "outcome": outcome, "reason": reason,
            ]
            if let look { params["look"] = look.badgeCode }
            TelemetryService.send("saveResult", parameters: params)
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            reason = "permission"
            return false
        }
        do {
            let caption = Self.photoCaption(look: look, recipeName: recipeName)
            let resources = try await LivePhotoResourceBuilder.make(
                image: image,
                videoURL: videoURL,
                capturedAt: capturedAt,
                location: location,
                metadata: metadata,
                stillImageTime: stillImageTime,
                caption: caption
            )
            defer {
                try? FileManager.default.removeItem(at: resources.photoURL)
                try? FileManager.default.removeItem(at: resources.videoURL)
            }
            let photoFilename = PhotoExportNaming.filename(date: capturedAt, look: look, fileExtension: "jpg")
            let videoFilename = PhotoExportNaming.filename(date: capturedAt, look: look, fileExtension: "mov")
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.creationDate = capturedAt
                if let location {
                    request.location = location
                }
                let photoOptions = PHAssetResourceCreationOptions()
                photoOptions.originalFilename = photoFilename
                let videoOptions = PHAssetResourceCreationOptions()
                videoOptions.originalFilename = videoFilename
                request.addResource(with: .photo, fileURL: resources.photoURL, options: photoOptions)
                request.addResource(with: .pairedVideo, fileURL: resources.videoURL, options: videoOptions)
            }
            outcome = "success"
            reason = "none"
            return true
        } catch {
            return false
        }
    }

    private func addMomentAudioIfAuthorized() async {
        let authorized: Bool
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: authorized = true
        case .notDetermined: authorized = await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted: authorized = false
        @unknown default: authorized = false
        }
        guard authorized, activeAudioInput == nil else { return }

        let input: AVCaptureDeviceInput? = await withCheckedContinuation { continuation in
            sessionQueue.async { [session] in
                // Recording needs a category that allows input; the shutter-sound engine
                // otherwise leaves the shared session on .ambient. Run on sessionQueue
                // so AVAudioSession activation never blocks the main thread.
                let audioSession = AVAudioSession.sharedInstance()
                try? audioSession.setCategory(
                    .playAndRecord, mode: .videoRecording,
                    options: [.allowBluetoothHFP, .defaultToSpeaker, .mixWithOthers]
                )
                try? audioSession.setActive(true)

                guard let device = AVCaptureDevice.default(for: .audio),
                      let input = try? AVCaptureDeviceInput(device: device),
                      session.canAddInput(input) else {
                    try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
                    try? audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                    continuation.resume(returning: nil)
                    return
                }
                session.beginConfiguration()
                session.addInput(input)
                session.commitConfiguration()
                continuation.resume(returning: input)
            }
        }
        activeAudioInput = input
    }

    private func requestCameraAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            TelemetryService.send("cameraPermission", parameters: ["status": granted ? "authorized" : "denied"])
            return granted
        case .denied, .restricted: return false
        @unknown default: return false
        }
    }

    private func observeSessionEventsIfNeeded() {
        guard sessionObservers.isEmpty else { return }
        let center = NotificationCenter.default
        sessionObservers.append(center.addObserver(
            forName: AVCaptureSession.wasInterruptedNotification,
            object: session,
            queue: nil
        ) { [weak self] notification in
            let rawReason = notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
            Task { @MainActor in
                // Suppress transient background-pause banner so the iOS App Switcher snapshot stays clean.
                if rawReason == AVCaptureSession.InterruptionReason.videoDeviceNotAvailableInBackground.rawValue {
                    self?.interruptionMessage = nil
                    return
                }
                self?.interruptionMessage = rawReason == AVCaptureSession.InterruptionReason.videoDeviceInUseByAnotherClient.rawValue
                    ? "Camera is being used by another app."
                    : "Camera paused by the system."
            }
        })
        sessionObservers.append(center.addObserver(
            forName: AVCaptureSession.interruptionEndedNotification,
            object: session,
            queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.interruptionMessage = nil
                await self?.start()
            }
        })
        sessionObservers.append(center.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification,
            object: session,
            queue: nil
        ) { [weak self] notification in
            let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
            let errorCode = error.map { String($0.code.rawValue) } ?? "unknown"
            Task { @MainActor in
                guard let self else { return }
                TelemetryService.send("cameraUnavailable", parameters: [
                    "stage": "runtimeError",
                    "error_code": errorCode,
                    "app_state": UIApplication.shared.applicationState == .active ? "active" : "background",
                ])
                if error?.code == .mediaServicesWereReset {
                    self.interruptionMessage = "Restarting camera…"
                    await self.rebuildSession()
                    await self.prepare()
                    self.interruptionMessage = nil
                } else if UIApplication.shared.applicationState == .active {
                    // Auto-recover from transient iOS 18 runtime errors when foregrounded.
                    await self.start()
                } else {
                    self.interruptionMessage = "Camera stopped unexpectedly."
                }
            }
        })
        sessionObservers.append(center.addObserver(
            forName: AVCaptureDevice.subjectAreaDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let changedDeviceID = (notification.object as? AVCaptureDevice)?.uniqueID
            Task { @MainActor in
                guard let self,
                      let currentID = self.activeInput?.device.uniqueID,
                      changedDeviceID == nil || changedDeviceID == currentID else { return }
                self.resetFocusToContinuous()
            }
        })
    }

    /// Rebuilds inputs/outputs after `mediaServicesWereReset`; merely calling
    /// `startRunning()` leaves the session permanently dead.
    private func rebuildSession() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            sessionQueue.async { [session] in
                if session.isRunning { session.stopRunning() }
                session.beginConfiguration()
                for input in session.inputs { session.removeInput(input) }
                for output in session.outputs { session.removeOutput(output) }
                session.commitConfiguration()
                continuation.resume()
            }
        }
        if sequenceContinuation != nil {
            finishSequence(.failure(CameraIssue.captureFailed))
        } else {
            finishCapture(.failure(CameraIssue.captureFailed))
        }
        activeInput = nil
        activeAudioInput = nil
        isConfigured = false
        cameraPosition = .back
        proModeEnabled = false
        zoomFactor = 1
        exposureBias = 0
        availableLenses = [.wide]
        selectedLens = .wide
    }

    /// Removes the microphone input added for a Pocket Moment and releases the
    /// shared audio session so other apps and the system indicator return to normal.
    private func releaseMomentAudioIfNeeded() async {
        guard let audioInput = activeAudioInput else { return }
        activeAudioInput = nil
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            sessionQueue.async { [session] in
                session.beginConfiguration()
                if session.inputs.contains(where: { $0 === audioInput }) {
                    session.removeInput(audioInput)
                }
                session.commitConfiguration()
                let audioSession = AVAudioSession.sharedInstance()
                try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
                // Returning to `.ambient` matters: the shutter-sound engine keeps
                // running and would otherwise stay on the recording route, ducking
                // other apps and changing how the shutter sounds.
                try? audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                continuation.resume()
            }
        }
    }

    nonisolated static func qualityPrioritization(
        manualExposure: Bool,
        hardwareFlash: Bool = false,
        fastCapture: Bool = false
    ) -> AVCapturePhotoOutput.QualityPrioritization {
        // Non-Pro standard captures lock to `.balanced` multi-frame fusion for
        // crisp zero-blur detail, full 255 highlight headroom, and clean low-light
        // shadows; Pro iPhones use 12-bit Apple ProRAW. Manual exposure & flash
        // keep `.speed` so custom shutter/ISO and flash sync are honored.
        if manualExposure || hardwareFlash { return .speed }
        return fastCapture ? .balanced : .quality
    }

    private func exposureState() async -> CaptureExposureDiagnostics.ExposureState? {
        guard let device = activeInput?.device else { return nil }
        return await withCheckedContinuation { continuation in
            sessionQueue.async {
                func seconds(_ time: CMTime) -> Double? {
                    let value = CMTimeGetSeconds(time)
                    return value.isFinite && value > 0 ? value : nil
                }
                continuation.resume(returning: .init(
                    mode: device.exposureMode.rawValue,
                    maximumSeconds: seconds(device.activeMaxExposureDuration),
                    shutterSeconds: seconds(device.exposureDuration), iso: device.iso))
            }
        }
    }

    private func applySceneMetering(_ scene: SceneMetering, deviceID: String) {
        if !scene.histogram.isEmpty {
            LiveHistogramState.shared.update(bins: scene.histogram, highlightClipped: scene.highlightFraction > 0.035)
        }
        guard let device = activeInput?.device, device.uniqueID == deviceID,
              !proModeEnabled, !isCapturing, !movieOutput.isRecording,
              abs(exposureBias) < 0.01 else { return }
        let bias = highlightExposure.update(scene)
        guard abs(bias - lastAppliedAutoBias) > 0.005 else { return }
        lastAppliedAutoBias = bias
        sessionQueue.async {
            guard device.exposureMode == .continuousAutoExposure else { return }
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(min(max(bias, device.minExposureTargetBias), device.maxExposureTargetBias))
                device.unlockForConfiguration()
            } catch { }
        }
    }

    private func refreshCapabilities() {
        highlightExposure = HighlightExposureState()
        lastAppliedAutoBias = 0
        previewPipeline.setMeteringHandler { [weak self] scene, deviceID in
            self?.applySceneMetering(scene, deviceID: deviceID)
        }
        if let device = activeInput?.device {
            previewPipeline.update(device: device)
            sessionQueue.async {
                do {
                    try device.lockForConfiguration()
                    if device.isFocusPointOfInterestSupported {
                        device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5)
                    }
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isSmoothAutoFocusSupported {
                        device.isSmoothAutoFocusEnabled = true
                    }
                    device.isSubjectAreaChangeMonitoringEnabled = true
                    device.setExposureTargetBias(min(max(0, device.minExposureTargetBias), device.maxExposureTargetBias))
                    device.unlockForConfiguration()
                } catch { }
            }
        }
        isFlashAvailable = activeInput?.device.hasFlash == true
        if cameraPosition == .front {
            availableLenses = [.wide]
            return
        }
        var lenses: [CameraLens] = []
        if AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil {
            lenses.append(.ultraWide)
        }
        lenses.append(.wide)
        lenses.append(.twoX)
        lenses.append(.telephoto)
        let teleInfo = Self.detectNativeTelephotoMultiplier()
        hasPhysicalTelephoto = teleInfo.hasPhysical
        nativeTelephotoMultiplier = teleInfo.multiplier
        availableLenses = lenses
    }

    /// Reads the physical optical telephoto factor relative to 1× Wide directly from
    /// Apple's virtual multi-camera switch-over zoom factors (3× on 13–15 Pro,
    /// 4× on 17 Pro/Pro Max, 5× on 15 Pro Max / 16 Pro/Pro Max).
    private static func detectNativeTelephotoMultiplier() -> (hasPhysical: Bool, multiplier: Int) {
        guard AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) != nil else {
            return (false, 3)
        }
        if let triple = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
            let factors = triple.virtualDeviceSwitchOverVideoZoomFactors
            if factors.count >= 2 {
                let wideFactor = factors[0].doubleValue
                let teleFactor = factors[1].doubleValue
                if wideFactor > 0, teleFactor > wideFactor {
                    return (true, max(2, Int((teleFactor / wideFactor).rounded())))
                }
            }
        }
        if let dual = AVCaptureDevice.default(.builtInDualCamera, for: .video, position: .back),
           let first = dual.virtualDeviceSwitchOverVideoZoomFactors.first,
           first.doubleValue >= 2 {
            return (true, Int(first.doubleValue.rounded()))
        }
        return (true, 3)
    }

    private func replaceInput(
        device: AVCaptureDevice?,
        position: AVCaptureDevice.Position
    ) async -> AVCaptureDeviceInput? {
        await withCheckedContinuation { continuation in
            sessionQueue.async { [weak self, session, photoOutput] in
                guard let device,
                      let newInput = try? AVCaptureDeviceInput(device: device) else {
                    continuation.resume(returning: nil)
                    return
                }
                let previousInputs = session.inputs.compactMap { $0 as? AVCaptureDeviceInput }
                    .filter { $0.device.hasMediaType(.video) }
                session.beginConfiguration()
                defer { session.commitConfiguration() }
                for input in previousInputs { session.removeInput(input) }
                guard session.canAddInput(newInput) else {
                    for input in previousInputs where session.canAddInput(input) {
                        session.addInput(input)
                    }
                    continuation.resume(returning: nil)
                    return
                }
                session.addInput(newInput)
                let supportsProRAW = photoOutput.isAppleProRAWSupported
                photoOutput.isAppleProRAWEnabled = supportsProRAW
                Task { @MainActor in self?.isProRAWSupported = supportsProRAW }
                continuation.resume(returning: newInput)
            }
        }
    }

    private func applyManualExposure() {
        guard proModeEnabled, let device = activeInput?.device else { return }
        let iso = manualISO
        let seconds = shutterSeconds
        sessionQueue.async {
            do {
                try device.lockForConfiguration()
                guard device.isExposureModeSupported(.custom) else {
                    device.unlockForConfiguration()
                    return
                }
                let clampedISO = min(max(iso, device.activeFormat.minISO), device.activeFormat.maxISO)
                device.setExposureModeCustom(
                    duration: self.clampedDuration(seconds: seconds, device: device),
                    iso: clampedISO
                )
                device.unlockForConfiguration()
            } catch { }
        }
    }

    /// The flash path caps auto exposure at 1/45 s to protect the tube and
    /// avoid motion smear. Pure so the rule is testable without a device.
    nonisolated static func flashExposureLimit(
        formatMax: CMTime,
        target: CMTime = CMTime(value: 1, timescale: 45)
    ) -> CMTime? {
        formatMax >= target ? target : nil
    }

    /// WYSIWYG RAW decode contract shared between Zero-ISP 12-bit Bayer RAW
    /// and ProRAW so midtone/shadow brightness aligns with the live viewfinder
    /// while keeping local Smart HDR (`localToneMapAmount`) and AI sharpening at zero.
    struct RAWDecodeProfile: Equatable, Sendable {
        let sharpnessAmount: Float
        let luminanceNoiseReductionAmount: Float
        let colorNoiseReductionAmount: Float?
        let boostAmount: Float?
        let boostShadowAmount: Float?
        let localToneMapAmount: Float
    }

    /// Maximum sensor ISO for single-frame non-Pro Bayer RAW. Above this indoor/night
    /// threshold, multi-frame fused capture produces dramatically cleaner shadows and
    /// matches Apple ProRAW on Pro iPhones.
    nonisolated static let bayerRAWMaxISO: Float = 250

    nonisolated static func rawDecodeProfile(isBayerRAW: Bool) -> RAWDecodeProfile {
        if isBayerRAW {
            return RAWDecodeProfile(
                sharpnessAmount: 0.0,
                luminanceNoiseReductionAmount: 0.36,
                colorNoiseReductionAmount: 0.92,
                boostAmount: 0.46,
                boostShadowAmount: 0.08,
                localToneMapAmount: 0.0
            )
        }
        return RAWDecodeProfile(
            sharpnessAmount: 0.14,
            luminanceNoiseReductionAmount: 0.06,
            colorNoiseReductionAmount: nil,
            boostAmount: nil,
            boostShadowAmount: nil,
            localToneMapAmount: 0.55
        )
    }

    /// Decodes Apple ProRAW or Zero-ISP 12-bit Bayer RAW DNG directly into
    /// 16-bit extended-linear RGBAh so highlight headroom (>1.0) and smooth
    /// shadow gradations flow losslessly into `CCDLook.render()` without Apple
    /// Deep Fusion oversharpening.
    nonisolated private static func decodedProRAW(from data: Data, isBayerRAW: Bool = false) -> UIImage? {
        guard let rawFilter = CIRAWFilter(imageData: data, identifierHint: nil) else { return nil }
        let profile = rawDecodeProfile(isBayerRAW: isBayerRAW)
        rawFilter.sharpnessAmount = profile.sharpnessAmount
        rawFilter.luminanceNoiseReductionAmount = profile.luminanceNoiseReductionAmount
        if let colorNR = profile.colorNoiseReductionAmount {
            rawFilter.colorNoiseReductionAmount = colorNR
        }
        if let boost = profile.boostAmount {
            rawFilter.boostAmount = boost
        }
        if let boostShadow = profile.boostShadowAmount {
            rawFilter.boostShadowAmount = boostShadow
        }
        rawFilter.localToneMapAmount = profile.localToneMapAmount
        let constrained = DeviceMemoryTier.isConstrainedMemory
        guard let output = rawFilter.outputImage,
              let cg = captureContext.createCGImage(
                  output,
                  from: output.extent,
                  format: constrained ? .RGBA8 : .RGBAh,
                  colorSpace: constrained ? ImagingColorPipeline.displayP3 : ImagingColorPipeline.working
              ) else {
            return nil
        }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }

    func cancelPendingVideoStart() {
        videoStartCancelled = true
    }

    /// Switches the capture session between `.photo` (full 12MP still pipeline) and
    /// `.hd1920x1080` / `.high` (hardware-stabilized video pipeline) and applies
    /// cinema EIS stabilization when in VIDEO mode.
    func setVideoMode(_ isVideo: Bool, stabilizationEnabled: Bool) {
        sessionQueue.async { [weak self, session, photoOutput, videoOutput, movieOutput] in
            guard let self else { return }
            if self.isVideoSessionActive != isVideo {
                session.beginConfiguration()
                if isVideo {
                    // Disable ProRAW before switching away from `.photo` so Pro iPhones
                    // always allow `.hd1920x1080` hardware EIS video stabilization.
                    photoOutput.isAppleProRAWEnabled = false
                    if session.canSetSessionPreset(.hd1920x1080) {
                        session.sessionPreset = .hd1920x1080
                    } else if session.canSetSessionPreset(.high) {
                        session.sessionPreset = .high
                    }
                    if #available(iOS 26.0, *) {
                        videoOutput.deliversPreviewSizedOutputBuffers = false
                    }
                } else {
                    if session.canSetSessionPreset(.photo) {
                        session.sessionPreset = .photo
                    }
                    if #available(iOS 26.0, *) {
                        videoOutput.deliversPreviewSizedOutputBuffers = true
                    }
                    // Restore ProRAW & quality prioritization when returning to Photo mode on Pro iPhones.
                    photoOutput.maxPhotoQualityPrioritization = .quality
                    let supportsProRAW = photoOutput.isAppleProRAWSupported
                    photoOutput.isAppleProRAWEnabled = supportsProRAW
                    Task { @MainActor in self.isProRAWSupported = supportsProRAW }
                }
                session.commitConfiguration()
                self.isVideoSessionActive = isVideo
            }
            guard let deviceInput = session.inputs.compactMap({ $0 as? AVCaptureDeviceInput }).first(where: { $0.device.hasMediaType(.video) }) else {
                return
            }
            let mode: AVCaptureVideoStabilizationMode = (isVideo && stabilizationEnabled)
                ? Self.bestVideoStabilizationMode(for: deviceInput.device)
                : .off
            for connection in [videoOutput.connection(with: .video), movieOutput.connection(with: .video)].compactMap({ $0 }) {
                if connection.isVideoStabilizationSupported {
                    connection.preferredVideoStabilizationMode = mode
                }
            }
        }
    }

    /// Enables hardware cinema video stabilization (`cinematicExtendedEnhanced` → `cinematicExtended` → `cinematic`)
    /// during VIDEO mode and turns it off in PHOTO mode so still framing stays zero-latency and uncropped.
    func setVideoStabilization(enabled: Bool) {
        setVideoMode(enabled || isVideoSessionActive, stabilizationEnabled: enabled)
    }

    nonisolated private static func bestVideoStabilizationMode(for device: AVCaptureDevice) -> AVCaptureVideoStabilizationMode {
        let format = device.activeFormat
        // Use `.standard` EIS (1-frame low latency) rather than `.cinematic` (~350-500ms lookahead)
        // because our live Metal viewfinder renders directly from `AVCaptureVideoDataOutput`.
        if format.isVideoStabilizationModeSupported(.standard) {
            return .standard
        }
        return .auto
    }

    func startCCDVideoRecording(
        quality: CCDVideoQuality,
        aspectRatio: CaptureAspectRatio,
        dateStamp: Bool,
        lockFrameRate: Bool = true
    ) async -> Bool {
        guard !isRecordingVideo, !isChangingVideoRecording else { return false }
        isChangingVideoRecording = true
        videoStartCancelled = false
        defer { isChangingVideoRecording = false }
        await addMomentAudioIfAuthorized()
        guard !videoStartCancelled, !Task.isCancelled else {
            await releaseMomentAudioIfNeeded()
            return false
        }
        let hasAudio = activeAudioInput != nil
        let lockedFPS = lockFrameRate ? await setCaptureFrameRate(quality.targetFrameRate) : false
        do {
            _ = try videoRecorder.start(
                quality: quality,
                aspectRatio: aspectRatio,
                dateStamp: dateStamp,
                hasAudio: hasAudio,
                hardwareFrameRateLocked: lockedFPS
            )
            previewPipeline.setVideoRecorder(videoRecorder)
            isRecordingVideo = true
            videoRecordingDuration = 0
            let startedAt = Date()
            recordingTimerTask?.cancel()
            recordingTimerTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(200))
                    guard let self, self.isRecordingVideo else { break }
                    self.videoRecordingDuration = Date().timeIntervalSince(startedAt)
                }
            }
            return true
        } catch {
            if lockedFPS {
                _ = await setCaptureFrameRate(nil)
            }
            await releaseMomentAudioIfNeeded()
            return false
        }
    }

    /// Silently records a short Live Photo motion clip in the background without
    /// flipping `isRecordingVideo`, showing any video-recording chrome/timer, or
    /// reconfiguring the AVCaptureSession (zero viewfinder glitch).
    func startSilentLiveClip(
        aspectRatio: CaptureAspectRatio,
        dateStamp: Bool
    ) -> Bool {
        guard !isRecordingVideo, !isCapturingLiveClip, !isChangingVideoRecording else { return false }
        do {
            _ = try videoRecorder.start(
                quality: .hd1080,
                aspectRatio: aspectRatio,
                dateStamp: dateStamp,
                hasAudio: false,
                hardwareFrameRateLocked: false
            )
            previewPipeline.setVideoRecorder(videoRecorder)
            isCapturingLiveClip = true
            return true
        } catch {
            return false
        }
    }

    func stopSilentLiveClip() async -> URL? {
        guard isCapturingLiveClip else { return nil }
        isCapturingLiveClip = false
        previewPipeline.setVideoRecorder(nil)
        return await videoRecorder.stop()
    }

    func stopCCDVideoRecording() async -> URL? {
        guard isRecordingVideo, !isChangingVideoRecording else { return nil }
        isChangingVideoRecording = true
        defer { isChangingVideoRecording = false }
        recordingTimerTask?.cancel()
        recordingTimerTask = nil
        isRecordingVideo = false
        previewPipeline.setVideoRecorder(nil)
        let url = await videoRecorder.stop()
        _ = await setCaptureFrameRate(nil)
        await releaseMomentAudioIfNeeded()
        return url
    }

    /// Locks or resets the active camera device's hardware frame rate (used to shoot
    /// true 24.000 fps cinema cadence instead of dropping frames from a 30 fps stream).
    private func setCaptureFrameRate(_ fps: Int?) async -> Bool {
        guard let device = activeInput?.device else { return false }
        return await withCheckedContinuation { continuation in
            sessionQueue.async {
                do {
                    try device.lockForConfiguration()
                    defer { device.unlockForConfiguration() }
                    if let fps {
                        let target = Double(fps)
                        let supported = device.activeFormat.videoSupportedFrameRateRanges.contains {
                            $0.minFrameRate <= target && $0.maxFrameRate >= target
                        }
                        guard supported else {
                            continuation.resume(returning: false)
                            return
                        }
                        let duration = CMTime(value: 1, timescale: CMTimeScale(fps))
                        device.activeVideoMinFrameDuration = duration
                        device.activeVideoMaxFrameDuration = duration
                        continuation.resume(returning: true)
                    } else {
                        device.activeVideoMinFrameDuration = .invalid
                        device.activeVideoMaxFrameDuration = .invalid
                        continuation.resume(returning: true)
                    }
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    nonisolated private func clampedDuration(seconds: Double, device: AVCaptureDevice) -> CMTime {
        let requested = CMTime(seconds: seconds, preferredTimescale: 1_000_000_000)
        return CMTimeMaximum(device.activeFormat.minExposureDuration,
                             CMTimeMinimum(requested, device.activeFormat.maxExposureDuration))
    }
}

/// Optional location tagging. The switch lives in Camera Setup and only then
/// asks for When-In-Use permission; captures without a fresh fix carry no GPS.
@MainActor
final class LocationTagger: NSObject, CLLocationManagerDelegate {
    static let shared = LocationTagger()
    static let enabledKey = "locationTaggingEnabled"

    private let manager = CLLocationManager()
    private(set) var lastLocation: CLLocation?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        if enabled {
            manager.requestWhenInUseAuthorization()
            manager.startUpdatingLocation()
        } else {
            manager.stopUpdatingLocation()
            lastLocation = nil
        }
    }

    func resumeIfEnabledAndAuthorized() {
        guard isEnabled else { return }
        if manager.authorizationStatus == .authorizedWhenInUse
            || manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }

    /// Never prompts; returns a recent fix only when the user opted in.
    func captureLocation() -> CLLocation? {
        guard isEnabled,
              manager.authorizationStatus == .authorizedWhenInUse
                || manager.authorizationStatus == .authorizedAlways,
              let lastLocation,
              abs(lastLocation.timestamp.timeIntervalSinceNow) < 600 else { return nil }
        return lastLocation
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let location = locations.last else { return }
        Task { @MainActor in self.lastLocation = location }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                if self.isEnabled { self.manager.startUpdatingLocation() }
            default:
                self.manager.stopUpdatingLocation()
                self.lastLocation = nil
                // A denied request must not leave the switch on with no effect.
                UserDefaults.standard.set(false, forKey: Self.enabledKey)
            }
        }
    }
}

enum LivePhotoResourceBuilder {
    struct Resources { let photoURL: URL; let videoURL: URL }

    /// AVAssetReader/Writer objects are deliberately confined to their two
    /// serial media queues and joined before completion. AVFoundation does not
    /// annotate these reference types Sendable, so this holder documents the
    /// bounded executor contract at the GCD bridge.
    private final class MediaBridge: @unchecked Sendable {
        let writer: AVAssetWriter
        let videoInput: AVAssetWriterInput
        let videoOutput: AVAssetReaderTrackOutput
        let audioInput: AVAssetWriterInput?
        let audioOutput: AVAssetReaderTrackOutput?

        init(
            writer: AVAssetWriter,
            videoInput: AVAssetWriterInput,
            videoOutput: AVAssetReaderTrackOutput,
            audioInput: AVAssetWriterInput?,
            audioOutput: AVAssetReaderTrackOutput?
        ) {
            self.writer = writer
            self.videoInput = videoInput
            self.videoOutput = videoOutput
            self.audioInput = audioInput
            self.audioOutput = audioOutput
        }
    }

    static func make(
        image: UIImage,
        videoURL: URL,
        capturedAt: Date = .now,
        location: CLLocation? = nil,
        metadata: PhotoFrameMetadata? = nil,
        stillImageTime: TimeInterval = 0.45,
        caption: String? = nil
    ) async throws -> Resources {
        let identifier = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory
        let photoURL = directory.appendingPathComponent("PocketMoment-\(identifier).jpg")
        let pairedURL = directory.appendingPathComponent("PocketMoment-Live-\(identifier).mov")
        try writeJPEG(image, identifier: identifier, capturedAt: capturedAt, location: location, metadata: metadata, caption: caption, to: photoURL)
        try await writePairedVideo(sourceURL: videoURL, identifier: identifier, stillImageTime: stillImageTime, to: pairedURL)
        return Resources(photoURL: photoURL, videoURL: pairedURL)
    }

    private static func writeJPEG(
        _ image: UIImage,
        identifier: String,
        capturedAt: Date,
        location: CLLocation?,
        metadata: PhotoFrameMetadata?,
        caption: String?,
        to url: URL
    ) throws {
        guard let cgImage = image.cgImage,
              let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.jpeg.identifier as CFString, 1, nil
              ) else { throw CameraIssue.captureFailed }
        var properties = CameraController.photoProperties(
            image: image,
            cgImage: cgImage,
            capturedAt: capturedAt,
            location: location,
            exifData: metadata?.exif,
            tiffData: metadata?.tiff,
            sourceGpsData: metadata?.gps,
            caption: caption
        )
        properties[kCGImagePropertyMakerAppleDictionary] = ["17": identifier]
        properties[kCGImageDestinationLossyCompressionQuality] = 0.94
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CameraIssue.captureFailed }
    }

    private static func writePairedVideo(
        sourceURL: URL,
        identifier: String,
        stillImageTime: TimeInterval,
        to outputURL: URL
    ) async throws {
        let asset = AVURLAsset(url: sourceURL)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw CameraIssue.captureFailed
        }
        let reader = try AVAssetReader(asset: asset)
        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: nil)
        guard reader.canAdd(videoOutput) else { throw CameraIssue.captureFailed }
        reader.add(videoOutput)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        let formatDescription = try await videoTrack.load(.formatDescriptions).first
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: formatDescription)
        videoInput.transform = try await videoTrack.load(.preferredTransform)
        guard writer.canAdd(videoInput) else { throw CameraIssue.captureFailed }
        writer.add(videoInput)

        var audioOutput: AVAssetReaderTrackOutput?
        var audioInput: AVAssetWriterInput?
        if let audioTrack = try await asset.loadTracks(withMediaType: .audio).first {
            let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
            let audioFormat = try await audioTrack.load(.formatDescriptions).first
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: audioFormat)
            if reader.canAdd(output), writer.canAdd(input) {
                reader.add(output); writer.add(input)
                audioOutput = output; audioInput = input
            }
        }

        let metadataSpec: [String: Any] = [
            kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String:
                "mdta/com.apple.quicktime.still-image-time",
            kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String:
                kCMMetadataBaseDataType_SInt8 as String
        ]
        var metadataDescription: CMFormatDescription?
        CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
            allocator: kCFAllocatorDefault,
            metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: [metadataSpec] as CFArray,
            formatDescriptionOut: &metadataDescription
        )
        guard let metadataDescription else { throw CameraIssue.captureFailed }
        let metadataInput = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil,
                                               sourceFormatHint: metadataDescription)
        let metadataAdaptor = AVAssetWriterInputMetadataAdaptor(assetWriterInput: metadataInput)
        guard writer.canAdd(metadataInput) else { throw CameraIssue.captureFailed }
        writer.add(metadataInput)

        let contentIdentifier = AVMutableMetadataItem()
        contentIdentifier.keySpace = .quickTimeMetadata
        contentIdentifier.key = AVMetadataKey.quickTimeMetadataKeyContentIdentifier as NSString
        contentIdentifier.value = identifier as NSString
        writer.metadata = [contentIdentifier]

        guard writer.startWriting(), reader.startReading() else {
            throw writer.error ?? reader.error ?? CameraIssue.captureFailed
        }
        let rawDuration = (try? await asset.load(.duration).seconds) ?? 1.2
        let durationSeconds = (rawDuration.isFinite && rawDuration > 0.25) ? rawDuration : 1.2
        let clampedStillTime = min(max(0.04, stillImageTime), max(0.04, durationSeconds - 0.10))
        writer.startSession(atSourceTime: .zero)
        let stillItem = AVMutableMetadataItem()
        stillItem.keySpace = .quickTimeMetadata
        stillItem.key = "com.apple.quicktime.still-image-time" as NSString
        stillItem.value = 0 as NSNumber
        stillItem.dataType = kCMMetadataBaseDataType_SInt8 as String
        metadataAdaptor.append(AVTimedMetadataGroup(
            items: [stillItem],
            timeRange: CMTimeRange(start: CMTime(seconds: clampedStillTime, preferredTimescale: 600), duration: CMTime(value: 1, timescale: 30))
        ))
        metadataInput.markAsFinished()

        let bridge = MediaBridge(
            writer: writer,
            videoInput: videoInput,
            videoOutput: videoOutput,
            audioInput: audioInput,
            audioOutput: audioOutput
        )

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let group = DispatchGroup()
            group.enter()
            videoInput.requestMediaDataWhenReady(on: DispatchQueue(label: "app.pocketccd.livephoto.video")) {
                while bridge.videoInput.isReadyForMoreMediaData {
                    guard let sample = bridge.videoOutput.copyNextSampleBuffer() else {
                        bridge.videoInput.markAsFinished(); group.leave(); break
                    }
                    if !bridge.videoInput.append(sample) { bridge.videoInput.markAsFinished(); group.leave(); break }
                }
            }
            if let audioInput = bridge.audioInput, bridge.audioOutput != nil {
                group.enter()
                audioInput.requestMediaDataWhenReady(on: DispatchQueue(label: "app.pocketccd.livephoto.audio")) {
                    while bridge.audioInput?.isReadyForMoreMediaData == true {
                        guard let sample = bridge.audioOutput?.copyNextSampleBuffer() else {
                            bridge.audioInput?.markAsFinished(); group.leave(); break
                        }
                        if bridge.audioInput?.append(sample) != true {
                            bridge.audioInput?.markAsFinished(); group.leave(); break
                        }
                    }
                }
            }
            group.notify(queue: .global(qos: .userInitiated)) {
                bridge.writer.finishWriting {
                    if bridge.writer.status == .completed { continuation.resume() }
                    else { continuation.resume(throwing: bridge.writer.error ?? CameraIssue.captureFailed) }
                }
            }
        }
    }

}

extension CameraController: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let encoded = photo.fileDataRepresentation()
        let isBayerRAW = !output.isAppleProRAWEnabled
        let rawDecoded: UIImage? = (photo.isRawPhoto ? encoded.flatMap { Self.decodedProRAW(from: $0, isBayerRAW: isBayerRAW) } : nil)
        let decoded = rawDecoded ?? photo.pixelBuffer.flatMap {
            Self.decodedCapture(from: $0, orientation: Self.captureOrientation(from: photo.metadata))
        }
        let captured = (decoded ?? encoded.flatMap { UIImage(data: $0)?.withOrientationBakedIn() }).map {
            CapturedPhoto(image: $0, originalData: encoded, metadata: PhotoFrameMetadata(photo.metadata, isProRAW: rawDecoded != nil && !isBayerRAW))
        }
        #if DEBUG
        // The look gates on scene EV; printing it here is the cheapest way to
        // tell a stale build from a stalled metering path when a daylight
        // re-shoot lands without the expected tone shift.
        let conditions = PhotoFrameMetadata(photo.metadata).imagingConditions
        print("[PocketCCD] ev100=\(conditions.ev100.map { String(format: "%.1f", $0) } ?? "nil") iso=\(conditions.iso.map { String(format: "%.0f", $0) } ?? "nil") isRaw=\(photo.isRawPhoto) bayer=\(isBayerRAW) rawOK=\(rawDecoded != nil) decOK=\(decoded != nil) capOK=\(captured != nil) err=\(String(describing: error))")
        #endif
        let uniqueID = photo.resolvedSettings.uniqueID
        Task { @MainActor in
            if sequencePending.remove(uniqueID) != nil {
                if let error {
                    sequenceLastError = error
                } else if let captured {
                    sequenceResults[uniqueID] = captured
                } else {
                    sequenceLastError = CameraIssue.captureFailed
                }
                if sequencePending.isEmpty {
                    finishSequenceWithAvailableFrames()
                }
                return
            }
            guard captureRequestID == uniqueID else { return }
            if let error {
                captureCompletion.processed = .failure(error)
            } else if let captured {
                captureCompletion.processed = .success(captured)
            } else {
                captureCompletion.processed = .failure(CameraIssue.captureFailed)
            }
            if let result = captureCompletion.result { finishCapture(result) }
        }
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        let uniqueID = resolvedSettings.uniqueID
        Task { @MainActor in
            guard captureRequestID == uniqueID else { return }
            captureCompletion.finished = true
            captureCompletion.terminalError = error
            if let result = captureCompletion.result { finishCapture(result) }
        }
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    nonisolated func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        Task { @MainActor in
            movieCaptureWatchdog?.cancel()
            movieCaptureWatchdog = nil
            let pending = movieContinuation
            if let error, let pending {
                pending.resume(throwing: error)
                try? FileManager.default.removeItem(at: outputFileURL)
            } else if let pending {
                pending.resume(returning: outputFileURL)
            } else {
                // A watchdog already completed the request; this late delegate
                // result has no owner and must not leak a temporary movie.
                try? FileManager.default.removeItem(at: outputFileURL)
            }
            movieContinuation = nil
            // The microphone must not stay attached after the Moment ends:
            // otherwise the system mic indicator stays lit while the camera runs.
            await releaseMomentAudioIfNeeded()
        }
    }
}

/// Synthesised mechanical shutter. Each fictional camera gets its own weight so
/// A7 sounds soft, A8 a hard click, C1 crisp and N2 dull, without shipping audio assets.
/// Audio session activation and AVAudioEngine playback run strictly on a dedicated
/// serial audio queue so AVAudioSession never blocks the main thread.
@MainActor
final class ShutterSoundPlayer {
    static let shared = ShutterSoundPlayer()

    private final class AudioBackend: @unchecked Sendable {
        private let queue = DispatchQueue(label: "app.pocketccd.shutter.audio", qos: .userInteractive)
        private let engine = AVAudioEngine()
        private let player = AVAudioPlayerNode()
        private var buffers: [CCDLook: AVAudioPCMBuffer] = [:]
        private var flashBuffers: [CCDLook: AVAudioPCMBuffer] = [:]
        private var prepared = false

        func play(for look: CCDLook, flashed: Bool) {
            queue.async { [self] in
                prepareIfNeededOnQueue()
                let buffer = flashed ? (flashBuffers[look] ?? buffers[look]) : buffers[look]
                guard let buffer else { return }
                if !engine.isRunning {
                    // A Pocket Moment may have deactivated the shared session.
                    try? AVAudioSession.sharedInstance().setActive(true)
                    try? engine.start()
                }
                player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
                if !player.isPlaying { player.play() }
            }
        }

        private func prepareIfNeededOnQueue() {
            guard !prepared else { return }
            prepared = true
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, options: [.mixWithOthers])
            try? session.setActive(true)
            guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.prepare()
            try? engine.start()
            for look in CCDLook.allCases {
                buffers[look] = ShutterSoundPlayer.makeBuffer(for: look, format: format)
                flashBuffers[look] = ShutterSoundPlayer.makeFlushedBuffer(for: look, format: format)
            }
        }
    }

    private let backend = AudioBackend()

    func play(for look: CCDLook, flashed: Bool = false) {
        triggerMechanicalHaptic(for: look)
        let enabled = UserDefaults.standard.object(forKey: "shutterSoundEnabled") as? Bool ?? true
        guard enabled else { return }
        backend.play(for: look, flashed: flashed)
    }

    /// Two-stage physical mechanical shutter feel (first curtain crisp release +
    /// damped second curtain close ~18ms later) using non-blocking UIKit haptics
    /// so it never stalls the main thread or conflicts with AVAudioSession.
    private func triggerMechanicalHaptic(for look: CCDLook) {
        let isHeavyBody = look == .leica || look == .medium || look == .seagull || look == .kodak645
        let first = UIImpactFeedbackGenerator(style: isHeavyBody ? .heavy : .rigid)
        first.impactOccurred(intensity: isHeavyBody ? 0.85 : 0.72)
        let delay: TimeInterval = isHeavyBody ? 0.022 : 0.015
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: isHeavyBody ? 0.48 : 0.36)
        }
    }

    nonisolated private static func makeFlushedBuffer(for look: CCDLook, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let base = makeBuffer(for: look, format: format) else { return nil }
        let sampleRate = format.sampleRate
        let whineDuration = 0.28
        let totalDuration = Double(base.frameLength) / sampleRate + whineDuration
        let frameCount = AVAudioFrameCount(totalDuration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let outChannel = buffer.floatChannelData?[0],
              let baseChannel = base.floatChannelData?[0] else { return base }
        buffer.frameLength = frameCount
        let baseCount = Int(base.frameLength)
        for i in 0..<baseCount {
            outChannel[i] = baseChannel[i]
        }
        // Synthesise retro capacitor charge whine rising in pitch from 2400 Hz to 7200 Hz
        for i in baseCount..<Int(frameCount) {
            let t = Double(i - baseCount) / sampleRate
            let normalized = t / whineDuration
            let freq = 2400.0 + 4800.0 * (normalized * normalized)
            let envelope = sin(normalized * .pi) * 0.14
            let whine = Float(sin(2 * .pi * freq * t) * envelope)
            outChannel[i] = whine
        }
        return buffer
    }

    nonisolated private static func makeBuffer(for look: CCDLook, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let (frequency, duration, decay): (Double, Double, Double)
        switch look {
        case .amber: (frequency, duration, decay) = (208, 0.105, 34)
        // A8 is the hard flash body: a shorter, higher click with almost no tail.
        case .party: (frequency, duration, decay) = (286, 0.062, 58)
        case .chrome: (frequency, duration, decay) = (332, 0.078, 46)
        case .night: (frequency, duration, decay) = (154, 0.135, 26)
        case .negative: (frequency, duration, decay) = (220, 0.095, 38)
        // H1: deep, precise medium-format leaf-shutter click.
        case .medium: (frequency, duration, decay) = (176, 0.088, 44)
        // P3: crisp modern compact shutter snap.
        case .glow: (frequency, duration, decay) = (360, 0.055, 64)
        case .compact: (frequency, duration, decay) = (264, 0.078, 48)
        case .portrait: (frequency, duration, decay) = (196, 0.098, 36)
        case .street: (frequency, duration, decay) = (310, 0.060, 56)
        case .fujiNeg: (frequency, duration, decay) = (232, 0.090, 40)
        case .fujiReala: (frequency, duration, decay) = (218, 0.092, 40)
        case .filmLook: (frequency, duration, decay) = (250, 0.082, 44)
        case .cinema: (frequency, duration, decay) = (188, 0.096, 38)
        case .instant: (frequency, duration, decay) = (142, 0.145, 24)
        case .kodak645: (frequency, duration, decay) = (168, 0.096, 40)
        case .nostalgic: (frequency, duration, decay) = (212, 0.094, 38)
        case .leica: (frequency, duration, decay) = (152, 0.068, 52)
        case .seagull: (frequency, duration, decay) = (184, 0.112, 34)
        case .pocket4: (frequency, duration, decay) = (320, 0.052, 62)
        case .kodakGold: (frequency, duration, decay) = (224, 0.092, 38)
        case .mono: (frequency, duration, decay) = (246, 0.085, 42)
        }
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount
        var generator = SystemRandomNumberGenerator()
        for index in 0..<Int(frameCount) {
            let time = Double(index) / sampleRate
            let click = Double.random(in: -1...1, using: &generator) * exp(-time * 120) * 0.55
            let thump = sin(2 * .pi * frequency * time) * exp(-time * decay) * 0.5
            let tail = sin(2 * .pi * frequency * 0.5 * time) * exp(-time * decay * 0.55) * 0.18
            channel[index] = Float((click + thump + tail) * 0.6)
        }
        return buffer
    }
}


#if DEBUG
extension CameraController {
    /// Deterministic frame for the Simulator UI-test stub camera.
    fileprivate static func stubPhoto() -> CapturedPhoto {
        let size = CGSize(width: 1200, height: 900)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [
                UIColor(red: 0.10, green: 0.14, blue: 0.26, alpha: 1).cgColor,
                UIColor(red: 0.94, green: 0.62, blue: 0.36, alpha: 1).cgColor
            ] as CFArray
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: colors,
                locations: [0, 1]
            ) {
                context.cgContext.drawLinearGradient(
                    gradient,
                    start: .zero,
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }
            UIColor.white.withAlphaComponent(0.82).setFill()
            context.fill(CGRect(x: 90, y: 90, width: 260, height: 260))
        }
        let data = image.jpegData(compressionQuality: 0.95) ?? Data()
        return CapturedPhoto(image: image, originalData: data, metadata: PhotoFrameMetadata([:]))
    }
}
#endif
