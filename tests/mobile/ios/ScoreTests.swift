import XCTest

final class ScoreTests: XCTestCase {
    @MainActor
    func testCompiledCallsAndRestoration() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Calculate"].waitForExistence(timeout: 12))

        func calculate(_ expected: String) {
            app.buttons["Calculate"].tap()
            XCTAssertEqual(app.staticTexts["result"].label, expected)
        }
        func enter(_ x: String, _ y: String) {
            app.buttons["Clear"].tap()
            for (key, value) in [("number", x), ("change", y)] {
                let field = app.textFields[key]
                field.tap()
                field.typeText(value)
            }
        }
        calculate("Score: 42")
        app.buttons["Clear"].tap()
        calculate("Enter two integers")
        enter("1", "-1")
        calculate("Adjustment must be nonnegative")
        enter(String(Int64.max), "0")
        calculate("Score out of range")
        enter("-7", "2")
        calculate("Score: -9")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["result"].waitForExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts["result"].label, "Score: -9")
        calculate("Score: 42")
    }
}
