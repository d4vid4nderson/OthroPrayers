import SwiftUI
import UIKit

// Sanctuary, natively — and Terminal beside it.
//
// The deliberate choice in Sanctuary is to use stock SwiftUI components —
// TabView, NavigationStack, .toolbar, Form — rather than hand-painting
// surfaces. On iOS 26 and later the system gives those components Liquid Glass
// for free, and gets the specular highlights, blur and motion right in ways a
// hand-rolled material cannot. What the app supplies is the palette, the type
// and the restraint; the material is Apple's.
//
// Terminal is the argument from the other side: a console has no material at
// all, so where Sanctuary asks the system for glass, Terminal asks it for
// nothing and draws a rule. The primitives below are the seam between the two.
// A view that reaches for `Color.sanctuaryGold` or `RoundedRectangle` directly
// has stepped around that seam and will be wrong in one of the two skins.

/// How prayer text is set. Serif for anything you read at length — New York,
/// which carries Dynamic Type properly — and the system face for UI. In
/// Terminal, every one of them is monospaced instead.
///
/// Every size below is a *semantic* text style, never a point size, so the
/// whole app follows the reader's Dynamic Type setting in both skins. That is
/// the real accessibility win over the web version, where the text size
/// control was a bespoke three-step thing that nothing else on the phone knew
/// about — and it is why the skin changes the *design* of the face and never
/// its size.
@MainActor
enum Typeface {
    /// The dyslexic face wins over the skin wherever both apply. One of them
    /// is a preference about how the book should look and the other is about
    /// whether this reader can read it, and those do not rank equally.
    private static var dyslexic: String? {
        Settings.shared.dyslexicFont ? OpenDyslexic.familyName : nil
    }

    private static var design: Font.Design {
        Settings.shared.skin == .terminal ? .monospaced : .serif
    }

    static func prayer(_ style: Font.TextStyle = .body) -> Font {
        if let name = dyslexic {
            return .custom(name, size: UIFont.preferredFont(forTextStyle: style.uiStyle).pointSize,
                           relativeTo: style)
        }
        return .system(style, design: design)
    }

    static func display(_ style: Font.TextStyle = .largeTitle) -> Font {
        if let name = dyslexic {
            return .custom(name, size: UIFont.preferredFont(forTextStyle: style.uiStyle).pointSize,
                           relativeTo: style)
        }
        // Semibold serif is a title; semibold monospace is a shout. Terminal
        // gets medium and leans on tracking and case for its hierarchy, the
        // way a console does.
        return .system(style, design: design)
            .weight(Settings.shared.skin == .terminal ? .medium : .semibold)
    }

    /// Small caps labels — "On rising", "The Lord's Prayer".
    static func label(_ style: Font.TextStyle = .caption) -> Font {
        .system(style, design: Settings.shared.skin == .terminal ? .monospaced : .default)
            .weight(.semibold)
    }
}

extension Font.TextStyle {
    var uiStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

/// OpenDyslexic is bundled rather than relied upon: iOS has no system
/// equivalent, and the reader this app was built for needs it.
enum OpenDyslexic {
    static let familyName: String? = {
        UIFont.familyNames.first { $0.localizedCaseInsensitiveContains("dyslexic") }
    }()
}

// MARK: - Marks

/// A label set in small caps with wide tracking — the app's quiet voice.
struct MicroLabel: View {
    let text: String
    @Environment(\.skin) private var skin

    var body: some View {
        Text(text.uppercased())
            .font(Typeface.label(.caption2))
            .tracking(skin.tracking)
            .foregroundStyle(skin.dim)
    }
}

/// The short gold rule that sits under a page title and does the work the
/// printed ornament used to. Square-ended in Terminal, where there are no
/// capsules.
struct GoldRule: View {
    var width: CGFloat = 28
    @Environment(\.skin) private var skin

    var body: some View {
        Group {
            if skin.isTerminal {
                Rectangle().fill(skin.accent)
            } else {
                Capsule().fill(skin.accent)
            }
        }
        .frame(width: width, height: 1.5)
        .accessibilityHidden(true)
    }
}

/// A full-width hairline.
///
/// Drawn rather than typed. A row of "─" characters never quite reaches the
/// margins, and it reflows into a ragged second line at the larger Dynamic
/// Type sizes; a rectangle does neither.
struct Rule: View {
    @Environment(\.skin) private var skin
    var body: some View { Rectangle().fill(skin.faint).frame(height: 1) }
}

/// `> MORNING PRAYER ──────────────▮`
///
/// The line Terminal wears where Sanctuary sets a centred masthead. It is the
/// one piece of chrome that says, without a word of explanation, that the book
/// is being read at a prompt.
struct PromptLine: View {
    let text: String
    @Environment(\.skin) private var skin

