import SwiftUI
import WidgetKit

// The home screen tiles, in whichever skin the app is wearing.
//
// The first version of these was Terminal on both themes, on the argument that
// a tile sits among everybody else's tiles and monospaced white on black is
// what survives being glanced at from four feet away. That is a good argument
// about legibility and a bad one about whose home screen it is: a reader who
// chose Sanctuary chose it, and a gold medallion of an icon above a black
// console tile quoting the same book is the app contradicting itself on the
// one screen where both halves are visible at once.
//
// So the tile follows the app, and each skin gets the half of its own page
// design that survives at this size. Terminal keeps the prompt line, the rules
// and the amber. Sanctuary keeps the gold ornament, the serif and the quiet.
// Both palettes come from `Skin.swift`, compiled from the app's own source, so
// the amber on a tile and the amber in the app can only ever be the same
// amber.

enum TileMetrics {
    /// Narrower than the app's 20pt gutter. The tile is already inset from the
    /// home screen, and a second wide margin spends the only space a small
    /// widget has.
    static let gutter: CGFloat = 16
    /// Top and bottom, matched to the gutter so the inset reads as one margin
    /// all the way round rather than as a frame tighter on two sides.
    static let margin: CGFloat = 15
}

/// The tile's faces.
///
/// Fixed point sizes, where the app measures in semantic text styles and
/// follows Dynamic Type. A tile cannot: WidgetKit hands out a rectangle of a
/// fixed number of points, and a prayer set at the accessibility sizes would
/// simply be clipped off the bottom of it. So the app measures in text styles,
/// the tiles measure in points, and this is where the two skins' faces part.
enum TileFace {
    /// The prayer itself. Serif sets narrower than monospace at the same
    /// size — about 0.52 of an em against 0.6 — so Sanctuary takes the
    /// difference back as type rather than as white space. The bump is
    /// proportional rather than a flat point, because the error it corrects
    /// is: equal printed height needs 0.52·(s+d)² = 0.6·s², which is d ≈ 0.07s
    /// at every size. What is held constant between the two skins is the
    /// measure, not the number.
    static func body(_ skin: Skin, _ size: CGFloat) -> Font {
        skin.isTerminal
            ? .system(size: size, design: .monospaced)
            : .system(size: (size * 1.07).rounded(), design: .serif)
    }

    /// A prayer's name — always uppercase, always tracked out.
    static func label(_ skin: Skin, _ size: CGFloat = 10) -> Font {
        skin.isTerminal
            ? .system(size: size, weight: .medium, design: .monospaced)
            : .system(size: size, weight: .semibold)
    }

    /// The prompt line and the footers under it.
    static func micro(_ skin: Skin, _ size: CGFloat = 9) -> Font {
        skin.isTerminal
            ? .system(size: size, design: .monospaced)
            : .system(size: size, weight: .medium)
    }

    /// Set as display type rather than as a label: the office tile's own name
    /// for the hour, which is the largest thing on it.
    static func display(_ skin: Skin, _ size: CGFloat) -> Font {
        skin.isTerminal
            ? .system(size: size, weight: .medium, design: .monospaced)
            : .system(size: size, weight: .semibold, design: .serif)
    }
}

/// Paints the tile opaquely under everything.
///
/// `containerBackground` alone is not opaque: iOS renders it as glass, so a
/// tile declaring a colour still picks up roughly a tenth of whatever the
/// wallpaper is doing behind it — which on a warm wallpaper turns the one
/// colour this design cannot afford to lose into a brown. The fill goes in the
/// content, where nothing composites with it, and steps aside in the contexts
/// where the system removes tile backgrounds outright.
private struct OpaqueSurface: View {
    let colour: Color
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    var body: some View {
        if showsBackground { colour }
    }
}

/// Wraps a tile in the skin the app is wearing, in the appearance the phone
/// is in.
///
/// The skin is read here rather than carried in the timeline entry, because a
/// theme is not a fact about an hour of the day: the entries are a calendar,
/// and baking a colour into twenty-four of them would mean a reader who
/// changed theme kept yesterday's until tomorrow. `Settings` wakes the tiles
/// when it moves; this reads whatever is current when they redraw. The
/// appearance has the same shape of answer and the system supplies it, so it
/// is read in the same breath.
///
/// The skin is injected below this view, so anything reading `\.skin` has to
/// be a child view struct rather than inline content — the same trap
/// `skinned()` documents in the app.
struct PrayerTile<Content: View>: View {
    /// What the reader asked for in the Edit Widget sheet. `.app` is the
    /// default and means "whatever the book is wearing"; the other two are
    /// the reader overruling that.
    var style: TileStyle = .app
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: Content

