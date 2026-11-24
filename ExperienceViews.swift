import AVKit
import Photos
import SwiftUI
import UniformTypeIdentifiers

private struct RollSharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

private struct RollImageExport: Identifiable {
    let id = UUID()
    let image: UIImage
    let title: String
}

private final class RollVideoExport: Identifiable {
    let id = UUID()
    let url: URL

    init(url: URL) {
        self.url = url
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

struct RollThumbnailView: View {
    let url: URL
    var maxPixel: CGFloat = 720
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .clipped()
            .task(id: url) {
                if let cached = RollThumbnailCache.cached(url: url, maxPixel: maxPixel) {
                    image = cached
                    return
                }
                let loaded = await Task.detached(priority: .userInitiated) {
                    RollThumbnailCache.thumbnail(url: url, maxPixel: maxPixel)
                }.value
                image = loaded
            }
    }
}

struct PocketRollView: View {
    @Bindable var store: RollStore
    /// When set, the page shows a developed roll read-only instead of the
    /// current one: same grid, same previews, no capture or archive actions.
    var archive: RollArchive? = nil
    @State private var sharePayload: RollSharePayload?
    @State private var previewEntry: RollEntry?
    @State private var imageExport: RollImageExport?
    @State private var videoExport: RollVideoExport?
    @State private var showActions = false
    @State private var showExportPresets = false
    @State private var showArchive = false
    @State private var showDevelopConfirm = false
    @State private var isExporting = false
    @State private var rollTitle = ""
    @State private var rollNote = ""
    @State private var showBackupImporter = false
    @State private var backupStatus: String?
    @State private var isBuildingDay = false
    @State private var showRollDetails = false
    @Environment(\.dismiss) private var dismiss

    private var surface: Color { Color(red: 0.075, green: 0.078, blue: 0.072) }

    private var isArchive: Bool { archive != nil }
    private var entries: [RollEntry] { archive?.entries ?? store.entries }
    private var displayTitle: String {
        if let title = archive?.title, !title.isEmpty { return title }
        return rollTitle.isEmpty ? "Pocket Roll" : rollTitle
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 2) {
                    Text(displayTitle)
                        .pocketFont(27, weight: .bold)
                        .foregroundStyle(CameraTheme.ink)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(verbatim: String(format: "%02d / %d", entries.count, isArchive ? max(entries.count, 1) : store.capacity))
                        .pocketFont(11, weight: .bold, design: .monospaced)
                        .tracking(1.2)
                        .foregroundStyle(CameraTheme.accent)
                }

