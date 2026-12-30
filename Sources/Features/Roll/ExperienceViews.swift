import AVKit
import Photos
import SwiftUI
import UniformTypeIdentifiers

struct RollSharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct RollImageExport: Identifiable {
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
    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showBatchDeleteConfirm = false
    @State private var tileFrames: [UUID: CGRect] = [:]
    @State private var dragAnchorIndex: Int?
    @State private var dragLastIndex: Int?
    @State private var dragBaseSelection: Set<UUID> = []
    @State private var dragTargetSelect = true
    @State private var isSavingSelected = false
    @State private var saveToast: String?
    @State private var focusedEntryID: UUID?
    @Environment(\.dismiss) private var dismiss

    private var surface: Color { Color(red: 0.075, green: 0.078, blue: 0.072) }

    private var isArchive: Bool { archive != nil }
    private var entries: [RollEntry] {
        let raw: [RollEntry]
        if let archive {
            raw = store.archives.first(where: { $0.id == archive.id })?.entries ?? []
        } else {
            raw = store.entries
        }
        return raw.sorted { $0.createdAt > $1.createdAt }
    }
    private var displayTitle: String {
        if let title = archive?.title, !title.isEmpty { return title }
        return rollTitle.isEmpty ? String(localized: "Film Roll") : rollTitle
    }

    var body: some View {
        GeometryReader { screenGeo in
            let isWideLightbox = screenGeo.size.width >= 760 && !entries.isEmpty
            HStack(alignment: .top, spacing: 0) {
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

                            if !isArchive && !store.archives.isEmpty {
                                Button {
                                    showArchive = true
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "film.stack")
                                            .pocketFont(10.5, weight: .semibold)
                                        Text("Roll archive")
                                            .pocketFont(11, weight: .semibold)
                                        Text(verbatim: "\(store.archives.count)")
                                            .pocketFont(10.5, weight: .bold, design: .monospaced)
                                            .foregroundStyle(CameraTheme.accent)
                                        Image(systemName: "chevron.right")
                                            .pocketFont(9.5, weight: .bold)
                                            .foregroundStyle(CameraTheme.muted)
                                    }
                                    .foregroundStyle(CameraTheme.ink.opacity(0.92))
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .background(
                                        Capsule()
                                            .fill(Color.white.opacity(0.08))
                                            .overlay(
                                                Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.6)
                                            )
                                    )
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Roll archive")
                            }
                        }

                        rollGrid(isWideLightbox: isWideLightbox)

                        if showRollDetails {
                            VStack(spacing: 8) {
                                TextField("Name this roll", text: $rollTitle)
                                TextField("Add one line about these days", text: $rollNote)
                            }
                            .pocketFont(12)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(
                                CameraTheme.cameraWell,
                                in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                                    .stroke(CameraTheme.line, lineWidth: 0.75)
                            }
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
                            .padding(16)
                            .background(
                                CameraTheme.cameraWell,
                                in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                    .stroke(CameraTheme.line, lineWidth: 0.75)
                            }
                            .padding(.top, 12)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .frame(maxWidth: isWideLightbox ? .infinity : 720)
                    .frame(maxWidth: .infinity)
                }

