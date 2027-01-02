import PhotosUI
import SwiftUI

struct CameraChrome: View {
    @Binding var selectedLook: CCDLook
    @Binding var opticalLens: OpticalLens
    @Binding var timerMode: CaptureTimer
    @Binding var captureMode: CaptureMode
    @Binding var pickedItem: PhotosPickerItem?
    let flashMode: AVCaptureDevice.FlashMode
    let isFlashAvailable: Bool
    let isFrontCamera: Bool
    let availableLenses: [CameraLens]
    let selectedLens: CameraLens
    var telephotoMultiplier: Int = 3
    let exposureBias: Float
    let isCapturing: Bool
    @Binding var isVideoMode: Bool
    let isRecordingVideo: Bool
    let recordingDuration: TimeInterval
    let videoQuality: CCDVideoQuality
    let videoStabilizationEnabled: Bool
    let filmLivePhotoEnabled: Bool
    let isProRAWActive: Bool
    let selfieFillColor: SelfieFillColor
    let hasActiveFX: Bool
    let activeRecipeName: String?
    let isFullUnlocked: Bool
    let lastThumbnail: UIImage?
    let pendingHalfFrameThumbnail: UIImage?
    let onClearHalfFrame: () -> Void
    let onLockedLook: () -> Void
    let onToggleVideoQuality: () -> Void
    let onToggleVideoStabilization: () -> Void
    let onToggleFilmLivePhoto: () -> Void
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
    let isViewfinderActive: Bool
    @Binding var isCameraDrawerOpen: Bool
    @State private var showLensDrawer = false
    @State private var showInlineLensStrip = false
    @State private var showExposureSlider = false
    @State private var activeFilmToast: CCDLook? = nil
    @State private var filmToastTask: Task<Void, Never>? = nil
    @AppStorage("showLiveHistogram") private var showLiveHistogram = false

