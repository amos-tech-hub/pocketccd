import SwiftUI

@main
struct PocketCCDApp: App {
    @AppStorage("didCompleteOnboarding") private var didCompleteOnboarding = false
    @AppStorage("didSeeOnboardingPaywall") private var didSeeOnboardingPaywall = false
    @State private var didFinishOnboardingThisLaunch = false
    @State private var showOnboardingPaywall = false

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
                    if showsOnboarding {
                        PocketOnboardingView {
                            didCompleteOnboarding = true
                            didFinishOnboardingThisLaunch = true
                            if !isUITestRun && !didSeeOnboardingPaywall && !PurchaseStore.shared.isFullUnlocked {
                                didSeeOnboardingPaywall = true
                                showOnboardingPaywall = true
                            }
                        }
                    } else {
                        NavigationStack {
                            CameraScreen()
                        }
                        .fullScreenCover(isPresented: $showOnboardingPaywall) {
                            UpgradeView(store: PurchaseStore.shared)
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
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
