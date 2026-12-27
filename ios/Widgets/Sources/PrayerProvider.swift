import Foundation
import WidgetKit

/// A prayer an hour, all day — or the one prayer the reader asked for, or the
/// office due now.
///
/// There is nothing to fetch, so the whole provider is a calendar:
/// twenty-four entries, one per hour, each naming what the tile should be
/// saying then. WidgetKit shows whichever is current and wakes nothing up to
/// do it. The hourly step is right for all three subjects, not only the
/// rotation — the offices turn over on the hour too, and the foot of a tile
/// showing one chosen prayer still says which office is due.
struct PrayerEntry: TimelineEntry {
    let date: Date
    let prayer: TilePrayer?
    /// The office due at `date`.
    var hour: Hour?
    /// The ones after it, for the tiles with room to look ahead. How many of
    /// them get drawn is the tile's business, not the timeline's.
    var then: [Hour] = []

    var next: Hour? { then.first }
    var subject: TileSubject = .hourly
    var style: TileStyle = .app

    /// Where tapping the tile goes.
    ///
    /// The office tile opens the office. Every other tile opens the prayer it
    /// is showing — not merely the page that prints it, which for anything in
    /// General Prayers meant arriving at the top of a long page with no sign
    /// of the prayer the reader had just been looking at.
    ///
    /// Encoded against `.alphanumerics` rather than through `URLComponents`:
    /// a heading can carry an ampersand ("Kyrie & the Lord's Prayer"), and
    /// `URLComponents` leaves `&` alone in a query value because it is legal
    /// there — which silently ends the parameter early.
    var destination: URL? {
        if subject == .office {
            return hour.flatMap { URL(string: "prayers://page/\($0.slug)") }
        }
        guard let prayer else { return nil }
        let at = prayer.unit.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
        return URL(string: "prayers://page/\(prayer.slug)?at=\(at ?? "")")
    }
}

struct PrayerProvider: AppIntentTimelineProvider {
    /// Each size draws from the prayers that fit it. Asked about a family it
    /// does not recognise — which is how WidgetKit spells "not on screen yet"
    /// — it assumes the tightest one.
    ///
    /// Only the rotation is fitted. A prayer the reader chose by name is shown
    /// whatever its length, because the alternative is a tile that silently
    /// refuses the choice it just offered.
    private func fit(for family: WidgetFamily) -> ClosedRange<Int> {
        switch family {
        case .systemLarge: PrayerPool.Fit.large
        case .systemMedium: PrayerPool.Fit.medium
        default: PrayerPool.Fit.small
        }
    }

    func placeholder(in context: Context) -> PrayerEntry {
        entry(at: .now, family: context.family, PrayerTileIntent())
    }

    func snapshot(for configuration: PrayerTileIntent,
                  in context: Context) async -> PrayerEntry {
        entry(at: .now, family: context.family, configuration)
    }

    func timeline(for configuration: PrayerTileIntent,
                  in context: Context) async -> Timeline<PrayerEntry> {
        let calendar = Calendar.current
        // From the top of the hour we are in, so the first entry is the one
        // already due rather than one an hour from now.
        var when = calendar.dateInterval(of: .hour, for: .now)?.start ?? .now
        var entries: [PrayerEntry] = []
        for _ in 0..<24 {
            entries.append(entry(at: when, family: context.family, configuration))
            when = calendar.date(byAdding: .hour, value: 1, to: when) ?? when
        }
        // `.atEnd` and a day of entries: the tile needs nothing from the
        // outside world, so it is only ever asked again because the day it
        // was given has run out — and the next day reshuffles.
        return Timeline(entries: entries, policy: .atEnd)
    }

    private func entry(at date: Date, family: WidgetFamily,
                       _ configuration: PrayerTileIntent) -> PrayerEntry {
        // A tile set to a prayer the book has stopped printing falls back to
        // the rotation rather than going blank. The reader's choice is stored
        // as an identifier, and an edition that drops or renames a heading is
        // a thing that happens between updates.
        let chosen = configuration.prayer.flatMap { PrayerPool.find($0.id) }
        let subject = configuration.subject == .chosen && chosen == nil
            ? .hourly : configuration.subject

        let prayer: TilePrayer? = switch subject {
        case .office: nil
        case .chosen: chosen
        case .hourly: PrayerPool.prayer(slot: Calendar.current.component(.hour, from: date),
                                        on: Calendar.current.startOfDay(for: date),
                                        fitting: fit(for: family))
        }

        return PrayerEntry(date: date, prayer: prayer,
                           hour: HourOfTheDay.due(at: date),
                           then: HourOfTheDay.after(date, count: 3),
                           subject: subject,
                           style: configuration.style)
    }
}
