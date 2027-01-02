import AVFoundation
import AVKit
import PhotosUI
import StoreKit
import SwiftUI
import UIKit

struct PhotoResultView: View {
    let result: CaptureResult
    let initiallySaved: Bool
    let autoSaved: Bool
    let isAutoSaving: Bool
    let sensor: SensorIdentity
    @Bindable var pairedCapture: PairedCaptureService
    let onSave: (UIImage, CapturedFrame) async -> Bool
    let onSaveVideo: (URL) async -> Bool
    let onSaveLivePhoto: (UIImage, URL) async -> Bool
    let onUpdateNote: (String, CapturedFrame) async -> Bool
    /// Reads the note already saved for a frame so editing resumes from it
    /// instead of from an empty field.
    let existingNote: (UUID) async -> String?
    /// Whether this shot kept its untouched camera file. Shown as a small chip,
    /// because the strongest moment to explain negatives is right after shooting.
    let keepsNegative: Bool
    let isTrial: Bool
    let rollSaveFailed: Bool
    @AppStorage("shareBorderEnabled") private var shareBorderEnabled = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @State private var showUpgradeSheet = false
    @State private var isSaving = false
    @State private var savedFrameIDs: Set<UUID>
    @State private var savedRescueIDs: Set<UUID> = []
    @State private var saveFailed = false
    @State private var showRollWriteWarning = false
    @State private var selectedIndex: Int
    @State private var shareItems: [Any] = []
    @State private var showShareSheet = false
    @State private var shareDateStamp = false
    @State private var storyFailure: InstagramStoriesSharer.Failure?
    @State private var canShareToStory = false
    @State private var rescuedImage: UIImage?
    @State private var note = ""
    @State private var showVideoPreview = false
    @State private var isEditingNote = false
    @State private var isSavingNote = false
    @State private var noteSaveFailed = false
    @State private var showShareActions = false
    /// The 2-second clip lives in the temporary directory and is deleted when
    /// this screen goes away; closing without saving is the one way a Moment is
    /// lost for good, so it asks first.
    @State private var clipSaved = false
    @State private var confirmUnsavedClip = false
    @State private var printRevealed = false
    @State private var isComparingOriginal = false
    @State private var hasComparedOnce = false

    init(
        result: CaptureResult,
        initiallySaved: Bool,
        autoSaved: Bool,
        isAutoSaving: Bool,
        sensor: SensorIdentity,
        pairedCapture: PairedCaptureService,
        onSave: @escaping (UIImage, CapturedFrame) async -> Bool,
        onSaveVideo: @escaping (URL) async -> Bool,
        onSaveLivePhoto: @escaping (UIImage, URL) async -> Bool,
        onUpdateNote: @escaping (String, CapturedFrame) async -> Bool,
        existingNote: @escaping (UUID) async -> String?,
        keepsNegative: Bool,
        isTrial: Bool,
        rollSaveFailed: Bool = false
    ) {
        self.result = result
        self.initiallySaved = initiallySaved
        self.autoSaved = autoSaved
        self.isAutoSaving = isAutoSaving
        self.sensor = sensor
        self.pairedCapture = pairedCapture
        self.onSave = onSave
        self.onSaveVideo = onSaveVideo
        self.onSaveLivePhoto = onSaveLivePhoto
        self.onUpdateNote = onUpdateNote
        self.existingNote = existingNote
        self.keepsNegative = keepsNegative
        self.isTrial = isTrial
        self.rollSaveFailed = rollSaveFailed
        _showRollWriteWarning = State(initialValue: rollSaveFailed)
        _savedFrameIDs = State(initialValue: initiallySaved ? [result.suggestedFrame.id] : [])
        _selectedIndex = State(initialValue: result.suggestedIndex)
    }

