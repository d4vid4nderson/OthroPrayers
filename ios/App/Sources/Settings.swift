import SwiftUI
import UIKit
import WidgetKit

/// The app's preferences. Deliberately few.
///
/// There is still no accent picker and no background temperature — the web
/// version carried both and they could only be used to break the design. What
/// there is instead is a choice between two *finished* systems: Sanctuary as
/// drawn, or Terminal. Each one is complete, and neither can be half-applied.
///
/// Backed by UserDefaults directly rather than @AppStorage: @AppStorage is
/// built for use inside a View, and does not drive objectWillChange when it
/// sits on an ObservableObject, so a toggle here would not have refreshed the
/// text elsewhere in the app.
@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()

    @Published var dyslexicFont: Bool { didSet { store.set(dyslexicFont, forKey: Key.dyslexic) } }
    @Published var hourReminders: Bool { didSet { store.set(hourReminders, forKey: Key.reminders) } }
    @Published var lastRead: String { didSet { store.set(lastRead, forKey: Key.lastRead) } }

    /// Which of the two designed systems the app is wearing.
    ///
    /// The home screen icon follows it, and so do the tiles. Those are the two
    /// pieces of this setting that outlive the app being open, and that is the
    /// point: a book that looks like a console inside should not be a gold
    /// medallion on the home screen you reach it from, sitting above a gold
    /// tile quoting it.
    @Published var skin: Skin.Kind {
        didSet {
            store.set(skin.rawValue, forKey: Key.skin)
            AppIcon.follow(skin)
            refreshTiles()
        }
    }

    private let store = UserDefaults.standard

    private enum Key {
        static let dyslexic = "dyslexicFont"
        static let reminders = "hourReminders"
        static let lastRead = "lastRead"
        static let skin = "skin"
    }

    private init() {
        dyslexicFont = store.bool(forKey: Key.dyslexic)
        hourReminders = store.bool(forKey: Key.reminders)
        lastRead = store.string(forKey: Key.lastRead) ?? ""
        skin = store.string(forKey: Key.skin).flatMap(Skin.Kind.init) ?? .sanctuary
        // A reader who chose Terminal before the widgets existed has it only
        // in this app's own defaults, so the first launch after an update is
        // where the tiles are told. After that `didSet` carries it.
        refreshTiles()
    }

    /// Hands the skin across to the widget extension, and repaints the tiles
    /// if it actually moved.
    ///
    /// Called on every foreground as well as on every change, because the
    /// tiles can be wrong without anything in this process having happened:
    /// a reader who updates the app and does not open it has a widget
    /// extension running new code against a group nobody has written to yet,
    /// and it will honestly draw the default until somebody tells it
    /// otherwise. The write is a no-op when the group already agrees, so the
    /// reload — which costs WidgetKit budget — only fires when it is wrong.
    func refreshTiles() {
        if SkinStore.write(skin) { WidgetCenter.shared.reloadAllTimelines() }
    }
}

/// The home screen icon, which follows the skin.
///
/// iOS puts up its own "You have changed the icon" alert on every successful
/// change, and there is no public way to silence it — so the one thing that
/// matters here is never asking for a change that is already in effect.
/// Without that guard, every launch would greet the reader with an alert about
/// an icon that had not moved.
@MainActor
enum AppIcon {
    /// The alternate in the catalogue. `nil` is the primary one, which is how
    /// UIKit spells "put it back".
    private static let terminal = "AppIcon-Terminal"

    static func follow(_ skin: Skin.Kind) {
        let wanted: String? = skin == .terminal ? terminal : nil
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != wanted else { return }
        app.setAlternateIconName(wanted) { error in
            if let error { NSLog("icon: %@", error.localizedDescription) }
        }
    }
}
