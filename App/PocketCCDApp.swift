import SwiftUI

@main
struct PocketCCDApp: App {
    @AppStorage("didCompleteOnboarding") private var didCompleteOnboarding = false
    @AppStorage("didSeeOnboardingPaywall") private var didSeeOnboardingPaywall = false
    private struct RecipeImportFeedback: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    @State private var didFinishOnboardingThisLaunch = false
    @State private var showOnboardingPaywall = false
    @State private var recipeImportFeedback: RecipeImportFeedback?

    private var showsOnboarding: Bool {
        if ProcessInfo.processInfo.arguments.contains("-PCCDForceOnboarding") {
            return !didFinishOnboardingThisLaunch
        }
        return !didCompleteOnboarding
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
            .onOpenURL { url in
                guard url.scheme?.lowercased() == "pocketccd" else { return }
                guard ProductAccess.canUseRecipeStudio(isFullUnlocked: PurchaseStore.shared.isFullUnlocked) else {
                    showOnboardingPaywall = true
                    return
                }
                if let imported = CustomRecipeStore.shared.importFromURL(url) {
                    recipeImportFeedback = RecipeImportFeedback(
                        title: String(localized: "Recipe imported"),
                        message: String(localized: "“\(imported.name)” is now active on \(imported.baseLook.shortName).")
                    )
                } else {
                    recipeImportFeedback = RecipeImportFeedback(
                        title: String(localized: "Couldn’t import recipe"),
                        message: String(localized: "This Pocket CCD recipe link is invalid or incomplete.")
                    )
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

    @ViewBuilder
    private var mainContent: some View {
        if showsOnboarding {
            PocketOnboardingView {
                withAnimation(.easeInOut(duration: 0.28)) {
                    didCompleteOnboarding = true
                    didFinishOnboardingThisLaunch = true
                }
                if !isUITestRun && !didSeeOnboardingPaywall && !PurchaseStore.shared.isFullUnlocked {
                    didSeeOnboardingPaywall = true
                    showOnboardingPaywall = true
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.985)))
        } else {
            NavigationStack {
                CameraScreen()
            }
            .transition(.opacity)
            .fullScreenCover(isPresented: $showOnboardingPaywall) {
                UpgradeView(store: PurchaseStore.shared)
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
