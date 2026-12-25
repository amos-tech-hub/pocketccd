import StoreKit
import SwiftUI

enum PaywallSource: String {
    case onboarding, recipeLink, recipeStudio, settings, trialResult, camera, roll
}

struct UpgradeView: View {
    @Bindable var store: PurchaseStore
    let source: PaywallSource
    var initialLook: CCDLook? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var selectedLook: CCDLook
    @State private var selectedPlan: PocketPlan = .lifetime
    @State private var renderedSamples: [CCDLook: UIImage] = [:]
    @State private var showOfferCodeSheet = false

    private static let privacyURL = URL(string: "https://pocketccd.doublenine.work/privacy.html")!
    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    init(store: PurchaseStore, source: PaywallSource, initialLook: CCDLook? = nil) {
        self.store = store
        self.source = source
        self.initialLook = initialLook
        let defaultLook = initialLook ?? .leica
        _selectedLook = State(initialValue: defaultLook.isFree ? .leica : defaultLook)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AurelAmbientBackground(intensity: 1.05)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PaywallHeroPreview(
                            look: selectedLook,
                            image: renderedSamples[selectedLook],
                            isLocked: !ProductAccess.canUse(selectedLook, isFullUnlocked: store.isFullUnlocked)
                        )

                        LookPreviewDeck(
                            isFullUnlocked: store.isFullUnlocked,
                            selectedLook: $selectedLook,
                            samples: renderedSamples
                        )
                        .frame(maxWidth: .infinity)

                        PocketPageTitle(
                            title: "Make Every Shot Feel Like Real Film",
                            subtitle: store.isEligibleForYearlyFreeTrial && store.yearlyFreeTrialDays != nil
                                ? "Unlock all \(CCDLook.allCases.count) film & cinema cameras, Film Live Photos, custom recipes, and gallery frames — free for \(store.yearlyFreeTrialDays ?? 3) days, or own it forever."
                                : "Unlock all \(CCDLook.allCases.count) film & cinema cameras, Film Live Photos, custom recipes, and gallery frames — yearly or pay once, own forever."
                        )

                        if !store.isFullUnlocked {
                            planPicker
                        }

                        PocketGroup("INCLUDED IN AUREL FULL") {
                            PocketLabeledRow(
                                title: "All \(CCDLook.allCases.count) Film, Cinema & Classic Cameras",
                                detail: "35mm negatives, daylight cinema, medium-format portraits, monochrome street & instant film — plus every future camera.",
                                symbol: "camera.filters",
                                showsChevron: false
                            )
                            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 0.75)
                            PocketLabeledRow(
                                title: "Stabilized 24fps Cinema & Film Live Photos",
                                detail: "Record stabilized 35mm cinema clips and living film moments with sound — zero post-editing.",
                                symbol: "video.fill",
                                showsChevron: false
                            )
                            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 0.75)
                            PocketLabeledRow(
                                title: "Custom Film Recipes & Scannable QR Cards",
                                detail: "Craft your own signature look with subtle light leaks and share scannable recipe cards with friends.",
                                symbol: "slider.horizontal.3",
                                showsChevron: false
                            )
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            if store.isEligibleForYearlyFreeTrial, let days = store.yearlyFreeTrialDays {
                                PocketFootnote("Yearly plan starts with a \(days)-day free trial and renews automatically at \(yearlyPriceLabel)/year unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in Apple Account Settings. Lifetime is a one-time non-consumable purchase that never expires.")
                            } else {
                                PocketFootnote("Yearly plan bills at \(yearlyPriceLabel)/year and renews automatically unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in Apple Account Settings. Lifetime is a one-time non-consumable purchase that never expires.")
                            }
                            HStack(spacing: 16) {
                                Link("Privacy Policy", destination: Self.privacyURL)
                                Link("Terms of Use", destination: Self.termsURL)
                            }
                            .pocketFont(9, weight: .bold, design: .monospaced)
                            .tracking(0.8)
                            .foregroundStyle(CameraTheme.accent)
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 12)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { PocketDismissBar(label: "DONE") }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                paywallFooter
            }
            .pocketSwipeBack()
            .pocketEdgeSwipeDismiss { dismiss() }
        }
        .onChange(of: store.isFullUnlocked) { _, unlocked in
            if unlocked { dismiss() }
        }
        .task {
            ProductMetrics.record(.paywallViewed, parameters: [
                "source": source.rawValue,
                "look": selectedLook.badgeCode,
            ])
            async let loadTask: Void = store.loadProduct()
            async let refreshTask: Void = store.refreshEntitlements()
            await renderPaywallSamples()
            _ = await (loadTask, refreshTask)
        }
        .overlay {
            PocketAlert(
                title: "AUREL",
                message: store.purchaseMessage ?? "",
                isPresented: Binding(
                    get: { store.purchaseMessage != nil },
                    set: { if !$0 { store.dismissMessage() } }
                )
            )
        }
        .offerCodeRedemption(isPresented: $showOfferCodeSheet) { result in
            Task { await store.handleOfferCodeRedemption(result, source: source) }
        }
    }

    private var yearlyPriceLabel: String {
        store.yearlyProduct?.displayPrice ?? "$6.99"
    }

    private var lifetimePriceLabel: String {
        store.fullProduct?.displayPrice ?? "$9.99"
    }

    private var planPicker: some View {
        let trialDays = store.isEligibleForYearlyFreeTrial ? store.yearlyFreeTrialDays : nil
        return HStack(spacing: 10) {
            planCard(
                plan: .lifetime,
                badge: "PAY ONCE",
                title: "LIFETIME",
                price: lifetimePriceLabel,
                cadence: "one-time",
                detail: "No subscription, forever"
            )
            planCard(
                plan: .yearly,
                badge: trialDays.map { "\($0)-DAY FREE TRIAL" } ?? "YEARLY PASS",
                title: "YEARLY",
                price: yearlyPriceLabel,
                cadence: "/ year",
                detail: trialDays.map { "\($0) days free, cancel anytime" } ?? "Cancel anytime in Apple Account"
            )
        }
    }

    private func planCard(
        plan: PocketPlan,
        badge: LocalizedStringKey,
        title: LocalizedStringKey,
        price: String,
        cadence: LocalizedStringKey,
        detail: LocalizedStringKey
    ) -> some View {
        let isSelected = selectedPlan == plan
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { selectedPlan = plan }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(badge)
                    .pocketFont(7.5, weight: .bold, design: .monospaced)
                    .tracking(0.6)
                    .foregroundStyle(isSelected ? Color.black : CameraTheme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        isSelected ? CameraTheme.accent : CameraTheme.accent.opacity(0.14),
                        in: Capsule()
                    )

                Text(title)
                    .pocketFont(10.5, weight: .semibold)
                    .foregroundStyle(CameraTheme.muted)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(price)
                        .pocketFont(20, weight: .bold)
                        .foregroundStyle(CameraTheme.ink)
                    Text(cadence)
                        .pocketFont(9, weight: .semibold, design: .monospaced)
                        .foregroundStyle(CameraTheme.muted)
                }

                Text(detail)
                    .pocketFont(10.5)
                    .foregroundStyle(CameraTheme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                isSelected ? CameraTheme.accent.opacity(0.10) : CameraTheme.cameraWell,
                in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                    .stroke(
                        isSelected ? CameraTheme.accent : Color.white.opacity(0.08),
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var paywallFooter: some View {
        VStack(spacing: 8) {
            if store.isFullUnlocked {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(CameraTheme.accent)
                    Text("Aurel Full unlocked")
                        .pocketFont(10, weight: .bold, design: .monospaced)
                        .tracking(1.2)
                        .foregroundStyle(CameraTheme.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(
                    CameraTheme.accent.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: CameraTheme.cardRadius, style: .continuous)
                        .stroke(CameraTheme.accent.opacity(0.75), lineWidth: 1)
                }
            } else {
                PocketButton(title: purchaseTitle, filled: true) {
                    Task { await store.purchase(selectedPlan, source: source) }
                }
                .disabled(store.isLoading || store.isPurchasing)

                HStack(spacing: 12) {
                    Text(selectedPlan == .yearly
                         ? (store.isEligibleForYearlyFreeTrial && store.yearlyFreeTrialDays != nil
                            ? String(localized: "3 DAYS FREE · THEN \(yearlyPriceLabel)/YR")
                            : String(localized: "Cancel anytime in Apple Account"))
                         : String(localized: "ONE-TIME · NO SUBSCRIPTION"))
                        .pocketFont(8, weight: .bold, design: .monospaced)
                        .tracking(0.9)
                        .foregroundStyle(CameraTheme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Button {
                        showOfferCodeSheet = true
                    } label: {
                        Text(String(localized: "REDEEM"))
                            .pocketFont(8.5, weight: .bold, design: .monospaced)
                            .tracking(1.4)
                            .foregroundStyle(CameraTheme.ink.opacity(0.8))
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isPurchasing || store.isLoading)
                    Text("·")
                        .pocketFont(8.5, weight: .bold, design: .monospaced)
                        .foregroundStyle(CameraTheme.muted.opacity(0.6))
                    Button {
                        Task { await store.restorePurchases(source: source) }
                    } label: {
                        HStack(spacing: 5) {
                            if store.isRestoring {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(CameraTheme.muted)
                            }
                            Text(store.isRestoring
                                 ? String(localized: "RESTORING…")
                                 : String(localized: "RESTORE"))
                                .pocketFont(8.5, weight: .bold, design: .monospaced)
                                .tracking(1.4)
                                .foregroundStyle(CameraTheme.ink.opacity(0.8))
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isRestoring || store.isLoading)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(CameraTheme.panel)
        .overlay(alignment: .top) { Rectangle().fill(CameraTheme.line).frame(height: 1) }
    }

    private static let featuredPaywallLooks: [CCDLook] = [.leica, .medium, .pocket4, .filmLook, .seagull, .portrait, .instant, .mono]

    private func renderPaywallSamples() async {
        guard renderedSamples.isEmpty else { return }
        let base = UIImage(named: "PaywallSample") ?? UIImage(named: "OnboardingProof")
        guard let source = base else { return }
        let isConstrained = DeviceMemoryTier.isConstrainedMemory
        // Pre-render the active look plus flagship locked bodies first so the
        // paywall opens smoothly without blocking or spiking RAM on older iPhones.
        var initialLooks: [CCDLook] = [selectedLook]
        for look in Self.featuredPaywallLooks where !initialLooks.contains(look) {
            initialLooks.append(look)
        }
        let remainingLooks = CCDLook.allCases.filter { !initialLooks.contains($0) }

        guard !Task.isCancelled else { return }
        let resizeTask = Task.detached(priority: .userInitiated) { () -> UIImage in
            let maxSide: CGFloat = isConstrained ? 400 : 540
            let scale = min(1, maxSide / max(source.size.width, source.size.height))
            let targetSize = CGSize(width: max(1, source.size.width * scale), height: max(1, source.size.height * scale))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
                source.draw(in: CGRect(origin: .zero, size: targetSize))
            }
        }
        let small = await withTaskCancellationHandler {
            await resizeTask.value
        } onCancel: {
            resizeTask.cancel()
        }
        guard !Task.isCancelled else { return }

        let firstTask = Task.detached(priority: .userInitiated) { () -> [CCDLook: UIImage] in
            var map: [CCDLook: UIImage] = [:]
            for look in initialLooks {
                if Task.isCancelled { break }
                if let rendered = look.render(small, dateStamp: true, sensor: .generic) {
                    map[look] = rendered
                }
            }
            return map
        }
        let firstBatch = await withTaskCancellationHandler {
            await firstTask.value
        } onCancel: {
            firstTask.cancel()
        }
        guard !Task.isCancelled else { return }

        withAnimation(.easeOut(duration: 0.2)) {
            renderedSamples = firstBatch
        }

        // On 3–4GB older iPhones, skip eager background rendering of all 14
        // remaining bodies to keep memory headroom safe.
        guard !isConstrained else { return }

        // Fill in the remaining previews gently at low priority so every card
        // stays interactive without delaying initial presentation.
        let secondTask = Task.detached(priority: .utility) { () -> [CCDLook: UIImage] in
            var map: [CCDLook: UIImage] = [:]
            for look in remainingLooks {
                if Task.isCancelled { break }
                if let rendered = look.render(small, dateStamp: true, sensor: .generic) {
                    map[look] = rendered
                }
            }
            return map
        }
        let secondBatch = await withTaskCancellationHandler {
            await secondTask.value
        } onCancel: {
            secondTask.cancel()
        }
        guard !Task.isCancelled else { return }

        withAnimation(.easeOut(duration: 0.2)) {
            renderedSamples.merge(secondBatch) { current, _ in current }
        }
    }

    private var purchaseTitle: String {
        if store.isLoading { return String(localized: "CHECKING…") }
        switch selectedPlan {
        case .yearly:
            if let product = store.yearlyProduct {
                if store.isEligibleForYearlyFreeTrial, let days = store.yearlyFreeTrialDays {
                    return String(localized: "START \(days)-DAY FREE TRIAL")
                }
                return String(localized: "UNLOCK YEARLY · \(product.displayPrice)")
            }
        case .lifetime:
            if let product = store.fullProduct {
                return String(localized: "UNLOCK FOREVER · \(product.displayPrice)")
            }
        }
        if store.storeReachable == false { return String(localized: "TRY AGAIN") }
        return String(localized: "CHECK AVAILABILITY")
    }
}

private struct PaywallHeroPreview: View {
    let look: CCDLook
    let image: UIImage?
    let isLocked: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 250)
                    .clipped()
            } else {
                Rectangle()
                    .fill(CameraTheme.cameraWell)
                    .frame(maxWidth: .infinity)
                    .frame(height: 250)
                    .overlay { ProgressView().tint(CameraTheme.accent) }
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.82)],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(CameraTheme.color(for: look.accent))
                            .frame(width: 7, height: 7)
                        Text(look.personality)
                            .pocketFont(13, weight: .bold)
                            .foregroundStyle(CameraTheme.ink)
                        Text(look.badgeCode)
                            .pocketFont(9, weight: .bold, design: .monospaced)
                            .tracking(0.8)
                            .foregroundStyle(CameraTheme.accent)
                    }
                    Text(look.summary)
                        .pocketFont(12)
                        .foregroundStyle(CameraTheme.ink.opacity(0.86))
                        .lineLimit(2)
                }
                Spacer(minLength: 6)
                Text(LocalizedStringKey(isLocked ? "PRO BODY" : "FREE"))
                    .pocketFont(8, weight: .bold, design: .monospaced)
                    .tracking(1.0)
                    .foregroundStyle(isLocked ? Color.black : CameraTheme.ink)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(
                        isLocked ? CameraTheme.accent : Color.black.opacity(0.58),
                        in: Capsule()
                    )
            }
            .padding(14)
        }
        .clipShape(RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
        }
        .animation(.easeOut(duration: 0.18), value: look)
    }
}

