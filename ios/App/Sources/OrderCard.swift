import MessageUI
import Messages
import SwiftUI

// Sending an order of prayers as a card in Messages. What the card carries is
// in SharedOrder.swift; what happens when it is tapped is in ios/Messages.

/// An order ready to go as a card. Nil where this phone cannot send one, or
/// where the order is too long for one; the arrange screen then falls back to
/// the plain link.
@MainActor
struct OrderCard: Identifiable {
    /// The payload names the card: the same order is the same card.
    let id: URL
    let title: String

    init?(_ order: SharedOrder, title: String) {
        guard MFMessageComposeViewController.canSendText(),
              let url = order.messageURL(title: title)
        else { return nil }
        id = url
        self.title = title
    }

    var message: MSMessage {
        let layout = MSMessageTemplateLayout()
        layout.image = UIImage(named: "OrderCard")
        layout.caption = "Order of prayers for \(title)"
        layout.subcaption = "Tap to use it in the Prayers app"

        let message = MSMessage()
        message.layout = layout
        message.url = id
        // What the conversation list and a notification say.
        message.summaryText = "Order of prayers for \(title)"
        message.accessibilityLabel =
            "Order of prayers for \(title). Tap to use it in the Prayers app."
        return message
    }
}

/// The system's own compose sheet with the card in it. The reader picks who
/// it goes to and sends it; the app is told only that the sheet has finished.
struct OrderCardComposer: UIViewControllerRepresentable {
    let card: OrderCard
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        // The card alone. Words of ours beside it would arrive as a second
        // message, and the link among them is what looked suspicious.
        composer.message = card.message
        composer.messageComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ composer: MFMessageComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator { dismiss() } }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency MFMessageComposeViewControllerDelegate {
        private let finish: () -> Void
        init(finish: @escaping () -> Void) { self.finish = finish }

        // The composer does not close itself, whatever the result.
        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            finish()
        }
    }
}
