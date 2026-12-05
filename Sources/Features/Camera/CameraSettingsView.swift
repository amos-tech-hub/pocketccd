import AVFoundation
import SwiftUI
import UIKit

struct CameraSettingsView: View {
    @Binding var focalLengthRaw: Int
    @Binding var dateStampFormatRaw: String
    @Binding var gridEnabled: Bool
    @Binding var dateStampEnabled: Bool
    @Binding var aspectRatio: CaptureAspectRatio
    @Binding var autoSaveEnabled: Bool
    @Binding var capturePreviewEnabled: Bool
    @Binding var gestureShutterEnabled: Bool
    @Binding var delayedRollEnabled: Bool
    @Binding var rollCapacity: Int
    @Binding var shutterSoundEnabled: Bool
    @Binding var sensorFingerprintEnabled: Bool
    @Binding var keepOriginalFrames: Bool
    let rollStore: RollStore
    let pairedCapture: PairedCaptureService
    let selectedLook: CCDLook
    let calibrationStore: CalibrationStore
    @Bindable var camera: CameraController
    @Bindable var purchaseStore: PurchaseStore
    @AppStorage(LocationTagger.enabledKey) private var locationTaggingEnabled = false
    @AppStorage("halationLevel") private var halationLevel = 2
    @AppStorage("vintageLcdPreviewEnabled") private var vintageLcdPreviewEnabled = false
    @AppStorage("shareBorderEnabled") private var shareBorderEnabled = true
    let onDualMemory: () -> Void
    let onPairedCapture: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var originalStats = OriginalArchiveStats()
    @State private var showClearOriginals = false
    @State private var isClearingOriginals = false

    private var originalStatsLine: String {
        "\(originalStats.captures) · \(originalStats.bytes.formatted(.byteCount(style: .file)))"
    }

    private func refreshOriginalStats() async {
        originalStats = await OriginalFrameArchive.shared.stats()
    }

    private var summaryLine: String {
        let save = autoSaveEnabled
            ? String(localized: "AUTO SAVE")
            : String(localized: "REVIEW FIRST")
        return "\(selectedLook.badgeCode)  ·  \(aspectRatio.rawValue)  ·  \(save)  ·  \(rollStore.entries.count)/\(rollStore.capacity)"
    }

