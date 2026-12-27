import SwiftUI
import WidgetKit

/// Lock Screen complications.
///
/// These are the one place the palette does not apply: the system renders
/// accessory widgets in its own monochrome vibrancy and ignores colour
/// outright, so the amber and the gold would both arrive as grey. What does
/// survive is the typeface, which is most of the look anyway — Terminal stays
/// monospaced and tracked here, Sanctuary stays serif.
///
/// There is no circular tile. A circular complication is about forty points
/// across and holds roughly four characters; there is no prayer, and no
/// honest abbreviation of one, that fits. A cross in a circle would fit and
/// would say nothing the app icon does not already say.

/// Three lines — the title and the opening of the prayer.
struct RectangularLine: View {
    let entry: PrayerEntry
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let prayer = entry.prayer {
                Text(prayer.title.uppercased())
                    .font(TileFace.label(skin))
                    .tracking(skin.tracking)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    // On a tinted or accented Lock Screen the system renders
                    // everything in one colour; this is what keeps the title
                    // brighter than the prayer under it, where the palette is
                    // not available to say so.
                    .widgetAccentable()
                // Three lines at 10pt rather than two at 11: the slot is
                // about 160 points wide, so the choice is between a few more
                // words and type a reader is no more likely to read from the
                // length of an arm. Most prayers still end in an ellipsis
                // here, which is what a Lock Screen line is — the opening,
                // and a tap to the rest.
                Text(prayer.text)
                    .font(TileFace.body(skin, 10))
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
            } else {
                Text("NO PRAYERS").font(TileFace.label(skin)).tracking(skin.tracking)
            }
        }
        .lockInset()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry.prayer.map { "\($0.title). \($0.text)" } ?? "No prayers")
    }
}

/// The same slot, set to the office instead: which hour it is, what it is
/// called, and what follows. A Lock Screen is where the question "is it
/// Compline yet" actually gets asked.
struct RectangularHour: View {
    let entry: PrayerEntry
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let hour = entry.hour {
                Text("NOW · \(hour.when.uppercased())")
                    .font(TileFace.micro(skin))
                    .tracking(skin.tracking)
                    .lineLimit(1)
                    .widgetAccentable()
                Text(hour.title)
                    .font(TileFace.display(skin, 15))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let next = entry.next {
                    Text("NEXT · \(next.title.uppercased())")
                        .font(TileFace.micro(skin))
                        .tracking(skin.tracking)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            } else {
                Text("NO OFFICE").font(TileFace.label(skin)).tracking(skin.tracking)
            }
        }
        .lockInset()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry.hour.map { "\($0.title), due now" } ?? "No office")
    }
}

/// One line, beside the clock. The name only: the inline slot is a single
/// line of system-sized text that the system also truncates, and half a
/// sentence of a prayer cut mid-clause is worse than its name.
struct InlineLine: View {
    let entry: PrayerEntry

    private var text: String {
        if entry.subject == .office { entry.hour?.title ?? "Prayers" }
        else { entry.prayer?.title ?? "Prayers" }
    }

    var body: some View {
        Text("✠ \(text)")
            .containerBackground(.clear, for: .widget)
    }
}

struct LockTile: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: PrayerEntry

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                InlineLine(entry: entry)
            default:
                if entry.subject == .office {
                    RectangularHour(entry: entry)
                } else {
                    RectangularLine(entry: entry)
                }
            }
        }
        // Read here, not carried in the entry, for the same reason the home
        // tiles read it: the timeline is a calendar and the skin is not a
        // fact about an hour of the day. The scheme is academic in this slot
        // — the system paints a Lock Screen accessory in its own monochrome
        // whatever the palette says — but the typeface is not, and it comes
        // from the same value.
        .environment(\.skin, Skin.of(entry.style.kind(whenMatching: SkinStore.kind),
                                     in: scheme))
    }
}

private extension View {
    func lockInset() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(.clear, for: .widget)
    }
}
