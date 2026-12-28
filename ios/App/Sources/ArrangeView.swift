import SwiftUI

/// Edit mode for an office.
///
/// Nothing here touches the published text. The reader is arranging references
/// to prayers, and "Restore printed order" throws the arrangement away.
struct ArrangeView: View {
    /// Colours and type, from the environment so this view is
    /// invalidated when they change. See Design.
    @Environment(\.design) var design
    private var palette: Palette { design.palette }
    let slug: String
    let title: String
    // The palette reads Settings.shared directly, which SwiftUI cannot see, so
    // a theme change would not redraw this screen without an observer. This is
    // the singleton rather than @EnvironmentObject because the view is
    // presented in a sheet, and a missing environment object is a crash rather
    // than a compile error — which CI would not catch.
    @ObservedObject private var settings = Settings.shared

    @EnvironmentObject private var library: Library
    @EnvironmentObject private var arrangements: Arrangements
    @Environment(\.dismiss) private var dismiss

    @State private var working: [ArrangedPrayer] = []
    @State private var showPalette = false
    @State private var loaded = false
    /// The card being sent, while Messages' own compose sheet is up.
    @State private var card: OrderCard?

    var body: some View {
        List {
            Section {
                ForEach(working) { prayer in
                    row(prayer)
                }
                .onMove { working.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { working.remove(atOffsets: $0) }
            } header: {
                Text("In this office")
            } footer: {
                Text(working.isEmpty
                     ? "This office is empty. Add a prayer to begin."
                     : "Drag to reorder, swipe to remove. The printed office is kept and can be restored at any time.")
            }

            Section {
                Button { showPalette = true } label: {
                    Label("Add a prayer", systemImage: "plus.circle")
                }
                // `working`, not the saved arrangement: what is sent is what
                // is on this screen, whether or not Done has been tapped.
                sendRow
                    .disabled(working.isEmpty)
                    .accessibilityIdentifier("order.send")
                if arrangements.isCustomised(slug) {
                    Button(role: .destructive) {
                        arrangements.reset(slug)
                        dismiss()
                    } label: {
                        Label("Restore printed order", systemImage: "arrow.uturn.backward")
                    }
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    arrangements.save(working, for: slug)
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .sheet(isPresented: $showPalette) {
            NavigationStack {
                PaletteView { unit in working.append(ArrangedPrayer(unit)) }
            }
        }
        .sheet(item: $card) { card in
            OrderCardComposer(card: card).ignoresSafeArea()
        }
        // An order accepted from someone else while this sheet is open. Left
        // up, it would hold the old list and Done would save it over the new
        // one; it would also be in the way of the page about to open.
        .onChange(of: arrangements.received) { dismiss() }
        .task {
            // Seed from the saved arrangement, or from the printed office the
            // first time the reader opens the editor.
            guard !loaded else { return }
            loaded = true
            working = arrangements.arrangement(for: slug)
                ?? library.units(of: slug).map(ArrangedPrayer.init)
        }
    }

    /// The order on this screen.
    private var order: SharedOrder {
        SharedOrder(page: slug, prayers: working.map {
            SharedOrder.Prayer(page: $0.page, heading: $0.heading)
        })
    }

    /// A card in Messages wherever one can be sent, and otherwise the share
    /// sheet with the bare link, so that the row always does something.
    @ViewBuilder
    private var sendRow: some View {
        let label = Label("Send this order", systemImage: "square.and.arrow.up")
        if let ready = OrderCard(order, title: title) {
            Button { card = ready } label: { label }
        } else {
            // As text rather than as a URL. A link sitting in a message as
            // plain text is what was seen to open the app on a real phone;
            // given a URL, Messages may make a preview card of it, and nobody
            // has tried tapping one. No `preview:` either: text given one
            // loses Copy from the share sheet.
            ShareLink(item: order.url.absoluteString) { label }
        }
    }

    @ViewBuilder
    private func row(_ prayer: ArrangedPrayer) -> some View {
        if let unit = library.unit(prayer) {
            VStack(alignment: .leading, spacing: 2) {
                Text(unit.title)
                    .font(Typeface.display(.body))
                if unit.pageSlug != slug, let from = library.page(unit.pageSlug)?.title {
                    Text(from)
                        .font(.caption)
                        .foregroundStyle(palette.inkSoft)
                }
            }
            .padding(.vertical, 2)
            // One element, not two: a prayer and the book it came from should
            // read as a single item to VoiceOver, and be a single drag target.
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("prayer.row")
        } else {
            // The content was regenerated and this heading is gone.
            Label("No longer in this edition", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(palette.inkSoft)
        }
    }
}

/// The prayers available to add: all of A Little Prayer Book, grouped by the
/// section each comes from.
struct PaletteView: View {
    /// Colours and type, from the environment so this view is
    /// invalidated when they change. See Design.
    @Environment(\.design) var design
    private var palette: Palette { design.palette }
    let onPick: (PrayerUnit) -> Void

    @EnvironmentObject private var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var groups: [(section: BookSection, units: [PrayerUnit])] {
        let all = library.palette()
        guard !search.isEmpty else { return all }
        return all.compactMap { group in
            let hits = group.units.filter {
                $0.title.localizedCaseInsensitiveContains(search)
            }
            return hits.isEmpty ? nil : (group.section, hits)
        }
    }

    var body: some View {
        List {
            ForEach(groups, id: \.section.id) { group in
                Section(group.section.title) {
                    ForEach(group.units) { unit in
                        Button {
                            onPick(unit)
                            dismiss()
                        } label: {
                            HStack {
                                Text(unit.title)
                                    .font(Typeface.display(.body))
                                    .foregroundStyle(palette.ink)
                                Spacer(minLength: 8)
                                Image(systemName: "plus")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Search prayers")
        .navigationTitle("Add a prayer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }
}
