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

    /// A 13-inch iPad is at least 1000pt wide in portrait, so it shows `split` there by design.
    @MainActor
    private func skipIfPortraitIsSplit(_ app: XCUIApplication) throws {
        try XCTSkipIf(
            app.windows.firstMatch.frame.width >= 1000,
            "This iPad is wide enough to use the split layout in portrait"
        )
    }

    @MainActor
    private func brandTagline(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["auth.brand.tagline"]
    }

    /// Scrolls the form by dragging in the empty margin right of the column. `app.swipeUp()` starts
    /// at the window's center, which can be the edge between the panes, the keyboard, or a focused
    /// field, where a drag moves the caret instead of scrolling.
    @MainActor
    private func scrollFormUp(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.38))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.12))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    // MARK: Landing

    @MainActor
    func testLandingButtonsAreCappedInPortrait() throws {
        let app = launchUnauthenticated()
        rotate(.portrait, app)
        try skipIfPortraitIsSplit(app)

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

    // MARK: Form screens

    @MainActor
    func testLoginFormIsCappedAndCentredInPortrait() throws {
        let app = launchUnauthenticated()
        rotate(.portrait, app)
        try skipIfPortraitIsSplit(app)
        openLogin(app)

        let primary = app.buttons["auth.primaryButton"]
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(primary.frame.width, 420.5)
        XCTAssertEqual(primary.frame.midX, app.windows.firstMatch.frame.midX, accuracy: 1)
        XCTAssertEqual(app.staticTexts["auth.login.title"].frame.minX, primary.frame.minX, accuracy: 1)
    }

    @MainActor
    func testLoginFormSitsInTheRightPaneInLandscape() throws {
        let app = launchUnauthenticated()
        rotate(.landscapeLeft, app)
        openLogin(app)

        let middle = app.windows.firstMatch.frame.midX
        let primary = app.buttons["auth.primaryButton"]
        XCTAssertTrue(primary.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(primary.frame.width, 420.5)
        XCTAssertGreaterThanOrEqual(primary.frame.minX, middle)

        let back = app.buttons["auth.backButton"]
        XCTAssertTrue(back.isHittable)
        XCTAssertGreaterThanOrEqual(back.frame.minX, middle)
    }

    @MainActor
    func testRotatingKeepsScreenTextAndFocus() throws {
        let app = launchUnauthenticated()
        rotate(.portrait, app)
        openLogin(app)

        let email = app.textFields["auth.field.email"]
        type("linh@example.co", into: email)

        rotate(.landscapeLeft, app)
        // No tap: the letter only lands in the field if it kept focus.
        app.typeText("m")
        XCTAssertEqual(email.value as? String, "linh@example.com")
        XCTAssertTrue(app.staticTexts["auth.login.title"].exists)

        rotate(.portrait, app)
        XCTAssertEqual(email.value as? String, "linh@example.com")
        XCTAssertTrue(app.staticTexts["auth.login.title"].exists)
    }

    @MainActor
    func testSignUpContinueIsReachableInBothOrientations() throws {
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            let app = launchUnauthenticated()
            rotate(orientation, app)
            openSignUp(app)

            type("linh@example.com", into: app.textFields["auth.field.email"])
            type("0901234567", into: app.textFields["auth.field.phone"])
            let keyboard = app.keyboards.firstMatch
            try XCTSkipUnless(
                keyboard.waitForExistence(timeout: 5),
                "Needs the software keyboard: disconnect the simulator's hardware keyboard"
            )

            let primary = app.buttons["auth.primaryButton"]
            for _ in 0..<3 where !primary.isHittable {
                scrollFormUp(app)
            }
            XCTAssertTrue(primary.isHittable)
            XCTAssertTrue(primary.isEnabled)
            XCTAssertTrue(keyboard.exists, "Continue must be reachable without closing the keyboard")
        }
    }

    @MainActor
    func testFooterButtonFollowsTheField() throws {
        let app = launchUnauthenticated()
        rotate(.portrait, app)
        openLogin(app)
        app.buttons["auth.forgotPasswordLink"].tap()
        XCTAssertTrue(app.staticTexts["auth.forgot.title"].waitForExistence(timeout: 5))

        let email = app.textFields["auth.field.email"]
        let primary = app.buttons["auth.primaryButton"]
        let gap = primary.frame.minY - email.frame.maxY
        XCTAssertGreaterThanOrEqual(gap, 0, "The button must not overlap the field")
        XCTAssertLessThanOrEqual(gap, 60)
    }

    // MARK: Overlays

    @MainActor
    func testBirthdayPickerFitsItsContent() throws {
        let app = launchUnauthenticated()
        rotate(.landscapeLeft, app)
        openSignUp(app)

        let birthday = app.buttons["auth.field.birthday"]
        for _ in 0..<3 where !birthday.isHittable {
            scrollFormUp(app)
        }
        birthday.tap()

        let done = app.buttons["auth.birthdayDoneButton"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertTrue(done.isHittable)
        XCTAssertLessThanOrEqual(done.frame.width, 420.5)

        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
    }
}