                if isWideLightbox, let active = entries.first(where: { $0.id == focusedEntryID }) ?? entries.first {
                    wideLightboxInspector(for: active)
                }
            }
        }
        .onChange(of: isSelecting) { _, selecting in
            if !selecting { resetDragSelection() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            rollActionBar
        }
        .pocketEdgeSwipeDismiss { dismiss() }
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
                        Text("Creating your Day Reel…")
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
        .background { AurelAmbientBackground(intensity: 0.95) }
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
            ActivityShareSheet(items: payload.items, onComplete: { completed in
                for case let url as URL in payload.items where url.pathExtension == "pocketccdbackup" {
                    try? FileManager.default.removeItem(at: url)
                }
                sharePayload = nil
                if completed && isSelecting {
                    withAnimation(.easeOut(duration: 0.16)) {
                        isSelecting = false
                        selectedIDs.removeAll()
                    }
                }
            })
        }
        .fullScreenCover(item: $previewEntry) { entry in
            RollPhotoPreview(entries: entries, start: entry, store: store, archiveID: archive?.id)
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
                title: "FILM ROLL",
                message: backupStatus ?? "",
                isPresented: Binding(
                    get: { backupStatus != nil },
                    set: { if !$0 { backupStatus = nil } }
                )
            )
        }
        .overlay { batchDeleteOverlay }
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
                PocketActionRow(title: "Day Reel", symbol: "play.rectangle", isBusy: isBuildingDay) {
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
        .overlay(alignment: .bottom) {
            if let saveToast {
                Text(saveToast)
                    .pocketFont(11, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(CameraTheme.panel, in: Capsule())
                    .overlay { Capsule().stroke(CameraTheme.line, lineWidth: 0.75) }
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                    .padding(.bottom, 92)
                    .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { rollTopBar }
    }

    /// Pinned header bar so multi-select (`SELECT` / `ALL` / `CANCEL`) and
    /// `MORE` stay reachable without scrolling back to the top of a full roll.
    private var rollTopBar: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "xmark")
                        .pocketFont(13.5, weight: .bold)
                    Text("CLOSE")
                        .pocketFont(11, weight: .bold, design: .monospaced)
                        .tracking(1.1)
                }
                .foregroundStyle(CameraTheme.ink)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay { Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                .frame(minHeight: CameraTheme.hit)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 8)

            if !entries.isEmpty {
                if isSelecting {
                    let allSelected = selectedIDs.count == entries.count
                    Button {
                        if allSelected {
                            selectedIDs.removeAll()
                        } else {
                            selectedIDs = Set(entries.map(\.id))
                        }
                    } label: {
                        Text(LocalizedStringKey(allSelected ? "NONE" : "ALL"))
                            .pocketFont(11.5, weight: .semibold)
                            .foregroundStyle(CameraTheme.accent)
                            .padding(.horizontal, 13)
                            .frame(height: 36)
                            .background(CameraTheme.accent.opacity(0.14), in: Capsule())
                            .frame(minHeight: CameraTheme.hit)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        if isSelecting {
                            isSelecting = false
                            selectedIDs.removeAll()
                        } else {
                            isSelecting = true
                        }
                    }
                } label: {
                    Text(LocalizedStringKey(isSelecting ? "CANCEL" : "SELECT"))
                        .pocketFont(11.5, weight: .semibold)
                        .foregroundStyle(isSelecting ? CameraTheme.ink : CameraTheme.ink.opacity(0.88))
                        .padding(.horizontal, 13)
                        .frame(height: 36)
                        .background(Color.white.opacity(isSelecting ? 0.14 : 0.08), in: Capsule())
                        .frame(minHeight: CameraTheme.hit)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelecting ? "Cancel selection" : "Select photos")
            }

            if !isSelecting {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { showActions = true }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "ellipsis")
                            .pocketFont(12, weight: .bold)
                        Text("MORE")
                            .pocketFont(11.5, weight: .semibold)
                    }
                    .foregroundStyle(CameraTheme.ink.opacity(0.88))
                    .padding(.horizontal, 13)
                    .frame(height: 36)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .frame(minHeight: CameraTheme.hit)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("More roll actions")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) { Rectangle().fill(CameraTheme.line).frame(height: 0.5) }
    }

    private func rollActionButton(_ title: LocalizedStringResource, busy: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if busy {
                    ProgressView().controlSize(.mini).tint(CameraTheme.ink)
                } else {
                    Text(title)
                        .pocketFont(12.5, weight: .semibold)
                        .foregroundStyle(CameraTheme.ink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: CameraTheme.control + 4)
            .background(
                CameraTheme.cameraWell,
                in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.09), lineWidth: 0.75)
            }
            .contentShape(RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous))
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
            if isSelecting {
                HStack(alignment: .center, spacing: 10) {
                    Text(selectedIDs.isEmpty
                        ? String(localized: "TAP PHOTOS TO SELECT")
                        : String(localized: "\(selectedIDs.count) SELECTED"))
                        .pocketFont(8, weight: .bold, design: .monospaced)
                        .tracking(1.4)
                        .foregroundStyle(selectedIDs.isEmpty ? CameraTheme.muted : CameraTheme.accent)
                    Spacer(minLength: 8)
                }
                .padding(.top, 4)

                HStack(spacing: 8) {
                    Button {
                        saveSelectedToPhotos()
                    } label: {
                        HStack(spacing: 6) {
                            if isSavingSelected {
                                ProgressView().controlSize(.mini).tint(.black)
                            } else {
                                Image(systemName: "square.and.arrow.down")
                                    .pocketFont(12, weight: .bold)
                            }
                            Text("SAVE TO PHOTOS")
                                .pocketFont(13, weight: .semibold)
                                .lineLimit(1)
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: CameraTheme.control + 6)
                        .background(
                            selectedIDs.isEmpty ? CameraTheme.muted.opacity(0.45) : CameraTheme.accent,
                            in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedIDs.isEmpty || isSavingSelected)

                    Button {
                        shareSelectedPhotos()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .pocketFont(12, weight: .bold)
                            Text("SHARE")
                                .pocketFont(13, weight: .semibold)
                                .lineLimit(1)
                        }
                        .foregroundStyle(selectedIDs.isEmpty ? CameraTheme.muted.opacity(0.55) : CameraTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: CameraTheme.control + 6)
                        .background(
                            CameraTheme.cameraWell,
                            in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                                .stroke(
                                    selectedIDs.isEmpty ? CameraTheme.line.opacity(0.5) : Color.white.opacity(0.18),
                                    lineWidth: 0.75
                                )
                        }
                        .contentShape(RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedIDs.isEmpty || isSavingSelected)

                    Button {
                        showBatchDeleteConfirm = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "trash")
                                .pocketFont(12.5, weight: .semibold)
                            Text("DELETE")
                                .pocketFont(12.5, weight: .semibold)
                                .lineLimit(1)
                        }
                        .foregroundStyle(selectedIDs.isEmpty ? CameraTheme.muted.opacity(0.45) : CameraTheme.record)
                        .padding(.horizontal, 14)
                        .frame(minHeight: CameraTheme.control + 6)
                        .background(
                            selectedIDs.isEmpty ? CameraTheme.cameraWell : CameraTheme.record.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                                .stroke(
                                    selectedIDs.isEmpty ? CameraTheme.line.opacity(0.5) : CameraTheme.record.opacity(0.45),
                                    lineWidth: 0.75
                                )
                        }
                        .contentShape(RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedIDs.isEmpty || isSavingSelected)
                }
            } else {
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
        }
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(CameraTheme.line).frame(height: 0.5)
        }
    }

    private func wideLightboxInspector(for entry: RollEntry) -> some View {
        let look = CCDLook(rawValue: entry.cameraRawValue)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(look?.badgeCode ?? entry.cameraRawValue)
                    .pocketHUDFont(12, weight: .bold, design: .monospaced)
                    .tracking(1.2)
                    .foregroundStyle(CameraTheme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(CameraTheme.accent.opacity(0.16), in: Capsule())
                Spacer()
                Text(entry.createdAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                    .pocketFont(11, weight: .medium, design: .monospaced)
                    .foregroundStyle(CameraTheme.muted)
            }

            RollThumbnailView(url: store.thumbnailURL(for: entry), maxPixel: 1400)
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onTapGesture { previewEntry = entry }

            Button {
                previewEntry = entry
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.hasCleanNegative(for: entry) ? "camera.filters" : "arrow.up.left.and.arrow.down.right")
                        .pocketFont(12.5, weight: .bold)
                    Text(LocalizedStringKey(store.hasCleanNegative(for: entry) ? "RE-DEVELOP" : "PREVIEW"))
                        .pocketFont(12.5, weight: .semibold)
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(CameraTheme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(width: 310)
        .frame(maxHeight: .infinity)
        .background(CameraTheme.panel.opacity(0.88))
        .overlay(alignment: .leading) {
            Rectangle().fill(CameraTheme.line).frame(width: 0.5)
        }
    }

    private func rollGrid(isWideLightbox: Bool = false) -> some View {
        let frames = entries
        let activeFocusedID = focusedEntryID ?? frames.first?.id
        // Adaptive columns so a Duo-width roll does not stay three huge tiles
        // across 1500 pt.
        let columns = [GridItem(.adaptive(minimum: 110), spacing: 6)]
        // A recovered index can legitimately hold more frames than the
        // configured roll size. Clamp instead of building a reversed Range,
        // which traps at runtime (`20 ..< 12`).
        let emptySlots = max(store.capacity - frames.count, 0)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(frames) { entry in
                let isSelected = selectedIDs.contains(entry.id)
                let isFocused = isWideLightbox && !isSelecting && activeFocusedID == entry.id
                RollThumbnailView(url: store.thumbnailURL(for: entry), maxPixel: 720)
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .background(CameraTheme.cameraWell)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        if isSelecting {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isSelected ? CameraTheme.accent : Color.white.opacity(0.25),
                                        lineWidth: isSelected ? 2 : 0.75)
                        } else if isFocused {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(CameraTheme.accent, lineWidth: 2)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if isSelecting {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? CameraTheme.accent : Color.black.opacity(0.55))
                                    .frame(width: 22, height: 22)
                                    .overlay {
                                        Circle().stroke(isSelected ? CameraTheme.accent : Color.white.opacity(0.75), lineWidth: 1)
                                    }
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundStyle(.black)
                                }
                            }
                            .padding(6)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .background {
                        if isSelecting {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: RollTileFrameKey.self,
                                    value: [entry.id: proxy.frame(in: .named("PocketRollGridSpace"))]
                                )
                            }
                        }
                    }
                    .onTapGesture {
                        if isSelecting {
                            if isSelected {
                                selectedIDs.remove(entry.id)
                            } else {
                                selectedIDs.insert(entry.id)
                            }
                            UISelectionFeedbackGenerator().selectionChanged()
                        } else if isWideLightbox && activeFocusedID != entry.id {
                            withAnimation(.easeOut(duration: 0.14)) {
                                focusedEntryID = entry.id
                            }
                            UISelectionFeedbackGenerator().selectionChanged()
                        } else {
                            previewEntry = entry
                        }
                    }
            }
            // Every remaining slot is drawn, so a short roll reads as a contact
            // sheet with room left rather than a half-empty page.
            ForEach(0..<emptySlots, id: \.self) { slot in
                Color.clear
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .overlay {
                        if slot == 0 {
                            VStack(spacing: 6) {
                                Text("+")
                                    .pocketFont(16, weight: .light, design: .monospaced)
                                Text("\(emptySlots) MORE")
                                    .pocketFont(7, weight: .bold, design: .monospaced)
                                    .tracking(1.2)
                            }
                            .foregroundStyle(CameraTheme.muted.opacity(0.65))
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(CameraTheme.line.opacity(slot == 0 ? 1 : 0.55))
                    }
            }
        }
        .coordinateSpace(name: "PocketRollGridSpace")
        .onPreferenceChange(RollTileFrameKey.self) { tileFrames = $0 }
        .overlay {
            if isSelecting && !frames.isEmpty {
                HorizontalSwipeSelectOverlay(
                    onTap: { point in
                        guard let idx = hitTestTileIndex(at: point, in: frames) else { return }
                        let id = frames[idx].id
                        if selectedIDs.contains(id) {
                            selectedIDs.remove(id)
                        } else {
                            selectedIDs.insert(id)
                        }
                        UISelectionFeedbackGenerator().selectionChanged()
                    },
                    onBegan: { startPoint in
                        guard let anchorIdx = hitTestTileIndex(at: startPoint, in: frames) else { return }
                        dragAnchorIndex = anchorIdx
                        dragLastIndex = anchorIdx
                        dragBaseSelection = selectedIDs
                        dragTargetSelect = !selectedIDs.contains(frames[anchorIdx].id)
                        selectedIDs = PocketRollSelectionMath.applyRange(
                            base: dragBaseSelection,
                            orderedIDs: frames.map(\.id),
                            anchor: anchorIdx,
                            current: anchorIdx,
                            select: dragTargetSelect
                        )
                        UISelectionFeedbackGenerator().selectionChanged()
                    },
                    onChanged: { point in
                        guard let anchor = dragAnchorIndex,
                              let current = hitTestTileIndex(at: point, in: frames),
                              current != dragLastIndex else { return }
                        dragLastIndex = current
                        selectedIDs = PocketRollSelectionMath.applyRange(
                            base: dragBaseSelection,
                            orderedIDs: frames.map(\.id),
                            anchor: anchor,
                            current: current,
                            select: dragTargetSelect
                        )
                        UISelectionFeedbackGenerator().selectionChanged()
                    },
                    onEnded: {
                        resetDragSelection()
                    }
                )
            }
        }
    }

    private func resetDragSelection() {
        dragAnchorIndex = nil
        dragLastIndex = nil
    }

    private func hitTestTileIndex(at point: CGPoint, in frames: [RollEntry]) -> Int? {
        for (index, entry) in frames.enumerated() {
            if let rect = tileFrames[entry.id], rect.insetBy(dx: -4, dy: -4).contains(point) {
                return index
            }
        }
        return nil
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
                    // Streaming import: the store reads one photo at a time
                    // instead of materializing the whole backup in memory.
                    let count = try await store.importBackup(from: url)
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

    private var batchDeleteOverlay: some View {
        PocketSheet("DELETE PHOTOS", isPresented: $showBatchDeleteConfirm) {
            PocketActionRow(
                title: "Delete \(selectedIDs.count) photos",
                symbol: "trash",
                destructive: true
            ) {
                showBatchDeleteConfirm = false
                deleteSelectedPhotos()
            }
            PocketSheetDivider()
            PocketActionRow(title: "Cancel", symbol: "xmark") {
                showBatchDeleteConfirm = false
            }
        }
    }

    private func deleteSelectedPhotos() {
        let targets = selectedIDs
        guard !targets.isEmpty else { return }
        let removed = store.deleteEntries(targets, in: archive?.id)
        withAnimation(.easeOut(duration: 0.16)) {
            isSelecting = false
            selectedIDs.removeAll()
        }
        guard removed > 0 else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let message = removed == 1
            ? String(localized: "Deleted 1 photo")
            : String(localized: "Deleted \(removed) photos")
        withAnimation(.easeOut(duration: 0.16)) { saveToast = message }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if saveToast == message {
                withAnimation(.easeOut(duration: 0.2)) { saveToast = nil }
            }
        }
    }

    private func shareSelectedPhotos() {
        let targets = entries.filter { selectedIDs.contains($0.id) }
        let fm = FileManager.default
        let shareDir = fm.temporaryDirectory.appendingPathComponent("AurelShare", isDirectory: true)
        try? fm.createDirectory(at: shareDir, withIntermediateDirectories: true)
        var usedNames = Set<String>()
        var urls: [URL] = []
        for entry in targets {
            let sourceURL = store.thumbnailURL(for: entry)
            guard fm.fileExists(atPath: sourceURL.path) else { continue }
            let look = CCDLook(rawValue: entry.cameraRawValue)
            var name = PhotoExportNaming.filename(date: entry.createdAt, look: look, fileExtension: "jpg")
            if usedNames.contains(name) {
                var idx = 2
                let base = (name as NSString).deletingPathExtension
                repeat {
                    name = "\(base)_\(idx).jpg"
                    idx += 1
                } while usedNames.contains(name)
            }
            usedNames.insert(name)
            let destURL = shareDir.appendingPathComponent(name)
            try? fm.removeItem(at: destURL)
            if (try? fm.copyItem(at: sourceURL, to: destURL)) != nil {
                urls.append(destURL)
            } else {
                urls.append(sourceURL)
            }
        }
        guard !urls.isEmpty else { return }
        sharePayload = RollSharePayload(items: urls)
    }

    private func saveSelectedToPhotos() {
        guard !isSavingSelected else { return }
        let targets = entries.filter { selectedIDs.contains($0.id) }
        guard !targets.isEmpty else { return }
        isSavingSelected = true
        let items = targets.map { (entry: $0, url: store.thumbnailURL(for: $0)) }
        Task { @MainActor in
            var savedCount = 0
            for item in items {
                let image = await Task.detached(priority: .userInitiated) {
                    UIImage(contentsOfFile: item.url.path)
                }.value
                let look = CCDLook(rawValue: item.entry.cameraRawValue)
                if let image,
                   await CameraController.saveToLibrary(image, capturedAt: item.entry.createdAt, metadata: item.entry.metadata, look: look) {
                    savedCount += 1
                }
            }
            isSavingSelected = false
            withAnimation(.easeOut(duration: 0.16)) {
                isSelecting = false
                selectedIDs.removeAll()
            }
            let photoWord = items.count == 1
                ? String(localized: "photo")
                : String(localized: "photos")
            let message = savedCount == items.count
                ? String(localized: "Saved \(savedCount) \(photoWord) to Photos")
                : String(localized: "Saved \(savedCount) of \(items.count) \(photoWord)")
            withAnimation(.easeOut(duration: 0.16)) { saveToast = message }
            try? await Task.sleep(for: .seconds(2))
            if saveToast == message {
                withAnimation(.easeOut(duration: 0.2)) { saveToast = nil }
            }
        }
    }
}

