import AppIntents

// What a tile is set to show.
//
// The first version of these widgets had nothing to configure, on the
// argument that the point of the tile is a prayer you did not go looking for.
// That argument holds for the tile a reader leaves alone and not for the one
// they put on the home screen on purpose: somebody who says the Jesus Prayer
// through the day wants the Jesus Prayer there, and somebody using the book as
// an office wants to know which office is due. So the rotation stays the
// default — it is still what a tile does if you never open this sheet — and
// long-pressing the tile offers the other two readings.

/// The three things a tile can be.
enum TileSubject: String, AppEnum {
    /// The rotation: a different prayer every hour, reshuffled daily.
    case hourly
    /// One prayer, the reader's, every hour of every day.
    case chosen
    /// Not a prayer at all — which office is due now, and which is next.
    case office

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Shows" }

    static let caseDisplayRepresentations: [TileSubject: DisplayRepresentation] = [
        .hourly: DisplayRepresentation(title: "A prayer each hour",
                                       subtitle: "A different one every hour, reshuffled daily"),
        .chosen: DisplayRepresentation(title: "A prayer I choose",
                                       subtitle: "The same one, always"),
        .office: DisplayRepresentation(title: "The office due now",
                                       subtitle: "What to pray at this hour, and what follows"),
    ]
}

/// Which of the two designed systems the tile wears.
///
/// "Match the app" is the right default and it is not sufficient on its own.
/// It depends on the app having run since the tile was placed — the theme
/// crosses to the widget on an App Group that only the app writes — so a
/// reader who installs an update and never opens the book is looking at a
/// tile that is honestly reporting the last thing it was told. Worse, a
/// reader who can see the tile is wearing the wrong theme has no way to argue
/// with it. So the two skins are also offered outright, and the tile a reader
/// has pinned to Terminal stays Terminal whatever the app does.
enum TileStyle: String, AppEnum {
    case app
    case sanctuary
    case terminal

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Style" }

    static let caseDisplayRepresentations: [TileStyle: DisplayRepresentation] = [
        .app: DisplayRepresentation(title: "Match the app",
                                    subtitle: "Whichever theme the book is set to"),
        .sanctuary: DisplayRepresentation(title: "Sanctuary",
                                          subtitle: "Serif on a dark ground, lit with one gold"),
        .terminal: DisplayRepresentation(title: "Terminal",
                                         subtitle: "Monospaced, two colours and an amber"),
    ]

    /// The skin this asks for, given what the book is wearing.
    func kind(whenMatching book: Skin.Kind) -> Skin.Kind {
        switch self {
        case .app: book
        case .sanctuary: .sanctuary
        case .terminal: .terminal
        }
    }
}

/// One prayer, as something the configuration sheet can list.
///
/// A thin shell over `TilePrayer` rather than a conformance on it: an
/// `AppEntity` is a stored choice, so it has to carry only what survives a
/// rebuild of the book — the identifier and what to call it — and never the
/// text, which would then be the version that was current when the reader
/// chose rather than the one the app ships today.
struct PrayerOption: AppEntity {
    let id: TilePrayer.ID
    let title: String
    /// The page it is printed on. Shown under the name because the book sets
    /// four different Collects and three different Antiphons, and a list of
    /// bare titles would ask the reader to guess between them.
    let source: String

    init(_ prayer: TilePrayer) {
        id = prayer.id
        title = prayer.title
        source = prayer.source
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Prayer" }
    static let defaultQuery = PrayerOptionQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(source)")
    }
}

/// The book, as a list to choose from.
struct PrayerOptionQuery: EntityQuery, EntityStringQuery {
    func entities(for identifiers: [PrayerOption.ID]) async throws -> [PrayerOption] {
        identifiers.compactMap { PrayerPool.find($0).map(PrayerOption.init) }
    }

    /// Alphabetical, not the order of the book. A reader opening this sheet is
    /// looking for a prayer by name; the order of the book is only useful to
    /// somebody reading it through, which is what the app itself is for.
    func suggestedEntities() async throws -> [PrayerOption] {
        PrayerPool.all
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            .map(PrayerOption.init)
    }

    /// Matched on the text as well as the title, so "have mercy" finds the
    /// Jesus Prayer — which is how most people know most of these.
    func entities(matching string: String) async throws -> [PrayerOption] {
        PrayerPool.all
            .filter { $0.title.localizedCaseInsensitiveContains(string)
                   || $0.text.localizedCaseInsensitiveContains(string) }
            .map(PrayerOption.init)
    }
}

/// What the Edit Widget sheet asks.
struct PrayerTileIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Prayer" }
    static var description: IntentDescription { "Choose what this tile shows." }

    @Parameter(title: "Shows", default: .hourly)
    var subject: TileSubject

    @Parameter(title: "Prayer")
    var prayer: PrayerOption?

    @Parameter(title: "Style", default: .app)
    var style: TileStyle

    /// The prayer picker only appears once the reader has asked for one.
    /// Offered unconditionally it reads as a second, contradictory setting on
    /// a tile that is showing the rotation. The style is always offered: it
    /// applies to all three subjects.
    static var parameterSummary: some ParameterSummary {
        When(\.$subject, .equalTo, .chosen) {
            Summary("Show \(\.$subject)") {
                \.$prayer
                \.$style
            }
        } otherwise: {
            Summary("Show \(\.$subject)") {
                \.$style
            }
        }
    }
}
