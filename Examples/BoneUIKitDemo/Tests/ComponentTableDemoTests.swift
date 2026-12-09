import XCTest
import BoneUIKit
@testable import BoneUIKitDemo

@MainActor
final class ComponentTableDemoTests: XCTestCase {
    func testCatalogTableLoadsRefreshesRetriesAndSwitchesLayouts() async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let navigation = SceneDelegate.makeRoot()
        let catalog = try XCTUnwrap(navigation.topViewController as? ComponentCatalogListController)
        let animated = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        defer {
            UIView.setAnimationsEnabled(animated)
            window.isHidden = true
            previous?.makeKeyAndVisible()
        }
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        catalog.loadViewIfNeeded()
        window.layoutIfNeeded()
        let list = try XCTUnwrap(self.find("demo.catalog", in: catalog.view) as? BoneTableView)
        let row = try XCTUnwrap(list.visibleCells.first { $0.accessibilityIdentifier == "demo.catalog.table" })
        let path = try XCTUnwrap(list.indexPath(for: row))
        list.delegate?.tableView?(list, didSelectRowAt: path)

        let page = try XCTUnwrap(navigation.topViewController as? TableDemoListController)
        page.loadViewIfNeeded()
        window.layoutIfNeeded()
        let table = try XCTUnwrap(self.find("demo.table.list", in: page.view) as? BoneTableView)
        let status = try XCTUnwrap(self.find("demo.table.status", in: page.view) as? UILabel)
        XCTAssertTrue(table.window === window)
        XCTAssertGreaterThan(table.bounds.height, 0)
        try await self.waitForState("加载首批条目") { table.loadState.itemCount == 8 && !table.loadState.isLoading }
        XCTAssertEqual(status.text, "已加载 8 条")
        XCTAssertEqual(table.numberOfRows(inSection: 0), 8)

        table.loadMoreView.button.sendActions(for: .touchUpInside)
        try await self.waitForState("通过 SDK 页脚加载第二页") { table.loadState.itemCount == 16 }
        XCTAssertEqual(table.numberOfRows(inSection: 0), 16)
        let refresh = try XCTUnwrap(table.refreshControl)
        refresh.sendActions(for: .valueChanged)
        try await self.waitForState("原生下拉刷新") { table.loadState.itemCount == 8 && !table.loadState.isLoading }
        XCTAssertFalse(refresh.isRefreshing)

        try self.sendTap("demo.table.empty", in: page.view)
        try await self.waitForState("空列表状态") { table.loadState.content == .empty }
        XCTAssertFalse(table.statusView.isHidden)
        XCTAssertEqual(table.statusView.titleLabel.text, "暂无内容")
        try self.sendTap("demo.table.fail", in: page.view)
        try await self.waitForState("错误覆盖层") { table.loadState.content == .failed("模拟加载失败") }
        XCTAssertEqual(table.statusView.titleLabel.text, "模拟加载失败")
        XCTAssertFalse(table.statusView.retryButton.isHidden)
        table.statusView.retryButton.sendActions(for: .touchUpInside)
        try await self.waitForState("重试恢复列表") { table.loadState.itemCount == 8 && !table.loadState.isLoading }
        XCTAssertTrue(table.statusView.isHidden)

        let modes = try XCTUnwrap(self.find("demo.table.mode", in: page.view) as? UISegmentedControl)
        for index in 1...3 {
            modes.selectedSegmentIndex = index
            modes.sendActions(for: .valueChanged)
            window.layoutIfNeeded()
            let collection = try XCTUnwrap(self.find("demo.table.collection", in: page.view) as? BoneCollectionView)
            XCTAssertTrue(collection.window === window)
            let itemCount = (0..<collection.numberOfSections).reduce(0) { $0 + collection.numberOfItems(inSection: $1) }
            XCTAssertEqual(itemCount, 8)
            if index == 2 {
                XCTAssertTrue(collection.collectionViewLayout is BoneTagFlowLayout)
            } else {
                XCTAssertTrue(collection.collectionViewLayout is UICollectionViewCompositionalLayout)
            }
        }
        modes.selectedSegmentIndex = 0
        modes.sendActions(for: .valueChanged)
        let restored = try XCTUnwrap(self.find("demo.table.list", in: page.view) as? BoneTableView)
        XCTAssertEqual(restored.loadState.itemCount, 8)
    }

    private func find(_ id: String, in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == id { return view }
        for child in view.subviews {
            if let match = self.find(id, in: child) { return match }
        }
        return nil
    }

    private func sendTap(_ id: String, in view: UIView) throws {
        let button = try XCTUnwrap(self.find(id, in: view) as? UIButton)
        XCTAssertTrue(button.isEnabled)
        button.sendActions(for: .touchUpInside)
    }

    private func waitForState(_ message: String, condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(3)
        while !condition(), Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(condition(), message)
    }
}