private struct RollTileFrameKey: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]
    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Transparent UIKit pan recognizer that only begins on horizontal swipes,
/// leaving vertical touches untouched for native `UIScrollView` scrolling and taps.
private struct HorizontalSwipeSelectOverlay: UIViewRepresentable {
    let onTap: (CGPoint) -> Void
    let onBegan: (CGPoint) -> Void
    let onChanged: (CGPoint) -> Void
    let onEnded: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap, onBegan: onBegan, onChanged: onChanged, onEnded: onEnded)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.delegate = context.coordinator
        pan.cancelsTouchesInView = false
        view.addGestureRecognizer(pan)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onTap = onTap
        context.coordinator.onBegan = onBegan
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onTap: (CGPoint) -> Void
        var onBegan: (CGPoint) -> Void
        var onChanged: (CGPoint) -> Void
        var onEnded: () -> Void

        init(onTap: @escaping (CGPoint) -> Void,
             onBegan: @escaping (CGPoint) -> Void,
             onChanged: @escaping (CGPoint) -> Void,
             onEnded: @escaping () -> Void) {
            self.onTap = onTap
            self.onBegan = onBegan
            self.onChanged = onChanged
            self.onEnded = onEnded
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.25
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // Do not compete with vertical scrolling once we've decided this is a horizontal swipe.
            !(otherGestureRecognizer is UIPanGestureRecognizer)
        }

        @objc func handleTap(_ tap: UITapGestureRecognizer) {
            onTap(tap.location(in: tap.view))
        }

        @objc func handlePan(_ pan: UIPanGestureRecognizer) {
            let point = pan.location(in: pan.view)
            switch pan.state {
            case .began:
                onBegan(point)
            case .changed:
                onChanged(point)
            case .ended, .cancelled, .failed:
                onEnded()
            default:
                break
            }
        }
    }
}

