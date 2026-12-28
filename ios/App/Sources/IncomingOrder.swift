import SwiftUI
import UIKit

// Receiving an order of prayers. How it travels is in SharedOrder.swift.

/// An order that has arrived and is waiting on the reader's answer. Nothing
/// is saved until they give one.
enum IncomingOrder {
    /// Resolved against this phone's library: every slot here can be drawn.
    case ready(slug: String, title: String, prayers: [ArrangedPrayer], skipped: Int)
    case unreadable

    @MainActor
    init(url: URL, library: Library) {
        guard let order = SharedOrder(url: url),
              let office = library.page(order.page),
              // A page with no prayers of its own is not an office, and could
              // not have been arranged by whoever sent this.
              !library.units(of: order.page).isEmpty
        else { self = .unreadable; return }

        // Fresh slots, minted here; see SharedOrder.
        let slots = order.prayers.map { ArrangedPrayer(page: $0.page, heading: $0.heading) }
        let known = slots.filter { library.unit($0) != nil }
        guard !known.isEmpty else { self = .unreadable; return }
        self = .ready(slug: order.page, title: office.title,
                      prayers: known, skipped: slots.count - known.count)
    }

    var question: String {
        switch self {
        case .ready(_, let title, _, _): "Use this order for \(title)?"
        case .unreadable: "This order could not be read."
        }
    }

    /// What accepting would do, in full, because it cannot be taken back
    /// further than the printed order.
    func consequence(replacingOwn: Bool) -> String {
        switch self {
        case .ready(_, _, let prayers, let skipped):
            var text = prayers.count == 1 ? "It has 1 prayer" : "It has \(prayers.count) prayers"
            text += " and replaces \(replacingOwn ? "your own arrangement" : "the printed order")."
            if skipped > 0 {
                text += skipped == 1
                    ? " 1 more is not in this edition and will be skipped."
                    : " \(skipped) more are not in this edition and will be skipped."
            }
            return text
        case .unreadable:
            return "Nothing has been changed."
        }
    }
}

/// Asks before an order that has arrived is used.
///
/// In a window of its own rather than as an alert on the root view. An order
/// can arrive while any depth of sheets is up, including the arrange sheet
/// with edits not yet saved, and the question has to reach the reader there
/// without disturbing what is under it. A window above them all does not
/// depend on which of them happens to be free to present an alert.
@MainActor
enum IncomingOrderPrompt {
    private static var window: UIWindow?

    static func show(_ order: IncomingOrder, arrangements: Arrangements, design: Design,
                     opening: @escaping (String) -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive })
                ?? scenes.first
        else { return }

        // One question at a time: a second order takes the place of the first,
        // which nobody has agreed to.
        close()

        let alert: UIAlertController
        switch order {
        case .ready(let slug, _, let prayers, _):
            alert = UIAlertController(
                title: order.question,
                message: order.consequence(replacingOwn: arrangements.isCustomised(slug)),
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in close() })
            alert.addAction(UIAlertAction(title: "Use this order", style: .default) { _ in
                close()
                arrangements.receive(prayers, for: slug)
                opening(slug)
            })
        case .unreadable:
            alert = UIAlertController(title: order.question,
                                      message: order.consequence(replacingOwn: false),
                                      preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .cancel) { _ in close() })
        }

        let above = UIWindow(windowScene: scene)
        above.windowLevel = .alert
        // A window outside the SwiftUI tree inherits none of the theme.
        above.overrideUserInterfaceStyle = design.theme.colorScheme == .dark ? .dark : .light
        above.tintColor = UIColor(design.palette.accent)
        above.rootViewController = UIViewController()
        above.isHidden = false
        window = above
        above.rootViewController?.present(alert, animated: true)
    }

    private static func close() {
        window?.isHidden = true
        window = nil
    }
}
