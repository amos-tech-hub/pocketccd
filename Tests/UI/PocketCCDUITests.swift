import XCTest

/// End-to-end smoke test against the Simulator stub camera:
/// onboarding → camera → shutter → result sheet → close.
@MainActor
final class PocketCCDUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOnboardingCameraAndResult() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-PCCDForceOnboarding",
            "-PCCDUITestResetState",
            "-PCCDUITestStubCamera",
            "-hasSeenCaptureGuide", "YES",
            "-capturePreviewEnabled", "YES",
            "-autoSaveEnabled", "NO",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()

        let start = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Shoot your first photo")
        ).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15), "onboarding CTA missing")
        start.tap()

        let shutter = app.buttons["Take photo"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 20), "camera chrome missing")
        shutter.tap()

        let close = app.buttons["Close preview"]
        XCTAssertTrue(close.waitForExistence(timeout: 30), "result preview missing")
        XCTAssertTrue(
            app.buttons["RETRY"].exists || app.buttons["SAVE TO PHOTOS"].exists,
            "result actions missing"
        )

        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "onboarding-camera-result"
        attachment.lifetime = .keepAlways
        add(attachment)

        close.tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 10), "camera did not return after closing result")
    }

    func testCameraPickerOpensAndDismissesCleanly() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-PCCDUITestResetState",
            "-PCCDUITestStubCamera",
            "-didCompleteOnboarding", "YES",
            "-didSeeOnboardingPaywall", "YES",
            "-hasSeenCaptureGuide", "YES",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()

        let shutter = app.buttons["Take photo"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 20), "camera chrome missing")

        let pickerTrigger = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "tap to switch cameras")
        ).firstMatch
        XCTAssertTrue(pickerTrigger.waitForExistence(timeout: 10), "camera switcher button missing")
        pickerTrigger.tap()

        let closePicker = app.buttons["Close camera picker"]
        XCTAssertTrue(closePicker.waitForExistence(timeout: 10), "18-body camera picker did not open")
        closePicker.tap()

        XCTAssertTrue(shutter.waitForExistence(timeout: 10), "camera did not return after closing picker")
    }
}
