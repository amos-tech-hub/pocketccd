import SwiftUI

struct ArchivedRollsView: View {
    @Bindable var store: RollStore
    @State private var actionArchive: RollArchive?
    @State private var deleteArchive: RollArchive?
    @State private var imageExport: RollImageExport?
    @State private var openArchive: OpenArchive?
    @State private var isExporting = false
    @State private var exportError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if store.archives.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("NO DEVELOPED ROLLS")
                            .pocketFont(8, weight: .bold, design: .monospaced)
                            .tracking(2)
                            .foregroundStyle(CameraTheme.muted)
                        Text("Completed Pocket Rolls will stay here.")
                            .pocketFont(13)
                            .foregroundStyle(CameraTheme.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(
                        CameraTheme.cameraWell,
                        in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                            .stroke(CameraTheme.line, lineWidth: 0.75)
                    }
                }
                ForEach(store.archives) { archive in
                    archiveCard(archive)
                }
            }
            .padding(16)
        }
        .background(CameraTheme.background)
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
        .fullScreenCover(item: $imageExport) { export in
            RollImageExportPreview(export: export)
        }
        .fullScreenCover(item: $openArchive) { opened in
            PocketRollView(store: store, archive: opened.archive)
        }
        .overlay {
            PocketSheet("ARCHIVE", isPresented: Binding(
                get: { actionArchive != nil },
                set: { if !$0 { actionArchive = nil } }
            )) {
                if let archive = actionArchive {
                    ExportPresetRows(isExporting: isExporting) { preset in
                        actionArchive = nil
                        exportArchive(archive, format: preset)
                    }
                    PocketSheetDivider()
                    PocketActionRow(title: "Delete roll", symbol: "trash", destructive: true) {
                        deleteArchive = archive
                        actionArchive = nil
                    }
                }
            }
        }
        .overlay {
            PocketSheet("DELETE THIS ROLL?", isPresented: Binding(
                get: { deleteArchive != nil },
                set: { if !$0 { deleteArchive = nil } }
            )) {
                Text("This permanently removes every photo in this archived roll from Pocket CCD.")
                    .pocketFont(11)
                    .foregroundStyle(CameraTheme.muted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                PocketSheetDivider()
                PocketActionRow(title: "Delete roll", symbol: "trash", destructive: true) {
                    if let deleteArchive { store.deleteArchive(deleteArchive) }
                    deleteArchive = nil
                }
            }
        }
        .overlay {
            if isExporting {
                ProgressView()
                    .tint(CameraTheme.accent)
                    .padding(20)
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
        .overlay {
            PocketAlert(
                title: "POCKETCCD",
                message: exportError ?? "",
                isPresented: Binding(
                    get: { exportError != nil },
                    set: { if !$0 { exportError = nil } }
                )
            )
        }
    }

    private func exportArchive(_ archive: RollArchive, format: ExportPreset) {
        guard !isExporting else { return }
        isExporting = true
        let urls = archive.entries.map { store.thumbnailURL(for: $0) }
        let entries = archive.entries
        Task {
            // Up to 24 thumbnail decodes plus the sheet render used to run on
            // the main thread and froze the archive page.
            let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                let images = urls.compactMap { RollThumbnailCache.thumbnail(url: $0, maxPixel: 1200) }
                return ContactSheetRenderer.render(images: images, entries: entries, format: format)
            }.value
            isExporting = false
            if let image {
                imageExport = RollImageExport(
                    image: image,
                    title: String(localized: format.title)
                )
            } else {
                exportError = String(localized: "Couldn’t create this contact sheet. Try again.")
            }
        }
    }

    private func archiveCard(_ archive: RollArchive) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    if let title = archive.title {
                        Text(title)
                            .pocketFont(16, weight: .bold)
                            .foregroundStyle(CameraTheme.ink)
                    }
                    Text(archive.createdAt, format: .dateTime.year().month().day())
                        .pocketFont(11)
                        .foregroundStyle(CameraTheme.muted)
                    Text(verbatim: "\(archive.entries.count) EXPOSURES")
                        .pocketFont(8, weight: .bold, design: .monospaced)
                        .tracking(1.2)
                        .foregroundStyle(CameraTheme.muted)
                    if let note = archive.note {
                        Text(note)
                            .pocketFont(11)
                            .foregroundStyle(CameraTheme.muted)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { actionArchive = archive }
                } label: {
                    Image(systemName: "ellipsis")
                        .pocketFont(13, weight: .semibold)
                        .foregroundStyle(CameraTheme.ink.opacity(0.85))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.08), in: Circle())
                        .frame(width: CameraTheme.hit, height: CameraTheme.hit)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(archive.entries.sorted { $0.createdAt > $1.createdAt }.prefix(8)) { entry in
                        RollThumbnailView(url: store.thumbnailURL(for: entry), maxPixel: 240)
                            .frame(width: 64, height: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                            }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(14)
        .background(
            CameraTheme.cameraWell,
            in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
        }
        .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
        .onTapGesture {
            guard !archive.entries.isEmpty else { return }
            openArchive = OpenArchive(archive: archive)
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Opens this archived roll"))
    }
}

