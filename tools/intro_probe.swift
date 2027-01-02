// The first launch in the simulator, as tools/intro_probe.sh runs it: when iOS asks about notifications beside the
// introduction (issue #184). `probeOut` is the folder for the pictures.

import XCTest

final class Probe: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Whatever the language of the Mac, since the buttons are found by their words.
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    private func picture(_ name: String) {
        try! XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(probeOut)/\(name).png"))
    }

    /// A clean installation: the sheet, no question under it, and the question once the sheet is closed.
    private func closes(_ picture: String, _ close: (XCUIApplication) -> Void) {
        let app = launch()
        XCTAssert(app.buttons["Got it"].waitForExistence(timeout: 90), "no introduction")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 8), "asked under the sheet")
        close(app)
        let alert = springboard.alerts.firstMatch
        XCTAssert(alert.waitForExistence(timeout: 20), "never asked")
        XCTAssertFalse(app.buttons["Got it"].exists, "the sheet stayed")
        sleep(1)
        self.picture(picture)
        // The second button allows, in every language.
        alert.buttons.element(boundBy: 1).tap()
        app.terminate()
        app.launch()
        XCTAssert(app.buttons["Start capture"].waitForExistence(timeout: 90))
        XCTAssertFalse(app.buttons["Got it"].waitForExistence(timeout: 8), "the introduction came back")
    }

    func testButton() { closes("notification-question") { $0.buttons["Got it"].tap() } }

    func testDragged() {
        closes("notification-question-dragged") { app in
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        }
    }

    /// The file emptied after an installation that has answered: the sheet again, without the step about the question.
    func testEmptiedFile() {
        let app = launch()
        XCTAssert(app.buttons["Got it"].waitForExistence(timeout: 90), "an empty file showed no introduction")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Allow notifications'")).firstMatch.waitForExistence(timeout: 3))
        picture("shown-again")
        app.buttons["Got it"].tap()
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 8), "asked a second time")
    }
}