    var body: some View {
        HStack(spacing: 6) {
            Text(">").foregroundStyle(skin.accent)
            Text(text.uppercased())
                .lineLimit(1)
                .truncationMode(.tail)
                // The name takes the width it needs and the rule gets the
                // rest. Without this the two split the line evenly and an
                // ordinary title ends up as "MORNING PR...".
                .layoutPriority(1)
            Rectangle()
                .fill(skin.faint)
                .frame(minWidth: 4, maxWidth: .infinity)
                .frame(height: 1)
            BlockCursor()
        }
        .font(Typeface.label(.caption2))
        .tracking(skin.tracking)
        // The chevron, the rule and the cursor are ornament. Combined without
        // a label of its own this reads out as "greater than, Western Rite",
        // which is the prompt describing itself rather than the page.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("prompt.line")
        .accessibilityAddTraits(.isHeader)
    }
}

/// The one thing on a Terminal screen that moves.
struct BlockCursor: View {
    @Environment(\.skin) private var skin
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = true

    var body: some View {
        Rectangle()
            .fill(skin.accent)
            .frame(width: 5, height: 10)
            .opacity(lit ? 1 : 0)
            .task {
                guard !reduceMotion else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(620))
                    if Task.isCancelled { break }
                    lit.toggle()
                }
            }
            .accessibilityHidden(true)
    }
}

/// The head of a page: its title, a rule, and whatever stands under it.
///
/// Sanctuary centres the title the way the printed book does. Terminal cannot:
/// centred text has no left edge, and the left edge is the whole alignment
/// argument of a console. So the same two strings are set as a prompt and a
/// line of output beneath it.
struct Masthead: View {
    let title: String
    var note: String?
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.isTerminal {
            VStack(alignment: .leading, spacing: 10) {
                PromptLine(text: title)
                Text(title)
                    .font(Typeface.display(.title))
                    .foregroundStyle(skin.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let note { MicroLabel(text: note) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .padding(.bottom, 18)
        } else {
            VStack(spacing: 10) {
                Text(title)
                    .font(Typeface.display(.largeTitle))
                    .multilineTextAlignment(.center)
                GoldRule().padding(.top, 8)
                if let note { MicroLabel(text: note).padding(.top, 6) }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
            .padding(.bottom, 20)
        }
    }
}

// MARK: - Controls

/// The app's one affirmative button: gold and filled in Sanctuary, `[BEGIN]`
/// in Terminal.
///
/// There is no fill in the Terminal palette — a filled block of amber on a
/// black screen is the loudest thing two colours can do, and it is reserved
/// for nothing at all. So the button becomes what every control in a console
/// is: a word you can type, inside a frame.
struct ActionButton: View {
    let title: String
    var symbol: String = "chevron.right"
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.isTerminal {
            Text("[\(title.uppercased())]")
                .font(Typeface.label(.footnote))
                .tracking(skin.tracking)
                .foregroundStyle(skin.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .overlay(Rectangle().stroke(skin.accentEdge, lineWidth: 1))
                .accessibilityLabel(title)
        } else {
            Label(title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(skin.onAccent)
                .padding(.horizontal, 17)
                .padding(.vertical, 10)
                .background(skin.accent, in: Capsule())
        }
    }
}

// MARK: - Surfaces

extension View {
    /// The one shape a list of rows sits on.
    ///
    /// Sanctuary raises it: a filled, rounded card with a hairline around it.
    /// Terminal rules it off instead — a console does not raise anything, it
    /// draws a line above the table and a line below it.
    func panel() -> some View { modifier(Panel()) }

    /// The shape of a small standalone control — the page turn at the foot of
    /// a prayer. Pills in Sanctuary, boxes in Terminal.
    func pill() -> some View { modifier(Pill()) }
}

private struct Panel: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.isTerminal {
            VStack(spacing: 0) {
                Rule()
                content
                Rule()
            }
        } else {
            content
                .background(skin.surface, in: RoundedRectangle(cornerRadius: skin.corner))
                .overlay(RoundedRectangle(cornerRadius: skin.corner)
                    .stroke(skin.faint, lineWidth: 1))
        }
    }
}

private struct Pill: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.isTerminal {
            content
                .overlay(Rectangle().stroke(skin.faint, lineWidth: 1))
                .contentShape(Rectangle())
        } else {
            content
                .background(skin.surface, in: Capsule())
                .overlay(Capsule().stroke(skin.faint, lineWidth: 1))
                .contentShape(Capsule())
        }
    }
}

extension View {
    /// A `List` or a `Form`, flattened for Terminal.
    ///
    /// The inset grouped list is the most recognisable thing iOS draws:
    /// rounded cards on a soft grey ground, a tinted separator under every
    /// row. None of that survives a console. The rows themselves stay — they
    /// are still the system's, so edit mode, the drag handles and
    /// swipe-to-delete all keep working — but the ground goes black and the
    /// separators drop to the one hairline this palette has.
    func consoleList() -> some View { modifier(ConsoleList()) }