/// Reopening a developed roll is read-only: it reuses the same pager as the
/// current roll, so archived frames keep swipe, save and share for free.
private struct OpenArchive: Identifiable {
    let archive: RollArchive
    var id: UUID { archive.id }
}

struct SensorPassportView: View {
    let look: CCDLook
    let identity: SensorIdentity

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(look.rawValue)
                        .pocketFont(26, weight: .bold)
                        .foregroundStyle(CameraTheme.ink)
                    Text(identity.serial.uppercased())
                        .pocketFont(10, weight: .bold, design: .monospaced)
                        .tracking(1.4)
                        .foregroundStyle(CameraTheme.accent)
                    Text(look.summary)
                        .pocketFont(12.5)
                        .foregroundStyle(CameraTheme.muted)
                }

                PocketGroup("SENSOR CHARACTER") {
                    passportRow("Fixed pattern", value: "0x\(String(identity.seed, radix: 16).uppercased().suffix(8))")
                    divider
                    passportRow("Shadow response", value: shadowResponse)
                    divider
                    passportRow("Highlight behavior", value: highlightResponse)
                    divider
                    passportRow("Banding tendency", value: bandingResponse)
                    divider
                    passportRow("JPEG character", value: jpegResponse)
                    divider
                    passportRow("White balance", value: whiteBalanceResponse)
                }

                PocketFootnote("This passport is not decorative metadata: its stable seed and camera response are used by both the live preview and exported photo.")
            }
            .padding(16)
        }
        .background(CameraTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
    }

    private var divider: some View {
        Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
    }

    private func passportRow(_ title: LocalizedStringResource, value: String) -> some View {
        PocketLabeledRow(title: title, value: value.uppercased())
    }

    private var shadowResponse: String {
        switch look { case .amber: String(localized: "Warm amber drift"); case .party: String(localized: "Neutral flash falloff"); case .chrome: String(localized: "Cool cyan crunch"); case .night: String(localized: "Green-magenta noise")
        case .negative: String(localized: "Teal base shadow lift")
        case .medium: String(localized: "Clean deep neutral shadows")
        case .glow: String(localized: "Airy lifted soft shadows")
        case .compact: String(localized: "Clean bright compact shadows")
        case .portrait: String(localized: "Soft warm shadow falloff")
        case .street: String(localized: "Muted urban charcoal shadows")
        case .fujiNeg: String(localized: "Rich filmic shadow density")
        case .fujiReala: String(localized: "Balanced documentary shadows")
        case .filmLook: String(localized: "Deep cool teal-blue shadows")
        case .cinema: String(localized: "Moody cinema green shadows")
        case .instant: String(localized: "Lifted violet-blue instant blacks")
        case .kodak645: String(localized: "Deep creamy medium-format CCD shadows")
        case .nostalgic: String(localized: "Warm nostalgic shadow depth")
        case .leica: String(localized: "Deep obsidian rangefinder blacks")
        case .seagull: String(localized: "Lifted warm 6×6 twin-lens shadows")
        case .pocket4: String(localized: "Clean open gimbal shadow detail")
        case .kodakGold: String(localized: "Warm golden-brown film shadows")
        case .mono: String(localized: "Neutral silver shadows")
        }
    }
    private var highlightResponse: String {
        switch look { case .amber: String(localized: "Soft warm bloom"); case .party: String(localized: "Clipped white core"); case .chrome: String(localized: "Fast channel clip"); case .night: String(localized: "Soft clip, glowing halos")
        case .negative: String(localized: "Creamy highlight shoulder")
        case .medium: String(localized: "Silky medium-format roll-off")
        case .glow: String(localized: "Luminous mist highlight glow")
        case .compact: String(localized: "Crisp bright daylight roll-off")
        case .portrait: String(localized: "Gentle rosy portrait shoulder")
        case .street: String(localized: "Understated street highlight curve")
        case .fujiNeg: String(localized: "Warm nostalgic film highlights")
        case .fujiReala: String(localized: "Faithful open documentary whites")
        case .filmLook: String(localized: "Controlled atmospheric highlights")
        case .cinema: String(localized: "Soft cinema highlight roll-off")
        case .instant: String(localized: "Creamy low-contrast instant fade")
        case .kodak645: String(localized: "Silky Studio 645 highlight roll-off")
        case .nostalgic: String(localized: "Amber-lit nostalgic film highlights")
        case .leica: String(localized: "Sculpted luminous optical highlights")
        case .seagull: String(localized: "Creamy golden vintage highlights")
        case .pocket4: String(localized: "Smooth HDR cinema highlights")
        case .kodakGold: String(localized: "Sunny golden-amber highlight glow")
        case .mono: String(localized: "Soft silver shoulder")
        }
    }
    private var bandingResponse: String {
        switch look { case .amber: String(localized: "Low"); case .party: String(localized: "Medium"); case .chrome: String(localized: "Medium"); case .night: String(localized: "Visible at night")
        case .negative: String(localized: "Fine film grain")
        case .medium: String(localized: "Ultra-fine micro grain")
        case .glow: String(localized: "Clean modern sensor")
        case .compact, .portrait, .fujiReala, .kodak645: String(localized: "Ultra-fine micro grain")
        case .street, .fujiNeg, .filmLook, .cinema, .nostalgic, .kodakGold: String(localized: "Fine film grain")
        case .instant: String(localized: "Organic instant film grain")
        case .leica: String(localized: "Ultra-fine full-frame grain")
        case .seagull: String(localized: "Classic 6×6 vintage grain")
        case .pocket4: String(localized: "Clean 1-inch sensor")
        case .mono: String(localized: "Fine neutral grain")
        }
    }
    private var jpegResponse: String {
        switch look { case .amber: String(localized: "Soft family compact"); case .party: String(localized: "Direct-flash party compact"); case .chrome: String(localized: "Crisp budget CCD"); case .night: String(localized: "Noisy night compact")
        case .negative: String(localized: "Negative film stock compact")
        case .medium: String(localized: "Medium-format-inspired colour")
        case .glow: String(localized: "Translucent portrait compact")
        case .compact: String(localized: "Classic compact CCD")
        case .portrait: String(localized: "Soft studio portrait colour")
        case .street: String(localized: "Urban negative street compact")
        case .fujiNeg: String(localized: "Classic negative film simulation")
        case .fujiReala: String(localized: "Documentary print film look")
        case .filmLook: String(localized: "Cool filmic straight-out-of-camera")
        case .cinema: String(localized: "Cinema green mood grade")
        case .instant: String(localized: "Vintage instant print camera")
        case .kodak645: String(localized: "Medium-format CCD portrait back")
        case .nostalgic: String(localized: "Nostalgic amber negative film")
        case .leica: String(localized: "Classic German rangefinder body")
        case .seagull: String(localized: "Vintage 6×6 twin-lens reflex")
        case .pocket4: String(localized: "1-inch pocket gimbal cinema camera")
        case .kodakGold: String(localized: "Classic 200-speed warm color negative")
        case .mono: String(localized: "Silver monochrome compact")
        }
    }
    private var whiteBalanceResponse: String {
        switch look { case .amber: String(localized: "Warm skin bias"); case .party: String(localized: "Neutral flash bias"); case .chrome: String(localized: "Cool daylight bias"); case .night: String(localized: "Green shadow bias")
        case .negative: String(localized: "Subtle cyan-teal bias")
        case .medium: String(localized: "True-to-life natural balance")
        case .glow: String(localized: "Cool-rosy translucent bias")
        case .compact: String(localized: "Clean daylight skin balance")
        case .portrait: String(localized: "Rosy portrait warmth")
        case .street: String(localized: "Muted neutral grey balance")
        case .fujiNeg: String(localized: "Nostalgic warm-green film balance")
        case .fujiReala: String(localized: "True-to-life neutral balance")
        case .filmLook: String(localized: "Cool teal-blue film balance")
        case .cinema: String(localized: "Cinema green shadow bias")
        case .instant: String(localized: "Retro violet-cream instant cast")
        case .kodak645: String(localized: "Creamy Studio 645 portrait balance")
        case .nostalgic: String(localized: "Warm amber film balance")
        case .leica: String(localized: "Rich red & cobalt optical balance")
        case .seagull: String(localized: "Warm vintage emulsion balance")
        case .pocket4: String(localized: "Clean porcelain skin & azure sky")
        case .kodakGold: String(localized: "Sunny golden-amber negative balance")
        case .mono: String(localized: "Neutral monochrome")
        }
    }
}


