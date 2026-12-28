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

    /// Read from the observed `settings`, so this whole body re-runs when the
    /// theme, the phosphor or the font changes — which is what pushes a new
    /// value into the environment below.
    private var design: Design { Design(settings) }

    var body: some Scene {
        WindowGroup {
            RootView(deepLink: $deepLink)
                .environmentObject(library)
                .environmentObject(settings)
                .environmentObject(arrangements)
                .environmentObject(player)
                // The colours and type, handed down the tree.
                //
                // Built here from the observed `settings`, so this one read
                // is the dependency the whole app's appearance hangs off:
                // Settings publishes, this body re-runs, the environment
                // value changes, and every view that declared
                // @Environment(\.design) is invalidated. Leaf views reading a
                // global got none of that, which is how a theme change used
                // to repaint half a screen.
                .environment(\.design, design)
                // dark themes get a dark interface; the system does the rest
                .preferredColorScheme(settings.preferredScheme)
                // Applied at the root so the whole app scales together —
                // prayer text, tab bar, settings — rather than the prayers
                // growing out of step with the chrome around them.
                //
                // Always this one modifier, never a conditional one: see
                // Settings.textSizeRange. Attaching it only when unlinked
                // changed the view's type as the toggle flipped, which tore
                // down the navigation stack and bounced the reader out of
                // Settings every time they touched it.
                .dynamicTypeSize(settings.textSizeRange)
                // the single accent: the system tints every stock control with it
                .tint(design.palette.accent)
                // The default colour for any text that does not name one.
                //
                // Replacing every explicit .primary with palette.ink was not
                // enough: most prayer text never set a colour at all, so it
                // fell through to the system default — white in dark mode,
                // which is why Terminal had green headings over white prayers.
                // Setting it here catches the ones that say nothing, and
                // anything that names its own colour still wins.
                .foregroundStyle(design.palette.ink)
                .onOpenURL { url in
                    // An order of prayers someone sent: see SharedOrder.
                    if url.scheme == "prayers", url.host == "order" {
                        IncomingOrderPrompt.show(IncomingOrder(url: url, library: library),
                                                 arrangements: arrangements,
                                                 design: design) { slug in
                            deepLink = LinkedPage(slug: slug)
                        }
                        return
                    }
                    guard url.scheme == "prayers", url.host == "page" else { return }
                    deepLink = LinkedPage(url: url)
                }
        }
    }
}

struct RootView: View {
    @Binding var deepLink: LinkedPage?
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var settings: Settings
    @Environment(\.scenePhase) private var phase

    /// Named `Pane` rather than `Tab`: SwiftUI's own `Tab` builder is used
    /// below, and a nested type called `Tab` would shadow it.
    enum Pane: String, Hashable { case prayers, missal, worship, settings }

    /// Bound through Settings rather than held here. @State and @SceneStorage
    /// were both lost when a theme change rebuilt this view; the singleton is
    /// not rebuilt, so the tab survives.
    private var pane: Binding<Pane> {
        Binding(get: { Pane(rawValue: settings.pane) ?? .prayers },
                set: { settings.pane = $0.rawValue })
    }

    var body: some View {
        // The iOS 18+ `Tab` builder, which is what the newer bar behaviours —
        // minimising, the glass morph between bar and content — are written
        // against. The old `.tabItem` form still compiles but opts out of them.
        TabView(selection: pane) {
            Tab("Prayers", systemImage: "sun.horizon", value: Pane.prayers) {
                NavigationStack { TodayView().appDestination() }
            }
            Tab("Missal", systemImage: "book.pages", value: Pane.missal) {
                NavigationStack {
                    bookView(slug: "st-peter-missal", fallback: "Missal")
                        .appDestination()
                }
            }
            // Only when there is something to hear. A build made from a clean
            // checkout has the manifest but none of the audio, and a tab full
            // of rows that do nothing when tapped is worse than no tab.
            if Chant.hasAudio {
                Tab("Worship", systemImage: "music.note.list", value: Pane.worship) {
                    NavigationStack { WorshipView() }
                }
            }
            Tab("Settings", systemImage: "gearshape", value: Pane.settings) {
                NavigationStack { SettingsView() }
            }
        }
        // The bar collapses to a pill as the reader scrolls down into a prayer
        // and returns on the way back up: more page, and no gesture to learn.
        .tabBarMinimizeBehavior(.onScrollDown)
        // Read from the window scene, not from the environment: the app
        // forces a colour scheme, and the environment would report that back
        // rather than the phone's own setting. Refreshed whenever the app
        // comes forward, which is when a change made in Settings.app lands.
        .onAppear { settings.noteAppearance(dark: Appearance.systemIsDark) }
        .onChange(of: phase) { _, new in
            if new == .active {
                settings.noteAppearance(dark: Appearance.systemIsDark)
                // The tiles can be wrong without this process having done
                // anything, most obviously just after an update. A no-op
                // when they already agree.
                settings.refreshTiles()
            }
        }
        .sheet(item: $deepLink) { linked in
            // Its own stack, so it needs its own destination: without one a
            // cross-reference followed from inside a linked page, or its
            // previous/next, simply did nothing.
            NavigationStack {
                ReadingView(slug: linked.slug, anchor: linked.anchor).appDestination()
            }
            // A sheet takes the phone's text size, not the one the app sets
            // at its root, so a reader who had chosen their own saw a linked
            // page in another. The rest of the environment does carry over.
            .dynamicTypeSize(settings.textSizeRange)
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

private extension View {
    /// Where a tap goes — exactly one per NavigationStack, at its root.
    ///
    /// Every link in the app carries a `Route`, so this one modifier answers
    /// for all of them. That matters more than it looks: a destination
    /// declared at a stack's root is not reachable from a view pushed by a
    /// view-carrying NavigationLink, which is how a book used to arrive, so
    /// its own section links had nothing to resolve them.
    func appDestination() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .page(let slug):
                ReadingView(slug: slug)
            case .book(let slug):
                BookRoute(slug: slug)
            }
        }
    }
}

/// A book reached through the routing table rather than by carrying the view
/// itself, so the stack it lands in can resolve what it then links to.
struct BookRoute: View {
    let slug: String
    @EnvironmentObject private var library: Library

    var body: some View {
        if let book = library.books.first(where: { $0.slug == slug }) {
            BookView(book: book)
        } else {
            ContentUnavailableView("Not in this build", systemImage: "book.closed")
        }
    }
}

/// A page the reader was sent to, and optionally the prayer on it.
struct LinkedPage: Identifiable, Hashable {
    let slug: String
    /// A `PrayerUnit.id`, or nothing to open at the top.
    var anchor: String?

    /// Carries the anchor as well as the page: keyed on the slug alone, a
    /// second tile quoting the same page would not look like a new item to
    /// `.sheet(item:)`, and the sheet would stay where it was.
    var id: String { "\(slug)#\(anchor ?? "")" }

    init(slug: String, anchor: String? = nil) {
        self.slug = slug
        self.anchor = anchor
    }

    /// `prayers://page/<slug>`, optionally `?at=<percent-encoded unit id>`.
    init?(url: URL) {
        let slug = url.lastPathComponent
        guard !slug.isEmpty, slug != "/" else { return nil }
        let at = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "at" }?.value
        self.init(slug: slug, anchor: at)
    }
}


