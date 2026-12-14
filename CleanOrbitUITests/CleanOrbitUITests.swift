import XCTest

/// Runs the app with sample data (-uitest) and saves screenshots of the main screens.
final class CleanOrbitUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testMainScreens() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest"]
        app.launch()

        XCTAssertTrue(app.staticTexts["home.reclaimable"].waitForExistence(timeout: 10))
        shot(app, "01-home")

        app.buttons["category.similar"].tap()
        XCTAssertTrue(app.buttons["detail.moveToBin"].waitForExistence(timeout: 5))
        shot(app, "02-similar")
        app.buttons["detail.moveToBin"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.tabBars.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["swipe.keep"].waitForExistence(timeout: 5))
        shot(app, "03-swipe")
        app.buttons["swipe.bin"].tap()

        app.tabBars.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(app.buttons["bin.empty"].waitForExistence(timeout: 5))
        shot(app, "04-bin")

        app.tabBars.buttons.element(boundBy: 3).tap()
        shot(app, "05-more")
    }
}
