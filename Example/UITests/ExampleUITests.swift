import XCTest

/// Drives the example app the way a person would: taps, the back button and the back swipe.
@MainActor
final class ExampleUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["NO_RESTORE"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 10))
    }

    func testLinkInChatPushesOverTheChat() {
        app.buttons["Group chat 1"].tap()
        XCTAssertTrue(app.navigationBars["Chat 1"].waitForExistence(timeout: 5))

        app.buttons["Lesson 1"].tap()
        XCTAssertTrue(app.staticTexts["Lesson 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["Chat 1"].exists)

        app.buttons["Back"].tap()
        XCTAssertTrue(app.navigationBars["Chat 1"].waitForExistence(timeout: 5), "back lands on the chat, not the inbox")
    }

    func testBackSwipeFromTheEdge() {
        app.buttons["Group chat 2"].tap()
        XCTAssertTrue(app.navigationBars["Chat 2"].waitForExistence(timeout: 5))

        swipeBack(from: 0.01)
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 5))
    }

    /// No system bar and a sideways pager: a swipe in the middle pages, one from the edge goes back.
    func testEdgeOnlyPageWithoutBar() {
        app.buttons["Clips"].tap()
        XCTAssertTrue(app.staticTexts["Clip 1"].waitForExistence(timeout: 5))

        app.swipeLeft()
        XCTAssertTrue(app.staticTexts["Clip 2"].waitForExistence(timeout: 5))
        swipeBack(from: 0.5)
        XCTAssertTrue(app.staticTexts["Clip 1"].waitForExistence(timeout: 5), "a swipe in the middle pages back, it doesn't pop")
        XCTAssertFalse(app.navigationBars["Inbox"].exists)

        swipeBack(from: 0.01)
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 5))
    }

    func testSwipeBackOff() {
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        swipeBack(from: 0.01)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.navigationBars["Inbox"].exists)
    }

    func testSheetHandsBackAValue() {
        app.buttons["Group chat 1"].tap()
        app.buttons["Pick a sticker"].tap()
        XCTAssertTrue(app.navigationBars["Stickers"].waitForExistence(timeout: 5))

        app.buttons["🍋"].tap()
        XCTAssertTrue(app.staticTexts["You picked 🍋"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Chat 1"].exists)
    }

    func testLinkOpensItsPage() {
        app.buttons["Open link hostingrouter://u/ada"].tap()
        XCTAssertTrue(app.staticTexts["@ada"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["ada"].exists)
    }

    func testSheetHasItsOwnStack() {
        app.buttons["New post (a sheet with its own stack)"].tap()
        XCTAssertTrue(app.navigationBars["New post"].waitForExistence(timeout: 5))

        app.buttons["Audience"].tap()
        XCTAssertTrue(app.navigationBars["Audience"].waitForExistence(timeout: 5))
        app.buttons["Friends"].tap()
        XCTAssertTrue(app.navigationBars["New post"].waitForExistence(timeout: 5), "pop stays inside the sheet")

        app.buttons["Audience"].tap()
        app.buttons["Post now"].tap()
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 5), "one dismiss closes the whole sheet")
        XCTAssertFalse(app.navigationBars["Audience"].exists)
    }

    func testFlowPopsToAStepAndClearsTheStack() {
        app.buttons["Sign up (a flow that clears the stack)"].tap()
        app.buttons["Next"].tap()
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["Step 3 of 3"].waitForExistence(timeout: 5))

        app.buttons["Back to step 1"].tap()
        XCTAssertTrue(app.staticTexts["Step 1 of 3"].waitForExistence(timeout: 5))

        app.buttons["Next"].tap()
        app.buttons["Next"].tap()
        app.buttons["Finish"].tap()
        XCTAssertTrue(app.navigationBars["Welcome"].waitForExistence(timeout: 5))

        swipeBack(from: 0.01)
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 5), "the sign-up pages are gone")
    }

    func testPopToRoot() {
        app.buttons["Sign up (a flow that clears the stack)"].tap()
        app.buttons["Next"].tap()
        app.buttons["Next"].tap()
        app.buttons["Back to inbox"].tap()
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 5))
    }

    func testTabsKeepTheirOwnStacks() {
        app.buttons["Group chat 1"].tap()
        XCTAssertTrue(app.navigationBars["Chat 1"].waitForExistence(timeout: 5))

        tab("Profile").tap()
        XCTAssertTrue(app.staticTexts["@you"].waitForExistence(timeout: 5))
        app.buttons["Message"].tap()
        XCTAssertTrue(app.navigationBars["Chat 9"].waitForExistence(timeout: 5))

        tab("Inbox").tap()
        XCTAssertTrue(app.navigationBars["Chat 1"].waitForExistence(timeout: 5), "the Inbox tab kept its chat")
        tab("Inbox").tap()
        XCTAssertTrue(app.navigationBars["Inbox"].waitForExistence(timeout: 5), "tapping the selected tab pops to its root")

        tab("Profile").tap()
        XCTAssertTrue(app.navigationBars["Chat 9"].waitForExistence(timeout: 5), "and the Profile tab kept its own")
    }

    func testLessonHidesTheTabBar() {
        XCTAssertTrue(tab("Profile").isHittable)
        app.buttons["Group chat 1"].tap()
        app.buttons["Lesson 1"].tap()
        XCTAssertTrue(app.staticTexts["Lesson 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(tab("Profile").isHittable)
        app.buttons["Back"].tap()
        XCTAssertTrue(app.navigationBars["Chat 1"].waitForExistence(timeout: 5))
        XCTAssertTrue(tab("Profile").isHittable)
    }

    /// A tab's button: in the tab bar, or in the side bar iPhone Duo moves it to.
    private func tab(_ label: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[label]
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    private func swipeBack(from x: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.05)
    }
}
