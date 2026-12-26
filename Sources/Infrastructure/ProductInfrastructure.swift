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

/// A verified current subscription includes billing grace, even after its
/// original period ends. Only cache access through a known expiration date.
enum EntitlementEvidence: Equatable {
    case lifetime
    case subscription(Date)
    case inactive
    case unknown

    static func subscription(expiration: Date?, current: Bool, now: Date) -> Self {
        guard let expiration else { return .inactive }
        return current || expiration > now ? .subscription(expiration) : .inactive
    }
}

struct EntitlementCache {
    let defaults: UserDefaults
    private let key = "pocketCCD.verifiedAccess.v2"

    func isUnlocked(at date: Date) -> Bool {
        if let expiration = defaults.object(forKey: key) as? Date {
            return expiration > date
        }
        return defaults.string(forKey: key) == "lifetime"
    }

    func apply(_ evidence: EntitlementEvidence, now: Date) -> Bool {
        switch evidence {
        case .lifetime:
            defaults.set("lifetime", forKey: key)
        case .subscription(let expiration):
            defaults.set(expiration, forKey: key)
        case .inactive:
            defaults.removeObject(forKey: key)
            return false
        case .unknown:
            return isUnlocked(at: now)
        }
        return true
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
    private var activeProductLoads = 0
    private(set) var isRestoring = false
    private(set) var isPurchasing = false
    private(set) var trialUsageVersion = 0
    /// `nil` until the store has answered once. A failed product request proves
    /// nothing about entitlements, so it must not be read as "no purchase".
    private(set) var storeReachable: Bool?
    private(set) var purchaseMessage: String?
    private var updatesTask: Task<Void, Never>?
    private let entitlementCache = EntitlementCache(defaults: .standard)
    private var refreshGeneration = 0
    private(set) var hasCheckedEntitlements = false

    private init() {
        // Avoid a locked-looking launch frame for a paying user while StoreKit
        // verifies the entitlement in the background.
        isFullUnlocked = entitlementCache.isUnlocked(at: Date())
        updatesTask = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await self?.refreshEntitlements()
                await transaction.finish()
            }
        }
        Task { [weak self] in
            // Entitlements first: a slow or failing product request must never
            // keep a paying user locked out (or show the paywall again).
            await self?.refreshEntitlements()
            await self?.loadProduct()
            // Recheck after product loading in case purchase history arrived late.
            await self?.refreshEntitlements()
        }
    }

    func loadProduct() async {
        guard yearlyProduct == nil || fullProduct == nil else { return }
        activeProductLoads += 1
        isLoading = true
        defer {
            activeProductLoads -= 1
            isLoading = activeProductLoads > 0
        }
        do {
            let products = try await Product.products(for: PocketProduct.allIDs)
            if let yearly = products.first(where: { $0.id == PocketProduct.yearlySubscription }) {
                yearlyProduct = yearly
            }
            if let full = products.first(where: { $0.id == PocketProduct.fullUnlock }) {
                fullProduct = full
            }
            storeReachable = true
            await refreshYearlyIntroOfferEligibility()
        } catch {
            storeReachable = false
        }
    }

    func refreshEntitlements() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        let evidence = await Self.entitlementEvidence()
        guard generation == refreshGeneration else { return }
        isFullUnlocked = entitlementCache.apply(evidence, now: Date())
        if isFullUnlocked || evidence != .unknown || storeReachable != nil {
            hasCheckedEntitlements = true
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
        var subscription: EntitlementEvidence?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil else { continue }
            switch transaction.productID {
            case PocketProduct.fullUnlock:
                return .lifetime
            case PocketProduct.yearlySubscription:
                subscription = .subscription(expiration: transaction.expirationDate, current: true, now: Date())
            default: continue
            }
        }

        var inactive = false
        if case .verified(let lifetime)? = await StoreKit.Transaction.latest(for: PocketProduct.fullUnlock) {
            if lifetime.revocationDate == nil { return .lifetime }
            inactive = true
        }
        if let subscription { return subscription }
        if case .verified(let yearly)? = await StoreKit.Transaction.latest(for: PocketProduct.yearlySubscription) {
            guard yearly.revocationDate == nil, !yearly.isUpgraded else { return .inactive }
            return .subscription(expiration: yearly.expirationDate, current: false, now: Date())
        }
        return inactive ? .inactive : .unknown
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

    func purchase(_ plan: PocketPlan, source: PaywallSource? = nil) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        var context = ["plan": plan.rawValue]
        if let source { context["source"] = source.rawValue }
        TelemetryService.send("purchaseStarted", parameters: context)
        var outcome = "failed"
        defer {
            isPurchasing = false
            context["outcome"] = outcome
            TelemetryService.send("purchaseResult", parameters: context)
        }
        if product(for: plan) == nil { await loadProduct() }
        guard let target = product(for: plan) else {
            outcome = "productUnavailable"
            if storeReachable != true {
                purchaseMessage = String(
                    localized: "The store is temporarily unavailable. Check your connection and try again."
                )
            } else {
                purchaseMessage = String(localized: "Aurel Pro isn't available in the store yet.")
            }
            return
        }
        do {
            switch try await target.purchase() {
            case .success(.verified(let transaction)):
                refreshGeneration += 1
                let evidence: EntitlementEvidence = transaction.productID == PocketProduct.fullUnlock
                    ? .lifetime : .subscription(expiration: transaction.expirationDate, current: false, now: Date())
                isFullUnlocked = entitlementCache.apply(evidence, now: Date())
                hasCheckedEntitlements = true
                outcome = "success"
                ProductMetrics.record(.purchaseCompleted, parameters: context)
                await transaction.finish()
                await refreshEntitlements()
                if isFullUnlocked { purchaseMessage = String(localized: "Aurel Pro is unlocked.") }
            case .success(.unverified):
                outcome = "unverified"
                purchaseMessage = String(localized: "The purchase couldn't be verified.")
            case .pending:
                outcome = "pending"
                purchaseMessage = String(localized: "The purchase is waiting for approval.")
            case .userCancelled:
                outcome = "cancelled"
            @unknown default:
                purchaseMessage = String(localized: "The purchase couldn't be completed.")
            }
        } catch {
            // StoreKit's raw error is usually English system copy and often
            // says nothing actionable; keep the user-facing message localized.
            purchaseMessage = String(localized: "The purchase couldn't be completed. Check your connection and try again.")
        }
    }

    func restorePurchases(source: PaywallSource) async {
        // AppStore.sync() is expensive and shows a system prompt; a double tap
        // used to start two overlapping syncs.
        guard !isRestoring else { return }
        isRestoring = true
        var outcome = "failed"
        var errorType: String?
        defer {
            isRestoring = false
            var params = ["source": source.rawValue, "outcome": outcome]
            if let errorType { params["errorType"] = errorType }
            TelemetryService.send("restoreResult", parameters: params)
        }
        // Check already-synced StoreKit 2 entitlements first so users who already
        // own Aurel Pro restore instantly with zero Apple ID password prompt or
        // network failure risk.
        await refreshEntitlements()
        if isFullUnlocked {
            outcome = "restored"
            purchaseMessage = String(localized: "Your purchase was restored.")
            return
        }
        do {
            try await AppStore.sync()
            await loadProduct()
            await refreshEntitlements()
            outcome = isFullUnlocked ? "restored" : "noPurchaseFound"
            purchaseMessage = isFullUnlocked
                ? String(localized: "Your purchase was restored.")
                : String(localized: "No previous Aurel Pro purchase was found.")
        } catch {
            if case StoreKitError.userCancelled = error {
                outcome = "cancelled"
                return
            }
            if case StoreKitError.networkError = error {
                errorType = "network"
            } else if error is StoreKitError {
                errorType = "storekit"
            } else {
                errorType = "unknown"
            }
            purchaseMessage = String(localized: "Couldn't restore purchases. Check your connection and try again.")
        }
    }

    func handleOfferCodeRedemption(_ result: Result<Void, Error>, source: PaywallSource) async {
        switch result {
        case .success:
            await refreshEntitlements()
            TelemetryService.send(
                "offerCodeRedemption",
                parameters: [
                    "source": source.rawValue,
                    "outcome": isFullUnlocked ? "unlocked" : "completed"
                ]
            )
            if isFullUnlocked {
                purchaseMessage = String(localized: "Code redeemed — Aurel Full is unlocked.")
            }
        case .failure(let error):
            // Ignore user-cancelled sheet dismissals; surface real store errors.
            if (error as? StoreKitError).map({ if case .userCancelled = $0 { return true } else { return false } }) == true {
                return
            }
            TelemetryService.send(
                "offerCodeRedemption",
                parameters: ["source": source.rawValue, "outcome": "failed"]
            )
            purchaseMessage = String(localized: "Couldn't redeem code. Check your connection and try again.")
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

/// Throttles App Store review prompts so they only appear at genuine moments of delight
/// (after sharing a finished photo/QR Recipe Card, saving a 24P CINE video, or completing
/// a shooting milestone) and never nag across versions or short intervals.
@MainActor
enum ReviewPromptCoordinator {
    private static let lastDateKey = "aurel.reviewPrompt.lastDate"
    private static let lastVersionKey = "aurel.reviewPrompt.lastVersion"
    private static let cooldownSeconds: TimeInterval = 45 * 24 * 60 * 60

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2"
    }

    static func shouldPrompt(defaults: UserDefaults = .standard, now: Date = .now) -> Bool {
        if defaults.string(forKey: lastVersionKey) == currentVersion {
            return false
        }
        if let lastDate = defaults.object(forKey: lastDateKey) as? Date,
           now.timeIntervalSince(lastDate) < cooldownSeconds {
            return false
        }
        return true
    }

    static func requestIfEligible(
        delay: Duration = .milliseconds(800),
        action: @escaping @MainActor () -> Void
    ) {
        guard shouldPrompt() else { return }
        UserDefaults.standard.set(Date(), forKey: lastDateKey)
        UserDefaults.standard.set(currentVersion, forKey: lastVersionKey)
        TelemetryService.send("reviewPromptRequested", parameters: ["version": currentVersion])
        Task { @MainActor in
            try? await Task.sleep(for: delay)
            action()
        }
    }
}
