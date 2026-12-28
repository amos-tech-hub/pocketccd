import AVFoundation
import StoreKit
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
    @State private var showOfferCodeSheet = false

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
                    .padding(.top, 0)
                    SettingsGroup("APPEARANCE", symbol: "paintpalette") {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 11) {
                                SettingsRowIcon(symbol: "circle.lefthalf.filled")
                                Text("Camera Finish")
                                    .pocketFont(14.5, weight: .medium)
                                    .foregroundStyle(CameraTheme.ink)
                            }
                            HStack(spacing: 4) {
                                ForEach(AppUITheme.allCases) { theme in
                                    let isSelected = ThemeStore.shared.current == theme
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            ThemeStore.shared.current = theme
                                        }
                                        UISelectionFeedbackGenerator().selectionChanged()
                                    } label: {
                                        HStack(spacing: 7) {
                                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                .fill(
                                                    LinearGradient(
                                                        colors: [theme.swatchBackground, theme.swatchAccent],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                                .frame(width: 14, height: 14)
                                                .overlay {
                                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                        .stroke(Color.white.opacity(0.28), lineWidth: 0.6)
                                                }
                                            Text(theme.title)
                                                .pocketHUDFont(11, weight: .semibold)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                        .foregroundStyle(isSelected ? CameraTheme.selectedPillText : CameraTheme.ink.opacity(0.78))
                                        .background(
                                            isSelected ? CameraTheme.selectedPillFill : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        )
                                        .overlay {
                                            if isSelected {
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .stroke(CameraTheme.selectedPillBorder, lineWidth: 0.9)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.07), lineWidth: 0.6)
                            }
                        }
                        .padding(14)
                    }
                    SettingsGroup("CAMERA", symbol: "viewfinder") {
                        SettingsToggleRow("Composition grid", symbol: "grid", isOn: $gridEnabled)
                        SettingsDivider()
                        SettingsToggleRow("2.5″ CCD LCD Preview", symbol: "tv", isOn: $vintageLcdPreviewEnabled)
                        SettingsDivider()
                        SettingsToggleRow("Date stamp", symbol: "calendar", isOn: $dateStampEnabled)
                        if dateStampEnabled {
                            SettingsDivider()
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 11) {
                                    SettingsRowIcon(symbol: "calendar.badge.clock")
                                    Text("Date stamp format")
                                        .pocketFont(14.5, weight: .medium)
                                        .foregroundStyle(CameraTheme.ink)
                                }
                                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                                    ForEach(DateStampFormat.allCases) { format in
                                        let isSelected = dateStampFormatRaw == format.rawValue
                                        Button {
                                            withAnimation(.easeOut(duration: 0.16)) { dateStampFormatRaw = format.rawValue }
                                        } label: {
                                            Text(format.title)
                                                .pocketHUDFont(11, weight: .semibold, design: .monospaced)
                                                .tracking(0.4)
                                                .frame(maxWidth: .infinity, minHeight: 34)
                                                .foregroundStyle(isSelected ? CameraTheme.selectedPillText : CameraTheme.ink.opacity(0.78))
                                                .background(
                                                    isSelected ? CameraTheme.selectedPillFill : Color.white.opacity(0.045),
                                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                )
                                                .overlay {
                                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                        .stroke(
                                                            isSelected ? CameraTheme.selectedPillBorder : Color.white.opacity(0.07),
                                                            lineWidth: isSelected ? 0.9 : 0.6
                                                        )
                                                }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(14)
                            .transition(.opacity)
                        }
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 11) {
                                SettingsRowIcon(symbol: "aspectratio")
                                Text("Photo shape")
                                    .pocketFont(14.5, weight: .medium)
                                    .foregroundStyle(CameraTheme.ink)
                            }
                            HStack(spacing: 4) {
                                ForEach(CaptureAspectRatio.allCases) { ratio in
                                    let isSelected = aspectRatio == ratio
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { aspectRatio = ratio }
                                    } label: {
                                        Text(ratio.rawValue)
                                            .pocketHUDFont(11, weight: .semibold, design: .monospaced)
                                            .tracking(0.4)
                                            .frame(maxWidth: .infinity, minHeight: 34)
                                            .foregroundStyle(isSelected ? CameraTheme.selectedPillText : CameraTheme.ink.opacity(0.78))
                                            .background(
                                                isSelected ? CameraTheme.selectedPillFill : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            )
                                            .overlay {
                                                if isSelected {
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .stroke(CameraTheme.selectedPillBorder, lineWidth: 0.9)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.07), lineWidth: 0.6)
                            }
                        }
                        .padding(14)
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 11) {
                                SettingsRowIcon(symbol: "camera.aperture")
                                Text("Focal length")
                                    .pocketFont(14.5, weight: .medium)
                                    .foregroundStyle(CameraTheme.ink)
                            }
                            HStack(spacing: 4) {
                                ForEach([35, 50], id: \.self) { mm in
                                    let isSelected = focalLengthRaw == mm
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { focalLengthRaw = mm }
                                    } label: {
                                        Text(verbatim: "\(mm) mm")
                                            .pocketHUDFont(11, weight: .semibold, design: .monospaced)
                                            .tracking(0.4)
                                            .frame(maxWidth: .infinity, minHeight: 34)
                                            .foregroundStyle(isSelected ? CameraTheme.selectedPillText : CameraTheme.ink.opacity(0.78))
                                            .background(
                                                isSelected ? CameraTheme.selectedPillFill : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            )
                                            .overlay {
                                                if isSelected {
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .stroke(CameraTheme.selectedPillBorder, lineWidth: 0.9)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.07), lineWidth: 0.6)
                            }
                        }
                        .padding(14)
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 11) {
                                SettingsRowIcon(symbol: "sun.max")
                                Text("Glow")
                                    .pocketFont(14.5, weight: .medium)
                                    .foregroundStyle(CameraTheme.ink)
                            }
                            HStack(spacing: 4) {
                                ForEach(HalationLevel.allCases) { level in
                                    let isSelected = halationLevel == level.rawValue
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { halationLevel = level.rawValue }
                                    } label: {
                                        Text(level.title)
                                            .pocketHUDFont(11, weight: .semibold)
                                            .frame(maxWidth: .infinity, minHeight: 34)
                                            .foregroundStyle(isSelected ? CameraTheme.selectedPillText : CameraTheme.ink.opacity(0.78))
                                            .background(
                                                isSelected ? CameraTheme.selectedPillFill : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            )
                                            .overlay {
                                                if isSelected {
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .stroke(CameraTheme.selectedPillBorder, lineWidth: 0.9)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(3)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.white.opacity(0.07), lineWidth: 0.6)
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
                        HStack(spacing: 11) {
                            SettingsRowIcon(symbol: "film.stack")
                            Text("Roll size")
                                .pocketFont(14.5, weight: .medium)
                                .foregroundStyle(CameraTheme.ink)
                            Spacer(minLength: 8)
                            HStack(spacing: 4) {
                                ForEach([12, 24], id: \.self) { size in
                                    let isSelected = rollCapacity == size
                                    Button {
                                        withAnimation(.easeOut(duration: 0.16)) { rollCapacity = size }
                                    } label: {
                                        Text(verbatim: "\(size)")
                                            .pocketFont(11.5, weight: .semibold, design: .monospaced)
                                            .foregroundStyle(isSelected ? CameraTheme.accent : CameraTheme.ink.opacity(0.78))
                                            .frame(width: 44, height: 30)
                                            .background(
                                                isSelected ? CameraTheme.accent.opacity(0.18) : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            )
                                            .overlay {
                                                if isSelected {
                                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                        .stroke(CameraTheme.accent.opacity(0.55), lineWidth: 0.9)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(size < rollStore.entries.count)
                                }
                            }
                            .padding(3)
                            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(Color.white.opacity(0.07), lineWidth: 0.6)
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
                                    Text("Bind Aurel to Action Button, Control Center, or Siri via Shortcuts.")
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
                    SettingsGroup("AUREL", symbol: "camera.aperture") {
                        if purchaseStore.isFullUnlocked {
                            PocketLabeledRow(
                                title: "Aurel Full",
                                detail: "Every camera body is unlocked on this Apple Account.",
                                value: String(localized: "Unlocked"),
                                symbol: "checkmark.seal.fill"
                            )
                        } else {
                            NavigationLink {
                                UpgradeView(store: purchaseStore, source: .settings)
                            } label: {
                                SettingsLinkRow("Aurel Full", symbol: "sparkles", value: String(localized: "One-time purchase"))
                            }
                            SettingsDivider()
                            Button {
                                Task { await purchaseStore.restorePurchases(source: .settings) }
                            } label: {
                                SettingsLinkRow("Restore Purchases", symbol: "arrow.clockwise", showsChevron: false)
                            }
                            .buttonStyle(.plain)
                            SettingsDivider()
                            Button {
                                showOfferCodeSheet = true
                            } label: {
                                SettingsLinkRow("Redeem Code", symbol: "ticket", showsChevron: false)
                            }
                            .buttonStyle(.plain)
                        }
                        SettingsDivider()
                        NavigationLink { StorageSettingsView() } label: { SettingsLinkRow("Storage", symbol: "internaldrive") }
                        SettingsDivider()
                        NavigationLink { PocketCameraGuideView() } label: { SettingsLinkRow("Camera Guide", symbol: "book.closed") }
                        SettingsDivider()
                        NavigationLink { PocketPrivacyView() } label: { SettingsLinkRow("Privacy", symbol: "hand.raised") }
                        SettingsDivider()
                        NavigationLink { PocketAboutView() } label: { SettingsLinkRow("About Aurel", symbol: "info.circle") }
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
        .background { AurelAmbientBackground(intensity: 0.72) }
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
        .offerCodeRedemption(isPresented: $showOfferCodeSheet) { result in
            Task { await purchaseStore.handleOfferCodeRedemption(result, source: .settings) }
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
                title: "AUREL",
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

private struct SettingsRowIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(CameraTheme.ink.opacity(0.84))
            .frame(width: 28, height: 28)
            .background(Color.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 0.5)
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
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(CameraTheme.accent.opacity(0.85))
                Text(LocalizedStringKey(title))
                    .pocketFont(10.5, weight: .bold, design: .monospaced)
                    .tracking(1.6)
                    .foregroundStyle(CameraTheme.muted)
            }
            .padding(.leading, 4)
            VStack(spacing: 0) { content }
                .background(
                    CameraTheme.cameraWell.opacity(0.78),
                    in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                )
                .clipShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.09), lineWidth: 0.75)
                }
        }
    }
}

private struct SettingsToggleRow: View {
    let title: String; let symbol: String; @Binding var isOn: Bool
    init(_ title: String, symbol: String, isOn: Binding<Bool>) { self.title = title; self.symbol = symbol; _isOn = isOn }
    var body: some View {
        HStack(spacing: 11) {
            SettingsRowIcon(symbol: symbol)
            Text(LocalizedStringKey(title))
                .pocketFont(14.5, weight: .medium)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 8)
            PocketToggle(isOn: $isOn)
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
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
        HStack(spacing: 11) {
            SettingsRowIcon(symbol: symbol)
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
                    .foregroundStyle(CameraTheme.muted.opacity(0.75))
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(CameraTheme.line.opacity(0.65))
            .frame(height: 0.75)
            .padding(.leading, 53)
    }
}

struct StorageSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rollStore = RollStore.shared
    @State private var totalBytes: Int64 = 0
    @State private var photoCount = 0
    @State private var tempVideoCount = 0
    @State private var rawCount = 0
    @State private var rawBytes: Int64 = 0
    @State private var confirmDeleteRAW = false
    @State private var confirmClearAlbum = false

    private var formattedTotal: String {
        guard totalBytes > 0 else { return "0 KB" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: totalBytes)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                storageSection(title: "Overview") {
                    storageMetricRow(
                        title: "Used space",
                        symbol: "internaldrive",
                        value: formattedTotal,
                        accentValue: true
                    )
                    SettingsDivider()
                    storageMetricRow(
                        title: "Photos",
                        symbol: "photo",
                        value: String(localized: "\(photoCount) photos")
                    )
                    SettingsDivider()
                    storageMetricRow(
                        title: "Videos & cache",
                        symbol: "video",
                        value: "\(tempVideoCount)"
                    )
                    SettingsDivider()
                    storageMetricRow(
                        title: "RAW files",
                        symbol: "camera.aperture",
                        value: String(localized: "\(rawCount) RAW files")
                    )
                }

                storageSection(title: "Cleanup") {
                    Button {
                        guard rawCount > 0 else { return }
                        confirmDeleteRAW = true
                    } label: {
                        storageActionRow(
                            title: "Delete all RAW files",
                            detail: "Only deletes RAW files. Exported photos are not affected.",
                            enabled: rawCount > 0
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(rawCount == 0)

                    SettingsDivider()

                    Button {
                        guard totalBytes > 0 || photoCount > 0 || rawCount > 0 || tempVideoCount > 0 else { return }
                        confirmClearAlbum = true
                    } label: {
                        storageActionRow(
                            title: "Clear Aurel album",
                            detail: "Deletes all photos and RAW files inside Aurel. Photos saved to the system Photos app will not be deleted.",
                            enabled: totalBytes > 0 || photoCount > 0 || rawCount > 0 || tempVideoCount > 0
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(totalBytes == 0 && photoCount == 0 && rawCount == 0 && tempVideoCount == 0)
                }
            }
            .padding(16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(CameraTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) {
            ZStack {
                Text("Storage")
                    .pocketFont(16, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(CameraTheme.ink)
                            .frame(width: 38, height: 38)
                            .background(Color.white.opacity(0.10), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                    Spacer()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(CameraTheme.background)
        }
        .pocketSwipeBack()
        .task { await refreshStats() }
        .confirmationDialog(
            "Delete all RAW files?",
            isPresented: $confirmDeleteRAW,
            titleVisibility: .visible
        ) {
            Button("Delete all RAW files", role: .destructive) {
                Task {
                    await OriginalFrameArchive.shared.removeAll()
                    await refreshStats()
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Only deletes RAW files. Exported photos are not affected.")
        }
        .confirmationDialog(
            "Clear Aurel album?",
            isPresented: $confirmClearAlbum,
            titleVisibility: .visible
        ) {
            Button("Clear Aurel album", role: .destructive) {
                Task {
                    rollStore.clearAllPhotos()
                    await OriginalFrameArchive.shared.removeAll()
                    Self.clearTemporaryMediaCache()
                    await refreshStats()
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Deletes all photos and RAW files inside Aurel. Photos saved to the system Photos app will not be deleted.")
        }
    }

    private func storageSection<Content: View>(
        title: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .pocketFont(12.5, weight: .medium)
                .foregroundStyle(CameraTheme.muted)
                .padding(.horizontal, 6)
            VStack(spacing: 0) {
                content()
            }
            .background(CameraTheme.cameraWell.opacity(0.78), in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.09), lineWidth: 0.75)
            }
        }
    }

    private func storageMetricRow(
        title: LocalizedStringKey,
        symbol: String,
        value: String,
        accentValue: Bool = false
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(CameraTheme.muted)
                .frame(width: 24, alignment: .center)
            Text(title)
                .pocketFont(15, weight: .medium)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 12)
            Text(value)
                .pocketHUDFont(15, weight: .semibold, design: .rounded)
                .foregroundStyle(accentValue ? CameraTheme.accent : CameraTheme.ink)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 54)
    }

    private func storageActionRow(
        title: LocalizedStringKey,
        detail: LocalizedStringKey,
        enabled: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .pocketFont(15, weight: .semibold)
                .foregroundStyle(enabled ? Color(red: 0.96, green: 0.34, blue: 0.28) : Color(red: 0.96, green: 0.34, blue: 0.28).opacity(0.42))
            Text(detail)
                .pocketFont(12.5)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }

    private func refreshStats() async {
        let rollUsage = rollStore.storageUsage()
        let rawStats = await OriginalFrameArchive.shared.stats()
        let tempStats = Self.temporaryMediaStats()
        photoCount = rollUsage.photoCount
        rawCount = rawStats.captures
        rawBytes = rawStats.bytes
        tempVideoCount = tempStats.count
        totalBytes = rollUsage.bytes + rawStats.bytes + tempStats.bytes
    }

    private static func temporaryMediaStats() -> (count: Int, bytes: Int64) {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        var count = 0
        var bytes: Int64 = 0

        if let items = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: [.fileSizeKey]) {
            for url in items where url.lastPathComponent.hasPrefix("Aurel-REC-") || url.pathExtension.lowercased() == "mov" || url.pathExtension.lowercased() == "mp4" {
                count += 1
                bytes += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        let shareDir = tmp.appendingPathComponent("AurelShare", isDirectory: true)
        if let shares = try? fm.contentsOfDirectory(at: shareDir, includingPropertiesForKeys: [.fileSizeKey]) {
            for url in shares {
                bytes += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        return (count, bytes)
    }

    private static func clearTemporaryMediaCache() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        if let items = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            for url in items where url.lastPathComponent.hasPrefix("Aurel-REC-") || url.pathExtension.lowercased() == "mov" || url.pathExtension.lowercased() == "mp4" {
                try? fm.removeItem(at: url)
            }
        }
        try? fm.removeItem(at: tmp.appendingPathComponent("AurelShare", isDirectory: true))
    }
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
        .background { AurelAmbientBackground(intensity: 0.72) }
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
        .background { AurelAmbientBackground(intensity: 0.72) }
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

