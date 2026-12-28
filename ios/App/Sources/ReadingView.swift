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
    /// Colours and type, from the environment so this view is
    /// invalidated when they change. See Design.
    @Environment(\.design) var design
    private var palette: Palette { design.palette }
    let slug: String
    /// A `PrayerUnit.id` to open at, for a reader who arrived from a tile
    /// quoting one prayer on a page that prints a dozen.
    var anchor: String?
    @EnvironmentObject private var library: Library
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var arrangements: Arrangements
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
                        masthead(page)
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

                        // after the prayers, whatever the office is reordered
                        // into: a credit belongs to the page, not to a prayer
                        ForEach(library.colophon(of: slug), id: \.stableID) { block in
                            BlockView(block: block)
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
                // One beat before jumping: `task` runs before the ScrollView
                // has laid its content out, and `scrollTo` on an id that has
                // not been measured yet is silently a no-op.
                try? await Task.sleep(for: .milliseconds(120))
                open(at: anchor, with: proxy)
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(palette.ground)
        .navigationTitle(page?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        // A prayer book should not shove the previous page sideways out of the
        // way; it should dissolve into the next one. That is
        // `.navigationTransition(.crossFade)`, and it is iOS 27 only — the
        // symbol does not exist in the iOS 26 SDK, so an #available gate
        // cannot bring it back: the compiler needs it to exist to compile the
        // gate at all. Restore the line when the build runs on Xcode 27.
        .toolbar {
            // Customised counts too: an order of a single prayer, which someone
            // else can send, would otherwise hide the only way back to the
            // printed office.
            if drawn.count > 1 || isCustomised {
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
        }
        .onAppear { settings.lastRead = slug }
    }

    /// Opens the page on one prayer rather than at its head.
    ///
    /// Matched on the unit rather than the drawn slot, because an arrangement
    /// identifies its slots by UUID. A reader who has arranged the office
    /// lands on their first copy of it. No animation: the page should look as
    /// though it opened there.
    private func open(at anchor: String?, with proxy: ScrollViewProxy) {
        guard let anchor,
              let target = drawn.first(where: { $0.unit.id == anchor })?.id
        else { return }
        proxy.scrollTo(target, anchor: .top)
    }

    private func masthead(_ page: Page) -> some View {
        VStack(spacing: 10) {
            Text(page.title)
                .font(Typeface.display(.largeTitle))
                .multilineTextAlignment(.center)
            AccentRule().padding(.top, 8)
            if isCustomised {
                MicroLabel(text: "Your arrangement")
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
        .padding(.bottom, 20)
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
                            .foregroundStyle(palette.inkSoft)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 11)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    ThemedRule()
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
                ThemedRule().padding(.bottom, 20)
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

    private enum Direction { case backward, forward }

    private func turn(_ section: BookSection, direction: Direction) -> some View {
        NavigationLink(value: Route.page(section.slug)) {
            HStack(spacing: 9) {
                if direction == .backward {
                    Image(systemName: "chevron.left").font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.inkFaint)
                }
                VStack(alignment: direction == .backward ? .leading : .trailing, spacing: 1) {
                    MicroLabel(text: direction == .backward ? "Previous" : "Next")
                    Text(section.title)
                        .font(Typeface.display(.callout))
                        .lineLimit(1)
                }
                if direction == .forward {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        .foregroundStyle(palette.inkFaint)
                }
            }
            .frame(maxWidth: .infinity,
                   alignment: direction == .backward ? .leading : .trailing)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            // pills, never squares
            .background(palette.surface, in: Capsule())
            .overlay(Capsule().stroke(palette.hairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
