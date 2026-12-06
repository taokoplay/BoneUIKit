import XCTest
import BoneUIKit
import BonePopoverKit
@testable import BoneUIKitDemo

@MainActor
final class IntegrationTests: XCTestCase {
    private func withShelf(_ run: (UIWindow, BoneTabBarController, ShelfController) throws -> Void) throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let source = UIWindow(windowScene: scene)
        let root = SceneDelegate.makeRoot()
        source.rootViewController = root
        source.makeKeyAndVisible()
        defer { source.isHidden = true; previous?.makeKeyAndVisible() }
        let nav = try XCTUnwrap(root.viewControllers?.first as? UINavigationController)
        let shelf = try XCTUnwrap(nav.topViewController as? ShelfController)
        shelf.loadViewIfNeeded()
        source.layoutIfNeeded()
        try run(source, root, shelf)
    }

    func testListPreservesHostInsetsAndLastRowIsReachable() throws {
        try withShelf { source, tabs, shelf in
            let list = shelf.list
            list.contentInset.bottom = 11
            shelf.refreshScreenConfiguration()
            source.layoutIfNeeded()
            XCTAssertTrue(list.window === source)
            XCTAssertGreaterThan(list.bounds.height, 0)
            XCTAssertEqual(list.contentInset.bottom, 11, accuracy: 0.5)
            let last = IndexPath(row: list.numberOfRows(inSection: 1) - 1, section: 1)
            list.scrollToRow(at: last, at: .bottom, animated: false)
            list.layoutIfNeeded()
            let cell = try XCTUnwrap(list.cellForRow(at: last))
            let row = cell.convert(cell.bounds, to: source)
            let tab = tabs.tabBar.convert(tabs.tabBar.bounds, to: source)
            let contentEnd = list.convert(list.bounds, to: source).maxY - list.adjustedContentInset.bottom
            XCTAssertLessThanOrEqual(row.maxY, contentEnd + 1)
            if !tabs.tabBar.isHidden && tab.minY > source.bounds.midY { XCTAssertLessThanOrEqual(row.maxY, tab.minY + 1) }
        }
    }

    func testPopoverCoversChromeAndDismissRestoresSourceKey() throws {
        try withShelf { source, tabs, shelf in
            let sheet = try XCTUnwrap(shelf.openSettings(animated: false))
            defer { if sheet.isPresented { sheet.dismissPopover(animated: false) } }
            let overlay = try XCTUnwrap(sheet.baseView.window)
            XCTAssertFalse(overlay === source)
            XCTAssertTrue(overlay.windowScene === source.windowScene)
            XCTAssertTrue(overlay.isKeyWindow)
            let nav = try XCTUnwrap(shelf.navigationController?.navigationBar)
            for bar in [nav as UIView, tabs.tabBar as UIView] where !bar.isHidden {
                let point = bar.convert(CGPoint(x: bar.bounds.midX, y: bar.bounds.midY), to: overlay)
                XCTAssertTrue(overlay.bounds.contains(point))
                let hit = try XCTUnwrap(overlay.hitTest(point, with: nil))
                XCTAssertTrue(hit.window === overlay)
            }
            sheet.dismissPopover(animated: false)
            XCTAssertTrue(source.isKeyWindow)
            XCTAssertTrue(overlay.isHidden)
        }
    }

    func testStylesAccessibilityAndSilentStateRestoration() throws {
        try withShelf { source, _, shelf in
            source.overrideUserInterfaceStyle = .dark
            let panel = SettingsPanel(style: 2, value: 24)
            let child = UIViewController()
            shelf.addChild(child)
            shelf.view.addSubview(child.view)
            child.didMove(toParent: shelf)
            if #available(iOS 17, *) {
                child.traitOverrides.userInterfaceStyle = .dark
                child.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
            } else {
                let traits = UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: .dark), UITraitCollection(preferredContentSizeCategory: .accessibilityLarge)])
                shelf.setOverrideTraitCollection(traits, forChild: child)
            }
            child.view.addSubview(panel)
            panel.frame = CGRect(x: 0, y: 0, width: 330, height: 420)
            panel.semanticContentAttribute = .forceRightToLeft
            source.layoutIfNeeded()
            if #available(iOS 17, *) {
                child.view.updateTraitsIfNeeded()
                panel.updateTraitsIfNeeded()
            }
            panel.layoutIfNeeded()
            XCTAssertEqual(panel.tabs.selectedIndex, 2)
            XCTAssertEqual(panel.slider.currentValue, 24)
            XCTAssertEqual(panel.traitCollection.userInterfaceStyle, .dark)
            XCTAssertEqual(panel.traitCollection.preferredContentSizeCategory, .accessibilityLarge)
            XCTAssertEqual(panel.effectiveUserInterfaceLayoutDirection, .rightToLeft)
            var changes = 0
            panel.onChange = { _, _ in changes += 1 }
            panel.tabs.select(index: 1, animated: false)
            panel.slider.setValue(20, animated: false)
            XCTAssertEqual(changes, 0)
            panel.slider.sendActions(for: .valueChanged)
            XCTAssertEqual(changes, 1)
            XCTAssertTrue(panel.valueLabel.text?.contains("20") == true)
        }
    }
}
