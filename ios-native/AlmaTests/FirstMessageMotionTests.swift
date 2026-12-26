import SwiftUI
import UIKit
import XCTest
@testable import Alma

/// The first message of a new chat goes from the composer to its place as
/// every later one does, and the page gives way to the agent's own without
/// a jump (postmortem/629).
@MainActor
final class FirstMessageMotionTests: XCTestCase {
    private var window: UIWindow?
    private var made: [String] = []

    override func tearDown() async throws {
        for id in made { if let c = WorktreeCreations.shared.items[id] { WorktreeCreations.shared.left(c) } }
        made = []
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
    }

    private func settle(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

    private func field(in view: UIView?) -> PastingTextView? {
        guard let view else { return nil }
        return view as? PastingTextView ?? view.subviews.lazy.compactMap { self.field(in: $0) }.first
    }

    /// A new chat's page, which `answer` makes 0.6 s after the first message.
    private func open(_ answer: Result<(paneID: String, promptError: String?), AgentError>,
                      opened: @escaping (String) -> Void = { _ in }) throws -> WorktreeCreation {
        let route = WorktreeCreations.shared.begin(
            title: "alma", agentName: "Claude", base: "", lazy: true,
            make: { _, _, _ in
                try await Task.sleep(for: .milliseconds(600))
                return try answer.get()
            },
            open: { pane, _ in opened(pane) },
            failedAway: { _ in })
        let id = String(route.dropFirst(AgentRoute.creatingPrefix.count))
        made.append(id)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let w = UIWindow(windowScene: scene)
        w.rootViewController = UIHostingController(rootView: NavigationStack { WorktreeCreatingView(id: id) }.environment(AppModel()))
        w.makeKeyAndVisible()
        window = w
        settle(0.6)
        return try XCTUnwrap(WorktreeCreations.shared.items[id])
    }

    /// Typed, and sent by a hardware keyboard's Return.
    private func send(_ text: String) throws {
        let field = try XCTUnwrap(field(in: window), "no composer")
        field.becomeFirstResponder()
        field.insertText(text)
        settle(0.1)
        field.hardwareReturn = true
        XCTAssertEqual(field.delegate?.textView?(field, shouldChangeTextIn: NSRange(location: 0, length: 0), replacementText: "\n"), false)
    }

    func testTheFirstMessageFliesToItsBubble() throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled)
        let c = try open(.success(("p9", nil)))
        try send("Fix the flaky test")
        XCTAssertEqual(c.pendingText, "Fix the flaky test")
        XCTAssertTrue(c.flight.hides(c.bubble), "it stood in the chat at once, with no way there")
        let from = try XCTUnwrap(c.flight.launch?.from)
        settle(0.12)
        let row = try XCTUnwrap(c.flight.row, "the words have no bubble to fly to")
        XCTAssertLessThan(row.rest.maxY, from.minY, "the bubble is up the page from the field")
        XCTAssertEqual(row.drawn.minY, row.rest.minY, accuracy: 1, "the bubble itself never moves")
    }

    /// Another after one that failed is another bubble, and flies too.
    func testTheNextAfterAFailureFliesToo() throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled)
        let c = try open(.failure(AgentError(message: "branch exists")))
        try send("Fix the flaky test")
        let first = c.bubble
        settle(1.6)
        XCTAssertEqual(c.error, "branch exists")
        XCTAssertNil(c.flight.launch)
        try send("Try it on main")
        XCTAssertNotEqual(c.bubble, first)
        XCTAssertTrue(c.flight.hides(c.bubble))
        settle(0.12)
        XCTAssertNotNil(c.flight.row)
    }

    /// The agent's page takes over in place: drawn from one to the other,
    /// the keyboard handed on.
    func testThePageHandsOver() throws {
        var pane: String?
        var fades = false
        let c = try open(.success(("p9", nil))) { [weak self] in
            pane = $0
            func stack(_ v: UIViewController?) -> UINavigationController? {
                v as? UINavigationController ?? v?.children.lazy.compactMap { stack($0) }.first
            }
            fades = stack(self?.window?.rootViewController)?.view.layer.animation(forKey: kCATransition) != nil
        }
        try send("Fix the flaky test")
        XCTAssertTrue(field(in: window)?.isFirstResponder == true, "the keyboard stays up while the chat is made")
        settle(1.2)
        XCTAssertEqual(pane, "p9")
        XCTAssertTrue(fades)
        XCTAssertEqual(c.pendingText, "Fix the flaky test", "still drawn until the other page is there")
        XCTAssertFalse(ComposerFocus.take("p8"))
        XCTAssertTrue(ComposerFocus.take("p9"))
        XCTAssertFalse(ComposerFocus.take("p9"), "given once")
    }
}