    var body: some View {
        GeometryReader { screenGeo in
            let isWideLandscape = screenGeo.size.width > screenGeo.size.height * 1.12
            if isWideLandscape {
                landscapeLayout
            } else {
                portraitLayout
            }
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
        .sheet(isPresented: $showLensDrawer) {
            OpticalLensDrawer(selection: $opticalLens) {
                showLensDrawer = false
            }
            .presentationDetents([.height(520)])
            .presentationDragIndicator(.visible)
            .presentationBackground(CameraTheme.panel)
        }
    }

    /// Pro horizontal darkroom console for iPhone Duo / foldable & iPad inner screens:
    /// Left rail = quick-switch flagship film strip; Center = full-height vertical 3:4
    /// viewfinder; Right console = all shooting controls grouped under the right thumb.
    private var landscapeLayout: some View {
        let quickLooks: [CCDLook] = {
            var list = Array(VisibleCameraStore.flagshipOrder.prefix(8))
            if !list.contains(selectedLook) { list.insert(selectedLook, at: 0) }
            return list
        }()

        return HStack(spacing: 0) {
            // Left quick-switch film stock strip (left thumb live switching)
            VStack(spacing: 8) {
                Text("FILM")
                    .pocketHUDFont(9.5, weight: .bold, design: .monospaced)
                    .tracking(1.6)
                    .foregroundStyle(CameraTheme.muted)
                    .padding(.top, 16)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 8) {
                        ForEach(quickLooks) { look in
                            let isSelected = look == selectedLook
                            let isLocked = !isFullUnlocked && !look.isFree
                            Button {
                                guard !isRecordingVideo else { return }
                                if isLocked {
                                    onLockedLook()
                                } else {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        selectedLook = look
                                    }
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                            } label: {
                                VStack(spacing: 2) {
                                    HStack(spacing: 3) {
                                        Text(look.badgeCode)
                                            .pocketHUDFont(12, weight: .bold, design: .monospaced)
                                            .foregroundStyle(isSelected ? CameraTheme.accent : Color.white.opacity(0.86))
                                        if isLocked {
                                            Image(systemName: "lock.fill")
                                                .font(.system(size: 8.5, weight: .semibold))
                                                .foregroundStyle(CameraTheme.muted)
                                        }
                                    }
                                    Text(look.sceneHint)
                                        .font(.system(size: 8.5, weight: .medium))
                                        .foregroundStyle(isSelected ? CameraTheme.accent.opacity(0.82) : Color.white.opacity(0.45))
                                        .lineLimit(1)
                                }
                                .frame(width: 72, height: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isSelected ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(isSelected ? CameraTheme.accent.opacity(0.55) : Color.white.opacity(0.08), lineWidth: isSelected ? 1.0 : 0.6)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(isRecordingVideo)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .opacity(isRecordingVideo ? 0.35 : 1)

                Button {
                    guard !isRecordingVideo else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        showExposureSlider = false
                        isCameraDrawerOpen = true
                    }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text("ALL 22")
                        .pocketHUDFont(9.5, weight: .bold, design: .monospaced)
                        .tracking(0.8)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 72, height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.6))
                }
                .buttonStyle(.plain)
                .disabled(isRecordingVideo)
                .padding(.bottom, 16)
            }
            .frame(width: 96)
            .frame(maxHeight: .infinity)
            .background(Color(red: 0.045, green: 0.045, blue: 0.05))
            .overlay(alignment: .trailing) {
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 0.5)
            }

            // Full-height unobstructed vertical 3:4 viewfinder
            viewfinderSlot
                .padding(.vertical, 8)
                .padding(.horizontal, 6)

            // Right-hand tactile darkroom console (all controls under right thumb)
            VStack(spacing: 14) {
                if !isRecordingVideo {
                    // Mode switcher
                    HStack(spacing: 14) {
                        modeTab("PHOTO", active: !isVideoMode, color: CameraTheme.accent) {
                            withAnimation(.easeOut(duration: 0.16)) { isVideoMode = false }
                        }
                        modeTab("VIDEO", active: isVideoMode, color: CameraTheme.record) {
                            withAnimation(.easeOut(duration: 0.16)) { isVideoMode = true }
                        }
                    }

                    // 2x2 Utility grid: Flash, Live/Stab, Flip, Settings
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        Button(action: onFlash) {
                            Image(systemName: flashMode == .on ? "bolt.fill" : (flashMode == .auto ? "bolt.badge.a" : "bolt.slash.fill"))
                                .pocketHUDFont(16, weight: .semibold)
                                .foregroundStyle(isFlashAvailable && flashMode != .off ? CameraTheme.accent : Color.white.opacity(0.88))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isFlashAvailable && flashMode != .off ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.07)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(isFlashAvailable && flashMode != .off ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.10), lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                        .opacity(isFlashAvailable && captureMode == .standard ? 1 : 0.35)
                        .disabled(!(isFlashAvailable && captureMode == .standard))

                        if isVideoMode {
                            Button(action: onToggleVideoStabilization) {
                                Image(systemName: videoStabilizationEnabled ? "figure.walk" : "hand.raised")
                                    .pocketHUDFont(15.5, weight: .semibold)
                                    .foregroundStyle(videoStabilizationEnabled ? CameraTheme.accent : Color.white.opacity(0.75))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(videoStabilizationEnabled ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.07)))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(videoStabilizationEnabled ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.10), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button(action: onToggleFilmLivePhoto) {
                                Image(systemName: filmLivePhotoEnabled ? "livephoto" : "livephoto.slash")
                                    .pocketHUDFont(16, weight: .semibold)
                                    .foregroundStyle(filmLivePhotoEnabled ? CameraTheme.accent : Color.white.opacity(0.75))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(filmLivePhotoEnabled ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.07)))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(filmLivePhotoEnabled ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.10), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                        }

                        Button(action: onSwitchCamera) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .pocketHUDFont(15.5, weight: .semibold)
                                .foregroundStyle(Color.white.opacity(0.88))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)

                        Button(action: onSettings) {
                            Image(systemName: "slider.horizontal.3")
                                .pocketHUDFont(15.5, weight: .semibold)
                                .foregroundStyle(Color.white.opacity(0.88))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                    }

                    // Video quality pill (when in Video mode) or EV / FX pills
                    if isVideoMode {
                        Button(action: onToggleVideoQuality) {
                            Text(videoQuality.label)
                                .pocketHUDFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(videoQuality == .cinema24 ? CameraTheme.accent : Color.white.opacity(0.86))
                                .frame(maxWidth: .infinity, minHeight: 32)
                                .background(Capsule().fill(videoQuality == .cinema24 ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.08)))
                                .overlay(Capsule().stroke(videoQuality == .cinema24 ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.12), lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                    }

                    // Compact EV · LENS · FX stack
                    VStack(spacing: 8) {
                        if OpticalLens.isReleaseEnabled && !isVideoMode {
                            Button {
                                showExposureSlider = false
                                showLensDrawer = true
                                UISelectionFeedbackGenerator().selectionChanged()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: opticalLens.symbolName)
                                        .pocketHUDFont(11.5, weight: .semibold)
                                    Text(opticalLens.badgeCode)
                                        .pocketHUDFont(11, weight: .bold, design: .monospaced)
                                }
                                .foregroundStyle(opticalLens.isActive ? CameraTheme.accent : Color.white.opacity(0.86))
                                .frame(maxWidth: .infinity)
                                .frame(height: 32)
                                .background(Capsule().fill(opticalLens.isActive ? CameraTheme.accent.opacity(0.18) : Color.white.opacity(0.08)))
                                .overlay(Capsule().stroke(opticalLens.isActive ? CameraTheme.accent.opacity(0.50) : Color.white.opacity(0.12), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 8) {
                            let evActive = showExposureSlider || abs(exposureBias) > 0.05
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) { showExposureSlider.toggle() }
                            } label: {
                                Text(evActive ? String(format: "%+.1f", exposureBias) : "±EV")
                                    .pocketHUDFont(11, weight: .semibold, design: .monospaced)
                                    .foregroundStyle(evActive ? CameraTheme.accent : Color.white.opacity(0.86))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(Capsule().fill(evActive ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.08)))
                                    .overlay(Capsule().stroke(evActive ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.12), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)

                            Button(action: onOpenRecipeStudio) {
                                Text("FX")
                                    .pocketHUDFont(11, weight: .semibold, design: .monospaced)
                                    .foregroundStyle(hasActiveFX ? CameraTheme.accent : Color.white.opacity(0.86))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(Capsule().fill(hasActiveFX ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.08)))
                                    .overlay(Capsule().stroke(hasActiveFX ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.12), lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if showExposureSlider {
                        inlineExposureSlider
                            .transition(.opacity)
                    }
                } else {
                    Text(formattedDuration(recordingDuration))
                        .pocketHUDFont(14, weight: .bold, design: .monospaced)
                        .foregroundStyle(CameraTheme.record)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(CameraTheme.record.opacity(0.16)))
                }

                Spacer(minLength: 0)

                // Hero shutter right under thumb
                Button(action: onShutter) {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.92), lineWidth: 3.5)
                            .frame(width: 76, height: 76)
                        if isVideoMode {
                            RoundedRectangle(cornerRadius: isRecordingVideo ? 8 : 30, style: .continuous)
                                .fill(CameraTheme.record)
                                .frame(width: isRecordingVideo ? 28 : 60, height: isRecordingVideo ? 28 : 60)
                        } else {
                            Circle()
                                .fill(Color(red: 0.96, green: 0.95, blue: 0.92))
                                .frame(width: 62, height: 62)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                // Bottom tactical dock: Roll + Library Import + Full Camera Body selector
                HStack(spacing: 10) {
                    Button(action: onRoll) {
                        Group {
                            if let lastThumbnail {
                                Image(uiImage: lastThumbnail)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Color.white.opacity(0.08)
                                    .overlay(Image(systemName: "film").foregroundStyle(.white.opacity(0.5)))
                            }
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)

                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        HUDIcon(systemName: "photo.on.rectangle", size: 17, weight: .semibold)
                            .foregroundStyle(Color.white.opacity(0.88))
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                    .opacity(isRecordingVideo ? 0.35 : 1)
                    .disabled(isRecordingVideo)

                    Button {
                        guard !isRecordingVideo else { return }
                        withAnimation(.easeOut(duration: 0.18)) {
                            showExposureSlider = false
                            isCameraDrawerOpen.toggle()
                        }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        CameraBodyThumbnail(look: selectedLook)
                            .frame(width: 56, height: 44)
                    }
                    .buttonStyle(.plain)
                    .opacity(isRecordingVideo ? 0.35 : 1)
                    .disabled(isRecordingVideo)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
            .frame(width: 204)
            .frame(maxHeight: .infinity)
            .background(Color(red: 0.045, green: 0.045, blue: 0.05))
            .overlay(alignment: .leading) {
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 0.5)
            }
        }
    }

    private var viewfinderSlot: some View {
        Color.clear
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: ViewfinderAreaKey.self,
                        value: proxy.frame(in: .named(CameraScreen.cameraSpace))
                    )
                }
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 8) {
                    if let halfThumb = pendingHalfFrameThumbnail {
                        HStack(spacing: 8) {
                            Image(uiImage: halfThumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 24, height: 32)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .stroke(CameraTheme.accent.opacity(0.7), lineWidth: 0.8)
                                )
                            Text("HALF 1/2 · SHOOT 2ND FRAME")
                                .pocketHUDFont(10, weight: .bold, design: .monospaced)
                                .tracking(0.8)
                                .foregroundStyle(.white)
                            Button(action: onClearHalfFrame) {
                                Image(systemName: "xmark")
                                    .pocketHUDFont(9.5, weight: .bold)
                                    .foregroundStyle(.white.opacity(0.72))
                                    .frame(width: 22, height: 22)
                                    .background(Color.white.opacity(0.12), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Retake first half-frame")
                        }
                        .padding(.leading, 8)
                        .padding(.trailing, 8)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.78), in: Capsule())
                        .overlay(Capsule().stroke(CameraTheme.accent.opacity(0.45), lineWidth: 0.7))
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    }
                    if let toastLook = activeFilmToast {
                        HStack(spacing: 6) {
                            Text(toastLook.badgeCode)
                                .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                                .tracking(1.0)
                                .foregroundStyle(.white)
                            Text("·")
                                .foregroundStyle(.white.opacity(0.4))
                            Text(toastLook.personality)
                                .pocketHUDFont(10.5, weight: .medium)
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(Color.black.opacity(0.62), in: Capsule())
                        .transition(.opacity)
                        .allowsHitTesting(false)
                    }
                }
                .padding(.bottom, 14)
            }
            .overlay {
                if isViewfinderActive {
                    HorizonLevelOverlay()
                }
            }
    }

    private var portraitLayout: some View {
        VStack(spacing: 0) {
            TopControls(timerMode: $timerMode,
                        captureMode: $captureMode,
                        pickedItem: $pickedItem,
                        flashMode: flashMode,
                        isFlashAvailable: isFlashAvailable,
                        isFrontCamera: isFrontCamera,
                        isVideoMode: isVideoMode,
                        isRecordingVideo: isRecordingVideo,
                        recordingDuration: recordingDuration,
                        videoQuality: videoQuality,
                        videoStabilizationEnabled: videoStabilizationEnabled,
                        filmLivePhotoEnabled: filmLivePhotoEnabled,
                        exposureBias: exposureBias,
                        showExposureSlider: $showExposureSlider,
                        hasActiveFX: hasActiveFX,
                        onFlash: onFlash,
                        onSwitchCamera: onSwitchCamera,
                        onToggleVideoQuality: onToggleVideoQuality,
                        onToggleVideoStabilization: onToggleVideoStabilization,
                        onToggleFilmLivePhoto: onToggleFilmLivePhoto,
                        onOpenRecipeStudio: onOpenRecipeStudio,
                        onSettings: onSettings)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)

            // 100% unobstructed viewfinder — zero floating technical pills over the photograph.
            viewfinderSlot

            VStack(spacing: 0) {
                // Optional inline EV slider — only appears when user taps ±EV
                if showExposureSlider && !isRecordingVideo {
                    inlineExposureSlider
                        .padding(.horizontal, 28)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                        .transition(.opacity)
                }

                // Optional inline Optical Lens strip — 1-tap switching without blocking viewfinder
                if showInlineLensStrip && !isRecordingVideo && !isVideoMode && OpticalLens.isReleaseEnabled {
                    inlineOpticalLensStrip
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                        .transition(.opacity)
                }

                // Row 1: Clean utility bar above shutter — EV (left) · Optical Lens (center) · FX (right)
                if !isRecordingVideo {
                    ZStack {
                        HStack {
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    showInlineLensStrip = false
                                    showExposureSlider.toggle()
                                }
                            } label: {
                                let evActive = showExposureSlider || abs(exposureBias) > 0.05
                                HStack(spacing: 4) {
                                    Image(systemName: "plusminus")
                                        .pocketHUDFont(11, weight: .semibold)
                                    Text(evActive ? String(format: "%+.1f", exposureBias) : "EV")
                                        .pocketHUDFont(11.5, weight: .semibold, design: .monospaced)
                                }
                                .foregroundStyle(evActive ? CameraTheme.accent : Color.white.opacity(0.86))
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(
                                    Capsule()
                                        .fill(evActive ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.08))
                                        .overlay(
                                            Capsule().stroke(
                                                evActive ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.12),
                                                lineWidth: 0.6
                                            )
                                        )
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Exposure compensation")

                            Spacer(minLength: 0)

                            Button(action: onOpenRecipeStudio) {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkles")
                                        .pocketHUDFont(11, weight: .semibold)
                                    Text(activeRecipeName?.uppercased() ?? "FX")
                                        .pocketHUDFont(11.5, weight: .semibold, design: .monospaced)
                                        .tracking(0.5)
                                        .lineLimit(1)
                                }
                                .foregroundStyle(hasActiveFX ? CameraTheme.accent : Color.white.opacity(0.86))
                                .padding(.horizontal, 12)
                                .frame(maxWidth: 112)
                                .frame(height: 32)
                                .background(
                                    Capsule()
                                        .fill(hasActiveFX ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.08))
                                        .overlay(
                                            Capsule().stroke(
                                                hasActiveFX ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.12),
                                                lineWidth: 0.6
                                            )
                                        )
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Film Recipes & FX")
                        }

                        if OpticalLens.isReleaseEnabled && !isVideoMode {
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    showExposureSlider = false
                                    showInlineLensStrip.toggle()
                                }
                                UISelectionFeedbackGenerator().selectionChanged()
                            } label: {
                                let lensHighlighted = opticalLens.isActive || showInlineLensStrip
                                HStack(spacing: 5) {
                                    Image(systemName: opticalLens.symbolName)
                                        .pocketHUDFont(11.5, weight: .semibold)
                                    Text(opticalLens.isActive ? opticalLens.badgeCode : String(localized: "LENS"))
                                        .pocketHUDFont(11.5, weight: .bold, design: .monospaced)
                                        .tracking(0.8)
                                }
                                .foregroundStyle(lensHighlighted ? CameraTheme.accent : Color.white.opacity(0.86))
                                .padding(.horizontal, 13)
                                .frame(height: 32)
                                .background(
                                    Capsule()
                                        .fill(lensHighlighted ? CameraTheme.accent.opacity(0.18) : Color.white.opacity(0.08))
                                        .overlay(
                                            Capsule().stroke(
                                                lensHighlighted ? CameraTheme.accent.opacity(0.50) : Color.white.opacity(0.12),
                                                lineWidth: 0.6
                                            )
                                        )
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Optical Lens")
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 2)
                }

                // Row 2: Golden Triangle — Roll (left) · Physical Shutter (center) · Hero Camera Body (right)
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
                    .padding(.top, 6)

                // Row 3: Pure centered mode switcher (PHOTO / VIDEO)
                if !isRecordingVideo {
                    HStack(spacing: 28) {
                        modeTab("PHOTO", active: !isVideoMode, color: CameraTheme.accent) {
                            withAnimation(.easeOut(duration: 0.16)) { isVideoMode = false }
                        }
                        modeTab("VIDEO", active: isVideoMode, color: CameraTheme.record) {
                            withAnimation(.easeOut(duration: 0.16)) { isVideoMode = true }
                        }
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                }
            }
            .padding(.bottom, 8)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
            .background(Color.black)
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
                HStack(spacing: 6) {
                    Button(action: onToggleVideoQuality) {
                        Text(videoQuality.label)
                            .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                            .tracking(0.6)
                            .foregroundStyle(videoQuality == .cinema24 ? Color.white : CameraTheme.accent)
                            .padding(.horizontal, 10)
                            .frame(height: 24)
                            .background(
                                videoQuality == .cinema24
                                    ? AnyShapeStyle(CameraTheme.emberGradient)
                                    : AnyShapeStyle(Color.black.opacity(0.48)),
                                in: Capsule()
                            )
                            .overlay { Capsule().stroke(Color.white.opacity(videoQuality == .cinema24 ? 0.28 : 0.15), lineWidth: 0.75) }
                    }
                    .buttonStyle(.plain)

                    Button(action: onToggleVideoStabilization) {
                        HStack(spacing: 4) {
                            Image(systemName: videoStabilizationEnabled ? "figure.walk" : "hand.raised")
                                .pocketHUDFont(8.5, weight: .bold)
                            Text(videoStabilizationEnabled ? "STAB" : "OFF")
                                .pocketHUDFont(8, weight: .bold, design: .monospaced)
                                .tracking(0.6)
                        }
                        .foregroundStyle(videoStabilizationEnabled ? CameraTheme.accentGold : CameraTheme.muted)
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(Color.black.opacity(0.52), in: Capsule())
                        .overlay {
                            Capsule().stroke(
                                videoStabilizationEnabled ? CameraTheme.accentGold.opacity(0.50) : Color.white.opacity(0.15),
                                lineWidth: 0.75
                            )
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Toggle cinema video stabilization")
                }
            } else {
                HStack(spacing: 6) {
                    if captureMode == .standard {
                        Button(action: onToggleFilmLivePhoto) {
                            HStack(spacing: 4) {
                                Image(systemName: filmLivePhotoEnabled ? "livephoto" : "livephoto.slash")
                                    .pocketHUDFont(10, weight: .semibold)
                                if filmLivePhotoEnabled {
                                    Text("LIVE")
                                        .pocketHUDFont(8, weight: .bold, design: .monospaced)
                                        .tracking(0.6)
                                }
                            }
                            .foregroundStyle(filmLivePhotoEnabled ? CameraTheme.accentGold : CameraTheme.ink.opacity(0.68))
                            .padding(.horizontal, filmLivePhotoEnabled ? 9 : 7)
                            .frame(height: 24)
                            .background(
                                filmLivePhotoEnabled
                                    ? AnyShapeStyle(CameraTheme.accent.opacity(0.22))
                                    : AnyShapeStyle(Color.black.opacity(0.38)),
                                in: Capsule()
                            )
                            .overlay {
                                Capsule().stroke(
                                    filmLivePhotoEnabled ? CameraTheme.accentGold.opacity(0.60) : Color.white.opacity(0.12),
                                    lineWidth: 0.65
                                )
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Toggle Film Live Photo")
                    }

                    if isProRAWActive || showLiveHistogram {
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                showLiveHistogram.toggle()
                            }
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            HStack(spacing: 5) {
                                Text("RAW")
                                    .pocketHUDFont(8, weight: .bold, design: .monospaced)
                                    .tracking(0.8)
                                    .foregroundStyle(CameraTheme.accentGold.opacity(0.92))
                                if showLiveHistogram {
                                    LiveHistogramOverlay()
                                }
                            }
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(Color.black.opacity(0.42), in: Capsule())
                            .overlay {
                                Capsule().stroke(CameraTheme.accentGold.opacity(0.38), lineWidth: 0.65)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Toggle live luminance histogram")
                    }
                }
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
                            let label = lens.displayLabel(telephotoMultiplier: telephotoMultiplier)
                            Text(verbatim: label)
                                .pocketHUDFont(8.5, weight: .bold, design: .monospaced)
                                .foregroundStyle(isSelected ? Color.black : CameraTheme.ink.opacity(0.86))
                                .frame(minWidth: 34, minHeight: 24)
                                .padding(.horizontal, 4)
                                .background(isSelected ? CameraTheme.accent : Color.clear)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Lens \(lens.displayLabel(telephotoMultiplier: telephotoMultiplier))")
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

    private var inlineOpticalLensStrip: some View {
        let orderedLenses: [OpticalLens] = [.standard, .bokeh, .swirly, .xpan, .anamorphic, .halfFrame, .fisheye]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(orderedLenses) { lens in
                    let isSelected = lens == opticalLens
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            opticalLens = lens
                        }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: lens.symbolName)
                                .pocketHUDFont(10.5, weight: .semibold)
                            Text(lens.badgeCode)
                                .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                                .tracking(0.6)
                        }
                        .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.84))
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(
                            Capsule()
                                .fill(isSelected ? CameraTheme.accent : Color.white.opacity(0.09))
                                .overlay(
                                    Capsule().stroke(
                                        isSelected ? CameraTheme.accent : Color.white.opacity(0.14),
                                        lineWidth: 0.6
                                    )
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lens.title)
                }
            }
            .padding(.horizontal, 20)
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
                    .foregroundStyle(evActive ? CameraTheme.accentGold : CameraTheme.ink)
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background {
                        if evActive {
                            Capsule().fill(CameraTheme.accent.opacity(0.22))
                        } else {
                            Capsule().fill(.ultraThinMaterial)
                        }
                    }
                    .overlay {
                        Capsule().stroke(
                            showExposureSlider ? AnyShapeStyle(CameraTheme.accent.opacity(0.85)) : AnyShapeStyle(CameraTheme.glassBorder),
                            lineWidth: 0.85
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
                    .foregroundStyle(hasActiveFX ? Color.white : CameraTheme.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background {
                        if hasActiveFX {
                            Capsule().fill(CameraTheme.emberGradient)
                        } else {
                            Capsule().fill(.ultraThinMaterial)
                        }
                    }
                    .overlay {
                        Capsule().stroke(
                            hasActiveFX ? AnyShapeStyle(Color.white.opacity(0.25)) : AnyShapeStyle(CameraTheme.glassBorder),
                            lineWidth: 0.85
                        )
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

    private func modeTab(_ title: LocalizedStringKey, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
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

    private func triggerFilmToast(_ look: CCDLook) {
        filmToastTask?.cancel()
        withAnimation(.easeOut(duration: 0.16)) {
            activeFilmToast = look
        }
        filmToastTask = Task {
            try? await Task.sleep(for: .milliseconds(1150))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.25)) {
                    activeFilmToast = nil
                }
            }
        }
    }
}

/// Apple-minimalist bare-typography film dial with subtle optical scale ticks.
/// Zero capsules, zero heavy borders — just crisp film codes with a whisper-thin
/// warm gold dot under the active stock. Flicking updates both viewfinder and
/// the bottom-right Camera Body live with crisp mechanical haptic detents.
/// Pure-gesture mechanical camera film dial (Halide / Leica LUX style).
/// Uses direct `DragGesture` math instead of `ScrollView` so it never locks up,
/// aligns `G200` dead-center under the orange index tick on pixel 0, fires a
/// crisp mechanical haptic tick on every body crossed, and supports tap-to-select.
private struct FilmQuickDial: View {
    @Binding var selectedLook: CCDLook
    let isFullUnlocked: Bool
    let onSelect: (CCDLook) -> Void
    let onOpenCabinet: () -> Void

    @State private var dragTranslation: CGFloat = 0
    @State private var dragStartIndex: Int? = nil
    @State private var lastHapticIndex: Int = 0

    private let itemStep: CGFloat = 62

    private var looks: [CCDLook] {
        VisibleCameraStore.visibleLooks()
    }

    var body: some View {
        let items = looks
        let selectedIdx = items.firstIndex(of: selectedLook) ?? 0
        let baseIdx = dragStartIndex ?? selectedIdx
        let rawOffset = CGFloat(baseIdx) * itemStep - dragTranslation
        let clampedOffset = min(max(rawOffset, -itemStep * 0.35), CGFloat(max(0, items.count - 1)) * itemStep + itemStep * 0.35)
        let activeIdx = min(max(Int(round(clampedOffset / itemStep)), 0), max(0, items.count - 1))

        VStack(spacing: 4) {
            // Precision optical lens-ring tick hairline — dead-center orange index mark
            HStack(spacing: 6) {
                ForEach(0..<15, id: \.self) { idx in
                    Rectangle()
                        .fill(idx == 7 ? CameraTheme.accent : Color.white.opacity(idx % 2 == 0 ? 0.24 : 0.10))
                        .frame(width: idx == 7 ? 1.5 : 0.75, height: idx == 7 ? 6 : 3.5)
                }
            }

            GeometryReader { geo in
                let centerX = geo.size.width / 2
                ZStack {
                    ForEach(Array(items.enumerated()), id: \.element) { idx, look in
                        let xPos = centerX + CGFloat(idx) * itemStep - clampedOffset
                        let dist = abs(xPos - centerX)
                        if dist < centerX + itemStep {
                            let isCenter = idx == activeIdx
                            Text(look.badgeCode)
                                .pocketHUDFont(isCenter ? 12.5 : 10.5, weight: isCenter ? .bold : .medium, design: .monospaced)
                                .tracking(0.8)
                                .foregroundStyle(isCenter ? CameraTheme.accent : Color.white.opacity(max(0.18, 0.50 - Double(dist / centerX) * 0.30)))
                                .frame(width: itemStep, height: 36)
                                .position(x: xPos, y: 18)
                        }
                    }
                }
                .frame(width: geo.size.width, height: 36)
                .contentShape(Rectangle())
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.12),
                            .init(color: .black, location: 0.88),
                            .init(color: .clear, location: 1.0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if dragStartIndex == nil {
                                dragStartIndex = selectedIdx
                                lastHapticIndex = selectedIdx
                            }
                            dragTranslation = value.translation.width
                            let start = dragStartIndex ?? selectedIdx
                            let liveIdx = min(max(Int(round(CGFloat(start) - value.translation.width / itemStep)), 0), max(0, items.count - 1))
                            if liveIdx != lastHapticIndex {
                                lastHapticIndex = liveIdx
                                UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.55)
                                let newLook = items[liveIdx]
                                if newLook != selectedLook {
                                    selectedLook = newLook
                                    onSelect(newLook)
                                }
                            }
                        }
                        .onEnded { value in
                            let start = dragStartIndex ?? selectedIdx
                            if abs(value.translation.width) < 6 {
                                // Clean tap: tap center to open 22-camera cabinet, or tap side item to select it
                                let slotDelta = Int(round((value.location.x - centerX) / itemStep))
                                if slotDelta == 0 {
                                    dragStartIndex = nil
                                    dragTranslation = 0
                                    onOpenCabinet()
                                } else {
                                    let targetIdx = min(max(selectedIdx + slotDelta, 0), max(0, items.count - 1))
                                    let targetLook = items[targetIdx]
                                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.55)
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                        dragStartIndex = nil
                                        dragTranslation = 0
                                        selectedLook = targetLook
                                    }
                                    onSelect(targetLook)
                                }
                            } else {
                                // Flick with velocity inertia + magnetic snap
                                let predicted = CGFloat(start) - value.predictedEndTranslation.width / itemStep
                                let clamped = min(max(Int(round(predicted)), 0), max(0, items.count - 1))
                                let targetLook = items[clamped]
                                if targetLook != selectedLook {
                                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.55)
                                }
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                                    dragStartIndex = nil
                                    dragTranslation = 0
                                    selectedLook = targetLook
                                }
                                onSelect(targetLook)
                            }
                        }
                )
            }
            .frame(height: 36)
        }
        .frame(height: 46)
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
    let isVideoMode: Bool
    let isRecordingVideo: Bool
    let recordingDuration: TimeInterval
    let videoQuality: CCDVideoQuality
    let videoStabilizationEnabled: Bool
    let filmLivePhotoEnabled: Bool
    let exposureBias: Float
    @Binding var showExposureSlider: Bool
    let hasActiveFX: Bool
    let onFlash: () -> Void
    let onSwitchCamera: () -> Void
    let onToggleVideoQuality: () -> Void
    let onToggleVideoStabilization: () -> Void
    let onToggleFilmLivePhoto: () -> Void
    let onOpenRecipeStudio: () -> Void
    let onSettings: () -> Void
    @State private var showCaptureModes = false

    var body: some View {
        ZStack {
            if isRecordingVideo {
                HStack(spacing: 6) {
                    Circle().fill(CameraTheme.record).frame(width: 7, height: 7)
                    Text(formattedDuration(recordingDuration))
                        .pocketHUDFont(13, weight: .semibold, design: .monospaced)
                        .foregroundStyle(.white)
                }
            } else {
                HStack(spacing: 10) {
                    // Left (2 tactile buttons): Flash · LIVE (or STAB/24P in video)
                    Button(action: onFlash) {
                        Image(systemName: flashSymbol)
                            .pocketHUDFont(18, weight: .semibold)
                            .foregroundStyle(flashIsActive ? CameraTheme.accent : Color.white.opacity(0.92))
                            .frame(width: 38, height: 38)
                            .background(topButtonBackground(active: flashIsActive))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .opacity(isFlashAvailable && captureMode == .standard ? 1 : 0.35)
                    .disabled(!(isFlashAvailable && captureMode == .standard))
                    .accessibilityLabel(isFrontCamera ? "Screen fill light, \(flashLabel)" : "Flash, \(flashLabel)")

                    if isVideoMode {
                        Button(action: onToggleVideoStabilization) {
                            Image(systemName: videoStabilizationEnabled ? "figure.walk" : "hand.raised")
                                .pocketHUDFont(17, weight: .semibold)
                                .foregroundStyle(videoStabilizationEnabled ? CameraTheme.accent : Color.white.opacity(0.65))
                                .frame(width: 38, height: 38)
                                .background(topButtonBackground(active: videoStabilizationEnabled))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Toggle cinema video stabilization")

                        Button(action: onToggleVideoQuality) {
                            Text(videoQuality.label)
                                .pocketHUDFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(videoQuality == .cinema24 ? CameraTheme.accent : Color.white.opacity(0.82))
                                .padding(.horizontal, 10)
                                .frame(height: 36)
                                .background(
                                    Capsule()
                                        .fill(videoQuality == .cinema24 ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.08))
                                        .overlay(
                                            Capsule().stroke(
                                                videoQuality == .cinema24 ? CameraTheme.accent.opacity(0.42) : Color.white.opacity(0.12),
                                                lineWidth: 0.6
                                            )
                                        )
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button(action: onToggleFilmLivePhoto) {
                            Image(systemName: filmLivePhotoEnabled ? "livephoto" : "livephoto.slash")
                                .pocketHUDFont(18, weight: .semibold)
                                .foregroundStyle(filmLivePhotoEnabled ? CameraTheme.accent : Color.white.opacity(0.75))
                                .frame(width: 38, height: 38)
                                .background(topButtonBackground(active: filmLivePhotoEnabled))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Toggle Film Live Photo")
                    }

                    Spacer(minLength: 0)

                    // Right (3 tactile buttons): Flip · Import · More/Settings
                    squareTool("arrow.triangle.2.circlepath", label: "Switch camera", action: onSwitchCamera)
                    importTool
                    squareTool("ellipsis", label: "Open camera settings", action: onSettings)
                }
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 2)
        .background(Color.black.ignoresSafeArea(edges: .top))
        .sheet(isPresented: $showCaptureModes) {
            CaptureModePicker(selection: $captureMode, timerMode: $timerMode) {
                showCaptureModes = false
            }
            .presentationDetents([.height(430)])
            .presentationDragIndicator(.visible)
            .presentationBackground(CameraTheme.panel)
        }
    }

    private func formattedDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private var importTool: some View {
        PhotosPicker(selection: $pickedItem, matching: .images) {
            HUDIcon(systemName: "photo.on.rectangle", size: 17.5, weight: .semibold)
                .foregroundStyle(Color.white.opacity(0.92))
                .frame(width: 38, height: 38, alignment: .center)
                .background(topButtonBackground(active: false))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Import photo")
    }

    nonisolated private func topButtonBackground(active: Bool) -> some View {
        Circle()
            .fill(active ? CameraTheme.accent.opacity(0.16) : Color.white.opacity(0.08))
            .overlay(
                Circle().stroke(
                    active ? CameraTheme.accent.opacity(0.45) : Color.white.opacity(0.12),
                    lineWidth: 0.6
                )
            )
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
                .foregroundStyle(flashIsActive ? CameraTheme.accentGold : CameraTheme.ink.opacity(0.92))
                .padding(.horizontal, 12)
                .frame(height: CameraTheme.control)
                .background {
                    if flashIsActive {
                        Capsule().fill(CameraTheme.accent.opacity(0.24))
                    } else {
                        Capsule().fill(.ultraThinMaterial)
                    }
                }
                .overlay {
                    Capsule().stroke(
                        flashIsActive ? AnyShapeStyle(CameraTheme.accent.opacity(0.75)) : AnyShapeStyle(CameraTheme.glassBorder),
                        lineWidth: 0.85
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
                HStack(spacing: 6) {
                    Image(systemName: captureModeSymbol)
                        .pocketHUDFont(13, weight: .semibold)
                        .foregroundStyle(CameraTheme.accent)
                    Text(timerMode == .off ? captureMode.shortTitle : "\(captureMode.shortTitle) · \(timerMode.shortTitle)")
                        .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "chevron.down")
                        .pocketHUDFont(8, weight: .bold)
                        .foregroundStyle(CameraTheme.muted)
                }
                .foregroundStyle(CameraTheme.ink)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay { Capsule().stroke(CameraTheme.glassBorder, lineWidth: 0.85) }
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
                    .pocketHUDFont(18, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink.opacity(0.92))
                    .frame(width: 38, height: 38)
                    .background(topButtonBackground(active: false))
                if badge > 0 {
                    Text(badge, format: .number)
                        .pocketHUDFont(7.5, weight: .bold, design: .monospaced)
                        .foregroundStyle(.white)
                        .frame(minWidth: 14, minHeight: 14)
                        .background(CameraTheme.emberGradient, in: Circle())
                        .offset(x: 2, y: -2)
                }
            }
            .frame(width: 38, height: 38, alignment: .center)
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
        ZStack {
            HStack(spacing: 0) {
                Button(action: onRoll) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                        if let thumbnail {
                            Image(uiImage: thumbnail)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 54, height: 54)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        } else {
                            Image(systemName: "photo")
                                .font(.system(size: 19, weight: .regular))
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                    }
                    .frame(width: 54, height: 54)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 0.65)
                    }
                    .contentShape(Rectangle())
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .animation(.easeInOut(duration: 0.24), value: tiltUI.rotationDegrees)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Film Roll, \(rollCount) photos")

                Spacer(minLength: 0)

                // Borderless floating Hero Camera Body — balanced in height (54pt) with Roll thumbnail
                let isLocked = !ProductAccess.canUse(look, isFullUnlocked: isFullUnlocked)
                let remaining = PurchaseStore.shared.remainingFreeSaves(for: look)
                Button(action: onToggleCameraDrawer) {
                    ZStack(alignment: .topTrailing) {
                        CameraBodyThumbnail(look: look)
                            .frame(width: 66, height: 42)
                            .id(look)
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        if isLocked {
                            Text(remaining > 0 ? "\(remaining)" : "PRO")
                                .pocketHUDFont(6.5, weight: .bold, design: .monospaced)
                                .foregroundStyle(remaining > 0 ? Color.black : CameraTheme.accent)
                                .padding(.horizontal, 4)
                                .frame(height: 13)
                                .background(
                                    remaining > 0 ? CameraTheme.accent : Color.black.opacity(0.88),
                                    in: Capsule()
                                )
                                .overlay {
                                    if remaining == 0 {
                                        Capsule().stroke(CameraTheme.accent.opacity(0.65), lineWidth: 0.6)
                                    }
                                }
                                .offset(x: 4, y: -4)
                        }
                    }
                    .frame(width: 68, height: 54)
                    .contentShape(Rectangle())
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .animation(.easeInOut(duration: 0.24), value: tiltUI.rotationDegrees)
                }
                .buttonStyle(.plain)
                .disabled(isRecordingVideo)
                .opacity(isRecordingVideo ? 0.35 : 1)
                .accessibilityLabel("Current camera \(look.badgeCode), tap to switch cameras")
            }

            Button(action: onShutter) {
                ZStack {
                    // Refined brushed-metal outer rim + warm ivory optical shutter plunger
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.95),
                                    Color(red: 0.78, green: 0.76, blue: 0.72),
                                    Color.white.opacity(0.60)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 3.0
                        )
                        .frame(width: 74, height: 74)

                    if isVideoMode {
                        RoundedRectangle(cornerRadius: isRecordingVideo ? 7 : 29, style: .continuous)
                            .fill(CameraTheme.record)
                            .frame(width: isRecordingVideo ? 28 : 58, height: isRecordingVideo ? 28 : 58)
                            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isRecordingVideo)
                    } else {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.99, green: 0.98, blue: 0.95),
                                        Color(red: 0.92, green: 0.90, blue: 0.86)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 59, height: 59)
                            .scaleEffect(isCapturing ? 0.86 : 1.0)
                            .animation(.spring(response: 0.14, dampingFraction: 0.75), value: isCapturing)
                    }
                }
                .frame(width: CameraTheme.hit + 36, height: 82)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isCapturing && !isVideoMode)
            .accessibilityLabel(isVideoMode ? (isRecordingVideo ? "Stop recording" : "Start recording") : "Take photo")
            .accessibilityHint(isCapturing ? "Capture in progress" : "Double tap to capture")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 4)
    }
}

