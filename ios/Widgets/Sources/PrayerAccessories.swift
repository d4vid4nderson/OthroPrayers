import SwiftUI
import WidgetKit

/// Lock Screen complications.
///
/// These are the one place the skin does not apply: the system renders
/// accessory widgets in its own monochrome vibrancy and ignores colour
/// outright, so the amber would arrive as grey. What survives is the
/// typeface, which is most of the look anyway — every string here stays
/// monospaced and tracked.
///
/// There is no circular tile. A circular complication is about forty points
/// across and holds roughly four characters; there is no prayer, and no
/// honest abbreviation of one, that fits. A cross in a circle would fit and
/// would say nothing the app icon does not already say.

/// Three lines — the title and the opening of the prayer.
struct RectangularLine: View {
    let entry: PrayerEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let prayer = entry.prayer {
                Text(prayer.title.uppercased())
                    .font(TerminalType.font(10, .medium))
                    .tracking(1.2)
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
                Text(entry.prayer?.text ?? "")
                    .font(TerminalType.font(10))
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
            } else {
                Text("NO PRAYERS").font(TerminalType.font(10, .medium)).tracking(1.2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry.prayer.map { "\($0.title). \($0.text)" } ?? "No prayers")
    }
}

/// One line, beside the clock. The title only: the inline slot is a single
/// line of system-sized text that the system also truncates, and half a
/// sentence of a prayer cut mid-clause is worse than its name.
struct InlineLine: View {
    let entry: PrayerEntry

    var body: some View {
        Text(entry.prayer.map { "✠ \($0.title)" } ?? "✠ Prayers")
            .containerBackground(.clear, for: .widget)
    }
}

struct LockTile: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry

    var body: some View {
        switch family {
        case .accessoryInline: InlineLine(entry: entry)
        default:               RectangularLine(entry: entry)
        }
    }
}
