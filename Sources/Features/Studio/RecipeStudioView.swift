import AVKit
import StoreKit
import SwiftUI

/// Flagship Recipe Studio: pinned live preview (hold to compare before/after),
/// 3 focused tabs (Recipes / Tune / FX & Frame), and sticky Save/Share bar.
struct RecipeStudioSheet: View {
    enum StudioTab: String, CaseIterable, Identifiable {
        case recipes
        case tune
        case fx

        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .recipes: "RECIPES"
            case .tune: "TUNE"
            case .fx: "FX & FRAME"
            }
        }
    }

    let baseLook: CCDLook
    var sampleImage: UIImage? = nil
    @Bindable var store: CustomRecipeStore
    @Binding var lightLeakEnabled: Bool
    @Binding var starburstEnabled: Bool
    @Binding var shareFrameStyle: ShareFrameStyle
    let isFullUnlocked: Bool
    let onUpgrade: () -> Void
    @AppStorage("shareBorderEnabled") private var shareBorderEnabled = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview

    @State private var activeTab: StudioTab = .recipes
    @State private var editingID: UUID? = nil
    @State private var editingName = ""
    @State private var warmth: Double = 0
    @State private var contrast: Double = 0
    @State private var saturation: Double = 0
    @State private var halation: Double = 0.25
    @State private var grain: Double = 0.15
    @State private var vignette: Double = 0.15
    @State private var recipeLightLeak = false
    @State private var recipeStarburst = false
    @State private var shareCardImage: UIImage?
    @State private var showShareSheet = false
    @State private var sharedRecipeURL: URL?
    @State private var previewImage: UIImage?
    @State private var stockImage: UIImage?
    @State private var isComparingOriginal = false
    @State private var savedToast: String?

    nonisolated private static let previewContext = CCDLook.sharedRenderContext

    private var draftRecipe: CustomRecipe {
        CustomRecipe(
            id: editingID ?? UUID(),
            name: editingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "\(baseLook.badgeCode) Custom"
                : editingName.trimmingCharacters(in: .whitespacesAndNewlines),
            baseLook: baseLook,
            warmth: warmth,
            contrast: contrast,
            saturation: saturation,
            halation: halation,
            grain: grain,
            vignette: vignette,
            lightLeak: recipeLightLeak,
            starburst: recipeStarburst
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CameraTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    // Pinned live preview — stays visible while dragging sliders
                    pinnedPreview
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 10)

                    // 3-tab segmented switcher
                    tabBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)

                    Rectangle().fill(CameraTheme.line.opacity(0.65)).frame(height: 0.5)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            studioGuideBanner
                            Group {
                                switch activeTab {
                                case .recipes:
                                    recipesTab
                                case .tune:
                                    tuneTab
                                case .fx:
                                    fxTab
                                }
                            }
                            .id(activeTab)
                            .transition(.opacity.combined(with: .offset(y: 6)))
                        }
                        .padding(16)
                        .animation(.easeOut(duration: 0.2), value: activeTab)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { studioHeader }
            .safeAreaInset(edge: .bottom, spacing: 0) { studioFooter }
            .overlay(alignment: .top) {
                if let savedToast {
                    Text(savedToast)
                        .pocketFont(11, weight: .semibold)
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(CameraTheme.accent, in: Capsule())
                        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                        .padding(.top, 60)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .onAppear {
                if let active = store.activeRecipe {
                    load(active)
                } else {
                    resetDraft()
                }
                refreshPreview()
            }
            .onChange(of: warmth) { _, _ in refreshPreview() }
            .onChange(of: contrast) { _, _ in refreshPreview() }
            .onChange(of: saturation) { _, _ in refreshPreview() }
            .onChange(of: halation) { _, _ in refreshPreview() }
            .onChange(of: grain) { _, _ in refreshPreview() }
            .onChange(of: vignette) { _, _ in refreshPreview() }
            .onChange(of: recipeLightLeak) { _, _ in refreshPreview() }
            .onChange(of: recipeStarburst) { _, _ in refreshPreview() }
            .onChange(of: lightLeakEnabled) { _, _ in refreshPreview() }
            .onChange(of: starburstEnabled) { _, _ in refreshPreview() }
            .onChange(of: shareFrameStyle) { _, newStyle in
                shareBorderEnabled = (newStyle != .none)
                refreshPreview()
            }
            .onChange(of: activeTab) { _, _ in refreshPreview() }
            .sheet(isPresented: $showShareSheet) {
                if let shareCardImage, let sharedRecipeURL {
                    ActivityShareSheet(items: [shareCardImage, sharedRecipeURL]) { _ in showShareSheet = false }
                }
            }
            .pocketEdgeSwipeDismiss { dismiss() }
            .pocketPageEntrance()
        }
    }

    // MARK: - Studio Header

    private var studioHeader: some View {
        ZStack {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(CameraTheme.ink)
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.10), in: Circle())
                        .overlay { Circle().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Button {
                    editingID = nil
                    resetDraft()
                    withAnimation(.easeOut(duration: 0.14)) { activeTab = .tune }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                        Text("NEW")
                            .pocketFont(11.5, weight: .semibold)
                    }
                    .foregroundStyle(CameraTheme.accent)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(CameraTheme.accent.opacity(0.14), in: Capsule())
                    .overlay { Capsule().stroke(CameraTheme.accent.opacity(0.55), lineWidth: 0.75) }
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 2) {
                Text("RECIPE STUDIO")
                    .pocketFont(13.5, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                Text("BASE · \(baseLook.badgeCode)")
                    .pocketFont(8.5, weight: .bold, design: .monospaced)
                    .tracking(1.0)
                    .foregroundStyle(CameraTheme.accent)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(CameraTheme.panel)
        .overlay(alignment: .bottom) { Rectangle().fill(CameraTheme.line).frame(height: 0.5) }
    }

    // MARK: - Pinned Preview

    private var pinnedPreview: some View {
        let showsFramed = !isComparingOriginal && activeTab == .fx && shareFrameStyle != .none
        return ZStack(alignment: .bottomLeading) {
            let displayed = isComparingOriginal ? stockImage : previewImage
            CameraTheme.cameraWell
                .frame(maxWidth: .infinity)
                .frame(height: 220)
                .overlay {
                    if let displayed {
                        if showsFramed {
                            Image(uiImage: displayed)
                                .resizable()
                                .scaledToFit()
                                .padding(.vertical, 10)
                                .padding(.horizontal, 16)
                                .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                        } else {
                            Image(uiImage: displayed)
                                .resizable()
                                .scaledToFill()
                        }
                    } else {
                        ProgressView().tint(CameraTheme.accent)
                    }
                }
                .clipped()
                .animation(.easeOut(duration: 0.18), value: showsFramed)

            if !showsFramed {
                LinearGradient(
                    colors: [.clear, .black.opacity(0.76)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }

            VStack {
                HStack {
                    Text(isComparingOriginal ? "STOCK \(baseLook.badgeCode)" : draftRecipe.name.uppercased())
                        .pocketFont(8.5, weight: .bold, design: .monospaced)
                        .tracking(0.9)
                        .foregroundStyle(isComparingOriginal ? CameraTheme.ink : Color.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            isComparingOriginal ? Color.black.opacity(0.62) : CameraTheme.accent,
                            in: Capsule()
                        )
                    Spacer()
                    Text("HOLD TO COMPARE")
                        .pocketFont(8, weight: .semibold)
                        .foregroundStyle(CameraTheme.ink.opacity(0.9))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.52), in: Capsule())
                        .overlay { Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.5) }
                }
                .padding(11)
                Spacer()
                HStack(spacing: 8) {
                    Text("BASE · \(baseLook.badgeCode)")
                        .pocketFont(8.5, weight: .bold, design: .monospaced)
                        .tracking(1.0)
                        .foregroundStyle(CameraTheme.ink)
                    if recipeLightLeak || lightLeakEnabled {
                        miniBadge("LEAK")
                    }
                    if recipeStarburst || starburstEnabled {
                        miniBadge("STAR")
                    }
                    Spacer()
                    Text(shareFrameStyle.title)
                        .pocketFont(8.5, weight: .semibold)
                        .foregroundStyle(CameraTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.55), in: Capsule())
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 11)
            }
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
        }
        .contentShape(RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous))
        .onLongPressGesture(minimumDuration: 0.08, pressing: { pressing in
            withAnimation(.easeOut(duration: 0.14)) {
                isComparingOriginal = pressing
            }
        }, perform: {})
    }

    private var studioGuideBanner: some View {
        let message: LocalizedStringKey = switch activeTab {
        case .recipes:
            "Tap a recipe to apply it live to your camera, or tap NEW to craft your own."
        case .tune:
            "Drag sliders to fine-tune tones, then tap SAVE RECIPE to apply to shooting."
        case .fx:
            "Optical FX apply when shooting; paper border previews live and applies when sharing."
        }
        return HStack(spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CameraTheme.accent)
            Text(message)
                .pocketFont(12, weight: .medium)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 0.75)
        }
    }

    private func miniBadge(_ text: String) -> some View {
        Text(text)
            .pocketFont(7, weight: .bold, design: .monospaced)
            .tracking(0.6)
            .foregroundStyle(CameraTheme.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.62), in: Capsule())
            .overlay { Capsule().stroke(CameraTheme.accent.opacity(0.55), lineWidth: 0.6) }
    }

    // MARK: - Tabs

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(StudioTab.allCases) { tab in
                let selected = activeTab == tab
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { activeTab = tab }
                } label: {
                    Text(tab.title)
                        .pocketFont(12, weight: .semibold)
                        .foregroundStyle(selected ? Color.black : CameraTheme.muted)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(
                            selected ? CameraTheme.accent : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            CameraTheme.cameraWell,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
        }
    }

    private var recipesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            LazyVGrid(columns: columns, spacing: 10) {
                recipeCard(
                    title: String(localized: "Stock \(baseLook.badgeCode)"),
                    subtitle: String(localized: "Factory color, no shift"),
                    tags: [baseLook.badgeCode],
                    isActive: store.activeRecipeID == nil,
                    onTap: {
                        store.activeRecipeID = nil
                        editingID = nil
                        resetDraft()
                        refreshPreview()
                    },
                    onDelete: nil
                )

                ForEach(store.recipes) { recipe in
                    let isSelected = store.activeRecipeID == recipe.id
                    let tags = [
                        recipe.baseLook.badgeCode,
                        recipe.lightLeak ? "LEAK" : nil,
                        recipe.starburst ? "STAR" : nil,
                    ].compactMap { $0 }
                    let summary = String(
                        format: "W %+.0f · C %+.0f · G %.0f",
                        recipe.warmth * 100, recipe.contrast * 100, recipe.halation * 100
                    )
                    recipeCard(
                        title: recipe.name,
                        subtitle: summary,
                        tags: tags,
                        isActive: isSelected,
                        onTap: {
                            guard ProductAccess.canUseRecipeStudio(isFullUnlocked: isFullUnlocked) else {
                                onUpgrade()
                                return
                            }
                            if isSelected {
                                // Tap active recipe again to toggle back to pure stock body
                                store.activeRecipeID = nil
                                editingID = nil
                                resetDraft()
                            } else {
                                store.activeRecipeID = recipe.id
                                load(recipe)
                            }
                            refreshPreview()
                        },
                        onDelete: store.recipes.count > 1 ? { store.delete(recipe) } : nil
                    )
                }
            }
        }
    }

    private func recipeCard(
        title: String,
        subtitle: String,
        tags: [String],
        isActive: Bool,
        onTap: @escaping () -> Void,
        onDelete: (() -> Void)?
    ) -> some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(tags, id: \.self) { tag in
                        Text(tag)
                            .pocketFont(7.5, weight: .bold, design: .monospaced)
                            .tracking(0.5)
                            .foregroundStyle(isActive ? Color.black : CameraTheme.accent)
                            .padding(.horizontal, 7)
                            .frame(height: 18)
                            .background(
                                isActive ? CameraTheme.accent : CameraTheme.accent.opacity(0.14),
                                in: Capsule()
                            )
                    }
                    Spacer(minLength: 2)
                    if let onDelete {
                        Button(action: onDelete) {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(CameraTheme.muted)
                                .frame(width: 24, height: 24)
                                .background(Color.white.opacity(0.05), in: Circle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear.frame(width: 24, height: 24)
                    }
                }
                .frame(height: 24)

                Text(title)
                    .pocketFont(13.5, weight: .semibold)
                    .foregroundStyle(CameraTheme.ink)
                    .lineLimit(1)

                Text(subtitle)
                    .pocketFont(8.5, weight: .medium, design: .monospaced)
                    .foregroundStyle(CameraTheme.muted)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 96, maxHeight: 96, alignment: .leading)
            .background(
                isActive ? CameraTheme.accent.opacity(0.10) : CameraTheme.cameraWell,
                in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    .stroke(
                        isActive ? CameraTheme.accent : Color.white.opacity(0.08),
                        lineWidth: isActive ? 1.5 : 0.75
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var tuneTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                TextField("Recipe name (e.g. Midnight 04)", text: $editingName)
                    .pocketFont(13.5, weight: .medium)
                    .foregroundStyle(CameraTheme.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(
                        CameraTheme.cameraWell,
                        in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                            .stroke(Color.white.opacity(0.09), lineWidth: 0.75)
                    }

                Button {
                    resetSlidersOnly()
                } label: {
                    Text("RESET")
                        .pocketFont(11, weight: .semibold)
                        .foregroundStyle(CameraTheme.muted)
                        .padding(.horizontal, 14)
                        .frame(height: 42)
                        .background(
                            CameraTheme.cameraWell,
                            in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                                .stroke(Color.white.opacity(0.09), lineWidth: 0.75)
                        }
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 12) {
                sliderRow("WARMTH", value: $warmth, range: -1...1)
                sliderRow("CONTRAST", value: $contrast, range: -1...1)
                sliderRow("SATURATION", value: $saturation, range: -1...1)
                sliderRow("HALATION GLOW", value: $halation, range: 0...1)
                sliderRow("EXTRA GRAIN", value: $grain, range: 0...1)
                sliderRow("VIGNETTE", value: $vignette, range: 0...1)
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

            HStack(spacing: 8) {
                accessoryToggle("BAKE LIGHT LEAK", symbol: "flame.fill", isOn: $recipeLightLeak)
                accessoryToggle("BAKE STARBURST", symbol: "sparkles", isOn: $recipeStarburst)
            }
        }
    }

    private var fxTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("OPTICAL ACCESSORIES")
                    .pocketFont(8.5, weight: .bold, design: .monospaced)
                    .tracking(1.5)
                    .foregroundStyle(CameraTheme.muted)
                HStack(spacing: 10) {
                    accessoryToggle("LIGHT LEAK", symbol: "sun.max.fill", isOn: Binding(
                        get: { lightLeakEnabled },
                        set: { newValue in
                            if newValue && !ProductAccess.canUseRecipeStudio(isFullUnlocked: isFullUnlocked) {
                                onUpgrade()
                                return
                            }
                            lightLeakEnabled = newValue
                        }
                    ))
                    accessoryToggle("STARBURST", symbol: "sparkle", isOn: Binding(
                        get: { starburstEnabled },
                        set: { newValue in
                            if newValue && !ProductAccess.canUseRecipeStudio(isFullUnlocked: isFullUnlocked) {
                                onUpgrade()
                                return
                            }
                            starburstEnabled = newValue
                        }
                    ))
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("SHARE BORDER TEMPLATE")
                    .pocketFont(8.5, weight: .bold, design: .monospaced)
                    .tracking(1.5)
                    .foregroundStyle(CameraTheme.muted)

                let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(ShareFrameStyle.allCases) { style in
                        let selected = shareFrameStyle == style
                        Button {
                            if style != .none && !ProductAccess.canUseRecipeStudio(isFullUnlocked: isFullUnlocked) {
                                onUpgrade()
                                return
                            }
                            withAnimation(.easeOut(duration: 0.16)) {
                                shareFrameStyle = style
                                shareBorderEnabled = (style != .none)
                            }
                            showSavedToast(style == .none
                                ? String(localized: "BORDER OFF")
                                : String(localized: "BORDER · \(style.title)"))
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: frameSymbol(for: style))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(selected ? Color.black : CameraTheme.accent)
                                Text(style.title)
                                    .pocketFont(10, weight: .bold, design: .monospaced)
                                    .tracking(0.8)
                                    .foregroundStyle(selected ? Color.black : CameraTheme.ink)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 50)
                            .background(
                                selected ? CameraTheme.accent : CameraTheme.cameraWell,
                                in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                            )
                            .overlay {
                                if !selected {
                                    RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Sticky Footer

    private var studioFooter: some View {
        HStack(spacing: 10) {
            PocketButton(title: "SAVE RECIPE", filled: true) {
                guard ProductAccess.canUseRecipeStudio(isFullUnlocked: isFullUnlocked) else {
                    onUpgrade()
                    return
                }
                let saved = draftRecipe
                editingID = saved.id
                store.upsert(saved)
                lightLeakEnabled = saved.lightLeak
                starburstEnabled = saved.starburst
                showSavedToast("SAVED · \(saved.name.uppercased())")
            }
            PocketButton(title: "SHARE CARD", filled: false) {
                guard ProductAccess.canUseRecipeStudio(isFullUnlocked: isFullUnlocked) else {
                    onUpgrade()
                    return
                }
                let recipe = draftRecipe
                guard let url = CustomRecipeStore.shareURL(for: recipe) else {
                    showSavedToast("Recipe name is too long to share.")
                    return
                }
                editingID = recipe.id
                store.upsert(recipe)
                sharedRecipeURL = url
                shareCardImage = RecipeCardRenderer.render(recipe: recipe, sample: previewImage)
                TelemetryService.send("recipeShared", parameters: ["baseLook": recipe.baseLook.shortName])
                showShareSheet = true
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(CameraTheme.panel)
        .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
    }

    private func frameSymbol(for style: ShareFrameStyle) -> String {
        switch style {
        case .gallery: "rectangle.portrait.topthird.inset.filled"
        case .galleryDark: "rectangle.portrait.bottomthird.inset.filled"
        case .recipeCard: "qrcode.viewfinder"
        case .polaroid: "photo.artframe"
        case .filmStrip: "film"
        case .digicam: "rectangle.inset.filled"
        case .none: "square.dashed"
        }
    }

    private func accessoryToggle(_ title: LocalizedStringKey, symbol: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .pocketFont(8.5, weight: .bold, design: .monospaced)
                    .tracking(1.0)
            }
            .foregroundStyle(isOn.wrappedValue ? Color.black : CameraTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                isOn.wrappedValue ? CameraTheme.accent : CameraTheme.cameraWell,
                in: RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
            )
            .overlay {
                if !isOn.wrappedValue {
                    RoundedRectangle(cornerRadius: CameraTheme.controlRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func sliderRow(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .pocketFont(8.5, weight: .bold, design: .monospaced)
                    .tracking(1.0)
                    .foregroundStyle(CameraTheme.muted)
                Spacer()
                Text(String(format: "%+.0f%%", value.wrappedValue * 100))
                    .pocketFont(9, weight: .bold, design: .monospaced)
                    .foregroundStyle(CameraTheme.accent)
            }
            Slider(value: value, in: range)
                .tint(CameraTheme.accent)
        }
    }

    private func load(_ recipe: CustomRecipe) {
        editingID = recipe.id
        editingName = recipe.name
        warmth = recipe.warmth
        contrast = recipe.contrast
        saturation = recipe.saturation
        halation = recipe.halation
        grain = recipe.grain
        vignette = recipe.vignette
        recipeLightLeak = recipe.lightLeak
        recipeStarburst = recipe.starburst
    }

    private func resetDraft() {
        editingName = "\(baseLook.badgeCode) Custom"
        resetSlidersOnly()
    }

    private func resetSlidersOnly() {
        warmth = 0
        contrast = 0
        saturation = 0
        halation = 0
        grain = 0
        vignette = 0
        recipeLightLeak = false
        recipeStarburst = false
    }

    private func showSavedToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.16)) { savedToast = text }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            if savedToast == text {
                withAnimation(.easeOut(duration: 0.2)) { savedToast = nil }
            }
        }
    }

    private func refreshPreview() {
        let userPhoto = sampleImage
        guard let source = userPhoto ?? UIImage(named: "PaywallSample") ?? UIImage(named: "OnboardingProof") else { return }
        let alreadyGraded = (userPhoto != nil)
        let look = baseLook
        let recipe = draftRecipe
        let leak = recipe.lightLeak || lightLeakEnabled
        let star = recipe.starburst || starburstEnabled
        let applyPaper = (activeTab == .fx && shareFrameStyle != .none)
        let frameStyle = shareFrameStyle
        Task.detached(priority: .userInitiated) {
            let maxSide: CGFloat = 540
            let scale = min(1, maxSide / max(source.size.width, source.size.height))
            let sz = CGSize(width: max(1, source.size.width * scale), height: max(1, source.size.height * scale))
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            let small = UIGraphicsImageRenderer(size: sz, format: fmt).image { _ in
                source.draw(in: CGRect(origin: .zero, size: sz))
            }
            let graded = alreadyGraded ? small : (look.render(small, dateStamp: true, sensor: .generic) ?? small)
            var finalImg = RecipeFXPipeline.apply(
                to: graded,
                recipe: recipe,
                lightLeakOverride: leak,
                starburstOverride: star,
                context: Self.previewContext
            )
            if applyPaper {
                finalImg = StylizedFrameRenderer.render(
                    finalImg,
                    style: frameStyle,
                    camera: look,
                    date: Date(),
                    recipeName: recipe.name
                )
            }
            let rendered = finalImg
            await MainActor.run {
                stockImage = graded
                previewImage = rendered
            }
        }
    }
}

/// Review & export sheet for a freshly recorded real-time CCD video clip.
struct RecordedVideoReviewSheet: View {
    let url: URL
    let look: CCDLook
    let quality: CCDVideoQuality
    let onSave: (URL) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @State private var player: AVPlayer?
    @State private var isSaving = false
    @State private var isSaved = false
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ZStack {
                CameraTheme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    if let player {
                        VideoPlayer(player: player)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black)
                    } else {
                        Spacer()
                    }

                    VStack(spacing: 10) {
                        HStack {
                            Text(quality == .cinema24
                                 ? "AUREL 35MM · \(look.badgeCode) · \(quality.label)"
                                 : "CINE REC · \(look.badgeCode) · \(quality.label)")
                                .pocketFont(9, weight: .bold, design: .monospaced)
                                .tracking(1.2)
                                .foregroundStyle(CameraTheme.accent)
                            Spacer()
                        }

                        HStack(spacing: 8) {
                            PocketButton(title: isSaved ? "SAVED TO PHOTOS" : "SAVE VIDEO", filled: true) {
                                guard !isSaving && !isSaved else { return }
                                isSaving = true
                                Task {
                                    isSaved = await onSave(url)
                                    isSaving = false
                                    if isSaved {
                                        ReviewPromptCoordinator.requestIfEligible(delay: .milliseconds(900)) {
                                            requestReview()
                                        }
                                    }
                                }
                            }
                            .disabled(isSaving || isSaved)

                            PocketButton(title: "SHARE", filled: false) {
                                showShare = true
                            }
                        }
                    }
                    .padding(16)
                    .background(CameraTheme.panel)
                    .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { PocketDismissBar(label: "CLOSE") }
            .onAppear {
                let p = AVPlayer(url: url)
                player = p
                p.play()
            }
            .onDisappear {
                player?.pause()
                try? FileManager.default.removeItem(at: url)
            }
            .sheet(isPresented: $showShare) {
                ActivityShareSheet(items: [url]) { _ in showShare = false }
            }
        }
    }
}