final class ZoomableScrollView: UIScrollView {
    weak var imageView: UIImageView?
    private var lastBoundsSize: CGSize = .zero
    private var lastImageSize: CGSize = .zero

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let imageView, bounds.width > 0, bounds.height > 0 else { return }
        let imageSize = imageView.image?.size ?? .zero
        let needsRefit = bounds.size != lastBoundsSize || imageSize != lastImageSize
        if needsRefit {
            let wasZoomed = zoomScale > minimumZoomScale + 0.01
            let sizeChanged = bounds.size != lastBoundsSize
            let aspectChanged: Bool = {
                guard lastImageSize.width > 0, lastImageSize.height > 0,
                      imageSize.width > 0, imageSize.height > 0 else { return true }
                let oldAspect = lastImageSize.width / lastImageSize.height
                let newAspect = imageSize.width / imageSize.height
                return abs(oldAspect - newAspect) > 0.01
            }()
            // If we only upgraded from a lower-res preview to a higher-res copy
            // of the same photo while zoomed in, preserve the current zoom.
            if !wasZoomed || sizeChanged || aspectChanged {
                fitImageToBounds()
            }
            lastBoundsSize = bounds.size
            lastImageSize = imageSize
        }
        centerImageView()
    }

    func fitImageToBounds() {
        guard let imageView, bounds.width > 0, bounds.height > 0 else { return }
        let fitted = fittedSize(for: imageView.image?.size ?? bounds.size, in: bounds.size)
        zoomScale = minimumZoomScale
        imageView.transform = .identity
        imageView.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        contentOffset = .zero
        centerImageView()
    }

    func centerImageView() {
        guard let imageView else { return }
        let offsetX = max((bounds.width - contentSize.width) * 0.5, 0)
        let offsetY = max((bounds.height - contentSize.height) * 0.5, 0)
        imageView.center = CGPoint(
            x: contentSize.width * 0.5 + offsetX,
            y: contentSize.height * 0.5 + offsetY
        )
    }

    private func fittedSize(for imageSize: CGSize, in container: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0 else { return container }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }
}

/// Photo viewer with real pinch-zoom: anchored double-tap, panning while zoomed,
/// and rubber-banding back to fit. Backed by UIScrollView so the image fills the
/// screen instead of growing past clipped bounds.