                HStack(alignment: .center, spacing: 8) {
                    Text(verbatim: subtitle)
                        .pocketFont(8, weight: .bold, design: .monospaced)
                        .tracking(1.6)
                        .foregroundStyle(CameraTheme.muted)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { showActions = true }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "ellipsis")
                                .pocketFont(11, weight: .bold)
                            Text("MORE")
                                .pocketFont(8, weight: .bold, design: .monospaced)
                                .tracking(1.2)
                        }
                        .foregroundStyle(CameraTheme.muted)
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
                        .frame(height: CameraTheme.hit)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("More roll actions")
                }

                rollGrid


                if showRollDetails {
                    VStack(spacing: 8) {
                        TextField("Name this roll", text: $rollTitle)
                        TextField("Add one line about these days", text: $rollNote)
                    }
                    .pocketFont(12)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .background(CameraTheme.cameraWell)
                    .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
                    .onSubmit(saveMetadata)
                }

                if entries.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("YOUR ROLL IS READY")
                            .pocketFont(8, weight: .bold, design: .monospaced)
                            .tracking(2)
                            .foregroundStyle(CameraTheme.muted)
                        Text("Take a photo and it lands here automatically.")
                            .pocketFont(13)
                            .foregroundStyle(CameraTheme.ink)
                        PocketButton(title: "OPEN CAMERA", filled: true) { dismiss() }
                    }
                    .padding(14)
                    .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 16)
            // Duo / iPad: the roll reads as one phone-wide column.
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            rollActionBar
        }
        // Attached to the page, not to the action bar: an overlay inherits its
        // host's frame, and the docked bar is too short for a four-row sheet.
        .overlay {
            PocketSheet("EXPORT", isPresented: $showExportPresets) {
                ExportPresetRows(isExporting: isExporting) { preset in
                    showExportPresets = false
                    exportSheet(preset)
                }
            }
        }
        .overlay {
            // Encoding a day can take several seconds; without a blocking
            // indicator the tap reads as dead.
            if isBuildingDay {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView()
                            .tint(CameraTheme.accent)
                            .scaleEffect(1.2)
                        Text("Making your Pocket Day…")
                            .pocketFont(11, weight: .bold, design: .monospaced)
                            .tracking(0.8)
                            .foregroundStyle(CameraTheme.ink)
                    }
                    .padding(22)
                    .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 8))
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isBuildingDay)
        .background(surface.ignoresSafeArea())
        .foregroundStyle(CameraTheme.ink)
        .preferredColorScheme(.dark)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            guard !isArchive else { return }
            rollTitle = store.currentTitle
            rollNote = store.currentNote
        }
        .onDisappear {
            guard !isArchive else { return }
            saveMetadata()
        }
        .tint(CameraTheme.accent)
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items, onComplete: { _ in
                for case let url as URL in payload.items where url.pathExtension == "pocketccdbackup" {
                    try? FileManager.default.removeItem(at: url)
                }
                sharePayload = nil
            })
        }
        .fullScreenCover(item: $previewEntry) { entry in
            RollPhotoPreview(entries: entries, start: entry, store: store)
        }
        .fullScreenCover(item: $imageExport) { export in
            RollImageExportPreview(export: export)
        }
        .fullScreenCover(item: $videoExport) { export in
            RollVideoExportPreview(export: export)
        }
        .fileImporter(
            isPresented: $showBackupImporter,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            restoreBackup(result)
        }
        .overlay {
            PocketAlert(
                title: "POCKET ROLL",
                message: backupStatus ?? "",
                isPresented: Binding(
                    get: { backupStatus != nil },
                    set: { if !$0 { backupStatus = nil } }
                )
            )
        }
        .overlay {
            PocketSheet("ROLL ACTIONS", isPresented: $showActions) {
                if !isArchive {
                    PocketActionRow(title: "Name this roll", symbol: "pencil.line") {
                        showActions = false
                        showRollDetails = true
                    }
                    PocketSheetDivider()
                }
                PocketActionRow(title: "Export contact sheet", symbol: "square.grid.3x3") {
                    showActions = false
                    showExportPresets = true
                }
                PocketSheetDivider()
                PocketActionRow(title: "Pocket Day video", symbol: "play.rectangle", isBusy: isBuildingDay) {
                    showActions = false
                    createDayVideo()
                }
                if !isArchive {
                    PocketSheetDivider()
                    PocketActionRow(title: "Roll archive", symbol: "film.stack", showsChevron: true) {
                        showActions = false
                        showArchive = true
                    }
                }
                PocketSheetDivider()
                PocketActionRow(title: "Export local backup", symbol: "externaldrive") {
                    showActions = false
                    guard !isExporting else { return }
                    isExporting = true
                    Task {
                        defer { isExporting = false }
                        if let url = await store.exportBackup() {
                            sharePayload = RollSharePayload(items: [url])
                        } else {
                            backupStatus = String(localized: "Couldn’t create the backup. Try again.")
                        }
                    }
                }
                PocketSheetDivider()
                PocketActionRow(title: "Restore local backup", symbol: "externaldrive.badge.plus") {
                    showActions = false
                    showBackupImporter = true
                }
                if !isArchive {
                    PocketSheetDivider()
                    PocketActionRow(title: "Develop roll and start new", symbol: "arrow.triangle.2.circlepath", destructive: true) {
                        showActions = false
                        showDevelopConfirm = true
                    }
                }
            }
        }
        .navigationDestination(isPresented: $showArchive) {
            ArchivedRollsView(store: store)
        }
        .overlay {
            PocketSheet("DEVELOP THIS ROLL?", isPresented: $showDevelopConfirm) {
                Text("The current photos move to the Roll Archive and stay available for viewing and export.")
                    .pocketFont(11)
                    .foregroundStyle(CameraTheme.muted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                PocketSheetDivider()
                PocketActionRow(title: "Archive roll and start new", symbol: "archivebox", destructive: true) {
                    showDevelopConfirm = false
                    store.startNewRoll()
                }
            }
        }
        .safeAreaInset(edge: .top) { PocketDismissBar(label: "CLOSE") }
    }

    private func rollActionButton(_ title: LocalizedStringResource, busy: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if busy {
                    ProgressView().controlSize(.mini).tint(CameraTheme.ink)
                } else {
                    Text(title)
                        .pocketFont(8.5, weight: .bold, design: .monospaced)
                        .tracking(1.4)
                        .foregroundStyle(CameraTheme.ink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: CameraTheme.control)
            .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    private var subtitle: String {
        let date = entries.map(\.createdAt).min() ?? archive?.createdAt ?? .now
        let stamp = date.formatted(.dateTime.day().month(.abbreviated).year())
        let note = (archive?.note ?? store.currentNote).trimmingCharacters(in: .whitespacesAndNewlines)
        return note.isEmpty ? stamp.uppercased() : "\(stamp.uppercased()) · \(note.uppercased())"
    }

    /// Actions stay docked below the contact sheet: with an empty roll the grid
    /// can be several screens tall, and export must remain one tap away.
    private var rollActionBar: some View {
        VStack(spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    Text(verbatim: entries.count == 1
                        ? String(localized: "1 FRAME · ONE EVENING")
                        : String(localized: "\(entries.count) FRAMES · ONE EVENING"))
                        .pocketFont(8, weight: .bold, design: .monospaced)
                        .tracking(1.4)
                        .foregroundStyle(CameraTheme.muted)
                    Spacer(minLength: 8)
                }
                .padding(.top, 4)

                HStack(spacing: 8) {
                    // One primary exit. The 9:16 sheet is the thing that gets
                    // sent, so it no longer hides behind a four-way format
                    // question; the format sheet and Pocket Day are the
                    // alternatives, not peers of the main action.
                    rollActionButton("EXPORT 9:16", busy: isExporting) { exportSheet(.story) }
                    rollActionButton("FORMAT") { showExportPresets = true }
                }
                .disabled(entries.isEmpty || isExporting)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(surface)
        .overlay(alignment: .top) {
            Rectangle().fill(CameraTheme.line).frame(height: 0.5)
        }
    }

    private var rollGrid: some View {
        let frames = entries
        // Adaptive columns so a Duo-width roll does not stay three huge tiles
        // across 1500 pt.
        let columns = [GridItem(.adaptive(minimum: 110), spacing: 6)]
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(frames) { entry in
                RollThumbnailView(url: store.thumbnailURL(for: entry), maxPixel: 720)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .background(CameraTheme.cameraWell)
                    .contentShape(Rectangle())
                    .onTapGesture { previewEntry = entry }
            }
            // Every remaining slot is drawn, so a short roll reads as a contact
            // sheet with room left rather than a half-empty page.
            ForEach(entries.count ..< store.capacity, id: \.self) { slot in
                Color.clear
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .overlay {
                        if slot == entries.count {
                            VStack(spacing: 6) {
                                Text("+")
                                    .pocketFont(16, weight: .light, design: .monospaced)
                                Text("\(store.capacity - entries.count) MORE")
                                    .pocketFont(7, weight: .bold, design: .monospaced)
                                    .tracking(1.2)
                            }
                            .foregroundStyle(CameraTheme.muted.opacity(0.65))
                        }
                    }
                    .overlay {
                        Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(CameraTheme.line.opacity(slot == entries.count ? 1 : 0.55))
                    }
            }
        }
    }

    private func exportSheet(_ format: ExportPreset) {
        guard !isExporting else { return }
        isExporting = true
        let urls = entries.map { store.thumbnailURL(for: $0) }
        let rollEntries = entries
        let target = format
        Task {
            let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                let images = urls.compactMap { RollThumbnailCache.thumbnail(url: $0, maxPixel: 1200) }
                return ContactSheetRenderer.render(images: images, entries: rollEntries, format: target)
            }.value
            isExporting = false
            if let image {
                imageExport = RollImageExport(image: image, title: String(localized: target.title))
            } else {
                backupStatus = String(localized: "Couldn’t create this contact sheet. Try again.")
            }
        }
    }

    private func saveMetadata() {
        store.updateCurrentMetadata(title: rollTitle, note: rollNote)
    }

    private func restoreBackup(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            Task {
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try await Task.detached(priority: .utility) {
                        try Data(contentsOf: url, options: .mappedIfSafe)
                    }.value
                    let count = try await store.importBackup(data: data)
                    backupStatus = String(localized: "Restored \(count) photos without replacing existing rolls.")
                } catch {
                    backupStatus = error.localizedDescription
                }
            }
        } catch {
            backupStatus = error.localizedDescription
        }
    }

    private func createDayVideo() {
        isBuildingDay = true
        Task {
            do {
                let url = try await store.daySummaryVideo()
                videoExport = RollVideoExport(url: url)
            } catch {
                backupStatus = error.localizedDescription
            }
            isBuildingDay = false
        }
    }
}