    var body: some View {
        let skin = Skin.of(style.kind(whenMatching: SkinStore.kind), in: scheme)
        ZStack {
            OpaqueSurface(colour: skin.tileGround)
            content
        }
        .environment(\.skin, skin)
        .foregroundStyle(skin.ink)
        .containerBackground(skin.tileGround, for: .widget)
    }
}

/// What a tile wears at the top of itself.
///
/// Terminal's is the prompt the app sets at the head of every page —
/// `> PRAYERS ──────▮` — which is what ties a tile on the home screen to the
/// book it opens. Sanctuary's page ornament is a short gold rule under a
/// centred title, and the half of that which survives at tile scale is the
/// rule. Neither of them names the app twice: the tile below says what it is.
struct TileHead: View {
    var text = "Prayers"
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.isTerminal {
            HStack(spacing: 5) {
                Text(">").foregroundStyle(skin.accent)
                Text(text.uppercased())
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
                Rectangle()
                    .fill(skin.faint)
                    .frame(minWidth: 4, maxWidth: .infinity)
                    .frame(height: 1)
                // The cursor does not blink out here. A widget redraws on
                // WidgetKit's schedule, not ours, so an animation would show
                // as a block that is lit or dark at random.
                Rectangle().fill(skin.accent).frame(width: 4, height: 8)
            }
            .font(TileFace.micro(skin))
            .tracking(skin.tracking)
            .accessibilityElement(children: .combine)
        } else {
            Rectangle()
                .fill(skin.accent)
                .frame(width: 26, height: 1.5)
                .accessibilityHidden(true)
        }
    }
}

/// A hairline with a word at the end of it. Every footer on every tile.
private struct FootLine: View {
    let text: String
    var lit = false
    /// The word first and the rule after it. A footer puts the rule first;
    /// a heading over a list cannot, or the word ends up floating at the far
    /// right of the thing it is introducing.
    var leading = false
    @Environment(\.skin) private var skin

    var body: some View {
        // The rule is ornament and the words are not, so on a tile too narrow
        // to hold both the rule goes rather than shrinking: a hairline given
        // the four points left over reads as a stray dash in front of the
        // word, which is worse than no rule at all.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                if !leading { rule }
                label
                if leading { rule }
            }
            label
        }
    }

    private var rule: some View {
        Rectangle().fill(skin.faint).frame(minWidth: 18).frame(height: 1)
    }

    private var label: some View {
        Text(text.uppercased())
            .font(TileFace.micro(skin))
            .tracking(skin.tracking)
            .foregroundStyle(lit ? skin.accent : skin.dim)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

/// The prayer itself. One shape for all three tile sizes, measured in the two
/// things that actually differ between them: how big the text is set, and how
/// many lines there is room for.
struct PrayerBody: View {
    let prayer: TilePrayer
    let size: CGFloat
    let lines: Int
    var showsSource = false
    /// The large tile alone: the office due now, under the prayer.
    var hour: Hour?
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            TileHead()

            Text(prayer.title.uppercased())
                .font(TileFace.label(skin))
                .tracking(skin.tracking)
                .foregroundStyle(skin.accent)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Text(prayer.text)
                .font(TileFace.body(skin, size))
                .foregroundStyle(skin.ink)
                .lineSpacing(2)
                .lineLimit(lines)
                // The two or three longest prayers in the pool shrink a step
                // rather than ending in an ellipsis. Below 0.7 the type is
                // smaller than the label above it and the tile stops reading
                // as a page, so past that point truncation is the better loss.
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Where the prayer came from. It is a citation, so on the large
            // tile it stays with the text it cites: pinned to the bottom it
            // would sit directly under the name of the office due now, and
            // "Morning Prayer" above "COMPLINE" reads as a contradiction
            // rather than as two separate readings. With no office under it,
            // the foot of the tile is where it belongs.
            if showsSource && hour != nil { FootLine(text: prayer.source) }

            Spacer(minLength: 0)

            if let hour { HourFoot(hour: hour) }
            if showsSource && hour == nil { FootLine(text: prayer.source) }
        }
        .tileInset()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(prayer.title). \(prayer.text)")
    }
}

