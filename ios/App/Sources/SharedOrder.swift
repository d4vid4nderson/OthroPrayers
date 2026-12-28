import CoreTransferable
import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Sending an order of prayers to someone else, and receiving one.
//
// People who pray an office together want to be on the same order. What
// crosses is a copy, handed over once by whatever the share sheet offers:
// there is no server, nothing stays in step afterwards, and neither phone
// learns anything about the other.

extension UTType {
    /// Declared in project.yml, under the app's Info.plist properties.
    static let prayerOrder = UTType(exportedAs: "com.orthoprayers.western.order",
                                    conformingTo: .data)
}

// MARK: - What is sent

/// An order as it travels: which office, and which prayers in what sequence.
///
/// References only, never the words, so a prayer can only ever be drawn from
/// the receiver's own book. The slots' UUIDs stay behind because they mean
/// nothing on another phone, and there is no sender's name because nobody
/// asked the sender whether to include one.
struct SharedOrder: Codable, Hashable, Sendable {
    struct Prayer: Codable, Hashable, Sendable {
        let page: String
        let heading: String
    }

    /// Raise this only when an older app would misread the new form. A reader
    /// refuses versions it does not know rather than guessing at them.
    static let version = 1

    /// Far beyond any real office. These bound what a stranger's file or link
    /// can make the app do, not what a reader can arrange.
    static let maxBytes = 256 * 1024
    static let maxPrayers = 500

    let v: Int
    /// The office's slug.
    let page: String
    /// For a person who opens the file to see what it is. The app never shows
    /// it: the receiver's own library names the office.
    let title: String
    let prayers: [Prayer]

    init(page: String, title: String, prayers: [ArrangedPrayer]) {
        v = Self.version
        self.page = page
        self.title = title
        self.prayers = prayers.map { Prayer(page: $0.page, heading: $0.heading) }
    }

    /// Nil for anything this app cannot vouch for: too big, not JSON, another
    /// version, or no prayers at all. Whether the prayers exist is a question
    /// for the library, and is asked in `IncomingOrder`.
    init?(data: Data) {
        guard data.count <= Self.maxBytes,
              let order = try? JSONDecoder().decode(SharedOrder.self, from: data),
              order.v == Self.version,
              (1...Self.maxPrayers).contains(order.prayers.count)
        else { return nil }
        self = order
    }

    /// A file handed over by Messages, AirDrop, Mail or Files, or a link of
    /// the form `prayers://order?d=<base64url of the JSON>`.
    init?(url: URL) {
        guard let data = url.isFileURL ? Self.contents(of: url) : Self.payload(of: url)
        else { return nil }
        self.init(data: data)
    }

    private static func payload(of url: URL) -> Data? {
        guard var text = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "d" })?.value,
              // base64 is four characters for every three bytes
              text.utf8.count <= maxBytes / 3 * 4 + 4
        else { return nil }
        // base64url is base64 with the two characters a URL would mangle
        // swapped, and the padding left off. Foundation insists on both.
        text = text.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        return Data(base64Encoded: text)
    }

    private static func contents(of url: URL) -> Data? {
        // False for a file already inside our own container, which needs no
        // permission, so the answer decides only whether to hand it back.
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
            discardIfInbox(url)
        }
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        // One byte past the limit is enough to know it is too big, without
        // reading the whole of whatever was sent.
        return try? file.read(upToCount: maxBytes + 1)
    }

    /// iOS copies an opened file into the app's Inbox and leaves it there for
    /// good. Once read it is only litter. Anywhere else the file belongs to
    /// the reader, and is left alone.
    private static func discardIfInbox(_ url: URL) {
        guard let documents = FileManager.default.urls(for: .documentDirectory,
                                                       in: .userDomainMask).first
        else { return }
        let inbox = documents.appendingPathComponent("Inbox").resolvingSymlinksInPath()
        let folder = url.deletingLastPathComponent().resolvingSymlinksInPath()
        guard folder.path == inbox.path else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

extension SharedOrder: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        // A file rather than bare data: Messages and Mail attach it under
        // this name, and the name is all the other person sees before opening.
        FileRepresentation(exportedContentType: .prayerOrder) { order in
            // A folder of its own, so two offices, or two sends of one, never
            // write over a file the share sheet is still reading.
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder,
                                                    withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(order.fileName)
            try JSONEncoder().encode(order).write(to: file, options: .atomic)
            return SentTransferredFile(file)
        }
    }

    private var fileName: String {
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/:\\"))
            .joined(separator: "-")
        return "\(name.isEmpty ? "Order of prayers" : name).prayerorder"
    }
}

// MARK: - What is received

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