/// Leica LUX / Halide-style hairline horizon level centered in the viewfinder.
/// Appears subtly when holding the phone within ±14° of level, snaps to amber
/// gold with a tactile micro-tick when dead level (±1.2°), and stays hidden otherwise.
private struct HorizonLevelOverlay: View {
    @State private var tiltUI = DeviceTiltUI.shared
    @State private var wasLevel = false

    var body: some View {
        let dev = tiltUI.horizonDeviation
        let visible = abs(dev) <= 14.0
        let level = tiltUI.isLevel
        ZStack {
            if visible {
                // Fixed center reference ticks (left & right of center line)
                HStack(spacing: 46) {
                    Rectangle()
                        .fill(Color.white.opacity(level ? 0.0 : 0.45))
                        .frame(width: 8, height: 1)
                    Rectangle()
                        .fill(Color.white.opacity(level ? 0.0 : 0.45))
                        .frame(width: 8, height: 1)
                }
                // Live rotating hairline bar
                Rectangle()
                    .fill(level ? CameraTheme.accent : Color.white.opacity(0.72))
                    .frame(width: level ? 62 : 42, height: level ? 1.5 : 1)
                    .shadow(color: .black.opacity(0.6), radius: 1, y: 0.5)
                    .rotationEffect(.degrees(level ? 0 : -dev))
                    .animation(.easeOut(duration: 0.08), value: dev)
            }
        }
        .rotationEffect(.degrees(tiltUI.rotationDegrees))
        .allowsHitTesting(false)
        .onChange(of: level) { _, isNowLevel in
            if isNowLevel && !wasLevel && visible {
                UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.45)
            }
            wasLevel = isNowLevel
        }
    }
}

