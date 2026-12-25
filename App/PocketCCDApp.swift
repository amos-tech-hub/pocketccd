import SwiftUI

enum RecipeLinkAction {
    case wait, offerUpgrade, dismissUpgrade, importRecipe

    static func resolve(onboarding: Bool, checked: Bool, unlocked: Bool, showingUpgrade: Bool) -> Self {
        guard !onboarding, checked else { return .wait }
        guard unlocked else { return .offerUpgrade }
        return showingUpgrade ? .dismissUpgrade : .importRecipe
    }
}

@main
struct PocketCCDApp: App {
    @AppStorage("didCompleteOnboarding") private var didCompleteOnboarding = false
    @AppStorage("didSeeOnboardingPaywall") private var didSeeOnboardingPaywall = false
    private struct RecipeImportFeedback: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    /// Eagerly initialize `PurchaseStore` at app launch so StoreKit 2 begins
    /// verifying existing purchases during onboarding instead of waiting until
    /// the user taps into the camera.
    @State private var purchaseStore = PurchaseStore.shared
    @State private var didFinishOnboardingThisLaunch = false
    @State private var resolvedOnboardingOffer = false
    @State private var pendingRecipe: CustomRecipe?
    @State private var paywallSource: PaywallSource = .onboarding
    @State private var showUpgradePaywall = false
    @State private var recipeImportFeedback: RecipeImportFeedback?
    @Environment(\.scenePhase) private var scenePhase

    private var showsOnboarding: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-PCCDForceOnboarding") {
            return !didFinishOnboardingThisLaunch
        }
        #endif
        return false
    }

    private var isUITestRun: Bool {
        ProcessInfo.processInfo.arguments.contains("-PCCDUITestStubCamera")
    }

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-PCCDUITestResetState") {
            Self.resetStateForUITests()
        }
        // Launch breadcrumb: lets a review pull tell "app never started" apart
        // from "preview never ran" without a console attached.
        if let documents = FileManager.default.urls(for: .documentDirectory,
                                                    in: .userDomainMask).first {
            let stamp = ISO8601DateFormatter().string(from: Date())
            try? stamp.data(using: .utf8)?.write(to: documents.appendingPathComponent("app-launch.txt"))
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                CameraTheme.background.ignoresSafeArea()

                Group {
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("-PCCDStoreShowLookSelector") {
                        LookSelector(
                            selection: .constant(CCDLook.allCases[1]),
                            isFullUnlocked: true,
                            onLockedLook: {},
                            onDismiss: {}
                        )
                    } else {
                        mainContent
                    }
                    #else
                    mainContent
                    #endif
                }
                .animation(.easeInOut(duration: 0.28), value: showsOnboarding)
            }
            .preferredColorScheme(.dark)
            .onAppear {
                TelemetryService.send("appLaunched")
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task {
                        await purchaseStore.refreshEntitlements()
                        showOnboardingOfferIfNeeded()
                    }
                }
            }
            .onChange(of: purchaseStore.hasCheckedEntitlements) {
                processPendingRecipe()
                showOnboardingOfferIfNeeded()
            }
            .onChange(of: purchaseStore.isFullUnlocked) { processPendingRecipe() }
            .onChange(of: showsOnboarding) {
                processPendingRecipe()
                showOnboardingOfferIfNeeded()
            }
            .onOpenURL { url in
                handleIncomingRecipeURL(url)
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL {
                    handleIncomingRecipeURL(url)
                }
            }
            .alert(item: $recipeImportFeedback) { feedback in
                Alert(
                    title: Text(feedback.title),
                    message: Text(feedback.message),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
    }

    private func handleIncomingRecipeURL(_ url: URL) {
        // 0. Home Screen & Lock Screen Widget quick-launch (`aurel://camera?look=...`)
        if ShortcutLaunchRouter.shared.handleWidgetURL(url) {
            didCompleteOnboarding = true
            didFinishOnboardingThisLaunch = true
            return
        }

        // 1. App Store Connect In-App Event deep links (`aurel://event/...` or `https://pocketccd.doublenine.work/event/...`)
        if ShortcutLaunchRouter.shared.handleEventURL(url) {
            didCompleteOnboarding = true
            didFinishOnboardingThisLaunch = true
            return
        }

        // 2. Film Recipe Card deep links (`https://pocketccd.doublenine.work/r/?d=...` or `aurel://recipe?d=...`)
        let scheme = url.scheme?.lowercased()
        let isSupported = scheme == "aurel" || scheme == "pocketccd"
            || ((scheme == "https" || scheme == "http") && url.host?.lowercased() == "pocketccd.doublenine.work")
        guard isSupported else { return }
        guard let recipe = CustomRecipeStore.decodeRecipeURL(url) else {
            recipeImportFeedback = RecipeImportFeedback(
                title: String(localized: "Couldn’t import recipe"),
                message: String(localized: "This Aurel recipe link is invalid or incomplete.")
            )
            return
        }
        pendingRecipe = recipe
        processPendingRecipe()
    }

    private func showOnboardingOfferIfNeeded() {
        // Brand-first onboarding: never interrupt a new user with a full-screen
        // paywall before they have taken their first photo. Upgrades surface
        // naturally when tapping locked Pro bodies or exhausting free trial saves.
        guard didFinishOnboardingThisLaunch, !showsOnboarding, !resolvedOnboardingOffer else { return }
        resolvedOnboardingOffer = true
        didSeeOnboardingPaywall = true
    }

    private func processPendingRecipe() {
        guard let recipe = pendingRecipe else { return }
        switch RecipeLinkAction.resolve(
            onboarding: showsOnboarding, checked: purchaseStore.hasCheckedEntitlements,
            unlocked: purchaseStore.isFullUnlocked, showingUpgrade: showUpgradePaywall
        ) {
        case .wait: return
        case .offerUpgrade:
            if !showUpgradePaywall { paywallSource = .recipeLink }
            showUpgradePaywall = true
            return
        case .dismissUpgrade:
            showUpgradePaywall = false
            return
        case .importRecipe:
            pendingRecipe = nil
        }
        let imported = CustomRecipeStore.shared.importRecipe(recipe)
        recipeImportFeedback = RecipeImportFeedback(
            title: String(localized: "Recipe imported"),
            message: String(localized: "“\(imported.name)” is now active on \(imported.baseLook.shortName).")
        )
    }

    @ViewBuilder
    private var mainContent: some View {
        if showsOnboarding {
            PocketOnboardingView {
                withAnimation(.easeInOut(duration: 0.28)) {
                    didCompleteOnboarding = true
                    didFinishOnboardingThisLaunch = true
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.985)))
        } else {
            NavigationStack {
                CameraScreen()
            }
            .transition(.opacity)
            .fullScreenCover(isPresented: $showUpgradePaywall, onDismiss: {
                if purchaseStore.isFullUnlocked { processPendingRecipe() }
                else { pendingRecipe = nil }
            }) {
                UpgradeView(store: purchaseStore, source: paywallSource)
            }
        }
    }

    #if DEBUG
    /// UI tests start from a clean container so a previous run's 24-frame roll
    /// or onboarding flag cannot turn the flow into a different state.
    private static func resetStateForUITests() {
        let fileManager = FileManager.default
        if let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? fileManager.removeItem(at: base.appendingPathComponent("PocketRoll"))
            try? fileManager.removeItem(at: base.appendingPathComponent("PocketCCD Originals"))
        }
        if let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
    }
    #endif
}
