import SwiftUI
import UIKit

/// Persists which camera bodies the user chooses to display in the camera picker.
/// Empty set means all cameras are visible by default; at least one camera always remains visible.
enum VisibleCameraStore {
    private static let key = "pocketCCD.hiddenLooks"

    static func hiddenRawValues(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: key) ?? [])
    }

    static func setHiddenRawValues(_ values: Set<String>, defaults: UserDefaults = .standard) {
        defaults.set(Array(values).sorted(), forKey: key)
    }

    static let flagshipOrder: [CCDLook] = [
        // 8 Flagship Film, Cinema & Iconic Bodies first (G200 leads)
        .kodakGold, .filmLook, .fujiNeg, .leica, .medium, .street, .pocket4, .seagull,
        // 35mm Film & B&W
        .negative, .fujiReala, .nostalgic, .mono,
        // Cinema & Instant
        .cinema, .instant,
        // Portrait & Studio
        .portrait, .kodak645,
        // Heritage Retro Digital (secondary)
        .amber, .party, .chrome, .night, .compact, .glow
    ]

    static func visibleLooks(defaults: UserDefaults = .standard) -> [CCDLook] {
        let hidden = hiddenRawValues(defaults: defaults)
        let ordered = flagshipOrder
        let filtered = ordered.filter { !hidden.contains($0.rawValue) }
        return filtered.isEmpty ? ordered : filtered
    }
}

/// Scene-first camera quick filter so photographers can immediately find the
/// best camera for current lighting (sunlight, snow/overcast, portrait, night,
/// cinema, mono/instant) without memorizing 22 body codes.
enum ShootingScene: String, CaseIterable, Identifiable, Sendable {
    case daylight
    case snowOvercast
    case portrait
    case night
    case cinema
    case mono

    var id: Self { self }

    var symbol: String {
        switch self {
        case .daylight: "sun.max"
        case .snowOvercast: "snowflake"
        case .portrait: "person.crop.circle"
        case .night: "moon.stars"
        case .cinema: "film"
        case .mono: "circle.lefthalf.filled"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .daylight: "Daylight"
        case .snowOvercast: "Snow & Overcast"
        case .portrait: "Portrait"
        case .night: "Night"
        case .cinema: "Cinema"
        case .mono: "Mono & Instant"
        }
    }

    var recommendedLooks: [CCDLook] {
        switch self {
        case .daylight:     [.kodakGold, .fujiNeg, .fujiReala, .negative, .nostalgic, .amber, .chrome, .compact]
        case .snowOvercast: [.medium, .filmLook, .leica, .fujiNeg, .negative, .street, .fujiReala]
        case .portrait:     [.medium, .portrait, .kodakGold, .pocket4, .glow, .kodak645, .fujiReala]
        case .night:        [.cinema, .party, .leica, .night, .filmLook, .medium]
        case .cinema:       [.filmLook, .cinema, .leica, .medium, .street, .nostalgic]
        case .mono:         [.mono, .instant, .seagull]
        }
    }
}

struct LookSelector: View {
    @Binding var selection: CCDLook
    let isFullUnlocked: Bool
    let onLockedLook: () -> Void
    var onDismiss: (() -> Void)? = nil

    @State private var isManaging = false
    @AppStorage("pocketCCD.selectedSceneFilter") private var selectedSceneRaw: String = ""
    @State private var hiddenRawValues: Set<String> = VisibleCameraStore.hiddenRawValues()
    @State private var tiltUI = DeviceTiltUI.shared

    private var selectedScene: ShootingScene? {
        get { ShootingScene(rawValue: selectedSceneRaw) }
        nonmutating set { selectedSceneRaw = newValue?.rawValue ?? "" }
    }

