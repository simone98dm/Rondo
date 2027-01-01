import XCTest

final class PopoverUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--open-popover-window"] + extra
        app.launch()
        return app
    }

    func testAllTabsAreReachable() {
        let app = launch()
        let window = app.windows["Rondo"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        for title in ["Now", "Windows", "Files"] {
            let tab = window.buttons[title]
            XCTAssertTrue(tab.exists, "missing tab \(title)")
            tab.click()
        }
    }

    func testCommandNumberSwitchesTabs() {
        let app = launch()
        let window = app.windows["Rondo"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        window.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(window.staticTexts["Accessibility Required"].waitForExistence(timeout: 3))
        window.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(window.buttons["Tools, compress, crop, metadata"].waitForExistence(timeout: 3))
    }

    func testGearOpensSettingsWindow() {
        let app = launch()
        let window = app.windows["Rondo"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        window.buttons["Settings"].click()
        XCTAssertTrue(app.windows["settings"].waitForExistence(timeout: 5))
    }

    func testConverterCanBeTurnedBackOnFromFilesTab() {
        let app = launch(["--open-settings=files"])
        let settings = app.windows["settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        // the popover window can cover the switch: bring Settings to the front, then the popover again
        settings.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.95)).click()
        settings.switches["Open wheels while dragging files"].firstMatch.click()
        let window = app.windows["Rondo"]
        settings.buttons[XCUIIdentifierCloseWindow].click()
        window.buttons["Files"].click()
        XCTAssertTrue(window.buttons["Turn On"].waitForExistence(timeout: 3))
        window.buttons["Turn On"].click()
        XCTAssertTrue(window.buttons["Convert, to another format"].waitForExistence(timeout: 3))
    }

    func testTabStateSurvivesSwitching() {
        let app = launch()
        let window = app.windows["Rondo"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        window.radioButtons["CPU"].click()
        window.typeKey("3", modifierFlags: .command)
        window.typeKey("1", modifierFlags: .command)
        XCTAssertEqual(window.radioButtons["CPU"].value as? Int, 1)
    }

    func testWindowHugsTheSelectedTab() {
        let app = launch()
        let window = app.windows["Rondo"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        let now = window.frame.height
        window.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(window.buttons["Convert, to another format"].waitForExistence(timeout: 3))
        XCTAssertLessThan(window.frame.height, now)
    }
}
