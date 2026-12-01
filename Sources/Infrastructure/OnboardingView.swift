import SwiftUI

/// First launch, one screen. The old three-page tour asked people to tap
/// "Continue" three times before they ever saw a shutter, and its artwork was a
/// deck of empty body cards — no evidence of what the cameras actually do.
/// This page shows the product's whole claim in one look: the same night frame
/// cut into three columns, graded by three different bodies. One action, and it
/// drops straight into the viewfinder.
struct PocketOnboardingView: View {
    let completion: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// A7 / N2 / M1 are the three whose difference reads instantly on one night
    /// frame: warm, green grain, silver mono. Names come from `CCDLook` so a
    /// rename here can never drift from the rest of the app.
    private let proofLooks: [CCDLook] = [.amber, .night, .mono]

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                CameraTheme.background.ignoresSafeArea()

                // Wide surfaces are the exception on an iPhone-only, portrait
                // app: a foldable's inner display and anything that reports a
                // regular width class. Accessibility text sizes always fall
                // back to the column, which scrolls instead of squeezing two
                // columns into a phone-sized height.
                if !dynamicTypeSize.isAccessibilitySize,
                   (horizontalSizeClass == .regular || proxy.size.width >= 700) {
                    wideLayout(size: proxy.size)
                } else {
                    compactLayout(size: proxy.size)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: layouts

    /// Phone: one column, picture first, action pinned to the bottom.
    private func compactLayout(size: CGSize) -> some View {
        let stripWidth = min(size.width, 520)
        // Large text needs the room more than the picture does: at
        // accessibility sizes the strip gives back a third of the page so the
        // claim and the three facts stay above the fold.
        let stripFraction: CGFloat = dynamicTypeSize.isAccessibilitySize ? 0.34 : 0.52
        let stripHeight = min(stripWidth * 470.0 / 430.0, size.height * stripFraction)

        return ScrollView(.vertical) {
            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 22)
                    .padding(.top, 6)

                proofStrip(width: stripWidth, height: stripHeight)
                    .padding(.top, 12)

                VStack(alignment: .leading, spacing: 0) {
                    proofCaption
                    cameraStyleStrip
                        .padding(.top, 14)
                    titleBlock
                        .padding(.top, 18)
                    factRow
                        .padding(.top, 20)
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ctaButton
                .frame(maxWidth: 640)
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 14)
                .background(CameraTheme.background)
        }
    }

    /// Tablet, foldable and landscape phone: evidence on the left, the claim
    /// and the single action on the right. The strip keeps its own aspect ratio
    /// so the three columns stay glued to their labels.
    private func wideLayout(size: CGSize) -> some View {
        let pad = max(32, min(size.width * 0.06, 96))
        let gap = max(24, min(size.width * 0.04, 64))
        let headerBlock: CGFloat = 34
        let stripWidth = min(
            size.width * 0.46,
            (size.height - pad * 2 - headerBlock) * 430.0 / 470.0,
            560
        )
        let stripHeight = stripWidth * 470.0 / 430.0

        return VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, pad)
                .padding(.bottom, 28)

