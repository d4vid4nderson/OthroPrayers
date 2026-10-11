import SwiftUI

// Two designed systems, and the tokens that tell them apart.
//
// Sanctuary is the app as drawn: serif text on a near-black ground, one warm
// gold, Liquid Glass where the system will draw it. Terminal is the same book
// re-set as a console — monospaced throughout, two colours and an amber, rules
// where Sanctuary has cards and rectangles where it has capsules.
//
// Every view reads these tokens rather than naming a colour or a radius, which
// is what keeps the second skin from becoming a second app. A token only one
// of them defines is a token the other screen is about to get wrong.
//
// This file is compiled into the widget extension as well as the app, so it
// must not reach for `Settings`, `UIKit` or anything on the main actor. The
// palette is data; who is wearing it is the app's business.

extension Color {
    /// The single warm light source. Everything else on a Sanctuary screen
    /// recedes behind it.
    static let sanctuaryGold = Color(red: 0xD9 / 255, green: 0xB3 / 255, blue: 0x6C / 255)
    /// Ink on a gold fill.
    static let onGold = Color(red: 0x1A / 255, green: 0x15 / 255, blue: 0x08 / 255)
    /// The ground. Darker than the system's dark background on purpose: this is
    /// an app for before light and after it.
    static let sanctuaryGround = Color(red: 0x0C / 255, green: 0x0D / 255, blue: 0x10 / 255)
    static let sanctuarySurface = Color(red: 0x15 / 255, green: 0x17 / 255, blue: 0x1C / 255)
}

/// The whole of the Terminal type scale, in fixed sizes.
///
/// The app itself does not use these — `Typeface` goes through Dynamic Type,
/// because a prayer book that ignores the reader's text size is not finished.
/// A widget cannot: WidgetKit hands out a tile of a fixed number of points,
/// and a prayer set at the accessibility sizes would simply be clipped off the
/// bottom of it. So the tiles measure in points and the app measures in text
/// styles, and this enum is the part the tiles use.
enum TerminalType {
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// A tile's own headings — the prayer's name. Always uppercase, always
    /// tracked out.
    static let label = font(10, .medium)
    /// The prompt line and the footers under it.
    static let micro = font(9)
}

/// The palette and the shapes, as values.
struct Skin: Sendable {
    enum Kind: String, Codable, Sendable, CaseIterable, Identifiable {
        case sanctuary, terminal
        var id: String { rawValue }

        var title: String {
            switch self {
            case .sanctuary: "Sanctuary"
            case .terminal: "Terminal"
            }
        }

        var blurb: String {
            switch self {
            case .sanctuary: "Serif on a dark ground, lit with one gold."
            case .terminal: "The book as a console: monospaced, two colours, amber."
            }
        }
    }

    var kind: Kind
    /// The page itself.
    var ground: Color
    /// A raised row — a list, a card. In Terminal it is the ground again:
    /// nothing is raised on a console, it is ruled off.
    var surface: Color
    /// The one lit colour, and the only one either skin has.
    var accent: Color
    /// Ink on a fill of `accent`.
    var onAccent: Color
    /// Body text.
    var ink: Color
    /// Labels, rubrics, anything stepped back from the text.
    var dim: Color
    /// Every hairline, every stroke, every chart track.
    var faint: Color
    /// Corner radius for a panel. Zero in Terminal — a console has no round
    /// corners, and a 20pt radius is the single loudest thing that would say
    /// "app" on a screen trying to say "terminal".
    var corner: CGFloat
    /// Extra letter-spacing on the small-caps labels. Monospaced type is wide
    /// already, so Terminal tracks out *less* than Sanctuary, not more.
    var tracking: CGFloat

    var isTerminal: Bool { kind == .terminal }

    /// The accent as a frame rather than a fill. A full-strength border on
    /// every control turns a row of buttons into a row of blocks.
    var accentEdge: Color { accent.opacity(0.55) }

    /// Sanctuary: the app as it was drawn. One warm light source, and
    /// everything else receding behind it.
    static let sanctuary = Skin(
        kind: .sanctuary,
        ground: .sanctuaryGround,
        surface: .sanctuarySurface,
        accent: .sanctuaryGold,
        onAccent: .onGold,
        ink: .primary,
        dim: .secondary,
        faint: Color(white: 1).opacity(0.17),
        corner: 20,
        tracking: 1.6)

    /// Terminal: amber phosphor on black.
    ///
    /// Only the dark values exist, because the app is dark by construction —
    /// `preferredColorScheme(.dark)` in the app and `UIUserInterfaceStyle:
    /// Dark` in the Info.plist. #FFB000 on black is 11.5:1; the same amber on
    /// white would be 1.8:1, which is the reason a light Terminal would need
    /// its own burnt value rather than the same colour at a lower opacity.
    /// There is no light mode here to need one.
    static let terminal = Skin(
        kind: .terminal,
        ground: .black,
        surface: .black,
        accent: Color(red: 1.0, green: 0.690, blue: 0.0),
        onAccent: .black,
        ink: .white,
        dim: Color(white: 1).opacity(0.46),
        faint: Color(white: 1).opacity(0.16),
        corner: 0,
        tracking: 1.2)

    static func of(_ kind: Kind) -> Skin {
        kind == .terminal ? .terminal : .sanctuary
    }
}

extension EnvironmentValues {
    @Entry var skin: Skin = .sanctuary
}

extension View {
    /// Apply this to a screen *from its parent*, never inside the screen's own
    /// `body`.
    ///
    /// The value is injected below the view it is attached to, so a view that
    /// sets it on its own body still reads the default — Sanctuary — in its
    /// own `@Environment(\.skin)`. Child view structs get the right value and
    /// anything the view draws directly does not, which in Terminal means gold
    /// on black on a screen where everything else went amber.
    func skinned(_ skin: Skin) -> some View {
        environment(\.skin, skin)
            .tint(skin.accent)
            .background(skin.ground)
    }
}
