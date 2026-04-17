import XCTest

final class PlaceholderUITests: XCTestCase {
    func test_appLaunches() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Ory Kratos native samples — placeholder"].waitForExistence(timeout: 5))
    }
}
