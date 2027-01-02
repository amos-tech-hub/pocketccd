import AVKit
import SwiftUI

struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    var maximumZoom: CGFloat = 6
    var shouldResetZoom: Bool = false
    var onZoomIn: (() -> Void)? = nil
    var onSwipeDownDismiss: (() -> Void)? = nil
    var onComparePressChanged: ((Bool) -> Void)? = nil

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = ZoomableScrollView()
        scroll.delegate = context.coordinator
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = maximumZoom
        scroll.bouncesZoom = true
        scroll.alwaysBounceHorizontal = false
        scroll.alwaysBounceVertical = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.backgroundColor = .clear
        scroll.contentInsetAdjustmentBehavior = .never

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        scroll.addSubview(imageView)
        scroll.imageView = imageView
        context.coordinator.scrollView = scroll
        context.coordinator.imageView = imageView
        context.coordinator.onZoomIn = onZoomIn
        context.coordinator.onSwipeDownDismiss = onSwipeDownDismiss
        context.coordinator.onComparePressChanged = onComparePressChanged

        let doubleTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleDoubleTap(_:))
        )
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)

        let dismissPan = UIPanGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleDismissPan(_:))
        )
        dismissPan.delegate = context.coordinator
        scroll.addGestureRecognizer(dismissPan)

        let comparePress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleComparePress(_:))
        )
        comparePress.minimumPressDuration = 0.14
        comparePress.allowableMovement = 32
        comparePress.cancelsTouchesInView = false
        scroll.addGestureRecognizer(comparePress)
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        context.coordinator.onZoomIn = onZoomIn
        context.coordinator.onSwipeDownDismiss = onSwipeDownDismiss
        context.coordinator.onComparePressChanged = onComparePressChanged
        if context.coordinator.imageView?.image !== image {
            context.coordinator.imageView?.image = image
            scroll.setNeedsLayout()
        }
        if shouldResetZoom, scroll.zoomScale > scroll.minimumZoomScale + 0.01 {
            scroll.setZoomScale(scroll.minimumZoomScale, animated: false)
            (scroll as? ZoomableScrollView)?.centerImageView()
            context.coordinator.didNotifyZoomIn = false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        weak var scrollView: UIScrollView?
        weak var imageView: UIImageView?
        var onZoomIn: (() -> Void)?
        var onSwipeDownDismiss: (() -> Void)?
        var onComparePressChanged: ((Bool) -> Void)?
        var didNotifyZoomIn = false

        @objc func handleComparePress(_ gesture: UILongPressGestureRecognizer) {
            guard let onComparePressChanged else { return }
            switch gesture.state {
            case .began:
                onComparePressChanged(true)
            case .ended, .cancelled, .failed:
                onComparePressChanged(false)
            default:
                break
            }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard onSwipeDownDismiss != nil,
                  let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let scroll = scrollView,
                  scroll.zoomScale <= scroll.minimumZoomScale + 0.02 else { return false }
            let v = pan.velocity(in: scroll)
            return v.y > 0 && v.y > abs(v.x) * 1.25
        }

        @objc func handleDismissPan(_ pan: UIPanGestureRecognizer) {
            guard let scroll = scrollView, let imageView else { return }
            let translation = pan.translation(in: scroll)
            let velocity = pan.velocity(in: scroll)
            switch pan.state {
            case .changed:
                let dy = max(0, translation.y)
                let progress = min(dy / 260, 1)
                let scale = 1 - progress * 0.14
                imageView.transform = CGAffineTransform(translationX: translation.x * 0.35, y: dy)
                    .scaledBy(x: scale, y: scale)
                scroll.alpha = 1 - progress * 0.45
            case .ended, .cancelled, .failed:
                if pan.state == .ended && (translation.y > 85 || velocity.y > 650) {
                    onSwipeDownDismiss?()
                } else {
                    UIView.animate(withDuration: 0.22, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0.4) {
                        imageView.transform = .identity
                        scroll.alpha = 1
                    }
                }
            default:
                break
            }
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? ZoomableScrollView)?.centerImageView()
            if scrollView.zoomScale > 1.5, !didNotifyZoomIn {
                didNotifyZoomIn = true
                onZoomIn?()
            } else if scrollView.zoomScale <= scrollView.minimumZoomScale + 0.01 {
                didNotifyZoomIn = false
            }
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scroll = gesture.view as? UIScrollView, let imageView else { return }
            if scroll.zoomScale > scroll.minimumZoomScale + 0.01 {
                scroll.setZoomScale(scroll.minimumZoomScale, animated: true)
                return
            }
            let targetScale = min(scroll.maximumZoomScale, 2.5)
            let point = gesture.location(in: imageView)
            let width = scroll.bounds.width / targetScale
            let height = scroll.bounds.height / targetScale
            let rect = CGRect(
                x: point.x - width / 2,
                y: point.y - height / 2,
                width: width,
                height: height
            )
            scroll.zoom(to: rect, animated: true)
        }
    }
}

