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

/// New users receive a shared allowance of free full-resolution saves across
/// all paid camera bodies so they can test multiple looks on their own photos
/// before unlocking, without giving away dozens of free exports.
enum FreeTrialAllowance {
    static let totalFreeShots = 6
    private static let globalKey = "pocketCCD.freeTrialUsed.global"
    private static let legacyPrefix = "pocketCCD.freeTrialUsed."

    static func used(defaults: UserDefaults = .standard) -> Int {
        if defaults.object(forKey: globalKey) != nil {
            return min(totalFreeShots, max(0, defaults.integer(forKey: globalKey)))
        }
        // Migrate any pre-1.1.0 per-body trial counts into the shared cap.
        let legacyTotal = CCDLook.allCases.reduce(0) { sum, look in
            guard !look.isFree else { return sum }
            return sum + max(0, defaults.integer(forKey: legacyPrefix + look.rawValue))
        }
        return min(totalFreeShots, legacyTotal)
    }

    static func used(for look: CCDLook, defaults: UserDefaults = .standard) -> Int {
        guard !look.isFree else { return 0 }
        return used(defaults: defaults)
    }

    static func remaining(for look: CCDLook, defaults: UserDefaults = .standard) -> Int {
        guard !look.isFree else { return Int.max }
        return max(0, totalFreeShots - used(defaults: defaults))
    }

    @discardableResult
    static func consume(for look: CCDLook, defaults: UserDefaults = .standard) -> Int {
        guard !look.isFree else { return Int.max }
        let next = min(totalFreeShots, used(defaults: defaults) + 1)
        defaults.set(next, forKey: globalKey)
        return max(0, totalFreeShots - next)
    }
}

enum ProductAccess {
    static func canUse(_ look: CCDLook, isFullUnlocked: Bool) -> Bool {
        look.isFree || isFullUnlocked
    }

    static func canRecordVideo(isFullUnlocked: Bool) -> Bool {
        isFullUnlocked
    }

    static func canUseRecipeStudio(isFullUnlocked: Bool) -> Bool {
        isFullUnlocked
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

/// Privacy-first product metrics. Local counts stay in this app's UserDefaults,
/// and anonymous, non-linked aggregate funnel events are sent via `TelemetryService`
/// (declared as non-linked ProductInteraction analytics in `PrivacyInfo.xcprivacy`).
enum ProductMetrics {
    private static let prefix = "productMetric."

    static func record(_ event: ProductEvent, parameters: [String: String] = [:]) {
        let key = prefix + event.rawValue
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: key) + 1, forKey: key)
        TelemetryService.send(event.rawValue, parameters: parameters)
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
    private(set) var isEligibleForYearlyFreeTrial = false
    private(set) var yearlyFreeTrialDays: Int?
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
            await refreshYearlyIntroOfferEligibility()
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
        await refreshYearlyIntroOfferEligibility()
    }

    private func refreshYearlyIntroOfferEligibility() async {
        guard let sub = yearlyProduct?.subscription,
              let intro = sub.introductoryOffer,
              intro.paymentMode == .freeTrial else {
            isEligibleForYearlyFreeTrial = false
            yearlyFreeTrialDays = nil
            return
        }
        let eligible = await sub.isEligibleForIntroOffer
        isEligibleForYearlyFreeTrial = eligible
        guard eligible else {
            yearlyFreeTrialDays = nil
            return
        }
        switch intro.period.unit {
        case .day: yearlyFreeTrialDays = intro.period.value
        case .week: yearlyFreeTrialDays = intro.period.value * 7
        case .month: yearlyFreeTrialDays = intro.period.value * 30
        case .year: yearlyFreeTrialDays = intro.period.value * 365
        @unknown default: yearlyFreeTrialDays = nil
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
