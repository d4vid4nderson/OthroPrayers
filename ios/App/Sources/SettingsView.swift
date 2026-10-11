import SwiftUI
import UserNotifications

/// Few controls, on purpose.
///
/// Text size is gone: the app follows the phone's own Dynamic Type setting, so
/// there is no bespoke three-step control that nothing else on the device knows
/// about. The accent palettes and background temperature the web version
/// carried are gone too — a designed system cannot honour them.
///
/// What replaced them is not a palette but a choice between two finished
/// systems. Each one owns its type, its colour and its shapes all the way
/// down, and neither can be half-applied, which is the whole difference
/// between a theme and a colour picker.
///
/// It is also why this screen is drawn twice. Sanctuary uses `Form`, and gets
/// the grouped insets, the footers and the switches from the system. Terminal
/// cannot: the inset grouped list is the most recognisable thing iOS draws,
/// and a console that kept its rounded cards and its green switches would be
/// a console in name only — on the one screen whose whole job is to show what
/// the theme looks like.
struct SettingsView: View {
    @EnvironmentObject private var settings: Settings
    @Environment(\.skin) private var skin

    var body: some View {
        Group {
            if skin.isTerminal { console } else { form }
        }
        .rootTitle("Settings")
        .onChange(of: settings.hourReminders) { _, on in
            Task { await Reminders.apply(enabled: on, hours: Library.shared.hours) }
        }
    }

    // MARK: - Sanctuary

    private var form: some View {
        Form {
            Section {
                ForEach(Skin.Kind.allCases) { kind in
                    Button { settings.skin = kind } label: { skinRow(kind) }
                        .buttonStyle(.plain)
                }
            } header: {
                Text("Theme")
            } footer: {
                Text(Copy.theme)
            }

            Section {
                Toggle("Dyslexia-friendly text", isOn: $settings.dyslexicFont)
                LabeledContent("Text size") {
                    Text(Copy.textSize).foregroundStyle(.secondary)
                }
            } header: {
                Text("Reading")
            } footer: {
                Text(Copy.reading)
            }

            Section {
                Toggle("Remind me at each hour", isOn: $settings.hourReminders)
            } header: {
                Text("The hours")
            } footer: {
                Text(Copy.hours)
            }

            Section {
                LabeledContent("Version", value: Self.version)
            } footer: {
                Text(Copy.about)
            }
        }
    }

    // MARK: - Terminal

    private var console: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                section("Theme", note: Copy.theme) {
                    VStack(spacing: 0) {
                        ForEach(Array(Skin.Kind.allCases.enumerated()), id: \.element.id) { i, kind in
                            Button { settings.skin = kind } label: {
                                skinRow(kind)
                                    .padding(.vertical, 11)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            if i < Skin.Kind.allCases.count - 1 { Rule() }
                        }
                    }
                }

                section("Reading", note: Copy.reading) {
                    SwitchRow(label: "Dyslexia-friendly text", isOn: $settings.dyslexicFont)
                    ReadoutRow(label: "Text size", value: Copy.textSize)
                }

                section("The hours", note: Copy.hours) {
                    SwitchRow(label: "Remind me at each hour", isOn: $settings.hourReminders)
                }

                section("About", note: Copy.about) {
                    ReadoutRow(label: "Version", value: Self.version)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .background(skin.ground)
        .safeAreaInset(edge: .top) {
            // Terminal gives up the navigation title, so the screen carries
            // its own head. Pinned above the scroll rather than set as its
            // first row: a prompt line that scrolled away would be a masthead,
            // and this one is a header.
            PromptLine(text: "Settings")
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
                .background(skin.ground)
        }
    }

    private func section<Content: View>(_ title: String, note: String,
                                        @ViewBuilder rows: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(title).padding(.bottom, 4)
            rows()
            Note(note)
        }
    }

    // MARK: - Shared

    /// One theme, with what it is written under it.
    ///
    /// A `Picker` would have been fewer lines and is the wrong control: the
    /// two options are not two values of one setting, they are two designs,
    /// and a segmented pill cannot say what either of them looks like.
    private func skinRow(_ kind: Skin.Kind) -> some View {
        let chosen = settings.skin == kind
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title)
                    .font(Typeface.display(.body))
                    .foregroundStyle(skin.ink)
                Text(kind.blurb)
                    .font(Typeface.label(.caption))
                    .foregroundStyle(skin.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            mark(chosen)
        }
        .padding(.vertical, skin.isTerminal ? 0 : 3)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("skin.\(kind.rawValue)")
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }

    /// A tick in Sanctuary. In Terminal, the way a console has always marked a
    /// selected row: in the brackets, with an asterisk in them.
    @ViewBuilder
    private func mark(_ chosen: Bool) -> some View {
        if skin.isTerminal {
            Text(chosen ? "[*]" : "[ ]")
                .font(Typeface.label(.footnote))
                // The empty pair is a control, not a rule: at `faint` it is
                // invisible, and an unselectable-looking option is worse than
                // a slightly loud one.
                .foregroundStyle(chosen ? skin.accent : skin.dim)
                .fixedSize()
        } else if chosen {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(skin.accent)
        }
    }

    private static var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(v) (\(b))"
    }

    /// Written once, set twice. Two screens drawing the same settings is a
    /// reasonable amount of duplication; two screens disagreeing about what a
    /// setting does is not.
    private enum Copy {
        static let textSize = "Follows your phone"
        static let theme =
            "Terminal re-sets the whole book as a console: monospaced throughout, "
            + "black, and amber for whatever you can touch. The home screen icon "
            + "follows the theme — the widgets are Terminal either way."
        static let reading =
            "Text size, bold text and contrast all follow iOS. Change them in "
            + "Settings › Display & Brightness, or Accessibility. The dyslexic "
            + "face overrides the theme's own."
        static let hours =
            "A quiet notification when each office falls due. Nothing leaves the "
            + "phone: the reminders are scheduled locally."
        static let about =
            "The Western Rite offices, A Little Prayer Book and the St. Peter Pew "
            + "Missal. Everything is held on the device; the app makes no network "
            + "requests."
    }
}

/// Local notifications for the hours — the thing a web app could not do without
/// a server. These are scheduled on the device and send nothing anywhere.
enum Reminders {
    static func apply(enabled: Bool, hours: [Hour]) async {
        let centre = UNUserNotificationCenter.current()
        centre.removeAllPendingNotificationRequests()
        guard enabled else { return }
        guard let granted = try? await centre.requestAuthorization(options: [.alert, .sound]),
              granted else { return }
        for hour in hours {
            var when = DateComponents()
            when.hour = hour.from
            when.minute = 0
            let content = UNMutableNotificationContent()
            content.title = hour.title
            content.body = hour.blurb
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "hour-\(hour.slug)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
            try? await centre.add(request)
        }
    }
}
