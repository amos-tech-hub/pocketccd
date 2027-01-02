import AVFoundation
import AVKit
import CoreTransferable
import ImageIO
import PhotosUI
import StoreKit
import SwiftUI
import UniformTypeIdentifiers

struct CameraScreen: View {
    /// One coordinate space shared by the viewfinder and the chrome, so the
    /// photo rect and the brackets are computed from the same numbers.
    static let cameraSpace = "PocketCCDCameraSpace"

    @State private var camera = CameraController()
    @State private var viewfinderArea: CGRect = .zero
    @State private var selectedLook: CCDLook
    @State private var didRestoreIdentity = false
    @AppStorage(OriginalFrameArchive.enabledKey) private var keepOriginalFrames = false
    @AppStorage("dateStampEnabled") private var dateStampEnabled = false
    @AppStorage("gridEnabled") private var gridEnabled = true
    @AppStorage("captureAspectRatio") private var aspectRatio = CaptureAspectRatio.fourThree
    @AppStorage("captureAspectRatioBeforeSeagull") private var aspectRatioBeforeSeagullRaw = ""
    /// 35 mm or 50 mm. 50 mm is a centre crop of the same CCD frame, set in
    /// Camera Setup rather than next to the shutter, so the camera keeps its
    /// one-lens identity.
    @AppStorage("cameraFocalLength") private var focalLengthRaw = 35
    @AppStorage("dateStampFormat") private var dateStampFormatRaw = "dayMonthYear"
    @AppStorage("autoSaveEnabled") private var autoSaveEnabled = true
    @AppStorage("capturePreviewEnabled") private var capturePreviewEnabled = false
    @AppStorage("captureMode") private var captureMode = CaptureMode.standard
    @AppStorage("gestureShutterEnabled") private var gestureShutterEnabled = false
    @AppStorage("delayedRollEnabled") private var delayedRollEnabled = false
    @AppStorage("sensorFingerprintEnabled") private var sensorFingerprintEnabled = true
    @AppStorage("shutterSoundEnabled") private var shutterSoundEnabled = true
    @AppStorage("vintageLcdPreviewEnabled") private var vintageLcdPreviewEnabled = false
    @AppStorage("selfieFillLightEnabled") private var selfieFillLightEnabled = false
    @AppStorage("selfieFillColor") private var selfieFillColorRaw = SelfieFillColor.warm.rawValue
    @AppStorage("lightLeakEnabled") private var lightLeakEnabled = false
    @AppStorage("starburstEnabled") private var starburstEnabled = false
    @AppStorage("shareFrameStyle") private var shareFrameStyleRaw = ShareFrameStyle.none.rawValue
    @AppStorage("shareBorderEnabled") private var shareBorderEnabled = true
    @AppStorage("ccdVideoQuality") private var videoQualityRaw = CCDVideoQuality.hd1080.rawValue
    @AppStorage("videoStabilizationEnabled") private var videoStabilizationEnabled = true
    @AppStorage("filmLivePhotoEnabled") private var filmLivePhotoEnabled = false
    @AppStorage("pocketCCD.opticalLens") private var opticalLensRaw = OpticalLens.standard.rawValue
    @AppStorage("pocketCCD.rollCapacity") private var rollCapacity = 24
    @State private var pendingHalfFrame: (image: UIImage, original: UIImage?, metadata: PhotoFrameMetadata?)? = nil
    @State private var isVideoMode = false
    @State private var recordedVideoURL: URL?
    @State private var showRecipeStudio = false
    @State private var recipeStore = CustomRecipeStore.shared
    @MainActor @Observable
    fileprivate final class ResultPresentation {
        let result: CaptureResult
        let isTrial: Bool
        var wasSaved = false
        var isAutoSaving = false
        var rollTask: Task<Bool, Never>?
        var rollSaveFailed = false
        var entryIDs: [UUID: UUID] = [:]

        init(result: CaptureResult, isTrial: Bool) {
            self.result = result
            self.isTrial = isTrial
        }
    }

    @State private var currentResult: ResultPresentation?
    @State private var queuedResults: [ResultPresentation] = []
    /// Last frame, shown in the import slot the way a real compact camera shows
    /// the previous shot.
    @State private var lastCaptureThumbnail: UIImage?
    @State private var rollStore = RollStore.shared
    @State private var pairedCapture = PairedCaptureService()
    @State private var dualMemory = DualMemoryController()
    @State private var calibrationStore = CalibrationStore.shared
    @State private var pickedItem: PhotosPickerItem?
    @State private var statusMessage: LocalizedStringResource?
    @State private var showResult = false
    @State private var focusPoint: CGPoint?
    @State private var focusDismissTask: Task<Void, Never>?
    @State private var isDraggingViewfinderEV = false
    @State private var shutterFlash = false
    @State private var filmWhisperText: String?
    @State private var filmWhisperTask: Task<Void, Never>?
    @State private var selfieFillLight: (screen: UIScreen, brightness: CGFloat)?
    @State private var timerMode = CaptureTimer.off
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @State private var showSettings = false
    @State private var showRoll = false
    @State private var consumedTrialResultIDs: Set<UUID> = []
    @State private var captureProgress: (current: Int, total: Int)?
    @State private var isProcessingCapture = false
    @State private var inFlightRollWrites = 0
    @State private var pendingFreeSaveIDs: Set<UUID> = []
    @State private var toastMessage: LocalizedStringResource?
    @State private var purchaseStore = PurchaseStore.shared
    @State private var shortcutRouter = ShortcutLaunchRouter.shared
    @State private var paywallSource: PaywallSource = .camera
    @State private var showUpgrade = false
    @State private var showRollFull = false
    @State private var isCameraDrawerOpen = false
    @AppStorage("hasSeenCaptureGuide") private var hasSeenCaptureGuide = false
    @AppStorage("dismissedLibraryTryPrompt") private var dismissedLibraryTryPrompt = false
    @State private var showCaptureGuide = false
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase

    private var selfieFillColor: SelfieFillColor {
        SelfieFillColor(rawValue: selfieFillColorRaw) ?? .warm
    }

    private var videoQuality: CCDVideoQuality {
        CCDVideoQuality(rawValue: videoQualityRaw) ?? .hd1080
    }

    /// True only when the live camera viewfinder is the active foreground screen
    /// with no full-screen modal (Look Selector, Roll, Settings, Recipe Studio,
    /// Paywall, or capture review) covering it. Disables hardware shutter,
    /// gesture shutter, and background haptic triggers whenever off-viewfinder.
    private var isViewfinderActive: Bool {
        scenePhase == .active
            && !isCameraDrawerOpen
            && !showSettings
            && !showRoll
            && !showResult
            && !showUpgrade
            && !showRecipeStudio
            && !showRollFull
            && recordedVideoURL == nil
    }

    /// Keep the screen awake only while actively viewing/shooting on the live
    /// camera viewfinder (photo or video); restore normal auto-lock on all
    /// secondary screens, sheets, or background transitions.
    private var shouldKeepScreenAwake: Bool {
        isViewfinderActive && camera.issue == nil
    }

    private var shareFrameStyleBinding: Binding<ShareFrameStyle> {
        Binding(
            get: { ShareFrameStyle(rawValue: shareFrameStyleRaw) ?? .none },
            set: { shareFrameStyleRaw = $0.rawValue }
        )
    }

    private var opticalLens: OpticalLens {
        guard OpticalLens.isReleaseEnabled else { return .standard }
        return OpticalLens(rawValue: opticalLensRaw) ?? .standard
    }

    private var opticalLensBinding: Binding<OpticalLens> {
        Binding(
            get: { OpticalLens(rawValue: opticalLensRaw) ?? .standard },
            set: { opticalLensRaw = $0.rawValue }
        )
    }

    init() {
        // Read the remembered body before the first frame so the viewfinder
        // never flashes A7 on the way to the camera the user actually uses.
        _selectedLook = State(initialValue: ShootingIdentity.look())
    }

