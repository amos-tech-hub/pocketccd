import SwiftUI
import UIKit

/// First launch, one clean editorial screen.
/// Shows one sunlit candid frame graded live by Aurel's real Display P3 film
/// engine across three signature bodies (S9 Cine, Gold 200, Silver Mono) in a
/// tactile fanned card deck — no harsh face-slicing, no clutter, one tap to shoot.
struct PocketOnboardingView: View {
    let completion: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let showcaseLooks: [CCDLook] = [.filmLook, .kodakGold, .mono]
    @State private var selectedIndex: Int = 1 // Gold 200 center hero
    @State private var renderedSamples: [CCDLook: UIImage] = [:]

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                AurelAmbientBackground(intensity: 1.2)

                if !dynamicTypeSize.isAccessibilitySize,
                   (horizontalSizeClass == .regular || proxy.size.width >= 700) {
                    wideLayout(size: proxy.size)
                } else {
                    compactLayout(size: proxy.size)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await renderShowcaseSamples()
        }
    }

    // MARK: - Live Display P3 Showcase Render

    private func renderShowcaseSamples() async {
        guard renderedSamples.isEmpty else { return }
        let base = UIImage(named: "PaywallSample") ?? UIImage(named: "OnboardingProof")
        guard let source = base else { return }
        let looks = showcaseLooks

        let results: [CCDLook: UIImage] = await Task.detached(priority: .userInitiated) {
            // Downscale once for instant (<100ms) low-memory rendering even on iPhone XR
            let targetMax: CGFloat = 720
            let scale = min(1.0, targetMax / max(source.size.width, source.size.height))
            let previewBase: UIImage
            if scale < 0.99 {
                let newSize = CGSize(width: round(source.size.width * scale), height: round(source.size.height * scale))
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                previewBase = UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
                    source.draw(in: CGRect(origin: .zero, size: newSize))
                }
            } else {
                previewBase = source
            }

            var output: [CCDLook: UIImage] = [:]
            for look in looks {
                if let graded = look.render(
                    previewBase,
                    dateStamp: false,
                    aspectRatio: .fourThree,
                    wideGamut: true
                ) {
                    output[look] = graded
                }
            }
            return output
        }.value

        await MainActor.run {
            withAnimation(.easeOut(duration: 0.25)) {
                renderedSamples = results
            }
        }
    }

    // MARK: - Layouts

    private func compactLayout(size: CGSize) -> some View {
        let deckHeight = min(
            size.height * (dynamicTypeSize.isAccessibilitySize ? 0.34 : 0.48),
            410
        )

        return VStack(spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 10)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    filmCardDeck(width: min(size.width, 520), height: deckHeight)
                        .padding(.top, 14)

                    lookSwitcherPills
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)

                    titleBlock
                        .padding(.horizontal, 24)
                        .padding(.top, 22)

                    trustRow
                        .padding(.horizontal, 24)
                        .padding(.top, 18)
                }
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ctaButton
                .frame(maxWidth: 640)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 16)
                .background(
                    LinearGradient(
                        colors: [CameraTheme.background.opacity(0), CameraTheme.background.opacity(0.95), CameraTheme.background],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
    }

    private func wideLayout(size: CGSize) -> some View {
        let pad = max(32, min(size.width * 0.06, 88))
        let deckWidth = min(size.width * 0.46, 520)
        let deckHeight = min(size.height * 0.66, 520)

        return VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, pad)
                .padding(.bottom, 24)

            HStack(alignment: .center, spacing: 40) {
                VStack(spacing: 16) {
                    filmCardDeck(width: deckWidth, height: deckHeight)
                    lookSwitcherPills
                }
                .frame(width: deckWidth)

                VStack(alignment: .leading, spacing: 0) {
                    titleBlock
                    trustRow
                        .padding(.top, 22)
                    ctaButton
                        .padding(.top, 34)
                }
                .frame(maxWidth: 460, alignment: .leading)
            }
            .padding(.horizontal, pad)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("AUREL")
                .pocketFont(10, weight: .bold, design: .monospaced)
                .tracking(3.0)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 12)
            Text("35MM · P3")
                .pocketFont(9, weight: .semibold, design: .monospaced)
                .tracking(1.6)
                .foregroundStyle(CameraTheme.muted)
        }
    }

    // MARK: - Interactive 3-Card Film Deck

    private func filmCardDeck(width: CGFloat, height: CGFloat) -> some View {
        let cardHeight = max(height - 16, 200)
        let cardWidth = min(cardHeight * 0.74, width * 0.64)
        let sideOffset = min(cardWidth * 0.42, (width - cardWidth) * 0.44 + 28)

        return ZStack {
            ForEach(Array(showcaseLooks.enumerated()), id: \.element) { idx, look in
                let rel = relativeSlot(for: idx) // -1 left, 0 center, +1 right
                let isCenter = rel == 0

                filmCard(look: look, isCenter: isCenter, width: cardWidth, height: cardHeight)
                    .scaleEffect(isCenter ? 1.0 : 0.87)
                    .rotationEffect(.degrees(Double(rel) * 6.5))
                    .offset(x: CGFloat(rel) * sideOffset, y: isCenter ? 0 : 12)
                    .opacity(isCenter ? 1.0 : 0.82)
                    .zIndex(isCenter ? 3 : (rel == -1 ? 1 : 2))
                    .onTapGesture {
                        selectLook(idx)
                    }
            }
        }
        .frame(width: width, height: height)
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    if value.translation.width < -28 {
                        selectLook((selectedIndex + 1) % showcaseLooks.count)
                    } else if value.translation.width > 28 {
                        selectLook((selectedIndex - 1 + showcaseLooks.count) % showcaseLooks.count)
                    }
                }
        )
    }

    private func relativeSlot(for index: Int) -> Int {
        let count = showcaseLooks.count
        let diff = (index - selectedIndex + count) % count
        if diff == 0 { return 0 }
        return diff == 1 ? 1 : -1
    }

    private func selectLook(_ idx: Int) {
        guard idx != selectedIndex else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
            selectedIndex = idx
        }
    }

    private func filmCard(look: CCDLook, isCenter: Bool, width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let graded = renderedSamples[look] {
                    Image(uiImage: graded)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image("OnboardingProof")
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: width, height: height)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.62)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 66)
            .allowsHitTesting(false)

            HStack(spacing: 6) {
                Circle()
                    .fill(CameraTheme.color(for: look.accent))
                    .frame(width: 6, height: 6)
                Text(look.badgeCode)
                    .pocketFont(10, weight: .bold, design: .monospaced)
                    .foregroundStyle(.white)
                Text(look.personality)
                    .pocketFont(10, weight: .medium)
                    .foregroundStyle(.white.opacity(0.82))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay {
                Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.5)
            }
            .padding(12)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    isCenter ? Color.white.opacity(0.24) : Color.white.opacity(0.10),
                    lineWidth: isCenter ? 1.0 : 0.6
                )
        }
        .shadow(color: .black.opacity(isCenter ? 0.55 : 0.30), radius: isCenter ? 24 : 12, x: 0, y: isCenter ? 12 : 6)
    }

    private var lookSwitcherPills: some View {
        HStack(spacing: 8) {
            ForEach(Array(showcaseLooks.enumerated()), id: \.element) { idx, look in
                let active = idx == selectedIndex
                Button {
                    selectLook(idx)
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(CameraTheme.color(for: look.accent))
                            .frame(width: 5, height: 5)
                        Text(look.badgeCode)
                            .pocketFont(9.5, weight: .bold, design: .monospaced)
                    }
                    .foregroundStyle(active ? .black : CameraTheme.ink.opacity(0.75))
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(
                        active ? CameraTheme.accent : Color.white.opacity(0.07),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Editorial Copy

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Shot on iPhone,")
                .pocketFont(32, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            Text("feels like 35mm.")
                .pocketFont(32, weight: .bold)
                .foregroundStyle(CameraTheme.accent)
            Text("22 iconic 35mm film & cinema cameras. Natural skin, luminous light, straight from the shutter.")
                .pocketFont(13.5)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }

    private var trustRow: some View {
        HStack(spacing: 10) {
            trustBadge("\(CCDLook.allCases.count) cameras")
            Text("·").foregroundStyle(CameraTheme.muted.opacity(0.5))
            if PurchaseStore.shared.isFullUnlocked {
                trustBadge("Full unlocked")
            } else {
                trustBadge("5 free forever")
            }
            Text("·").foregroundStyle(CameraTheme.muted.opacity(0.5))
            trustBadge("100% private")
        }
        .pocketFont(10.5, weight: .semibold, design: .monospaced)
        .foregroundStyle(CameraTheme.ink.opacity(0.72))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func trustBadge(_ text: LocalizedStringKey) -> some View {
        Text(text)
    }

    // MARK: - CTA

    private var ctaButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            ShootingIdentity.remember(look: .kodakGold)
            ProductMetrics.record(.onboardingCompleted)
            completion()
        } label: {
            HStack(spacing: 8) {
                Text("Start Shooting")
                    .pocketFont(15, weight: .semibold)
                Image(systemName: "arrow.right")
                    .font(.system(size: 13.5, weight: .semibold))
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                CameraTheme.accent,
                in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
