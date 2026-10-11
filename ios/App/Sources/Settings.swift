import SwiftUI
import UIKit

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
    /// The home screen icon follows it. That is the one piece of this setting
    /// that outlives the app being open, and it is the point: a book that
    /// looks like a console inside should not be a gold medallion on the home
    /// screen you reach it from.
    @Published var skin: Skin.Kind {
        didSet {
            store.set(skin.rawValue, forKey: Key.skin)
            AppIcon.follow(skin)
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