private struct BalancedRollGrid: View {
    @Bindable var store: RollStore

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        let keeperID = store.accidentKeeper?.id
        Group {
            if store.entries.count == 5 {
                FivePhotoRollLayout(store: store, keeperID: keeperID)
            } else {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(Array(store.entries.enumerated()), id: \.element.id) { index, entry in
                        RollPhotoTile(
                            imageURL: store.thumbnailURL(for: entry),
                            number: index + 1,
                            isKeeper: entry.id == keeperID,
                            hasNote: entry.note != nil
                        )
                    }
                }
            }
        }
        .padding(10)
        .background(CameraTheme.paperInk.opacity(0.055))
        .frame(maxWidth: .infinity)
    }
}

/// A dedicated five-frame proof layout. Five is the one count where a regular
/// two-column grid reads as an accidental missing tile; this composition fills
/// the rectangle while giving the middle frame a deliberate hero position.
private struct FivePhotoRollLayout: View {
    @Bindable var store: RollStore
    let keeperID: UUID?

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 8
            let column = (proxy.size.width - gap) / 2
            let row = (proxy.size.height - gap * 2) / 3

            ZStack(alignment: .topLeading) {
                tile(at: 0, width: column, height: row)
                    .offset(x: 0, y: 0)
                tile(at: 1, width: column, height: row)
                    .offset(x: column + gap, y: 0)
                tile(at: 2, width: column, height: row * 2 + gap)
                    .offset(x: 0, y: row + gap)
                tile(at: 3, width: column, height: row)
                    .offset(x: column + gap, y: row + gap)
                tile(at: 4, width: column, height: row)
                    .offset(x: column + gap, y: (row + gap) * 2)
            }
        }
        .frame(height: 520)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Five photo Pocket Roll")
    }

    @ViewBuilder
    private func tile(at index: Int, width: CGFloat, height: CGFloat) -> some View {
        let entry = store.entries[index]
        RollPhotoTile(
            imageURL: store.thumbnailURL(for: entry),
            number: index + 1,
            isKeeper: entry.id == keeperID,
            hasNote: entry.note != nil,
            height: height
        )
        .frame(width: width, height: height)
    }
}