    var body: some View {
        ZStack {
            AurelAmbientBackground(intensity: 0.92)
                .task {
                    canShareToStory = InstagramStoriesSharer.isAvailable
                }
            ZStack {
                ZStack {
                    if isTrial {
                        // A trial result is shown inside a secure host: the
                        // system screenshot of this area comes out black.
                        SecurePreview {
                            Image(uiImage: previewImage)
                                .resizable()
                                .scaledToFill()
                        }
                    } else {
                        ZoomableImage(
                            image: displayedCompareOrPreviewImage,
                            onSwipeDownDismiss: { dismiss() },
                            onComparePressChanged: selectedFrame.originalImage == nil ? nil : { pressing in
                                if pressing != isComparingOriginal {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
                                    isComparingOriginal = pressing
                                    if pressing && !hasComparedOnce {
                                        hasComparedOnce = true
                                        TelemetryService.send("longPressCompare", parameters: [
                                            "look": result.camera.badgeCode,
                                        ])
                                    }
                                }
                            }
                        )
                        .overlay(alignment: .bottomLeading) {
                            if selectedFrame.originalImage != nil {
                                HStack(spacing: 5) {
                                    Image(systemName: isComparingOriginal ? "eye.fill" : "hand.tap")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(LocalizedStringKey(isComparingOriginal ? "ORIGINAL" : "HOLD TO COMPARE"))
                                        .pocketFont(9.5, weight: .bold, design: .monospaced)
                                        .tracking(1.1)
                                }
                                .foregroundStyle(isComparingOriginal ? Color.black : Color.white.opacity(0.92))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(
                                    isComparingOriginal
                                        ? AnyShapeStyle(CameraTheme.accent)
                                        : AnyShapeStyle(.ultraThinMaterial),
                                    in: Capsule()
                                )
                                .overlay {
                                    Capsule().stroke(
                                        isComparingOriginal ? Color.clear : Color.white.opacity(0.18),
                                        lineWidth: 0.75
                                    )
                                }
                                .opacity(isComparingOriginal ? 1 : (hasComparedOnce ? 0.52 : 0.92))
                                .padding(14)
                                .allowsHitTesting(false)
                                .animation(.easeOut(duration: 0.16), value: isComparingOriginal)
                            }
                        }
                    }
                }
                .aspectRatio(previewAspect, contentMode: .fit)
                .background(CameraTheme.cameraWell)
                .clipShape(RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.32), radius: 18, y: 8)
                .opacity(printRevealed ? 1 : 0.12)
                .scaleEffect(printRevealed ? 1.0 : 0.985)
                .onAppear {
                    withAnimation(.easeOut(duration: 0.42)) {
                        printRevealed = true
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            resultHeader
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if result.frames.count > 1 {
                    ResultFilmstrip(
                        frames: result.frames,
                        selectedIndex: $selectedIndex,
                        suggestedIndex: result.suggestedIndex,
                        isTrial: isTrial
                    )
                    .frame(height: 74)
                    .background(CameraTheme.background)
                }

                resultDock
            }
        }
        .fullScreenCover(isPresented: $showUpgradeSheet) {
            UpgradeView(store: PurchaseStore.shared, source: .trialResult, initialLook: result.camera)
        }
        .pocketEdgeSwipeDismiss {
            if !isSavingNote { dismiss() }
        }
        .sheet(isPresented: $showShareSheet) {
            if !shareItems.isEmpty {
                ActivityShareSheet(items: shareItems) { completed in
                    if completed {
                        ProductMetrics.record(.resultShared)
                        ReviewPromptCoordinator.requestIfEligible(delay: .milliseconds(900)) {
                            requestReview()
                        }
                    }
                    showShareSheet = false
                }
                .presentationDetents([.medium, .large])
            }
        }
        .fullScreenCover(isPresented: $showVideoPreview) {
            if let videoURL = result.momentVideoURL {
                MomentVideoPreview(
                    url: videoURL,
                    stillImage: previewImage,
                    onSaveVideo: saveMomentVideo,
                    onSaveLivePhoto: saveMomentLivePhoto
                )
            }
        }
        .overlay {
            PocketAlert(
                title: "ROLL SAVE INCOMPLETE",
                message: String(localized: "Not all photos were safely saved to the roll. Save the photos you want to keep to Photos before closing."),
                isPresented: $showRollWriteWarning
            )
        }
        .overlay {
            PocketAlert(
                title: "COULDN’T SAVE",
                message: String(localized: "Check Photos access in Settings and try again."),
                isPresented: $saveFailed
            )
        }
        .overlay {
            PocketSheet("UNSAVED CLIP", isPresented: $confirmUnsavedClip) {
                PocketActionRow(title: "Save clip to Photos", symbol: "square.and.arrow.down") {
                    confirmUnsavedClip = false
                    guard let url = result.momentVideoURL else {
                        dismiss()
                        return
                    }
                    Task {
                        if await saveMomentVideo(url) {
                            dismiss()
                        } else {
                            saveFailed = true
                        }
                    }
                }
                PocketSheetDivider()
                PocketActionRow(title: "Close without saving", symbol: "trash", destructive: true) {
                    confirmUnsavedClip = false
                    dismiss()
                }
            }
        }
        .overlay {
            PocketAlert(
                title: storyFailure?.title ?? "INSTAGRAM UNAVAILABLE",
                message: storyFailure?.message ?? "",
                isPresented: Binding(
                    get: { storyFailure != nil },
                    set: { presented in
                        if !presented { storyFailure = nil }
                    }
                )
            )
        }
        .overlay {
            if isEditingNote {
                ZStack {
                    Color.black.opacity(0.6)
                        .ignoresSafeArea()
                        .onTapGesture {
                            if !isSavingNote { isEditingNote = false }
                        }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("NOTE")
                            .pocketFont(8.5, weight: .bold, design: .monospaced)
                            .tracking(2)
                            .foregroundStyle(CameraTheme.muted)
                        TextField(
                            "",
                            text: $note,
                            prompt: Text("Add one line about this moment")
                                .foregroundColor(CameraTheme.muted)
                        )
                        .textFieldStyle(.plain)
                        .pocketFont(13)
                        .foregroundStyle(CameraTheme.ink)
                        .tint(CameraTheme.accent)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(CameraTheme.cameraWell, in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                                .stroke(CameraTheme.line, lineWidth: 0.75)
                        }
                        HStack(spacing: 8) {
                            PocketButton(title: "CANCEL", filled: false) {
                                isEditingNote = false
                            }
                            .disabled(isSavingNote)
                            PocketButton(title: "SAVE NOTE", filled: true) {
                                let frame = selectedFrame
                                let draft = note
                                isSavingNote = true
                                Task {
                                    let saved = await onUpdateNote(draft, frame)
                                    isSavingNote = false
                                    if saved { isEditingNote = false }
                                    noteSaveFailed = !saved
                                }
                            }
                            .disabled(isSavingNote)
                        }
                    }
                    .padding(18)
                    .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(CameraTheme.line, lineWidth: 0.75)
                    }
                    .padding(.horizontal, 28)
                }
            }
        }
        .overlay {
            PocketSheet("SHARE", isPresented: $showShareActions) {
                HStack {
                    Text("Date stamp on share")
                        .pocketFont(12)
                        .foregroundStyle(CameraTheme.ink)
                    Spacer(minLength: 8)
                    Toggle("", isOn: $shareDateStamp)
                        .labelsHidden()
                        .tint(CameraTheme.accent)
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                PocketSheetDivider()
                PocketActionRow(title: "Share recipe card (QR)", symbol: "qrcode.viewfinder") {
                    showShareActions = false
                    presentRecipeCardShare()
                }
                PocketSheetDivider()
                PocketActionRow(title: "Share 4:5 crop", symbol: "rectangle.portrait") {
                    showShareActions = false
                    presentShare(croppedFourByFive(previewImage))
                }
                PocketSheetDivider()
                PocketActionRow(title: "Share photo", symbol: "square.and.arrow.up") {
                    showShareActions = false
                    presentShare(previewImage)
                }
                PocketSheetDivider()
                PocketActionRow(title: "Share camera receipt", symbol: "doc.text.image") {
                    showShareActions = false
                    presentShare(CameraReceiptRenderer.render(
                        image: selectedFrame.image,
                        camera: result.camera,
                        mode: result.mode,
                        identity: sensor,
                        date: result.createdAt
                    ))
                }
                if result.frames.count > 1 {
                    PocketSheetDivider()
                    PocketActionRow(title: "Share sequence sheet", symbol: "rectangle.grid.3x2") {
                        showShareActions = false
                        if let sheet = ContactSheetRenderer.render(
                            images: result.frames.map(\.image),
                            entries: [],
                            format: .story
                        ) {
                            presentShare(sheet)
                        }
                    }
                }
                if let remote = pairedCapture.receivedImage {
                    PocketSheetDivider()
                    PocketActionRow(title: "Share paired diptych", symbol: "rectangle.split.2x1") {
                        showShareActions = false
                        presentShare(PairedMemoryRenderer.render(
                            local: selectedFrame.image,
                            remote: remote,
                            date: result.createdAt
                        ))
                    }
                }
                if let videoURL = result.momentVideoURL {
                    PocketSheetDivider()
                    PocketActionRow(title: "Preview 2-second video", symbol: "play.rectangle") {
                        showShareActions = false
                        showVideoPreview = true
                    }
                    PocketSheetDivider()
                    PocketActionRow(title: "Share 2-second video", symbol: "video") {
                        showShareActions = false
                        presentShare(videoURL)
                    }
                }
            }
        }
        .onChange(of: selectedIndex) { _, _ in rescuedImage = nil }
        .onChange(of: rollSaveFailed) { _, failed in
            if failed { showRollWriteWarning = true }
        }
        .onChange(of: autoSaved) { _, saved in
            if saved { savedFrameIDs.insert(result.suggestedFrame.id) }
        }
        .overlay {
            PocketAlert(
                title: "ROLL SAVE INCOMPLETE",
                message: String(localized: "Couldn’t save to the roll. Save this photo to Photos."),
                isPresented: $noteSaveFailed
            )
        }
        .preferredColorScheme(.dark)
    }

