import XCTest

final class WindowsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ flags: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"] + flags
        app.launch()
        return app
    }

    func testDiskRingOpensDiskClean() {
        let app = launch(["--open-popover-window"])
        let popover = app.windows["Rondo"]
        XCTAssertTrue(popover.waitForExistence(timeout: 10))
        popover.buttons["Disk"].click()
        let window = app.windows["diskClean"]
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        // Mole may or may not be installed on the test machine: either the modes or the setup screen
        if window.radioButtons["Clean"].waitForExistence(timeout: 5) {
            XCTAssertTrue(window.radioButtons["Overview"].exists)
            XCTAssertTrue(window.descendants(matching: .any)["Folder map"].waitForExistence(timeout: 30))
            window.radioButtons["Clean"].click()
            XCTAssertTrue(window.buttons["Preview Clean"].waitForExistence(timeout: 5))
        } else {
            XCTAssertTrue(window.buttons["Check Again"].exists, window.debugDescription)
        }
    }

    func testSystemMonitorOpensFromRing() {
        let app = launch(["--open-popover-window"])
        let popover = app.windows["Rondo"]
        XCTAssertTrue(popover.waitForExistence(timeout: 10))
        popover.buttons["All Processes"].click()
        let window = app.windows["systemMonitor"]
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        XCTAssertTrue(window.textFields["Search processes"].exists)
    }

    func testStayAwakeAndKeyboardLock() {
        let app = launch(["--open-popover-window"])
        let popover = app.windows["Rondo"]
        XCTAssertTrue(popover.waitForExistence(timeout: 10))
        popover.radioButtons["1h"].click()
        XCTAssertTrue(
            popover.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Until' OR label BEGINSWITH 'Until'"))
                .firstMatch.waitForExistence(timeout: 3), popover.debugDescription)
        popover.radioButtons["Off"].click()
        XCTAssertEqual(popover.radioButtons["Off"].value as? Int, 1)
        XCTAssertTrue(popover.buttons["Lock keyboard to clean it"].exists)
    }

    func testWelcomeWizardGoesForwardBackAndFinishes() {
        let app = launch(["--open-welcome"])
        let window = app.windows["welcome"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        XCTAssertFalse(window.buttons["Back"].exists)
        window.buttons["Get started"].click()
        window.buttons["Continue"].click()
        XCTAssertTrue(window.staticTexts["Choose what Rondo can do"].waitForExistence(timeout: 3))
        window.buttons["Back"].click()
        XCTAssertTrue(window.staticTexts["What Rondo does"].waitForExistence(timeout: 3))
        window.buttons["Continue"].click()
        window.buttons["Continue"].click()
        window.buttons["Let's go"].click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 3))
    }

    func testAboutWindowShowsVersionAndLinks() {
        let app = launch(["--open-about"])
        let window = app.windows["about"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        XCTAssertTrue(window.staticTexts["Rondo"].exists)
        XCTAssertTrue(window.descendants(matching: .any)["GitHub"].firstMatch.exists)
        XCTAssertTrue(window.descendants(matching: .any)["Report a Problem"].firstMatch.exists)
        window.buttons["Settings"].click()
        XCTAssertTrue(app.windows["settings"].waitForExistence(timeout: 5))
    }
}
