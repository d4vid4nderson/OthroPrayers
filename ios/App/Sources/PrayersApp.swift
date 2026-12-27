import SwiftUI

@main
struct PrayersApp: App {
    @StateObject private var library = Library.shared
    @StateObject private var settings = Settings.shared
    @StateObject private var arrangements = Arrangements.shared
    @StateObject private var player = Player.shared
    /// Where a cross-reference inside a prayer, or a tap on a tile, sends the
    /// reader.
    @State private var deepLink: LinkedPage?
    @Environment(\.scenePhase) private var phase

    private var skin: Skin { .of(settings.skin) }

    var body: some Scene {
        WindowGroup {
            RootView(deepLink: $deepLink)
                .environmentObject(library)
                .environmentObject(settings)
                .environmentObject(arrangements)
                .environmentObject(player)
                // Both skins are dark by construction, not by preference.
                .preferredColorScheme(.dark)
                // The skin is injected here, at the root, and read everywhere
                // below. Applying it further down would leave the tab bar and
                // anything presented over it wearing the other one.
                .skinned(skin)
                .onOpenURL { url in
                    guard url.scheme == "prayers", url.host == "page" else { return }
                    deepLink = LinkedPage(url: url)
                }
                // The tiles are a second process and can be wrong without
                // this one having done anything — most obviously right after
                // an update, when the extension is running new code against a
                // group the app has not written to yet. Checking on every
                // foreground costs nothing when they already agree.
                .onChange(of: phase) { _, now in
                    if now == .active { settings.refreshTiles() }
                }
        }
    }
}

struct RootView: View {
    @Binding var deepLink: LinkedPage?
    @EnvironmentObject private var library: Library
    @Environment(\.skin) private var skin
    @State private var pane = Pane.prayers

    /// Named `Pane` rather than `Tab`: SwiftUI's own `Tab` builder is used
    /// below, and a nested type called `Tab` would shadow it.
    enum Pane: Hashable { case prayers, missal, worship, settings }

    var body: some View {
        // The iOS 18+ `Tab` builder, which is what the newer bar behaviours —
        // minimising, the glass morph between bar and content — are written
        // against. The old `.tabItem` form still compiles but opts out of them.
        TabView(selection: $pane) {
            Tab("Prayers", systemImage: "sun.horizon", value: Pane.prayers) {
                NavigationStack { TodayView() }
            }
            Tab("Missal", systemImage: "book.pages", value: Pane.missal) {
                NavigationStack { bookView(slug: "st-peter-missal", fallback: "Missal") }
            }
            Tab("Worship", systemImage: "music.note.list", value: Pane.worship) {
                NavigationStack { WorshipView() }
            }
            Tab("Settings", systemImage: "gearshape", value: Pane.settings) {
                NavigationStack { SettingsView() }
            }
        }
        // The bar collapses to a pill as the reader scrolls down into a prayer
        // and returns on the way back up: more page, and no gesture to learn.
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(item: $deepLink) { linked in
            // The sheet is a new presentation context, so it is re-skinned
            // rather than trusted to inherit: a cross-reference opened from a
            // Terminal page must not arrive wearing gold.
            NavigationStack { ReadingView(slug: linked.slug, anchor: linked.anchor) }
                .skinned(skin)
        }
    }

    @ViewBuilder
    private func bookView(slug: String, fallback: String) -> some View {
        if let book = library.books.first(where: { $0.slug == slug }) {
            BookView(book: book)
        } else {
            ContentUnavailableView("Not in this build", systemImage: "book.closed")
                .navigationTitle(fallback)
        }
    }

}

/// A page the reader was sent to, and optionally the prayer on it.
struct LinkedPage: Identifiable, Hashable {
    let slug: String
    /// A `PrayerUnit.id`, or nothing to open at the top.
    var anchor: String?

    /// The identity has to carry the anchor as well as the page. Keyed on the
    /// slug alone, tapping a second tile that quotes the same page would not
    /// look like a new item to `.sheet(item:)`, and the sheet would stay where
    /// it was.
    var id: String { "\(slug)#\(anchor ?? "")" }

    init(slug: String, anchor: String? = nil) {
        self.slug = slug
        self.anchor = anchor
    }

    /// `prayers://page/<slug>` — optionally `?at=<percent-encoded unit id>`.
    init?(url: URL) {
        let slug = url.lastPathComponent
        guard !slug.isEmpty else { return nil }
        let at = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "at" }?.value
        self.init(slug: slug, anchor: at)
    }
}
