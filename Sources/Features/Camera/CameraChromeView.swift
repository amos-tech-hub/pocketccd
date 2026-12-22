import PhotosUI
import SwiftUI

struct CameraChrome: View {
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
    let videoStabilizationEnabled: Bool
    let filmLivePhotoEnabled: Bool
    let isProRAWActive: Bool
    let selfieFillColor: SelfieFillColor
    let hasActiveFX: Bool
    let activeRecipeName: String?
    let isFullUnlocked: Bool
    let lastThumbnail: UIImage?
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
    @State private var isCameraDrawerOpen = false
    @State private var showExposureSlider = false
    @State private var activeFilmToast: CCDLook? = nil
    @State private var filmToastTask: Task<Void, Never>? = nil
    @AppStorage("showLiveHistogram") private var showLiveHistogram = false

    var body: some View {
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
                        .padding(.bottom, 14)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                    }
                }
                .overlay {
                    HorizonLevelOverlay()
                }

            VStack(spacing: 0) {
                // Optional inline EV slider — only appears when user taps ±EV
                if showExposureSlider && !isRecordingVideo {
                    inlineExposureSlider
                        .padding(.horizontal, 28)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                        .transition(.opacity)
                }

                // Row 1: Clean utility bar above shutter — EV pill (left) · FX pill (right)
                if !isRecordingVideo {
                    HStack {
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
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
        .padding(.horizontal, 16)
        .padding(.top, 2)
        .padding(.bottom, 2)
        .background(Color.black)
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
                .accessibilityLabel("Pocket Roll, \(rollCount) photos")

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

