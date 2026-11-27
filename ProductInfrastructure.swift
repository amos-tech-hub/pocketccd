import Observation
import StoreKit
import SwiftUI

enum PocketProduct {
    static let yearlySubscription = "work.doublenine.pocketccd.yearly"
    static let fullUnlock = "work.doublenine.pocketccd.full"
    static let allIDs = [yearlySubscription, fullUnlock]
}

enum PocketPlan: String, CaseIterable, Identifiable {
    case yearly
    case lifetime

    var id: String { rawValue }
}

/// Every paid camera body includes 3 free full-resolution saves so users can
/// feel the look on their own photos before unlocking.
enum FreeTrialAllowance {
    static let shotsPerBody = 3
    private static let prefix = "pocketCCD.freeTrialUsed."

    static func used(for look: CCDLook, defaults: UserDefaults = .standard) -> Int {
        guard !look.isFree else { return 0 }
        return max(0, defaults.integer(forKey: prefix + look.rawValue))
    }

    static func remaining(for look: CCDLook, defaults: UserDefaults = .standard) -> Int {
        guard !look.isFree else { return Int.max }
        return max(0, shotsPerBody - used(for: look, defaults: defaults))
    }

    @discardableResult
    static func consume(for look: CCDLook, defaults: UserDefaults = .standard) -> Int {
        guard !look.isFree else { return Int.max }
        let next = min(shotsPerBody, used(for: look, defaults: defaults) + 1)
        defaults.set(next, forKey: prefix + look.rawValue)
        return max(0, shotsPerBody - next)
    }
}

enum ProductAccess {
    static func canUse(_ look: CCDLook, isFullUnlocked: Bool) -> Bool {
        look.isFree || isFullUnlocked
    }
}

/// What StoreKit could tell us about the entitlement on this check.
enum EntitlementEvidence: Equatable {
    /// A verified, unrevoked transaction for the product.
    case active
    /// The product exists in purchase history but was refunded or revoked.
    case revoked
    /// No record of the product at all.
    case none
}

/// Whether the App Store answered at all. An offline or failing check proves
/// nothing about a purchase, so it must never overwrite a paying user's cached
/// unlock — while an explicit revocation always wins.
enum StoreAvailability: Equatable {
    case reachable
    case unreachable
}

enum EntitlementPolicy {
    static func isUnlocked(evidence: EntitlementEvidence, availability: StoreAvailability, cached: Bool) -> Bool {
        switch evidence {
        case .active: true
        case .revoked: false
        // "No record" only means "never bought" when the store actually
        // answered; otherwise the last known state stands.
        case .none: availability == .reachable ? false : cached
        }
    }
}

enum ProductEvent: String, CaseIterable {
    case onboardingCompleted
    case captureCompleted
    case resultShared
    case paywallViewed
    case purchaseCompleted
}

/// Privacy-first product metrics. Counts stay in this app's UserDefaults and are
/// never transmitted or linked to an identity.
enum ProductMetrics {
    private static let prefix = "productMetric."

    static func record(_ event: ProductEvent) {
        let key = prefix + event.rawValue
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: key) + 1, forKey: key)
    }

    static func count(_ event: ProductEvent) -> Int {
        UserDefaults.standard.integer(forKey: prefix + event.rawValue)
    }
}

@MainActor
@Observable
final class PurchaseStore {
    static let shared = PurchaseStore()

    private(set) var yearlyProduct: Product?
    private(set) var fullProduct: Product?
    private(set) var isFullUnlocked = false
    private(set) var isLoading = false
    private(set) var isRestoring = false
    private(set) var isPurchasing = false
    private(set) var trialUsageVersion = 0
    /// `nil` until the store has answered once. A failed product request proves
    /// nothing about entitlements, so it must not be read as "no purchase".
    private(set) var storeReachable: Bool?
    private(set) var purchaseMessage: String?
    private var updatesTask: Task<Void, Never>?
    private static let unlockCacheKey = "pocketCCD.lastKnownUnlock"