private struct LookPreviewDeck: View {
    let isFullUnlocked: Bool
    @Binding var selectedLook: CCDLook
    let samples: [CCDLook: UIImage]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(CCDLook.allCases) { look in
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { selectedLook = look }
                    } label: {
                        LookPreviewCard(
                            look: look,
                            sample: samples[look],
                            isSelected: selectedLook == look,
                            isLocked: !ProductAccess.canUse(look, isFullUnlocked: isFullUnlocked)
                        )
                        .frame(width: 78)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
        .animation(.easeOut(duration: 0.2), value: isFullUnlocked)
    }
}

private struct LookPreviewCard: View {
    let look: CCDLook
    let sample: UIImage?
    let isSelected: Bool
    let isLocked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack {
                if let sample {
                    Image(uiImage: sample)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle().fill(gradient)
                }
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSelected ? CameraTheme.accent : Color.white.opacity(0.12), lineWidth: isSelected ? 2 : 0.75)

                if isLocked {
                    VStack {
                        HStack {
                            Spacer(minLength: 0)
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.95))
                                .padding(5)
                                .background(Color.black.opacity(0.55), in: Circle())
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(5)
                }
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            Text(look.personality)
                .pocketFont(9, weight: .semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(isSelected ? CameraTheme.accent : (isLocked ? CameraTheme.muted : CameraTheme.ink))
            Text(look.badgeCode)
                .pocketFont(7, weight: .bold, design: .monospaced)
                .tracking(0.8)
                .foregroundStyle(CameraTheme.muted)
        }
    }

    private var gradient: LinearGradient {
        switch look {
        case .amber:
            LinearGradient(
                colors: [Color(red: 0.98, green: 0.74, blue: 0.38), Color(red: 0.34, green: 0.17, blue: 0.07)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .party:
            // Harsh flash: a hot white core falling to black.
            LinearGradient(
                colors: [Color(red: 0.96, green: 0.95, blue: 0.92), Color(red: 0.16, green: 0.03, blue: 0.05)],
                startPoint: .top, endPoint: .bottom
            )
        case .chrome:
            LinearGradient(
                colors: [Color(red: 0.66, green: 0.84, blue: 0.96), Color(red: 0.10, green: 0.16, blue: 0.22)],
                startPoint: .top, endPoint: .bottom
            )
        case .night:
            LinearGradient(
                colors: [Color(red: 0.88, green: 0.36, blue: 0.58), Color(red: 0.06, green: 0.10, blue: 0.09)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .negative:
            LinearGradient(
                colors: [Color(red: 0.22, green: 0.78, blue: 0.72), Color(red: 0.08, green: 0.24, blue: 0.28)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .medium:
            LinearGradient(
                colors: [Color(red: 0.94, green: 0.56, blue: 0.24), Color(red: 0.12, green: 0.13, blue: 0.15)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .glow:
            LinearGradient(
                colors: [Color(red: 0.98, green: 0.82, blue: 0.88), Color(red: 0.26, green: 0.30, blue: 0.38)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .compact:
            LinearGradient(
                colors: [Color(red: 0.62, green: 0.86, blue: 0.98), Color(red: 0.16, green: 0.26, blue: 0.36)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .portrait:
            LinearGradient(
                colors: [Color(red: 0.98, green: 0.80, blue: 0.84), Color(red: 0.28, green: 0.18, blue: 0.22)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .street:
            LinearGradient(
                colors: [Color(red: 0.72, green: 0.78, blue: 0.78), Color(red: 0.12, green: 0.15, blue: 0.16)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .fujiNeg:
            LinearGradient(
                colors: [Color(red: 0.94, green: 0.74, blue: 0.36), Color(red: 0.12, green: 0.22, blue: 0.18)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .fujiReala:
            LinearGradient(
                colors: [Color(red: 0.88, green: 0.68, blue: 0.44), Color(red: 0.16, green: 0.18, blue: 0.22)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .filmLook:
            LinearGradient(
                colors: [Color(red: 0.42, green: 0.72, blue: 0.90), Color(red: 0.08, green: 0.14, blue: 0.22)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .cinema:
            LinearGradient(
                colors: [Color(red: 0.24, green: 0.80, blue: 0.68), Color(red: 0.06, green: 0.14, blue: 0.14)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .instant:
            LinearGradient(
                colors: [Color(red: 0.86, green: 0.76, blue: 0.92), Color(red: 0.22, green: 0.18, blue: 0.28)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .kodak645:
            LinearGradient(
                colors: [Color(red: 0.96, green: 0.78, blue: 0.32), Color(red: 0.14, green: 0.16, blue: 0.22)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .nostalgic:
            LinearGradient(
                colors: [Color(red: 0.96, green: 0.66, blue: 0.34), Color(red: 0.20, green: 0.14, blue: 0.12)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .leica:
            LinearGradient(
                colors: [Color(red: 0.86, green: 0.22, blue: 0.20), Color(red: 0.08, green: 0.08, blue: 0.10)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .seagull:
            LinearGradient(
                colors: [Color(red: 0.94, green: 0.80, blue: 0.50), Color(red: 0.22, green: 0.18, blue: 0.14)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .pocket4:
            LinearGradient(
                colors: [Color(red: 0.42, green: 0.78, blue: 0.98), Color(red: 0.12, green: 0.18, blue: 0.26)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .kodakGold:
            LinearGradient(
                colors: [Color(red: 0.98, green: 0.76, blue: 0.18), Color(red: 0.28, green: 0.16, blue: 0.06)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .mono:
            LinearGradient(colors: [Color(white: 0.88), Color(white: 0.12)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct PocketPrivacyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PocketPageTitle(
                    title: "Privacy",
                    subtitle: "On-device by default. No account, no ad SDKs."
                )
                PocketGroup("YOUR PHOTOS") {
                    PocketLabeledRow(title: "Camera processing happens on this device", symbol: "iphone", showsChevron: false)
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    PocketLabeledRow(title: "Aurel uses add-only access when saving to Photos", symbol: "photo.badge.plus")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    PocketLabeledRow(title: "Local backups stay in files you choose", symbol: "externaldrive")
                }
                PocketGroup("DATA") {
                    VStack(alignment: .leading, spacing: 10) {
                        PocketFootnote("Aurel does not create an account, upload your photos, or run advertising SDKs. Anonymous, non-linked feature events are collected only to improve reliability and camera performance.")
                        PocketFootnote("Purchases are processed by Apple. Aurel reads the current entitlement only to unlock Aurel Full.")
                    }
                    .padding(12)
                }
                PocketGroup("PERMISSIONS") {
                    VStack(alignment: .leading, spacing: 10) {
                        PocketFootnote("Camera is required for capture. Microphone is used only for video and Film Live Photos with sound. Local Network is used only when you start paired capture.")
                        PocketFootnote("Location is written to a photo only when the Location tag switch is on.")
                    }
                    .padding(12)
                }
            }
            .padding(16)
        }
        .background { AurelAmbientBackground(intensity: 0.72) }
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
    }
}

struct PocketCameraGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PocketPageTitle(
                    title: "Camera Guide",
                    subtitle: "Every body, its own character — one roll."
                )
                PocketGroup("HOW TO USE") {
                    guideRow("Choose by light", "Tap the camera body at bottom right and filter by Sunny, Snow/Overcast, Portrait, or Night to match the light in one tap.", "sun.max.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Hold to compare", "Press and hold any captured photo in preview to compare the raw iPhone frame with your 35mm film render.", "hand.tap.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Film Live Photo", "Toggle the top-left Live icon to capture motion and sound. In Film Roll, tap LIVE or long-press the photo to replay.", "livephoto")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Home & Lock widgets", "Add the 2-body or 4-body Aurel widget to your Home Screen to jump straight into your favorite camera.", "square.grid.2x2.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Film Roll & EXIF", "Multi-select in Film Roll to batch save, share, or delete. Swipe up on any saved photo in Apple Photos to see its body and recipe in Caption.", "film.stack")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Recipes & QR", "Tap FX to fine-tune warmth, grain, and halation, then export a scannable QR card so friends can shoot the exact same look.", "qrcode.viewfinder")
                }
                PocketGroup("CAMERAS") {
                    ForEach(Array(CCDLook.allCases.enumerated()), id: \.element) { index, look in
                        if index > 0 {
                            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                        }
                        guideRow(
                            LocalizedStringResource("\(look.badgeCode) · \(String(localized: look.personality))"),
                            look.summary,
                            look.guideSymbol
                        )
                    }
                }
                PocketGroup("SHOOTING MODES") {
                    guideRow("Standard", "One photo with the active camera", "camera.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Flash Party", "A short burst that recommends the best face and eyes", "bolt.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Flash Pair", "An ambient frame and a flash frame", "rectangle.split.2x1")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Flash Sequence", "Ambient, flash, and reaction as a three-beat memory", "square.stack.3d.up.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Film Moment", "A two-second clip with three selectable stills", "video.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("24P CINE", "24fps 35mm cinema video with real-time physical halation", "film")
                }
                PocketGroup("MEMORIES") {
                    guideRow("Film Roll", "Collect 24 photos, notes, and an optional delayed reveal", "film.stack")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Recipe Card (QR)", "Share a scannable card so friends can shoot your exact look", "qrcode.viewfinder")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Contact Sheet", "Share a square or Story-ready roll summary", "square.grid.3x3")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Day Reel", "Turn the current roll into a short vertical film", "play.rectangle.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Camera Receipt", "Share camera and capture details without marking the original", "doc.text.image")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Digital negative", "Every shot keeps the camera's untouched file, so you can re-develop it later", "square.stack.3d.down.right")
                }
                PocketGroup("SHORTCUTS") {
                    guideRow("Tap", "Focus anywhere in the viewfinder", "viewfinder")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Pinch", "Zoom without leaving the viewfinder", "arrow.up.left.and.arrow.down.right")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Volume button", "Use a physical shutter on supported devices", "speaker.wave.2.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("RAW · P3 pill", "Tap to toggle the live luminance histogram and highlight alert", "chart.bar.fill")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Open hand", "Start a visible timer countdown for group photos", "hand.raised.fill")
                }
            }
            .padding(16)
        }
        .background { AurelAmbientBackground(intensity: 0.72) }
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
    }

    private func guideRow(_ title: LocalizedStringResource, _ detail: LocalizedStringResource, _ symbol: String) -> some View {
        PocketLabeledRow(title: title, detail: detail, symbol: symbol)
    }
}

struct PocketAboutView: View {
    @Environment(\.requestReview) private var requestReview

    private var versionBadge: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "V\(short) (\(build)) · DISPLAY P3"
    }

    private var appIconImage: UIImage? {
        guard let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
              let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
              let files = primary["CFBundleIconFiles"] as? [String],
              let last = files.last else {
            return nil
        }
        return UIImage(named: last)
    }

    var body: some View {
        ZStack {
            AurelAmbientBackground(intensity: 0.72)

            ScrollView {
                VStack(spacing: 18) {
                    // Flagship Brand Hero Card
                    VStack(spacing: 14) {
                        Group {
                            if let icon = appIconImage {
                                Image(uiImage: icon)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.98, green: 0.52, blue: 0.20),
                                        Color(red: 0.84, green: 0.18, blue: 0.24),
                                        Color(red: 0.24, green: 0.06, blue: 0.14),
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            }
                        }
                        .frame(width: 84, height: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(Color.white.opacity(0.22), lineWidth: 0.9)
                        }
                        .shadow(color: CameraTheme.accent.opacity(0.35), radius: 22, y: 10)

                        VStack(spacing: 6) {
                            Text("Aurel")
                                .pocketFont(28, weight: .bold)
                                .foregroundStyle(CameraTheme.ink)
                            Text("Light, untouched.")
                                .pocketFont(14, weight: .medium)
                                .foregroundStyle(CameraTheme.ink.opacity(0.84))
                            Text(verbatim: versionBadge)
                                .pocketFont(9.5, weight: .bold, design: .monospaced)
                                .tracking(1.4)
                                .foregroundStyle(CameraTheme.accentGold)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(CameraTheme.accent.opacity(0.16), in: Capsule())
                                .overlay {
                                    Capsule().stroke(CameraTheme.accent.opacity(0.32), lineWidth: 0.75)
                                }
                                .padding(.top, 4)
                        }

                        // Compact 3-pillar craft telemetry strip
                        HStack(spacing: 0) {
                            craftPillar(value: "\(CCDLook.allCases.count)", label: "BODIES")
                            Rectangle().fill(Color.white.opacity(0.10)).frame(width: 1, height: 28)
                            craftPillar(value: "12-BIT", label: "ZERO-ISP")
                            Rectangle().fill(Color.white.opacity(0.10)).frame(width: 1, height: 28)
                            craftPillar(value: "100%", label: "ON-DEVICE")
                        }
                        .padding(.top, 8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    .padding(.horizontal, 20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: CameraTheme.heroRadius, style: .continuous)
                            .stroke(CameraTheme.glassBorder, lineWidth: 0.85)
                    }

                    PocketGroup("COMMUNITY & PRIVACY") {
                        Button {
                            requestReview()
                        } label: {
                            PocketLabeledRow(title: "Rate Aurel", symbol: "star.fill")
                        }
                        .buttonStyle(.plain)
                        Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                        Link(destination: URL(string: "https://pocketccd.doublenine.work")!) {
                            PocketLabeledRow(title: "Website & Support", symbol: "globe", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                        NavigationLink {
                            PocketPrivacyView()
                        } label: {
                            PocketLabeledRow(title: "On-Device Privacy", symbol: "lock.shield", showsChevron: true)
                        }
                    }

                    PocketGroup("LEGAL") {
                        Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) {
                            PocketLabeledRow(title: "Terms of Use", symbol: "doc.text", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                        Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                        Link(destination: URL(string: "https://pocketccd.doublenine.work/privacy.html")!) {
                            PocketLabeledRow(title: "Privacy Policy", symbol: "hand.raised", showsChevron: true)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Crafted for photographers who love real light.")
                        .pocketFont(11, weight: .medium)
                        .foregroundStyle(CameraTheme.muted.opacity(0.85))
                        .padding(.top, 4)
                        .padding(.bottom, 12)
                }
                .padding(16)
            }
        }
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
    }

    private func craftPillar(value: String, label: LocalizedStringKey) -> some View {
        VStack(spacing: 3) {
            Text(verbatim: value)
                .pocketFont(13, weight: .bold, design: .monospaced)
                .foregroundStyle(CameraTheme.ink)
            Text(label)
                .pocketFont(8.5, weight: .semibold, design: .monospaced)
                .tracking(1.0)
                .foregroundStyle(CameraTheme.muted)
        }
        .frame(maxWidth: .infinity)
    }
}
import UIKit


/// Free-space policy. The numbers are scaled to what this app writes: a
/// rendered frame is 3–6 MB, a 24-frame roll ~120 MB, and an original frame is
/// roughly four times the rendered one.
///
/// `unknown` is deliberately treated as `.ok`: a failed volume query must never
/// stop a shutter in the middle of a party.
