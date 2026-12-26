import SwiftUI
import UIKit
import XCTest
@testable import Alma

/// An iPhone Duo opened out on its side: the list had a bar of its own for
/// one button, New Chat, a blank strip over the faces, while the rail down
/// the right edge stood half empty. New Chat is on the rail now and the list
/// starts where the bar did, with a chat open too; herdr's the same with its
/// New Tab. Run on an iPhone Duo
/// simulator; shots go to DESIGN_SHOTS_DIR.
@MainActor
final class DuoRaisedListTests: XCTestCase {
    private static let open = CGSize(width: 951, height: 669)
    private static let list: CGFloat = 320

    private func settle(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

    private func views(_ v: UIView) -> [UIView] { [v] + v.subviews.flatMap(views) }

    private func shown(_ v: UIView) -> Bool {
        var at: UIView? = v
        while let c = at { if c.isHidden || c.alpha < 0.01 { return false }; at = c.superview }
        return v.window != nil
    }

    private func shot(_ w: UIWindow, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["DESIGN_SHOTS_DIR"] else { return }
        let image = UIGraphicsImageRenderer(size: w.bounds.size).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? image.pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func hosted(_ body: (AppModel, UIWindow) throws -> Void) throws {
        try XCTSkipUnless(OrientationLock.isDuo, "a Duo's layout only")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let keys = ["home.personal", PhoneUse.key]
        let saved = keys.map { UserDefaults.standard.object(forKey: $0) }
        defer { for (k, v) in zip(keys, saved) { UserDefaults.standard.set(v, forKey: k) } }
        UserDefaults.standard.set(false, forKey: "home.personal")
        UserDefaults.standard.set(PhoneUse.both.rawValue, forKey: PhoneUse.key)
        // The simulator's scene stays the outer display's.
        setenv("ALMA_DEV_NO_FIT", "1", 1)
        defer { unsetenv("ALMA_DEV_NO_FIT") }
        let app = AppModel()
        app.devSeedThreads((0..<30).map { i in
            let at = Date(timeIntervalSinceNow: -Double(i) * 9000).ISO8601Format()
            return ChatThread(.object(["id": .string("t\(i)"), "title": .string("Chat number \(i) about the build"),
                                       "createdAt": .string(at), "updatedAt": .string(at)]))!
        }, workspaces: [], labels: [])
        let snap = DuoSideSwitchCostTests.bigSnapshot(tabs: 12)
        let backend = FakeHerdrBackend(reachable: true, snapshot: snap)
        app.useBackendForTesting(backend)
        app.devUseAgents(AgentsModel(backend: backend), snapshot: snap)
        let window = UIWindow(windowScene: scene)
        window.traitOverrides.horizontalSizeClass = .regular
        window.frame = CGRect(origin: .zero, size: Self.open)
        window.rootViewController = UIHostingController(rootView: ThreadsView().environment(app))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        defer { app.agents?.stop(); window.isHidden = true; window.rootViewController = nil }
        settle(2)
        try body(app, window)
    }

    /// Where the list's first row starts, in the window.
    private func listTop(_ w: UIWindow) throws -> CGFloat {
        let lists = views(w).compactMap { $0 as? UICollectionView }.filter { shown($0) && $0.convert($0.bounds, to: w).minX < 10 && $0.bounds.width > 200 }
        let list = try XCTUnwrap(lists.max { $0.bounds.height < $1.bounds.height }, "no list")
        // herdr's heading is its first section's header.
        let rows: [UIView] = list.visibleCells + list.visibleSupplementaryViews(ofKind: UICollectionView.elementKindSectionHeader)
        return try XCTUnwrap(rows.filter { $0.bounds.height > 1 }.map { $0.convert($0.bounds, to: w).minY }.min(), "an empty list")
    }

    /// The bars on show over the list column.
    private func listBars(_ w: UIWindow) -> [CGRect] {
        views(w).filter { $0 is UINavigationBar && shown($0) && $0.bounds.height > 0 }
            .map { $0.convert($0.bounds, to: w) }.filter { $0.minX < Self.list - 1 && $0.width <= Self.list + 1 }
    }

    /// The labels of what stands on the rail, top down.
    private func rail(_ w: UIWindow) -> [(String, CGRect)] {
        var out: [(String, CGRect)] = []
        for v in views(w) where shown(v) {
            let r = v.convert(v.bounds, to: w)
            guard r.minX >= Self.open.width - 90, r.width > 10, r.width < 90, let said = v.accessibilityLabel, !said.isEmpty else { continue }
            if !out.contains(where: { $0.0 == said }) { out.append((said, r)) }
        }
        return out.sorted { $0.1.minY < $1.1.minY }
    }

    func testTheListStartsAtTheTopWithNewChatOnTheRail() throws {
        try hosted { app, w in
            let top = try listTop(w), safe = w.safeAreaInsets.top
            print("DUORAISED empty top=\(top) safe=\(safe) bars=\(listBars(w)) rail=\(rail(w).map { "\($0.0)@\(Int($0.1.minY))" })")
            shot(w, "duo-raised-empty")
            XCTAssertTrue(listBars(w).isEmpty, "the list still has a bar: \(listBars(w))")
            XCTAssertLessThanOrEqual(top, safe + 12, "a blank strip over the list")

            app.requestedThreadId = "t3"
            settle(1.5)
            let open = try listTop(w)
            print("DUORAISED chat top=\(open) bars=\(listBars(w)) rail=\(rail(w).map { "\($0.0)@\(Int($0.1.minY))" })")
            shot(w, "duo-raised-chat")
            XCTAssertTrue(listBars(w).isEmpty, "a chat open gave the list its bar back: \(listBars(w))")
            XCTAssertEqual(open, top, accuracy: 0.5, "opening a chat moved the list")

            app.devSideRequest = .herdr
            settle(1.5)
            shot(w, "duo-raised-herdr")
            XCTAssertTrue(listBars(w).isEmpty, "herdr's list still has a bar: \(listBars(w))")
            let agents = try listTop(w)
            XCTAssertLessThanOrEqual(agents, safe + 12, "a blank strip over herdr's list")
            print("DUORAISED herdr bars=\(listBars(w)) rail=\(rail(w).map { "\($0.0)@\(Int($0.1.minY))" })")
        }
    }
}
