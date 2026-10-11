import XCTest

/// The theme picker, driven the way a reader would.
///
/// Worth a UI test rather than a unit test because the thing that can break is
/// not the stored value — it is whether choosing a theme actually re-skins the
/// screens. The assertion is therefore made on another tab: Terminal sets its
/// titles as prompt lines in the content and gives the navigation bar up, so a
/// screen still showing the system's large title is a screen the skin did not
/// reach.
final class ThemeUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // A clean slate: the theme is stored in UserDefaults, and a run that
        // inherited Terminal from the run before would pass without testing
        // anything.
        app.launchArguments += ["-skin", "sanctuary"]
        app.launch()
    }

    /// `.any`, not `.staticTexts` or `.cells`: each of these rows is a stack
    /// flattened into one accessibility element, and SwiftUI publishes those
    /// as `other`. Matched on the identifier rather than on the label, which
    /// carries the whole description of the theme after its name.
    /// Returns whether iOS confirmed an icon change, which is the only
    /// observable proof that the theme reached the home screen.
    @discardableResult
    private func choose(_ theme: String) -> Bool {
        open("Settings")
        let row = app.descendants(matching: .any)
            .matching(identifier: "skin.\(theme.lowercased())").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "\(theme) is not offered in Settings")
        row.tap()
        return dismissIconAlert()
    }

    /// iOS puts up its own alert whenever an app changes its icon, and there
    /// is no public way to silence it. It has to be dismissed rather than
    /// ignored: an undismissed system alert swallows every tap that follows,
    /// so a test that did not know about it would fail two lines later for
    /// the wrong reason.
    @discardableResult
    private func dismissIconAlert(timeout: TimeInterval = 5) -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let button = springboard.alerts.buttons.firstMatch
        guard button.waitForExistence(timeout: timeout) else { return false }
        button.tap()
        // SpringBoard hands focus back a beat after the alert goes, and the
        // first tap sent into that gap is simply dropped — which showed up as
        // a tab that never changed and an assertion about a navigation bar
        // three lines later.
        _ = app.wait(for: .runningForeground, timeout: 5)
        return true
    }

    /// Switches tabs, and makes sure it took.
    private func open(_ tab: String) {
        let button = app.tabBars.buttons[tab]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "the \(tab) tab is missing")
        button.tap()
        if !button.isSelected { button.tap() }
        XCTAssertTrue(button.isSelected, "the \(tab) tab did not take")
    }

    func testTerminalReskinsTheBook() throws {
        choose("Terminal")

        open("Prayers")
        // Terminal's masthead. Its absence means the skin stopped at Settings.
        // `.any`, not `.staticTexts`: the prompt line is an HStack flattened
        // into one element, and SwiftUI publishes those as `other` rather than
        // as text.
        //
        // Every prompt line on screen matches, not only this screen's: a
        // TabView keeps the tab you came from mounted, so Settings' own
        // prompt is still in the tree and `firstMatch` returns whichever the
        // query happens to reach first.
        let prompts = app.descendants(matching: .any).matching(identifier: "prompt.line")
        XCTAssertTrue(prompts.firstMatch.waitForExistence(timeout: 10),
                      "Terminal's prompt line is missing from Today")
        XCTAssertTrue(prompts.allElementsBoundByIndex.contains { $0.label == "Western Rite" },
                      "no prompt line is carrying this page's name; saw "
                      + "\(prompts.allElementsBoundByIndex.map { $0.label })")
        XCTAssertFalse(app.navigationBars["Western Rite"].exists,
                       "the navigation title should be gone in Terminal")

        // And back again, so the test also covers the way out.
        choose("Sanctuary")
        open("Prayers")
        XCTAssertTrue(app.navigationBars["Western Rite"].waitForExistence(timeout: 10),
                      "Sanctuary did not get its navigation title back; the bars "
                      + "on screen are \(app.navigationBars.allElementsBoundByIndex.map { $0.identifier })")
    }

    /// The home screen icon follows the theme.
    ///
    /// There is no API to read back which icon a *test* is looking at, so the
    /// assertion is on the alert iOS raises: it is only shown when
    /// `setAlternateIconName` succeeded, which makes its absence the one
    /// visible symptom of the alternate icon having been left out of the
    /// bundle — the mistake this is really guarding against, since the
    /// catalogue needs two build settings to ship it and dropping either one
    /// fails silently.
    func testTheIconFollowsTheTheme() throws {
        // Put the icon back to the primary one first. The alternate outlives
        // the app's own defaults — it is set on the device, and the launch
        // argument above does not reach it — so a run that followed one which
        // had already switched would be asking for an icon that was in place,
        // and `setAlternateIconName` neither acts nor alerts for that.
        choose("Sanctuary")

        XCTAssertTrue(choose("Terminal"),
                      "iOS did not confirm an icon change, so AppIcon-Terminal "
                      + "is not in the bundle or was not accepted")
    }
}