enum PocketRollSelectionMath {
    /// Applies a contiguous drag-selection range `[anchor ... current]` on top of
    /// the selection state captured when the drag started.
    static func applyRange(
        base: Set<UUID>,
        orderedIDs: [UUID],
        anchor: Int,
        current: Int,
        select: Bool
    ) -> Set<UUID> {
        guard !orderedIDs.isEmpty else { return base }
        let lower = max(0, min(anchor, current))
        let upper = min(orderedIDs.count - 1, max(anchor, current))
        guard lower <= upper else { return base }
        var result = base
        for index in lower...upper {
            if select {
                result.insert(orderedIDs[index])
            } else {
                result.remove(orderedIDs[index])
            }
        }
        return result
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
        .accessibilityLabel("Five photo Film Roll")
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
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(CameraTheme.paper, lineWidth: 2.5)
            }
            .overlay(alignment: .bottomLeading) {
                Text(number, format: .number)
                    .font(.caption2.monospacedDigit().bold())
                    .foregroundStyle(CameraTheme.paperInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(CameraTheme.paper.opacity(0.9), in: Capsule())
                    .padding(6)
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

struct RollImageExportPreview: View {
    let export: RollImageExport
    @Environment(\.dismiss) private var dismiss
    @State private var sharePayload: RollSharePayload?
    @State private var isSaving = false
    @State private var saveMessage: String?

    var body: some View {
        ZoomableImage(image: export.image, onSwipeDownDismiss: { dismiss() })
            .background(Color.black.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) {
                PocketDismissBar(label: "CLOSE")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 8) {
                    PocketButton(title: isSaving ? "SAVING…" : "SAVE IMAGE", filled: true) {
                        saveImage()
                    }
                    .disabled(isSaving)
                    PocketButton(title: "SHARE", filled: false) {
                        let item: Any = ShareFileExporter.writeJPEG(export.image, suffix: "Roll") ?? export.image
                        sharePayload = RollSharePayload(items: [item])
                    }
                }
                .padding(12)
                .background(CameraTheme.background.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
            }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items, onComplete: { _ in sharePayload = nil })
        }
        .overlay {
            PocketAlert(
                title: "AUREL",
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
                let now = Date()
                let encoded = await Task.detached(priority: .userInitiated) { [image = export.image] in
                    CameraController.encodedPhoto(
                        image, capturedAt: now, location: nil,
                        exifData: nil, tiffData: nil, sourceGpsData: nil
                    )
                }.value
                try await PHPhotoLibrary.shared().performChanges {
                    if let encoded {
                        let request = PHAssetCreationRequest.forAsset()
                        request.creationDate = now
                        let options = PHAssetResourceCreationOptions()
                        options.uniformTypeIdentifier = encoded.type.identifier
                        options.originalFilename = PhotoExportNaming.filename(
                            date: now,
                            suffix: "Roll",
                            fileExtension: encoded.type == .heic ? "heic" : "jpg"
                        )
                        request.addResource(with: .photo, data: encoded.data, options: options)
                    } else {
                        PHAssetChangeRequest.creationRequestForAsset(from: export.image)
                    }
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
        VideoPlayer(player: player)
            .safeAreaInset(edge: .top, spacing: 0) {
                PocketDismissBar(label: "CLOSE")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 8) {
                    PocketButton(title: isSaving ? "SAVING…" : "SAVE VIDEO", filled: true, action: saveVideo)
                        .disabled(isSaving)
                    PocketButton(title: "SHARE", filled: false) {
                        sharePayload = RollSharePayload(items: [export.url])
                    }
                }
                .padding(12)
                .background(CameraTheme.background.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
            }
            .onAppear { player.play() }
            .onDisappear { player.pause() }
            .background(Color.black.ignoresSafeArea())
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items, onComplete: { _ in sharePayload = nil })
        }
        .overlay {
            PocketAlert(
                title: "AUREL",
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