    var body: some View {
        ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Camera Setup")
                            .pocketFont(28, weight: .bold)
                            .foregroundStyle(CameraTheme.ink)
                        Text(verbatim: summaryLine)
                            .pocketFont(11, weight: .semibold, design: .monospaced)
                            .tracking(1.0)
                            .foregroundStyle(CameraTheme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 2)
                    .padding(.top, 4)
                    SettingsGroup("CAMERA", symbol: "viewfinder") {
                        SettingsToggleRow("Composition grid", symbol: "grid", isOn: $gridEnabled)
                        SettingsDivider()
                        SettingsToggleRow("2.5″ CCD LCD Preview", symbol: "tv", isOn: $vintageLcdPreviewEnabled)
                        SettingsDivider()
                        SettingsToggleRow("Date stamp", symbol: "calendar", isOn: $dateStampEnabled)
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Date stamp format", systemImage: "textformat")
                                .pocketFont(14.5, weight: .medium)
                                .foregroundStyle(CameraTheme.ink)
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                                ForEach(DateStampFormat.allCases) { format in
                                    let isSelected = dateStampFormatRaw == format.rawValue
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { dateStampFormatRaw = format.rawValue }
                                    } label: {
                                        Text(format.title)
                                            .pocketHUDFont(11.5, weight: .bold, design: .monospaced)
                                            .tracking(0.5)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .foregroundStyle(isSelected ? .black : CameraTheme.ink)
                                            .background(
                                                isSelected ? CameraTheme.accent : Color.white.opacity(0.06),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                            .overlay {
                                                if !isSelected {
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Photo shape", systemImage: "aspectratio")
                                .pocketFont(14.5, weight: .medium)
                                .foregroundStyle(CameraTheme.ink)
                            HStack(spacing: 8) {
                                ForEach(CaptureAspectRatio.allCases) { ratio in
                                    let isSelected = aspectRatio == ratio
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { aspectRatio = ratio }
                                    } label: {
                                        Text(ratio.rawValue)
                                            .pocketHUDFont(11.5, weight: .bold, design: .monospaced)
                                            .tracking(0.5)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .foregroundStyle(isSelected ? .black : CameraTheme.ink)
                                            .background(
                                                isSelected ? CameraTheme.accent : Color.white.opacity(0.06),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                            .overlay {
                                                if !isSelected {
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Focal length", systemImage: "camera.aperture")
                                .pocketFont(14.5, weight: .medium)
                                .foregroundStyle(CameraTheme.ink)
                            HStack(spacing: 8) {
                                ForEach([35, 50], id: \.self) { mm in
                                    let isSelected = focalLengthRaw == mm
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { focalLengthRaw = mm }
                                    } label: {
                                        Text(verbatim: "\(mm) mm")
                                            .pocketHUDFont(11.5, weight: .bold, design: .monospaced)
                                            .tracking(0.5)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .foregroundStyle(isSelected ? .black : CameraTheme.ink)
                                            .background(
                                                isSelected ? CameraTheme.accent : Color.white.opacity(0.06),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                            .overlay {
                                                if !isSelected {
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Glow", systemImage: "sun.max")
                                .pocketFont(14.5, weight: .medium)
                                .foregroundStyle(CameraTheme.ink)
                            HStack(spacing: 6) {
                                ForEach(HalationLevel.allCases) { level in
                                    let isSelected = halationLevel == level.rawValue
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { halationLevel = level.rawValue }
                                    } label: {
                                        Text(level.title)
                                            .pocketHUDFont(11.5, weight: .semibold)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .foregroundStyle(isSelected ? .black : CameraTheme.ink)
                                            .background(
                                                isSelected ? CameraTheme.accent : Color.white.opacity(0.06),
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            )
                                            .overlay {
                                                if !isSelected {
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        SettingsDivider()
                        SettingsToggleRow("Location tag", symbol: "location", isOn: $locationTaggingEnabled)
                    }
                    PocketFootnote("Location is written into new photos only while this switch is on.")
                    SettingsGroup("SAVE & ROLL", symbol: "film.stack") {
                        SettingsToggleRow("Capture preview", symbol: "eye", isOn: $capturePreviewEnabled)
                        SettingsDivider()
                        SettingsToggleRow("Automatically save photos", symbol: "square.and.arrow.down", isOn: $autoSaveEnabled)
                        SettingsDivider()
                        SettingsToggleRow("Share frame", symbol: "rectangle.inset.filled", isOn: $shareBorderEnabled)
                        SettingsDivider()
                        NavigationLink {
                            PocketRollView(store: rollStore)
                        } label: {
                            SettingsLinkRow("Current roll", symbol: "film", value: "\(rollStore.entries.count)/\(rollStore.capacity)")
                        }
                        SettingsDivider()
                        HStack(spacing: 8) {
                            Text("Roll size")
                                .pocketFont(14.5, weight: .medium)
                                .foregroundStyle(CameraTheme.ink)
                            Spacer(minLength: 8)
                            ForEach([12, 24], id: \.self) { size in
                                let isSelected = rollCapacity == size
                                Button {
                                    withAnimation(.easeOut(duration: 0.16)) { rollCapacity = size }
                                } label: {
                                    Text(verbatim: "\(size)")
                                        .pocketFont(12, weight: .bold, design: .monospaced)
                                        .foregroundStyle(isSelected ? .black : CameraTheme.ink)
                                        .frame(width: 48, height: 34)
                                        .background(
                                            isSelected ? CameraTheme.accent : Color.white.opacity(0.06),
                                            in: Capsule()
                                        )
                                        .overlay {
                                            if !isSelected {
                                                Capsule().stroke(Color.white.opacity(0.09), lineWidth: 0.75)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .disabled(size < rollStore.entries.count)
                            }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        SettingsDivider()
                        SettingsToggleRow("Delayed development", symbol: "hourglass", isOn: $delayedRollEnabled)
                    }
                    SettingsGroup("NEGATIVES", symbol: "tray.and.arrow.down") {
                        SettingsToggleRow("Keep digital negatives", symbol: "photo.on.rectangle.angled", isOn: $keepOriginalFrames)
                        if originalStats.captures > 0 {
                            SettingsDivider()
                            HStack(spacing: 8) {
                                Text("On this iPhone")
                                    .pocketFont(12.5)
                                    .foregroundStyle(CameraTheme.ink)
                                Spacer(minLength: 8)
                                Text(verbatim: originalStatsLine)
                                    .pocketFont(9, weight: .bold, design: .monospaced)
                                    .foregroundStyle(CameraTheme.muted)
                                Button {
                                    showClearOriginals = true
                                } label: {
                                    Text("CLEAR")
                                        .pocketFont(10, weight: .semibold)
                                        .foregroundStyle(CameraTheme.ink)
                                        .padding(.horizontal, 12)
                                        .frame(height: 30)
                                        .background(Color.white.opacity(0.08), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.leading, 12)
                            .padding(.trailing, 8)
                            .frame(height: 50)
                        }
                    }
                    PocketFootnote("Like a negative, every shot keeps the camera’s untouched file. Re-develop it with another camera later, or re-run a new tuning on old photos. Files stay on this iPhone.")
                    SettingsGroup("SHOOTING", symbol: "camera.fill") {
                        Button {
                            if let url = URL(string: "shortcuts://") {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "bolt.circle")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(CameraTheme.accent)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Action Button & Lock Screen")
                                        .pocketFont(14.5, weight: .medium)
                                        .foregroundStyle(CameraTheme.ink)
                                    Text("Bind Pocket CCD to Action Button, Control Center, or Siri via Shortcuts.")
                                        .pocketFont(11.5)
                                        .foregroundStyle(CameraTheme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CameraTheme.muted)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        SettingsDivider()
                        NavigationLink {
                            CreativeCaptureSettingsView(
                                gestureShutterEnabled: $gestureShutterEnabled,
                                shutterSoundEnabled: $shutterSoundEnabled,
                                sensorFingerprintEnabled: $sensorFingerprintEnabled,
                                pairedCapture: pairedCapture,
                                onDualMemory: { dismiss(); onDualMemory() },
                                onPairedCapture: { dismiss(); onPairedCapture() }
                            )
                        } label: {
                            SettingsLinkRow("Group and paired capture", symbol: "person.2.crop.square.stack")
                        }
                        SettingsDivider()
                        NavigationLink {
                            ManualCameraControlsView(camera: camera)
                        } label: {
                            SettingsLinkRow("Exposure and white balance", symbol: "dial.high",
                                            value: camera.proModeEnabled
                                                ? String(localized: "Manual")
                                                : String(localized: "Automatic"))
                        }
                    }
                    SettingsGroup("POCKETCCD", symbol: "camera.aperture") {
                        if purchaseStore.isFullUnlocked {
                            PocketLabeledRow(
                                title: "Pocket CCD Full",
                                detail: "Every camera body is unlocked on this Apple Account.",
                                value: String(localized: "Unlocked"),
                                symbol: "checkmark.seal.fill"
                            )
                        } else {
                            NavigationLink {
                                UpgradeView(store: purchaseStore, source: .settings)
                            } label: {
                                SettingsLinkRow("Pocket CCD Full", symbol: "sparkles", value: String(localized: "One-time purchase"))
                            }
                            SettingsDivider()
                            Button {
                                Task { await purchaseStore.restorePurchases(source: .settings) }
                            } label: {
                                SettingsLinkRow("Restore Purchases", symbol: "arrow.clockwise", showsChevron: false)
                            }
                            .buttonStyle(.plain)
                        }
                        SettingsDivider()
                        NavigationLink { PocketCameraGuideView() } label: { SettingsLinkRow("Camera Guide", symbol: "book.closed") }
                        SettingsDivider()
                        NavigationLink { PocketPrivacyView() } label: { SettingsLinkRow("Privacy", symbol: "hand.raised") }
                        SettingsDivider()
                        NavigationLink { PocketAboutView() } label: { SettingsLinkRow("About Pocket CCD", symbol: "info.circle") }
                    }
                    HStack(spacing: 18) {
                        Label("Tap to focus", systemImage: "viewfinder")
                        Label("Pinch to zoom", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    .font(.caption)
                    .foregroundStyle(CameraTheme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 12)
                }
                .padding(16)
                // Duo / iPad width: keep the settings column readable instead
                // of stretching every row across 1500 pt.
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
        .background(CameraTheme.background)
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
        .pocketPageEntrance()
        .task {
            await purchaseStore.refreshEntitlements()
            LocationTagger.shared.resumeIfEnabledAndAuthorized()
            await refreshOriginalStats()
        }
        .onChange(of: locationTaggingEnabled) { _, enabled in
            LocationTagger.shared.setEnabled(enabled)
        }
        .overlay {
            PocketSheet("DIGITAL NEGATIVES", isPresented: $showClearOriginals) {
                PocketActionRow(
                    title: isClearingOriginals ? "Deleting…" : "Delete negatives",
                    symbol: "trash",
                    destructive: true
                ) {
                    guard !isClearingOriginals else { return }
                    isClearingOriginals = true
                    showClearOriginals = false
                    Task { @MainActor in
                        await OriginalFrameArchive.shared.removeAll()
                        await refreshOriginalStats()
                        isClearingOriginals = false
                    }
                }
                PocketSheetDivider()
                PocketActionRow(title: "Cancel", symbol: "xmark") {
                    showClearOriginals = false
                }
            }
        }
        .overlay {
            PocketAlert(
                title: "POCKETCCD",
                message: purchaseStore.purchaseMessage ?? "",
                isPresented: Binding(
                    get: { purchaseStore.purchaseMessage != nil },
                    set: { if !$0 { purchaseStore.dismissMessage() } }
                )
            )
        }
    }
}

private struct CameraSetupSummary: View {
    let look: CCDLook
    let aspectRatio: CaptureAspectRatio
    let autoSaveEnabled: Bool
    let rollCount: Int

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().stroke(CameraTheme.line, lineWidth: 7)
                Circle().stroke(CameraTheme.accent.opacity(0.9), lineWidth: 2)
                Image(systemName: "camera.aperture")
                    .font(.title2)
                    .foregroundStyle(CameraTheme.accent)
            }
            .frame(width: 66, height: 66)
            VStack(alignment: .leading, spacing: 7) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("YOUR POCKET CAMERA")
                        .font(.caption2.monospaced().bold())
                        .tracking(1.2)
                        .foregroundStyle(CameraTheme.accent)
                    Text(look.rawValue)
                        .font(.title3.monospaced().weight(.bold))
                }
                Text("\(aspectRatio.rawValue)  ·  \(autoSaveEnabled ? String(localized: "AUTO SAVE") : String(localized: "REVIEW FIRST"))  ·  \(rollCount)/24")
                    .font(.caption.monospaced().weight(.medium))
                    .foregroundStyle(CameraTheme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(
            CameraTheme.cameraWell,
            in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
        }
    }
}

private struct SettingsGroup<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content
    init(_ title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CameraTheme.accent.opacity(0.85))
                Text(LocalizedStringKey(title))
                    .pocketFont(11, weight: .bold, design: .monospaced)
                    .tracking(1.6)
                    .foregroundStyle(CameraTheme.muted)
            }
            .padding(.leading, 4)
            VStack(spacing: 0) { content }
                .background(
                    CameraTheme.cameraWell,
                    in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                )
                .clipShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                }
        }
    }
}

private struct SettingsToggleRow: View {
    let title: String; let symbol: String; @Binding var isOn: Bool
    init(_ title: String, symbol: String, isOn: Binding<Bool>) { self.title = title; self.symbol = symbol; _isOn = isOn }
    var body: some View {
        HStack(spacing: 10) {
            Text(LocalizedStringKey(title))
                .pocketFont(14.5, weight: .medium)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 8)
            PocketToggle(isOn: $isOn)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(minHeight: 54)
    }
}

private struct SettingsLinkRow: View {
    let title: String; let symbol: String; var value: String?
    var showsChevron = true
    init(_ title: String, symbol: String, value: String? = nil, showsChevron: Bool = true) {
        self.title = title; self.symbol = symbol; self.value = value; self.showsChevron = showsChevron
    }
    var body: some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(title))
                .pocketFont(14.5, weight: .medium)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .pocketFont(11, weight: .semibold, design: .monospaced)
                    .tracking(0.6)
                    .foregroundStyle(CameraTheme.muted)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CameraTheme.muted)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

private struct SettingsDivider: View {
    var body: some View { Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1) }
}

private struct ManualCameraControlsView: View {
    @Bindable var camera: CameraController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PocketPageTitle(
                    title: "Manual Controls",
                    subtitle: "Fixed ISO, shutter and Kelvin. Leave it off for the fastest point-and-shoot."
                )

                SettingsGroup("EXPOSURE", symbol: "dial.high") {
                    SettingsToggleRow("Manual exposure", symbol: "dial.high", isOn: Binding(
                        get: { camera.proModeEnabled },
                        set: { camera.setProMode($0) }
                    ))
                    if camera.proModeEnabled {
                        SettingsDivider()
                        VStack(spacing: 16) {
                            ProValueSlider(
                                title: "ISO",
                                value: Double(camera.manualISO),
                                range: 25 ... 1600,
                                displayValue: camera.manualISO.formatted(.number.precision(.fractionLength(0))),
                                onChange: { camera.setManualISO(Float($0)) }
                            )
                            ProValueSlider(
                                title: "SHUTTER",
                                value: camera.shutterSeconds,
                                range: 1.0 / 1000.0 ... 1.0 / 4.0,
                                displayValue: shutterLabel(camera.shutterSeconds),
                                onChange: camera.setShutterSeconds
                            )
                        }
                        .padding(12)
                    }
                }

                SettingsGroup("WHITE BALANCE", symbol: "thermometer") {
                    VStack(spacing: 16) {
                        ProValueSlider(
                            title: "KELVIN",
                            value: Double(camera.whiteBalanceKelvin),
                            range: 3000 ... 8000,
                            displayValue: "\(Int(camera.whiteBalanceKelvin))K",
                            onChange: { camera.setWhiteBalanceKelvin(Float($0)) }
                        )
                    }
                    .padding(12)
                    SettingsDivider()
                    Button(action: camera.setAutoWhiteBalance) {
                        Text("USE AUTO WHITE BALANCE")
                            .pocketFont(9, weight: .bold, design: .monospaced)
                            .tracking(1.4)
                            .foregroundStyle(CameraTheme.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(height: 50)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                PocketFootnote("Lower values look cooler; higher values look warmer. Auto is recommended for changing light.")
            }
            .padding(14)
        }
        .background(CameraTheme.background)
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
        .pocketPageEntrance()
    }

    private func shutterLabel(_ seconds: Double) -> String {
        seconds >= 1 ? seconds.formatted(.number.precision(.fractionLength(1))) + "s" : "1/\(Int((1 / seconds).rounded()))"
    }
}

private struct CreativeCaptureSettingsView: View {
    @Binding var gestureShutterEnabled: Bool
    @Binding var shutterSoundEnabled: Bool
    @Binding var sensorFingerprintEnabled: Bool
    let pairedCapture: PairedCaptureService
    let onDualMemory: () -> Void
    let onPairedCapture: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PocketPageTitle(
                    title: "More Ways to Shoot",
                    subtitle: "Group capture, gesture shutter and paired devices."
                )

                SettingsGroup("CAMERA CHARACTER", symbol: "camera.aperture") {
                    SettingsToggleRow("Shutter sound", symbol: "speaker.wave.2", isOn: $shutterSoundEnabled)
                    SettingsDivider()
                    SettingsToggleRow("Personal sensor character", symbol: "camera.aperture", isOn: $sensorFingerprintEnabled)
                }
                PocketFootnote("Keeps a subtle, stable sensor pattern on this device. It never leaves your phone.")

                SettingsGroup("GROUP CAPTURE", symbol: "person.2.crop.square.stack") {
                    SettingsToggleRow("Open-hand shutter", symbol: "hand.raised", isOn: $gestureShutterEnabled)
                    SettingsDivider()
                    NavigationLink {
                        PairedCaptureView(service: pairedCapture, onLocalShutter: onPairedCapture)
                    } label: {
                        SettingsLinkRow("Two-device paired capture", symbol: "antenna.radiowaves.left.and.right")
                    }
                }
                PocketFootnote("The hand gesture works only with the 3s or 10s timer and requires three stable detections.")

                SettingsGroup("DUAL MEMORY", symbol: "person.2.crop.square.stack") {
                    Button(action: onDualMemory) {
                        HStack(spacing: 8) {
                            Text("Capture scene + reaction")
                                .pocketFont(12.5)
                                .foregroundStyle(CameraTheme.ink)
                            Spacer(minLength: 8)
                            Image(systemName: "camera.viewfinder")
                                .pocketFont(12, weight: .semibold)
                                .foregroundStyle(CameraTheme.accent)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                PocketFootnote(LocalizedStringResource(stringLiteral: DualMemoryController.isSimultaneousSupported
                     ? "This device supports simultaneous front/rear capture."
                     : "This device uses an explicitly guided rear-then-front fallback."))
            }
            .padding(14)
        }
        .background(CameraTheme.background)
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
        .pocketPageEntrance()
    }
}

private struct ProValueSlider: View {
    let title: LocalizedStringResource
    let value: Double
    let range: ClosedRange<Double>
    let displayValue: String
    let onChange: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title)
                    .pocketFont(8.5, weight: .bold, design: .monospaced)
                    .tracking(1.2)
                    .foregroundStyle(CameraTheme.muted)
                Spacer(minLength: 8)
                Text(verbatim: displayValue)
                    .pocketFont(9, weight: .bold, design: .monospaced)
                    .tracking(0.8)
                    .foregroundStyle(CameraTheme.accent)
            }
            GeometryReader { proxy in
                let width = proxy.size.width
                let fraction = min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14)).frame(height: 3)
                    Capsule().fill(CameraTheme.accent).frame(width: max(3, width * fraction), height: 3)
                    Circle()
                        .fill(CameraTheme.accent)
                        .frame(width: 16, height: 16)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                        .offset(x: min(max(0, width * fraction - 8), width - 16))
                }
                .frame(height: 20)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let fraction = min(max(gesture.location.x / width, 0), 1)
                            onChange(range.lowerBound + (range.upperBound - range.lowerBound) * fraction)
                        }
                )
            }
            .frame(height: 20)
        }
    }
}

enum CaptureTimer: Int, CaseIterable, Identifiable {
    case off = 0
    case three = 3
    case ten = 10

    var id: Self { self }
    var seconds: Int { rawValue }
    var shortTitle: String { self == .off ? "OFF" : "\(rawValue)S" }
    var title: LocalizedStringResource {
        switch self {
        case .off: "Timer off"
        case .three: "3 seconds"
        case .ten: "10 seconds"
        }
    }
}

