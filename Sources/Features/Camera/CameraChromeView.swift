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

