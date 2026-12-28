import Messages
import SwiftUI

// The Messages add-on. It has one job: when somebody taps an order of prayers
// that was sent to them, get them into Prayers, which asks before it changes
// anything. Orders are made and sent in the app (OrderCard.swift).

/// Info.plist names this class as the way in (NSExtensionPrincipalClass, set in
/// project.yml), so renaming it here alone would leave Messages a blank add-on.
final class MessagesViewController: MSMessagesAppViewController {
    private let state = CardState()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: CardView(state: state) { [weak self] in
            self?.openPrayers()
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    // Launched by a tap on a card, or from the row of apps with none.
    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        show(conversation.selectedMessage)
    }

    override func didBecomeActive(with conversation: MSConversation) {
        super.didBecomeActive(with: conversation)
        // Once for each card, in case this runs again when the reader comes
        // back from Prayers: opening it again then would shut them out of
        // Messages. (On iOS 27 Messages has closed the add-on by then.)
        guard let message = conversation.selectedMessage, !message.isPending,
              case .order(let order, _) = state.shown, order != opened
        else { return }
        openPrayers()
    }

    // Another card tapped while the add-on was already open.
    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        show(message)
        if !message.isPending { openPrayers() }
    }

    /// The last order handed to the app.
    private var opened: SharedOrder?

    private func show(_ message: MSMessage?) {
        state.failed = false
        guard let message else { state.shown = .nothing; return }
        guard let url = message.url, let read = SharedOrder.read(messageURL: url)
        else { state.shown = .unreadable; return }
        state.shown = .order(read.order, title: read.title)
    }

    /// Hands over the ordinary `prayers://order` link, so the app has one way
    /// in however an order reached the phone.
    ///
    /// iOS allows this add-on to open its own app and no other, and only while
    /// that app is on the Home Screen.
    private func openPrayers() {
        guard case .order(let order, _) = state.shown else { return }
        opened = order
        extensionContext?.open(order.url) { [state] success in
            Task { @MainActor in state.failed = !success }
        }
    }
}

@MainActor
final class CardState: ObservableObject {
    enum Shown {
        case nothing
        case order(SharedOrder, title: String)
        case unreadable
    }
    @Published var shown = Shown.nothing
    @Published var failed = false
}

/// Small and plain. Usually seen only on the way past, but it has to make
/// sense on its own when iOS declines to open the app by itself.
struct CardView: View {
    @ObservedObject var state: CardState
    let open: () -> Void
    @Environment(\.colorScheme) private var scheme

    /// The gold of the app's own light and dark icons. By way of the
    /// environment and not a UIColor that works itself out: SwiftUI asks one
    /// of those from its drawing thread, and the add-on crashed.
    private var gold: Color {
        scheme == .dark ? Color(red: 0xD9 / 255, green: 0xB3 / 255, blue: 0x6C / 255)
                        : Color(red: 0x8A / 255, green: 0x6B / 255, blue: 0x16 / 255)
    }

    var body: some View {
        // Scrolls because the compact height is only a keyboard's, which large
        // text will not fit.
        ScrollView {
            VStack(spacing: 12) {
                switch state.shown {
                case .order(_, let title):
                    Text(title)
                        .font(.title2.weight(.semibold))
                        .lineLimit(3)
                        .accessibilityAddTraits(.isHeader)
                    Text("This is an order of prayers for this office. Prayers will ask before it replaces yours.")
                        .foregroundStyle(.secondary)
                    Button(action: open) {
                        Text("Open in Prayers")
                            .frame(maxWidth: .infinity)
                            // white does not read on the lighter gold
                            .foregroundStyle(scheme == .dark ? .black : .white)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 8)
                    if state.failed {
                        Text("Prayers did not open. Check that it is on your Home Screen, then try again.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                case .unreadable:
                    Text("This order could not be read.")
                        .font(.title3.weight(.semibold))
                    Text("Nothing has been changed.")
                        .foregroundStyle(.secondary)
                case .nothing:
                    Text("Send an order of prayers")
                        .font(.title3.weight(.semibold))
                    Text("Orders are sent from the Prayers app. Open an office there, tap Arrange, then Send this order.")
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .tint(gold)
    }
}