private struct RollPhotoTile: View {
    let imageURL: URL
    let number: Int
    let isKeeper: Bool
    let hasNote: Bool
    var height: CGFloat = 190

    var body: some View {
        RollThumbnailView(url: imageURL, maxPixel: 720)
            .background(CameraTheme.paperInk.opacity(0.08))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
            .overlay { Rectangle().stroke(CameraTheme.paper, lineWidth: 3) }
            .overlay(alignment: .bottomLeading) {
                Text(number, format: .number)
                    .font(.caption2.monospacedDigit().bold())
                    .foregroundStyle(CameraTheme.paperInk)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .background(CameraTheme.paper.opacity(0.88))
                    .padding(5)
            }
            .overlay(alignment: .topTrailing) {
                if isKeeper {
                    Image(systemName: "wand.and.stars")
                        .font(.caption.bold())
                        .padding(7)
                        .background(.black.opacity(0.72), in: Circle())
                        .padding(6)
                        .accessibilityLabel("Accident Keeper")
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if hasNote {
                    Image(systemName: "text.quote")
                        .font(.caption2.bold())
                        .padding(6)
                        .background(.black.opacity(0.68), in: Circle())
                        .padding(6)
                        .accessibilityLabel("Has note")
                }
            }
    }
}

private struct RollImageExportPreview: View {
    let export: RollImageExport
    @Environment(\.dismiss) private var dismiss
    @State private var sharePayload: RollSharePayload?
    @State private var isSaving = false
    @State private var saveMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            PocketDismissBar(label: "CLOSE")
            ZoomableImage(image: export.image)
                .background(Color.black)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    PocketButton(title: isSaving ? "SAVING…" : "SAVE IMAGE", filled: true) {
                        saveImage()
                    }
                    .disabled(isSaving)
                    PocketButton(title: "SHARE", filled: false) {
                        sharePayload = RollSharePayload(items: [export.image])
                    }
                }
                .padding(12)
                .background(CameraTheme.background)
                .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items, onComplete: { _ in sharePayload = nil })
        }
        .overlay {
            PocketAlert(
                title: "POCKETCCD",
                message: saveMessage ?? "",
                isPresented: Binding(
                    get: { saveMessage != nil },
                    set: { if !$0 { saveMessage = nil } }
                )
            )
        }
    }

    private func saveImage() {
        isSaving = true
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                isSaving = false
                saveMessage = String(localized: "Allow Photos access to save this image.")
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: export.image)
                }
                saveMessage = String(localized: "Saved to Photos.")
            } catch {
                saveMessage = error.localizedDescription
            }
            isSaving = false
        }
    }
}