    private init() {
        // Avoid a locked-looking launch frame for a paying user while StoreKit
        // verifies the entitlement in the background.
        isFullUnlocked = UserDefaults.standard.bool(forKey: Self.unlockCacheKey)
        updatesTask = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await self?.handle(transaction)
                await transaction.finish()
            }
        }
        Task { [weak self] in
            // Entitlements first: a slow or failing product request must never
            // keep a paying user locked out (or show the paywall again).
            await self?.refreshEntitlements()
            await self?.loadProduct()
            // Once the store has answered, the entitlement check becomes
            // authoritative — this is where a refund gets caught.
            await self?.refreshEntitlements()
        }
    }

    /// A revocation can arrive at any time as a transaction update. Revoke
    /// immediately instead of waiting for the next entitlement sweep.
    private func handle(_ transaction: StoreKit.Transaction) async {
        if PocketProduct.allIDs.contains(transaction.productID), transaction.revocationDate != nil {
            isFullUnlocked = false
            UserDefaults.standard.set(false, forKey: Self.unlockCacheKey)
        }
        await refreshEntitlements()
    }

    func loadProduct() async {
        guard yearlyProduct == nil || fullProduct == nil else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let products = try await Product.products(for: PocketProduct.allIDs)
            yearlyProduct = products.first(where: { $0.id == PocketProduct.yearlySubscription })
            fullProduct = products.first(where: { $0.id == PocketProduct.fullUnlock })
            storeReachable = true
            if yearlyProduct == nil && fullProduct == nil {
                // Reachable but empty: products are not configured in App
                // Store Connect yet. A different problem from being offline.
                purchaseMessage = String(localized: "Pocket CCD Full isn't available in the store yet.")
            }
        } catch {
            storeReachable = false
            purchaseMessage = String(
                localized: "The store is temporarily unavailable. Check your connection and try again."
            )
        }
    }

    func refreshEntitlements() async {
        let evidence = await Self.entitlementEvidence()
        // "The store answered" means the product request succeeded *and*
        // returned at least one product. A reachable store with an empty list
        // (configuration lag, account switch) proves nothing about ownership.
        let hasAnyProduct = yearlyProduct != nil || fullProduct != nil
        let availability: StoreAvailability = (storeReachable == true && hasAnyProduct)
            ? .reachable : .unreachable
        let cached = UserDefaults.standard.bool(forKey: Self.unlockCacheKey)
        let unlocked = EntitlementPolicy.isUnlocked(
            evidence: evidence,
            availability: availability,
            cached: cached
        )
        isFullUnlocked = unlocked
        // Only an explicit revocation, or a verified active purchase, may
        // rewrite the cache. A transient empty `currentEntitlements` used to
        // lock paying users out and destroy their last known state.
        if unlocked || evidence == .revoked {
            UserDefaults.standard.set(unlocked, forKey: Self.unlockCacheKey)
        }
    }

    private static func entitlementEvidence() async -> EntitlementEvidence {
        var sawRevoked = false
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  PocketProduct.allIDs.contains(transaction.productID) else { continue }
            if transaction.revocationDate == nil { return .active }
            sawRevoked = true
        }
        if sawRevoked { return .revoked }
        // `currentEntitlements` only lists active purchases, so a refunded one
        // has to be looked up in the full transaction history.
        for await result in StoreKit.Transaction.all {
            guard case .verified(let transaction) = result,
                  PocketProduct.allIDs.contains(transaction.productID) else { continue }
            if transaction.revocationDate != nil { return .revoked }
        }
        return .none
    }

    func product(for plan: PocketPlan) -> Product? {
        switch plan {
        case .yearly: yearlyProduct
        case .lifetime: fullProduct
        }
    }

    func purchaseFullUnlock() async {
        await purchase(.lifetime)
    }

    func purchase(_ plan: PocketPlan) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        defer { isPurchasing = false }
        if product(for: plan) == nil { await loadProduct() }
        guard let target = product(for: plan) else {
            if storeReachable != true {
                // The failure came from an unreachable store, so the message is
                // already set by loadProduct; don't claim the product is missing.
                return
            }
            purchaseMessage = String(localized: "Pocket CCD Full isn't available in the store yet.")
            return
        }
        do {
            switch try await target.purchase() {
            case .success(.verified(let transaction)):
                isFullUnlocked = true
                UserDefaults.standard.set(true, forKey: Self.unlockCacheKey)
                ProductMetrics.record(.purchaseCompleted)
                await transaction.finish()
                purchaseMessage = String(localized: "Pocket CCD Full is unlocked.")
            case .success(.unverified):
                purchaseMessage = String(localized: "The purchase couldn't be verified.")
            case .pending:
                purchaseMessage = String(localized: "The purchase is waiting for approval.")
            case .userCancelled:
                break
            @unknown default:
                purchaseMessage = String(localized: "The purchase couldn't be completed.")
            }
        } catch {
            // StoreKit's raw error is usually English system copy and often
            // says nothing actionable; keep the user-facing message localized.
            purchaseMessage = String(localized: "The purchase couldn't be completed. Check your connection and try again.")
        }
    }

    func restorePurchases() async {
        // AppStore.sync() is expensive and shows a system prompt; a double tap
        // used to start two overlapping syncs.
        guard !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            await loadProduct()
            await refreshEntitlements()
            purchaseMessage = isFullUnlocked
                ? String(localized: "Your purchase was restored.")
                : String(localized: "No previous Pocket CCD Full purchase was found.")
        } catch {
            purchaseMessage = String(localized: "Couldn't restore purchases. Check your connection and try again.")
        }
    }

    func dismissMessage() {
        purchaseMessage = nil
    }

    func canUse(_ look: CCDLook) -> Bool {
        ProductAccess.canUse(look, isFullUnlocked: isFullUnlocked)
    }

    func remainingFreeSaves(for look: CCDLook) -> Int {
        _ = trialUsageVersion
        if canUse(look) { return Int.max }
        return FreeTrialAllowance.remaining(for: look)
    }

    func canCaptureFull(_ look: CCDLook) -> Bool {
        canUse(look) || remainingFreeSaves(for: look) > 0
    }

    @discardableResult
    func consumeFreeSave(for look: CCDLook) -> Int {
        guard !canUse(look) else { return Int.max }
        let left = FreeTrialAllowance.consume(for: look)
        trialUsageVersion += 1
        return left
    }
}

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
                    titleBlock
                        .padding(.top, 22)
                    factRow
                        .padding(.top, 22)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Same night frame on A7, N2 and M1"))
    }

    private func proofTag(_ look: CCDLook) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(CameraTheme.color(for: look.accent))
                    .frame(width: 6, height: 6)
                Text(look.shortName)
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

    // MARK: copy

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("One photo,")
                .pocketFont(32, weight: .bold)
                .foregroundStyle(CameraTheme.ink)
            Text("eight temperaments.")
                .pocketFont(32, weight: .bold)
                .foregroundStyle(CameraTheme.accent)
            Text("Not a filter. Pick a body and the viewfinder, the shutter and the photo all share one color — you see the result before you press.")
                .pocketFont(13)
                .foregroundStyle(CameraTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }

    private var factRow: some View {
        HStack(alignment: .top, spacing: 0) {
            fact("8 cameras", detail: "CCD bodies")
            factDivider
            fact("3 free shots", detail: "on every pro body")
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
                .background(CameraTheme.accent)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text("Opens straight into the camera")
                .pocketFont(9, weight: .bold, design: .monospaced)
                .tracking(1.2)
                .foregroundStyle(CameraTheme.muted)
        }
    }
}

