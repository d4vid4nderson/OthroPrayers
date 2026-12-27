import Foundation

// What the tiles draw from.
//
// The widget compiles `Model.swift` rather than redeclaring the content types,
// so there is still exactly one description of what `content.json` contains.
// What it does not compile is `Library`, which is main-actor isolated and
// loads the whole book: a timeline provider runs off the main actor, on a
// memory budget, and wants a flat list of short prayers rather than sixteen
// pages of structure.

/// One prayer, reduced to what fits on a tile.
struct TilePrayer: Hashable, Identifiable {
    let title: String
    let text: String
    /// The page it came from — the footer line, and where tapping goes.
    let source: String
    let slug: String
    /// Where on that page. The app's own `PrayerUnit.id`, so a tap can land on
    /// the prayer rather than at the top of the page that prints it.
    ///
    /// Kept apart from `id` on purpose. This is built from the generator's
    /// jump target — `j12` and the like — which is stable within a build and
    /// renumbered by the next one, so it is the right key for a link that is
    /// followed now and the wrong key for a choice stored for months.
    let unit: String

    /// What a configured tile stores when the reader picks this one.
    ///
    /// The page slug alone will not do: a page holds several prayers, and the
    /// title alone will not either — the book sets four different Collects.
    /// The pair is unique, and it survives a rebuild of the book in a way an
    /// index into the pool would not.
    var id: String { "\(slug)#\(title)" }
}

enum PrayerPool {
    /// Pages a tile never draws from.
    ///
    /// Not every heading in the book is a prayer. The duties and the fasting
    /// norms are lists of rules, the Mass essay is an essay, and the welcome
    /// is a foreword. A tile that offered "Three Dangers to the Soul · The
    /// World · The Flesh · The Devil" as the prayer of the hour would be
    /// quoting the book correctly and still be wrong.
    private static let skipped: Set<String> = [
        "pb-duties", "western-fasting", "spm-mass-essay", "spm-welcome",
    ]

    /// Shorter than this and the tile is mostly empty; longer and it is
    /// mostly ellipsis. Measured against the large tile, which is the one
    /// that has to hold the whole text without truncating.
    private static let length = 40...380

    /// How long a prayer each tile will take, in characters.
    ///
    /// Measured, not guessed: a character of monospaced type is about 0.6 of
    /// its point size wide, so a tile's capacity falls straight out of its
    /// width, its type size and how many lines are left after the chrome.
    ///
    /// The small tile's honest limit is nearer 140, and at 140 the pool is
    /// nine prayers — few enough that a reader would meet the same one three
    /// times before lunch. 200 widens it to sixteen and lets the two or three
    /// longest shrink a step rather than truncate, which is the better trade.
    ///
    /// The large tile has a floor rather than a ceiling, for the opposite
    /// reason: the Jesus Prayer is one line, and one line at the top of a
    /// 354-point square is not a tile, it is a hole.
    enum Fit {
        static let small = 40...200
        static let medium = 40...240
        static let large = 160...380
    }

    static let all: [TilePrayer] = load()

    private static func load() -> [TilePrayer] {
        guard let url = Bundle.main.url(forResource: "content.json", withExtension: nil),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(ContentFile.self, from: data)
        else { return [] }

        let found = file.pages
            // The Advent book is dated. A tile that offered December 14 in
            // July would be quoting it correctly and still be wrong.
            .filter { !skipped.contains($0.slug) && !$0.slug.hasPrefix("adv") }
            .flatMap { page in units(of: page).compactMap { tile($0, on: page) } }

        // One copy of each prayer, not one per page that prints it. The book
        // sets the Hail Mary at morning, noon and evening and the Lord's
        // Prayer three times over, which is right in a book and wrong in a
        // pool: it made those prayers three times as likely to come up as any
        // other, and it would have offered the reader three identical rows to
        // choose between in the widget's own picker.
        var seen: Set<String> = []
        return found.filter { seen.insert($0.text).inserted }
    }

    /// The prayer a configured tile asked for, or nothing if the book has
    /// stopped printing it.
    static func find(_ id: TilePrayer.ID) -> TilePrayer? {
        all.first { $0.id == id }
    }

