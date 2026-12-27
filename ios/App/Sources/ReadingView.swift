import SwiftUI

/// A page of prayer: type, white space and one hairline.
///
/// The contents fold away behind one line, closed by default, so the page opens
/// on the prayer rather than on a menu. The page turn sits at the foot.
///
/// The office is drawn prayer by prayer rather than block by block, because the
/// prayer is the unit the reader arranges. When an arrangement exists it drives
/// the order; otherwise the printed order does.
struct ReadingView: View {
    let slug: String
    /// A `PrayerUnit.id` to open at, for a reader who arrived from a tile
    /// quoting one prayer on a page that prints a dozen.
    var anchor: String?
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var arrangements: Arrangements
    @Environment(\.skin) private var skin
    @State private var showContents = false
    @State private var showArrange = false

    private var page: Page? { library.page(slug) }

    /// A prayer as drawn on the page. The identity is the arrangement slot, not
    /// the prayer, so the same prayer can appear twice without the two copies
    /// colliding as view identities.
    private struct Drawn: Identifiable {
        let id: String
        let unit: PrayerUnit
    }

    private var drawn: [Drawn] {
        if let arrangement = arrangements.arrangement(for: slug) {
            return arrangement.compactMap { slot in
                library.unit(slot).map { Drawn(id: slot.id.uuidString, unit: $0) }
            }
        }
        return library.units(of: slug).map { Drawn(id: $0.id, unit: $0) }
    }

    private var isCustomised: Bool { arrangements.isCustomised(slug) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if let page {
                    VStack(spacing: 0) {
                        Masthead(title: page.title,
                                 note: isCustomised ? "Your arrangement" : nil)
                        if drawn.count > 1 { contents(proxy: proxy) }

                        ForEach(library.preamble(of: slug), id: \.stableID) { block in
                            BlockView(block: block)
                        }

                        ForEach(drawn) { item in
                            VStack(spacing: 0) {
                                ForEach(Array(item.unit.blocks.enumerated()), id: \.offset) { _, block in
                                    BlockView(block: block)
                                }
                            }
                            .id(item.id)
                        }

                        pageTurn
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 28)
                } else {
                    ContentUnavailableView("Not in this book", systemImage: "book.closed")
                        .padding(.top, 80)
                }
            }
            .task(id: anchor) {
                // One beat before jumping. `task` runs as the view appears,
                // which is before the ScrollView has laid its content out,
                // and `scrollTo` on an id that has not been measured yet is
                // silently a no-op — which is exactly the shape of bug that
                // looks like the link not working at all.
                try? await Task.sleep(for: .milliseconds(120))
                open(at: anchor, with: proxy)
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(skin.ground)
        .pageTitle(page?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // iOS 27. A prayer book should not shove the previous page sideways
        // out of the way; it should dissolve into the next one.
        .navigationTransition(.crossFade)
        .toolbar {
            if drawn.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showArrange = true
                    } label: {
                        Label("Arrange", systemImage: isCustomised
                              ? "list.bullet.indent"
                              : "arrow.up.arrow.down")
                    }
                    .accessibilityLabel("Arrange this office")
                }
            }
        }
        .sheet(isPresented: $showArrange) {
            NavigationStack {
                ArrangeView(slug: slug, title: page?.title ?? "")
            }
            .skinned(skin)
        }
        .onAppear { settings.lastRead = slug }
    }

    /// Opens the page on one prayer rather than at its head.
    ///
    /// Matched against the drawn slot rather than the prayer, because an
    /// arrangement identifies its slots by UUID — the same prayer is allowed
    /// to appear twice — so the unit id is what the two have in common. A
    /// reader who has arranged the office lands on their first copy of it.
    ///
    /// No animation: the page should look as though it opened there. A scroll
    /// the reader did not ask for reads as the page moving under them.
    private func open(at anchor: String?, with proxy: ScrollViewProxy) {
        guard let anchor,
              let target = drawn.first(where: { $0.unit.id == anchor })?.id
        else { return }
        proxy.scrollTo(target, anchor: .top)
    }

    /// One quiet line, closed by default. DisclosureGroup rather than a custom
    /// control so VoiceOver announces the expanded state for free.
    private func contents(proxy: ScrollViewProxy) -> some View {
        DisclosureGroup(isExpanded: $showContents) {
            VStack(spacing: 0) {
                ForEach(drawn) { item in
                    Button {
                        withAnimation {
                            proxy.scrollTo(item.id, anchor: .top)
                            showContents = false
                        }
                    } label: {
                        Text(item.unit.title)
                            .font(Typeface.prayer(.callout))
                            .foregroundStyle(skin.dim)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 11)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
        } label: {
            MicroLabel(text: "Contents")
        }
        .tint(.secondary)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var pageTurn: some View {
        let (previous, next) = library.neighbours(of: slug)
        if previous != nil || next != nil {
            VStack(spacing: 0) {
                Divider().padding(.bottom, 20)
                HStack(spacing: 10) {
                    if let previous {
                        turn(previous, direction: .backward)
                    }
                    if let next {
                        turn(next, direction: .forward)
                    }
                }
            }
            .padding(.top, 34)
        }
    }

    enum Direction { case backward, forward }

    private func turn(_ section: BookSection, direction: Direction) -> some View {
        NavigationLink(value: section.slug) {
            HStack(spacing: 9) {
                if direction == .backward { Arrow(.backward) }
                VStack(alignment: direction == .backward ? .leading : .trailing, spacing: 1) {
                    MicroLabel(text: direction == .backward ? "Previous" : "Next")
                    Text(section.title)
                        .font(Typeface.display(.callout))
                        .lineLimit(1)
                }
                if direction == .forward { Arrow(.forward) }
            }
            .frame(maxWidth: .infinity,
                   alignment: direction == .backward ? .leading : .trailing)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            // Pills in Sanctuary, boxes in Terminal — the skin owns the shape.
            .pill()
        }
        .buttonStyle(.plain)
    }
}

/// The page-turn arrow. Drawn in Sanctuary; typed in Terminal, where a glyph
/// off the keyboard is the only kind of arrow there is.
private struct Arrow: View {
    let direction: ReadingView.Direction
    @Environment(\.skin) private var skin

    init(_ direction: ReadingView.Direction) { self.direction = direction }

    var body: some View {
        if skin.isTerminal {
            Text(direction == .backward ? "<" : ">")
                .font(Typeface.label(.footnote))
                .foregroundStyle(skin.accent)
        } else {
            Image(systemName: direction == .backward ? "chevron.left" : "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
    }
}
