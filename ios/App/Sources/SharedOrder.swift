import Foundation

// An order of prayers as a link, to send to someone else.
//
// People who pray an office together want to be on the same order. What
// crosses is a copy, handed over once by whatever the share sheet offers:
// there is no server, nothing stays in step afterwards, and neither phone
// learns anything about the other.
//
// A link and not a file: tapping a file of the app's own type in Messages did
// nothing on a real phone, and tapping a `prayers://` link opened the app.
//
// Foundation only, because the Messages add-on and the tests compile this file
// too. A test bundle cannot otherwise reach inside the app, and the escaping
// below has to be tried on ids that no page in the book has.

/// Which office, and which prayers in what sequence.
///
/// References only, never the words, so a prayer can only ever be drawn from
/// the receiver's own book. The slots' UUIDs stay behind because they mean
/// nothing on another phone, and there is no sender's name because nobody
/// asked the sender whether to include one.
struct SharedOrder: Hashable, Sendable {
    struct Prayer: Codable, Hashable, Sendable {
        let page: String
        let heading: String
    }

    /// Raise this only when an older app would misread the new form. A reader
    /// refuses versions it does not know rather than guessing at them.
    static let version = 2

    /// Far beyond any real office. These bound what a stranger's link can make
    /// the app do, not what a reader can arrange.
    static let maxBytes = 256 * 1024
    static let maxPrayers = 500

    /// The office's slug.
    let page: String
    let prayers: [Prayer]

    init(page: String, prayers: [Prayer]) {
        self.page = page
        self.prayers = prayers
    }

    /// Nil for anything this app cannot vouch for: too big, damaged, another
    /// version, or no prayers at all. Whether the prayers exist is a question
    /// for the library, and is asked in `IncomingOrder`.
    init?(url: URL) {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        if let payload = value("d") {
            self.init(firstForm: payload)
        } else if value("v") == String(Self.version),
                  let page = value("p"), let list = value("o") {
            self.init(page: page, list: list)
        } else {
            return nil
        }
    }
}

// MARK: - The link

extension SharedOrder {
    /// `prayers://order?p=pb-morning&o=j3,j1,pb-general.j5&v=2`
    ///
    /// Short, because the other person sees it in the message. A prayer from
    /// the office's own page is its heading id alone; one borrowed from
    /// another page has that page's slug and a full stop in front.
    ///
    /// The version goes last on purpose. A link cut short in transit loses it
    /// and is refused, instead of quietly arriving as a shorter office. It
    /// also means the link never ends in punctuation, which Messages would
    /// take for the end of a sentence and leave out.
    var url: URL {
        var parts = URLComponents()
        parts.scheme = "prayers"
        parts.host = "order"
        parts.queryItems = [
            URLQueryItem(name: "p", value: Self.escape(page)),
            URLQueryItem(name: "o", value: prayers.map { prayer in
                let from = Self.escape(prayer.page), heading = Self.escape(prayer.heading)
                // Compared as escaped, because Swift calls é the same however
                // it is encoded and the slug has to arrive as it was.
                return from == Self.escape(page) ? heading : "\(from).\(heading)"
            }.joined(separator: ",")),
            URLQueryItem(name: "v", value: String(Self.version)),
        ]
        // Cannot fail: the scheme and host are fixed, and what `escape`
        // leaves behind is legal in a query as it stands.
        return parts.url!
    }

    private init?(page: String, list: String) {
        guard page.utf8.count + list.utf8.count <= Self.maxBytes,
              let page = Self.unescape(page)
        else { return nil }
        // Empty entries are kept: they are not prayers, so the library will
        // skip and count them like any other it does not know.
        let entries = list.split(separator: ",", maxSplits: Self.maxPrayers,
                                 omittingEmptySubsequences: false)
        guard entries.count <= Self.maxPrayers else { return nil }

        var prayers: [Prayer] = []
        for entry in entries {
            let names = entry.split(separator: ".", omittingEmptySubsequences: false)
                .map { Self.unescape($0) }
            switch names.count {
            case 1:
                guard let heading = names[0] else { return nil }
                prayers.append(Prayer(page: page, heading: heading))
            case 2:
                guard let from = names[0], let heading = names[1] else { return nil }
                prayers.append(Prayer(page: from, heading: heading))
            default:
                return nil
            }
        }
        self.init(page: page, prayers: prayers)
    }

