import SwiftUI
import UIKit

/// A new chat's page (WorktreeCreatingView) giving its place to the agent's
/// own once the agent runs. The two are one conversation to the reader: the
/// first message, the composer and the keyboard stand where they stood, and
/// only what differs (the steps, the title) goes from one to the other.
@MainActor
final class ChatHandOver {
    /// On the page that leaves.
    weak var mark: UIView?

    nonisolated init() {}

    static let fade: TimeInterval = 0.22

    /// Called in the turn the stack swaps the two pages, before it does.
    func begin(to paneID: String) {
        guard let stack = mark?.navigationStack else { return }
        // The stack swaps the pages at once. Drawn from one to the other,
        // what both have in the same place doesn't change at all.
        let move = CATransition()
        move.type = .fade
        move.duration = Self.fade
        move.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
        stack.layer.add(move, forKey: kCATransition)
        if let field = TextComposition.firstResponder as? PastingTextView, field.isDescendant(of: stack) {
            ComposerFocus.give(paneID)
        }
    }
}

/// The keyboard, handed from one page's composer to another's. The one that
/// takes it does so as it comes on screen, before the first is gone: asked
/// for any later, the keyboard goes down and comes back up.
@MainActor
enum ComposerFocus {
    private static var given: (pane: String, at: Date)?

    static func give(_ paneID: String) {
        given = (HerdrScope.local(paneID), Date())
    }

    /// Whether `paneID`'s composer, now on screen, is the one to type in.
    static func take(_ paneID: String) -> Bool {
        guard let g = given, g.pane == HerdrScope.local(paneID) else { return false }
        given = nil
        return Date().timeIntervalSince(g.at) < 2
    }
}

private extension UIView {
    /// The view of the navigation stack this one is in.
    var navigationStack: UIView? {
        sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UINavigationController }.first?.view
    }
}
