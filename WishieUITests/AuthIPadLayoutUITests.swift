//
//  AuthIPadLayoutUITests.swift
//  WishieUITests
//

import XCTest

/// Layout of the auth screens in the iPad `column` (portrait) and `split` (landscape) modes.
/// Assumes an 11-inch iPad: a 13-inch one is wide enough to split in portrait too.
final class AuthIPadLayoutUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
    }

    override func tearDown() async throws {
        await MainActor.run {
            XCUIDevice.shared.orientation = .portrait
        }
    }

    // MARK: Helpers

    /// Launches straight into the unauthenticated state, whatever is stored on the simulator.
    @MainActor
    private func launchUnauthenticated(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedOnboarding", "YES", "-userid", ""]
        app.launchArguments += extraArguments
        app.launch()
        return app
    }

    @MainActor
    private func openLogin(_ app: XCUIApplication) {
        let login = app.buttons["auth.loginButton"]
        XCTAssertTrue(login.waitForExistence(timeout: 10))
        login.tap()
        XCTAssertTrue(app.staticTexts["auth.login.title"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func openSignUp(_ app: XCUIApplication) {
        let signUp = app.buttons["auth.signUpLink"]
        XCTAssertTrue(signUp.waitForExistence(timeout: 10))
        signUp.tap()
        XCTAssertTrue(app.staticTexts["auth.signup.title"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func type(_ text: String, into element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        // The keyboard's Done bar can cover the next field, and the tap would land on the bar.
        let done = XCUIApplication().toolbars.buttons["Done"].firstMatch
        if done.exists, element.frame.maxY > done.frame.minY {
            done.tap()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        }
        element.tap()
        element.typeText(text)
    }

    /// Turns the device and waits until the window has taken the matching wide or tall shape.
    @MainActor
    private func rotate(_ orientation: UIDeviceOrientation, _ app: XCUIApplication) {
        XCUIDevice.shared.orientation = orientation
        let window = app.windows.firstMatch
        let matchesShape = NSPredicate { _, _ in
            let frame = window.frame
            return orientation.isLandscape ? frame.width > frame.height : frame.height > frame.width
        }
        let settled = XCTNSPredicateExpectation(predicate: matchesShape, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [settled], timeout: 10), .completed, "The window did not rotate")
        // The window takes its new size before the content has finished animating into it.
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func brandTagline(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["auth.brand.tagline"]
    }

    // MARK: Landing

    @MainActor
    func testLandingButtonsAreCappedInPortrait() throws {
        let app = launchUnauthenticated()
        rotate(.portrait, app)

        let login = app.buttons["auth.loginButton"]
        XCTAssertTrue(login.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(login.frame.width, 420.5)
        XCTAssertEqual(login.frame.midX, app.windows.firstMatch.frame.midX, accuracy: 1)
        XCTAssertFalse(brandTagline(app).exists)
    }

    @MainActor
    func testLandingIsSplitInLandscape() throws {
        let app = launchUnauthenticated()
        rotate(.landscapeLeft, app)

        let middle = app.windows.firstMatch.frame.midX
        let login = app.buttons["auth.loginButton"]
        XCTAssertTrue(login.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(login.frame.width, 420.5)
        XCTAssertGreaterThanOrEqual(login.frame.minX, middle)

        let tagline = brandTagline(app)
        XCTAssertTrue(tagline.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(tagline.frame.maxX, middle)
    }

    @MainActor
    func testLandingStillNavigatesAfterRotation() throws {
        let app = launchUnauthenticated()
        rotate(.landscapeLeft, app)
        rotate(.portrait, app)
        rotate(.landscapeLeft, app)

        openLogin(app)
        XCTAssertTrue(brandTagline(app).exists, "The brand pane stays beside the pushed screen")
        app.buttons["auth.backButton"].tap()
        openSignUp(app)
    }

    @MainActor
    func testBrandPaneStaysPutWhenKeyboardOpens() throws {
        let app = launchUnauthenticated()
        rotate(.landscapeLeft, app)
        openLogin(app)

        let tagline = brandTagline(app)
        XCTAssertTrue(tagline.waitForExistence(timeout: 5))
        let before = tagline.frame

        app.textFields["auth.field.email"].tap()
        try XCTSkipUnless(
            app.keyboards.firstMatch.waitForExistence(timeout: 5),
            "Needs the software keyboard: disconnect the simulator's hardware keyboard"
        )
        Thread.sleep(forTimeInterval: 1)

        XCTAssertEqual(tagline.frame, before)
    }

    @MainActor
    func testLandingStaysUsableAtLargestTextSize() throws {
        let app = launchUnauthenticated(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ])

        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            rotate(orientation, app)
            let login = app.buttons["auth.loginButton"]
            XCTAssertTrue(login.waitForExistence(timeout: 10))
            XCTAssertTrue(login.isHittable)
            XCTAssertTrue(app.buttons["auth.signUpLink"].isHittable)
        }
    }
}