    /// Everything but plain letters, digits and hyphens becomes `~` and two
    /// hex digits for each byte of its UTF-8.
    ///
    /// A heading without an id is known by its text, which can hold anything,
    /// the separators above included. Percent-encoding would not do: it is
    /// undone by the time the query is read, and an escaped comma would then
    /// look like a real one. Nothing this produces means anything to a URL, so
    /// no app that passes the link along has a reason to change it.
    private static func escape(_ name: String) -> String {
        name.utf8.map { byte in
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"),
                 UInt8(ascii: "A")...UInt8(ascii: "Z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"),
                 UInt8(ascii: "-"):
                String(UnicodeScalar(byte))
            default:
                String(format: "~%02X", byte)
            }
        }.joined()
    }

    /// Nil when an escape is broken off or the bytes are not UTF-8.
    private static func unescape(_ name: some StringProtocol) -> String? {
        var bytes: [UInt8] = []
        var rest = name.utf8.makeIterator()
        while let byte = rest.next() {
            guard byte == UInt8(ascii: "~") else { bytes.append(byte); continue }
            guard let high = rest.next().flatMap(hexDigit),
                  let low = rest.next().flatMap(hexDigit)
            else { return nil }
            bytes.append(high << 4 | low)
        }
        return String(validating: bytes, as: UTF8.self)
    }

    private static func hexDigit(_ byte: UInt8) -> UInt8? {
        Character(UnicodeScalar(byte)).hexDigitValue.map(UInt8.init)
    }
}

// MARK: - The card in Messages

extension SharedOrder {
    /// Apple's limit on the URL of an `MSMessage`, in characters.
    static let maxMessageURL = 5_000

    private static let messagePrefix = "data:,order?"

    /// `data:,order?t=Morning~20Prayer&p=pb-morning&o=j3,j1&v=2`
    ///
    /// The same order, in the only kind of URL a Messages card may carry that
    /// does not name a website: Messages takes http, https and data, and not
    /// an app's own scheme. It is the link's own query with the office's title
    /// in front, because the add-on that reads it has no library to look the
    /// title up in. The version is still last.
    ///
    /// Nil when the order is too long for a card. The link has no such limit.
    func messageURL(title: String) -> URL? {
        guard let query = url.query(percentEncoded: true) else { return nil }
        let text = "\(Self.messagePrefix)t=\(Self.escape(title))&\(query)"
        guard text.count <= Self.maxMessageURL else { return nil }
        return URL(string: text)
    }

    /// The order in a card, and the office's title as the sender's app had it.
    /// The title is only for showing: the app goes by the slug.
    static func read(messageURL: URL) -> (order: SharedOrder, title: String)? {
        let text = messageURL.absoluteString
        guard text.count <= maxMessageURL, text.hasPrefix(messagePrefix),
              let link = URL(string: "prayers://order?" + text.dropFirst(messagePrefix.count)),
              let order = SharedOrder(url: link),
              let title = URLComponents(url: link, resolvingAgainstBaseURL: false)?
                  .queryItems?.first(where: { $0.name == "t" })?.value.flatMap({ unescape($0) }),
              !title.isEmpty
        else { return nil }
        return (order, title)
    }
}

// MARK: - The first form

extension SharedOrder {
    /// `prayers://order?d=<base64url of JSON>`, which the app accepted before
    /// it had the short form. It no longer makes these, but some are sitting
    /// in people's messages and should go on working.
    private struct FirstForm: Decodable {
        let v: Int
        let page: String
        let title: String
        let prayers: [Prayer]
    }

    private init?(firstForm payload: String) {
        // base64 is four characters for every three bytes
        guard payload.utf8.count <= Self.maxBytes / 3 * 4 + 4 else { return nil }
        // base64url is base64 with the two characters a URL would mangle
        // swapped, and the padding left off. Foundation insists on both.
        var text = payload.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let data = Data(base64Encoded: text), data.count <= Self.maxBytes,
              let order = try? JSONDecoder().decode(FirstForm.self, from: data),
              order.v == 1,
              (1...Self.maxPrayers).contains(order.prayers.count)
        else { return nil }
        self.init(page: order.page, prayers: order.prayers)
    }
}
