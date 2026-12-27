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
    /// What a *tile* sits on, which is not always `ground`.
    ///
    /// iOS draws a specular rim along the top and bottom edge of every home
    /// screen widget — roughly a third of white, composited over whatever the
    /// tile painted underneath it — and nothing turns it off: the only API for
    /// it, `widgetTexture`, is visionOS only. Against pure black that rim is a
    /// lit outline floating in a void, which is what makes a tile look peeled
    /// off the wallpaper rather than set on it. Lifting the surface barely
    /// moves the rim itself but drops the ratio the eye is actually reading
    /// from infinite to about seven, and the rim becomes the edge of a card.
    /// Sanctuary's ground already sits at that luminance; Terminal's is black,
    /// so on a tile it lifts to the value the other terminal widgets on this
    /// home screen use.
    var tileGround: Color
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
        tileGround: .sanctuaryGround,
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
        // #0E0E0E, and the same #0E0E0E the weather and calendar tiles are
        // painted with. Two terminal widgets stacked on one home screen have
        // to be the same black or the newer one reads as a rendering fault.
        tileGround: Color(white: 0.055),
        surface: .black,
        accent: Color(red: 1.0, green: 0.690, blue: 0.0),
        onAccent: .black,
        ink: .white,
        dim: Color(white: 1).opacity(0.46),
        faint: Color(white: 1).opacity(0.16),
        corner: 0,
        tracking: 1.2)

    /// Terminal, inverted.
    ///
    /// Only the tiles ever wear this. The app pins itself dark in its
    /// Info.plist and stays there — a prayer book is a room of its own, and
    /// one opened before light and after it is not improved by going white at
    /// noon. A tile is the opposite case: it sits on somebody's home screen
    /// among everybody else's tiles, and the other terminal tiles up there —
    /// the weather, the calendar — invert with the system. A black card in a
    /// row of white ones is not a tile that kept its nerve, it is a tile that
    /// failed to load.
    ///
    /// The values are `TerminalPalette.light`'s, to the component. The amber
    /// is the one thing that cannot simply carry over: #FFB000 on white is
    /// 1.8:1, so light mode gets its own burnt value rather than the same
    /// colour at a different opacity.
    static let terminalLight = Skin(
        kind: .terminal,
        ground: .white,
        tileGround: .white,
        surface: .white,
        accent: Color(red: 0.659, green: 0.361, blue: 0.0),
        onAccent: .white,
        ink: .black,
        dim: Color(white: 0).opacity(0.46),
        faint: Color(white: 0).opacity(0.16),
        corner: 0,
        tracking: 1.2)

    /// The skin for a kind, in an appearance.
    ///
    /// Dark unless asked otherwise, because the app is dark by construction
    /// and only the tiles have a scheme worth reading. Sanctuary has no light
    /// value at all and is not missing one: gold on near-black is the whole
    /// design, and the inverse of it would be a different design system
    /// rather than the same one in another colourway.
    static func of(_ kind: Kind, in scheme: ColorScheme = .dark) -> Skin {
        switch (kind, scheme) {
        case (.terminal, .light): .terminalLight
        case (.terminal, _): .terminal
        default: .sanctuary
        }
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

// MARK: - Across the two processes

/// Which skin the book is wearing, somewhere both processes can see it.
///
/// `Settings` is the app's own preference and a widget extension cannot read
/// it: a tile runs in its own process, with its own container, and
/// `UserDefaults.standard` there is a different file. The one value the tiles
/// need crosses on an App Group — written by the app whenever it changes, read
/// by a tile when it draws.
///
/// Nothing else crosses. The tiles load the book from the bundle, which both
/// targets already share, and a tile that needed to be told about the reader's
/// arrangements or their last page would be a tile doing the app's job.
enum SkinStore {
    /// Declared in both targets' entitlements, and provisioned by automatic
    /// signing. If it ever failed to provision, `UserDefaults(suiteName:)`
    /// hands back a store nobody can read — and the tiles would quietly draw
    /// Sanctuary, which is the right way round for a failure nobody sees.
    static let group = "group.com.orthoprayers.western"

    private static let key = "skin"
    private static var shared: UserDefaults? { UserDefaults(suiteName: group) }

    /// Sanctuary until the app says otherwise, which is also what a reader who
    /// has never opened Settings is looking at.
    ///
    /// The kind, not the palette: which of the two the book is wearing is the
    /// app's business, and which appearance to wear it in is the tile's.
    static var kind: Skin.Kind {
        shared?.string(forKey: key).flatMap(Skin.Kind.init) ?? .sanctuary
    }

    /// Returns whether this moved anything, so the caller can decide whether
    /// the tiles are worth waking. WidgetKit's reload budget is finite and a
    /// reload on every launch would spend it on a skin that had not changed.
    @discardableResult
    static func write(_ kind: Skin.Kind) -> Bool {
        guard let shared, shared.string(forKey: key) != kind.rawValue else { return false }
        shared.set(kind.rawValue, forKey: key)
        return true
    }
}
