import SwiftUI
import WidgetKit

@main
struct PrayerWidgetBundle: WidgetBundle {
    var body: some Widget {
        PrayerWidget()
        PrayerLineWidget()
    }
}

/// The home screen tile.
///
/// Configurable, through the Edit Widget sheet a long press opens, but only
/// just: one question with three answers. The default is still the rotation —
/// a prayer you did not go looking for — and the other two are there because a
/// tile somebody put on their home screen on purpose is allowed to be about
/// the prayer they say, or about the hour they keep.
struct PrayerWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Prayer", intent: PrayerTileIntent.self,
                               provider: PrayerProvider()) { entry in
            PrayerTile(style: entry.style) { HomeTile(entry: entry) }
                .widgetURL(entry.destination)
        }
        .configurationDisplayName("Prayer")
        .description("A prayer from the book, the one you choose, or the office due now.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        // The tile keeps its own margins. The system's vary by family and by
        // device, and a monospaced layout whose whole claim is an aligned left
        // edge cannot have that edge land somewhere different on the small
        // tile than on the large one.
        .contentMarginsDisabled()
    }
}

/// Lock Screen and Always-On, configured by the same sheet.
struct PrayerLineWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PrayerLine", intent: PrayerTileIntent.self,
                               provider: PrayerProvider()) { entry in
            LockTile(entry: entry)
                .widgetURL(entry.destination)
        }
        .configurationDisplayName("Prayer Line")
        .description("The hour's prayer, the one you choose, or the office due now.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}
