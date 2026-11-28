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
    @AppStorage("dateStampEnabled") private var dateStampEnabled = true
    @AppStorage("gridEnabled") private var gridEnabled = true
    @AppStorage("captureAspectRatio") private var aspectRatio = CaptureAspectRatio.fourThree
    /// 35 mm or 50 mm. 50 mm is a centre crop of the same CCD frame, set in
    /// Camera Setup rather than next to the shutter, so the camera keeps its
    /// one-lens identity.
    @AppStorage("cameraFocalLength") private var focalLengthRaw = 35
    @AppStorage("dateStampFormat") private var dateStampFormatRaw = "dayMonthYear"
    @AppStorage("autoSaveEnabled") private var autoSaveEnabled = false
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
    @AppStorage("shareFrameStyle") private var shareFrameStyleRaw = ShareFrameStyle.polaroid.rawValue
    @AppStorage("ccdVideoQuality") private var videoQualityRaw = CCDVideoQuality.hd1080.rawValue
    @AppStorage("pocketCCD.rollCapacity") private var rollCapacity = 24
    @State private var isVideoMode = false
    @State private var recordedVideoURL: URL?
    @State private var showRecipeStudio = false
    @State private var recipeStore = CustomRecipeStore.shared
    @State private var captureResult: CaptureResult?
    @State private var resultIsTrial = false
    /// Last frame, shown in the import slot the way a real compact camera shows
    /// the previous shot.
    @State private var lastCaptureThumbnail: UIImage?
    @State private var noteEntryIDByFrame: [UUID: UUID] = [:]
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
    @State private var selfieFillLight: (screen: UIScreen, brightness: CGFloat)?
    @State private var timerMode = CaptureTimer.off
    @State private var countdown: Int?
    @State private var countdownTask: Task<Void, Never>?
    @State private var showSettings = false
    @State private var showRoll = false
    @State private var resultWasSaved = false
    @State private var rollSaveFailed = false
    @State private var isAutoSavingResult = false
    @State private var autoSavingResultID: UUID?
    @State private var consumedTrialResultIDs: Set<UUID> = []
    @State private var captureProgress: (current: Int, total: Int)?
    @State private var isProcessingCapture = false
    @State private var inFlightRollWrites = 0
    @State private var toastMessage: LocalizedStringResource?
    @State private var purchaseStore = PurchaseStore.shared
    @State private var showUpgrade = false
    @State private var showRollFull = false
    @AppStorage("hasSeenCaptureGuide") private var hasSeenCaptureGuide = false
    @State private var showCaptureGuide = false
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase

    private var selfieFillColor: SelfieFillColor {
        SelfieFillColor(rawValue: selfieFillColorRaw) ?? .warm
    }

    private var videoQuality: CCDVideoQuality {
        CCDVideoQuality(rawValue: videoQualityRaw) ?? .hd1080
    }

    private var shareFrameStyleBinding: Binding<ShareFrameStyle> {
        Binding(
            get: { ShareFrameStyle(rawValue: shareFrameStyleRaw) ?? .polaroid },
            set: { shareFrameStyleRaw = $0.rawValue }
        )
    }

    init() {
        // Read the remembered body before the first frame so the viewfinder
        // never flashes A7 on the way to the camera the user actually uses.
        _selectedLook = State(initialValue: ShootingIdentity.look())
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
                    timerMode: $timerMode,
                    captureMode: $captureMode,
                    pickedItem: $pickedItem,
                    flashMode: displayedFlashMode,
                    isFlashAvailable: camera.cameraPosition == .front ? captureMode == .standard : camera.isFlashAvailable,
                    isFrontCamera: camera.cameraPosition == .front,
                    availableLenses: camera.availableLenses,
                    selectedLens: camera.selectedLens,
                    exposureBias: camera.exposureBias,
                    isCapturing: camera.isCapturing || captureProgress != nil || isProcessingCapture,
                    isVideoMode: $isVideoMode,
                    isRecordingVideo: camera.isRecordingVideo,
                    recordingDuration: camera.videoRecordingDuration,
                    videoQuality: videoQuality,
                    isProRAWActive: camera.isProRAWActive,
                    selfieFillColor: selfieFillColor,
                    hasActiveFX: recipeStore.activeRecipe != nil || lightLeakEnabled || starburstEnabled,
                    activeRecipeName: recipeStore.activeRecipe?.name,
                    isFullUnlocked: purchaseStore.isFullUnlocked,
                    lastThumbnail: lastCaptureThumbnail,
                    onLockedLook: { showUpgrade = true },
                    onToggleVideoQuality: {
                        videoQualityRaw = (videoQuality == .hd1080 ? CCDVideoQuality.lofi480 : .hd1080).rawValue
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
                    onShutter: beginCapture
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

            (selfieFillLight != nil ? selfieFillColor.swiftUIColor : Color.white)
                .opacity(selfieFillLight != nil ? 1 : (shutterFlash ? 0.82 : 0))
                .ignoresSafeArea()
                .allowsHitTesting(false)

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
            camera.previewPipeline.update(recipe: recipeStore.activeRecipe)
            camera.previewPipeline.update(lightLeak: lightLeakEnabled, starburst: starburstEnabled)
            pairedCapture.onRemoteShutter = { beginPairedCapture() }
            if !hasSeenCaptureGuide {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(650))
                    withAnimation(.snappy) { showCaptureGuide = true }
                }
            }
        }
        .onChange(of: gestureShutterEnabled) { _, _ in updateGestureDetection() }
        .onChange(of: timerMode) { _, _ in updateGestureDetection() }
        .onChange(of: sensorFingerprintEnabled) { _, enabled in
            camera.previewPipeline.update(sensorFingerprintEnabled: enabled)
        }
        .onChange(of: focalLengthRaw) { _, focal in
            camera.previewPipeline.update(focalCrop: CGFloat(focal) / 35.0)
        }
        .onChange(of: recipeStore.activeRecipeID) { _, _ in
            camera.previewPipeline.update(recipe: recipeStore.activeRecipe)
            if let base = recipeStore.activeRecipe?.baseLook {
                selectedLook = base
            }
        }
        .onChange(of: lightLeakEnabled) { _, _ in
            camera.previewPipeline.update(lightLeak: lightLeakEnabled, starburst: starburstEnabled)
        }
        .onChange(of: starburstEnabled) { _, _ in
            camera.previewPipeline.update(lightLeak: lightLeakEnabled, starburst: starburstEnabled)
        }
        .fullScreenCover(isPresented: $showRecipeStudio) {
            RecipeStudioSheet(
                baseLook: selectedLook,
                store: recipeStore,
                lightLeakEnabled: $lightLeakEnabled,
                starburstEnabled: $starburstEnabled,
                shareFrameStyle: shareFrameStyleBinding
            )
            .onDisappear {
                camera.previewPipeline.update(recipe: recipeStore.activeRecipe)
                camera.previewPipeline.update(lightLeak: lightLeakEnabled, starburst: starburstEnabled)
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { recordedVideoURL != nil },
            set: { if !$0 { recordedVideoURL = nil } }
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
            if !unlocked && !selectedLook.isFree { selectedLook = .amber }
        }
        .onChange(of: selectedLook) { _, look in
            ShootingIdentity.remember(look: look)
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
                endSelfieFillLight()
                // A timer running while the app is not visible would fire a
                // stale shutter the moment the user comes back.
                cancelCountdown()
            @unknown default:
                break
            }
        }
        .onDisappear {
            endSelfieFillLight()
            // A cancelled countdown task returns before clearing its state;
            // without this the overlay and shutter lock survived a navigation
            // push and only CANCEL could recover.
            countdownTask?.cancel()
            countdownTask = nil
            countdown = nil
            camera.stop()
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
            captureResult = nil
            noteEntryIDByFrame = [:]
        }) {
            resultCover
        }
        .navigationDestination(isPresented: $showSettings) {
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
        .fullScreenCover(isPresented: $showRoll) {
            NavigationStack {
                PocketRollView(store: rollStore)
            }
        }
        .fullScreenCover(isPresented: $showUpgrade) {
            UpgradeView(store: purchaseStore)
        }
        .overlay {
            PocketAlert(
                title: "POCKETCCD",
                message: statusMessage.map { String(localized: $0) } ?? "",
                isPresented: Binding(
                    get: { statusMessage != nil },
                    set: { if !$0 { statusMessage = nil } }
                )
            )
        }
        .overlay {
            PocketSheet("POCKET ROLL IS FULL", isPresented: $showRollFull) {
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
            onCycleAspectRatio: cycleAspectRatio,
            availableLenses: camera.availableLenses,
            selectedLens: camera.selectedLens,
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
            selectedLook = .amber
        }
        if camera.isFlashAvailable {
            camera.flashMode = ShootingIdentity.flash()
        }
        let rememberedLens = ShootingIdentity.lens()
        if camera.availableLenses.contains(rememberedLens) {
            await camera.switchLens(to: rememberedLens)
        }

        guard !ShootingIdentity.isFactoryDefault(
            look: selectedLook,
            flash: camera.flashMode,
            lens: camera.selectedLens
        ) else { return }

        // Say what was restored instead of silently changing the camera. Brand
        // tokens (A8, FLASH, 1×) stay untranslated by design.
        showToast(LocalizedStringResource(stringLiteral: String(localized: "RESUMED")
            + "  ·  "
            + ShootingIdentity.summary(
                look: selectedLook,
                flash: camera.flashMode,
                lens: camera.selectedLens
            )))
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
            enabled: gestureShutterEnabled && timerMode != .off
        ) {
            beginCapture()
        }
    }

    private func beginCapture() {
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
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            Task { @MainActor in
                if let url = await camera.stopCCDVideoRecording() {
                    recordedVideoURL = url
                    TelemetryService.send("videoRecorded", parameters: [
                        "look": selectedLook.shortName,
                        "quality": videoQuality.rawValue,
                    ])
                }
            }
        } else {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            Task { @MainActor in
                let started = await camera.startCCDVideoRecording(
                    quality: videoQuality,
                    aspectRatio: aspectRatio,
                    dateStamp: dateStampEnabled
                )
                if !started {
                    showToast("Couldn’t start CCD video recording.")
                }
            }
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
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        ShutterSoundPlayer.shared.play(for: selectedLook, flashed: camera.flashMode == .on || displayedFlashMode == .on)
        withAnimation(.easeOut(duration: 0.08)) { shutterFlash = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(.easeIn(duration: 0.16)) { shutterFlash = false }
        }
        let isTrial = !purchaseStore.canCaptureFull(selectedLook)
        let fastBackgroundPath = captureMode == .standard && !isTrial && (!capturePreviewEnabled || delayedRollEnabled)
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
        let shouldMirror = camera.cameraPosition == .front
        let focalCrop = CGFloat(focalLengthRaw) / 35.0
        let stampFormat = dateStampFormat
        let ratio = aspectRatio
        let sensor = activeSensor
        let stamp = dateStampEnabled
        let hasHardwareFlash = camera.cameraPosition == .back && camera.isFlashAvailable
        let useSelfieFill = camera.cameraPosition == .front && displayedFlashMode == .on
        inFlightRollWrites += 1

        Task {
            var exposureReleased = false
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
                    look: look,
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

                let frame = CapturedFrame(image: rendered, role: .standard, assessment: .empty, metadata: photo.metadata)
                let result = CaptureResult(mode: .standard, camera: look, createdAt: capturedAt, frames: [frame], suggestedIndex: 0)
                await presentResult(result, wasTrial: false)
                inFlightRollWrites = max(0, inFlightRollWrites - 1)
            } catch {
                if !exposureReleased { isProcessingCapture = false }
                inFlightRollWrites = max(0, inFlightRollWrites - 1)
                statusMessage = "Couldn’t take this photo."
            }
        }
    }

    private func beginDualMemory() {
        guard captureProgress == nil, !camera.isCapturing, !isProcessingCapture else { return }
        guard !blockIfStorageCritical() else { return }
        guard !rollIsFullInsteadOfCapture() else { return }
        let look = selectedLook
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
                    rear, look: look, dateStamp: stamp, aspectRatio: ratio, sensor: sensor,
                    colorAnchor: anchor, consistencyStrength: 0.14, stampDate: capturedAt,
                    stampFormat: stampFormat, conditions: rearPhoto.metadata.imagingConditions
                ), let renderedFront = await renderCapture(
                    front, look: look, dateStamp: stamp, aspectRatio: ratio, sensor: sensor,
                    colorAnchor: anchor, consistencyStrength: 0.14, stampDate: capturedAt,
                    stampFormat: stampFormat, conditions: frontPhoto.metadata.imagingConditions
                ) else { throw CameraIssue.captureFailed }
                let assessments = await FrameAnalyzer.assessAll([renderedRear, renderedFront])
                let frames = [
                    CapturedFrame(image: renderedRear, role: .standard, assessment: assessments[0], metadata: rearPhoto.metadata),
                    CapturedFrame(image: renderedFront, role: .reaction, assessment: assessments[1], metadata: frontPhoto.metadata)
                ]
                await presentResult(CaptureResult(mode: .flashPair, camera: look, createdAt: capturedAt, frames: frames, suggestedIndex: 0), wasTrial: wasTrial)
            } catch {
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
        let activeRecipe = recipeStore.activeRecipe
        let leakOn = lightLeakEnabled
        let starOn = starburstEnabled
        let grade: @Sendable () -> UIImage? = {
            let source = mirror ? image.mirroredForSelfie() : image
            let faces = (look.faceSkinProtection > 0 && conditions.faceRects.isEmpty)
                ? FrameAnalyzer.detectNormalizedFaces(in: source, aspectRatio: aspectRatio, focalCrop: focalCrop)
                : []
            guard let base = look.render(
                source,
                dateStamp: dateStamp,
                aspectRatio: aspectRatio,
                sensor: sensor,
                colorAnchor: colorAnchor,
                consistencyStrength: consistencyStrength,
                stampDate: stampDate,
                flash: flash,
                focalCrop: focalCrop,
                dateStampFormat: stampFormat,
                conditions: conditions.withFaceRects(faces)
            ) else { return nil }
            return RecipeFXPipeline.apply(
                to: base,
                recipe: activeRecipe,
                lightLeakOverride: leakOn,
                starburstOverride: starOn,
                context: ImagingColorPipeline.makeContext()
            )
        }
        return await FrameRenderQueue.shared.render(grade)
    }

    private func performCapture(isTrial: Bool) async throws -> CaptureResult {
        defer { captureProgress = nil }
        let capturedAt = Date()
        let look = selectedLook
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
                look: look,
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
            suggestedIndex: bestIndex
        )
    }

    private func performMomentCapture() async throws -> CaptureResult {
        captureProgress = (1, 1)
        let look = selectedLook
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
                look: look,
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
            momentVideoURL: videoURL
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
                    look: look,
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
            let frame = CapturedFrame(image: rendered, role: .standard, assessment: await FrameAnalyzer.assess(rendered))
            await presentResult(CaptureResult(
                mode: .standard,
                camera: look,
                createdAt: importedAt,
                frames: [frame],
                suggestedIndex: 0
            ), wasTrial: wasTrial)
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

    private func presentResult(_ result: CaptureResult, wasTrial: Bool) async {
        let isTrial = wasTrial && !purchaseStore.canUse(result.camera)
        resultIsTrial = isTrial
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
        let isDelayed = delayedRollEnabled && result.mode != .moment && !isTrial
        let shouldShowPreview = isTrial || result.mode == .moment || (capturePreviewEnabled && !isDelayed)
        resultWasSaved = false
        rollSaveFailed = false
        isAutoSavingResult = autoSaveEnabled && !isTrial
        autoSavingResultID = isAutoSavingResult ? result.id : nil
        if shouldShowPreview {
            captureResult = result
            showResult = true
        }
        // JPEG encoding and the Photos transaction can take noticeably longer
        // than presenting the already-rendered result. Keep the manual save
        // action disabled until this finishes so the asset cannot be duplicated.
        if isAutoSavingResult {
            Task { @MainActor in
                let saved = await camera.save(
                    result.suggestedFrame.image,
                    capturedAt: result.createdAt,
                    metadata: result.suggestedFrame.metadata
                )
                // An earlier save may finish after the user has already taken
                // another photo. Never apply that completion to the new result.
                guard autoSavingResultID == result.id else { return }
                resultWasSaved = saved
                isAutoSavingResult = false
                autoSavingResultID = nil
                if saved {
                    consumeFreeSaveIfNeeded(for: result)
                }
            }
        }
        if !isTrial {
            let stored = await storeInRoll(result)
            rollSaveFailed = !stored
            if stored {
                consumeFreeSaveIfNeeded(for: result)
            } else {
                // Preserve the pixels even if the result was dismissed while
                // encoding. A failed roll write must leave a direct-save copy.
                captureResult = result
                showResult = true
            }
        }
    }

    /// Note already saved for a frame, so the editor opens with it filled in.
    private func savedNote(forFrameID frameID: UUID) -> String {
        guard let entryID = noteEntryIDByFrame[frameID],
              let entry = rollStore.entries.first(where: { $0.id == entryID }) else { return "" }
        return entry.note ?? ""
    }

    /// Split out of `body`: the result screen's initialiser is large enough that
    /// inlining it pushed the whole camera screen past the type checker's limit.
    @ViewBuilder
    private var resultCover: some View {
        if let captureResult {
            PhotoResultView(
                result: captureResult,
                initiallySaved: resultWasSaved,
                autoSaved: resultWasSaved,
                isAutoSaving: isAutoSavingResult,
                sensor: activeSensor,
                pairedCapture: pairedCapture,
                onSave: { image, frame in
                    let saved = await camera.save(image, capturedAt: captureResult.createdAt, metadata: frame.metadata)
                    if saved && !resultIsTrial { consumeFreeSaveIfNeeded(for: captureResult) }
                    return saved
                },
                onSaveVideo: {
                    let saved = await camera.saveVideo(at: $0, capturedAt: captureResult.createdAt)
                    if saved && !resultIsTrial { consumeFreeSaveIfNeeded(for: captureResult) }
                    return saved
                },
                onSaveLivePhoto: { image, video in
                    let saved = await camera.saveLivePhoto(image: image, videoURL: video, capturedAt: captureResult.createdAt)
                    if saved && !resultIsTrial { consumeFreeSaveIfNeeded(for: captureResult) }
                    return saved
                },
                onUpdateNote: { note, frameID, frameIndex in
                    guard !resultIsTrial else { return }
                    if let entryID = noteEntryIDByFrame[frameID] {
                        rollStore.updateNote(note, forEntryID: entryID)
                    } else {
                        rollStore.updateNote(note, forCaptureAt: captureResult.createdAt, frameIndex: frameIndex)
                    }
                },
                existingNote: savedNote(forFrameID:),
                keepsNegative: keepOriginalFrames,
                isTrial: resultIsTrial && !purchaseStore.canUse(captureResult.camera),
                rollSaveFailed: rollSaveFailed
            )
        }
    }

    private func storeInRoll(_ result: CaptureResult) async -> Bool {
        // Encoding yields off the main actor, but callers await the receipt.
        let frames = result.mode == .moment ? [result.suggestedFrame] : result.frames
        let receipt = await rollStore.addFrames(frames, camera: result.camera, mode: result.mode,
                                                createdAt: result.createdAt)
        noteEntryIDByFrame.merge(receipt.entryIDs) { _, new in new }
        switch receipt.failure {
        case .full:
            showToast(receipt.storedCount == 0
                ? "Pocket Roll is full — start a new roll in Settings"
                : "Pocket Roll is full — saved \(receipt.storedCount) of \(receipt.requestedCount) frames")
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
        if receipt.isComplete && (completedCaptures == 5 || completedCaptures == 20) { requestReview() }
        return receipt.isComplete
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

private struct CameraChrome: View {
    @Binding var selectedLook: CCDLook
    @Binding var timerMode: CaptureTimer
    @Binding var captureMode: CaptureMode
    @Binding var pickedItem: PhotosPickerItem?
    let flashMode: AVCaptureDevice.FlashMode
    let isFlashAvailable: Bool
    let isFrontCamera: Bool
    let availableLenses: [CameraLens]
    let selectedLens: CameraLens
    let exposureBias: Float
    let isCapturing: Bool
    @Binding var isVideoMode: Bool
    let isRecordingVideo: Bool
    let recordingDuration: TimeInterval
    let videoQuality: CCDVideoQuality
    let isProRAWActive: Bool
    let selfieFillColor: SelfieFillColor
    let hasActiveFX: Bool
    let activeRecipeName: String?
    let isFullUnlocked: Bool
    let lastThumbnail: UIImage?
    let onLockedLook: () -> Void
    let onToggleVideoQuality: () -> Void
    let onSelectSelfieFill: (SelfieFillColor) -> Void
    let onOpenRecipeStudio: () -> Void
    let onFlash: () -> Void
    let onSwitchCamera: () -> Void
    let onLens: (CameraLens) -> Void
    let onExposure: (Float) -> Void
    let onExposureInteraction: (Bool) -> Void
    let rollCount: Int
    let onRoll: () -> Void
    let onSettings: () -> Void
    let onShutter: () -> Void
    @State private var isCameraDrawerOpen = false
    @State private var showExposureSlider = false

    var body: some View {
        VStack(spacing: 0) {
            TopControls(timerMode: $timerMode,
                        captureMode: $captureMode,
                        pickedItem: $pickedItem,
                        flashMode: flashMode,
                        isFlashAvailable: isFlashAvailable,
                        isFrontCamera: isFrontCamera,
                        onFlash: onFlash,
                        onSwitchCamera: onSwitchCamera,
                        onSettings: onSettings)
                // Duo / iPad landscape: keep the camera chrome in a phone-wide
                // column instead of spreading the tools across 1540 pt.
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 6)

            // The corner brackets and the date stamp now live inside
            // `CameraViewport`, drawn against the photo's real rect. This slot
            // reports where that rect may live, so both sides agree.
            Color.clear
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: ViewfinderAreaKey.self,
                            value: proxy.frame(in: .named(CameraScreen.cameraSpace))
                        )
                    }
                }
                .overlay(alignment: .topLeading) {
                    viewfinderTopStatus
                        .padding(.leading, 12)
                        .padding(.top, 10)
                }

            VStack(spacing: 0) {
                // Optional inline EV slider — only expands when user taps ±EV
                if showExposureSlider && !isRecordingVideo {
                    inlineExposureSlider
                        .padding(.horizontal, 24)
                        .padding(.top, 10)
                        .padding(.bottom, 2)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                // Tier 1: Clean Leica/iOS-style mode strip (EV left · PHOTO/VIDEO center · FX right)
                cleanModeDeck
                    .padding(.horizontal, 18)
                    .padding(.top, 16)
                    .padding(.bottom, 16)

                // Tier 2: Breathable golden-triangle shutter row
                ShutterControls(thumbnail: lastThumbnail,
                                rollCount: rollCount,
                                look: selectedLook,
                                isFullUnlocked: isFullUnlocked,
                                isCameraDrawerOpen: isCameraDrawerOpen,
                                isCapturing: isCapturing,
                                isVideoMode: isVideoMode,
                                isRecordingVideo: isRecordingVideo,
                                onRoll: onRoll,
                                onToggleCameraDrawer: {
                                    guard !isRecordingVideo else { return }
                                    withAnimation(.easeOut(duration: 0.18)) {
                                        showExposureSlider = false
                                        isCameraDrawerOpen.toggle()
                                    }
                                    UISelectionFeedbackGenerator().selectionChanged()
                                },
                                onShutter: onShutter)
            }
            .padding(.top, 2)
            .padding(.bottom, 10)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
            .background(CameraTheme.metallicPanel)
        }
        .disabled(isCapturing)
        .fullScreenCover(isPresented: Binding(
            get: { isCameraDrawerOpen && !isRecordingVideo },
            set: { isCameraDrawerOpen = $0 }
        )) {
            LookSelector(
                selection: $selectedLook,
                isFullUnlocked: isFullUnlocked,
                onLockedLook: onLockedLook,
                onDismiss: { isCameraDrawerOpen = false }
            )
        }
    }

    private var viewfinderTopStatus: some View {
        HStack(spacing: 6) {
            if isRecordingVideo {
                HStack(spacing: 6) {
                    Circle()
                        .fill(.white)
                        .frame(width: 6, height: 6)
                    Text(formattedDuration(recordingDuration))
                        .pocketHUDFont(9.5, weight: .bold, design: .monospaced)
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(CameraTheme.record.opacity(0.92), in: Capsule())
            } else if isVideoMode {
                Button(action: onToggleVideoQuality) {
                    Text(videoQuality.label)
                        .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                        .tracking(0.6)
                        .foregroundStyle(CameraTheme.accent)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Color.black.opacity(0.48), in: Capsule())
                        .overlay { Capsule().stroke(Color.white.opacity(0.15), lineWidth: 0.75) }
                }
                .buttonStyle(.plain)
            } else if isProRAWActive {
                Text("RAW")
                    .pocketHUDFont(8, weight: .bold, design: .monospaced)
                    .tracking(0.8)
                    .foregroundStyle(CameraTheme.accent)
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(Color.black.opacity(0.48), in: Capsule())
                    .overlay { Capsule().stroke(CameraTheme.accent.opacity(0.55), lineWidth: 0.75) }
            }
        }
    }

    /// Always-visible single-row lens switcher pinned inside the bottom-center of
    /// the viewfinder (matching the crisp `4:3` badge style, 1 tap to switch).
    private var viewfinderBottomCenterBar: some View {
        HStack(spacing: 6) {
            if !isFrontCamera && availableLenses.count > 1 {
                HStack(spacing: 2) {
                    ForEach(availableLenses) { lens in
                        let isSelected = lens == selectedLens
                        Button {
                            onLens(lens)
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            Text(verbatim: lens.rawValue)
                                .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                                .foregroundStyle(isSelected ? Color.black : CameraTheme.ink.opacity(0.86))
                                .frame(minWidth: 34, minHeight: 24)
                                .padding(.horizontal, 4)
                                .background(isSelected ? CameraTheme.accent : Color.clear)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Lens \(lens.rawValue)")
                    }
                }
                .padding(2)
                .background(Color.black.opacity(0.62))
                .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
            }

            if isFrontCamera && !isRecordingVideo {
                HStack(spacing: 8) {
                    ForEach(SelfieFillColor.allCases) { color in
                        Button {
                            onSelectSelfieFill(color)
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            Circle()
                                .fill(color.swiftUIColor)
                                .frame(width: 14, height: 14)
                                .overlay {
                                    Circle().stroke(
                                        selfieFillColor == color ? CameraTheme.accent : Color.white.opacity(0.35),
                                        lineWidth: selfieFillColor == color ? 2 : 0.8
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Color.black.opacity(0.62))
                .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
            }
        }
    }

    private var inlineExposureSlider: some View {
        HStack(spacing: 10) {
            Text("-2")
                .pocketHUDFont(8, weight: .bold, design: .monospaced)
                .foregroundStyle(CameraTheme.muted)
            Slider(
                value: Binding(
                    get: { Double(exposureBias) },
                    set: { onExposure(Float($0)) }
                ),
                in: -2...2,
                onEditingChanged: { editing in
                    onExposureInteraction(editing)
                }
            )
            .tint(CameraTheme.accent)
            Text("+2")
                .pocketHUDFont(8, weight: .bold, design: .monospaced)
                .foregroundStyle(CameraTheme.muted)
        }
    }

    private var cleanModeDeck: some View {
        ZStack {
            // Left & right soft-capsule utility pills
            HStack {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        isCameraDrawerOpen = false
                        showExposureSlider.toggle()
                    }
                } label: {
                    let evActive = showExposureSlider || abs(exposureBias) > 0.05
                    HStack(spacing: 5) {
                        Image(systemName: "plusminus")
                            .font(.system(size: 12, weight: .semibold))
                        Text(String(format: "%+.1f", exposureBias))
                            .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                    }
                    .foregroundStyle(evActive ? CameraTheme.accent : CameraTheme.ink.opacity(0.9))
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(
                        evActive ? CameraTheme.accent.opacity(0.14) : Color.white.opacity(0.08),
                        in: Capsule()
                    )
                    .overlay {
                        Capsule().stroke(
                            showExposureSlider ? CameraTheme.accent.opacity(0.7) : Color.white.opacity(0.08),
                            lineWidth: 0.75
                        )
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRecordingVideo)

                Spacer(minLength: 0)

                Button(action: onOpenRecipeStudio) {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12, weight: .semibold))
                        Text(activeRecipeName?.uppercased() ?? "FX")
                            .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                            .tracking(0.6)
                            .lineLimit(1)
                    }
                    .foregroundStyle(hasActiveFX ? Color.black : CameraTheme.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(
                        hasActiveFX ? CameraTheme.accent : Color.white.opacity(0.08),
                        in: Capsule()
                    )
                    .overlay {
                        if !hasActiveFX {
                            Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRecordingVideo)
            }

            // Centered clean PHOTO · VIDEO text switch
            HStack(spacing: 24) {
                modeTab("PHOTO", active: !isVideoMode, color: CameraTheme.accent) {
                    guard !isRecordingVideo else { return }
                    withAnimation(.easeOut(duration: 0.16)) { isVideoMode = false }
                }
                modeTab("VIDEO", active: isVideoMode, color: CameraTheme.record) {
                    guard !isRecordingVideo else { return }
                    withAnimation(.easeOut(duration: 0.16)) { isVideoMode = true }
                }
            }
        }
    }

    private func modeTab(_ title: String, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(title)
                    .pocketHUDFont(11, weight: .bold, design: .monospaced)
                    .tracking(1.4)
                    .foregroundStyle(active ? color : CameraTheme.muted.opacity(0.8))
                Capsule()
                    .fill(active ? color : Color.clear)
                    .frame(width: 18, height: 2.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func formattedDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct CompactExposureControl: View {
    let value: Float
    let onChange: (Float) -> Void
    let onInteractionChange: (Bool) -> Void
    @State private var isExpanded = false
    @State private var isDragging = false

    var body: some View {
        VStack(spacing: 4) {
            if isExpanded {
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let fraction = min(max(CGFloat((value + 2) / 4), 0), 1)
                    ZStack(alignment: .leading) {
                        Rectangle().fill(.white.opacity(0.16)).frame(height: 2)
                        Rectangle().fill(CameraTheme.accent)
                            .frame(width: max(2, width * fraction), height: 2)
                        Circle().fill(CameraTheme.accent)
                            .frame(width: 12, height: 12)
                            .offset(x: min(max(0, width * fraction - 6), width - 12))
                    }
                    .frame(height: 16)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                if !isDragging {
                                    isDragging = true
                                    onInteractionChange(true)
                                }
                                let fraction = min(max(gesture.location.x / width, 0), 1)
                                onChange(Float(fraction * 4 - 2))
                            }
                            .onEnded { _ in
                                if isDragging {
                                    isDragging = false
                                    onInteractionChange(false)
                                }
                            }
                    )
                }
                .frame(height: 16)
                .padding(.horizontal, 24)
            }

            Button {
                withAnimation(.easeOut(duration: 0.16)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus.forwardslash.minus")
                        .pocketHUDFont(8, weight: .bold)
                    Text(verbatim: "EV " + (value >= 0 ? "+" : "") + value.formatted(.number.precision(.fractionLength(1))))
                        .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                        .tracking(0.8)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .pocketHUDFont(7, weight: .bold)
                }
                .foregroundStyle(value == 0 ? CameraTheme.muted : CameraTheme.accent)
                .frame(height: 24)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
        .accessibilityLabel("Exposure compensation")
        .accessibilityValue(value.formatted(.number.precision(.fractionLength(1))))
    }
}

private struct TopControls: View {
    @Binding var timerMode: CaptureTimer
    @Binding var captureMode: CaptureMode
    @Binding var pickedItem: PhotosPickerItem?
    let flashMode: AVCaptureDevice.FlashMode
    let isFlashAvailable: Bool
    let isFrontCamera: Bool
    let onFlash: () -> Void
    let onSwitchCamera: () -> Void
    let onSettings: () -> Void
    @State private var showCaptureModes = false

    var body: some View {
        // The row has to span the full width: `ViewThatFits` measured the ideal
        // width with `fixedSize`, so on a wide iPhone the toolbar collapsed to
        // its content and floated in the middle of the screen instead of
        // pinning the tools to the right edge.
        controls
            .padding(.horizontal, 14)
            .padding(.top, 5)
            .sheet(isPresented: $showCaptureModes) {
                CaptureModePicker(selection: $captureMode, timerMode: $timerMode) {
                    showCaptureModes = false
                }
                .presentationDetents([.height(430)])
                .presentationDragIndicator(.visible)
                .presentationBackground(CameraTheme.panel)
            }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            flashButton
            captureModeButton
            Spacer(minLength: 0)
            squareTool("camera.rotate.fill", label: "Switch camera", action: onSwitchCamera)
            importTool
            squareTool("slider.horizontal.3", label: "Open camera settings", action: onSettings)
        }
    }

    private var importTool: some View {
        PhotosPicker(selection: $pickedItem, matching: .images) {
            // The PhotosPicker label closure is nonisolated; constructing a
            // small View keeps the MainActor-isolated `pocketHUDFont` call out
            // of it (Swift 6 warning).
            HUDIcon(systemName: "photo.on.rectangle")
                .foregroundStyle(CameraTheme.ink)
                .frame(width: CameraTheme.control, height: CameraTheme.control)
                .background(Color.white.opacity(0.08), in: Circle())
                .overlay { Circle().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                .frame(width: CameraTheme.hit, height: CameraTheme.hit, alignment: .center)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Import photo")
    }

    private var flashButton: some View {
            Button(action: onFlash) {
                HStack(spacing: 5) {
                    Image(systemName: flashSymbol)
                        .pocketHUDFont(14, weight: .semibold)
                    Text(flashLabel)
                        .pocketHUDFont(10.5, weight: .semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundStyle(flashIsActive ? CameraTheme.accent : CameraTheme.ink.opacity(0.82))
                .padding(.horizontal, 12)
                .frame(height: CameraTheme.control)
                .background(
                    flashIsActive ? CameraTheme.accent.opacity(0.15) : Color.white.opacity(0.08),
                    in: Capsule()
                )
                .overlay {
                    Capsule().stroke(
                        flashIsActive ? CameraTheme.accent.opacity(0.65) : Color.white.opacity(0.08),
                        lineWidth: 0.75
                    )
                }
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .opacity(isFlashAvailable && captureMode == .standard ? 1 : 0.45)
            .disabled(!(isFlashAvailable && captureMode == .standard))
            .accessibilityLabel(isFrontCamera ? "Screen fill light, \(flashLabel)" : "Flash, \(flashLabel)")
    }

    private var captureModeButton: some View {
            Button {
                showCaptureModes = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: captureModeSymbol)
                        .pocketHUDFont(13.5, weight: .semibold)
                        .foregroundStyle(CameraTheme.accent)
                    VStack(alignment: .leading, spacing: 0.5) {
                        Text(captureMode.shortTitle)
                            .pocketHUDFont(11, weight: .semibold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Text("TIMER \(timerMode == .off ? String(localized: "OFF") : timerMode.shortTitle)")
                            .pocketHUDFont(8, weight: .medium, design: .monospaced)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .foregroundStyle(timerMode == .off ? CameraTheme.muted : CameraTheme.accent)
                    }
                    Image(systemName: "chevron.down")
                        .pocketHUDFont(8.5, weight: .bold)
                        .foregroundStyle(CameraTheme.muted)
                }
                .foregroundStyle(CameraTheme.ink)
                .padding(.horizontal, 12)
                .frame(height: CameraTheme.control)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay { Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.75) }
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
    }

    private var flashIsActive: Bool {
        isFlashAvailable && captureMode == .standard && flashMode != .off
    }

    @ViewBuilder
    private func squareTool(_ symbol: String, label: LocalizedStringKey, badge: Int = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: symbol)
                    .pocketHUDFont(15, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                    .frame(width: CameraTheme.control, height: CameraTheme.control)
                    .background(Color.white.opacity(0.08), in: Circle())
                    .overlay { Circle().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                if badge > 0 {
                    Text(badge, format: .number)
                        .pocketHUDFont(7.5, weight: .bold, design: .monospaced)
                        .foregroundStyle(.black)
                        .frame(minWidth: 14, minHeight: 14)
                        .background(CameraTheme.accent, in: Circle())
                        .offset(x: 2, y: -2)
                }
            }
            .frame(width: CameraTheme.hit, height: CameraTheme.hit, alignment: .center)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var flashLabel: String {
        guard isFlashAvailable else { return String(localized: "N/A") }
        if isFrontCamera && captureMode == .standard {
            return flashMode == .on ? String(localized: "FILL") : String(localized: "OFF")
        }
        return switch captureMode {
        case .standard:
            switch flashMode {
            case .on: String(localized: "ON")
            case .auto: String(localized: "AUTO")
            default: String(localized: "OFF")
            }
        case .flashParty: String(localized: "FLASH")
        case .flashPair, .flashSequence: String(localized: "MIX")
        case .moment: String(localized: "VIDEO")
        }
    }

    private var flashSymbol: String {
        guard isFlashAvailable else { return "bolt.slash" }
        if isFrontCamera && captureMode == .standard {
            return flashMode == .on ? "sun.max.fill" : "sun.max"
        }
        return switch captureMode {
        case .standard:
            switch flashMode {
            case .on: "bolt.fill"
            case .auto: "bolt.badge.a"
            default: "bolt.slash.fill"
            }
        case .flashParty: "bolt.fill"
        case .flashPair, .flashSequence: "bolt.badge.clock.fill"
        case .moment: "video.fill"
        }
    }

    private var captureModeSymbol: String {
        switch captureMode {
        case .standard: "camera.fill"
        case .moment: "video.fill"
        case .flashParty: "person.3.fill"
        case .flashPair: "rectangle.split.2x1.fill"
        case .flashSequence: "square.stack.3d.up.fill"
        }
    }
}

private struct CaptureModePicker: View {
    @Binding var selection: CaptureMode
    @Binding var timerMode: CaptureTimer
    let completion: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("SHOOTING MODE")
                    .pocketHUDFont(12, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                Spacer()
                Button(action: completion) {
                    Image(systemName: "xmark")
                        .pocketHUDFont(12, weight: .semibold)
                        .foregroundStyle(CameraTheme.ink)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .frame(width: CameraTheme.hit, height: CameraTheme.hit)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)

            HStack(spacing: 6) {
                ForEach(CaptureTimer.allCases) { mode in
                    Button {
                        timerMode = mode
                    } label: {
                        Text(verbatim: timerTitle(mode))
                            .pocketHUDFont(9.5, weight: .bold, design: .monospaced)
                            .tracking(0.8)
                            .foregroundStyle(timerMode == mode ? .black : CameraTheme.muted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                timerMode == mode ? CameraTheme.accent : CameraTheme.cameraWell,
                                in: Capsule()
                            )
                            .overlay {
                                if timerMode != mode {
                                    Capsule().stroke(CameraTheme.line, lineWidth: 0.75)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    modeCard(.standard)
                    modeCard(.flashParty)
                }
                HStack(spacing: 8) {
                    modeCard(.flashPair)
                    modeCard(.flashSequence)
                }
                modeCard(.moment)
            }
            .padding(.horizontal, 14)

            Text("The selected camera look is applied to every mode.")
                .pocketFont(10)
                .foregroundStyle(CameraTheme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 12)
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(CameraTheme.panel.ignoresSafeArea())
        .foregroundStyle(CameraTheme.ink)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func modeCard(_ mode: CaptureMode) -> some View {
        let isSelected = selection == mode
        Button {
            selection = mode
            completion()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Image(systemName: symbol(for: mode))
                        .pocketHUDFont(15, weight: .semibold)
                        .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.muted)
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .pocketHUDFont(10, weight: .bold)
                            .foregroundStyle(CameraTheme.accent)
                    }
                }
                Text(mode.title)
                    .pocketHUDFont(9.5, weight: .bold, design: .monospaced)
                    .tracking(1)
                    .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.ink)
                    .padding(.top, 6)
                Text(detail(for: mode))
                    .pocketHUDFont(7.5, weight: .semibold, design: .monospaced)
                    .tracking(0.3)
                    .foregroundStyle(CameraTheme.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 3)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
            .background(
                isSelected ? CameraTheme.accent.opacity(0.10) : CameraTheme.cameraWell,
                in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    .stroke(isSelected ? CameraTheme.accent : CameraTheme.line, lineWidth: isSelected ? 1.5 : 0.75)
            }
            .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func timerTitle(_ mode: CaptureTimer) -> String {
        switch mode {
        case .off: "OFF"
        case .three: "3S"
        case .ten: "10S"
        }
    }

    private func symbol(for mode: CaptureMode) -> String {
        switch mode {
        case .standard: "camera.fill"
        case .flashParty: "person.3.fill"
        case .flashPair: "rectangle.split.2x1"
        case .flashSequence: "square.stack.3d.up.fill"
        case .moment: "video.fill"
        }
    }

    private func detail(for mode: CaptureMode) -> LocalizedStringResource {
        switch mode {
        case .standard: "One finished photo with the active camera."
        case .flashParty: "A short flash burst that recommends the best frame."
        case .flashPair: "Ambient and direct-flash versions of the same moment."
        case .flashSequence: "Ambient, flash, and reaction in three beats."
        case .moment: "A two-second clip with a still and Live Photo option."
        }
    }
}

private struct HUDIcon: View {
    let systemName: String
    var size: CGFloat = 15
    var weight: Font.Weight = .semibold

    var body: some View {
        Image(systemName: systemName)
            .pocketHUDFont(size, weight: weight)
    }
}

private struct ShutterControls: View {
    let thumbnail: UIImage?
    let rollCount: Int
    let look: CCDLook
    let isFullUnlocked: Bool
    let isCameraDrawerOpen: Bool
    let isCapturing: Bool
    let isVideoMode: Bool
    let isRecordingVideo: Bool
    let onRoll: () -> Void
    let onToggleCameraDrawer: () -> Void
    let onShutter: () -> Void
    @State private var tiltUI = DeviceTiltUI.shared

    var body: some View {
        // The shutter sits in a ZStack, not between the side controls: the
        // roll well and the camera chip are different widths, so an HStack put
        // the shutter off centre.
        ZStack {
            HStack(spacing: 0) {
                Button(action: onRoll) {
                    ZStack(alignment: .topTrailing) {
                        ZStack {
                            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                .fill(CameraTheme.cameraWell)
                            if let thumbnail {
                                Image(uiImage: thumbnail)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 54, height: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            } else {
                                Image(systemName: "film.stack")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(CameraTheme.ink.opacity(0.85))
                            }
                        }
                        .frame(width: 58, height: 58)
                        .overlay {
                            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                        }

                        if rollCount > 0 {
                            Text(rollCount, format: .number)
                                .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                                .foregroundStyle(.black)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(CameraTheme.accent, in: Capsule())
                                .offset(x: 5, y: -5)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .animation(.easeInOut(duration: 0.24), value: tiltUI.rotationDegrees)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pocket Roll, \(rollCount) photos")

                Spacer(minLength: 0)

                let isLocked = !ProductAccess.canUse(look, isFullUnlocked: isFullUnlocked)
                let remaining = PurchaseStore.shared.remainingFreeSaves(for: look)
                Button(action: onToggleCameraDrawer) {
                    VStack(spacing: 4) {
                        ZStack(alignment: .topTrailing) {
                            CameraBodyThumbnail(look: look)
                                .frame(width: 66, height: 30)
                            if isLocked {
                                Text(remaining > 0 ? "\(remaining)" : "★")
                                    .pocketHUDFont(7, weight: .bold, design: .monospaced)
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 5)
                                    .frame(height: 14)
                                    .background(CameraTheme.accent, in: Capsule())
                            }
                        }
                        HStack(spacing: 4) {
                            Circle()
                                .fill(CameraTheme.color(for: look.accent))
                                .frame(width: 6, height: 6)
                            Text(look.personality)
                                .pocketHUDFont(11.5, weight: .semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .foregroundStyle(CameraTheme.ink)
                            Image(systemName: isCameraDrawerOpen ? "chevron.down" : "chevron.up")
                                .pocketHUDFont(8.5, weight: .bold)
                                .foregroundStyle(CameraTheme.accent)
                        }
                        .padding(.horizontal, 6)
                    }
                    .frame(width: 96, height: 64)
                    .background(
                        CameraTheme.cameraWell,
                        in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                            .stroke(
                                isCameraDrawerOpen ? CameraTheme.accent : Color.white.opacity(0.10),
                                lineWidth: isCameraDrawerOpen ? 1.5 : 0.75
                            )
                    }
                    .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .animation(.easeInOut(duration: 0.24), value: tiltUI.rotationDegrees)
                }
                .buttonStyle(.plain)
                .disabled(isRecordingVideo)
                .accessibilityLabel("Current camera \(look.badgeCode), tap to switch cameras")
            }

            Button(action: onShutter) {
                ZStack {
                    // Brushed metallic machined outer ring
                    Circle()
                        .fill(CameraTheme.shutterRingGradient)
                        .frame(width: 82, height: 82)
                        .overlay {
                            Circle().stroke(Color.black.opacity(0.7), lineWidth: 1.5)
                        }
                    Circle()
                        .fill(Color(red: 0.06, green: 0.065, blue: 0.06))
                        .frame(width: 72, height: 72)
                    if isVideoMode {
                        RoundedRectangle(cornerRadius: isRecordingVideo ? 8 : 30, style: .continuous)
                            .fill(CameraTheme.record)
                            .frame(width: isRecordingVideo ? 30 : 58, height: isRecordingVideo ? 30 : 58)
                            .animation(.easeOut(duration: 0.16), value: isRecordingVideo)
                    } else {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [Color(white: 0.96), Color(white: 0.78)],
                                    center: .topLeading,
                                    startRadius: 4,
                                    endRadius: 38
                                )
                            )
                            .frame(width: 60, height: 60)
                            .overlay {
                                Circle().stroke(Color.white.opacity(0.55), lineWidth: 1)
                            }
                            .scaleEffect(isCapturing ? 0.88 : 1)
                    }
                }
                .frame(width: CameraTheme.hit + 42, height: 88)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isCapturing && !isVideoMode)
            .accessibilityLabel(isVideoMode ? (isRecordingVideo ? "Stop recording" : "Start recording") : "Take photo")
            .accessibilityHint(isCapturing ? "Capture in progress" : "Double tap to capture")
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 18)
    }
}

private struct CaptureGuideOverlay: View {
    let dismiss: () -> Void

    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                Text("YOUR FIRST PHOTO")
                    .pocketHUDFont(8, weight: .bold, design: .monospaced)
                    .tracking(2)
                    .foregroundStyle(CameraTheme.paperInk.opacity(0.55))
                Text("What you see is the finished look")
                    .pocketHUDFont(20, weight: .bold)
                Text("Tap the image to focus, pinch to zoom, and open EV when you want a brighter or darker result.")
                    .pocketHUDFont(12.5)
                    .foregroundStyle(CameraTheme.paperMuted)
                    .fixedSize(horizontal: false, vertical: true)
                PocketButton(title: "START SHOOTING", action: dismiss)
                    .padding(.top, 4)
            }
            .padding(18)
            // Duo / iPad: the guide card used to span the whole 1540 pt width.
            .frame(maxWidth: 640)
            .background(
                CameraTheme.paper,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .foregroundStyle(CameraTheme.paperInk)
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(CameraTheme.paperInk.opacity(0.14), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
            .padding(.horizontal, 30)
            .padding(.bottom, 228)
        }
        .background(.black.opacity(0.16))
        .accessibilityElement(children: .contain)
    }
}

private struct CountdownOverlay: View {
    let value: Int
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Text(value, format: .number)
                .pocketHUDFont(92, weight: .light, design: .monospaced)
                .foregroundStyle(CameraTheme.accent)
                .contentTransition(.numericText())
            Button(action: onCancel) {
                Text("CANCEL")
                    .pocketHUDFont(11, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                    .frame(width: 120, height: 38)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .overlay { Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.75) }
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.48))
        .accessibilityElement(children: .contain)
    }
}

private struct CaptureProgressOverlay: View {
    let current: Int
    let total: Int

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.18)).frame(height: 2)
                    Rectangle()
                        .fill(CameraTheme.accent)
                        .frame(width: max(2, proxy.size.width * CGFloat(current) / CGFloat(max(total, 1))), height: 2)
                }
            }
            .frame(width: 150, height: 2)
            Text("CAPTURING \(current)/\(total)")
                .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                .tracking(1.4)
                .foregroundStyle(CameraTheme.ink)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(
            Color.black.opacity(0.82),
            in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                .stroke(CameraTheme.line, lineWidth: 0.75)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

private struct StatusToast: View {
    let message: LocalizedStringResource

    var body: some View {
        Label(message, systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(CameraTheme.paperInk)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(CameraTheme.paper, in: Capsule())
            .overlay { Capsule().stroke(CameraTheme.paperInk.opacity(0.14), lineWidth: 0.5) }
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

private struct CameraInterruptionBanner: View {
    let message: LocalizedStringResource
    let resume: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "camera.fill")
                .pocketHUDFont(13, weight: .semibold)
                .foregroundStyle(CameraTheme.accent)
            Text(message)
                .pocketHUDFont(12)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 4)
            Button(action: resume) {
                Text("RESUME")
                    .pocketHUDFont(10.5, weight: .semibold)
                    .foregroundStyle(CameraTheme.accent)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(CameraTheme.accent.opacity(0.15), in: Capsule())
                    .overlay { Capsule().stroke(CameraTheme.accent.opacity(0.65), lineWidth: 0.75) }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            CameraTheme.panel,
            in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                .stroke(CameraTheme.line, lineWidth: 0.75)
        }
    }
}

private struct CameraPermissionView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 0)
            Text("CAMERA ACCESS")
                .pocketFont(8, weight: .bold, design: .monospaced)
                .tracking(2)
                .foregroundStyle(CameraTheme.accent)
            Text("Pocket CCD needs the camera")
                .pocketFont(26, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            Text("Allow camera access in Settings to take CCD photos. Nothing leaves the phone.")
                .pocketFont(13)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            PocketButton(title: "OPEN SETTINGS", filled: true) {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                openURL(url)
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        // Duo / iPad: keep the recovery copy in a readable column.
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CameraTheme.background)
    }
}

private struct CameraUnavailableView: View {
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 0)
            Text("CAMERA")
                .pocketFont(8, weight: .bold, design: .monospaced)
                .tracking(2)
                .foregroundStyle(CameraTheme.accent)
            Text("Camera unavailable")
                .pocketFont(26, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            Text("Pocket CCD couldn’t start the camera. Close other camera apps and try again.")
                .pocketFont(13)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            PocketButton(title: "TRY AGAIN", filled: true, action: retry)
                .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        // Duo / iPad: keep the recovery copy in a readable column.
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CameraTheme.background)
    }
}

