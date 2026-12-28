import XCTest

/// Sending an order of prayers, and being sent one.
///
/// The share sheet itself belongs to iOS and needs a second phone to mean
/// anything, so sending is only driven as far as the sheet opening. Receiving
/// is driven in full, by the link and by a file.
///
/// Compline is the office used, not Morning Prayer, because arrangements
/// outlive a launch and ArrangeUITests leaves Morning Prayer rearranged.
/// Each test starts by putting Compline back as printed, through the app's own
/// button, so a run that failed halfway cannot spoil the next one.
@MainActor
final class SharedOrderUITests: XCTestCase {

    private let office = "western-compline"
    // As the page draws them: headings are set in capitals.
    private let printedFirst = "THE CONFESSION"
    private let sentFirst = "SUB TUUM PRAESIDIUM"
    private let sentSecond = "PSALM 4"

    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        restoreComplineIfArranged()
        // Again, because looking at Compline left its sheet over the tabs.
        app.launch()
    }

    // MARK: Sending

    func testArrangeSheetOffersToSend() {
        app.tabBars.buttons["Prayers"].tap()
        let morning = app.staticTexts["Morning Prayer"]
        XCTAssertTrue(morning.waitForExistence(timeout: 10), "Morning Prayer not listed")
        morning.tap()
        openArrange()
        XCTAssertTrue(app.navigationBars["Morning Prayer"].exists)

        let send = app.buttons["order.send"]
        scrollTo(send)
        XCTAssertTrue(send.isEnabled, "Send this order is disabled with prayers in the list")
        attach("s1-send-row")

        send.tap()
        let preview = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Morning Prayer — order of prayers'")).firstMatch
        if !preview.waitForExistence(timeout: 15) { dumpTree("share-sheet") }
        XCTAssertTrue(preview.exists, "the share sheet did not open on this order")
        attach("s2-share-sheet")
    }

    // MARK: Receiving

    func testAcceptingAnOrderUsesIt() {
        app.open(link(to: reordered()))
        let alert = confirmation()
        XCTAssertTrue(alert.staticTexts["It has 3 prayers and replaces the printed order."].exists,
                      "the confirmation does not say what it would do")
        attach("r1-confirmation")
        alert.buttons["Use this order"].tap()

        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 10),
                      "the office did not open as the reader's own arrangement")
        assertFirst(sentFirst, before: sentSecond)
        XCTAssertFalse(app.staticTexts[printedFirst].exists,
                       "a prayer the order left out is still on the page")
        attach("r2-received")

        // A second order now replaces the reader's own, and has to say so.
        app.open(link(to: reordered(extra: [["page": office, "heading": "no-such-prayer"]])))
        XCTAssertTrue(confirmation().staticTexts[
            "It has 3 prayers and replaces your own arrangement. "
            + "1 more is not in this edition and will be skipped."].exists,
                      "the confirmation does not mention what is replaced or skipped")
        attach("r3-second-order")
        confirmation().buttons["Cancel"].tap()

        restoreComplineIfArranged()
    }

    /// What Messages, Mail and AirDrop hand over is a file, so the file has to
    /// open the same question. A simulator lets the test write one where the
    /// app can read it, which a phone would not.
    func testOpeningAFileAsksToo() throws {
        #if targetEnvironment(simulator)
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("Compline.prayerorder")
        try JSONSerialization.data(withJSONObject: reordered()).write(to: file)

        app.open(file)
        confirmation().buttons["Use this order"].tap()
        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 10),
                      "the office did not open as the reader's own arrangement")
        assertFirst(sentFirst, before: sentSecond)
        restoreComplineIfArranged()

        // Over the limit, and otherwise a perfectly good order.
        var huge = reordered()
        huge["title"] = String(repeating: "x", count: 300 * 1024)
        try JSONSerialization.data(withJSONObject: huge).write(to: file)
        app.open(file)
        XCTAssertTrue(app.alerts["This order could not be read."].waitForExistence(timeout: 10),
                      "a file over the size limit was not refused")
        #else
        throw XCTSkip("a test cannot put a file where the app can read it on a phone")
        #endif
    }

    func testCancellingLeavesTheOfficeAsPrinted() {
        app.open(link(to: reordered()))
        confirmation().buttons["Cancel"].tap()

        openCompline()
        XCTAssertFalse(app.staticTexts["YOUR ARRANGEMENT"].exists,
                       "cancelling saved the order anyway")
        assertFirst(printedFirst, before: sentFirst)
    }

    /// The question has to reach a reader who has a sheet up, and the editor
    /// must not be left holding the old order for Done to write back.
    func testAnOrderArrivingWhileArranging() {
        openCompline()
        openArrange()
        let rows = app.staticTexts.matching(identifier: "prayer.row")
        let added = rows.matching(NSPredicate(format: "label CONTAINS 'The Jesus Prayer'")).firstMatch
        scrollTo(app.buttons["Add a prayer"])
        app.buttons["Add a prayer"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "palette has no search field")
        field.tap()
        field.typeText("Jesus")
        let jesus = app.staticTexts["The Jesus Prayer"]
        XCTAssertTrue(jesus.waitForExistence(timeout: 10))
        jesus.tap()
        XCTAssertTrue(added.waitForExistence(timeout: 10), "the prayer was not added")

        // Being sent an order must not cost anyone the edits they have open.
        deliver(link(to: reordered()))
        attach("r4-over-arrange-sheet")
        confirmation().buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars.buttons["Done"].waitForExistence(timeout: 5),
                      "the arrange sheet closed because an order arrived")
        XCTAssertTrue(added.exists, "cancelling lost the reader's unsaved edits")

        deliver(link(to: reordered()))
        confirmation().buttons["Use this order"].tap()

        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 10),
                      "the office did not come back showing the order")
        XCTAssertTrue(app.navigationBars.buttons["Done"].waitForNonExistence(timeout: 10),
                      "the arrange sheet is still open over the new order")
        assertFirst(sentFirst, before: sentSecond)
        restoreComplineIfArranged()
    }

    /// The same, from an office opened in a tab, where the page to be opened
    /// has to wait for the arrange sheet to leave.
    func testAnOrderArrivingWhileArrangingInATab() {
        app.tabBars.buttons["Prayers"].tap()
        let morning = app.staticTexts["Morning Prayer"]
        XCTAssertTrue(morning.waitForExistence(timeout: 10), "Morning Prayer not listed")
        morning.tap()
        openArrange()
        app.buttons["Add a prayer"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))

        deliver(link(to: reordered()))
        confirmation().buttons["Use this order"].tap()

        XCTAssertTrue(app.navigationBars["Compline"].waitForExistence(timeout: 10),
                      "Compline did not open over the tab")
        assertFirst(sentFirst, before: sentSecond)
        restoreComplineIfArranged()
    }

    func testUnreadableLinksChangeNothing() {
        var wrongVersion = reordered()
        wrongVersion["v"] = 2
        var noSuchOffice = reordered()
        noSuchOffice["page"] = "no-such-office"
        var nothingKnown = reordered()
        nothingKnown["prayers"] = [["page": "x", "heading": "y"]]
        var empty = reordered()
        empty["prayers"] = [[String: String]]()
        var tooMany = reordered()
        tooMany["prayers"] = Array(repeating: ["page": office, "heading": "j1"], count: 501)

        let links = [URL(string: "prayers://order?d=not*an*order")!,
                     URL(string: "prayers://order")!]
            + [wrongVersion, noSuchOffice, nothingKnown, empty, tooMany].map(link)
        for url in links {
            app.open(url)
            let alert = app.alerts["This order could not be read."]
            XCTAssertTrue(alert.waitForExistence(timeout: 10),
                          "no alert for \(url.absoluteString.prefix(120))")
            alert.buttons["OK"].tap()
            XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        }
        XCTAssertEqual(app.state, .runningForeground)

        openCompline()
        XCTAssertFalse(app.staticTexts["YOUR ARRANGEMENT"].exists)
        assertFirst(printedFirst, before: sentFirst)
    }

    // MARK: Helpers

    /// Compline's last prayer first, then two from the middle. Ids are the
    /// ones in ios/Content/content.json.
    private func reordered(extra: [[String: String]] = []) -> [String: Any] {
        ["v": 1, "page": office, "title": "Compline",
         "prayers": ["j9", "j2", "j6"].map { ["page": office, "heading": $0] } + extra]
    }

    private func link(to payload: [String: Any]) -> URL {
        let json = try! JSONSerialization.data(withJSONObject: payload)
        let d = json.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return URL(string: "prayers://order?d=\(d)")!
    }

    /// Hands a link to the app as it stands. `app.open(_:)` will not do for
    /// that: it terminates the app and launches it on the link, so whatever
    /// sheet was open is gone before the link arrives.
    private func deliver(_ url: URL) {
        XCUIDevice.shared.system.open(url)
        // iOS may ask first, since the link comes from outside the app.
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if ask.waitForExistence(timeout: 2) { ask.tap() }
    }

    private func confirmation() -> XCUIElement {
        let alert = app.alerts["Use this order for Compline?"]
        if !alert.waitForExistence(timeout: 10) { dumpTree("no-confirmation") }
        XCTAssertTrue(alert.exists, "the app did not ask before using the order")
        return alert
    }

    private func openCompline() {
        app.open(URL(string: "prayers://page/\(office)")!)
        XCTAssertTrue(app.navigationBars["Compline"].waitForExistence(timeout: 10),
                      "Compline did not open")
    }

    private func openArrange() {
        let arrange = app.buttons["Arrange this office"].firstMatch
        XCTAssertTrue(arrange.waitForExistence(timeout: 10), "Arrange button missing")
        arrange.tap()
        XCTAssertTrue(app.navigationBars.buttons["Done"].waitForExistence(timeout: 10),
                      "Arrange sheet did not open")
    }

    private func restoreComplineIfArranged() {
        openCompline()
        guard app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 1) else { return }
        openArrange()
        let restore = app.buttons["Restore printed order"]
        scrollTo(restore)
        restore.tap()
        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForNonExistence(timeout: 10),
                      "Compline was not restored")
    }

    /// The row sits under the whole office, so it may not be drawn yet.
    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) is not on the sheet")
    }

    /// The page draws every prayer, on screen or not, so position is order.
    private func assertFirst(_ first: String, before second: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let a = app.staticTexts[first].firstMatch, b = app.staticTexts[second].firstMatch
        XCTAssertTrue(a.waitForExistence(timeout: 10), "\(first) is not on the page",
                      file: file, line: line)
        XCTAssertTrue(b.exists, "\(second) is not on the page", file: file, line: line)
        XCTAssertLessThan(a.frame.minY, b.frame.minY,
                          "\(first) should come before \(second)", file: file, line: line)
    }

    private func dumpTree(_ why: String) {
        let a = XCTAttachment(string: app.debugDescription)
        a.name = "tree-\(why)"
        a.lifetime = .keepAlways
        add(a)
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