private struct RollVideoExportPreview: View {
    let export: RollVideoExport
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer
    @State private var sharePayload: RollSharePayload?
    @State private var isSaving = false
    @State private var saveMessage: String?

    init(export: RollVideoExport) {
        self.export = export
        _player = State(initialValue: AVPlayer(url: export.url))
    }

    var body: some View {
        VStack(spacing: 0) {
            PocketDismissBar(label: "CLOSE")
            VideoPlayer(player: player)
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 8) {
                        PocketButton(title: isSaving ? "SAVING…" : "SAVE VIDEO", filled: true, action: saveVideo)
                            .disabled(isSaving)
                        PocketButton(title: "SHARE", filled: false) {
                            sharePayload = RollSharePayload(items: [export.url])
                        }
                    }
                    .padding(12)
                    .background(CameraTheme.background)
                    .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
                }
                .onAppear { player.play() }
                .onDisappear { player.pause() }
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items, onComplete: { _ in sharePayload = nil })
        }
        .overlay {
            PocketAlert(
                title: "POCKETCCD",
                message: saveMessage ?? "",
                isPresented: Binding(
                    get: { saveMessage != nil },
                    set: { if !$0 { saveMessage = nil } }
                )
            )
        }
    }

    private func saveVideo() {
        isSaving = true
        Task {
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                isSaving = false
                saveMessage = String(localized: "Allow Photos access to save this video.")
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: export.url)
                }
                saveMessage = String(localized: "Saved to Photos.")
            } catch {
                saveMessage = error.localizedDescription
            }
            isSaving = false
        }
    }
}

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
                    .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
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
                    .padding(18)
                    .background(CameraTheme.panel)
                    .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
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
                        .foregroundStyle(CameraTheme.muted)
                        .frame(width: CameraTheme.hit, height: CameraTheme.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 5) {
                    ForEach(archive.entries.prefix(8)) { entry in
                        RollThumbnailView(url: store.thumbnailURL(for: entry), maxPixel: 240)
                            .frame(width: 64, height: 50)
                            .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(12)
        .background(CameraTheme.cameraWell)
        .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
        .contentShape(Rectangle())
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
        switch look { case .amber: "Warm amber drift"; case .party: "Neutral flash falloff"; case .chrome: "Cool cyan crunch"; case .night: "Green-magenta noise"
        case .negative: "Teal base shadow lift"
        case .mono: String(localized: "Neutral silver shadows")
        }
    }
    private var highlightResponse: String {
        switch look { case .amber: "Soft warm bloom"; case .party: "Clipped white core"; case .chrome: "Fast channel clip"; case .night: "Soft clip, glowing halos"
        case .negative: "Creamy highlight shoulder"
        case .mono: String(localized: "Soft silver shoulder")
        }
    }
    private var bandingResponse: String {
        switch look { case .amber: "Low"; case .party: "Medium"; case .chrome: "Medium"; case .night: "Visible at night"
        case .negative: "Fine film grain"
        case .mono: String(localized: "Fine neutral grain")
        }
    }
    private var jpegResponse: String {
        switch look { case .amber: "Soft family compact"; case .party: "Direct-flash party compact"; case .chrome: "Crisp budget CCD"; case .night: "Noisy night compact"
        case .negative: "Negative film stock compact"
        case .mono: String(localized: "Silver monochrome compact")
        }
    }
    private var whiteBalanceResponse: String {
        switch look { case .amber: "Warm skin bias"; case .party: "Neutral flash bias"; case .chrome: "Cool daylight bias"; case .night: "Green shadow bias"
        case .negative: "Subtle cyan-teal bias"
        case .mono: String(localized: "Neutral monochrome")
        }
    }
}


