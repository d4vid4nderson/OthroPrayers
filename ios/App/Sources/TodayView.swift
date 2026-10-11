import SwiftUI

/// The office due now, and the rest of the day behind it.
///
/// The one lit object on the screen is the hour you are meant to pray. The hour
/// is recomputed when the app returns to the foreground, so leaving it open
/// overnight does not leave Compline showing at breakfast.
struct TodayView: View {
    @EnvironmentObject private var library: Library
    @Environment(\.scenePhase) private var phase
    @Environment(\.skin) private var skin
    @State private var now = Date.now

    private var current: Hour { library.currentHour(at: now) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if skin.isTerminal {
                    // Terminal has no navigation title, so this line is the
                    // masthead: what the book is, and what day it is reading.
                    PromptLine(text: "Western Rite")
                        .padding(.bottom, 8)
                    MicroLabel(text: now.formatted(.dateTime.weekday(.wide)
                        .day().month(.wide)))
                    .padding(.bottom, 14)
                } else {
                    MicroLabel(text: now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .padding(.bottom, 6)
                }

                NavigationLink(value: current.slug) {
                    HeroCard(hour: current)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 26)

                MicroLabel(text: "The rest of the day")
                    .padding(.bottom, 10)
                HourList(hours: library.remainingHours(at: now))

                MicroLabel(text: "Books")
                    .padding(.top, 28)
                    .padding(.bottom, 10)
                BookList()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(skin.ground)
        .rootTitle("Western Rite")
        .navigationDestination(for: String.self) { ReadingView(slug: $0) }
        .onChange(of: phase) { _, new in if new == .active { now = .now } }
    }
}

/// The lit card. Its glow is the only thing on the screen competing for
/// attention, which is the whole point — and the two skins reach that end by
/// opposite means. Sanctuary lights it: tinted glass with a warm shadow under
/// it. Terminal cannot light anything, so it does the console equivalent and
/// gives this one block the only amber on the screen.
private struct HeroCard: View {
    let hour: Hour
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Now · \(hour.when)")
                .font(Typeface.label(.caption2))
                .tracking(skin.tracking)
                .foregroundStyle(skin.accent)
                .textCase(.uppercase)
            Text(hour.title)
                .font(Typeface.display(.title))
                .foregroundStyle(skin.ink)
            Text(hour.blurb)
                .font(Typeface.prayer(.callout).italic())
                .foregroundStyle(skin.dim)
                .fixedSize(horizontal: false, vertical: true)
            ActionButton(title: "Begin")
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .modifier(HeroSurface())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(hour.title), due now, \(hour.when)")
        .accessibilityHint("Opens the office")
    }
}

/// What the hero sits on.
private struct HeroSurface: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.isTerminal {
            // No glass and no glow: a console has one plane, and the frame is
            // what says "this block, not the rest of the screen".
            content.overlay(Rectangle().stroke(skin.faint, lineWidth: 1))
        } else {
            // Liquid Glass, tinted with the one warm light in the palette. The
            // system draws the specular edge, the blur and the motion. The
            // hand-drawn gold hairline that used to sit here is gone on
            // purpose: it fought the material's own edge rather than
            // reinforcing it.
            content
                .glassEffect(.regular.tint(skin.accent.opacity(0.18)),
                             in: .rect(cornerRadius: skin.corner))
                .shadow(color: skin.accent.opacity(0.10), radius: 22)
        }
    }
}

private struct HourList: View {
    let hours: [Hour]
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(spacing: 0) {
            ForEach(hours) { hour in
                NavigationLink(value: hour.slug) {
                    HStack(spacing: 14) {
                        bullet
                        Text(hour.title).font(Typeface.display(.title3))
                        Spacer(minLength: 12)
                        MicroLabel(text: hour.when)
                    }
                    .padding(.vertical, 15)
                    .padding(.horizontal, skin.isTerminal ? 2 : 18)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                if hour.id != hours.last?.id {
                    Divider().padding(.leading, skin.isTerminal ? 0 : 18)
                }
            }
        }
        .panel()
    }

    /// A dot in Sanctuary; in Terminal, the squared-off version of it, because
    /// there is not a curve anywhere else on that screen.
    @ViewBuilder
    private var bullet: some View {
        if skin.isTerminal {
            Rectangle().fill(skin.faint).frame(width: 6, height: 6)
        } else {
            Circle().fill(.tertiary).frame(width: 7, height: 7)
        }
    }
}

private struct BookList: View {
    @EnvironmentObject private var library: Library
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(spacing: 0) {
            ForEach(library.books) { book in
                NavigationLink { BookView(book: book) } label: {
                    row(title: book.title,
                        detail: "\(book.sections.count) sections",
                        symbol: book.slug == "prayerbook" ? "book.closed" : "book.pages")
                }
                .buttonStyle(.plain)
                Divider().padding(.leading, indent)
            }
            ForEach(Array(library.extras.enumerated()), id: \.element.id) { i, extra in
                NavigationLink(value: extra.slug) {
                    row(title: extra.title, detail: extra.blurb, symbol: "cross")
                }
                .buttonStyle(.plain)
                if i < library.extras.count - 1 { Divider().padding(.leading, indent) }
            }
        }
        .panel()
    }

    /// Dividers start under the title in Sanctuary, where the icon tile is the
    /// left margin. Terminal has no tile, so they run the full width.
    private var indent: CGFloat { skin.isTerminal ? 0 : 70 }

    private func row(title: String, detail: String, symbol: String) -> some View {
        HStack(spacing: 15) {
            if !skin.isTerminal {
                Image(systemName: symbol)
                    .font(.system(size: 18))
                    .foregroundStyle(skin.accent)
                    .frame(width: 38, height: 38)
                    .background(skin.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(skin.accent.opacity(0.18), lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typeface.display(.title3))
                Text(detail).font(Typeface.label(.caption)).foregroundStyle(skin.dim)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            // A chevron is a drawn arrow; a console types one.
            if skin.isTerminal {
                Text(">").font(Typeface.label(.footnote)).foregroundStyle(skin.accent)
            } else {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, skin.isTerminal ? 2 : 18)
        .contentShape(.rect)
    }
}