    private func syncIdleTimer() {
        let keepAwake = shouldKeepScreenAwake || camera.isRecordingVideo
        if keepAwake {
            // Re-arm iOS idle timer in case system gestures or AVKit cleared it.
            UIApplication.shared.isIdleTimerDisabled = false
            UIApplication.shared.isIdleTimerDisabled = true
        } else {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func scheduleCaptureGuideIfReady() {
        guard !hasSeenCaptureGuide, !showCaptureGuide, camera.isConfigured, camera.issue == nil else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))
            guard !hasSeenCaptureGuide, camera.isConfigured, camera.issue == nil else { return }
            withAnimation(.snappy) { showCaptureGuide = true }
        }
    }

    private func handleShortcutLaunchIfNeeded() {
        guard let request = shortcutRouter.consume() else { return }
        showSettings = false
        showRoll = false
        showResult = false
        showUpgrade = false
        showRecipeStudio = false
        showRollFull = false
        if let look = request.look {
            if ProductAccess.canUse(look, isFullUnlocked: purchaseStore.isFullUnlocked)
                || PurchaseStore.shared.remainingFreeSaves(for: look) > 0 {
                selectedLook = look
            } else {
                paywallSource = .camera
                showUpgrade = true
                return
            }
        }
        if let video = request.isVideoMode {
            isVideoMode = video
        }
        if let quality = request.videoQuality {
            videoQualityRaw = quality.rawValue
        }
        if request.forceFlashOn, camera.cameraPosition == .back {
            camera.flashMode = .on
        }
        if request.openRecipeStudio {
            showRecipeStudio = true
        }
        if let banner = request.eventBanner {
            showToast("\(banner)")
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.issue == .permissionDenied {
                CameraPermissionView()
            } else if camera.issue == .configurationFailed {
                CameraUnavailableView {
                    camera.issue = nil
                    Task { await camera.prepare() }
                }
            } else {
                viewfinderView
                CameraChrome(
                    selectedLook: $selectedLook,
                    opticalLens: opticalLensBinding,
                    timerMode: $timerMode,
                    captureMode: $captureMode,
                    pickedItem: $pickedItem,
                    flashMode: displayedFlashMode,
                    isFlashAvailable: camera.cameraPosition == .front ? captureMode == .standard : camera.isFlashAvailable,
                    isFrontCamera: camera.cameraPosition == .front,
                    availableLenses: camera.availableLenses,
                    selectedLens: camera.selectedLens,
                    telephotoMultiplier: camera.nativeTelephotoMultiplier,
                    exposureBias: camera.exposureBias,
                    isCapturing: camera.isCapturing || captureProgress != nil || isProcessingCapture,
                    isVideoMode: $isVideoMode,
                    isRecordingVideo: camera.isRecordingVideo,
                    recordingDuration: camera.videoRecordingDuration,
                    videoQuality: videoQuality,
                    videoStabilizationEnabled: videoStabilizationEnabled,
                    filmLivePhotoEnabled: filmLivePhotoEnabled,
                    isProRAWActive: camera.isProRAWActive,
                    selfieFillColor: selfieFillColor,
                    hasActiveFX: entitledRecipe != nil || entitledLightLeak || entitledStarburst,
                    activeRecipeName: entitledRecipe?.name,
                    isFullUnlocked: purchaseStore.isFullUnlocked,
                    lastThumbnail: lastCaptureThumbnail,
                    pendingHalfFrameThumbnail: pendingHalfFrame?.image,
                    onClearHalfFrame: {
                        pendingHalfFrame = nil
                        UISelectionFeedbackGenerator().selectionChanged()
                    },
                    onLockedLook: { paywallSource = .camera; showUpgrade = true },
                    onToggleVideoQuality: {
                        videoQualityRaw = videoQuality.next.rawValue
                        UISelectionFeedbackGenerator().selectionChanged()
                    },
                    onToggleVideoStabilization: {
                        videoStabilizationEnabled.toggle()
                        UISelectionFeedbackGenerator().selectionChanged()
                        showToast(videoStabilizationEnabled ? "Cinema stabilization on" : "Stabilization off")
                    },
                    onToggleFilmLivePhoto: {
                        filmLivePhotoEnabled.toggle()
                        UISelectionFeedbackGenerator().selectionChanged()
                        showToast(filmLivePhotoEnabled ? "Film Live Photo on" : "Film Live Photo off")
                    },
                    onSelectSelfieFill: { color in
                        selfieFillColorRaw = color.rawValue
                        selfieFillLightEnabled = true
                    },
                    onOpenRecipeStudio: { showRecipeStudio = true },
                    onFlash: toggleFlash,
                    onSwitchCamera: {
                        focusDismissTask?.cancel()
                        focusPoint = nil
                        Task { await camera.switchCamera() }
                    },
                    onLens: { lens in Task { await camera.switchLens(to: lens) } },
                    onExposure: camera.setExposureBias,
                    onExposureInteraction: { camera.previewPipeline.setInteraction(active: $0) },
                    rollCount: rollStore.entries.count,
                    onRoll: { showRoll = true },
                    onSettings: { showSettings = true },
                    onShutter: beginCapture,
                    isViewfinderActive: isViewfinderActive,
                    isCameraDrawerOpen: $isCameraDrawerOpen
                )
            }

            if let countdown {
                CountdownOverlay(value: countdown, onCancel: cancelCountdown)
            }

            if let captureProgress {
                CaptureProgressOverlay(current: captureProgress.current, total: captureProgress.total)
            }

            if let toastMessage {
                VStack {
                    Spacer()
                    StatusToast(message: toastMessage)
                        .padding(.bottom, 156)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            if let interruptionMessage = camera.interruptionMessage {
                VStack {
                    CameraInterruptionBanner(message: interruptionMessage) {
                        Task {
                            camera.interruptionMessage = nil
                            await camera.start()
                        }
                    }
                    .padding(.top, 62)
                    Spacer()
                }
                .padding(.horizontal, 16)
            }

            if let whisper = filmWhisperText, !isVideoMode {
                VStack {
                    Text(verbatim: whisper)
                        .pocketHUDFont(9.5, weight: .bold, design: .monospaced)
                        .tracking(1.6)
                        .foregroundStyle(CameraTheme.accentGold)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay {
                            Capsule().stroke(CameraTheme.accent.opacity(0.32), lineWidth: 0.75)
                        }
                        .shadow(color: .black.opacity(0.32), radius: 12, y: 4)
                        .padding(.top, 118)
                    Spacer()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .allowsHitTesting(false)
            } else if !dismissedLibraryTryPrompt,
                      !isVideoMode,
                      !isProcessingCapture,
                      camera.issue == nil,
                      !showCaptureGuide,
                      rollStore.entries.isEmpty,
                      ProductMetrics.count(.captureCompleted) == 0 {
                VStack {
                    HStack(spacing: 6) {
                        PhotosPicker(selection: $pickedItem, matching: .images) {
                            HStack(spacing: 7) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(CameraTheme.accent)
                                Text("Try a photo from your library")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.92))
                            }
                            .padding(.leading, 13)
                            .padding(.trailing, 4)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)

                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
                                dismissedLibraryTryPrompt = true
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.5))
                                .padding(.trailing, 11)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss")
                    }
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay {
                        Capsule().stroke(Color.white.opacity(0.16), lineWidth: 0.75)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 14, y: 5)
                    .padding(.top, 118)
                    Spacer()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            if selfieFillLight != nil {
                selfieFillColor.swiftUIColor
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            } else {
                // Crisp mechanical 35mm leaf-shutter curtain blink (no distracting red flash)
                Color.black.opacity(shutterFlash ? 0.72 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            HardwareShutterView(isEnabled: !camera.isCapturing && captureProgress == nil && countdown == nil) {
                beginCapture()
            }
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)

            if showCaptureGuide {
                CaptureGuideOverlay {
                    withAnimation(.snappy) { showCaptureGuide = false }
                    hasSeenCaptureGuide = true
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
            }
        }
        .coordinateSpace(name: Self.cameraSpace)
        .onPreferenceChange(ViewfinderAreaKey.self) { area in
            guard area != viewfinderArea else { return }
            viewfinderArea = area
        }
        .task {
            Self.purgeStaleMomentVideos()
            CaptureTilt.shared.start()
            await camera.prepare()
            #if DEBUG
            if let documents = FileManager.default.urls(for: .documentDirectory,
                                                        in: .userDomainMask).first {
                let stamp = ISO8601DateFormatter().string(from: Date())
                try? stamp.data(using: .utf8)?.write(to: documents.appendingPathComponent("camera-prepared.txt"))
            }
            #endif
            await restoreShootingIdentity()
            reportStorageLevel()
            reportRollIndexHealth()
        }
        .onChange(of: rollStore.indexHealth.writeFailed) { _, failed in
            // A write that fails mid-session cannot be reported at launch, so
            // the flag drives its own toast the moment it flips.
            guard failed else { return }
            showToast("Roll index could not be saved — frames stay on disk.")
        }
        .onAppear {
            if lastCaptureThumbnail == nil, let entry = rollStore.entries.last {
                lastCaptureThumbnail = rollStore.thumbnail(for: entry, maxPixel: 160)
            }
            updateGestureDetection()
            camera.previewPipeline.update(sensorFingerprintEnabled: sensorFingerprintEnabled)
            camera.previewPipeline.update(focalCrop: CGFloat(focalLengthRaw) / 35.0)
            camera.previewPipeline.update(recipe: entitledRecipe)
            camera.previewPipeline.update(lightLeak: entitledLightLeak, starburst: entitledStarburst)
            camera.previewPipeline.update(opticalLens: isVideoMode ? .standard : opticalLens)
            pairedCapture.onRemoteShutter = { beginPairedCapture() }
            scheduleCaptureGuideIfReady()
            handleShortcutLaunchIfNeeded()
            syncIdleTimer()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: shouldKeepScreenAwake) { _, _ in
            syncIdleTimer()
        }
        .onChange(of: scenePhase) { _, _ in
            syncIdleTimer()
        }
        .onChange(of: camera.isRecordingVideo) { _, _ in
            syncIdleTimer()
        }
        .onChange(of: shortcutRouter.pendingRequest) { _, _ in
            handleShortcutLaunchIfNeeded()
        }
        .onChange(of: camera.isConfigured) { _, configured in
            if configured {
                scheduleCaptureGuideIfReady()
                syncIdleTimer()
                camera.setVideoMode(isVideoMode, stabilizationEnabled: videoStabilizationEnabled)
                triggerFilmWhisper()
            }
        }
        .onChange(of: selectedLook) { _, _ in
            triggerFilmWhisper()
        }
        .onChange(of: isVideoMode) { _, video in
            if video { pendingHalfFrame = nil }
            camera.previewPipeline.update(opticalLens: video ? .standard : opticalLens)
            camera.setVideoMode(video, stabilizationEnabled: videoStabilizationEnabled)
        }
        .onChange(of: filmLivePhotoEnabled) { _, live in
            if live { pendingHalfFrame = nil }
        }
        .onChange(of: captureMode) { _, mode in
            if mode != .standard { pendingHalfFrame = nil }
        }
        .onChange(of: videoStabilizationEnabled) { _, enabled in
            camera.setVideoMode(isVideoMode, stabilizationEnabled: enabled)
        }
        .onChange(of: camera.cameraPosition) { _, _ in
            camera.setVideoMode(isVideoMode, stabilizationEnabled: videoStabilizationEnabled)
        }
        .onChange(of: gestureShutterEnabled) { _, _ in updateGestureDetection() }
        .onChange(of: timerMode) { _, _ in updateGestureDetection() }
        .onChange(of: isViewfinderActive) { _, active in
            updateGestureDetection()
            if !active {
                cancelCountdown()
            }
        }
        .onChange(of: sensorFingerprintEnabled) { _, enabled in
            camera.previewPipeline.update(sensorFingerprintEnabled: enabled)
        }
        .onChange(of: focalLengthRaw) { _, focal in
            camera.previewPipeline.update(focalCrop: CGFloat(focal) / 35.0)
        }
        .onChange(of: recipeStore.activeRecipeID) { _, _ in
            // Recipes layer freely on top of whichever camera body the user chose
            // instead of hijacking `selectedLook` (consistent whether user picks
            // camera→recipe or recipe→camera).
            camera.previewPipeline.update(recipe: entitledRecipe)
        }
        .onChange(of: lightLeakEnabled) { _, _ in
            camera.previewPipeline.update(lightLeak: entitledLightLeak, starburst: entitledStarburst)
            camera.previewPipeline.update(opticalLens: opticalLens)
        }
        .onChange(of: starburstEnabled) { _, _ in
            camera.previewPipeline.update(lightLeak: entitledLightLeak, starburst: entitledStarburst)
            camera.previewPipeline.update(opticalLens: opticalLens)
        }
        .onChange(of: opticalLensRaw) { oldValue, newValue in
            let oldLens = OpticalLens(rawValue: oldValue) ?? .standard
            let newLens = OpticalLens(rawValue: newValue) ?? .standard
            camera.previewPipeline.update(opticalLens: isVideoMode ? .standard : newLens)
            if oldLens != newLens {
                TelemetryService.send("lensSelected", parameters: [
                    "lens": newLens.badgeCode,
                    "previous": oldLens.badgeCode,
                    "isPro": purchaseStore.isFullUnlocked ? "true" : "false",
                ])
            }
            if newLens != .halfFrame { pendingHalfFrame = nil }
            if newLens == .fisheye, camera.cameraPosition == .back, camera.availableLenses.contains(.ultraWide) {
                Task { await camera.switchLens(to: .ultraWide) }
            } else if oldLens == .fisheye, newLens != .fisheye, camera.cameraPosition == .back, camera.availableLenses.contains(.wide) {
                Task { await camera.switchLens(to: .wide) }
            }
        }
        .fullScreenCover(isPresented: $showRecipeStudio) {
            RecipeStudioSheet(
                baseLook: selectedLook,
                sampleImage: rollStore.entries.first.flatMap { UIImage(contentsOfFile: rollStore.thumbnailURL(for: $0).path) },
                store: recipeStore,
                lightLeakEnabled: $lightLeakEnabled,
                starburstEnabled: $starburstEnabled,
                shareFrameStyle: shareFrameStyleBinding,
                isFullUnlocked: purchaseStore.isFullUnlocked,
                onUpgrade: {
                    showRecipeStudio = false
                    paywallSource = .recipeStudio
                    showUpgrade = true
                }
            )
            .onDisappear {
                camera.previewPipeline.update(recipe: entitledRecipe)
                camera.previewPipeline.update(lightLeak: entitledLightLeak, starburst: entitledStarburst)
            camera.previewPipeline.update(opticalLens: opticalLens)
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { recordedVideoURL != nil },
            set: { presented in
                if !presented {
                    if let oldURL = recordedVideoURL {
                        try? FileManager.default.removeItem(at: oldURL)
                    }
                    recordedVideoURL = nil
                }
            }
        )) {
            if let url = recordedVideoURL {
                RecordedVideoReviewSheet(
                    url: url,
                    look: selectedLook,
                    quality: videoQuality,
                    onSave: { await camera.saveVideo(at: $0, capturedAt: .now) }
                )
            }
        }
        .onChange(of: purchaseStore.isFullUnlocked) { _, unlocked in
            // A refund or a family-sharing revoke removes the entitlement while
            // a paid camera may still be selected; fall back to a free camera.
            camera.previewPipeline.update(recipe: entitledRecipe)
            camera.previewPipeline.update(lightLeak: entitledLightLeak, starburst: entitledStarburst)
            camera.previewPipeline.update(opticalLens: isVideoMode ? .standard : opticalLens)
            if !unlocked && !selectedLook.isFree { selectedLook = ShootingIdentity.defaultLook }
        }
        .onChange(of: selectedLook) { previous, look in
            ShootingIdentity.remember(look: look)
            if previous != look {
                TelemetryService.send("bodySelected", parameters: [
                    "look": look.badgeCode,
                    "previous": previous.badgeCode,
                    "isFree": look.isFree ? "true" : "false",
                    "isPro": purchaseStore.isFullUnlocked ? "true" : "false",
                ])
            }
            if look == .seagull {
                if aspectRatio != .square {
                    aspectRatioBeforeSeagullRaw = aspectRatio.rawValue
                    aspectRatio = .square
                }
            } else if previous == .seagull {
                if aspectRatio == .square {
                    let restored = CaptureAspectRatio(rawValue: aspectRatioBeforeSeagullRaw) ?? .fourThree
                    aspectRatio = restored == .square ? .fourThree : restored
                }
                aspectRatioBeforeSeagullRaw = ""
            }
        }
        .onChange(of: camera.flashMode) { _, mode in
            ShootingIdentity.remember(flash: mode)
        }
        .onChange(of: camera.selectedLens) { _, lens in
            // Switching to the front camera fits the wide lens and must not
            // overwrite the rear-camera choice the user will come back to.
            if camera.cameraPosition == .back {
                ShootingIdentity.remember(lens: lens)
            }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.userDidTakeScreenshotNotification
        )) { _ in
            // iOS cannot block a system screenshot. When the frame is a trial,
            // at least say out loud that the capture is not the product.
            if isTrialLook {
                statusMessage = "Trial frames aren’t saved — upgrade to keep them."
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // Returning from Settings after granting camera access must
                // recover without a relaunch; a backgrounded session also needs
                // to be restarted.
                if camera.issue == .permissionDenied || camera.issue == .configurationFailed {
                    Task {
                        await camera.prepare()
            #if DEBUG
            if let documents = FileManager.default.urls(for: .documentDirectory,
                                                        in: .userDomainMask).first {
                let stamp = ISO8601DateFormatter().string(from: Date())
                try? stamp.data(using: .utf8)?.write(to: documents.appendingPathComponent("camera-prepared.txt"))
            }
            #endif
                        await restoreShootingIdentity()
                    }
                } else if camera.isConfigured {
                    Task { await camera.start() }
                }
            case .inactive, .background:
                // Microphone permission can make the scene inactive while
                // the camera is still visible. Cancel only on actual backgrounding.
                if phase == .background {
                    camera.cancelPendingVideoStart()
                    if camera.isCapturingLiveClip {
                        Task { @MainActor in
                            if let orphan = await camera.stopSilentLiveClip() {
                                try? FileManager.default.removeItem(at: orphan)
                            }
                        }
                    }
                    camera.stop()
                }
                endSelfieFillLight()
                // A timer running while the app is not visible would fire a
                // stale shutter the moment the user comes back.
                cancelCountdown()
                if camera.isRecordingVideo {
                    toggleCCDVideoRecording()
                }
            @unknown default:
                break
            }
        }
        .onDisappear {
            camera.cancelPendingVideoStart()
            endSelfieFillLight()
            // A cancelled countdown task returns before clearing its state;
            // without this the overlay and shutter lock survived a navigation
            // push and only CANCEL could recover.
            countdownTask?.cancel()
            countdownTask = nil
            countdown = nil
            if camera.isRecordingVideo {
                finishCCDVideoRecording()
            }
            if !showSettings && !showRoll && !showRecipeStudio && !showUpgrade && !showResult {
                camera.stop()
            }
        }
        .onChange(of: rollStore.entries.last?.id) { _, _ in
            if let entry = rollStore.entries.last {
                lastCaptureThumbnail = rollStore.thumbnail(for: entry, maxPixel: 160)
            } else {
                lastCaptureThumbnail = nil
            }
        }
        .onChange(of: pickedItem) { _, item in importPhoto(item) }
        .fullScreenCover(isPresented: $showResult, onDismiss: {
            // Do not delete a Moment clip here: a failed roll write re-opens
            // the result and its preview/share actions would point at a
            // deleted file. Stale clips are purged from tmp on launch instead.
            currentResult = nil
            if !queuedResults.isEmpty {
                presentPreview(queuedResults.removeFirst())
            }
        }) {
            resultCover
        }
        .fullScreenCover(isPresented: $showSettings) {
            NavigationStack {
                CameraSettingsView(
                    focalLengthRaw: $focalLengthRaw,
                    dateStampFormatRaw: $dateStampFormatRaw,
                    gridEnabled: $gridEnabled,
                    dateStampEnabled: $dateStampEnabled,
                    aspectRatio: $aspectRatio,
                    autoSaveEnabled: $autoSaveEnabled,
                    capturePreviewEnabled: $capturePreviewEnabled,
                    gestureShutterEnabled: $gestureShutterEnabled,
                    delayedRollEnabled: $delayedRollEnabled,
                    rollCapacity: $rollCapacity,
                    shutterSoundEnabled: $shutterSoundEnabled,
                    sensorFingerprintEnabled: $sensorFingerprintEnabled,
                    keepOriginalFrames: $keepOriginalFrames,
                    rollStore: rollStore,
                    pairedCapture: pairedCapture,
                    selectedLook: selectedLook,
                    calibrationStore: calibrationStore,
                    camera: camera,
                    purchaseStore: purchaseStore,
                    onDualMemory: beginDualMemory,
                    onPairedCapture: beginPairedCapture
                )
            }
        }
        .fullScreenCover(isPresented: $showRoll) {
            NavigationStack {
                PocketRollView(store: rollStore)
            }
        }
        .fullScreenCover(isPresented: $showUpgrade) {
            UpgradeView(store: purchaseStore, source: paywallSource, initialLook: selectedLook)
        }
        .overlay {
            PocketAlert(
                title: "AUREL",
                message: statusMessage.map { String(localized: $0) } ?? "",
                isPresented: Binding(
                    get: { statusMessage != nil },
                    set: { if !$0 { statusMessage = nil } }
                )
            )
        }
        .overlay {
            PocketSheet("FILM ROLL IS FULL", isPresented: $showRollFull) {
                Text("This roll already has \(rollStore.capacity) photos, so a new shot would be thrown away. Archive this roll and start a new one to keep shooting.")
                    .pocketFont(11)
                    .foregroundStyle(CameraTheme.muted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                PocketSheetDivider()
                PocketActionRow(title: "Archive roll and start new", symbol: "archivebox", destructive: true) {
                    showRollFull = false
                    rollStore.startNewRoll()
                    showToast("New roll started.")
                }
                PocketSheetDivider()
                PocketActionRow(title: "Not now", symbol: "xmark") {
                    showRollFull = false
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Kept out of `body` so the type checker does not have to solve the whole
    /// camera screen in one expression.
    private var viewfinderView: some View {
        CameraViewport(
            session: camera.session,
            pipeline: camera.previewPipeline,
            look: selectedLook,
            aspectRatio: aspectRatio,
            flashMode: camera.cameraPosition == .back && camera.isFlashAvailable ? camera.flashMode : .off,
            colorAnchor: rollStore.peekColorAnchor(for: selectedLook),
            consistencyStrength: captureMode.consistencyStrength,
            gridEnabled: gridEnabled,
            focusPoint: focusPoint,
            isAEAFlocked: camera.isAEAFlocked,
            exposureBias: camera.exposureBias,
            isDraggingExposure: isDraggingViewfinderEV,
            zoomFactor: camera.zoomFactor,
            calibrationScene: calibrationStore.activeScene,
            calibrationCount: calibrationStore.activeScene.map { calibrationStore.count(for: $0) } ?? 0,
            dateStampEnabled: dateStampEnabled,
            dateStampFormat: dateStampFormat,
            focalCrop: CGFloat(focalLengthRaw) / 35.0,
            vintageLcdPreviewEnabled: vintageLcdPreviewEnabled,
            isTrial: isTrialLook,
            onFocus: focus,
            onLockAEAF: lockAEAF,
            onZoom: camera.adjustZoom,
            onExposureDrag: handleViewfinderExposureDrag,
            onSwipeLook: swipeCameraBody,
            onCycleAspectRatio: cycleAspectRatio,
            availableLenses: camera.availableLenses,
            selectedLens: camera.selectedLens,
            telephotoMultiplier: camera.nativeTelephotoMultiplier,
            isFrontCamera: camera.cameraPosition == .front,
            isRecordingVideo: camera.isRecordingVideo,
            selfieFillColor: selfieFillColor,
            onLens: { lens in Task { await camera.switchLens(to: lens) } },
            onSelectSelfieFill: { color in
                selfieFillColorRaw = color.rawValue
                selfieFillLightEnabled = true
            },
            availableArea: viewfinderArea
        )
    }

    private func swipeCameraBody(step: Int) {
        guard isViewfinderActive, !camera.isRecordingVideo, !camera.isCapturing,
              !isProcessingCapture, countdown == nil else { return }
        let looks = VisibleCameraStore.visibleLooks()
        guard looks.count > 1 else { return }
        let currentIndex = looks.firstIndex(of: selectedLook) ?? 0
        let nextIndex = (currentIndex + step + looks.count) % looks.count
        selectedLook = looks[nextIndex]
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.prepare()
        gen.impactOccurred(intensity: 0.55)
    }

    private func cycleAspectRatio() {
        let all = CaptureAspectRatio.allCases
        guard let index = all.firstIndex(of: aspectRatio) else { return }
        aspectRatio = all[(index + 1) % all.count]
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private var displayedFlashMode: AVCaptureDevice.FlashMode {
        if camera.cameraPosition == .front {
            return captureMode == .standard && selfieFillLightEnabled ? .on : .off
        }
        return camera.isFlashAvailable ? camera.flashMode : .off
    }

    private func toggleFlash() {
        if camera.cameraPosition == .front {
            selfieFillLightEnabled.toggle()
        } else {
            camera.flashMode = ShootingIdentity.nextFlash(after: camera.flashMode)
        }
    }

    private func beginSelfieFillLight() -> Bool {
        guard let screen = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive && $0.keyWindow != nil })?.screen
        else { return false }
        selfieFillLight = (screen, screen.brightness)
        screen.brightness = 1
        return true
    }

    private func endSelfieFillLight() {
        guard let fillLight = selfieFillLight else { return }
        fillLight.screen.brightness = fillLight.brightness
        selfieFillLight = nil
    }

    /// Restores the body, flash state and lens from the last session once the
    /// capture session is configured. Runs after `prepare()` because the flash
    /// and lens availability are only known then.
    private func restoreShootingIdentity() async {
        // A permission denial or a failed configuration would otherwise burn the
        // one-shot restore and leave the camera on the factory body for the rest
        // of the launch even after the user recovers access.
        guard !didRestoreIdentity, camera.issue == nil, camera.isConfigured else { return }
        didRestoreIdentity = true

        // A refund or a revoked family share removes the entitlement, so a
        // stored paid body must not survive into this launch.
        if !purchaseStore.isFullUnlocked && !selectedLook.isFree {
            selectedLook = ShootingIdentity.defaultLook
        }
        if camera.isFlashAvailable {
            camera.flashMode = ShootingIdentity.flash()
        }
        let rememberedLens = ShootingIdentity.lens()
        if camera.availableLenses.contains(rememberedLens) {
            await camera.switchLens(to: rememberedLens)
        }
    }

    /// Low space is a warning, not a block: a 24-frame roll still fits in a few
    /// hundred megabytes, original-frame bursts may not.
    private func reportStorageLevel() {
        switch StorageGuard.appLevel {
        case .ok:
            break
        case .low:
            showToast("Storage is low — develop this roll or clear negatives.")
        case .critical:
            showToast("Not enough storage — develop this roll or clear negatives.")
        }
    }

    /// True when the volume is so full that a capture would be lost after the
    /// shutter sound. The user gets an action instead of a silent failure.
    private func blockIfStorageCritical() -> Bool {
        guard StorageGuard.appLevel == .critical else { return false }
        statusMessage = "Not enough storage — develop this roll or clear negatives."
        return true
    }

    /// A full roll is the one refusal the user cannot see coming: the shutter
    /// fires, the flash pops, and only a toast afterwards admits that nothing
    /// was saved. Ask before the flash instead.
    private func rollIsFullInsteadOfCapture() -> Bool {
        guard rollStore.isFull || (rollStore.entries.count + inFlightRollWrites >= rollStore.capacity) else { return false }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        showRollFull = true
        return true
    }

    /// Reports a repaired roll exactly once. A frame that survived on disk but
    /// not in the index is good news, yet it must not be silent: the frame
    /// count changed while the app was closed.
    private func reportRollIndexHealth() {
        guard let message = rollStore.indexHealth.message else { return }
        showToast(message)
        rollStore.clearIndexHealth()
    }

    /// Archives the camera's processed originals before any CCD rendering. Never blocks the result screen: a capture is already in
    /// flight and the write happens on the archive's own executor.
    private func archiveOriginalFrames(
        _ captured: [(offset: Int, photo: CapturedPhoto)],
        plan: [(FrameRole, AVCaptureDevice.FlashMode?)],
        at date: Date,
        look: CCDLook,
        mode: CaptureMode
    ) {
        guard OriginalFrameArchive.isEnabled,
              mode != .moment,
              // Optional evidence loses to the capture itself: never let
              // originals be the write that fills the last few megabytes.
              StorageGuard.appLevel != .critical else { return }
        let frames = captured.compactMap { item -> OriginalCaptureFrame? in
            guard item.offset < plan.count,
                  let data = item.photo.originalData else { return nil }
            return OriginalCaptureFrame(role: plan[item.offset].0.rawValue, data: data, diagnostics: item.photo.diagnostics)
        }
        guard !frames.isEmpty else { return }
        let snapshot = OriginalCaptureSnapshot(
            capturedAt: date,
            camera: look.rawValue,
            cameraPosition: camera.cameraPosition == .front ? "front" : "back",
            mode: mode.rawValue,
            lens: camera.selectedLens.rawValue,
            exposureBias: camera.exposureBias,
            iso: camera.manualISO,
            shutterSeconds: camera.shutterSeconds,
            whiteBalanceKelvin: camera.whiteBalanceKelvin,
            flashMode: ShootingIdentity.flashToken(camera.flashMode)
        )
        Task.detached(priority: .utility) {
            await OriginalFrameArchive.shared.archive(frames, snapshot: snapshot)
        }
    }

    private func updateGestureDetection() {
        camera.previewPipeline.setGestureDetection(
            enabled: isViewfinderActive && gestureShutterEnabled && timerMode != .off
        ) {
            beginCapture()
        }
    }

    private func beginCapture() {
        guard isViewfinderActive else { return }
        if isVideoMode {
            toggleCCDVideoRecording()
            return
        }
        guard countdown == nil, captureProgress == nil, !camera.isCapturing else { return }
        guard timerMode.seconds > 0 else {
            capture()
            return
        }
        countdownTask = Task { @MainActor in
            for value in stride(from: timerMode.seconds, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                countdown = value
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            countdown = nil
            countdownTask = nil
            capture()
        }
    }

    private func toggleCCDVideoRecording() {
        if camera.isRecordingVideo {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
            finishCCDVideoRecording()
        } else {
            guard ProductAccess.canRecordVideo(isFullUnlocked: purchaseStore.isFullUnlocked) else {
                paywallSource = .camera
                showUpgrade = true
                return
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
            Task { @MainActor in
                guard scenePhase == .active else { return }
                let started = await camera.startCCDVideoRecording(
                    quality: videoQuality,
                    aspectRatio: aspectRatio,
                    dateStamp: dateStampEnabled
                )
                if !started && scenePhase == .active {
                    showToast("Couldn’t start cinema video recording.")
                }
            }
        }
    }

    private func finishCCDVideoRecording() {
        let look = selectedLook
        let quality = videoQuality
        Task { @MainActor in
            guard camera.isRecordingVideo else { return }
            guard let url = await camera.stopCCDVideoRecording() else {
                statusMessage = "Couldn’t finish cinema video recording."
                return
            }
            recordedVideoURL = url
            TelemetryService.send("videoRecorded", parameters: [
                "look": look.shortName,
                "quality": quality.rawValue,
            ])
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        withAnimation(.easeOut) { countdown = nil }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func capture() {
        // A hardware shutter, the open-hand gesture, or a paired remote can all
        // arrive while a capture is still running; ignore them instead of
        // surfacing a spurious "Couldn’t take this photo." alert.
        guard countdown == nil, captureProgress == nil, !camera.isCapturing, !isProcessingCapture else { return }
        guard !blockIfStorageCritical() else { return }
        guard !rollIsFullInsteadOfCapture() else { return }
        isProcessingCapture = true
        triggerBodyShutterHaptic(for: selectedLook)
        let suppressesShutterAudio = captureMode == .moment
            || (captureMode == .standard && filmLivePhotoEnabled && !isTrialLook)
        if !suppressesShutterAudio {
            ShutterSoundPlayer.shared.play(for: selectedLook, flashed: camera.flashMode == .on || displayedFlashMode == .on)
        }
        withAnimation(.easeOut(duration: 0.06)) { shutterFlash = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(85))
            withAnimation(.easeInOut(duration: 0.18)) { shutterFlash = false }
        }
        let isTrial = !purchaseStore.canCaptureFull(selectedLook)
        let fastBackgroundPath = captureMode == .standard && purchaseStore.canUse(selectedLook) && (!capturePreviewEnabled || delayedRollEnabled)
        if fastBackgroundPath {
            captureFastStandardInBackground()
            return
        }
        Task {
            defer { isProcessingCapture = false }
            do {
                let result = try await performCapture(isTrial: isTrial)
                await presentResult(result, wasTrial: isTrial)
            } catch {
                #if DEBUG
                print("[PocketCCD] beginCapture error: \(error)")
                #endif
                let nsErr = error as NSError
                TelemetryService.send("captureFailed", parameters: [
                    "stage": "beginCapture",
                    "look": selectedLook.badgeCode,
                    "mode": captureMode.rawValue,
                    "error_domain": nsErr.domain,
                    "error_code": String(nsErr.code),
                ])
                statusMessage = "Couldn’t take this photo."
            }
        }
    }

    /// Fast point-and-shoot path when Capture Preview is off: unlocks the
    /// shutter as soon as AVFoundation delivers the exposure, then runs CCD
    /// rendering and roll persistence in the background without Vision scoring.
    private func captureFastStandardInBackground() {
        let capturedAt = Date()
        let look = selectedLook
        let recipe = entitledRecipe
        let shouldMirror = camera.cameraPosition == .front
        let focalCrop = CGFloat(focalLengthRaw) / 35.0
        let stampFormat = dateStampFormat
        let ratio = aspectRatio
        let sensor = activeSensor
        let stamp = dateStampEnabled
        let hasHardwareFlash = camera.cameraPosition == .back && camera.isFlashAvailable
        let useSelfieFill = camera.cameraPosition == .front && displayedFlashMode == .on
        let wantsFilmLive = filmLivePhotoEnabled && !isTrialLook
        inFlightRollWrites += 1

        Task {
            var exposureReleased = false
            var startedLiveClip = false
            do {
                let photo: CapturedPhoto
                if useSelfieFill && beginSelfieFillLight() {
                    defer { endSelfieFillLight() }
                    try await Task.sleep(for: .milliseconds(250))
                    guard selfieFillLight != nil else { throw CameraIssue.captureFailed }
                    photo = try await camera.capture(flashMode: .off)
                } else {
                    photo = try await camera.capture(flashMode: nil)
                }

                // Capture the Film Live motion clip silently in the background AFTER
                // the still exposure finishes — never triggers video-recording UI,
                // never reconfigures the camera session, and never stalls frames.
                var liveVideoURL: URL?
                let liveStillTimeOffset: TimeInterval = 0.05
                if wantsFilmLive {
                    startedLiveClip = camera.startSilentLiveClip(
                        aspectRatio: ratio,
                        dateStamp: stamp
                    )
                    if startedLiveClip {
                        try? await Task.sleep(for: .milliseconds(1200))
                        liveVideoURL = await camera.stopSilentLiveClip()
                        startedLiveClip = false
                    }
                }

                // Hardware exposure is complete; unlock the shutter immediately
                // while rendering and disk writes finish in the background.
                isProcessingCapture = false
                exposureReleased = true

                if ProductAccess.canUse(look, isFullUnlocked: purchaseStore.isFullUnlocked) {
                    archiveOriginalFrames([(0, photo)], plan: [(.standard, nil)], at: capturedAt, look: look, mode: .standard)
                }

                let didFlash = hasHardwareFlash && Self.flashFired(in: photo.originalData)
                guard let rendered = await renderCapture(
                    photo.image,
                    look: look, recipe: recipe,
                    dateStamp: stamp,
                    aspectRatio: ratio,
                    sensor: sensor,
                    colorAnchor: nil,
                    consistencyStrength: 0,
                    stampDate: capturedAt,
                    stampFormat: stampFormat,
                    flash: didFlash ? 1 : 0,
                    focalCrop: focalCrop,
                    mirror: shouldMirror,
                    conditions: photo.metadata.imagingConditions
                ) else { throw CameraIssue.captureFailed }

                let frame = CapturedFrame(
                    image: rendered,
                    role: .standard,
                    assessment: .empty,
                    metadata: photo.metadata,
                    originalImage: shouldMirror ? photo.image.mirroredForSelfie() : photo.image
                )
                let result = CaptureResult(
                    mode: .standard,
                    camera: look,
                    createdAt: capturedAt,
                    frames: [frame],
                    suggestedIndex: 0,
                    momentVideoURL: liveVideoURL,
                    recipeName: recipe?.name,
                    isFilmLivePhoto: liveVideoURL != nil,
                    livePhotoStillTime: liveStillTimeOffset
                )
                await presentResult(result, wasTrial: false)
                inFlightRollWrites = max(0, inFlightRollWrites - 1)
            } catch {
                #if DEBUG
                print("[PocketCCD] fastCapture error: \(error)")
                #endif
                let nsErr = error as NSError
                TelemetryService.send("captureFailed", parameters: [
                    "stage": "fastCapture",
                    "look": selectedLook.badgeCode,
                    "mode": captureMode.rawValue,
                    "error_domain": nsErr.domain,
                    "error_code": String(nsErr.code),
                ])
                if startedLiveClip {
                    if let orphan = await camera.stopSilentLiveClip() {
                        try? FileManager.default.removeItem(at: orphan)
                    }
                }
                if !exposureReleased { isProcessingCapture = false }
                inFlightRollWrites = max(0, inFlightRollWrites - 1)
                statusMessage = "Couldn’t take this photo."
            }
        }
    }

    private func beginDualMemory() {
        showSettings = false
        guard captureProgress == nil, !camera.isCapturing, !isProcessingCapture else { return }
        guard !blockIfStorageCritical() else { return }
        guard !rollIsFullInsteadOfCapture() else { return }
        let look = selectedLook
        let recipe = entitledRecipe
        let wasTrial = isTrialLook
        let ratio = aspectRatio
        let sensor = activeSensor
        let stamp = dateStampEnabled
        let stampFormat = dateStampFormat
        showSettings = false
        captureProgress = (1, 2)
        Task {
            defer { captureProgress = nil }
            do {
                let rearPhoto: CapturedPhoto
                let frontPhoto: CapturedPhoto
                if DualMemoryController.isSimultaneousSupported {
                    await camera.stopAndWait()
                    do {
                        (rearPhoto, frontPhoto) = try await dualMemory.capture()
                    } catch {
                        await camera.start()
                        throw error
                    }
                    await camera.start()
                } else {
                    // Dismissing Settings pushes the camera page out of view,
                    // which stops the session. Without this wait the first
                    // sequential capture always failed `isSessionRunning()`.
                    await camera.ensureRunning()
                    let pair = try await SequentialDualCapture.capture(
                        initialPosition: camera.cameraPosition,
                        switchTo: { position in
                            if camera.cameraPosition != position { await camera.switchCamera() }
                            guard camera.cameraPosition == position else { throw CameraIssue.configurationFailed }
                        },
                        capturePhoto: { try await camera.capture(flashMode: .off) },
                        rearCaptured: { captureProgress = (2, 2) }
                    )
                    rearPhoto = pair.rear
                    frontPhoto = pair.front
                }
                let rear = rearPhoto.image
                let front = frontPhoto.image.mirroredForSelfie()
                let capturedAt = Date()
                let sample = await Task.detached(priority: .userInitiated) {
                    CaptureColorAnchor.measure(rear, aspectRatio: ratio)
                }.value
                let anchor = sample.map { wasTrial ? $0 : rollStore.colorAnchor(for: look, sample: $0) }
                guard let renderedRear = await renderCapture(
                    rear, look: look, recipe: recipe, dateStamp: stamp, aspectRatio: ratio, sensor: sensor,
                    colorAnchor: anchor, consistencyStrength: 0.14, stampDate: capturedAt,
                    stampFormat: stampFormat, conditions: rearPhoto.metadata.imagingConditions
                ), let renderedFront = await renderCapture(
                    front, look: look, recipe: recipe, dateStamp: stamp, aspectRatio: ratio, sensor: sensor,
                    colorAnchor: anchor, consistencyStrength: 0.14, stampDate: capturedAt,
                    stampFormat: stampFormat, conditions: frontPhoto.metadata.imagingConditions
                ) else { throw CameraIssue.captureFailed }
                let assessments = await FrameAnalyzer.assessAll([renderedRear, renderedFront])
                let frames = [
                    CapturedFrame(image: renderedRear, role: .standard, assessment: assessments[0], metadata: rearPhoto.metadata),
                    CapturedFrame(image: renderedFront, role: .reaction, assessment: assessments[1], metadata: frontPhoto.metadata)
                ]
                await presentResult(CaptureResult(mode: .flashPair, camera: look, createdAt: capturedAt, frames: frames, suggestedIndex: 0, recipeName: recipe?.name), wasTrial: wasTrial)
            } catch {
                let nsErr = error as NSError
                TelemetryService.send("captureFailed", parameters: [
                    "stage": "dualMemory",
                    "look": selectedLook.badgeCode,
                    "error_domain": nsErr.domain,
                    "error_code": String(nsErr.code),
                ])
                statusMessage = "Couldn’t capture Dual Memory."
            }
        }
    }

    private func beginPairedCapture() {
        showSettings = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            // Settings can push the camera page out of view (which stops the
            // session); wait for it before firing the paired shutter.
            await camera.ensureRunning()
            beginCapture()
        }
    }

    /// Renders a full-resolution capture off the main actor. Every path that
    /// exports a frame goes through this helper so date-stamp format, mirroring
    /// and look parameters cannot drift apart again.
    private func renderCapture(
        _ image: UIImage,
        look: CCDLook,
        recipe: CustomRecipe?,
        dateStamp: Bool,
        aspectRatio: CaptureAspectRatio,
        sensor: SensorIdentity,
        colorAnchor: CaptureColorAnchor?,
        consistencyStrength: CGFloat,
        stampDate: Date,
        stampFormat: DateStampFormat,
        flash: Double = 0,
        focalCrop: CGFloat = 1,
        mirror: Bool = false,
        conditions: CaptureImagingConditions
    ) async -> UIImage? {
        let leakOn = entitledLightLeak
        let starOn = entitledStarburst
        let activeOpticalLens = opticalLens
        let grade: @Sendable () -> UIImage? = {
            let source = mirror ? image.mirroredForSelfie() : image
            let faces = (look.faceSkinProtection > 0 && conditions.faceRects.isEmpty)
                ? FrameAnalyzer.detectNormalizedFaces(in: source, aspectRatio: aspectRatio, focalCrop: focalCrop)
                : []
            guard let base = look.render(
                source,
                dateStamp: false,
                aspectRatio: aspectRatio,
                sensor: sensor,
                colorAnchor: colorAnchor,
                consistencyStrength: consistencyStrength,
                stampDate: stampDate,
                flash: flash,
                focalCrop: focalCrop,
                dateStampFormat: stampFormat,
                conditions: conditions.withFaceRects(faces),
                wideGamut: true
            ) else { return nil }
            let recipeGraded = RecipeFXPipeline.apply(
                to: base,
                recipe: recipe,
                lightLeakOverride: leakOn,
                starburstOverride: starOn,
                context: CCDLook.sharedRenderContext
            )
            let graded = OpticalLensRenderer.applyCapture(
                to: recipeGraded,
                lens: activeOpticalLens,
                context: CCDLook.sharedRenderContext
            )
            return dateStamp
                ? DateStampRenderer.addStamp(to: graded, camera: look, date: stampDate, stampFormat: stampFormat)
                : graded
        }
        return await FrameRenderQueue.shared.render(grade)
    }

    private func performCapture(isTrial: Bool) async throws -> CaptureResult {
        defer { captureProgress = nil }
        let capturedAt = Date()
        let look = selectedLook
        let recipe = entitledRecipe
        let mode = captureMode
        let shouldMirror = camera.cameraPosition == .front
        let focalCrop = CGFloat(focalLengthRaw) / 35.0
        let stampFormat = dateStampFormat
        if mode == .moment {
            return try await performMomentCapture()
        }
        let plan: [(FrameRole, AVCaptureDevice.FlashMode?)]
        switch mode {
        case .standard:
            plan = [(.standard, nil)]
        case .flashParty:
            plan = [(.flash, .on), (.flash, .on), (.flash, .on)]
        case .flashPair:
            plan = [(.ambient, .off), (.flash, .on)]
        case .flashSequence:
            plan = [(.ambient, .off), (.flash, .on), (.reaction, .off)]
        case .moment:
            plan = []
        }

        // Fire every exposure before processing the first one: otherwise the
        // ambient/flash/reaction frames were separated by JPEG decode, CCD
        // render and Vision scoring (0.5–1.5 s apart, not one moment).
        let capturedData: [(offset: Int, photo: CapturedPhoto)]
        let hasHardwareFlash = camera.cameraPosition == .back && camera.isFlashAvailable
        if plan.count > 1 {
            capturedData = try await camera.captureSequence(flashModes: plan.map(\.1))
        } else {
            if camera.cameraPosition == .front && displayedFlashMode == .on && beginSelfieFillLight() {
                defer { endSelfieFillLight() }
                // Let the display illuminate the subject before requesting the exposure.
                try await Task.sleep(for: .milliseconds(250))
                guard selfieFillLight != nil else { throw CameraIssue.captureFailed }
                capturedData = [(0, photo: try await camera.capture(flashMode: .off))]
            } else {
                capturedData = [(0, photo: try await camera.capture(flashMode: plan.first?.1 ?? nil))]
            }
        }
        if capturedData.count < plan.count {
            showToast("Captured \(capturedData.count) of \(plan.count) frames")
        }
        if !isTrial && ProductAccess.canUse(look, isFullUnlocked: purchaseStore.isFullUnlocked) {
            archiveOriginalFrames(capturedData, plan: plan, at: capturedAt, look: look, mode: mode)
        }

        var renderedFrames: [(image: UIImage, role: FrameRole, metadata: PhotoFrameMetadata)] = []
        var colorAnchor: CaptureColorAnchor?
        for (index, item) in capturedData.enumerated() {
            let step = plan[item.offset]
            // A single standard photo does not need a "CAPTURING 1/1" veil over
            // the viewfinder while it renders.
            if plan.count > 1 {
                captureProgress = (index + 1, plan.count)
            }
            let capturedPhoto = item.photo
            let ratio = aspectRatio
            let sensor = activeSensor
            let stamp = dateStampEnabled
            // Screen fill already lights the subject during capture. The
            // hard-flash grade is reserved for the hardware flash.
            let didFlash = hasHardwareFlash
                && (step.1 == .on || Self.flashFired(in: capturedPhoto.originalData))
            // A standard shot must use the same unanchored colour recipe as
            // live preview. Stabilization is only useful across a frame set.
            let strength = mode.consistencyStrength
            let prepared = try await Task.detached(priority: .userInitiated) { () throws -> (UIImage, CaptureColorAnchor?) in
                let capturedImage = capturedPhoto.image
                let normalized = shouldMirror ? capturedImage.mirroredForSelfie() : capturedImage
                // Standard capture has no cross-frame stabilization. Avoid an
                // unnecessary resize + area-average pass on every shutter.
                let sample = strength > 0
                    ? CaptureColorAnchor.measure(normalized, aspectRatio: ratio)
                    : nil
                return (normalized, sample)
            }.value
            let image = prepared.0
            if colorAnchor == nil, let sample = prepared.1 {
                colorAnchor = isTrial ? sample : rollStore.colorAnchor(for: look, sample: sample)
            }
            let anchor = strength > 0 ? colorAnchor : nil
            guard let rendered = await renderCapture(
                image,
                look: look, recipe: recipe,
                dateStamp: stamp,
                aspectRatio: ratio,
                sensor: sensor,
                colorAnchor: anchor,
                consistencyStrength: strength,
                stampDate: capturedAt,
                stampFormat: stampFormat,
                flash: didFlash ? 1 : 0,
                focalCrop: focalCrop,
                conditions: capturedPhoto.metadata.imagingConditions
            ) else { throw CameraIssue.captureFailed }
            renderedFrames.append((rendered, step.0, capturedPhoto.metadata))
        }

        // Vision analysis is independent per exposure. Run the small, bounded
        // set concurrently instead of adding each frame's latency serially.
        let assessments = await FrameAnalyzer.assessAll(renderedFrames.map(\.image))
        let frames = zip(renderedFrames, assessments).map { rendered, assessment in
            CapturedFrame(image: rendered.image, role: rendered.role, assessment: assessment, metadata: rendered.metadata)
        }

        guard let suggested = frames.indices.first else { throw CameraIssue.captureFailed }
        let bestIndex = frames.indices.dropFirst().reduce(suggested) { best, candidate in
            frames[candidate].ranksBefore(frames[best]) ? candidate : best
        }
        return CaptureResult(
            mode: mode,
            camera: look,
            createdAt: capturedAt,
            frames: frames,
            suggestedIndex: bestIndex,
            recipeName: recipe?.name
        )
    }

    private func performMomentCapture() async throws -> CaptureResult {
        captureProgress = (1, 1)
        let look = selectedLook
        let recipe = entitledRecipe
        let wasTrial = isTrialLook
        let capturedAt = Date()
        let shouldMirror = camera.cameraPosition == .front
        let conditions = camera.imagingConditions
        let ratio = aspectRatio
        let sensor = activeSensor
        let stamp = dateStampEnabled
        let stampFormat = dateStampFormat
        let focalCrop = CGFloat(focalLengthRaw) / 35.0
        let rawVideoURL = try await camera.recordMoment()
        // Candidates come from the untouched recording: the rendered movie
        // already carries the CCD recipe, and re-rendering its frames applied
        // bloom/grain twice and made stills disagree with the video.
        let asset = AVURLAsset(url: rawVideoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 30)
        generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 30)
        var renderedImages: [UIImage] = []
        var rollAnchor: CaptureColorAnchor?
        var videoBalanceGain: Double?
        for seconds in [0.35, 1.0, 1.65] {
            let (cgImage, _) = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600))
            let capturedStill = UIImage(cgImage: cgImage)
            let still = shouldMirror ? capturedStill.mirroredForSelfie() : capturedStill
            if videoBalanceGain == nil, let measured = CIImage(image: still) {
                // One measurement for the whole clip; matching the still path
                // and preventing per-frame white-balance flicker.
                videoBalanceGain = CCDLook.sceneBlueGain(measured)
            }
            if rollAnchor == nil {
                let sample = await Task.detached(priority: .userInitiated) {
                    CaptureColorAnchor.measure(still, aspectRatio: ratio)
                }.value
                if let sample {
                    rollAnchor = wasTrial ? sample : rollStore.colorAnchor(for: look, sample: sample)
                }
            }
            guard let rendered = await renderCapture(
                still,
                look: look, recipe: recipe,
                dateStamp: stamp,
                aspectRatio: ratio,
                sensor: sensor,
                colorAnchor: rollAnchor,
                consistencyStrength: 0.14,
                stampDate: capturedAt,
                stampFormat: stampFormat,
                focalCrop: focalCrop,
                conditions: conditions
            ) else { continue }
            renderedImages.append(rendered)
        }
        guard !renderedImages.isEmpty else { throw CameraIssue.captureFailed }

        // The video export and still-frame analysis consume independent inputs.
        // Running them together removes the sum of both waits from Moment mode.
        async let analyzed = FrameAnalyzer.assessAll(renderedImages)
        async let renderedVideo = MomentVideoRenderer.render(
            sourceURL: rawVideoURL,
            look: look,
            sensor: sensor,
            balanceGain: videoBalanceGain,
            aspectRatio: ratio,
            focalCrop: focalCrop,
            conditions: conditions,
            isFront: shouldMirror
        )
        let (assessments, videoURL) = try await (analyzed, renderedVideo)
        let frames = zip(renderedImages, assessments).map { image, assessment in
            CapturedFrame(image: image, role: .standard, assessment: assessment)
        }
        guard let firstIndex = frames.indices.first else { throw CameraIssue.captureFailed }
        let bestIndex = frames.indices.dropFirst().reduce(firstIndex) { best, candidate in
            frames[candidate].ranksBefore(frames[best]) ? candidate : best
        }
        return CaptureResult(
            mode: .moment,
            camera: look,
            createdAt: capturedAt,
            frames: frames,
            suggestedIndex: bestIndex,
            momentVideoURL: videoURL,
            recipeName: recipe?.name
        )
    }

    private func focus(at devicePoint: CGPoint, viewPoint: CGPoint) {
        camera.focus(at: devicePoint)
        focusPoint = viewPoint
        UISelectionFeedbackGenerator().selectionChanged()
        // Focusing is a direct-manipulation gesture: drop the preview's long
        // edge while it settles, then restore it.
        camera.previewPipeline.setInteraction(active: true)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            camera.previewPipeline.setInteraction(active: false)
        }
        scheduleFocusDismiss(after: .milliseconds(1600), matching: viewPoint)
    }

    private func lockAEAF(at devicePoint: CGPoint, viewPoint: CGPoint) {
        focusDismissTask?.cancel()
        camera.lockFocusAndExposure(at: devicePoint)
        focusPoint = viewPoint
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func handleViewfinderExposureDrag(delta: CGFloat, active: Bool) {
        isDraggingViewfinderEV = active
        if active {
            focusDismissTask?.cancel()
            if delta != 0 {
                let updated = min(max(camera.exposureBias + Float(delta), -2), 2)
                camera.setExposureBias(updated)
            }
        } else if !camera.isAEAFlocked, let point = focusPoint {
            scheduleFocusDismiss(after: .milliseconds(1200), matching: point)
        }
    }

    private func scheduleFocusDismiss(after delay: Duration, matching point: CGPoint) {
        focusDismissTask?.cancel()
        focusDismissTask = Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, !camera.isAEAFlocked, !isDraggingViewfinderEV else { return }
            if focusPoint == point { focusPoint = nil }
        }
    }

    private var dateStampFormat: DateStampFormat {
        DateStampFormat(rawValue: dateStampFormatRaw) ?? .dayMonthYear
    }

    private var entitledRecipe: CustomRecipe? {
        purchaseStore.isFullUnlocked ? recipeStore.activeRecipe : nil
    }

    private var entitledLightLeak: Bool { purchaseStore.isFullUnlocked && lightLeakEnabled }
    private var entitledStarburst: Bool { purchaseStore.isFullUnlocked && starburstEnabled }

    private var isTrialLook: Bool {
        !purchaseStore.canCaptureFull(selectedLook)
    }

    private var activeSensor: SensorIdentity {
        sensorFingerprintEnabled ? .current() : .generic
    }

    /// Imported photos keep their own capture date so the date stamp does not
    /// claim a 2019 photo was taken today.
    nonisolated static func captureDate(in data: Data) -> Date {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let raw = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return .now }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: raw) ?? .now
    }

    /// Moment clips live in tmp and are intentionally not deleted when the
    /// result sheet closes (a failed roll write can re-open it). Sweep files
    /// older than a day instead, so tmp cannot grow without bound.
    private nonisolated static func purgeStaleMomentVideos() {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
        guard let urls = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        for url in urls where url.lastPathComponent.hasPrefix("PocketMoment-") {
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            if modified < cutoff {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    /// EXIF Flash is a bit field; bit zero records whether the tube actually
    /// fired. This matters for `.auto`, where the requested mode alone cannot
    /// tell the renderer whether it needs highlight protection.
    nonisolated static func flashFired(in data: Data?) -> Bool {
        guard let data,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let raw = exif[kCGImagePropertyExifFlash] as? NSNumber else { return false }
        return raw.intValue & 1 == 1
    }

    private func importPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let look = selectedLook
        let recipe = entitledRecipe
        let wasTrial = isTrialLook
        // Clear immediately: a failed transfer used to leave the same item
        // selected, so re-picking it never fired onChange again.
        pickedItem = nil
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                statusMessage = "Couldn’t open this photo."
                return
            }
            let importedAt = Self.captureDate(in: data)
            let source = CGImageSourceCreateWithData(data as CFData, nil)
            let properties = source.flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [String: Any] } ?? [:]
            let conditions = PhotoFrameMetadata(properties).imagingConditions
            let ratio = aspectRatio
            let sensor = activeSensor
            let stamp = dateStampEnabled
            let stampFormat = dateStampFormat
            let sample = await Task.detached(priority: .userInitiated) {
                CaptureColorAnchor.measure(image, aspectRatio: ratio)
            }.value
            let anchor = sample.map { wasTrial ? $0 : rollStore.colorAnchor(for: look, sample: $0) }
            guard let rendered = await renderCapture(
                    image,
                    look: look, recipe: recipe,
                    dateStamp: stamp,
                    aspectRatio: ratio,
                    sensor: sensor,
                    colorAnchor: anchor,
                    consistencyStrength: 0.14,
                    stampDate: importedAt,
                    stampFormat: stampFormat,
                    conditions: conditions
                  ) else {
                statusMessage = "Couldn’t open this photo."
                return
            }
            TelemetryService.send("photoImported", parameters: ["look": look.badgeCode])
            dismissedLibraryTryPrompt = true
            let frame = CapturedFrame(
                image: rendered,
                role: .standard,
                assessment: await FrameAnalyzer.assess(rendered),
                originalImage: image
            )
            await presentResult(CaptureResult(
                mode: .standard,
                camera: look,
                createdAt: importedAt,
                frames: [frame],
                suggestedIndex: 0,
                recipeName: recipe?.name
            ), wasTrial: wasTrial, forcePreview: true)
            pickedItem = nil
        }
    }

    private func consumeFreeSaveIfNeeded(for result: CaptureResult) {
        guard !purchaseStore.canUse(result.camera),
              !consumedTrialResultIDs.contains(result.id) else { return }
        consumedTrialResultIDs.insert(result.id)
        let remaining = purchaseStore.consumeFreeSave(for: result.camera)
        if remaining > 0 {
            showToast("Pro trial · \(remaining) free saves left")
        } else {
            showToast("Last free \(result.camera.badgeCode) save — unlock for unlimited")
        }
    }

    private func presentResult(_ incomingResult: CaptureResult, wasTrial: Bool, forcePreview: Bool = false) async {
        // Half-Frame 17mm 2-shot storytelling: first shutter winds frame 1/2,
        // second shutter automatically stitches both frames into a 35mm diptych.
        var rawResult = incomingResult
        if opticalLens == .halfFrame, rawResult.mode == .standard, !forcePreview, !rawResult.isFilmLivePhoto {
            let current = rawResult.suggestedFrame
            if let first = pendingHalfFrame {
                pendingHalfFrame = nil
                let stitchedImage = await Task.detached(priority: .userInitiated) {
                    OpticalLensRenderer.stitchHalfFrame(left: first.image, right: current.image)
                }.value
                let stitchedOriginal: UIImage?
                if let origL = first.original, let origR = current.originalImage {
                    stitchedOriginal = await Task.detached(priority: .userInitiated) {
                        OpticalLensRenderer.stitchHalfFrame(left: origL, right: origR)
                    }.value
                } else {
                    stitchedOriginal = nil
                }
                let combinedFrame = CapturedFrame(
                    image: stitchedImage,
                    role: .standard,
                    qualityScore: current.qualityScore,
                    eyeOpenness: current.eyeOpenness,
                    sharpness: current.sharpness,
                    hasFaces: current.hasFaces,
                    rescue: current.rescue,
                    metadata: current.metadata,
                    originalImage: stitchedOriginal
                )
                rawResult = CaptureResult(
                    mode: .standard,
                    camera: rawResult.camera,
                    createdAt: rawResult.createdAt,
                    frames: [combinedFrame],
                    suggestedIndex: 0,
                    momentVideoURL: nil,
                    recipeName: rawResult.recipeName,
                    hasBakedFrame: true
                )
            } else {
                pendingHalfFrame = (image: current.image, original: current.originalImage, metadata: current.metadata)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                showToast("HALF 1/2 · Shoot 2nd frame")
                return
            }
        }

        // Apply the user's selected frame style (Gallery White/Dark, Recipe Card, Instant,
        // 35mm Film, Digicam) right at capture finish so preview, roll, and saved Photos all match.
        let selectedStyle = ShareFrameStyle(rawValue: shareFrameStyleRaw) ?? .none
        let effectiveStyle: ShareFrameStyle = rawResult.camera == .instant ? .polaroid : selectedStyle
        let activeRecipe = recipeStore.activeRecipe
        let immutableRaw = rawResult
        let result: CaptureResult
        if shareBorderEnabled, effectiveStyle != .none, !immutableRaw.hasBakedFrame, !immutableRaw.isFilmLivePhoto {
            let framedFrames = await Task.detached(priority: .userInitiated) {
                immutableRaw.frames.map { frame -> CapturedFrame in
                    let framed: UIImage
                    if effectiveStyle == .recipeCard, let activeRecipe {
                        framed = RecipeCardRenderer.render(
                            recipe: activeRecipe,
                            sample: frame.image,
                            opticalReadout: frame.metadata?.opticalReadout,
                            date: immutableRaw.createdAt
                        )
                    } else {
                        framed = StylizedFrameRenderer.render(
                            frame.image,
                            style: effectiveStyle,
                            camera: immutableRaw.camera,
                            date: immutableRaw.createdAt,
                            recipeName: immutableRaw.recipeName,
                            opticalReadout: frame.metadata?.opticalReadout
                        )
                    }
                    return frame.withImage(framed)
                }
            }.value
            result = CaptureResult(
                mode: immutableRaw.mode,
                camera: immutableRaw.camera,
                createdAt: immutableRaw.createdAt,
                frames: framedFrames,
                suggestedIndex: immutableRaw.suggestedIndex,
                momentVideoURL: immutableRaw.momentVideoURL,
                recipeName: immutableRaw.recipeName,
                hasBakedFrame: true
            )
        } else {
            result = immutableRaw
        }

        let needsAllowance = !purchaseStore.canUse(result.camera)
        let isTrial = needsAllowance && (wasTrial || purchaseStore.remainingFreeSaves(for: result.camera) <= pendingFreeSaveIDs.count)
        let reservesSave = needsAllowance && !isTrial
        if reservesSave { pendingFreeSaveIDs.insert(result.id) }
        defer { if reservesSave { pendingFreeSaveIDs.remove(result.id) } }
        let presentation = ResultPresentation(result: result, isTrial: isTrial)
        TelemetryService.send("captureRendered", parameters: [
            "look": result.camera.badgeCode,
            "lens": opticalLens.badgeCode,
            "mode": result.mode.rawValue,
            "access": isTrial ? "previewOnly" : (needsAllowance ? "freeAllowance" : "available"),
            "livePhoto": result.isFilmLivePhoto ? "true" : "false",
            "isPro": purchaseStore.isFullUnlocked ? "true" : "false",
            "hasRecipe": result.recipeName != nil ? "true" : "false",
            "cameraPosition": camera.cameraPosition == .front ? "front" : "back",
        ])
        if !isTrial {
            let source = result.suggestedFrame.image
            let thumb = await Task.detached(priority: .utility) {
                source.preparingThumbnail(of: CGSize(width: 96, height: 96))
            }.value
            lastCaptureThumbnail = thumb ?? source
        }
        // Photos go straight into the Pocket Roll by default unless Capture
        // Preview is turned on in Settings. Trial frames (not stored in roll)
        // and Moment clips (temporary video) still open the preview sheet.
        // Show the darkroom result reveal automatically for a new user's first
        // two shots (and always for library imports) so they immediately feel
        // the 35mm transformation and can hold-to-compare against the original.
        let isDelayed = delayedRollEnabled && result.mode != .moment && !isTrial
        let isFirstShotsReveal = ProductMetrics.count(.captureCompleted) < 2 && !isDelayed
        let shouldShowPreview = forcePreview || isTrial || result.mode == .moment || isFirstShotsReveal || (capturePreviewEnabled && !isDelayed)
        presentation.isAutoSaving = autoSaveEnabled && !isTrial
        if !isTrial {
            presentation.rollTask = Task { await storeInRoll(presentation) }
        }
        if shouldShowPreview { presentPreview(presentation) }

        if presentation.isAutoSaving {
            let save = Task { @MainActor in
                let saved: Bool
                if result.isFilmLivePhoto, let liveURL = result.momentVideoURL {
                    saved = await camera.saveLivePhoto(
                        image: result.suggestedFrame.image,
                        videoURL: liveURL,
                        capturedAt: result.createdAt,
                        metadata: result.suggestedFrame.metadata,
                        look: result.camera,
                        recipeName: result.recipeName,
                        stillImageTime: result.livePhotoStillTime
                    )
                    if !shouldShowPreview {
                        if let rollTask = presentation.rollTask { _ = await rollTask.value }
                        try? FileManager.default.removeItem(at: liveURL)
                    }
                    if saved {
                        showToast("Saved Film Live Photo")
                    }
                } else {
                    saved = await camera.save(
                        result.suggestedFrame.image,
                        capturedAt: result.createdAt,
                        metadata: result.suggestedFrame.metadata,
                        look: result.camera,
                        recipeName: result.recipeName
                    )
                }
                if saved { consumeFreeSaveIfNeeded(for: result) }
                presentation.wasSaved = saved
                presentation.isAutoSaving = false
            }
            if needsAllowance { await save.value }
        }
        if let rollTask = presentation.rollTask {
            let stored = await rollTask.value
            presentation.rollTask = nil
            if !stored { presentPreview(presentation) }
        }
    }

    private func presentPreview(_ presentation: ResultPresentation) {
        if let currentResult {
            guard currentResult !== presentation,
                  !queuedResults.contains(where: { $0 === presentation }) else { return }
            queuedResults.append(presentation)
        } else {
            currentResult = presentation
            showResult = true
        }
    }

    private func canKeepResult(_ presentation: ResultPresentation) -> Bool {
        let result = presentation.result
        if purchaseStore.canUse(result.camera) { return true }
        guard !presentation.isTrial else { return false }
        return consumedTrialResultIDs.contains(result.id)
            || pendingFreeSaveIDs.contains(result.id)
            || purchaseStore.remainingFreeSaves(for: result.camera) > pendingFreeSaveIDs.count
    }

    /// Split out of `body`: the result screen's initialiser is large enough that
    /// inlining it pushed the whole camera screen past the type checker's limit.
    @ViewBuilder
    private var resultCover: some View {
        if let presentation = currentResult {
            let captureResult = presentation.result
            PhotoResultView(
                result: captureResult,
                initiallySaved: presentation.wasSaved,
                autoSaved: presentation.wasSaved,
                isAutoSaving: presentation.isAutoSaving,
                sensor: activeSensor,
                pairedCapture: pairedCapture,
                onSave: { image, frame in
                    guard canKeepResult(presentation) else { return false }
                    let saved = await camera.save(
                        image,
                        capturedAt: captureResult.createdAt,
                        metadata: frame.metadata,
                        look: captureResult.camera,
                        recipeName: captureResult.recipeName
                    )
                    if saved && !presentation.isTrial { consumeFreeSaveIfNeeded(for: captureResult) }
                    return saved
                },
                onSaveVideo: {
                    guard canKeepResult(presentation) else { return false }
                    let saved = await camera.saveVideo(at: $0, capturedAt: captureResult.createdAt)
                    if saved && !presentation.isTrial { consumeFreeSaveIfNeeded(for: captureResult) }
                    return saved
                },
                onSaveLivePhoto: { image, video in
                    guard canKeepResult(presentation) else { return false }
                    let saved = await camera.saveLivePhoto(
                        image: image,
                        videoURL: video,
                        capturedAt: captureResult.createdAt,
                        metadata: captureResult.suggestedFrame.metadata,
                        look: captureResult.camera,
                        recipeName: captureResult.recipeName,
                        stillImageTime: captureResult.livePhotoStillTime
                    )
                    if saved && !presentation.isTrial { consumeFreeSaveIfNeeded(for: captureResult) }
                    return saved
                },
                onUpdateNote: { note, frame in
                    if let task = presentation.rollTask { _ = await task.value }
                    if let entryID = presentation.entryIDs[frame.id] {
                        return rollStore.updateNote(note, forEntryID: entryID)
                    }
                    guard purchaseStore.isFullUnlocked, presentation.isTrial || presentation.rollSaveFailed else { return false }
                    let receipt = await rollStore.addFrames(
                        [frame], camera: captureResult.camera, mode: captureResult.mode,
                        createdAt: captureResult.createdAt
                    )
                    presentation.entryIDs.merge(receipt.entryIDs) { _, new in new }
                    guard receipt.isComplete, let entryID = receipt.entryIDs[frame.id] else { return false }
                    return rollStore.updateNote(note, forEntryID: entryID)
                },
                existingNote: { frameID in
                    if let task = presentation.rollTask { _ = await task.value }
                    guard let entryID = presentation.entryIDs[frameID] else { return "" }
                    guard let entry = rollStore.entry(withID: entryID) else { return nil }
                    return entry.note ?? ""
                },
                keepsNegative: keepOriginalFrames,
                isTrial: !canKeepResult(presentation),
                rollSaveFailed: presentation.rollSaveFailed
            )
        }
    }

    private func storeInRoll(_ presentation: ResultPresentation) async -> Bool {
        let result = presentation.result
        // Encoding yields off the main actor, but callers await the receipt.
        let frames = result.mode == .moment ? [result.suggestedFrame] : result.frames
        let activeLensRaw = (opticalLens != .standard && opticalLens != .halfFrame) ? opticalLens.rawValue : nil
        let receipt = await rollStore.addFrames(
            frames,
            camera: result.camera,
            mode: result.mode,
            createdAt: result.createdAt,
            liveVideoURL: result.isFilmLivePhoto ? result.momentVideoURL : nil,
            livePhotoStillTime: result.isFilmLivePhoto ? result.livePhotoStillTime : nil,
            opticalLensRaw: activeLensRaw
        )
        presentation.entryIDs.merge(receipt.entryIDs) { _, new in new }
        presentation.rollSaveFailed = !receipt.isComplete
        let failureReason: String
        switch receipt.failure {
        case .full: failureReason = "rollFull"
        case .storage: failureReason = "lowStorage"
        case .write: failureReason = "fileWrite"
        case .index: failureReason = "indexWrite"
        case nil: failureReason = "none"
        }
        TelemetryService.send("saveResult", parameters: [
            "look": result.camera.badgeCode,
            "destination": "pocketRoll",
            "outcome": receipt.isComplete ? "success" : (receipt.storedCount > 0 && receipt.failure != .index ? "partial" : "failed"),
            "reason": failureReason,
            "mode": result.mode.rawValue,
        ])
        if !receipt.isComplete {
            TelemetryService.send("rollWriteFailed", parameters: [
                "look": result.camera.badgeCode,
                "reason": failureReason,
                "mode": result.mode.rawValue,
            ])
        }
        if receipt.storedCount > 0 { consumeFreeSaveIfNeeded(for: result) }
        switch receipt.failure {
        case .full:
            showToast(receipt.storedCount == 0
                ? "Film roll is full — start a new roll in Settings"
                : "Film roll is full — saved \(receipt.storedCount) of \(receipt.requestedCount) frames")
        case .storage:
            showToast("Not enough storage — develop this roll or clear negatives.")
        case .write:
            showToast("Couldn’t save to the roll. Save this photo to Photos.")
        case .index:
            showToast("Couldn’t confirm this photo in the roll. Save it to Photos.")
        case nil:
            break
        }
        if receipt.isComplete, let scene = calibrationStore.record(
            image: result.suggestedFrame.image, look: result.camera, lens: camera.selectedLens,
            exposureBias: camera.exposureBias, iso: camera.manualISO,
            shutterSeconds: camera.shutterSeconds, whiteBalanceKelvin: camera.whiteBalanceKelvin
        ) {
            showToast("Recorded benchmark \(scene.rawValue) — \(calibrationStore.count(for: scene))/3")
        }
        pairedCapture.send(image: result.suggestedFrame.image)
        ProductMetrics.record(.captureCompleted)
        let completedCaptures = ProductMetrics.count(.captureCompleted)
        if receipt.isComplete && completedCaptures >= 3 && !isProcessingCapture {
            ReviewPromptCoordinator.requestIfEligible(delay: .milliseconds(1400)) {
                requestReview()
            }
        }
        return receipt.isComplete
    }

    private func triggerFilmWhisper() {
        filmWhisperTask?.cancel()
        let nextFrame = min(rollStore.entries.count + 1, rollCapacity)
        let text = "\(selectedLook.badgeCode)  ·  FRAME \(String(format: "%02d", nextFrame)) / \(rollCapacity)"
        withAnimation(.easeOut(duration: 0.22)) {
            filmWhisperText = text
        }
        filmWhisperTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.35)) {
                filmWhisperText = nil
            }
        }
    }

    /// Single crisp, light shutter tap — refined and understated without
    /// distracting multi-stage or heavy vibrations.
    private func triggerBodyShutterHaptic(for _: CCDLook) {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.prepare()
        gen.impactOccurred(intensity: 0.65)
    }

    private func showToast(_ message: LocalizedStringResource) {
        withAnimation(.snappy) { toastMessage = message }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            if toastMessage == message {
                withAnimation(.easeOut) { toastMessage = nil }
            }
        }
    }
}

private extension UIImage {
    /// Produces an orientation-normalized pixel buffer matching the mirrored selfie preview.
    func mirroredForSelfie() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.translateBy(x: size.width, y: 0)
            context.cgContext.scaleBy(x: -1, y: 1)
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