    private func gridColumns(isLandscape: Bool) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: isLandscape ? 8 : 10), count: isLandscape ? 5 : 3)
    }

    private var visibleCount: Int {
        max(1, CCDLook.allCases.count - hiddenRawValues.count)
    }

    private struct ShelfSection: Identifiable {
        let id: String
        let title: LocalizedStringResource
        let looks: [CCDLook]
    }

    private var sections: [ShelfSection] {
        if !isManaging, let scene = selectedScene {
            let looks = scene.recommendedLooks.filter { !hiddenRawValues.contains($0.rawValue) || $0 == selection }
            return looks.isEmpty ? [] : [ShelfSection(id: scene.rawValue, title: scene.title, looks: looks)]
        }
        let categories: [CCDLook.Category] = [.iconic, .film, .cinema, .studio, .instant, .ccd]
        return categories.compactMap { category in
            let allInCategory = VisibleCameraStore.flagshipOrder.filter { $0.category == category }
            let looks = isManaging
                ? allInCategory
                : allInCategory.filter { !hiddenRawValues.contains($0.rawValue) || $0 == selection }
            return looks.isEmpty ? nil : ShelfSection(id: category.rawValue, title: category.title, looks: looks)
        }
    }

    var body: some View {
        GeometryReader { screenGeo in
            let isWideNativeWindow = screenGeo.size.width >= 680
            let usesManualTiltRotation = !isWideNativeWindow && tiltUI.isLandscape
            ZStack {
                AurelAmbientBackground(intensity: 1.08)

                if isWideNativeWindow {
                    wideDuoBody
                } else if usesManualTiltRotation {
                    landscapeBody
                } else {
                    portraitBody
                }
            }
            .animation(.easeInOut(duration: 0.22), value: usesManualTiltRotation ? tiltUI.rotationDegrees : 0)
            .sensoryFeedback(.selection, trigger: selection)
            .pocketEdgeSwipeDismiss(enabled: !usesManualTiltRotation) {
                if isManaging {
                    withAnimation(.easeOut(duration: 0.18)) { isManaging = false }
                } else {
                    onDismiss?()
                }
            }
        }
    }

    /// Two-column Leica-style split layout for iPhone Duo / iPad unfolded displays:
    /// Left = balanced 3-column camera grid (never double-rotated by `tiltUI`);
    /// Right = live selected camera showcase card with optical character & 1-tap confirm.
    private var wideDuoBody: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 10)

            if !isManaging {
                categoryFilterBar
                    .padding(.bottom, 12)
            }

            HStack(alignment: .top, spacing: 20) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            ForEach(sections) { section in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(section.title)
                                        .pocketHUDFont(12, weight: .bold, design: .monospaced)
                                        .tracking(1.4)
                                        .foregroundStyle(CameraTheme.muted)
                                        .padding(.leading, 2)

                                    let rows = stride(from: 0, to: section.looks.count, by: 3).map {
                                        Array(section.looks[$0..<min($0 + 3, section.looks.count)])
                                    }
                                    VStack(spacing: 10) {
                                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                                            HStack(spacing: 10) {
                                                ForEach(row) { look in
                                                    cameraCard(for: look, compact: false, dismissOnSelect: false)
                                                        .frame(maxWidth: .infinity)
                                                        .id(look)
                                                }
                                                if row.count < 3 {
                                                    ForEach(0..<(3 - row.count), id: \.self) { _ in
                                                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                .id(section.id)
                            }
                        }
                        .padding(.top, 4)
                        .padding(.bottom, 28)
                    }
                    .scrollIndicators(.hidden)
                    .onAppear {
                        if selectedScene != nil && !sections.contains(where: { $0.looks.contains(selection) }) {
                            selectedScene = nil
                        }
                        proxy.scrollTo(selection, anchor: .center)
                    }
                }
                .frame(maxWidth: .infinity)

                // Right-hand Selected Camera Showcase Panel
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(selection.badgeCode)
                            .pocketHUDFont(13, weight: .bold, design: .monospaced)
                            .tracking(1.4)
                            .foregroundStyle(CameraTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(CameraTheme.accent.opacity(0.16), in: Capsule())
                        Spacer()
                        Text(selection.category.title)
                            .pocketHUDFont(10.5, weight: .semibold, design: .monospaced)
                            .tracking(1.0)
                            .foregroundStyle(CameraTheme.muted)
                    }

                    ZStack {
                        RadialGradient(
                            colors: [CameraTheme.accent.opacity(0.24), Color.clear],
                            center: .center,
                            startRadius: 6,
                            endRadius: 96
                        )
                        CameraBodyThumbnail(look: selection)
                            .frame(maxWidth: .infinity)
                            .frame(height: 112)
                    }
                    .padding(.vertical, 6)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(selection.personality)
                            .pocketFont(20, weight: .bold)
                            .foregroundStyle(CameraTheme.ink)
                        Text(selection.sceneHint)
                            .pocketFont(12, weight: .semibold)
                            .foregroundStyle(CameraTheme.accent.opacity(0.9))
                        Text(selection.summary)
                            .pocketFont(13)
                            .foregroundStyle(CameraTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }

                    Spacer(minLength: 0)

                    Button {
                        if ProductAccess.canUse(selection, isFullUnlocked: isFullUnlocked) {
                            onDismiss?()
                        } else {
                            onLockedLook()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: ProductAccess.canUse(selection, isFullUnlocked: isFullUnlocked) ? "camera.aperture" : "lock.fill")
                                .pocketFont(13, weight: .bold)
                            Text(verbatim: "\(selection.badgeCode)")
                                .pocketHUDFont(13, weight: .bold, design: .monospaced)
                        }
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(CameraTheme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                .frame(width: 264)
                .frame(maxHeight: 420)
                .background(CameraTheme.cameraWell.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(CameraTheme.accent.opacity(0.32), lineWidth: 0.8)
                }
            }
            .padding(.horizontal, 22)
        }
        .frame(maxWidth: 1040)
        .frame(maxWidth: .infinity)
    }

    private var portraitBody: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)

            if !isManaging {
                categoryFilterBar
                    .padding(.bottom, 12)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    // Use non-lazy VStack so off-screen sections (e.g. Cinema 5219 / Instant / CCD)
                    // register their `.id(look)` anchors immediately for `proxy.scrollTo(selection)`.
                    VStack(alignment: .leading, spacing: 22) {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(section.title)
                                    .pocketHUDFont(12, weight: .bold, design: .monospaced)
                                    .tracking(1.4)
                                    .foregroundStyle(CameraTheme.muted)
                                    .padding(.leading, 2)

                                let rows = stride(from: 0, to: section.looks.count, by: 3).map {
                                    Array(section.looks[$0..<min($0 + 3, section.looks.count)])
                                }
                                VStack(spacing: 10) {
                                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                                        HStack(spacing: 10) {
                                            ForEach(row) { look in
                                                cameraCard(for: look, compact: false)
                                                    .frame(maxWidth: .infinity)
                                                    .id(look)
                                            }
                                            if row.count < 3 {
                                                ForEach(0..<(3 - row.count), id: \.self) { _ in
                                                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .id(section.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    if selectedScene != nil && !sections.contains(where: { $0.looks.contains(selection) }) {
                        selectedScene = nil
                    }
                    proxy.scrollTo(selection, anchor: .center)
                }
                .task(id: selection) {
                    try? await Task.sleep(for: .milliseconds(80))
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo(selection, anchor: .center)
                    }
                }
            }
        }
    }

    /// In portrait-locked landscape hold (`±90°`), an un-rotated `ScrollView(.horizontal)`
    /// scrolls left↔right in portrait coordinates, which is native up↕down scrolling in the
    /// user's landscape hand — completely avoiding rotated `UIScrollView` gesture conflicts.
    private var landscapeBody: some View {
        let isLeft = tiltUI.rotationDegrees > 0 // +90°: top is right edge, left is top edge; -90°: top is left edge, left is bottom edge
        let orderedSections = isLeft ? Array(sections.reversed()) : sections
        let rowsPerColumn = 5
        let itemSpacing: CGFloat = 8
        let vPadding: CGFloat = 14

        return GeometryReader { geo in
            let availH = max(320, geo.size.height - vPadding * 2)
            // `cardVisualW` is the card's width in landscape (which is its height along the portrait Y-axis).
            let cardVisualW = floor((availH - itemSpacing * CGFloat(rowsPerColumn - 1)) / CGFloat(rowsPerColumn))
            let cardVisualH: CGFloat = 104

            HStack(spacing: 0) {
                if !isLeft {
                    landscapeHeaderRail
                }

                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .center, spacing: 16) {
                            ForEach(orderedSections) { section in
                                let chunks = stride(from: 0, to: section.looks.count, by: rowsPerColumn).map {
                                    Array(section.looks[$0..<min($0 + rowsPerColumn, section.looks.count)])
                                }
                                let orderedChunks = isLeft ? Array(chunks.reversed()) : chunks

                                HStack(alignment: .center, spacing: 8) {
                                    if !isLeft {
                                        landscapeSectionTitle(section.title, isLeft: false, height: availH)
                                    }
                                    ForEach(Array(orderedChunks.enumerated()), id: \.offset) { _, chunk in
                                        let orderedChunk = isLeft ? chunk : Array(chunk.reversed())
                                        VStack(spacing: itemSpacing) {
                                            if !isLeft && orderedChunk.count < rowsPerColumn {
                                                ForEach(0..<(rowsPerColumn - orderedChunk.count), id: \.self) { _ in
                                                    Color.clear.frame(width: cardVisualH, height: cardVisualW)
                                                }
                                            }
                                            ForEach(orderedChunk) { look in
                                                cameraCard(for: look, compact: true)
                                                    .frame(width: cardVisualW, height: cardVisualH)
                                                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                                                    .frame(width: cardVisualH, height: cardVisualW)
                                                    .id(look)
                                            }
                                            if isLeft && orderedChunk.count < rowsPerColumn {
                                                ForEach(0..<(rowsPerColumn - orderedChunk.count), id: \.self) { _ in
                                                    Color.clear.frame(width: cardVisualH, height: cardVisualW)
                                                }
                                            }
                                        }
                                        .frame(height: availH)
                                    }
                                    if isLeft {
                                        landscapeSectionTitle(section.title, isLeft: true, height: availH)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, vPadding)
                    }
                    .onAppear {
                        proxy.scrollTo(selection, anchor: .center)
                    }
                    .task(id: selection) {
                        try? await Task.sleep(for: .milliseconds(40))
                        proxy.scrollTo(selection, anchor: .center)
                    }
                }

                if isLeft {
                    landscapeHeaderRail
                }
            }
        }
    }

    private func landscapeSectionTitle(_ title: LocalizedStringResource, isLeft: Bool, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            if !isLeft { Spacer(minLength: 0) }
            Text(title)
                .pocketHUDFont(11, weight: .bold, design: .monospaced)
                .tracking(1.4)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize()
                .rotationEffect(.degrees(tiltUI.rotationDegrees))
                .frame(width: 22, height: 64)
            if isLeft { Spacer(minLength: 0) }
        }
        .frame(width: 22, height: height)
    }

    private var landscapeHeaderRail: some View {
        let isLeft = tiltUI.rotationDegrees > 0
        return VStack(spacing: 0) {
            if isLeft {
                closeButton
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .frame(width: 40, height: 40)
                Spacer(minLength: 8)
                landscapeTitleStack
                Spacer(minLength: 8)
                manageButton
                    .fixedSize()
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .frame(width: 36, height: 68)
            } else {
                manageButton
                    .fixedSize()
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .frame(width: 36, height: 68)
                Spacer(minLength: 8)
                landscapeTitleStack
                Spacer(minLength: 8)
                closeButton
                    .rotationEffect(.degrees(tiltUI.rotationDegrees))
                    .frame(width: 40, height: 40)
            }
        }
        .padding(.vertical, 18)
        .frame(width: 64)
        .background(Color.white.opacity(0.03))
    }

    private var landscapeTitleStack: some View {
        VStack(spacing: 2) {
            Text(isManaging ? "Camera Manager" : "Select Camera")
                .pocketFont(14, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
                .fixedSize()
            Text("Showing \(visibleCount) cameras")
                .pocketFont(10, weight: .medium)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize()
        }
        .rotationEffect(.degrees(tiltUI.rotationDegrees))
        .frame(width: 52, height: 170)
    }

    private var closeButton: some View {
        Button {
            if isManaging {
                withAnimation(.easeOut(duration: 0.18)) { isManaging = false }
            } else {
                onDismiss?()
            }
        } label: {
            Image(systemName: isManaging ? "chevron.left" : "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(CameraTheme.ink)
                .frame(width: 42, height: 42)
                .background(Color.white.opacity(0.10), in: Circle())
                .overlay { Circle().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isManaging ? "Back to cameras" : "Close camera picker")
    }

    private var manageButton: some View {
        Button {
            withAnimation(.easeOut(duration: 0.18)) {
                isManaging.toggle()
            }
        } label: {
            Text(LocalizedStringKey(isManaging ? "DONE" : "MANAGE"))
                .pocketHUDFont(11.5, weight: .bold, design: .monospaced)
                .tracking(0.8)
                .foregroundStyle(isManaging ? Color.black : CameraTheme.ink.opacity(0.92))
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(
                    isManaging ? CameraTheme.accent : Color.white.opacity(0.10),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private var categoryFilterBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "ALL", symbol: nil, isSelected: selectedScene == nil) {
                        withAnimation(.easeOut(duration: 0.16)) { selectedScene = nil }
                    }
                    .id("all")
                    ForEach(ShootingScene.allCases) { scene in
                        filterChip(title: scene.title, symbol: scene.symbol, isSelected: selectedScene == scene) {
                            withAnimation(.easeOut(duration: 0.16)) { selectedScene = scene }
                        }
                        .id(scene.rawValue)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onAppear {
                if let scene = selectedScene {
                    proxy.scrollTo(scene.rawValue, anchor: .center)
                }
            }
        }
    }

    private func filterChip(title: LocalizedStringResource, symbol: String?, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 10.5, weight: .semibold))
                }
                Text(title)
                    .pocketHUDFont(10.5, weight: .bold, design: .monospaced)
                    .tracking(0.6)
            }
            .foregroundStyle(isSelected ? Color.white : CameraTheme.ink.opacity(0.84))
            .padding(.horizontal, 12)
            .frame(height: 31)
            .background {
                if isSelected {
                    Capsule().fill(CameraTheme.emberGradient)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay {
                Capsule().stroke(isSelected ? AnyShapeStyle(Color.white.opacity(0.24)) : AnyShapeStyle(CameraTheme.glassBorder), lineWidth: 0.8)
            }
        }
        .buttonStyle(.plain)
    }

    private var headerBar: some View {
        ZStack {
            HStack {
                closeButton
                Spacer()
                manageButton
            }

            VStack(spacing: 2) {
                Text(LocalizedStringKey(isManaging ? "Camera Manager" : "Select Camera"))
                    .pocketFont(16, weight: .bold)
                    .foregroundStyle(CameraTheme.ink)
                Text("Showing \(visibleCount) cameras")
                    .pocketFont(11, weight: .medium)
                    .foregroundStyle(CameraTheme.muted)
            }
        }
    }

    private func cameraCard(for look: CCDLook, compact: Bool = false, dismissOnSelect: Bool = true) -> some View {
        let isSelected = selection == look
        let isVisible = !hiddenRawValues.contains(look.rawValue)
        let isLocked = !ProductAccess.canUse(look, isFullUnlocked: isFullUnlocked)

        return Button {
            if isManaging {
                toggleVisibility(for: look)
            } else if !dismissOnSelect {
                if isSelected {
                    if isLocked { onLockedLook() } else { onDismiss?() }
                } else {
                    withAnimation(.easeOut(duration: 0.16)) { selection = look }
                }
            } else {
                if isLocked {
                    onLockedLook()
                } else {
                    withAnimation(.easeOut(duration: 0.16)) { selection = look }
                    onDismiss?()
                }
            }
        } label: {
            VStack(spacing: compact ? 6 : 10) {
                HStack(alignment: .top) {
                    Text(look.badgeCode)
                        .pocketHUDFont(compact ? 10 : 11, weight: .bold, design: .monospaced)
                        .tracking(0.6)
                        .foregroundStyle(isSelected && !isManaging ? CameraTheme.accent : CameraTheme.muted)
                        .padding(.top, 1)

                    Spacer(minLength: 4)

                    if isManaging {
                        ZStack {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(isVisible ? CameraTheme.accent : Color.white.opacity(0.08))
                                .frame(width: 19, height: 19)
                                .overlay {
                                    if !isVisible {
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .stroke(Color.white.opacity(0.24), lineWidth: 1)
                                    }
                                }
                            if isVisible {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.black)
                            }
                        }
                    } else if isSelected {
                        ZStack {
                            Circle()
                                .fill(CameraTheme.accent)
                                .frame(width: 19, height: 19)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.black)
                        }
                    } else if isLocked {
                        let remaining = PurchaseStore.shared.remainingFreeSaves(for: look)
                        Text(remaining > 0 ? "\(remaining)" : "PRO")
                            .pocketHUDFont(6.5, weight: .bold, design: .monospaced)
                            .tracking(0.4)
                            .foregroundStyle(remaining > 0 ? Color.black : CameraTheme.accent)
                            .padding(.horizontal, 5)
                            .frame(height: 15)
                            .background(
                                remaining > 0 ? CameraTheme.accent : Color.black.opacity(0.75),
                                in: Capsule()
                            )
                            .overlay {
                                if remaining == 0 {
                                    Capsule().stroke(CameraTheme.accent.opacity(0.65), lineWidth: 0.6)
                                }
                            }
                    }
                }
                .frame(height: 19)

                // Pure studio-lit Camera Body centerpiece
                ZStack {
                    RadialGradient(
                        colors: [
                            (isSelected && !isManaging ? CameraTheme.accent : Color.white).opacity(isSelected && !isManaging ? 0.24 : 0.10),
                            Color.clear,
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: compact ? 28 : 42
                    )
                    CameraBodyThumbnail(look: look)
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 42 : 54)
                }
                .opacity(isManaging && !isVisible ? 0.35 : 1.0)

                VStack(spacing: 2) {
                    Text(look.personality)
                        .pocketFont(compact ? 11 : 12.5, weight: .semibold)
                        .foregroundStyle(
                            isManaging
                                ? (isVisible ? CameraTheme.ink : CameraTheme.muted)
                                : (isSelected ? CameraTheme.accent : CameraTheme.ink)
                        )
                    if !compact {
                        Text(look.sceneHint)
                            .pocketFont(9, weight: .medium)
                            .foregroundStyle(CameraTheme.muted.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, compact ? 8 : 11)
            .frame(maxWidth: .infinity)
            .background(CameraTheme.cameraWell.opacity(isSelected && !isManaging ? 0.72 : 0.48))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        !isManaging && isSelected ? AnyShapeStyle(CameraTheme.emberGradient) : AnyShapeStyle(CameraTheme.glassBorder),
                        lineWidth: !isManaging && isSelected ? 1.6 : 0.75
                    )
            }
            .shadow(
                color: !isManaging && isSelected ? CameraTheme.accent.opacity(0.28) : Color.black.opacity(0.24),
                radius: !isManaging && isSelected ? 12 : 6,
                y: 4
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(look.badgeCode) camera")
        .accessibilityValue(Text(look.personality))
        .accessibilityHint(Text(look.stripCaption))
        .accessibilityAddTraits((isManaging ? isVisible : isSelected) ? .isSelected : [])
    }

    private func toggleVisibility(for look: CCDLook) {
        var next = hiddenRawValues
        if next.contains(look.rawValue) {
            next.remove(look.rawValue)
        } else {
            // Always keep at least one camera visible.
            guard CCDLook.allCases.count - next.count > 1 else { return }
            next.insert(look.rawValue)
        }
        hiddenRawValues = next
        VisibleCameraStore.setHiddenRawValues(next)
        UISelectionFeedbackGenerator().selectionChanged()
    }
}


/// Renders the real de-branded camera body asset when present in `Assets.xcassets`,
/// and falls back to a bespoke metallic compact-camera silhouette until all bodies
/// have photo assets installed.
struct CameraBodyThumbnail: View {
    let look: CCDLook

    var body: some View {
        if let image = UIImage(named: look.bodyAssetName) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(.top, 2)
                .padding(.horizontal, 4)
        } else {
            CompactCameraBodyGraphic(look: look)
                .padding(.vertical, 5)
                .padding(.horizontal, 10)
        }
    }
}

private struct CompactCameraBodyGraphic: View {
    let look: CCDLook

    var body: some View {
        let style = bodyStyle
        ZStack {
            // Main de-branded metallic/matte body
            RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [style.bodyTop, style.bodyMid, style.bodyBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    if style.twoToneTop {
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(white: 0.80), Color(white: 0.62)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(height: 10)
                            Spacer(minLength: 0)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous))
                    }
                }
                .overlay(alignment: .leading) {
                    if style.hasGrip {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color.black.opacity(0.32))
                            .frame(width: 11)
                            .padding(.vertical, 3)
                            .padding(.leading, 3)
                    } else if style.hasSlideSeam {
                        Rectangle()
                            .fill(Color.black.opacity(0.28))
                            .frame(width: 1)
                            .padding(.leading, 18)
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                        .stroke(style.rimColor, lineWidth: 0.75)
                }

            // Flash + viewfinder + LED
            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.94), Color(white: 0.70)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: style.wideFlash ? 13 : 9, height: 4.5)
                    .overlay {
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .stroke(Color.black.opacity(0.45), lineWidth: 0.5)
                    }
                if style.hasViewfinder {
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(Color(white: 0.14))
                        .frame(width: 4.5, height: 4.5)
                        .overlay {
                            RoundedRectangle(cornerRadius: 1, style: .continuous)
                                .stroke(Color.white.opacity(0.25), lineWidth: 0.4)
                        }
                }
                Circle()
                    .fill(CameraTheme.color(for: look.accent))
                    .frame(width: 2.6, height: 2.6)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 14)

            // Lens barrel
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [style.ringOuter, style.ringInner],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 20, height: 20)
                    .overlay {
                        Circle().stroke(Color.black.opacity(0.55), lineWidth: 0.75)
                    }
                Circle()
                    .fill(Color(white: 0.10))
                    .frame(width: 13.5, height: 13.5)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [style.glassTint.opacity(0.55), Color.black],
                            center: .topLeading,
                            startRadius: 1,
                            endRadius: 6
                        )
                    )
                    .frame(width: 9, height: 9)
                Circle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 2.2, height: 2.2)
                    .offset(x: -2, y: -2)
            }
            .offset(x: style.lensCentered ? 2 : 11, y: 1.5)
        }
        .aspectRatio(1.58, contentMode: .fit)
    }

    private struct BodyStyle {
        let bodyTop: Color
        let bodyMid: Color
        let bodyBottom: Color
        let rimColor: Color
        let ringOuter: Color
        let ringInner: Color
        let glassTint: Color
        let cornerRadius: CGFloat
        let wideFlash: Bool
        let hasViewfinder: Bool
        let hasGrip: Bool
        let hasSlideSeam: Bool
        let twoToneTop: Bool
        let lensCentered: Bool
    }

    private var bodyStyle: BodyStyle {
        switch look {
        case .amber:
            BodyStyle(
                bodyTop: Color(red: 0.78, green: 0.74, blue: 0.67),
                bodyMid: Color(red: 0.65, green: 0.61, blue: 0.55),
                bodyBottom: Color(red: 0.48, green: 0.45, blue: 0.40),
                rimColor: Color.white.opacity(0.35),
                ringOuter: Color(white: 0.86),
                ringInner: Color(white: 0.52),
                glassTint: Color(red: 0.65, green: 0.35, blue: 0.55),
                cornerRadius: 4.5, wideFlash: false, hasViewfinder: true,
                hasGrip: false, hasSlideSeam: false, twoToneTop: false, lensCentered: false
            )
        case .party:
            BodyStyle(
                bodyTop: Color(white: 0.88),
                bodyMid: Color(white: 0.74),
                bodyBottom: Color(white: 0.56),
                rimColor: Color.white.opacity(0.45),
                ringOuter: Color(white: 0.92),
                ringInner: Color(white: 0.62),
                glassTint: Color(red: 0.55, green: 0.42, blue: 0.75),
                cornerRadius: 4, wideFlash: true, hasViewfinder: false,
                hasGrip: false, hasSlideSeam: true, twoToneTop: false, lensCentered: false
            )
        case .chrome:
            BodyStyle(
                bodyTop: Color(red: 0.74, green: 0.78, blue: 0.83),
                bodyMid: Color(red: 0.58, green: 0.62, blue: 0.67),
                bodyBottom: Color(red: 0.42, green: 0.45, blue: 0.50),
                rimColor: Color(red: 0.75, green: 0.86, blue: 1.0).opacity(0.45),
                ringOuter: Color(white: 0.84),
                ringInner: Color(white: 0.48),
                glassTint: Color(red: 0.30, green: 0.62, blue: 0.95),
                cornerRadius: 2.5, wideFlash: false, hasViewfinder: true,
                hasGrip: false, hasSlideSeam: false, twoToneTop: false, lensCentered: false
            )
        case .night:
            BodyStyle(
                bodyTop: Color(red: 0.32, green: 0.34, blue: 0.36),
                bodyMid: Color(red: 0.22, green: 0.24, blue: 0.26),
                bodyBottom: Color(red: 0.14, green: 0.15, blue: 0.17),
                rimColor: Color.white.opacity(0.32),
                ringOuter: Color(white: 0.48),
                ringInner: Color(white: 0.22),
                glassTint: Color(red: 0.22, green: 0.82, blue: 0.56),
                cornerRadius: 3, wideFlash: true, hasViewfinder: false,
                hasGrip: false, hasSlideSeam: true, twoToneTop: false, lensCentered: false
            )
        case .mono:
            BodyStyle(
                bodyTop: Color(white: 0.24),
                bodyMid: Color(white: 0.16),
                bodyBottom: Color(white: 0.11),
                rimColor: Color.white.opacity(0.38),
                ringOuter: Color(white: 0.82),
                ringInner: Color(white: 0.46),
                glassTint: Color(white: 0.60),
                cornerRadius: 3, wideFlash: false, hasViewfinder: false,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .negative:
            BodyStyle(
                bodyTop: Color(white: 0.22),
                bodyMid: Color(white: 0.16),
                bodyBottom: Color(white: 0.11),
                rimColor: Color.white.opacity(0.35),
                ringOuter: Color(white: 0.80),
                ringInner: Color(white: 0.44),
                glassTint: Color(red: 0.22, green: 0.74, blue: 0.70),
                cornerRadius: 3.5, wideFlash: false, hasViewfinder: true,
                hasGrip: false, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .medium:
            BodyStyle(
                bodyTop: Color(white: 0.20),
                bodyMid: Color(white: 0.14),
                bodyBottom: Color(white: 0.09),
                rimColor: Color(red: 1.0, green: 0.56, blue: 0.18).opacity(0.55),
                ringOuter: Color(white: 0.76),
                ringInner: Color(white: 0.36),
                glassTint: Color(red: 1.0, green: 0.54, blue: 0.18),
                cornerRadius: 2.5, wideFlash: false, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .glow:
            BodyStyle(
                bodyTop: Color(red: 0.23, green: 0.24, blue: 0.27),
                bodyMid: Color(red: 0.16, green: 0.17, blue: 0.20),
                bodyBottom: Color(red: 0.11, green: 0.12, blue: 0.14),
                rimColor: Color(red: 0.98, green: 0.80, blue: 0.88).opacity(0.45),
                ringOuter: Color(white: 0.84),
                ringInner: Color(white: 0.48),
                glassTint: Color(red: 0.96, green: 0.76, blue: 0.86),
                cornerRadius: 4.5, wideFlash: false, hasViewfinder: false,
                hasGrip: false, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .compact:
            BodyStyle(
                bodyTop: Color(white: 0.19),
                bodyMid: Color(white: 0.14),
                bodyBottom: Color(white: 0.09),
                rimColor: Color(red: 0.56, green: 0.82, blue: 0.98).opacity(0.48),
                ringOuter: Color(white: 0.78),
                ringInner: Color(white: 0.40),
                glassTint: Color(red: 0.42, green: 0.76, blue: 0.96),
                cornerRadius: 3.0, wideFlash: true, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .portrait:
            BodyStyle(
                bodyTop: Color(red: 0.22, green: 0.19, blue: 0.20),
                bodyMid: Color(red: 0.16, green: 0.14, blue: 0.15),
                bodyBottom: Color(red: 0.10, green: 0.09, blue: 0.10),
                rimColor: Color(red: 0.96, green: 0.72, blue: 0.78).opacity(0.45),
                ringOuter: Color(white: 0.82),
                ringInner: Color(white: 0.46),
                glassTint: Color(red: 0.94, green: 0.68, blue: 0.76),
                cornerRadius: 3.5, wideFlash: false, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .street:
            BodyStyle(
                bodyTop: Color(white: 0.16),
                bodyMid: Color(white: 0.12),
                bodyBottom: Color(white: 0.08),
                rimColor: Color.white.opacity(0.32),
                ringOuter: Color(white: 0.68),
                ringInner: Color(white: 0.32),
                glassTint: Color(red: 0.52, green: 0.64, blue: 0.66),
                cornerRadius: 2.5, wideFlash: false, hasViewfinder: false,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .fujiNeg:
            BodyStyle(
                bodyTop: Color(white: 0.24),
                bodyMid: Color(white: 0.15),
                bodyBottom: Color(white: 0.10),
                rimColor: Color(red: 0.96, green: 0.74, blue: 0.32).opacity(0.50),
                ringOuter: Color(white: 0.84),
                ringInner: Color(white: 0.42),
                glassTint: Color(red: 0.92, green: 0.64, blue: 0.26),
                cornerRadius: 3.0, wideFlash: false, hasViewfinder: true,
                hasGrip: false, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .fujiReala:
            BodyStyle(
                bodyTop: Color(white: 0.22),
                bodyMid: Color(white: 0.15),
                bodyBottom: Color(white: 0.10),
                rimColor: Color(red: 0.90, green: 0.60, blue: 0.34).opacity(0.45),
                ringOuter: Color(white: 0.80),
                ringInner: Color(white: 0.40),
                glassTint: Color(red: 0.86, green: 0.56, blue: 0.30),
                cornerRadius: 3.0, wideFlash: false, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .filmLook:
            BodyStyle(
                bodyTop: Color(red: 0.15, green: 0.19, blue: 0.24),
                bodyMid: Color(red: 0.11, green: 0.14, blue: 0.18),
                bodyBottom: Color(red: 0.08, green: 0.10, blue: 0.13),
                rimColor: Color(red: 0.44, green: 0.76, blue: 0.94).opacity(0.45),
                ringOuter: Color(white: 0.76),
                ringInner: Color(white: 0.38),
                glassTint: Color(red: 0.30, green: 0.66, blue: 0.88),
                cornerRadius: 3.0, wideFlash: false, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .cinema:
            BodyStyle(
                bodyTop: Color(red: 0.13, green: 0.20, blue: 0.19),
                bodyMid: Color(red: 0.09, green: 0.15, blue: 0.14),
                bodyBottom: Color(red: 0.06, green: 0.10, blue: 0.10),
                rimColor: Color(red: 0.24, green: 0.82, blue: 0.70).opacity(0.48),
                ringOuter: Color(white: 0.72),
                ringInner: Color(white: 0.36),
                glassTint: Color(red: 0.20, green: 0.76, blue: 0.64),
                cornerRadius: 2.5, wideFlash: false, hasViewfinder: false,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .instant:
            BodyStyle(
                bodyTop: Color(red: 0.28, green: 0.26, blue: 0.24),
                bodyMid: Color(red: 0.22, green: 0.20, blue: 0.19),
                bodyBottom: Color(red: 0.14, green: 0.13, blue: 0.13),
                rimColor: Color(red: 0.96, green: 0.52, blue: 0.64).opacity(0.55),
                ringOuter: Color(white: 0.86),
                ringInner: Color(white: 0.50),
                glassTint: Color(red: 0.74, green: 0.58, blue: 0.88),
                cornerRadius: 5.0, wideFlash: true, hasViewfinder: true,
                hasGrip: false, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .kodak645:
            BodyStyle(
                bodyTop: Color(white: 0.18),
                bodyMid: Color(white: 0.13),
                bodyBottom: Color(white: 0.08),
                rimColor: Color(red: 0.98, green: 0.76, blue: 0.22).opacity(0.55),
                ringOuter: Color(white: 0.76),
                ringInner: Color(white: 0.38),
                glassTint: Color(red: 0.96, green: 0.72, blue: 0.20),
                cornerRadius: 2.0, wideFlash: false, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .nostalgic:
            BodyStyle(
                bodyTop: Color(red: 0.24, green: 0.21, blue: 0.18),
                bodyMid: Color(red: 0.17, green: 0.15, blue: 0.13),
                bodyBottom: Color(red: 0.11, green: 0.10, blue: 0.09),
                rimColor: Color(red: 0.96, green: 0.62, blue: 0.30).opacity(0.52),
                ringOuter: Color(white: 0.82),
                ringInner: Color(white: 0.42),
                glassTint: Color(red: 0.94, green: 0.58, blue: 0.26),
                cornerRadius: 3.0, wideFlash: false, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .leica:
            BodyStyle(
                bodyTop: Color(white: 0.14),
                bodyMid: Color(white: 0.09),
                bodyBottom: Color(white: 0.06),
                rimColor: Color(red: 0.90, green: 0.18, blue: 0.18).opacity(0.75),
                ringOuter: Color(white: 0.82),
                ringInner: Color(white: 0.36),
                glassTint: Color(red: 0.85, green: 0.22, blue: 0.22),
                cornerRadius: 4.5, wideFlash: false, hasViewfinder: true,
                hasGrip: false, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .seagull:
            BodyStyle(
                bodyTop: Color(white: 0.22),
                bodyMid: Color(white: 0.12),
                bodyBottom: Color(white: 0.08),
                rimColor: Color(red: 0.94, green: 0.78, blue: 0.44).opacity(0.55),
                ringOuter: Color(white: 0.88),
                ringInner: Color(white: 0.46),
                glassTint: Color(red: 0.92, green: 0.76, blue: 0.42),
                cornerRadius: 2.0, wideFlash: false, hasViewfinder: true,
                hasGrip: false, hasSlideSeam: false, twoToneTop: true, lensCentered: true
            )
        case .pocket4:
            BodyStyle(
                bodyTop: Color(red: 0.16, green: 0.17, blue: 0.19),
                bodyMid: Color(red: 0.11, green: 0.12, blue: 0.14),
                bodyBottom: Color(red: 0.07, green: 0.08, blue: 0.10),
                rimColor: Color(red: 0.38, green: 0.76, blue: 0.98).opacity(0.65),
                ringOuter: Color(white: 0.74),
                ringInner: Color(white: 0.34),
                glassTint: Color(red: 0.34, green: 0.74, blue: 0.96),
                cornerRadius: 6.0, wideFlash: false, hasViewfinder: false,
                hasGrip: true, hasSlideSeam: false, twoToneTop: false, lensCentered: true
            )
        case .kodakGold:
            BodyStyle(
                bodyTop: Color(red: 0.92, green: 0.70, blue: 0.14),
                bodyMid: Color(red: 0.16, green: 0.15, blue: 0.14),
                bodyBottom: Color(red: 0.10, green: 0.09, blue: 0.09),
                rimColor: Color(red: 0.98, green: 0.76, blue: 0.18).opacity(0.65),
                ringOuter: Color(white: 0.84),
                ringInner: Color(white: 0.40),
                glassTint: Color(red: 0.98, green: 0.74, blue: 0.16),
                cornerRadius: 4.5, wideFlash: true, hasViewfinder: true,
                hasGrip: true, hasSlideSeam: false, twoToneTop: true, lensCentered: false
            )
        }
    }
}


