import SwiftUI

/// A book's contents: numerals and hairlines, no boxes.
struct BookView: View {
    let book: Book
    @EnvironmentObject private var library: Library
    @Environment(\.skin) private var skin

    private static let numerals = ["I", "II", "III", "IV", "V", "VI", "VII",
                                   "VIII", "IX", "X", "XI", "XII"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if skin.isTerminal {
                    PromptLine(text: book.title).padding(.top, 10).padding(.bottom, 16)
                }
                if let summary = library.page(book.slug)?.summary, !summary.isEmpty {
                    Text(summary)
                        .font(Typeface.prayer(.callout).italic())
                        .foregroundStyle(skin.dim)
                        .padding(.top, 6)
                        .padding(.bottom, 22)
                }
                ForEach(Array(book.sections.enumerated()), id: \.element.id) { i, section in
                    NavigationLink(value: section.slug) {
                        HStack(alignment: .firstTextBaseline, spacing: 15) {
                            Text(numeral(i))
                                .font(Typeface.display(.callout))
                                .foregroundStyle(skin.isTerminal ? skin.faint : skin.dim.opacity(0.6))
                                .frame(width: 26, alignment: .leading)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(section.title).font(Typeface.display(.title3))
                                if !section.blurb.isEmpty {
                                    Text(section.blurb)
                                        .font(Typeface.label(.caption))
                                        .foregroundStyle(skin.dim)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 16)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(skin.ground)
        .pageTitle(book.title)
        .navigationDestination(for: String.self) { ReadingView(slug: $0) }
    }

    /// Roman in Sanctuary, because that is how the books themselves number
    /// their parts. Terminal counts in the only numerals a machine has, zero
    /// padded so the column stays a column.
    private func numeral(_ i: Int) -> String {
        skin.isTerminal
            ? String(format: "%02d", i + 1)
            : (Self.numerals[safe: i] ?? "\(i + 1)")
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