    /// A heading and everything under it, up to the next heading. The same
    /// split the app makes when the reader arranges an office — kept here in
    /// its own fifteen lines rather than shared, because the shared version is
    /// an extension on a main-actor class the widget has no use for.
    private static func units(of page: Page) -> [[Block]] {
        var out: [[Block]] = []
        var current: [Block] = []
        for block in page.blocks {
            if block.type == .heading {
                if !current.isEmpty { out.append(current) }
                current = [block]
            } else if !current.isEmpty {
                current.append(block)
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    private static func tile(_ unit: [Block], on page: Page) -> TilePrayer? {
        guard let head = unit.first, head.type == .heading else { return nil }
        let body = unit.dropFirst()
        // A list is not a prayer, and one `item` in the unit is enough to say
        // so — the enumerated virtues and the days of fasting are all built
        // out of them.
        guard !body.contains(where: { [.item, .term, .definition].contains($0.type) }) else {
            return nil
        }
        // An illuminated capital has taken the first letter out of the text
        // with it, and a tile has no room to draw the ornament that carries
        // it, so such a prayer would open with its first letter missing.
        guard !body.contains(where: { $0.art != nil }) else { return nil }
        // Versicle and response are said too. Without them a litany would be
        // quoted with half its lines gone.
        let said = body.filter {
            [.verse, .paragraph, .cue, .response].contains($0.type)
        }
        guard !said.isEmpty else { return nil }

        let text = said.map(\.plain).joined(separator: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
        guard length.contains(text.count) else { return nil }

        return TilePrayer(title: head.plain, text: text,
                          source: page.title, slug: page.slug,
                          unit: "\(page.slug)#\(head.stableID)")
    }

    /// The prayer for one slot of one day.
    ///
    /// Deterministic, and that is the whole design. WidgetKit asks for a
    /// timeline whenever it feels like it — on a reload, after a reboot, when
    /// the tile is added to a second home screen — and a tile that answered
    /// with `randomElement()` would show a different prayer each time it was
    /// asked, including halfway through the hour it was already showing one
    /// for. Seeding on the day instead means the day has an order, and every
    /// question about it gets the same answer.
    ///
    /// The order is reshuffled daily, so the sequence is not the same two days
    /// running, and the pool is long enough that a prayer rarely comes round
    /// twice in a day.
    static func prayer(slot: Int, on day: Date, fitting: ClosedRange<Int>) -> TilePrayer? {
        var pool = all.filter { fitting.contains($0.text.count) }
        // A floor that emptied the pool would leave the tile blank, which is
        // a worse answer than a prayer that does not quite fill it.
        if pool.isEmpty { pool = all }
        guard !pool.isEmpty else { return nil }
        let number = Int(day.timeIntervalSince1970 / 86_400)
        var generator = Seeded(seed: UInt64(bitPattern: Int64(number)))
        let order = pool.shuffled(using: &generator)
        return order[((slot % order.count) + order.count) % order.count]
    }
}

/// SplitMix64. Small, and the only property that matters here is that the same
/// seed gives the same sequence on every device and every launch — which
/// `SystemRandomNumberGenerator`, correctly, does not.
private struct Seeded: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Mirrors the top level of `content.json`. `Model.swift` keeps its own copy
/// private, so this is the one line of it the widget repeats.
private struct ContentFile: Codable { let pages: [Page] }

// MARK: - The hour

/// The office due now, for the foot of the large tile.
///
/// Decoded straight from the same `structure.json` the app reads. `Hour` and
/// its `covers(hour:)` come from `Model.swift`; only the shape of the file
/// around them is repeated here, for the same reason `ContentFile` is — the
/// app keeps its copy private.
enum HourOfTheDay {
    private static let hours: [Hour] = {
        guard let url = Bundle.main.url(forResource: "structure.json", withExtension: nil),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(StructureFile.self, from: data)
        else { return [] }
        return file.hours
    }()

    static func due(at date: Date) -> Hour? {
        let h = Calendar.current.component(.hour, from: date)
        return hours.first { $0.covers(hour: h) } ?? hours.first
    }

    /// The offices that follow the one due now, in order. The day is a ring —
    /// Compline is followed by the next morning — so this wraps rather than
    /// running out, and never comes back round to the office it started from.
    static func after(_ date: Date, count: Int) -> [Hour] {
        guard hours.count > 1, let now = due(at: date),
              let i = hours.firstIndex(of: now) else { return [] }
        return (1...min(count, hours.count - 1)).map { hours[(i + $0) % hours.count] }
    }
}

private struct StructureFile: Codable { let hours: [Hour] }
