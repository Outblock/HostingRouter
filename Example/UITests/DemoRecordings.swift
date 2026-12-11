import XCTest

/// Slow walk-throughs for the README's screen recordings. Skipped unless `TEST_RUNNER_DEMO=1` is set
/// (`scripts/record-demos.py` sets it and records each one).
@MainActor
final class DemoRecordings: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DEMO"] == "1", "recordings only")
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["NO_RESTORE"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 10))
        pause(3)   // the recording starts once the inbox is up
    }

    func testDemoPushPop() {
        tap("Group chat 1")
        tap("Lesson 1")
        tap("Back")
        app.staticTexts["and @ada's profile"].tap(); pause()
        swipeBack()
        swipeBack()
    }

    func testDemoSheetStack() {
        tap("New post (a sheet with its own stack)")
        tap("Audience")
        tap("Friends")
        tap("Audience")
        tap("Post now")
    }

    func testDemoClearStack() {
        tap("Sign up (a flow that clears the stack)")
        tap("Next")
        tap("Next")
        tap("Back to step 1")
        tap("Next")
        tap("Next")
        tap("Finish")
        swipeBack()
    }

    func testDemoLink() {
        tap("Group chat 2")
        tap("Pick a sticker")
        tap("🔥")
        swipeBack()
        tap("Open link hostingrouter://u/ada")
        tap("Message")
    }

    func testDemoTabs() {
        tap("Group chat 1")
        tapTab("Profile")
        tap("Message")
        tapTab("Inbox")
        tapTab("Inbox")
        tapTab("Profile")
    }

    private func tapTab(_ label: String) {
        tab(label).tap()
        pause()
    }

    private func tap(_ label: String) {
        let button = app.buttons[label]
        XCTAssertTrue(button.waitForExistence(timeout: 5), label)
        button.tap()
        pause()
    }

    /// A tab's button: in the tab bar, or in the side bar iPhone Duo moves it to.
    private func tab(_ label: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[label]
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    private func swipeBack() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.05)
        pause()
    }

    private func pause(_ seconds: TimeInterval = 1.2) { Thread.sleep(forTimeInterval: seconds) }
}