struct UpgradeView: View {
    @Bindable var store: PurchaseStore
    var initialLook: CCDLook? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var selectedLook: CCDLook
    @State private var selectedPlan: PocketPlan = .yearly
    @State private var renderedSamples: [CCDLook: UIImage] = [:]

    private static let privacyURL = URL(string: "https://pocketccd.doublenine.work/privacy")!
    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    init(store: PurchaseStore, initialLook: CCDLook? = nil) {
        self.store = store
        self.initialLook = initialLook
        let defaultLook = initialLook ?? .party
        _selectedLook = State(initialValue: defaultLook.isFree ? .party : defaultLook)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CameraTheme.background.ignoresSafeArea()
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
                            title: "Unlock All 8 Cameras",
                            subtitle: "A7 is free forever, and every pro body includes 3 free saves. Unlock unlimited shooting with a 3-day free trial or a one-time purchase."
                        )

                        if !store.isFullUnlocked {
                            planPicker
                        }

                        PocketGroup("INCLUDED IN POCKET CCD FULL") {
                            PocketLabeledRow(
                                title: "Unlimited shots on A8, C1, N2, N1, H1, P3 & M1",
                                symbol: "camera.filters",
                                showsChevron: false
                            )
                            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                            PocketLabeledRow(
                                title: "Full-res saves, sharing & Digital Negatives",
                                symbol: "square.and.arrow.down",
                                showsChevron: false
                            )
                            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                            PocketLabeledRow(
                                title: "All future camera bodies & Family Sharing",
                                symbol: "sparkles",
                                showsChevron: false
                            )
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            PocketFootnote("Yearly plan starts with a 3-day free trial and renews automatically at \(yearlyPriceLabel)/year unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in Apple Account Settings. Lifetime is a one-time non-consumable purchase that never expires.")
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
        }
        .task {
            ProductMetrics.record(.paywallViewed)
            async let loadTask: Void = store.loadProduct()
            async let refreshTask: Void = store.refreshEntitlements()
            await renderPaywallSamples()
            _ = await (loadTask, refreshTask)
        }
        .overlay {
            PocketAlert(
                title: "POCKETCCD",
                message: store.purchaseMessage ?? "",
                isPresented: Binding(
                    get: { store.purchaseMessage != nil },
                    set: { if !$0 { store.dismissMessage() } }
                )
            )
        }
    }

    private var yearlyPriceLabel: String {
        store.yearlyProduct?.displayPrice ?? "$6.99"
    }

    private var lifetimePriceLabel: String {
        store.fullProduct?.displayPrice ?? "$9.99"
    }

    private var planPicker: some View {
        HStack(spacing: 10) {
            planCard(
                plan: .yearly,
                badge: "3-DAY FREE TRIAL",
                title: "YEARLY",
                price: yearlyPriceLabel,
                cadence: "/ year",
                detail: "3 days free, cancel anytime"
            )
            planCard(
                plan: .lifetime,
                badge: "PAY ONCE",
                title: "LIFETIME",
                price: lifetimePriceLabel,
                cadence: "one-time",
                detail: "No subscription, forever"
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
                    .tracking(0.8)
                    .foregroundStyle(isSelected ? Color.black : CameraTheme.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(isSelected ? CameraTheme.accent : CameraTheme.accent.opacity(0.14))

                Text(title)
                    .pocketFont(9.5, weight: .bold, design: .monospaced)
                    .tracking(1.2)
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
                    .pocketFont(10)
                    .foregroundStyle(CameraTheme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(isSelected ? CameraTheme.cameraWell : CameraTheme.panel)
            .overlay {
                Rectangle().stroke(isSelected ? CameraTheme.accent : CameraTheme.line, lineWidth: isSelected ? 1.5 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var paywallFooter: some View {
        VStack(spacing: 8) {
            if store.isFullUnlocked {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(CameraTheme.accent)
                    Text("Pocket CCD Full unlocked")
                        .pocketFont(10, weight: .bold, design: .monospaced)
                        .tracking(1.2)
                        .foregroundStyle(CameraTheme.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(height: 48)
                .overlay { Rectangle().stroke(CameraTheme.accent, lineWidth: 1) }
            } else {
                PocketButton(title: purchaseTitle, filled: true) {
                    Task { await store.purchase(selectedPlan) }
                }
                .disabled(store.isLoading || store.isPurchasing)

                HStack(spacing: 12) {
                    Text(selectedPlan == .yearly
                         ? String(localized: "3 DAYS FREE · THEN \(yearlyPriceLabel)/YR")
                         : String(localized: "ONE-TIME · NO SUBSCRIPTION"))
                        .pocketFont(8, weight: .bold, design: .monospaced)
                        .tracking(0.9)
                        .foregroundStyle(CameraTheme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Button {
                        Task { await store.restorePurchases() }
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

    private func renderPaywallSamples() async {
        guard renderedSamples.isEmpty else { return }
        let base = UIImage(named: "PaywallSample") ?? UIImage(named: "OnboardingProof")
        guard let source = base else { return }
        let looks = CCDLook.allCases
        let generated = await Task.detached(priority: .userInitiated) { () -> [CCDLook: UIImage] in
            let maxSide: CGFloat = 540
            let scale = min(1, maxSide / max(source.size.width, source.size.height))
            let targetSize = CGSize(width: max(1, source.size.width * scale), height: max(1, source.size.height * scale))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let small = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
                source.draw(in: CGRect(origin: .zero, size: targetSize))
            }
            var map: [CCDLook: UIImage] = [:]
            for look in looks {
                if let rendered = look.render(small, dateStamp: true, sensor: .generic) {
                    map[look] = rendered
                }
            }
            return map
        }.value
        withAnimation(.easeOut(duration: 0.2)) {
            renderedSamples = generated
        }
    }

    private var purchaseTitle: String {
        if store.isLoading { return String(localized: "CHECKING…") }
        switch selectedPlan {
        case .yearly:
            if let product = store.yearlyProduct {
                if product.subscription?.introductoryOffer != nil {
                    return String(localized: "START 3-DAY FREE TRIAL")
                }
                return String(localized: "UNLOCK YEARLY · \(product.displayPrice)")
            }
        case .lifetime:
            if let product = store.fullProduct {
                return String(localized: "UNLOCK FOREVER · \(product.displayPrice)")
            }
        }
        if store.storeReachable == false { return String(localized: "TRY AGAIN") }
        return selectedPlan == .yearly
            ? String(localized: "START 3-DAY FREE TRIAL")
            : String(localized: "CHECK AVAILABILITY")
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
                        Text(look.shortName)
                            .pocketFont(11, weight: .bold, design: .monospaced)
                            .tracking(1.2)
                            .foregroundStyle(CameraTheme.ink)
                        Text(look.personality)
                            .pocketFont(9, weight: .bold, design: .monospaced)
                            .tracking(0.8)
                            .textCase(.uppercase)
                            .foregroundStyle(CameraTheme.accent)
                    }
                    Text(look.summary)
                        .pocketFont(12)
                        .foregroundStyle(CameraTheme.ink.opacity(0.86))
                        .lineLimit(2)
                }
                Spacer(minLength: 6)
                Text(isLocked ? "PRO BODY" : "FREE")
                    .pocketFont(8, weight: .bold, design: .monospaced)
                    .tracking(1.2)
                    .foregroundStyle(isLocked ? Color.black : CameraTheme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(isLocked ? CameraTheme.accent : Color.black.opacity(0.6))
            }
            .padding(14)
        }
        .overlay { Rectangle().stroke(CameraTheme.line, lineWidth: 1) }
        .clipped()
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
                Rectangle().stroke(isSelected ? CameraTheme.accent : .white.opacity(0.16), lineWidth: isSelected ? 2 : 1)

                if isLocked {
                    VStack {
                        HStack {
                            Spacer(minLength: 0)
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.95))
                                .padding(4)
                                .background(.black.opacity(0.55))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(4)
                }
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipped()

            Text(look.shortName)
                .pocketFont(9, weight: .bold, design: .monospaced)
                .tracking(1)
                .foregroundStyle(isSelected ? CameraTheme.accent : (isLocked ? CameraTheme.muted : CameraTheme.ink))
            Text(look.personality)
                .pocketFont(6.5, weight: .semibold, design: .monospaced)
                .tracking(0.5)
                .textCase(.uppercase)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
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
                    PocketLabeledRow(title: "Pocket CCD uses add-only access when saving to Photos", symbol: "photo.badge.plus")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    PocketLabeledRow(title: "Local backups stay in files you choose", symbol: "externaldrive")
                }
                PocketGroup("DATA") {
                    VStack(alignment: .leading, spacing: 10) {
                        PocketFootnote("Pocket CCD does not create an account, run advertising SDKs, or send product analytics to a server. Onboarding, capture, sharing, and purchase counters are stored only on this device.")
                        PocketFootnote("Purchases are processed by Apple. Pocket CCD reads the current entitlement only to unlock Pocket CCD Full.")
                    }
                    .padding(12)
                }
                PocketGroup("PERMISSIONS") {
                    VStack(alignment: .leading, spacing: 10) {
                        PocketFootnote("Camera is required for capture. Microphone is used only for a Pocket Moment with sound. Local Network is used only when you start paired capture.")
                        PocketFootnote("Location is written to a photo only when the Location tag switch is on.")
                    }
                    .padding(12)
                }
            }
            .padding(16)
        }
        .background(CameraTheme.background)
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
                PocketGroup("CAMERAS") {
                    ForEach(Array(CCDLook.allCases.enumerated()), id: \.element) { index, look in
                        if index > 0 {
                            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                        }
                        guideRow(
                            LocalizedStringResource("Pocket \(look.shortName)"),
                            LocalizedStringResource("\(String(localized: look.personality)) — \(String(localized: look.summary))"),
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
                    guideRow("Pocket Moment", "A two-second clip with three selectable stills", "video.fill")
                }
                PocketGroup("MEMORIES") {
                    guideRow("Pocket Roll", "Collect 24 photos, notes, and an optional delayed reveal", "film.stack")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Contact Sheet", "Share a square or Story-ready roll summary", "square.grid.3x3")
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    guideRow("Pocket Day", "Turn the current roll into a short vertical film", "play.rectangle.fill")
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
                    guideRow("Open hand", "Start a visible timer countdown for group photos", "hand.raised.fill")
                }
            }
            .padding(16)
        }
        .background(CameraTheme.background)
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

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "camera.aperture")
                        .pocketFont(40, weight: .light)
                        .foregroundStyle(CameraTheme.accent)
                    Text("Pocket CCD")
                        .pocketFont(26, weight: .bold)
                        .foregroundStyle(CameraTheme.ink)
                    Text("A small camera with a long memory.")
                        .pocketFont(12.5)
                        .foregroundStyle(CameraTheme.muted)
                    Text(verbatim: version)
                        .pocketFont(9, weight: .bold, design: .monospaced)
                        .tracking(1.2)
                        .foregroundStyle(CameraTheme.muted)
                }
                .padding(.vertical, 6)

                PocketGroup("CAMERAS") {
                    ForEach(Array(CCDLook.allCases.enumerated()), id: \.element) { index, look in
                        if index > 0 {
                            Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                        }
                        PocketLabeledRow(
                            title: LocalizedStringResource("Pocket \(look.shortName)"),
                            value: look.isFree ? "\(look.characterCode) · FREE" : look.characterCode
                        )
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
                PocketGroup("MORE") {
                    NavigationLink {
                        PocketPrivacyView()
                    } label: {
                        PocketLabeledRow(title: "Privacy", symbol: "hand.raised", showsChevron: true)
                    }
                    Rectangle().fill(CameraTheme.line.opacity(0.7)).frame(height: 1)
                    Button {
                        requestReview()
                    } label: {
                        PocketLabeledRow(title: "Rate Pocket CCD", symbol: "star")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .background(CameraTheme.background)
        .tint(CameraTheme.accent)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top) { PocketDismissBar() }
        .pocketSwipeBack()
    }
}
import UIKit


/// Free-space policy. The numbers are scaled to what this app writes: a
/// rendered frame is 3–6 MB, a 24-frame roll ~120 MB, and an original frame is
/// roughly four times the rendered one.
///
/// `unknown` is deliberately treated as `.ok`: a failed volume query must never
/// stop a shutter in the middle of a party.
enum StorageGuard {
    /// Below this the next roll or an original-frame burst may not fit.
    static let lowBytes: Int64 = 600_000_000
    /// Below this a write can fail mid-capture, so the shutter is blocked.
    static let criticalBytes: Int64 = 150_000_000

    enum Level: Equatable {
        case ok, low, critical
    }

    static func level(availableBytes: Int64?) -> Level {
        guard let availableBytes else { return .ok }
        if availableBytes < criticalBytes { return .critical }
        if availableBytes < lowBytes { return .low }
        return .ok
    }

    /// `volumeAvailableCapacityForImportantUsage` is the number iOS itself uses
    /// when it decides whether a write may proceed; the plain volume capacity
    /// over-reports by the purgeable margin.
    static func availableBytes(at url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    static func level(at url: URL) -> Level {
        level(availableBytes: availableBytes(at: url))
    }

    /// The app's own storage volume, used by callers that have no directory
    /// handle of their own.
    static var appLevel: Level {
        level(at: URL.applicationSupportDirectory)
    }
}