/// Photo viewer with real pinch-zoom: anchored double-tap, panning while zoomed,
/// and rubber-banding back to fit. Backed by UIScrollView so the image fills the
/// screen instead of growing past clipped bounds.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    var maximumZoom: CGFloat = 6

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.delegate = context.coordinator
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = maximumZoom
        scroll.bouncesZoom = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.backgroundColor = .clear
        scroll.contentInsetAdjustmentBehavior = .never

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        imageView.frame = scroll.bounds
        scroll.addSubview(imageView)
        context.coordinator.imageView = imageView

        let doubleTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleDoubleTap(_:))
        )
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        context.coordinator.imageView?.image = image
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scroll = gesture.view as? UIScrollView, let imageView else { return }
            if scroll.zoomScale > scroll.minimumZoomScale + 0.01 {
                scroll.setZoomScale(scroll.minimumZoomScale, animated: true)
                return
            }
            let point = gesture.location(in: imageView)
            let side = 1 / 3.0
            let rect = CGRect(
                x: point.x - imageView.bounds.width * side / 2,
                y: point.y - imageView.bounds.height * side / 2,
                width: imageView.bounds.width * side,
                height: imageView.bounds.height * side
            )
            scroll.zoom(to: rect, animated: true)
        }
    }
}

/// Full-screen view of one frame in the roll. A paged TabView gives the swipe
/// its own tracking and settle animation instead of swapping the image on a
/// gesture end.
private struct RollPhotoPreview: View {
    let entries: [RollEntry]
    let store: RollStore
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int
    @State private var sharePayload: RollSharePayload?
    @State private var note: String?

    init(entries: [RollEntry], start: RollEntry, store: RollStore) {
        self.entries = entries
        self.store = store
        _index = State(initialValue: entries.firstIndex(of: start) ?? 0)
    }

    private var entry: RollEntry {
        entries[min(max(index, 0), entries.count - 1)]
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                    Spacer(minLength: 4)
                    VStack(spacing: 2) {
                        Text(verbatim: "\(entry.cameraRawValue)  \(index + 1)/\(entries.count)")
                        Text(entry.createdAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute()))
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.78))
                    Spacer(minLength: 4)
                    Button { save() } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                    Button { share() } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 6)

                TabView(selection: $index) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { offset, item in
                        RollPreviewPage(url: store.thumbnailURL(for: item))
                            .tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items, onComplete: { _ in sharePayload = nil })
        }
        .overlay(alignment: .bottom) {
            if let note {
                Text(note)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.7))
                    .padding(.bottom, 24)
            }
        }
    }

    private func fullImage() -> UIImage? {
        UIImage(contentsOfFile: store.thumbnailURL(for: entry).path)
    }

    private func share() {
        guard let image = fullImage() else { return }
        sharePayload = RollSharePayload(items: [image])
    }

    private func save() {
        guard let image = fullImage() else { return }
        let savedEntry = entry
        Task { @MainActor in
            let saved = await CameraController.saveToLibrary(image, capturedAt: savedEntry.createdAt,
                                                              metadata: savedEntry.metadata)
            note = saved ? String(localized: "Saved to Photos") : String(localized: "Couldn't save")
        }
    }

}

/// One page of the roll preview. Downsampled on load: a full 12 MP decode is
/// ~48 MB per page and a paged view keeps neighbours alive.
private struct RollPreviewPage: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(10)
            } else {
                ProgressView().tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: url) {
            image = await Task.detached(priority: .userInitiated) {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2400,
                    kCGImageSourceCreateThumbnailWithTransform: true
                ]
                guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
                return UIImage(cgImage: cg)
            }.value
        }
    }
}