/// How big to set a prayer, and how many lines it gets.
///
/// A fixed size per tile would be simpler and is wrong: the book's prayers run
/// from one line to a dozen, so one size either shrinks the Jesus Prayer into
/// the top corner of a large tile or pushes the Kyrie off the bottom of it.
/// The steps below are chosen so that every length in a tile's pool comes out
/// at roughly the same printed height — the measure is the thing being held
/// constant, not the type size.
///
/// A prayer the reader chose by name can be any length at all, including on
/// the small tile, which is why the short end of each step has to hold as well
/// as the long one.
enum TileType {
    static func large(_ characters: Int) -> (size: CGFloat, lines: Int) {
        switch characters {
        case ..<200: (24, 9)
        case ..<290: (20, 11)
        default: (17, 13)
        }
    }

    static func medium(_ characters: Int) -> (size: CGFloat, lines: Int) {
        switch characters {
        case ..<80: (17, 3)
        case ..<150: (14, 4)
        case ..<200: (12, 5)
        default: (11, 5)
        }
    }

    static func small(_ characters: Int) -> (size: CGFloat, lines: Int) {
        switch characters {
        case ..<70: (16, 5)
        case ..<110: (13, 6)
        case ..<140: (11, 7)
        default: (10, 8)
        }
    }
}

/// What a tile says if the content ever fails to load — which would mean the
/// book did not make it into the bundle, so it says that rather than pretending
/// to be a prayer that is merely late.
struct EmptyTile: View {
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TileHead()
            Spacer(minLength: 0)
            Text("NO PRAYERS")
                .font(TileFace.label(skin))
                .tracking(skin.tracking + 0.6)
            Text("OPEN THE APP")
                .font(TileFace.micro(skin))
                .tracking(skin.tracking)
                .foregroundStyle(skin.dim)
            Spacer(minLength: 0)
        }
        .tileInset()
    }
}

/// What the large tile puts under the prayer.
///
/// The extra height is the large tile's whole problem: the prayers in this
/// book run to a few lines, and a few lines at the top of a 354-point square
/// read as a tile that failed to load rather than as a page with white space.
/// So the bottom of it carries the other thing the app knows — which office is
/// due — and the tile becomes two readings instead of one with a hole under
/// it. It is its own link, so the foot opens the office and the rest of the
/// tile still opens the prayer.
private struct HourFoot: View {
    let hour: Hour
    /// `Now` under a prayer, `Then` under the office that is already showing
    /// which hour it is. The shape is the same because the thing it is doing
    /// is the same: naming an office and opening it.
    var mark = "Now"
    @Environment(\.skin) private var skin