    private var resultHeader: some View {
        HStack(spacing: 10) {
            Text("PREVIEW · \(result.createdAt.formatted(.dateTime.hour().minute()))")
                .pocketFont(8.5, weight: .bold, design: .monospaced)
                .tracking(1.2)
                .foregroundStyle(CameraTheme.ink.opacity(0.82))
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay { Capsule().stroke(CameraTheme.glassBorder, lineWidth: 0.75) }

            Spacer(minLength: 0)

            Button {
                attemptClose()
            } label: {
                Image(systemName: "xmark")
                    .pocketFont(15, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay { Circle().stroke(CameraTheme.glassBorder, lineWidth: 0.8) }
                    .frame(width: CameraTheme.hit, height: CameraTheme.hit)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close preview")
        }
        .foregroundStyle(CameraTheme.ink)
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(minHeight: 54)
    }

    private var resultDock: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Circle()
                    .fill(CameraTheme.color(for: result.camera.accent))
                    .frame(width: 5, height: 5)
                Text(verbatim: "\(result.camera.badgeCode) · \(result.mode.shortTitle)")
                    .pocketFont(8, weight: .bold, design: .monospaced)
                    .tracking(1)
                if keepsNegative {
                    Text("NEGATIVE")
                        .pocketFont(7.5, weight: .bold, design: .monospaced)
                        .tracking(0.8)
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(Color.white.opacity(0.07), in: Capsule())
                        .accessibilityLabel("Negative kept on this iPhone")
                }
                Spacer(minLength: 8)

                if selectedFrame.rescue.needsRescue {
                    Button {
                        rescuedImage = rescuedImage == nil
                            ? CCDRescueRenderer.render(selectedFrame.image, diagnosis: selectedFrame.rescue)
                            : nil
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "wand.and.stars")
                                .pocketFont(10, weight: .semibold)
                            Text(LocalizedStringKey(rescuedImage == nil ? "SOFTER" : "ORIGINAL"))
                                .pocketFont(8.5, weight: .semibold)
                        }
                        .foregroundStyle(CameraTheme.accent)
                        .frame(height: 26)
                        .padding(.horizontal, 9)
                        .background(CameraTheme.accent.opacity(0.14), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Text(result.createdAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute()))
                    .pocketFont(8, weight: .bold, design: .monospaced)
                    .tracking(1)
                    .foregroundStyle(CameraTheme.muted)
            }
            .foregroundStyle(CameraTheme.muted)
            .padding(.horizontal, 16)
            .frame(height: 42)

            Rectangle().fill(CameraTheme.line.opacity(0.6)).frame(height: 0.5)

            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    Text("RETRY")
                        .pocketFont(14, weight: .semibold)
                        .foregroundStyle(CameraTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            CameraTheme.cameraWell,
                            in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                .stroke(CameraTheme.line, lineWidth: 0.75)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    if isTrial {
                        showUpgradeSheet = true
                    } else {
                        save()
                    }
                } label: {
                    Group {
                        if isSaving || isAutoSaving {
                            ProgressView().tint(Color.black)
                        } else if isTrial {
                            HStack(spacing: 6) {
                                Image(systemName: "lock.open.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("UNLOCK & SAVE")
                                    .pocketFont(14, weight: .semibold)
                            }
                        } else if isSaved {
                            Text("SAVED TO PHOTOS")
                                .pocketFont(14, weight: .semibold)
                        } else {
                            Text("SAVE TO PHOTOS")
                                .pocketFont(14, weight: .semibold)
                        }
                    }
                    .foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        CameraTheme.accent,
                        in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
                .disabled(!isTrial && (isSaving || isAutoSaving || isSaved))
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            HStack(spacing: 0) {
                resultFooterAction("square.and.arrow.up", "SHARE") {
                    if isTrial {
                        showUpgradeSheet = true
                    } else {
                        showShareActions = true
                    }
                }
                Rectangle().fill(CameraTheme.line.opacity(0.55)).frame(width: 1, height: 34)
                resultFooterAction("text.bubble", "ADD NOTE") {
                    if isTrial {
                        showUpgradeSheet = true
                    } else {
                        let frameID = selectedFrame.id
                        Task {
                            let existing = await existingNote(frameID)
                            guard selectedFrame.id == frameID, !isEditingNote else { return }
                            guard let existing else {
                                noteSaveFailed = true
                                return
                            }
                            note = existing
                            withAnimation(.easeInOut(duration: 0.16)) { isEditingNote = true }
                        }
                    }
                }
                // Instagram's handoff needs its URL scheme installed; hiding the
                // action otherwise avoids offering a button that can only fail.
                if canShareToStory {
                    Rectangle().fill(CameraTheme.line.opacity(0.55)).frame(width: 1, height: 34)
                    resultFooterAction("camera.on.rectangle", "IG STORY") {
                        if isTrial {
                            showUpgradeSheet = true
                        } else {
                            shareToStory()
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 14)
        }
        .background(CameraTheme.panel.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 0.5) }
    }

    /// Three text links with no icon read as one sentence; a symbol above each
    /// label makes them look like the separate actions they are.
    private func resultFooterAction(
        _ symbol: String,
        _ title: LocalizedStringResource,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .pocketFont(8, weight: .bold, design: .monospaced)
                    .tracking(1.3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(CameraTheme.muted)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var selectedFrame: CapturedFrame {
        let frames = result.frames
        // `CaptureResult` guarantees at least one frame; make that explicit so
        // a future empty result fails here instead of indexing -1.
        guard !frames.isEmpty else {
            preconditionFailure("CaptureResult must contain at least one frame")
        }
        return frames[min(max(selectedIndex, 0), frames.count - 1)]
    }

    private var isSaved: Bool {
        rescuedImage != nil
            ? savedRescueIDs.contains(selectedFrame.id)
            : savedFrameIDs.contains(selectedFrame.id)
    }

    private func presentRecipeCardShare() {
        guard !isTrial else { return }
        let recipe = CustomRecipe(
            name: result.recipeName ?? "\(result.camera.badgeCode) · \(String(localized: result.camera.personality))",
            baseLook: result.camera,
            halation: 0.25,
            grain: 0.18,
            vignette: 0.12
        )
        let card = RecipeCardRenderer.render(
            recipe: recipe,
            sample: previewImage,
            opticalReadout: selectedFrame.metadata?.opticalReadout,
            date: result.createdAt
        )
        let exported = ImagingColorPipeline.exportImage(card) ?? card
        let shareAsset: Any = ShareFileExporter.writeJPEG(exported, camera: result.camera, date: result.createdAt, suffix: "Recipe") ?? exported
        if let url = CustomRecipeStore.shareURL(for: recipe) {
            shareItems = [shareAsset, url]
        } else {
            shareItems = [shareAsset]
        }
        TelemetryService.send("recipeCardSharedFromResult", parameters: ["camera": result.camera.shortName])
        showShareSheet = true
    }

    private func presentShare(_ item: Any) {
        // A trial frame has no shareable copy: sharing would hand over exactly
        // what the trial is not meant to give.
        guard !isTrial else { return }
        var item = item
        if var image = item as? UIImage {
            if shareDateStamp {
                image = stampedForSharing(image, camera: result.camera, date: result.createdAt)
            }
            if shareBorderEnabled && !result.hasBakedFrame {
                let rawStyle = UserDefaults.standard.string(forKey: "shareFrameStyle") ?? ShareFrameStyle.none.rawValue
                let preferred = ShareFrameStyle(rawValue: rawStyle) ?? .none
                let style: ShareFrameStyle = result.camera == .instant ? .polaroid : preferred
                image = StylizedFrameRenderer.render(
                    image,
                    style: style,
                    camera: result.camera,
                    date: result.createdAt,
                    recipeName: result.recipeName,
                    opticalReadout: selectedFrame.metadata?.opticalReadout
                )
            }
            let exported = ImagingColorPipeline.exportImage(image) ?? image
            item = ShareFileExporter.writeJPEG(exported, camera: result.camera, date: result.createdAt) ?? exported
        }
        shareItems = [item]
        showShareSheet = true
    }

    /// 4:5 is what a feed actually shows; the saved frame keeps its 4:3.
    private func croppedFourByFive(_ image: UIImage) -> UIImage {
        let target: CGFloat = 4.0 / 5.0
        var crop = CGRect(origin: .zero, size: image.size)
        if image.size.width / max(image.size.height, 1) > target {
            let width = image.size.height * target
            crop.origin.x = (image.size.width - width) / 2
            crop.size.width = width
        } else {
            let height = image.size.width / target
            crop.origin.y = (image.size.height - height) / 2
            crop.size.height = height
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(image.scale, 1)
        format.opaque = false
        return UIGraphicsImageRenderer(size: crop.size, format: format).image { _ in
            image.draw(at: CGPoint(x: -crop.minX, y: -crop.minY))
        }
    }

    /// Closing is the only irreversible exit for a Moment: the clip is a
    /// temporary file that the camera screen deletes on dismiss.
    private func attemptClose() {
        if result.momentVideoURL != nil, !clipSaved {
            confirmUnsavedClip = true
        } else {
            dismiss()
        }
    }

    private func saveMomentVideo(_ url: URL) async -> Bool {
        guard !isTrial else { return false }
        let saved = await onSaveVideo(url)
        if saved { clipSaved = true }
        return saved
    }

    private func saveMomentLivePhoto(_ image: UIImage, _ url: URL) async -> Bool {
        guard !isTrial else { return false }
        let saved = await onSaveLivePhoto(image, url)
        if saved { clipSaved = true }
        return saved
    }

    /// Ships in 1.0.1: the Meta app id is configured, so the action appears
    /// whenever Instagram itself is installed (see `canShareToStory`).
    private func shareToStory() {
        guard !isTrial else { return }
        Task {
            storyFailure = await InstagramStoriesSharer.share(previewImage)
        }
    }

    private func save() {
        // A trial frame is for looking, never for keeping.
        guard !isTrial else { return }
        let frame = selectedFrame
        let image = previewImage
        let isRescue = rescuedImage != nil
        isSaving = true
        Task {
            let success = await onSave(image, frame)
            isSaving = false
            guard success else {
                saveFailed = true
                return
            }
            if isRescue {
                savedRescueIDs.insert(frame.id)
            } else {
                savedFrameIDs.insert(frame.id)
            }
            saveFailed = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            // Saved is done: close the preview the same way RETRY does.
            dismiss()
        }
    }

    private var previewAspect: CGFloat {
        let size = previewImage.size
        guard size.width > 0, size.height > 0 else { return 3.0 / 4.0 }
        return size.width / size.height
    }

    private var previewImage: UIImage { rescuedImage ?? selectedFrame.image }

    private var displayedCompareOrPreviewImage: UIImage {
        let preview = previewImage
        guard isComparingOriginal, let orig = selectedFrame.originalImage else { return preview }
        guard !result.hasBakedFrame else { return orig }
        return Self.aspectAlignedOriginal(orig, matching: preview.size)
    }

    /// Center-crops the ungraded full-sensor original strictly for hold-to-compare
    /// when an optical lens (e.g. XPan 65:24, Anamorphic 2.39:1, Fisheye 1:1)
    /// changed the output aspect ratio, preventing jarring aspect jumps while
    /// keeping the stored roll negative full-frame.
    private static func aspectAlignedOriginal(_ original: UIImage, matching targetSize: CGSize) -> UIImage {
        guard targetSize.width > 8, targetSize.height > 8,
              original.size.width > 8, original.size.height > 8 else { return original }
        let targetAspect = targetSize.width / targetSize.height
        let origAspect = original.size.width / original.size.height
        guard abs(targetAspect - origAspect) > 0.08 else { return original }

        let cropW: CGFloat
        let cropH: CGFloat
        if origAspect < targetAspect {
            cropW = original.size.width
            cropH = original.size.width / targetAspect
        } else {
            cropH = original.size.height
            cropW = original.size.height * targetAspect
        }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        fmt.preferredRange = .extended
        return UIGraphicsImageRenderer(size: CGSize(width: round(cropW), height: round(cropH)), format: fmt).image { _ in
            let dx = (cropW - original.size.width) * 0.5
            let dy = (cropH - original.size.height) * 0.5
            original.draw(in: CGRect(x: dx, y: dy, width: original.size.width, height: original.size.height))
        }
    }

}

enum MomentVideoRenderer {
    /// AVFoundation internally synchronizes export sessions but does not yet
    /// expose Sendable conformance. The completion callback is the sole owner.
    private final class ExportBridge: @unchecked Sendable {
        let exporter: AVAssetExportSession
        init(_ exporter: AVAssetExportSession) { self.exporter = exporter }
    }

    static func processedFrame(_ source: CIImage, look: CCDLook, sensor: SensorIdentity,
                               balanceGain: Double? = nil,
                               conditions: CaptureImagingConditions, isFront: Bool) -> CIImage {
        // Keep a finite canvas for size-dependent glow/grain. Individual blur
        // stages clamp their own edges; clamping the whole source here would
        // give the look an infinite extent and invalid effect radii.
        let image = isFront ? mirrored(source) : source
        return look.videoFrame(image, sensor: sensor, balanceGain: balanceGain,
                               conditions: conditions).cropped(to: image.extent)
    }

    /// The still path mirrors front-camera frames; the movie used to skip it,
    /// so a selfie Moment played back unmirrored next to a mirrored still.
    private static func mirrored(_ source: CIImage) -> CIImage {
        let extent = source.extent
        let translation = 2 * extent.minX + extent.width
        return source
            .transformed(by: CGAffineTransform(scaleX: -1, y: 1))
            .transformed(by: CGAffineTransform(translationX: translation, y: 0))
    }

    static func render(sourceURL: URL, look: CCDLook, sensor: SensorIdentity,
                       balanceGain: Double? = nil,
                       aspectRatio: CaptureAspectRatio = .fourThree,
                       focalCrop: CGFloat = 1,
                       conditions: CaptureImagingConditions = .init(),
                       isFront: Bool = false) async throws -> URL {
        defer { try? FileManager.default.removeItem(at: sourceURL) }
        // Crop first, then grade: the look's pixel-scale bloom/grain should be
        // computed against the final frame, and the 16:9 / 1:1 / 50 mm framing
        // must match the stills from the same Moment.
        let workingURL = try await croppedVideoIfNeeded(
            sourceURL: sourceURL,
            aspectRatio: aspectRatio,
            focalCrop: focalCrop
        ) ?? sourceURL
        defer {
            if workingURL != sourceURL {
                try? FileManager.default.removeItem(at: workingURL)
            }
        }
        let asset = AVURLAsset(url: workingURL)
        let composition = AVVideoComposition(asset: asset) { request in
            request.finish(with: processedFrame(request.sourceImage, look: look, sensor: sensor,
                                                balanceGain: balanceGain,
                                                conditions: conditions, isFront: isFront), context: nil)
        }
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PocketMoment-CCD-\(UUID().uuidString)")
            .appendingPathExtension("mov")
        var completed = false
        defer {
            if !completed { try? FileManager.default.removeItem(at: outputURL) }
        }
        try await export(asset: asset, composition: composition, to: outputURL)
        completed = true
        return outputURL
    }

    /// Crops the recording to the selected aspect / focal length. Returns nil
    /// when the source is already the target framing, so the common 4:3 path
    /// still pays for a single export.
    static func croppedVideoIfNeeded(
        sourceURL: URL,
        aspectRatio: CaptureAspectRatio,
        focalCrop: CGFloat
    ) async throws -> URL? {
        let asset = AVURLAsset(url: sourceURL)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return nil }
        let natural = try await track.load(.naturalSize)
        let preferred = try await track.load(.preferredTransform)
        let transformed = CGRect(origin: .zero, size: natural).applying(preferred).standardized
        let displaySize = CGSize(width: abs(transformed.width), height: abs(transformed.height))
        guard displaySize.width > 1, displaySize.height > 1 else { return nil }
        let displayRect = CGRect(origin: .zero, size: displaySize)
        let crop = aspectRatio.cropRect(in: displayRect, focalCrop: focalCrop)
        guard crop.width < displaySize.width - 1 || crop.height < displaySize.height - 1 else { return nil }

        // H.264 wants even dimensions.
        let renderSize = CGSize(
            width: max(2, (crop.width / 2).rounded(.down) * 2),
            height: max(2, (crop.height / 2).rounded(.down) * 2)
        )
        let composition = AVMutableVideoComposition()
        composition.renderSize = renderSize
        let nominalRate = try await track.load(.nominalFrameRate)
        let fps = nominalRate > 0 ? Int(nominalRate.rounded()) : 30
        composition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(max(1, fps)))
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: try await asset.load(.duration))
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        // Normalize the preferred transform so the displayed frame starts at
        // (0, 0), then move the crop rectangle to the composition origin.
        var transform = preferred
        if transformed.minX != 0 || transformed.minY != 0 {
            transform = transform.concatenating(
                CGAffineTransform(translationX: -transformed.minX, y: -transformed.minY)
            )
        }
        transform = transform.concatenating(
            CGAffineTransform(translationX: -crop.minX, y: -crop.minY)
        )
        layer.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layer]
        composition.instructions = [instruction]

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PocketMoment-Crop-\(UUID().uuidString)")
            .appendingPathExtension("mov")
        do {
            try await export(asset: asset, composition: composition, to: outputURL)
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
        return outputURL
    }

    private static func export(asset: AVAsset, composition: AVVideoComposition, to outputURL: URL) async throws {
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw CameraIssue.captureFailed
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mov
        exporter.shouldOptimizeForNetworkUse = true
        exporter.videoComposition = composition
        let bridge = ExportBridge(exporter)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            exporter.exportAsynchronously {
                switch bridge.exporter.status {
                case .completed: continuation.resume()
                case .failed, .cancelled:
                    continuation.resume(throwing: bridge.exporter.error ?? CameraIssue.captureFailed)
                default:
                    continuation.resume(throwing: CameraIssue.captureFailed)
                }
            }
        }
    }
}

private struct MomentVideoPreview: View {
    let url: URL
    let stillImage: UIImage
    let onSaveVideo: (URL) async -> Bool
    let onSaveLivePhoto: (UIImage, URL) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer
    @State private var isSaving = false
    @State private var saveMessage: String?

    init(
        url: URL,
        stillImage: UIImage,
        onSaveVideo: @escaping (URL) async -> Bool,
        onSaveLivePhoto: @escaping (UIImage, URL) async -> Bool
    ) {
        self.url = url
        self.stillImage = stillImage
        self.onSaveVideo = onSaveVideo
        self.onSaveLivePhoto = onSaveLivePhoto
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .safeAreaInset(edge: .top, spacing: 0) {
                PocketDismissBar(label: "CLOSE")
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    PocketButton(title: "SAVE VIDEO", filled: true) {
                        save(asLivePhoto: false)
                    }
                    PocketButton(title: "SAVE AS LIVE PHOTO", filled: false) {
                        save(asLivePhoto: true)
                    }
                    .disabled(isSaving)
                }
                .padding(12)
                .background(CameraTheme.background.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
            }
            .overlay {
                if isSaving {
                    ProgressView().tint(CameraTheme.accent)
                }
            }
            .onAppear { player.play() }
            .onDisappear { player.pause() }
            .background(Color.black.ignoresSafeArea())
        .overlay {
            PocketAlert(
                title: "POCKET MOMENT",
                message: saveMessage ?? "",
                isPresented: Binding(
                    get: { saveMessage != nil },
                    set: { if !$0 { saveMessage = nil } }
                )
            )
        }
    }

    private func save(asLivePhoto: Bool) {
        isSaving = true
        Task {
            let success = asLivePhoto
                ? await onSaveLivePhoto(stillImage, url)
                : await onSaveVideo(url)
            isSaving = false
            if success {
                saveMessage = asLivePhoto
                    ? String(localized: "Live Photo saved.")
                    : String(localized: "Video saved.")
            } else {
                saveMessage = String(localized: "Couldn’t save. Check Photos access and try again.")
            }
            if success { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
    }
}

private struct ResultFilmstrip: View {
    let frames: [CapturedFrame]
    @Binding var selectedIndex: Int
    let suggestedIndex: Int
    let isTrial: Bool

    private func thumbnail(_ frame: CapturedFrame) -> some View {
        Image(uiImage: frame.image)
            .resizable()
            .scaledToFill()
            .frame(width: 76, height: 58)
            .clipped()
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(Array(frames.enumerated()), id: \.element.id) { index, frame in
                    Button {
                        selectedIndex = index
                    } label: {
                        Group {
                            if isTrial {
                                SecurePreview { thumbnail(frame) }
                            } else {
                                thumbnail(frame)
                            }
                        }
                            .frame(width: 76, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(index == selectedIndex ? CameraTheme.accent : .clear, lineWidth: 2)
                            }
                            .overlay(alignment: .topTrailing) {
                                if index == suggestedIndex {
                                    Image(systemName: "sparkles")
                                        .font(.caption2)
                                        .padding(4)
                                        .background(CameraTheme.accent, in: Circle())
                                        .foregroundStyle(.black)
                                        .offset(x: 5, y: -5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(CameraTheme.paper)
    }
}

private struct ResultMetadata: View {
    let cameraName: String
    let modeName: LocalizedStringResource
    let frameRole: LocalizedStringResource
    let isSuggested: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(cameraName)
                    .font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(CameraTheme.paperInk)
                HStack(spacing: 4) {
                    Text(modeName)
                    Text("•")
                    Text(frameRole)
                }
                .font(.caption2)
                .foregroundStyle(CameraTheme.paperMuted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                if isSuggested {
                    Label("Pocket Pick", systemImage: "sparkles")
                        .foregroundStyle(CameraTheme.paperInk)
                }
            }
            .font(.caption2.monospacedDigit())
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .foregroundStyle(CameraTheme.paperInk)
        .background(CameraTheme.paper)
    }
}


// MARK: - Pocket interface kit