    /// One row of such a list.
    ///
    /// Separate from `consoleList()` because `listRowBackground` has to be set
    /// on the rows: applied to the `List` itself it is silently dropped, and
    /// the inset grey cards stay exactly where they were on a black screen.
    func consoleRow() -> some View { modifier(ConsoleRow()) }
}

private struct ConsoleRow: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content.listRowBackground(skin.isTerminal ? skin.ground : nil)
    }
}

private struct ConsoleList: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.isTerminal {
            content
                .scrollContentBackground(.hidden)
                .background(skin.ground)
                .listRowSeparatorTint(skin.faint)
                .listSectionSeparatorTint(skin.faint)
        } else {
            content
        }
    }
}

extension View {
    /// The page's title, as the navigation bar should carry it.
    ///
    /// Sanctuary hands it to the system and gets the large serif masthead,
    /// the scroll-edge collapse and the morph into the inline title for free.
    /// Terminal cannot use any of that: the title would be set in the
    /// system's own face, which is the one face this skin does not have, and
    /// it would sit directly above the prompt line that is already the
    /// masthead. So the bar gives up its title and keeps its back button,
    /// which is the half of it a reader needs.
    func pageTitle(_ title: String) -> some View { modifier(PageTitle(title: title)) }

    /// The same, for a screen at the root of its own stack — where there is
    /// nothing to go back to, so in Terminal the bar goes entirely.
    func rootTitle(_ title: String) -> some View { modifier(RootTitle(title: title)) }
}

// Both of these change the *value* passed to one modifier rather than
// branching on which modifiers are applied at all. Applied conditionally,
// `toolbarVisibility` does not reliably undo itself: switching to Terminal
// hid the navigation bar and switching back left it hidden until the next
// launch, because taking the modifier away is not the same as asking for
// `.visible`. The same caution applies to the title display mode.

private struct PageTitle: ViewModifier {
    let title: String
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content
            .navigationTitle(skin.isTerminal ? "" : title)
            .navigationBarTitleDisplayMode(skin.isTerminal ? .inline : .automatic)
    }
}

private struct RootTitle: ViewModifier {
    let title: String
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content
            .navigationTitle(skin.isTerminal ? "" : title)
            .toolbarVisibility(skin.isTerminal ? .hidden : .visible, for: .navigationBar)
    }
}

// MARK: - Console rows
//
// The parts a Terminal screen is built from where the system's own list is
// not usable: an inset grouped list draws rounded cards on a grey ground and
// a tinted separator under every row, and `consoleList()` can flatten some of
// that but not the shape of it. These are what a screen builds instead.

/// `READING ─────────────────────` — a label with the rule running out of it
/// to the right margin.
struct SectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 10) {
            MicroLabel(text: title)
            Rule()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isHeader)
    }
}

/// `TEXT SIZE         Follows your phone` — the readout line.
struct ReadoutRow: View {
    let label: String
    let value: String
    @Environment(\.skin) private var skin

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label.uppercased())
                .font(Typeface.label(.footnote))
                .tracking(skin.tracking)
                .foregroundStyle(skin.dim)
            Spacer(minLength: 8)
            Text(value)
                .font(Typeface.prayer(.subheadline))
                .foregroundStyle(skin.ink)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }
}

/// `REMIND ME AT EACH HOUR        on [OFF]` — a switch, as two words you tap.
///
/// Not a `Toggle`. The system switch is a filled capsule, and this palette has
/// neither a fill nor a capsule in it; tinting one amber makes the loudest
/// object on the screen out of the quietest setting on it. The state is in the
/// brackets, which is where a console has always put it.
struct SwitchRow: View {
    let label: String
    @Binding var isOn: Bool
    @Environment(\.skin) private var skin

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label.uppercased())
                .font(Typeface.label(.footnote))
                .tracking(skin.tracking)
                .foregroundStyle(skin.dim)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            HStack(spacing: 10) {
                word("ON", when: true)
                word("OFF", when: false)
            }
        }
        .padding(.vertical, 9)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isOn.toggle() }
    }

    private func word(_ title: String, when state: Bool) -> some View {
        let active = isOn == state
        return Button { isOn = state } label: {
            Text(active ? "[\(title)]" : " \(title) ")
                .font(Typeface.label(.footnote))
                .foregroundStyle(active ? skin.accent : skin.dim)
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }
}

/// The small print under a section — the footer a `Form` would have drawn.
struct Note: View {
    let text: String
    @Environment(\.skin) private var skin

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(Typeface.label(.caption))
            .foregroundStyle(skin.dim)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
    }
}
