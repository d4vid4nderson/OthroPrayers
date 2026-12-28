import Messages
import XCTest

/// Sending an order of prayers, and being sent one.
///
/// On a phone that can send messages, an order goes as a card in Messages. The
/// simulator cannot (`canSendText` is false), so what these drive on screen is
/// the plain link it falls back to: as far as the share sheet, whose Copy
/// action shows what it was given. Of the card, only its payload is tested.
/// The compose sheet, the bubble and the add-on are not covered here.
/// Receiving a link is driven in full, and a card's add-on hands over the same.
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
        let sheet = app.descendants(matching: .any)["ActivityListView"]
        if !sheet.waitForExistence(timeout: 15) { dumpTree("share-sheet") }
        XCTAssertTrue(sheet.exists, "the share sheet did not open")
        attach("s2-share-sheet")
    }

    /// The link handed over is the list on the screen, Done or no Done, and
    /// it is pasted back out as text because text is what a message carries.
    func testTheLinkSentIsTheListOnTheScreen() {
        openCompline()
        openArrange()

        dragThirdToTop()
        XCTAssertTrue(app.staticTexts.matching(identifier: "prayer.row").firstMatch
            .label.contains("Psalm 91"), "the drag did not move Psalm 91 to the top")
        addJesusPrayer()

        let sent = linkSent()
        XCTAssertEqual(sent, "prayers://order?p=\(office)"
                       + "&o=j3,j1,j2,j4,j5,j6,j7,j8,j9,pb-general.j5&v=2")

        // And back in at the other end, over the sheet it came from.
        deliver(URL(string: sent)!)
        XCTAssertTrue(confirmation().staticTexts[
            "It has 10 prayers and replaces the printed order."].exists)
        confirmation().buttons["Use this order"].tap()
        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 10),
                      "the office did not come back showing the order")
        assertOrder(["PSALM 91", printedFirst, "PSALM 4", "PSALM 134", sentFirst,
                     "THE JESUS PRAYER"])
        restoreComplineIfArranged()
    }

    // MARK: The link itself

    func testALinkCarriesAnyIdExactly() throws {
        let awkward = ["j3", "a,b", "a.b", ",", ".", "~", "~2C", "%2C", "a b", " ", "", "+",
                       "&v=3", "#", "%", "?=/:;@!$'()*\"\\", "The Lord’s Prayer & Versicles",
                       "Hymn — Now, that… Regina Cæli.", "Κύριε ἐλέησον", "☦️👨‍👩‍👧", "é", "e\u{301}",
                       "\n\t\0", "https://example.com/?o=j1,j2&v=1#x"]
        for page in awkward {
            let sent = SharedOrder(page: page, prayers:
                awkward.map { .init(page: page, heading: $0) }
                + awkward.map { .init(page: $0, heading: "j1") }
                + awkward.map { .init(page: "pb-general", heading: $0) })
            let text = sent.url.absoluteString
            let got = try XCTUnwrap(SharedOrder(url: XCTUnwrap(URL(string: text))),
                                    "unreadable: \(text)")
            // Byte by byte: Swift calls é and e + accent equal, and they are
            // not the same id.
            XCTAssertEqual(Array(got.page.utf8), Array(sent.page.utf8))
            XCTAssertEqual(got.prayers.map { Array($0.page.utf8) },
                           sent.prayers.map { Array($0.page.utf8) })
            XCTAssertEqual(got.prayers.map { Array($0.heading.utf8) },
                           sent.prayers.map { Array($0.heading.utf8) })

            // The same detector family makes a link in a message tappable. It
            // has to find all of this one, with or without words around it.
            // (Not with a full stop hard against it: past a hundred or so
            // characters the detector then stops early.)
            for line in [text, "Here: \(text) See you"] {
                let found = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
                    .matches(in: line, range: NSRange(line.startIndex..., in: line))
                XCTAssertEqual(found.map { $0.url?.absoluteString }, [text])
            }
        }
    }

    func testALinkIsShortAndPlain() {
        let mine = { SharedOrder.Prayer(page: "pb-morning", heading: $0) }
        let order = SharedOrder(page: "pb-morning", prayers: [
            mine("j3"), mine("j1"), .init(page: "pb-general", heading: "j5"), mine("j3")])
        XCTAssertEqual(order.url.absoluteString,
                       "prayers://order?p=pb-morning&o=j3,j1,pb-general.j5,j3&v=2")
        XCTAssertEqual(SharedOrder(url: order.url), order)
    }

    func testDamagedLinksAreRefused() {
        let whole = "prayers://order?p=pb-morning&o=j3,j1,j2&v=2"
        XCTAssertNotNil(SharedOrder(url: URL(string: whole)!))
        // Cut short anywhere, it must not pass for a shorter office.
        for length in "prayers://".count..<whole.count {
            guard let url = URL(string: String(whole.prefix(length))) else { continue }
            XCTAssertNil(SharedOrder(url: url), "accepted \(url)")
        }
        for query in ["p=a&o=~&v=2", "p=a&o=~2&v=2", "p=a&o=~ZZ&v=2", "p=a&o=~FF&v=2",
                      "p=~2&o=j1&v=2", "p=a&o=b.c.d&v=2", "o=j1&v=2", "p=a&v=2",
                      "p=a&o=j1&v=1", "p=a&o=j1&v=3", "p=a&o=j1&v=", "p=a&o=j1&v",
                      "p=a&o=\(String(repeating: "j", count: 256 * 1024))&v=2"] {
            XCTAssertNil(SharedOrder(url: URL(string: "prayers://order?\(query)")!),
                         "accepted \(query.prefix(60))")
        }
        let slots = { (n: Int) in Array(repeating: "j1", count: n).joined(separator: ",") }
        XCTAssertEqual(SharedOrder(url: compact(slots(500)))?.prayers.count, 500)
        XCTAssertNil(SharedOrder(url: compact(slots(501))))
    }

    // MARK: What a card carries

    func testACardCarriesTheOrderAndTheTitle() throws {
        let mine = { SharedOrder.Prayer(page: "pb-morning", heading: $0) }
        let order = SharedOrder(page: "pb-morning", prayers: [
            mine("j3"), mine("j1"), .init(page: "pb-general", heading: "j5")])
        let url = try XCTUnwrap(order.messageURL(title: "Morning Prayer"))
        XCTAssertEqual(url.absoluteString,
                       "data:,order?t=Morning~20Prayer&p=pb-morning&o=j3,j1,pb-general.j5&v=2")

        let read = try XCTUnwrap(SharedOrder.read(messageURL: url))
        XCTAssertEqual(read.order, order)
        XCTAssertEqual(read.title, "Morning Prayer")
        // What the add-on opens the app with is the link the app has always
        // taken, without the title.
        XCTAssertEqual(read.order.url.absoluteString,
                       "prayers://order?p=pb-morning&o=j3,j1,pb-general.j5&v=2")
    }

    /// `MSMessage` drops a URL it will not carry without a word, leaving a
    /// card that looks right and holds nothing.
    func testMessagesAcceptsWhatACardCarries() throws {
        let order = SharedOrder(page: office, prayers: [
            .init(page: office, heading: "Hymn — Now, that… Regina Cæli.")])
        let url = try XCTUnwrap(order.messageURL(title: "The Lord’s Prayer & Versicles, 100%"))
        let message = MSMessage()
        message.url = order.url
        XCTAssertNil(message.url, "Messages now takes the app's own scheme")
        message.url = url
        let archived = try NSKeyedArchiver.archivedData(withRootObject: message,
                                                        requiringSecureCoding: true)
        let arrived = try XCTUnwrap(NSKeyedUnarchiver.unarchivedObject(ofClass: MSMessage.self,
                                                                       from: archived))
        let read = try XCTUnwrap(SharedOrder.read(messageURL: XCTUnwrap(arrived.url)))
        XCTAssertEqual(read.order, order)
        XCTAssertEqual(read.title, "The Lord’s Prayer & Versicles, 100%")
    }

    func testDamagedCardsAreRefused() {
        let whole = "data:,order?t=Compline&p=western-compline&o=j3,j1&v=2"
        XCTAssertNotNil(SharedOrder.read(messageURL: URL(string: whole)!))
        for length in "data:,".count..<whole.count {
            guard let url = URL(string: String(whole.prefix(length))) else { continue }
            XCTAssertNil(SharedOrder.read(messageURL: url), "accepted \(url)")
        }
        for text in ["data:,order?p=a&o=j1&v=2", "data:,order?t=&p=a&o=j1&v=2",
                     "data:,order?t=~2&p=a&o=j1&v=2", "data:,order?t=A&p=a&o=j1&v=3",
                     "data:,order?t=A&p=a&o=~ZZ&v=2", "data:,hello",
                     "https://example.com/order?t=A&p=a&o=j1&v=2",
                     "prayers://order?t=A&p=a&o=j1&v=2"] {
            XCTAssertNil(SharedOrder.read(messageURL: URL(string: text)!), "accepted \(text)")
        }
    }

    /// Past Apple's limit there is no card, and the app sends the link instead.
    func testAnOrderTooLongForACard() throws {
        let order = { (count: Int) in
            SharedOrder(page: "a", prayers: Array(repeating: .init(page: "a", heading: "j1"),
                                                  count: count))
        }
        XCTAssertNotNil(order(500).messageURL(title: "A"))
        let long = SharedOrder(page: "a", prayers: Array(
            repeating: .init(page: "pb-general", heading: "j1"), count: 400))
        XCTAssertNil(long.messageURL(title: "A"))
        XCTAssertEqual(SharedOrder(url: long.url), long)
    }

    // MARK: Receiving

    func testAcceptingACompactLinkUsesIt() {
        app.open(compact("j9,j2,j6"))
        let alert = confirmation()
        XCTAssertTrue(alert.staticTexts["It has 3 prayers and replaces the printed order."].exists,
                      "the confirmation does not say what it would do")
        attach("c1-confirmation")
        alert.buttons["Use this order"].tap()

        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 10),
                      "the office did not open as the reader's own arrangement")
        assertOrder([sentFirst, sentSecond, "NUNC DIMITTIS"])
        XCTAssertFalse(app.staticTexts[printedFirst].exists,
                       "a prayer the order left out is still on the page")
        attach("c2-received")
        restoreComplineIfArranged()
    }

    /// The office has to open in the text size the reader set in the app, not
    /// the phone's. The size is given as launch arguments, which outrank what
    /// is stored and are never saved, so no other test inherits it.
    func testAnAcceptedOrderKeepsTheReadersTextSize() {
        app.terminate()
        app.launchArguments = ["-followSystemTextSize", "NO", "-textSize", "6"]
        app.launch()

        // By the start of its label: when Compline is the office due now it is
        // a card, and the card says more than the title.
        app.tabBars.buttons["Prayers"].tap()
        let compline = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Compline'")).firstMatch
        XCTAssertTrue(compline.waitForExistence(timeout: 10), "Compline not listed")
        compline.tap()
        let heading = app.staticTexts[sentFirst].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        let before = heading.frame.height
        app.navigationBars["Compline"].buttons.firstMatch.tap()
        XCTAssertTrue(heading.waitForNonExistence(timeout: 10))

        // Not `app.open`, which would launch the app again without the size.
        deliver(compact("j9,j2,j6"))
        confirmation().buttons["Use this order"].tap()
        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 10))
        attach("c3-reader-text-size")
        XCTAssertEqual(heading.frame.height, before, accuracy: 1,
                       "the office opened in a different text size")
        restoreComplineIfArranged()
    }

    /// One prayer from another book, one prayer twice, and one that is in no
    /// book at all.
    func testACompactLinkWithBorrowedAndRepeatedPrayers() {
        app.open(compact("j9,pb-general.j5,j2,j9,no-such-prayer"))
        let alert = confirmation()
        XCTAssertTrue(alert.staticTexts[
            "It has 4 prayers and replaces the printed order. "
            + "1 more is not in this edition and will be skipped."].exists)
        alert.buttons["Use this order"].tap()

        XCTAssertTrue(app.staticTexts["YOUR ARRANGEMENT"].waitForExistence(timeout: 10))
        assertOrder([sentFirst, "THE JESUS PRAYER", sentSecond])
        let twice = app.staticTexts.matching(identifier: sentFirst)
        XCTAssertEqual(twice.count, 2, "the repeated prayer did not survive")
        XCTAssertGreaterThan(twice.element(boundBy: 1).frame.minY,
                             app.staticTexts[sentSecond].firstMatch.frame.minY)
        restoreComplineIfArranged()
    }

    /// The first form of the link. The app no longer makes these, but people
    /// have them in their messages.
    func testAnOlderLinkStillWorks() {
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

    func testCancellingLeavesTheOfficeAsPrinted() {
        app.open(compact("j9,j2,j6"))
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
        addJesusPrayer()

        // Being sent an order must not cost anyone the edits they have open.
        deliver(compact("j9,j2,j6"))
        attach("r4-over-arrange-sheet")
        confirmation().buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars.buttons["Done"].waitForExistence(timeout: 5),
                      "the arrange sheet closed because an order arrived")
        XCTAssertTrue(added.exists, "cancelling lost the reader's unsaved edits")

        deliver(compact("j9,j2,j6"))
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

        deliver(compact("j9,j2,j6"))
        confirmation().buttons["Use this order"].tap()

        XCTAssertTrue(app.navigationBars["Compline"].waitForExistence(timeout: 10),
                      "Compline did not open over the tab")
        assertFirst(sentFirst, before: sentSecond)
        restoreComplineIfArranged()
    }

    func testUnreadableLinksChangeNothing() {
        var wrongVersion = reordered()
        wrongVersion["v"] = 3
        var noSuchOffice = reordered()
        noSuchOffice["page"] = "no-such-office"
        var nothingKnown = reordered()
        nothingKnown["prayers"] = [["page": "x", "heading": "y"]]
        var empty = reordered()
        empty["prayers"] = [[String: String]]()
        var tooMany = reordered()
        tooMany["prayers"] = Array(repeating: ["page": office, "heading": "j1"], count: 501)

        let links = [URL(string: "prayers://order?d=not*an*order")!,
                     URL(string: "prayers://order")!,
                     URL(string: "prayers://order?p=\(office)&o=j9,j2&v=3")!,
                     URL(string: "prayers://order?p=\(office)&o=j9,j2")!,
                     URL(string: "prayers://order?p=no-such-office&o=j9,j2&v=2")!,
                     compact("no-such-prayer"), compact(""), compact("j9,~2")]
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

    /// Written out rather than made by `SharedOrder`, so the tests hold the app
    /// to the form that is already in people's messages.
    private func compact(_ prayers: String) -> URL {
        URL(string: "prayers://order?p=\(office)&o=\(prayers)&v=2")!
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

    /// The same slow, held drag as ArrangeUITests, which explains it.
    private func dragThirdToTop() {
        let rows = app.staticTexts.matching(identifier: "prayer.row")
        XCTAssertTrue(rows.element(boundBy: 2).waitForExistence(timeout: 10))
        let third = rows.element(boundBy: 2)
            .coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        let top = rows.element(boundBy: 0)
            .coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0))
        third.press(forDuration: 1.5, thenDragTo: top,
                    withVelocity: .slow, thenHoldForDuration: 0.8)
    }

    /// Through the arrange sheet's own palette, onto the end of the list.
    private func addJesusPrayer() {
        scrollTo(app.buttons["Add a prayer"])
        app.buttons["Add a prayer"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "palette has no search field")
        field.tap()
        field.typeText("Jesus")
        let jesus = app.staticTexts["The Jesus Prayer"]
        XCTAssertTrue(jesus.waitForExistence(timeout: 10))
        jesus.tap()
        XCTAssertTrue(app.staticTexts.matching(identifier: "prayer.row")
            .matching(NSPredicate(format: "label CONTAINS 'The Jesus Prayer'")).firstMatch
            .waitForExistence(timeout: 10), "the prayer was not added")
    }

    /// What the open arrange sheet hands to the share sheet: Copy, then paste
    /// into the palette's search field. Pasting by hand, as a person would,
    /// because iOS stops a test reading the pasteboard for itself.
    private func linkSent() -> String {
        let send = app.buttons["order.send"]
        scrollTo(send)
        send.tap()
        let copy = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Copy'")).firstMatch
        if !copy.waitForExistence(timeout: 15) { dumpTree("no-copy") }
        XCTAssertTrue(copy.exists, "the share sheet does not offer Copy")
        copy.tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 10))

        scrollTo(app.buttons["Add a prayer"])
        app.buttons["Add a prayer"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "palette has no search field")
        field.tap()
        let paste = app.menuItems["Paste"]
        for _ in 0..<3 where !paste.exists {
            field.press(forDuration: 1.2)
            _ = paste.waitForExistence(timeout: 3)
        }
        if !paste.exists { dumpTree("no-paste") }
        paste.tap()
        let text = field.value as? String ?? ""
        attach("s3-pasted")
        // The search has its own way out, and hides the sheet's until taken.
        app.buttons["close"].firstMatch.tap()
        let cancel = app.navigationBars["Add a prayer"].buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        cancel.tap()
        return text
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

    private func assertOrder(_ headings: [String],
                             file: StaticString = #filePath, line: UInt = #line) {
        for (first, second) in zip(headings, headings.dropFirst()) {
            assertFirst(first, before: second, file: file, line: line)
        }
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
