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
/// Nothing to configure, deliberately: the point of it is that the prayer is
/// not the one you went looking for. A picker would turn it into a bookmark.
struct PrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Prayer", provider: PrayerProvider()) { entry in
            PrayerTile { HomeTile(entry: entry) }
                .widgetURL(entry.prayer.map { URL(string: "prayers://page/\($0.slug)")! })
        }
        .configurationDisplayName("Prayer")
        .description("A prayer from the book, a different one every hour.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        // The tile keeps its own margins. The system's vary by family and by
        // device, and a monospaced layout whose whole claim is an aligned left
        // edge cannot have that edge land somewhere different on the small
        // tile than on the large one.
        .contentMarginsDisabled()
    }
}

/// Lock Screen and Always-On.
struct PrayerLineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerLine", provider: PrayerProvider()) { entry in
            LockTile(entry: entry)
                .widgetURL(entry.prayer.map { URL(string: "prayers://page/\($0.slug)")! })
        }
        .configurationDisplayName("Prayer Line")
        .description("The hour's prayer, on the Lock Screen.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}