/// Compact Halide/Indigo-style 20-bin live luminance histogram embedded inside
/// the `RAW · P3` status pill when toggled on. Highlights bin turns amber when
/// > 3.5% of frame pixels clip.
private struct LiveHistogramOverlay: View {
    @State private var state = LiveHistogramState.shared

    var body: some View {
        let bins = state.bins
        HStack(alignment: .bottom, spacing: 1) {
            if bins.isEmpty {
                ForEach(0..<12, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 0.5)
                        .fill(Color.white.opacity(0.25))
                        .frame(width: 1.5, height: 3)
                }
            } else {
                ForEach(bins.indices, id: \.self) { i in
                    let h = max(2, CGFloat(bins[i]) * 12)
                    let isHighlightBin = i >= bins.count - 2 && state.highlightClipped
                    RoundedRectangle(cornerRadius: 0.5)
                        .fill(isHighlightBin ? CameraTheme.accent : Color.white.opacity(0.78))
                        .frame(width: 1.5, height: h)
                }
            }
        }
        .frame(height: 12, alignment: .bottom)
        .animation(.easeOut(duration: 0.18), value: bins)
    }
}

/// Tactile darkroom optical lens mount drawer — visually unified with
/// `LookSelectorView` (Aurel ambient darkroom surface, collector cards with
/// warm ember selected rim, top-right amber checkmark, and bespoke optical
/// format glyphs instead of generic SF Symbols).
private struct OpticalLensDrawer: View {
    @Binding var selection: OpticalLens
    let onDismiss: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 11),
        GridItem(.flexible(), spacing: 11)
    ]

    var body: some View {
        ZStack {
            AurelAmbientBackground(intensity: 0.9)

            VStack(spacing: 16) {
                // Header unified with LookSelector
                ZStack {
                    VStack(spacing: 2) {
                        Text("OPTICAL LENS")
                            .pocketFont(15.5, weight: .semibold)
                            .foregroundStyle(CameraTheme.ink)
                        Text("Mount onto any of 22 film bodies")
                            .pocketFont(11.5, weight: .medium)
                            .foregroundStyle(CameraTheme.muted)
                    }
                    HStack {
                        Button(action: onDismiss) {
                            Image(systemName: "xmark")
                                .pocketHUDFont(13, weight: .bold)
                                .foregroundStyle(CameraTheme.ink.opacity(0.85))
                                .frame(width: 34, height: 34)
                                .background(Color.white.opacity(0.08), in: Circle())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }
                .padding(.top, 20)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 11) {
                        ForEach(OpticalLens.allCases) { lens in
                            lensCard(lens)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private func lensCard(_ lens: OpticalLens) -> some View {
        let isSelected = selection == lens
        Button {
            withAnimation(.easeOut(duration: 0.16)) {
                selection = lens
            }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onDismiss()
        } label: {
            VStack(spacing: 8) {
                // Top row: monospaced lens code (left) + amber checkmark badge (right)
                HStack(alignment: .center) {
                    Text(lens.badgeCode)
                        .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                        .tracking(0.6)
                        .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.muted)

                    Spacer(minLength: 4)

                    if isSelected {
                        ZStack {
                            Circle()
                                .fill(CameraTheme.accent)
                                .frame(width: 19, height: 19)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.black)
                        }
                    }
                }
                .frame(height: 19)

                // Centerpiece: warm darkroom spotlight + bespoke optical glyph
                ZStack {
                    RadialGradient(
                        colors: [
                            (isSelected ? CameraTheme.accent : Color.white).opacity(isSelected ? 0.22 : 0.08),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: 38
                    )
                    OpticalLensGlyph(lens: lens, isSelected: isSelected)
                }
                .frame(height: 46)

                // Title & optical character hint
                VStack(spacing: 2) {
                    Text(lens.title)
                        .pocketFont(12.5, weight: .semibold)
                        .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(lens.subtitle)
                        .pocketFont(9.5, weight: .medium)
                        .foregroundStyle(CameraTheme.muted.opacity(0.88))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(CameraTheme.cameraWell.opacity(isSelected ? 0.74 : 0.48))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        isSelected ? AnyShapeStyle(CameraTheme.emberGradient) : AnyShapeStyle(CameraTheme.glassBorder),
                        lineWidth: isSelected ? 1.6 : 0.75
                    )
            }
            .shadow(
                color: isSelected ? CameraTheme.accent.opacity(0.28) : Color.black.opacity(0.24),
                radius: isSelected ? 12 : 6,
                y: 4
            )
        }
        .buttonStyle(.plain)
    }
}

/// Bespoke tactile micro-illustrations for each mountable optical lens/format,
/// matching the studio hardware aesthetic of `CameraBodyThumbnail`.
private struct OpticalLensGlyph: View {
    let lens: OpticalLens
    let isSelected: Bool

    private var strokeColor: Color {
        isSelected ? CameraTheme.ink : CameraTheme.ink.opacity(0.78)
    }

    var body: some View {
        switch lens {
        case .standard:
            // Classic 35mm prime lens barrel rings + amber focus index dot
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.14, green: 0.16, blue: 0.20), Color(red: 0.04, green: 0.04, blue: 0.05)],
                            center: .center, startRadius: 2, endRadius: 19
                        )
                    )
                    .frame(width: 36, height: 36)
                Circle()
                    .stroke(strokeColor.opacity(0.55), lineWidth: 1.4)
                    .frame(width: 36, height: 36)
                Circle()
                    .stroke(strokeColor.opacity(0.32), lineWidth: 1)
                    .frame(width: 24, height: 24)
                Circle()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: 5, height: 5)
                    .offset(x: -4, y: -4)
                Circle()
                    .fill(CameraTheme.accent)
                    .frame(width: 3.5, height: 3.5)
                    .offset(y: -15)
            }

        case .xpan:
            // Ultra-wide 65:24 Hasselblad XPan panoramic film gate
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 72, height: 26)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(strokeColor.opacity(0.75), lineWidth: 1.3)
                    .frame(width: 72, height: 26)
                Text("65:24")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .tracking(1.0)
                    .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.muted)
            }

        case .anamorphic:
            // 2.39:1 cinema gate pierced by a luminous Panavision blue horizontal streak
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .frame(width: 68, height: 28)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(strokeColor.opacity(0.72), lineWidth: 1.2)
                    .frame(width: 68, height: 28)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [.clear, Color(red: 0.25, green: 0.72, blue: 1.0), .white, Color(red: 0.25, green: 0.72, blue: 1.0), .clear],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                    .frame(width: 78, height: 2.6)
                    .shadow(color: Color(red: 0.25, green: 0.75, blue: 1.0).opacity(0.9), radius: 4)
                Circle()
                    .fill(.white)
                    .frame(width: 6, height: 6)
                    .shadow(color: Color(red: 0.3, green: 0.8, blue: 1.0), radius: 4)
            }

        case .halfFrame:
            // 35mm diptych split by darkroom septum divider
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color.white.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .stroke(strokeColor.opacity(0.75), lineWidth: 1.2)
                    )
                    .overlay(
                        Text("1")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.muted)
                    )
                    .frame(width: 22, height: 32)
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(Color.white.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .stroke(strokeColor.opacity(0.75), lineWidth: 1.2)
                    )
                    .overlay(
                        Text("2")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.muted)
                    )
                    .frame(width: 22, height: 32)
            }

        case .fisheye:
            // 8mm circular barrel with spherical convex glass reflection
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.white.opacity(0.16), Color.black.opacity(0.85)],
                            center: UnitPoint(x: 0.36, y: 0.34),
                            startRadius: 2,
                            endRadius: 20
                        )
                    )
                    .frame(width: 36, height: 36)
                Circle()
                    .stroke(strokeColor.opacity(0.85), lineWidth: 1.6)
                    .frame(width: 36, height: 36)
                Circle()
                    .trim(from: 0.56, to: 0.78)
                    .stroke(Color.white.opacity(0.65), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(width: 26, height: 26)
            }

        case .bokeh:
            // f/1.4 shallow optical aperture — crisp center + dreamy bokeh orbs
            ZStack {
                Circle()
                    .stroke(strokeColor.opacity(0.32), lineWidth: 1.2)
                    .frame(width: 38, height: 38)
                Circle()
                    .fill((isSelected ? CameraTheme.accent : strokeColor).opacity(0.28))
                    .frame(width: 12, height: 12)
                    .offset(x: -10, y: -8)
                Circle()
                    .fill((isSelected ? CameraTheme.accent : strokeColor).opacity(0.20))
                    .frame(width: 9, height: 9)
                    .offset(x: 11, y: 9)
                Circle()
                    .fill(isSelected ? CameraTheme.accent : strokeColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: (isSelected ? CameraTheme.accent : .white).opacity(0.55), radius: 3)
            }

        case .swirly:
            // Helios 44-2 sharp center subject + concentric tangential bokeh swirl arcs
            ZStack {
                Circle()
                    .stroke(strokeColor.opacity(0.28), style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
                    .frame(width: 38, height: 38)
                Circle()
                    .stroke(strokeColor.opacity(0.55), style: StrokeStyle(lineWidth: 1.3, dash: [8, 4]))
                    .frame(width: 26, height: 26)
                    .rotationEffect(.degrees(25))
                Circle()
                    .fill(isSelected ? CameraTheme.accent : strokeColor)
                    .frame(width: 7, height: 7)
                    .shadow(color: (isSelected ? CameraTheme.accent : .white).opacity(0.5), radius: 3)
            }
        }
    }
}

