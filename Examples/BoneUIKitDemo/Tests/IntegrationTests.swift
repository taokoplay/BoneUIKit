import XCTest
import BoneUIKit
import BonePopoverKit
@testable import BoneUIKitDemo

@MainActor
final class IntegrationTests: XCTestCase {
    private func withListFixture(_ run: (UIWindow, BoneTabBarController, IntegrationListFixture) throws -> Void) throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let source = UIWindow(windowScene: scene)
        let page = IntegrationListFixture()
        let nav = BoneNavigationController(rootViewController: page)
        let root = BoneTabBarController(tabs: [ShellTab(id: "fixture", title: "Fixture", symbol: "list.bullet", root: nav)])
        source.rootViewController = root
        source.makeKeyAndVisible()
        defer { source.isHidden = true; previous?.makeKeyAndVisible() }
        page.loadViewIfNeeded()
        source.layoutIfNeeded()
        try run(source, root, page)
    }

    func testListPreservesHostInsetsAndLastRowIsReachable() throws {
        try withListFixture { source, tabs, page in
            let list = page.list
            list.contentInset.bottom = 11
            page.refreshScreenConfiguration()
            source.layoutIfNeeded()
            XCTAssertTrue(list.window === source)
            XCTAssertGreaterThan(list.bounds.height, 0)
            XCTAssertEqual(list.contentInset.bottom, 11, accuracy: 0.5)
            let last = IndexPath(row: list.numberOfRows(inSection: 0) - 1, section: 0)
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

    func testFloatingBarRestoresLatestListPreferenceInBothDirections() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("底部滚动渐隐需要 iOS 26") }
        try withListFixture { window, tabs, page in
            let list = page.list
            for initial in [false, true] {
                tabs.tabBarPresentation = .classic
                list.hidesBottomScrollEdgeEffect = initial
                XCTAssertEqual(list.bottomEdgeEffect.isHidden, initial)
                tabs.tabBarPresentation = .capsule
                window.layoutIfNeeded()
                XCTAssertTrue(list.bottomEdgeEffect.isHidden)
                list.presentation.hidesBottomScrollEdgeEffect = !initial
                XCTAssertEqual(list.hidesBottomScrollEdgeEffect, !initial)
                XCTAssertTrue(list.bottomEdgeEffect.isHidden)
                page.registerPrimaryScrollView(list)
                tabs.tabBarPresentation = .classic
                window.layoutIfNeeded()
                XCTAssertEqual(list.bottomEdgeEffect.isHidden, !initial)
            }
        }
    }

    func testMovingFloatingBarToAnotherPrimaryListRestoresEachListPreference() throws {
        guard #available(iOS 26, *) else { throw XCTSkip("底部滚动渐隐需要 iOS 26") }
        try withListFixture { window, tabs, page in
            let table = page.list
            let collection = BoneCollectionView(frame: table.frame, collectionViewLayout: UICollectionViewFlowLayout())
            page.contentView.addSubview(collection)
            tabs.tabBarPresentation = .classic
            table.hidesBottomScrollEdgeEffect = true
            collection.hidesBottomScrollEdgeEffect = false
            tabs.tabBarPresentation = .capsule
            window.layoutIfNeeded()
            table.hidesBottomScrollEdgeEffect = false
            XCTAssertTrue(table.bottomEdgeEffect.isHidden)
            page.registerPrimaryScrollView(collection)
            XCTAssertFalse(table.bottomEdgeEffect.isHidden)
            XCTAssertTrue(collection.bottomEdgeEffect.isHidden)
            collection.hidesBottomScrollEdgeEffect = true
            page.registerPrimaryScrollView(table)
            XCTAssertTrue(collection.bottomEdgeEffect.isHidden)
            collection.hidesBottomScrollEdgeEffect = false
            XCTAssertFalse(collection.bottomEdgeEffect.isHidden)
            XCTAssertTrue(table.bottomEdgeEffect.isHidden)
            tabs.tabBarPresentation = .classic
            window.layoutIfNeeded()
            XCTAssertFalse(table.bottomEdgeEffect.isHidden)
        }
    }

    func testPopoverCoversChromeAndDismissRestoresSourceKey() throws {
        try withListFixture { source, tabs, page in
            let sheet = BonePopoverView(contentView: UIView(), configuration: .bottomSheet)
            XCTAssertTrue(sheet.show(from: page, animated: false))
            defer { if sheet.isPresented { sheet.dismissPopover(animated: false) } }
            let overlay = try XCTUnwrap(sheet.baseView.window)
            XCTAssertFalse(overlay === source)
            XCTAssertTrue(overlay.windowScene === source.windowScene)
            XCTAssertTrue(overlay.isKeyWindow)
            let nav = try XCTUnwrap(page.navigationController?.navigationBar)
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
        try withListFixture { source, _, page in
            source.overrideUserInterfaceStyle = .dark
            let tabs = BoneTabsView(items: [.init(id: "a", title: "A"), .init(id: "b", title: "B"), .init(id: "c", title: "C")], style: .capsule)
            let slider = BoneSlider(mode: .slide, defaultValue: 24)
            slider.setRange(minimum: 12, maximum: 32)
            slider.setValue(24)
            tabs.select(index: 2)
            let panel = UIStackView(arrangedSubviews: [tabs, slider])
            panel.axis = .vertical
            let child = UIViewController()
            page.addChild(child)
            page.view.addSubview(child.view)
            child.didMove(toParent: page)
            if #available(iOS 17, *) {
                child.traitOverrides.userInterfaceStyle = .dark
                child.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
            } else {
                let traits = UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: .dark), UITraitCollection(preferredContentSizeCategory: .accessibilityLarge)])
                page.setOverrideTraitCollection(traits, forChild: child)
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
            XCTAssertEqual(tabs.selectedIndex, 2)
            XCTAssertEqual(slider.currentValue, 24)
            XCTAssertEqual(panel.traitCollection.userInterfaceStyle, .dark)
            XCTAssertEqual(panel.traitCollection.preferredContentSizeCategory, .accessibilityLarge)
            XCTAssertEqual(panel.effectiveUserInterfaceLayoutDirection, .rightToLeft)
            let changed = self.expectation(description: "仅接收显式发送的值事件")
            slider.addAction(UIAction { _ in changed.fulfill() }, for: .valueChanged)
            tabs.select(index: 1, animated: false)
            slider.setValue(20, animated: false)
            changed.assertForOverFulfill = true
            slider.sendActions(for: .valueChanged)
            self.wait(for: [changed], timeout: 1)
            XCTAssertEqual(slider.currentValue, 20)
        }
    }

    func testShellParametersStayWithinTheViewportAndReachTheLastSection() throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let navigation = SceneDelegate.makeRoot()
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKeyAndVisible() }

        let page = ShellDemoInfoController()
        navigation.pushViewController(page, animated: false)
        page.loadViewIfNeeded()
        window.layoutIfNeeded()
        let scroll = try XCTUnwrap(page.contentView.subviews.compactMap { $0 as? UIScrollView }.first)
        let preview = try XCTUnwrap(page.contentView.subviews.compactMap { $0 as? UIStackView }.first)
        let parameters = try XCTUnwrap(scroll.subviews.lazy.flatMap(\.subviews).compactMap { $0 as? UIStackView }.first)

        self.assertDemoColumnFits(preview, in: page.contentView)
        self.assertDemoColumnFits(parameters, in: scroll)
        XCTAssertGreaterThan(scroll.bounds.height, 44)

        let scenario = try XCTUnwrap(preview.arrangedSubviews.first as? UISegmentedControl)
        XCTAssertEqual(scenario.numberOfSegments, 4)
        if #available(iOS 17, *) {
            page.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
            page.view.updateTraitsIfNeeded()
        }

        for index in 0..<scenario.numberOfSegments {
            scenario.selectedSegmentIndex = index
            scenario.sendActions(for: .valueChanged)
            let advanced = try XCTUnwrap(parameters.arrangedSubviews.last as? UIStackView)
            let heading = try XCTUnwrap(advanced.arrangedSubviews.first as? UIButton)
            XCTAssertEqual(heading.accessibilityValue, "已收起")
            heading.sendActions(for: .touchUpInside)
            let groups = try XCTUnwrap(advanced.arrangedSubviews.last as? UIStackView)
            let firstSection = try XCTUnwrap(groups.arrangedSubviews.first as? UIStackView)
            let firstHeading = try XCTUnwrap(firstSection.arrangedSubviews.first as? UIButton)
            firstHeading.sendActions(for: .touchUpInside)

            self.assertDemoColumnFits(preview, in: page.contentView)
            self.assertDemoColumnFits(parameters, in: scroll)
            XCTAssertEqual(scroll.contentSize.width, scroll.bounds.width, accuracy: 1)

            let lastSection = try XCTUnwrap(groups.arrangedSubviews.last as? UIStackView)
            let last = try XCTUnwrap(lastSection.arrangedSubviews.first as? UIButton)
            let insets = scroll.adjustedContentInset
            let bottom = max(-insets.top, scroll.contentSize.height - scroll.bounds.height + insets.bottom)
            scroll.setContentOffset(CGPoint(x: -insets.left, y: bottom), animated: false)
            let visibleFrame = scroll.bounds.inset(by: insets)
            let lastFrame = last.convert(last.bounds, to: scroll)
            XCTAssertGreaterThan(lastFrame.height, 0)
            XCTAssertTrue(visibleFrame.insetBy(dx: -1, dy: -1).contains(lastFrame), "场景 \(index) 应能滚动到最后一组")
        }
    }

    private func assertDemoColumnFits(_ column: UIView, in viewport: UIView, file: StaticString = #filePath, line: UInt = #line) {
        viewport.window?.layoutIfNeeded()
        viewport.layoutIfNeeded()
        let frame = column.convert(column.bounds, to: viewport)
        XCTAssertGreaterThan(frame.width, 0, file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.minX, viewport.bounds.minX + 15, file: file, line: line)
        XCTAssertLessThanOrEqual(frame.maxX, viewport.bounds.maxX - 15, file: file, line: line)
    }
}

private final class IntegrationListFixture: BoneViewController, UITableViewDataSource {
    let list = BoneTableView(frame: .zero, style: .plain)

    override func buildContent(in contentView: UIView) {
        self.list.dataSource = self
        self.list.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(self.list)
        NSLayoutConstraint.activate([
            self.list.topAnchor.constraint(equalTo: contentView.topAnchor),
            self.list.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            self.list.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            self.list.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        self.registerPrimaryScrollView(self.list)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 24 }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "fixture") ?? UITableViewCell(style: .default, reuseIdentifier: "fixture")
        var content = cell.defaultContentConfiguration()
        content.text = "Sample \(indexPath.row + 1)"
        cell.contentConfiguration = content
        return cell
    }
}