/// Dedicated pre-decoded cache for full-screen roll preview pages so swiping
/// left/right never blocks the main thread on JPEG decompression or re-decodes
/// recently viewed neighbours.
private enum RollPreviewImageCache {
    static let maxPixel: CGFloat = 1600

    private final class Storage: @unchecked Sendable {
        let cache: NSCache<NSString, UIImage>
        private var memoryObserver: NSObjectProtocol?

        init() {
            let cache = NSCache<NSString, UIImage>()
            cache.countLimit = 12
            cache.totalCostLimit = 96 * 1024 * 1024
            self.cache = cache
            memoryObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.cache.removeAllObjects()
            }
        }

        deinit {
            if let memoryObserver { NotificationCenter.default.removeObserver(memoryObserver) }
        }
    }

    private static let storage = Storage()

    static func cached(url: URL) -> UIImage? {
        storage.cache.object(forKey: url.lastPathComponent as NSString)
    }

    static func decode(url: URL) -> UIImage? {
        let key = url.lastPathComponent as NSString
        if let hit = storage.cache.object(forKey: key) { return hit }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let raw = UIImage(cgImage: cg)
        let prepared = raw.preparingForDisplay() ?? raw
        let cost = cg.bytesPerRow * cg.height
        storage.cache.setObject(prepared, forKey: key, cost: cost)
        return prepared
    }
}

/// Full-screen view of one frame in the roll. A paged TabView gives the swipe
/// its own tracking and settle animation instead of swapping the image on a
/// gesture end.
struct RollPhotoPreview: View {
    let store: RollStore
    let archiveID: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var items: [RollEntry]
    @State private var selectedID: UUID
    @State private var sharePayload: RollSharePayload?
    @State private var note: String?
    @State private var noteTask: Task<Void, Never>?
    @State private var prefetchTask: Task<Void, Never>?
    @State private var isSaving = false
    @State private var savedIDs: Set<UUID> = []
    @State private var showDeleteConfirm = false
    @State private var showLookPicker = false
    @State private var showUpgrade = false
    @State private var isRedeveloping = false
    @State private var redevelopedByID: [UUID: (look: CCDLook, image: UIImage)] = [:]
    @State private var purchaseStore = PurchaseStore.shared

    init(entries: [RollEntry], start: RollEntry, store: RollStore, archiveID: UUID? = nil) {
        self.store = store
        self.archiveID = archiveID
        _items = State(initialValue: entries)
        _selectedID = State(initialValue: start.id)
    }

    private var currentIndex: Int {
        items.firstIndex(where: { $0.id == selectedID }) ?? 0
    }

    private var currentEntry: RollEntry? {
        guard !items.isEmpty else { return nil }
        return items[currentIndex]
    }