            HStack(alignment: .center, spacing: gap) {
                VStack(alignment: .leading, spacing: 10) {
                    proofStrip(width: stripWidth, height: stripHeight)
                    proofCaption
                }
                .frame(maxWidth: stripWidth, alignment: .leading)

                VStack(alignment: .leading, spacing: 0) {
                    cameraStyleStrip
                        .padding(.bottom, 18)
                    titleBlock
                    factRow
                        .padding(.top, 24)
                    ctaButton
                        .padding(.top, 40)
                }
                .frame(maxWidth: 520, alignment: .leading)
            }
            .padding(.horizontal, pad)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, pad * 0.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("POCKET CCD")
                .pocketFont(9, weight: .bold, design: .monospaced)
                .tracking(2.4)
                .foregroundStyle(CameraTheme.ink)
            Spacer(minLength: 12)
            Text("One camera, one color")
                .pocketFont(9, weight: .bold, design: .monospaced)
                .tracking(1.4)
                .foregroundStyle(CameraTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    // MARK: proof

    /// The evidence, not a promise: one exposure, three bodies.
    private func proofStrip(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Image("OnboardingProof")
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.8)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: width, height: 78)
            .allowsHitTesting(false)

            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(proofLooks.enumerated()), id: \.element) { index, look in
                    if index > 0 {
                        Rectangle()
                            .fill(Color.black.opacity(0.5))
                            .frame(width: 1)
                            .frame(maxHeight: .infinity)
                    }
                    proofTag(look)
                }
            }
            .frame(width: width, height: height, alignment: .bottom)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Same night frame on A7, N2 and M1"))
    }

    private func proofTag(_ look: CCDLook) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(CameraTheme.color(for: look.accent))
                    .frame(width: 6, height: 6)
                Text(look.badgeCode)
                    .pocketFont(10, weight: .bold, design: .monospaced)
                    .foregroundStyle(CameraTheme.ink)
            }
            Text(look.personality)
                .pocketFont(9.5)
                .foregroundStyle(CameraTheme.ink.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var proofCaption: some View {
        HStack {
            Text("Same photo, only the body changed")
                .pocketFont(9, weight: .bold, design: .monospaced)
                .tracking(1.2)
                .foregroundStyle(CameraTheme.muted)
            Spacer(minLength: 10)
            Text("Sample frame")
                .pocketFont(9, weight: .bold, design: .monospaced)
                .tracking(1.2)
                .foregroundStyle(CameraTheme.muted.opacity(0.6))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.top, 10)
    }

    private var cameraStyleStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(CCDLook.allCases) { look in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(CameraTheme.color(for: look.accent))
                            .frame(width: 5, height: 5)
                        Text(look.badgeCode)
                            .pocketFont(8.5, weight: .bold, design: .monospaced)
                            .foregroundStyle(CameraTheme.accent)
                        Text(look.personality)
                            .pocketFont(10, weight: .semibold)
                            .foregroundStyle(CameraTheme.ink.opacity(0.9))
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(Color.white.opacity(0.06), in: Capsule())
                    .overlay { Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.5) }
                }
            }
        }
    }

    // MARK: copy

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("One photo,")
                .pocketFont(32, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            Text("\(CCDLook.allCases.count) camera styles.")
                .pocketFont(32, weight: .bold)
                .foregroundStyle(CameraTheme.accent)
            Text("Not a filter. Pick from CCDs, medium format, film stocks, cinema moods and instant film — viewfinder, shutter and photo share one color.")
                .pocketFont(13)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }

    private var factRow: some View {
        HStack(alignment: .top, spacing: 0) {
            fact("\(CCDLook.allCases.count) bodies", detail: "CCD, film, cinema & instant")
            factDivider
            if PurchaseStore.shared.isFullUnlocked {
                fact("Full unlocked", detail: "all pro bodies ready")
            } else if PurchaseStore.shared.hasCheckedEntitlements {
                fact("\(FreeTrialAllowance.totalFreeShots) free shots", detail: "across all pro bodies")
            } else {
                ProgressView().frame(maxWidth: .infinity).accessibilityLabel(Text("Checking purchases"))
            }
            factDivider
            fact("On device", detail: "no account, no upload")
        }
        .padding(.top, 15)
        .overlay(alignment: .top) {
            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
        }
    }

    private func fact(_ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .pocketFont(11, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .pocketFont(8.5, weight: .bold, design: .monospaced)
                .tracking(0.6)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 8)
    }

    private var factDivider: some View {
        Rectangle()
            .fill(CameraTheme.line.opacity(0.45))
            .frame(width: 1, height: 36)
    }

    // MARK: action

    private var ctaButton: some View {
        VStack(spacing: 10) {
            Button {
                ProductMetrics.record(.onboardingCompleted)
                completion()
            } label: {
                HStack(spacing: 8) {
                    Text("Shoot your first photo on A7")
                        .pocketFont(14, weight: .semibold)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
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

            Text("Opens straight into the camera")
                .pocketFont(9, weight: .bold, design: .monospaced)
                .tracking(1.2)
                .foregroundStyle(CameraTheme.muted)
        }
    }
}

