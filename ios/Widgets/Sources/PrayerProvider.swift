import WidgetKit

/// A prayer an hour, all day.
///
/// There is nothing to fetch and nothing to configure, so the whole provider
/// is a calendar: twenty-four entries, one per hour, each naming the prayer
/// that `PrayerPool` has already decided belongs to that hour of that day.
/// WidgetKit shows whichever is current and wakes nothing up to do it.
struct PrayerEntry: TimelineEntry {
    let date: Date
    let prayer: TilePrayer?
    /// The office due at `date`. Only the large tile has room to say it.
    var hour: Hour?
}

struct PrayerProvider: TimelineProvider {
    /// Each size draws from the prayers that fit it. Asked about a family it
    /// does not recognise — which is how WidgetKit spells "not on screen yet"
    /// — it assumes the tightest one.
    private func fit(for family: WidgetFamily) -> ClosedRange<Int> {
        switch family {
        case .systemLarge: PrayerPool.Fit.large
        case .systemMedium: PrayerPool.Fit.medium
        default: PrayerPool.Fit.small
        }
    }

    func placeholder(in context: Context) -> PrayerEntry {
        PrayerEntry(date: .now,
                    prayer: PrayerPool.prayer(slot: 0, on: .now,
                                              fitting: fit(for: context.family)),
                    hour: HourOfTheDay.due(at: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(entry(at: .now, family: context.family))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let calendar = Calendar.current
        // From the top of the hour we are in, so the first entry is the one
        // already due rather than one an hour from now.
        var when = calendar.dateInterval(of: .hour, for: .now)?.start ?? .now
        var entries: [PrayerEntry] = []
        for _ in 0..<24 {
            entries.append(entry(at: when, family: context.family))
            when = calendar.date(byAdding: .hour, value: 1, to: when) ?? when
        }
        // `.atEnd` and a day of entries: the tile needs nothing from the
        // outside world, so it is only ever asked again because the day it
        // was given has run out — and the next day reshuffles.
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date, family: WidgetFamily) -> PrayerEntry {
        let calendar = Calendar.current
        return PrayerEntry(
            date: date,
            prayer: PrayerPool.prayer(slot: calendar.component(.hour, from: date),
                                      on: calendar.startOfDay(for: date),
                                      fitting: fit(for: family)),
            hour: HourOfTheDay.due(at: date))
    }
}