    var body: some View {
        ZStack {
            CameraTheme.background.ignoresSafeArea()
            if currentEntry != nil {
                TabView(selection: $selectedID) {
                    ForEach(items) { item in
                        RollPreviewPage(
                            url: store.thumbnailURL(for: item),
                            liveVideoURL: store.liveVideoURL(for: item),
                            lookBadge: CCDLook(rawValue: item.cameraRawValue)?.badgeCode ?? item.cameraRawValue,
                            isCurrent: item.id == selectedID,
                            overrideImage: redevelopedByID[item.id]?.image,
                            onDismiss: { dismiss() }
                        )
                        .equatable()
                        .tag(item.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .overlay {
                    if isRedeveloping {
                        ProgressView()
                            .controlSize(.regular)
                            .tint(CameraTheme.accent)
                            .padding(18)
                            .background(CameraTheme.panel.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let entry = currentEntry {
                HStack(spacing: 6) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .pocketFont(16, weight: .semibold)
                            .foregroundStyle(CameraTheme.ink)
                            .frame(width: 42, height: 42)
                            .background(Color.white.opacity(0.10), in: Circle())
                            .overlay { Circle().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                            .frame(width: CameraTheme.hit, height: CameraTheme.hit)
                            .contentShape(Circle())
                    }
                    Spacer(minLength: 4)
                    VStack(spacing: 2) {
                        let originalBadge = CCDLook(rawValue: entry.cameraRawValue)?.badgeCode ?? entry.cameraRawValue
                        let activeTitle = redevelopedByID[entry.id].map { "\($0.look.badgeCode)  \(min(currentIndex + 1, items.count))/\(items.count)" }
                            ?? "\(originalBadge)  \(min(currentIndex + 1, items.count))/\(items.count)"
                        Text(verbatim: activeTitle)
                            .foregroundStyle(redevelopedByID[entry.id] != nil ? CameraTheme.accent : CameraTheme.ink)
                        Text(entry.createdAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute()))
                            .foregroundStyle(CameraTheme.muted)
                    }
                    .pocketFont(9, weight: .bold, design: .monospaced)
                    .tracking(1)
                    Spacer(minLength: 4)
                    if redevelopedByID[entry.id] != nil {
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                redevelopedByID.removeValue(forKey: entry.id)
                                savedIDs.remove(entry.id)
                            }
                            showNote(String(localized: "Restored original"))
                        } label: {
                            Text("REVERT")
                                .pocketFont(10.5, weight: .semibold)
                                .foregroundStyle(CameraTheme.ink)
                                .padding(.horizontal, 11)
                                .frame(height: 36)
                                .background(Color.white.opacity(0.10), in: Capsule())
                                .overlay { Capsule().stroke(Color.white.opacity(0.12), lineWidth: 0.6) }
                        }
                    }
                    if store.hasCleanNegative(for: entry) {
                        Button {
                            showLookPicker = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "camera.filters")
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text("RE-DEVELOP")
                                    .pocketFont(11, weight: .semibold)
                            }
                            .foregroundStyle(CameraTheme.accent)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(CameraTheme.accent.opacity(0.15), in: Capsule())
                            .overlay { Capsule().stroke(CameraTheme.accent.opacity(0.45), lineWidth: 0.75) }
                        }
                        .disabled(isRedeveloping)
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .background(CameraTheme.panel.ignoresSafeArea(edges: .top))
                .overlay(alignment: .bottom) { Rectangle().fill(CameraTheme.line).frame(height: 0.5) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let entry = currentEntry {
                let isSaved = savedIDs.contains(entry.id)
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Button { save(entry) } label: {
                            HStack(spacing: 6) {
                                if isSaving {
                                    ProgressView().controlSize(.mini).tint(.black)
                                } else {
                                    Image(systemName: isSaved ? "checkmark" : "square.and.arrow.down")
                                        .pocketFont(12.5, weight: .semibold)
                                }
                                Text(LocalizedStringKey(isSaved ? "SAVED TO PHOTOS" : "SAVE TO PHOTOS"))
                                    .pocketFont(13.5, weight: .semibold)
                            }
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(
                                CameraTheme.accent,
                                in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(isSaving)

                        Button { share(entry) } label: {
                            Image(systemName: "square.and.arrow.up")
                                .pocketFont(15, weight: .semibold)
                                .foregroundStyle(CameraTheme.ink)
                                .frame(width: 48, height: 48)
                                .background(
                                    CameraTheme.cameraWell,
                                    in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                        .stroke(Color.white.opacity(0.09), lineWidth: 0.75)
                                }
                                .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Share photo")

                        Button {
                            withAnimation(.easeOut(duration: 0.16)) { showDeleteConfirm = true }
                        } label: {
                            Image(systemName: "trash")
                                .pocketFont(15, weight: .semibold)
                                .foregroundStyle(CameraTheme.record)
                                .frame(width: 48, height: 48)
                                .background(
                                    CameraTheme.record.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                                        .stroke(CameraTheme.record.opacity(0.35), lineWidth: 0.75)
                                }
                                .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete photo")
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 14)
                }
                .background(CameraTheme.panel.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 0.5) }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { prefetchNeighbours(around: currentIndex) }
        .onChange(of: selectedID) { _, _ in prefetchNeighbours(around: currentIndex) }
        .onDisappear { prefetchTask?.cancel() }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items, onComplete: { _ in sharePayload = nil })
        }
        .fullScreenCover(isPresented: $showLookPicker) {
            if let entry = currentEntry {
                let currentLook = redevelopedByID[entry.id]?.look
                    ?? CCDLook(rawValue: entry.cameraRawValue)
                    ?? .amber
                LookSelector(
                    selection: Binding(
                        get: { currentLook },
                        set: { newLook in
                            showLookPicker = false
                            redevelop(entry, with: newLook)
                        }
                    ),
                    isFullUnlocked: purchaseStore.isFullUnlocked,
                    onLockedLook: {
                        showLookPicker = false
                        showUpgrade = true
                    },
                    onDismiss: { showLookPicker = false }
                )
            }
        }
        .fullScreenCover(isPresented: $showUpgrade) {
            UpgradeView(store: purchaseStore, source: .roll)
        }
        .overlay {
            PocketSheet("DELETE PHOTO?", isPresented: $showDeleteConfirm) {
                Text("This removes the photo from the roll on this iPhone.")
                    .pocketFont(11)
                    .foregroundStyle(CameraTheme.muted)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                PocketSheetDivider()
                PocketActionRow(title: "Delete photo", symbol: "trash", destructive: true) {
                    showDeleteConfirm = false
                    deleteCurrent()
                }
                PocketSheetDivider()
                PocketActionRow(title: "Cancel", symbol: "xmark") {
                    showDeleteConfirm = false
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let note {
                Text(note)
                    .pocketFont(11, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(CameraTheme.panel, in: Capsule())
                    .overlay { Capsule().stroke(CameraTheme.line, lineWidth: 0.75) }
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                    .padding(.bottom, 84)
            }
        }
    }

    private func fullImage(for entry: RollEntry) -> UIImage? {
        UIImage(contentsOfFile: store.thumbnailURL(for: entry).path)
    }

    private func activeImage(for entry: RollEntry) -> UIImage? {
        redevelopedByID[entry.id]?.image ?? fullImage(for: entry)
    }

    private func redevelop(_ entry: RollEntry, with look: CCDLook) {
        // Always re-develop from the clean ungraded active-roll negative so we never
        // double-filter an already-graded JPEG, and preserve original aspect ratio,
        // optical lens (XPan / Anamorphic / f/1.4 Bokeh / Helios 58mm / Fisheye),
        // face skin protection, flash scaling, and Display P3 wide gamut.
        guard !isRedeveloping, let base = store.cleanNegative(for: entry) else { return }
        let existingSize = fullImage(for: entry)?.size ?? base.size
        let entryLens = entry.opticalLensRaw.flatMap(OpticalLens.init(rawValue:))
            ?? Self.inferredPanoramicLens(from: existingSize)
        let ratio = (entryLens != .standard && entryLens != .halfFrame)
            ? Self.inferredAspectRatio(from: base.size)
            : Self.inferredAspectRatio(from: existingSize)
        let baseConditions = entry.metadata?.imagingConditions ?? .init()
        let didFlash = Self.flashFired(inExifData: entry.metadata?.exif)
        isRedeveloping = true
        let entryID = entry.id
        Task.detached(priority: .userInitiated) {
            let faces = (look.faceSkinProtection > 0 && baseConditions.faceRects.isEmpty)
                ? FrameAnalyzer.detectNormalizedFaces(in: base, aspectRatio: ratio, focalCrop: 1)
                : []
            let baseRendered = look.render(
                base,
                dateStamp: false,
                aspectRatio: ratio,
                sensor: .current(),
                flash: didFlash ? 1 : 0,
                conditions: baseConditions.withFaceRects(faces),
                wideGamut: true
            ) ?? base
            let rendered = (entryLens != .standard && entryLens != .halfFrame)
                ? OpticalLensRenderer.applyCapture(to: baseRendered, lens: entryLens, context: CCDLook.sharedRenderContext)
                : baseRendered
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.18)) {
                    redevelopedByID[entryID] = (look, rendered)
                    savedIDs.remove(entryID)
                    isRedeveloping = false
                }
                showNote(String(localized: "Re-developed · \(look.badgeCode)"))
            }
        }
    }

    private static func inferredPanoramicLens(from size: CGSize) -> OpticalLens {
        guard size.width > 0, size.height > 0 else { return .standard }
        let aspect = size.width / size.height
        if abs(aspect - (65.0 / 24.0)) < 0.12 { return .xpan }
        if abs(aspect - 2.39) < 0.12 { return .anamorphic }
        return .standard
    }

    private static func flashFired(inExifData exifData: Data?) -> Bool {
        guard let exifData,
              let dict = try? PropertyListSerialization.propertyList(from: exifData, format: nil) as? [String: Any],
              let flashValue = dict[kCGImagePropertyExifFlash as String] as? Int else {
            return false
        }
        return (flashValue & 0x1) != 0
    }

    private static func inferredAspectRatio(from size: CGSize) -> CaptureAspectRatio {
        guard size.width > 0, size.height > 0 else { return .fourThree }
        let normalized = max(size.width, size.height) / min(size.width, size.height)
        let candidates: [(CaptureAspectRatio, CGFloat)] = [
            (.square, 1.0),
            (.fourFive, 1.25),
            (.fourThree, 4.0 / 3.0),
            (.threeTwo, 1.5),
            (.sixteenNine, 16.0 / 9.0),
        ]
        return candidates.min { abs($0.1 - normalized) < abs($1.1 - normalized) }?.0 ?? .fourThree
    }

    private func share(_ entry: RollEntry) {
        guard let image = activeImage(for: entry) else { return }
        let activeLook = redevelopedByID[entry.id]?.look ?? CCDLook(rawValue: entry.cameraRawValue)
        let item: Any = ShareFileExporter.writeJPEG(image, camera: activeLook, date: entry.createdAt) ?? image
        sharePayload = RollSharePayload(items: [item])
    }

    private func save(_ entry: RollEntry) {
        guard !isSaving, let image = activeImage(for: entry) else { return }
        let activeLook = redevelopedByID[entry.id]?.look ?? CCDLook(rawValue: entry.cameraRawValue)
        let liveURL = redevelopedByID[entry.id] == nil ? store.liveVideoURL(for: entry) : nil
        isSaving = true
        Task { @MainActor in
            let saved: Bool
            if let liveURL {
                saved = await CameraController.saveLivePhotoToLibrary(
                    image: image,
                    videoURL: liveURL,
                    capturedAt: entry.createdAt,
                    metadata: entry.metadata,
                    look: activeLook,
                    stillImageTime: entry.livePhotoStillTime ?? 0.45
                )
            } else {
                saved = await CameraController.saveToLibrary(
                    image,
                    capturedAt: entry.createdAt,
                    metadata: entry.metadata,
                    look: activeLook
                )
            }
            isSaving = false
            if saved { savedIDs.insert(entry.id) }
            showNote(saved ? String(localized: "Saved to Photos") : String(localized: "Couldn’t save"))
        }
    }

    private func prefetchNeighbours(around center: Int) {
        prefetchTask?.cancel()
        let offsets = [0, 1, -1, 2, -2]
        let urls: [URL] = offsets.compactMap { delta in
            let idx = center + delta
            guard items.indices.contains(idx) else { return nil }
            let url = store.thumbnailURL(for: items[idx])
            return RollPreviewImageCache.cached(url: url) == nil ? url : nil
        }
        guard !urls.isEmpty else { return }
        prefetchTask = Task.detached(priority: .userInitiated) {
            for url in urls {
                if Task.isCancelled { break }
                _ = RollPreviewImageCache.decode(url: url)
            }
        }
    }

    private func deleteCurrent() {
        guard let entry = currentEntry else { return }
        let oldIndex = currentIndex
        guard store.deleteEntry(entry, in: archiveID) else {
            showNote(String(localized: "Couldn’t delete photo"))
            return
        }
        items.removeAll { $0.id == entry.id }
        if items.isEmpty {
            dismiss()
        } else {
            let nextIndex = min(oldIndex, items.count - 1)
            selectedID = items[nextIndex].id
            showNote(String(localized: "Photo deleted"))
        }
    }

    private func showNote(_ message: String) {
        noteTask?.cancel()
        withAnimation(.easeOut(duration: 0.16)) { note = message }
        noteTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { note = nil }
        }
    }
}

/// Clean chromeless `AVPlayerLayer` view for inline Film Roll Live Photo playback.
private struct RollLiveVideoView: UIViewRepresentable {
    let player: AVPlayer

    final class PlayerContainerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }
}

/// One page of the roll preview. Downsampled on load: a full 12 MP decode is
/// ~48 MB per page and a paged view keeps neighbours alive.
private struct RollPreviewPage: View, Equatable {
    let url: URL
    var liveVideoURL: URL? = nil
    var lookBadge: String = ""
    let isCurrent: Bool
    var overrideImage: UIImage? = nil
    var onDismiss: (() -> Void)? = nil
    @State private var image: UIImage?
    @State private var isPreviewReady = false
    @State private var isOriginalLoaded = false
    @State private var fullLoadTask: Task<Void, Never>?
    @State private var livePlayer: AVPlayer?
    @State private var isPlayingLive = false
    @State private var liveEndObserver: NSObjectProtocol?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.url == rhs.url
            && lhs.liveVideoURL == rhs.liveVideoURL
            && lhs.isCurrent == rhs.isCurrent
            && lhs.overrideImage === rhs.overrideImage
    }

    init(
        url: URL,
        liveVideoURL: URL? = nil,
        lookBadge: String = "",
        isCurrent: Bool,
        overrideImage: UIImage? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.url = url
        self.liveVideoURL = liveVideoURL
        self.lookBadge = lookBadge
        self.isCurrent = isCurrent
        self.overrideImage = overrideImage
        self.onDismiss = onDismiss
        if let full = RollPreviewImageCache.cached(url: url) {
            _image = State(initialValue: full)
            _isPreviewReady = State(initialValue: true)
        } else if let thumb = RollThumbnailCache.cached(url: url, maxPixel: 720) {
            _image = State(initialValue: thumb)
            _isPreviewReady = State(initialValue: false)
        } else {
            _image = State(initialValue: nil)
            _isPreviewReady = State(initialValue: false)
        }
    }

    private var hasLiveVideo: Bool {
        liveVideoURL != nil && overrideImage == nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let displayed = overrideImage ?? image {
                ZoomableImage(
                    image: displayed,
                    maximumZoom: 5,
                    shouldResetZoom: !isCurrent,
                    onZoomIn: loadOriginalForZoom,
                    onSwipeDownDismiss: onDismiss,
                    onComparePressChanged: hasLiveVideo ? { pressing in
                        if pressing {
                            startLivePlayback()
                        } else {
                            stopLivePlayback()
                        }
                    } : nil
                )
                .padding(10)
                .overlay {
                    if isPlayingLive, let livePlayer {
                        RollLiveVideoView(player: livePlayer)
                            .padding(10)
                            .allowsHitTesting(false)
                            .transition(.opacity.animation(.easeInOut(duration: 0.16)))
                    }
                }
            } else {
                ProgressView().tint(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if hasLiveVideo {
                Button {
                    if isPlayingLive {
                        stopLivePlayback()
                    } else {
                        startLivePlayback()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isPlayingLive ? "livephoto.play" : "livephoto")
                            .font(.system(size: 11, weight: .semibold))
                        Text(LocalizedStringKey(isPlayingLive ? "PLAYING" : "LIVE"))
                            .pocketFont(9.5, weight: .bold, design: .monospaced)
                            .tracking(1.1)
                    }
                    .foregroundStyle(isPlayingLive ? Color.black : CameraTheme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        isPlayingLive ? CameraTheme.accent : Color.black.opacity(0.62),
                        in: Capsule()
                    )
                    .overlay {
                        Capsule().stroke(
                            isPlayingLive ? CameraTheme.accent : Color.white.opacity(0.22),
                            lineWidth: 0.75
                        )
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 20)
                .padding(.leading, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: isCurrent) { _, current in
            if !current { stopLivePlayback() }
        }
        .onDisappear {
            fullLoadTask?.cancel()
            stopLivePlayback()
        }
        .task(id: url) {
            if isPreviewReady { return }
            if let cached = RollPreviewImageCache.cached(url: url) {
                image = cached
                isPreviewReady = true
                return
            }
            let decoded = await Task.detached(priority: .userInitiated) {
                RollPreviewImageCache.decode(url: url)
            }.value
            if let decoded, !isOriginalLoaded {
                image = decoded
                isPreviewReady = true
            }
        }
    }

    private func startLivePlayback() {
        guard let liveVideoURL, !isPlayingLive else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.55)
        let item = AVPlayerItem(url: liveVideoURL)
        let player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause
        if let obs = liveEndObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        liveEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            Task { @MainActor in
                stopLivePlayback()
            }
        }
        livePlayer = player
        withAnimation(.easeInOut(duration: 0.16)) {
            isPlayingLive = true
        }
        player.play()
        TelemetryService.send("livePhotoPlayedInRoll", parameters: [
            "look": lookBadge,
        ])
    }

    private func stopLivePlayback() {
        livePlayer?.pause()
        livePlayer = nil
        if let obs = liveEndObserver {
            NotificationCenter.default.removeObserver(obs)
            liveEndObserver = nil
        }
        if isPlayingLive {
            withAnimation(.easeInOut(duration: 0.16)) {
                isPlayingLive = false
            }
        }
    }

    /// Upgrade from the 1600 px swipe-optimized image to full resolution only
    /// when the user actually zooms in past 1.5x, keeping 1x swiping instant.
    private func loadOriginalForZoom() {
        guard !isOriginalLoaded, fullLoadTask == nil else { return }
        let targetURL = url
        fullLoadTask = Task {
            let full = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                guard let raw = UIImage(contentsOfFile: targetURL.path) else { return nil }
                return raw.preparingForDisplay() ?? raw
            }.value
            guard !Task.isCancelled else { return }
            if let full {
                image = full
                isOriginalLoaded = true
                isPreviewReady = true
            }
            fullLoadTask = nil
        }
    }
}