    var body: some View {
        Link(destination: URL(string: "prayers://page/\(hour.slug)")!) {
            VStack(alignment: .leading, spacing: 3) {
                FootLine(text: "\(mark) · \(hour.when)", lit: true, leading: true)
                Text(hour.title)
                    .font(TileFace.display(skin, 14))
                    .foregroundStyle(skin.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(hour.title), \(mark == "Now" ? "due now" : "next"), \(hour.when)")
    }
}

/// What follows, as a list of doors.
///
/// The large office tile's whole problem is the opposite of the large prayer
/// tile's: the hour has a name, a window and a sentence of description, and
/// that is eighty points of a three-hundred-and-fifty-point square. What goes
/// under it is the rest of the day — which is the thing a reader keeping the
/// offices actually wants on their home screen, and the only honest way to
/// fill the space. Each row is its own link, because somebody looking at
/// Compline in the afternoon is as likely to be reading ahead as to be behind.
private struct Upcoming: View {
    let hours: [Hour]
    /// Which of them is due now, if the list is showing it. Lit rather than
    /// left out, so the schedule reads as a day with a place in it.
    var current: Hour?
    var label = "Then"
    /// The large tile has room to set the rows as rows rather than as a list
    /// crammed into its last eighty points.
    var generous = false
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FootLine(text: label, leading: true)
            ForEach(hours) { hour in
                Link(destination: URL(string: "prayers://page/\(hour.slug)")!) {
                    HStack(spacing: 10) {
                        Text(hour.when.uppercased())
                            .font(TileFace.micro(skin))
                            .tracking(skin.tracking)
                            .foregroundStyle(skin.dim)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            // A column, not a gap: the four windows are
                            // different lengths and a ragged left edge on the
                            // names would read as four unrelated rows.
                            .frame(width: 96, alignment: .leading)
                        Text(hour.title)
                            // Display, not label: these are names set in
                            // mixed case, and `label` is the UI face —
                            // Sanctuary would have set the four offices in
                            // SF on a tile where everything else is serif.
                            .font(TileFace.display(skin, generous ? 16 : 13))
                            .foregroundStyle(hour == current ? skin.accent : skin.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, generous ? 14 : 7)
                    .contentShape(.rect)
                }
                .accessibilityLabel("\(hour.title), \(hour.when)")
            }
        }
    }
}

/// The tile for a reader using the book as an office rather than as a
/// collection: which hour it is, and what follows it.
///
/// No prayer on it at all, deliberately. A tile that showed the office *and* a
/// prayer would be asking the reader to decide which of the two it was about;
/// this one is a door, and the thing behind the door is the whole office.
struct OfficeTile: View {
    let entry: PrayerEntry
    /// Handed down rather than read from the environment, the way `PrayerBody`
    /// is handed its type size: the family decides the layout, and a view that
    /// takes it as a parameter can be drawn at every size side by side.
    let family: WidgetFamily
    @Environment(\.skin) private var skin

    /// The small tile has room for the hour and nothing else. The blurb is
    /// what the app's own index says under each office, and at 158 points it
    /// would be four lines of grey under a two-word title.
    private var showsBlurb: Bool { family != .systemSmall }

    private var titleSize: CGFloat {
        switch family {
        case .systemLarge: 30
        case .systemMedium: 22
        default: 18
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TileHead()

            if let hour = entry.hour {
                Text("NOW · \(hour.when.uppercased())")
                    .font(TileFace.micro(skin))
                    .tracking(skin.tracking)
                    .foregroundStyle(skin.accent)
                    .lineLimit(1)

                Text(hour.title)
                    .font(TileFace.display(skin, titleSize))
                    .foregroundStyle(skin.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)

                if showsBlurb {
                    Text(hour.blurb)
                        .font(TileFace.body(skin, family == .systemLarge ? 15 : 12))
                        .foregroundStyle(skin.dim)
                        .lineSpacing(2)
                        .lineLimit(family == .systemLarge ? 4 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("NO OFFICE")
                    .font(TileFace.label(skin))
                    .tracking(skin.tracking)
            }

            Spacer(minLength: 0)

            if family == .systemLarge, let hour = entry.hour, !entry.then.isEmpty {
                // The whole day, from where the reader is in it. Three rows of
                // "what follows" left the middle of a 350-point square empty,
                // and the office due now belongs in its own schedule anyway —
                // lit, so the list reads as a day with a place in it.
                Upcoming(hours: [hour] + entry.then, current: hour,
                         label: "Today", generous: true)
            } else if family == .systemMedium, !entry.then.isEmpty {
                Upcoming(hours: Array(entry.then.prefix(2)))
            } else if let next = entry.next {
                // Its own link, so the foot opens the office it names and the
                // rest of the tile opens the one due now. Set as the same two
                // lines the large prayer tile wears, which is what the small
                // tile has the height for and a single cramped line is not.
                HourFoot(hour: next, mark: "Then")
            }
        }
        .tileInset()
    }
}

/// The widget's own entry point. Reads the family, and hands it on as data:
/// every layout decision below this line is a function of the family rather
/// than of the environment, which is what lets all three sizes be drawn side
/// by side outside a widget.
struct HomeTile: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    var body: some View { TileLayout(entry: entry, family: family) }
}

/// What a home screen tile draws.
struct TileLayout: View {
    let entry: PrayerEntry
    let family: WidgetFamily

    var body: some View {
        if entry.subject == .office {
            OfficeTile(entry: entry, family: family)
        } else if let prayer = entry.prayer {
            switch family {
            case .systemLarge:
                let set = TileType.large(prayer.text.count)
                PrayerBody(prayer: prayer, size: set.size, lines: set.lines,
                           showsSource: true, hour: entry.hour)
            case .systemMedium:
                let set = TileType.medium(prayer.text.count)
                PrayerBody(prayer: prayer, size: set.size, lines: set.lines,
                           showsSource: true)
            default:
                let set = TileType.small(prayer.text.count)
                PrayerBody(prayer: prayer, size: set.size, lines: set.lines)
            }
        } else {
            EmptyTile()
        }
    }
}

private extension View {
    /// The one margin, on every tile.
    func tileInset() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, TileMetrics.gutter)
            .padding(.vertical, TileMetrics.margin)
    }
}
