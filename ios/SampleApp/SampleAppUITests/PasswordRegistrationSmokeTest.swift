import XCTest

/// End-to-end smoke: launch the app, register a fresh identity via the UI,
/// assert the home screen appears. Uses a per-run email; leaves the identity
/// behind (admin cleanup happens via the integration tests).
///
/// Field identifiers come from Kratos registration flow inspection:
/// the dev project returns no label text for any node, so UINodeRenderer
/// falls back to `attrs.name` as the TextField/SecureField placeholder,
/// and "Submit" for the submit button.
final class PasswordRegistrationSmokeTest: XCTestCase {
    func test_register_then_seeHomeScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-session"]
        app.launch()

        // Nav to registration
        XCTAssertTrue(app.buttons["Register"].waitForExistence(timeout: 5))
        app.buttons["Register"].tap()

        let email = "uitest-\(UUID().uuidString.lowercased())@kratos-native-samples.example"
        let password = "Correct-Horse-Battery-Staple-42!"

        // Field placeholders are the Kratos node names (no label text returned
        // by the dev project schema, so UINodeRenderer uses attrs.name).
        let emailField = app.textFields["traits.email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 10))
        emailField.tap(); emailField.typeText(email)

        let firstField = app.textFields["traits.name.first"]
        XCTAssertTrue(firstField.waitForExistence(timeout: 5))
        firstField.tap(); firstField.typeText("UITest")

        let lastField = app.textFields["traits.name.last"]
        XCTAssertTrue(lastField.waitForExistence(timeout: 5))
        lastField.tap(); lastField.typeText("User")

        let passwordField = app.secureTextFields["password"]
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5))
        passwordField.tap(); passwordField.typeText(password)

        // Print all visible buttons so we can diagnose label mismatches
        // if this assertion fails on a different schema configuration.
        let allButtonLabels = app.buttons.allElementsBoundByIndex.map { $0.label }
        print("Available buttons at submit time: \(allButtonLabels)")

        // UINodeRenderer renders submit with attrs.label?.text ?? "Submit".
        // The dev project returns no label for the method submit node, so the
        // button is titled "Submit". Try a broader candidate list defensively.
        let candidates = ["Create account", "Submit", "Sign up", "Register", "Continue"]
        var tapped = false
        for label in candidates {
            if app.buttons[label].exists {
                app.buttons[label].tap()
                tapped = true
                break
            }
        }
        XCTAssertTrue(tapped, "could not find a submit button; saw: \(allButtonLabels)")

        // Assert home screen
        XCTAssertTrue(
            app.staticTexts["Signed in"].waitForExistence(timeout: 15),
            "expected 'Signed in' home screen after successful registration"
        )
    }
}
