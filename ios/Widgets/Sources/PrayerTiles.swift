import SwiftUI
import WidgetKit

// The home screen tiles.
//
// Terminal, always — on either theme. A tile is not the app: it sits among
// everybody else's tiles, it cannot be scrolled, and the one thing it has to
// do from four feet away is be legible. Monospaced white on black does that,
// and it is the half of this app that was designed for a 158-point square in
// the first place. Sanctuary's glass and its gold both depend on being the
// only lit thing on the screen, which on a home screen they never are.
//
// The palette comes from `Skin.terminal`, compiled from the app's own
// `Skin.swift`, so the amber on a tile and the amber in the app can only ever
// be the same amber.

enum TileMetrics {
    /// Narrower than the app's 20pt gutter. The tile is already inset from the
    /// home screen, and a second wide margin spends the only space a small
    /// widget has.
    static let gutter: CGFloat = 16
    /// Top and bottom, matched to the gutter so the inset reads as one margin
    /// all the way round rather than as a frame tighter on two sides.
    static let margin: CGFloat = 15
}

/// Paints the tile black under everything.
///
/// `containerBackground` alone is not opaque: iOS renders it as glass, so a
/// tile declaring pure black still picks up roughly a tenth of whatever the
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

/// Wraps a tile in the Terminal skin.
///
/// The skin is injected below this view, so anything reading `\.skin` has to
/// be a child view struct rather than inline content — the same trap
/// `skinned()` documents in the app.
struct PrayerTile<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let skin = Skin.terminal
        ZStack {
            OpaqueSurface(colour: skin.ground)
            content
        }
        .environment(\.skin, skin)
        .foregroundStyle(skin.ink)
        .containerBackground(skin.ground, for: .widget)
    }
}

/// `> PRAYERS ────────────────────▮`
///
/// The same line the app wears at the head of a Terminal page, which is what
/// ties a tile on the home screen to the book it opens.
private struct TilePrompt: View {
    var text = "PRAYERS"
    @Environment(\.skin) private var skin

    var body: some View {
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
            // WidgetKit's schedule, not ours, so an animation would show as a
            // block that is lit or dark at random.
            Rectangle().fill(skin.accent).frame(width: 4, height: 8)
        }
        .font(TerminalType.micro)
        .tracking(1.2)
        .accessibilityElement(children: .combine)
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
            TilePrompt()

            Text(prayer.title.uppercased())
                .font(TerminalType.label)
                .tracking(1.4)
                .foregroundStyle(skin.accent)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            Text(prayer.text)
                .font(TerminalType.font(size))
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
            if showsSource && hour != nil { source }

            Spacer(minLength: 0)

            if let hour { HourFoot(hour: hour) }
            if showsSource && hour == nil { source }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, TileMetrics.gutter)
        .padding(.vertical, TileMetrics.margin)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(prayer.title). \(prayer.text)")
    }

    private var source: some View {
        HStack(spacing: 6) {
            Rectangle().fill(skin.faint).frame(height: 1)
            Text(prayer.source.uppercased())
                .font(TerminalType.micro)
                .tracking(1.2)
                .foregroundStyle(skin.dim)
                .lineLimit(1)
        }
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
enum TileType {
    static func large(_ characters: Int) -> (size: CGFloat, lines: Int) {
        switch characters {
        case ..<200: (20, 9)
        case ..<280: (17, 11)
        default: (14, 13)
        }
    }

    static func medium(_ characters: Int) -> (size: CGFloat, lines: Int) {
        characters < 140 ? (13, 4) : (11, 5)
    }
}

/// What a tile says if the content ever fails to load — which would mean the
/// book did not make it into the bundle, so it says that rather than pretending
/// to be a prayer that is merely late.
struct EmptyTile: View {
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TilePrompt()
            Spacer(minLength: 0)
            Text("NO PRAYERS")
                .font(TerminalType.label)
                .tracking(1.8)
            Text("OPEN THE APP")
                .font(TerminalType.micro)
                .tracking(1.2)
                .foregroundStyle(skin.dim)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, TileMetrics.gutter)
        .padding(.vertical, TileMetrics.margin)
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
    @Environment(\.skin) private var skin

    var body: some View {
        Link(destination: URL(string: "prayers://page/\(hour.slug)")!) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("NOW · \(hour.when.uppercased())")
                        .foregroundStyle(skin.accent)
                        .lineLimit(1)
                        .layoutPriority(1)
                    Rectangle().fill(skin.faint).frame(height: 1)
                }
                .font(TerminalType.micro)
                .tracking(1.2)

                Text(hour.title)
                    .font(TerminalType.font(14, .medium))
                    .foregroundStyle(skin.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(hour.title), due now, \(hour.when)")
    }
}

struct HomeTile: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    var body: some View {
        if let prayer = entry.prayer {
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
                PrayerBody(prayer: prayer, size: 10, lines: 7)
            }
        } else {
            EmptyTile()
        }
    }
}
