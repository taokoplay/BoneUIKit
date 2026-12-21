import XCTest
import UIKit
@testable import BoneShellKit

@MainActor
final class NavigationActionTests: XCTestCase {
    private var retainedNavigation: BoneNavigationController?

    func testImageOverrideMissingAssetFallbackAndLegacySymbolRestoration() throws {
        let page = ActionFixture()
        let image = glyph().withRenderingMode(.alwaysOriginal)
        var action = NavigationAction(id: "image", title: "自定义图片", symbol: "star") {}
        action.icon = .image(image)
        page.trailing = [action]
        host(page, presentation: .classic)
        let item = try XCTUnwrap(items(page).first)
        XCTAssertTrue(item.image === image)
        XCTAssertEqual(item.image?.renderingMode, .alwaysOriginal)
        XCTAssertEqual(item.accessibilityLabel, action.title)

        page.trailing[0].icon = .asset("missing-navigation-test-image", bundle: .main)
        page.refreshScreenConfiguration()
        XCTAssertNil(items(page).first?.image)
        XCTAssertEqual(items(page).first?.title, "自定义图片")
        XCTAssertTrue(items(page).first === item)

        page.trailing[0].icon = nil
        page.refreshScreenConfiguration()
        XCTAssertNotNil(items(page).first?.image)
        XCTAssertTrue(items(page).first === item)
    }

    func testConfirmationRoleSurvivesClassicWidthBudgetBeforeOrdinaryPriority() throws {
        let page = ActionFixture()
        page.trailing = [
            NavigationAction(id: "other", title: "其它", symbol: "star", priority: Int.max) {},
            NavigationAction(id: "done", title: "完成", symbol: "checkmark", role: .confirmation) {}
        ]
        host(page, presentation: .classic)
        page.view.bounds = CGRect(x: 0, y: 0, width: 320, height: 600)
        page.refreshScreenConfiguration()
        XCTAssertFalse(page.usesSystemNavigationActionLayout)
        XCTAssertTrue(page.visibleActionIDs.contains("done"))
        XCTAssertFalse(page.overflowActionIDs.contains("done"))
        XCTAssertEqual(items(page).first { $0.accessibilityIdentifier == "action.done" }?.style, .done)
        XCTAssertEqual(Set(page.visibleActionIDs + page.overflowActionIDs), ["other", "done"])
    }
    func testAlwaysVisibilityBypassesClassicWidthBudget() async throws {
        let page = ActionFixture()
        page.navigationPresentation = .classic
        var calls: [String] = []
        page.trailing = [
            NavigationAction(id: "ordinary", title: "普通动作", symbol: "star", priority: Int.max) { calls.append("ordinary") },
            NavigationAction(id: "required", title: "必须一直显示", visibility: .always) { calls.append("required") }
        ]
        let root = ActionFixture()
        root.navigationPresentation = .classic
        root.trailing = page.trailing
        let nav = BoneNavigationController(rootViewController: root)
        nav.navigationBarPresentation = .classic
        let mount = try await MountedShellNavigation(nav, width: 320)
        defer { mount.unmount() }
        await mount.layout()
        // 同宽根页没有返回键，另一侧的空位足以同时显示这两个动作。
        XCTAssertEqual(root.visibleActionIDs, ["ordinary", "required"])
        XCTAssertTrue(root.overflowActionIDs.isEmpty)
        nav.pushViewController(page, animated: false)
        await mount.layout()
        XCTAssertFalse(page.usesSystemNavigationActionLayout)
        XCTAssertEqual(page.visibleActionIDs, ["required"])
        XCTAssertEqual(page.overflowActionIDs, ["ordinary"])
        let bar = try XCTUnwrap(nav.classicNavigationBarView)
        let required = try XCTUnwrap(bar.subviews.first { $0.accessibilityIdentifier == "action.required" })
        let more = try XCTUnwrap(bar.subviews.first { $0.accessibilityIdentifier == "shell.overflow" } as? UIButton)
        let hit = try mount.hitButton(atCenterOf: required)
        XCTAssertTrue(hit === required)
        hit.sendActions(for: .touchUpInside)
        trigger(try XCTUnwrap(more.menu?.children.first as? UIAction))
        XCTAssertEqual(calls, ["required", "ordinary"])
        mount.record("width=\(bar.bounds.width) required=\(required.frame) more=\(more.frame) calls=\(calls)")

        // 同一页、同一槽宽，仅撤销 always，普通优先级排序就会把较宽的文字动作移进菜单。
        page.trailing[1].visibility = .automatic
        page.refreshScreenConfiguration()
        await mount.layout()
        XCTAssertEqual(page.visibleActionIDs, ["ordinary"])
        XCTAssertEqual(page.overflowActionIDs, ["required"])
    }

    func testAlwaysVisibilityPinsTrailingActionInNativeLayout() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("Native groups require iOS 27") }
        let page = ActionFixture()
        page.leading = [
            NavigationAction(id: "leading.required", title: "必须显示在前侧", visibility: .always) {}
        ]
        page.trailing = [
            NavigationAction(id: "ordinary", title: "普通", symbol: "star") {},
            NavigationAction(id: "required", title: "必须显示", symbol: "circle", visibility: .always) {}
        ]
        host(page)

        XCTAssertEqual(
            page.navigationItem.trailingItemGroups.flatMap(\.barButtonItems).map(\.accessibilityIdentifier),
            ["action.ordinary"]
        )
        XCTAssertEqual(
            page.navigationItem.leadingItemGroups.flatMap(\.barButtonItems).map(\.accessibilityIdentifier),
            ["action.leading.required"]
        )
        let leadingItem = try XCTUnwrap(page.navigationItem.leadingItemGroups.first?.barButtonItems.first)
        XCTAssertFalse(page.navigationItem.leadingItemGroups.first?.alwaysAvailable ?? true)
        XCTAssertEqual(leadingItem.visibilityPriority.rawValue, Int.max)
        let pinnedItem = try XCTUnwrap(page.navigationItem.pinnedTrailingGroup?.barButtonItems.first)
        XCTAssertEqual(pinnedItem.accessibilityIdentifier, "action.required")
        XCTAssertEqual(pinnedItem.visibilityPriority.rawValue, Int.max)
    }


    func testDuplicateIDsKeepFirstDeclarationAcrossRolesAndAtomicGroups() throws {
        var navigation = NavigationConfiguration()
        let confirm = NavigationAction(id: "confirm", title: "首项", role: .confirmation) {}
        let grouped = NavigationAction(id: "grouped", title: "组内取消", role: .cancellation) {}
        let cancel = NavigationAction(id: "cancel", title: "取消", role: .cancellation) {}
        let duplicate = NavigationAction(id: "confirm", title: "重复", role: .cancellation) {}
        navigation.leadingModules = [.button(confirm)]
        navigation.trailingModules = [
            .group(.init(id: "group", actions: [duplicate, grouped, grouped], itemSpacing: 9)),
            .button(cancel), .button(duplicate), .group(.init(id: "empty", actions: [grouped]))
        ]
        let resolved = navigation.resolvedModules()
        XCTAssertEqual(resolved.actions.map(\.id), ["confirm", "grouped", "cancel"])
        XCTAssertEqual(resolved.leading.flatMap(\.actions).map(\.id), ["cancel"])
        XCTAssertEqual(resolved.trailing.flatMap(\.actions).map(\.title), ["首项", "组内取消"])
        XCTAssertEqual(resolved.trailing.count, 2)
        guard case let .group(group) = resolved.trailing.last else { return XCTFail("应保留显式组") }
        XCTAssertEqual(group.id, "group")
        XCTAssertEqual(group.itemSpacing, 9)
    }

    func testSystemLayoutSubmitsEveryUniqueActionWithoutHorizontalPruning() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("System action layout requires iOS 27") }
        let page = ActionFixture()
        page.trailing = (0..<12).map { index in
            NavigationAction(id: "item.\(index)", title: "操作 \(index)", symbol: "star", priority: index) {}
        }
        page.trailing.append(NavigationAction(id: "item.0", title: "重复项", priority: Int.max) {})
        host(page)
        page.view.bounds = CGRect(x: 0, y: 0, width: 240, height: 400)
        page.viewDidLayoutSubviews()
        XCTAssertTrue(page.usesSystemNavigationActionLayout)
        XCTAssertEqual(page.visibleActionIDs, (0..<12).map { "item.\($0)" })
        XCTAssertTrue(page.overflowActionIDs.isEmpty, "UIKit owns overflow; this array only records SDK decisions")
        XCTAssertEqual(page.navigationItem.trailingItemGroups.count, 12)
        XCTAssertTrue(page.navigationItem.trailingItemGroups.allSatisfy(\.alwaysAvailable))
        XCTAssertFalse(items(page).contains { $0.accessibilityIdentifier == "shell.overflow" })
        XCTAssertEqual(items(page).first?.title, "操作 0", "Duplicate IDs retain the first declaration")
        XCTAssertEqual(items(page).map(\.visibilityPriority.rawValue), Array(0..<12))
    }

    func testRolesRouteCancellationLeadingAndOnlyFirstConfirmationIsPinned() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("Native groups require iOS 27") }
        let page = ActionFixture()
        page.leading = [NavigationAction(id: "done", title: "完成", symbol: "checkmark", role: .confirmation) {}]
        page.trailing = [
            NavigationAction(id: "close", title: "关闭", symbol: "xmark", role: .cancellation) {},
            NavigationAction(id: "share", title: "分享", symbol: "square.and.arrow.up") {},
            NavigationAction(id: "save", title: "另存", symbol: "square.and.arrow.down", role: .confirmation) {}
        ]
        host(page)
        XCTAssertEqual(page.navigationItem.leadingItemGroups.flatMap(\.barButtonItems).map(\.accessibilityIdentifier), ["action.close"])
        XCTAssertEqual(page.navigationItem.pinnedTrailingGroup?.barButtonItems.map(\.accessibilityIdentifier), ["action.done"])
        XCTAssertEqual(page.navigationItem.trailingItemGroups.flatMap(\.barButtonItems).map(\.accessibilityIdentifier), ["action.share", "action.save"])
        XCTAssertFalse(page.navigationItem.hidesBackButton)
        XCTAssertEqual(Set(items(page).compactMap(\.accessibilityIdentifier)).count, 4)
    }

    func testResizePreservesNativeItemsGroupsAndMenuRepresentations() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("Native groups require iOS 27") }
        let page = ActionFixture()
        page.trailing = [NavigationAction(id: "share", title: "分享", symbol: "square.and.arrow.up") {}]
        host(page)
        let group = try XCTUnwrap(page.navigationItem.trailingItemGroups.first)
        let item = try XCTUnwrap(group.barButtonItems.first)
        let action = item.primaryAction
        let menu = item.menuRepresentation
        let content = page.contentView
        for size in [CGSize(width: 320, height: 500), CGSize(width: 900, height: 600), CGSize(width: 600, height: 900)] {
            page.view.bounds.size = size
            page.viewDidLayoutSubviews()
            XCTAssertTrue(page.navigationItem.trailingItemGroups.first === group)
            XCTAssertTrue(items(page).first === item)
            XCTAssertTrue(item.primaryAction === action)
            XCTAssertTrue(item.menuRepresentation === menu)
            XCTAssertTrue(page.contentView === content)
        }
    }

    func testRefreshingSameIDReusesItemAndInvokesOnlyLatestEnabledHandler() throws {
        let page = ActionFixture()
        var originalCalls = 0
        var latestCalls = 0
        page.trailing = [NavigationAction(id: "same", title: "原操作", symbol: "star") { originalCalls += 1 }]
        host(page)
        let item = try XCTUnwrap(items(page).first)
        let retainedAction = try XCTUnwrap(item.primaryAction)
        page.trailing = [NavigationAction(id: "same", title: "新操作", icon: .image(glyph()), role: .confirmation) { latestCalls += 1 }]
        for _ in 0..<3 { page.refreshScreenConfiguration() }
        XCTAssertTrue(items(page).first === item)
        XCTAssertEqual(item.title, "新操作")
        trigger(retainedAction)
        trigger(try XCTUnwrap(item.primaryAction))
        XCTAssertEqual(originalCalls, 0)
        XCTAssertEqual(latestCalls, 2)
        page.trailing[0].isEnabled = false
        page.refreshScreenConfiguration()
        trigger(retainedAction)
        trigger(try XCTUnwrap(item.primaryAction))
        XCTAssertEqual(latestCalls, 2)
        XCTAssertFalse(item.isEnabled)
        if #available(iOS 16.0, *) {
            let representation = try XCTUnwrap(item.menuRepresentation as? UIAction)
            XCTAssertTrue(representation.attributes.contains(.disabled))
        }
    }

    func testRemovedActionReleasesHandlerAndRetainedMenuCannotExecuteIt() throws {
        let page = ActionFixture()
        var token: HandlerToken? = HandlerToken()
        weak var releasedToken = token
        page.trailing = [NavigationAction(id: "removed", title: "删除", symbol: "trash") { [captured = token] in
            captured?.calls += 1
        }]
        host(page)
        let retainedAction = try XCTUnwrap(items(page).first?.primaryAction)
        token = nil
        XCTAssertNotNil(releasedToken)
        page.trailing = []
        page.refreshScreenConfiguration()
        XCTAssertNil(releasedToken, "Removing an action releases the captured business callback")
        trigger(retainedAction)
        XCTAssertTrue(items(page).isEmpty)
        XCTAssertTrue(page.visibleActionIDs.isEmpty)
        XCTAssertTrue(page.overflowActionIDs.isEmpty)
    }

    func testSwitchingClassicAndNativeClearsPinnedGroupsAndKeepsInputAndItem() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("Native groups require iOS 27") }
        let page = ActionFixture()
        page.trailing = [NavigationAction(id: "done", title: "完成", symbol: "checkmark", role: .confirmation) {}]
        host(page)
        let item = try XCTUnwrap(items(page).first)
        let input = UITextField()
        input.text = "保留输入"
        page.contentView.addSubview(input)
        let content = page.contentView
        for _ in 0..<3 {
            page.navigationPresentation = .classic
            page.refreshScreenConfiguration()
            XCTAssertFalse(page.usesSystemNavigationActionLayout)
            XCTAssertNil(page.navigationItem.pinnedTrailingGroup)
            XCTAssertTrue(items(page).first === item)
            page.navigationPresentation = .system
            page.refreshScreenConfiguration()
            XCTAssertTrue(page.usesSystemNavigationActionLayout)
            XCTAssertEqual(page.navigationItem.pinnedTrailingGroup?.barButtonItems.count, 1)
            XCTAssertTrue(items(page).first === item)
            XCTAssertTrue(page.contentView === content)
            XCTAssertEqual(input.text, "保留输入")
            XCTAssertEqual(retainedNavigation?.viewControllers.count, 1)
        }
    }

    func testSidebarOverrideUpdatesAndReturnsToSystemOnSameItem() throws {
        guard #available(iOS 27.1, *) else { throw XCTSkip("Sidebar preferences require iOS 27.1") }
        let page = ActionFixture()
        page.trailing = [NavigationAction(id: "sidebar", title: "方向", symbol: "star", priority: Int.min) {}]
        host(page)
        let item = try XCTUnwrap(items(page).first)
        let pairs: [(ShellNavigationSidebarBehavior, UIBarButtonItem.AxisBehavior)] = [
            (.disabled, .horizontalOnly), (.preferred, .verticalPreferred), (.system, .automatic)
        ]
        for (declared, expected) in pairs {
            page.trailing[0].sidebarBehavior = declared
            page.refreshScreenConfiguration()
            XCTAssertTrue(items(page).first === item)
            XCTAssertEqual(item.axisBehavior, expected)
            XCTAssertEqual(item.visibilityPriority.rawValue, Int.min)
        }
    }

    func testGroupSidebarBehaviorOverridesMemberActions() throws {
        guard #available(iOS 27.1, *) else { throw XCTSkip("Sidebar preferences require iOS 27.1") }
        let page = ActionFixture()
        let member = NavigationAction(id: "member", title: "组内动作", navButton: .init(),
                                      icon: .systemSymbol("star"), sidebarBehavior: .preferred) {}
        page.trailingGroups = [NavigationButtonGroup(id: "tools", actions: [member], sidebarBehavior: .disabled)]
        page.trailing = [NavigationAction(id: "single", title: "独立动作", symbol: "plus",
                                          sidebarBehavior: .preferred) {}]
        host(page)
        let groupItem = try XCTUnwrap(items(page).first { $0.accessibilityIdentifier == "action.member" })
        let singleItem = try XCTUnwrap(items(page).first { $0.accessibilityIdentifier == "action.single" })
        XCTAssertEqual(groupItem.axisBehavior, .horizontalOnly)
        XCTAssertEqual(singleItem.axisBehavior, .verticalPreferred)
        let cluster = try XCTUnwrap(groupItem.customView as? ShellNavButtonCluster)
        XCTAssertFalse(cluster.tracksNativeSidebarPlacement, "A disabled module must not follow the sidebar")

        page.trailingGroups = [NavigationButtonGroup(id: "tools", actions: [member], sidebarBehavior: .preferred)]
        page.refreshScreenConfiguration()
        let preferredItem = try XCTUnwrap(items(page).first { $0.accessibilityIdentifier == "action.member" })
        XCTAssertEqual(preferredItem.axisBehavior, .verticalPreferred)
        XCTAssertTrue(try XCTUnwrap(preferredItem.customView as? ShellNavButtonCluster).tracksNativeSidebarPlacement)
    }

    func testSizeClassChangesPreserveNativeActionAndMenuIdentity() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("Native layout requires iOS 27") }
        let page = ActionFixture()
        page.trailing = [NavigationAction(id: "stable", title: "稳定动作", symbol: "star") {}]
        host(page)
        let item = try XCTUnwrap(items(page).first)
        let primary = item.primaryAction
        let representation = item.menuRepresentation
        let previous = UITraitCollection(traitsFrom: [page.traitCollection,
            UITraitCollection(horizontalSizeClass: page.traitCollection.horizontalSizeClass == .regular ? .compact : .regular),
            UITraitCollection(verticalSizeClass: page.traitCollection.verticalSizeClass == .regular ? .compact : .regular)])
        page.traitCollectionDidChange(previous)
        XCTAssertTrue(items(page).first === item)
        XCTAssertTrue(item.primaryAction === primary)
        XCTAssertTrue(item.menuRepresentation === representation)
        page.trailing[0].title = "已更新动作"
        page.refreshScreenConfiguration()
        XCTAssertTrue(items(page).first === item)
        XCTAssertEqual(item.primaryAction?.title, "已更新动作")
    }

    func testClassicContainersDisableVerticalBarsForOrdinaryControllers() throws {
        guard #available(iOS 27.1, *) else { throw XCTSkip("Vertical bars require iOS 27.1") }
        let ordinary = UIViewController()
        let navigation = BoneNavigationController(rootViewController: ordinary)
        navigation.navigationBarPresentation = .classic
        XCTAssertEqual(navigation.preferredVerticalBarBehavior, .disabled)
        XCTAssertNil(navigation.childForPreferredVerticalBarBehavior)
        navigation.navigationBarPresentation = .system
        XCTAssertEqual(navigation.preferredVerticalBarBehavior, .automatic)
        XCTAssertTrue(navigation.childForPreferredVerticalBarBehavior === ordinary)

        let tabs = BoneTabBarController(tabs: [ShellTab(id: "ordinary", title: "普通页", symbol: "star", root: UIViewController())])
        tabs.tabBarPresentation = .classic
        XCTAssertEqual(tabs.preferredVerticalBarBehavior, .disabled)
        XCTAssertNil(tabs.childForPreferredVerticalBarBehavior)
        tabs.tabBarPresentation = .system
        XCTAssertEqual(tabs.preferredVerticalBarBehavior, .automatic)
        XCTAssertTrue(tabs.childForPreferredVerticalBarBehavior === tabs.selectedViewController)
    }

    private func host(_ page: ActionFixture, presentation: ShellNavigationBarPresentation = .system) {
        page.navigationPresentation = presentation
        let navigation = BoneNavigationController(rootViewController: page)
        retainedNavigation = navigation
        navigation.loadViewIfNeeded()
        navigation.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        page.loadViewIfNeeded()
        page.view.bounds = CGRect(x: 0, y: 0, width: 390, height: 650)
        page.refreshScreenConfiguration()
    }

    private func items(_ page: ActionFixture) -> [UIBarButtonItem] {
        if #available(iOS 27.0, *), page.usesSystemNavigationActionLayout {
            return page.navigationItem.leadingItemGroups.flatMap(\.barButtonItems)
                + page.navigationItem.trailingItemGroups.flatMap(\.barButtonItems)
                + (page.navigationItem.pinnedTrailingGroup?.barButtonItems ?? [])
        }
        return ((page.navigationItem.leftBarButtonItems ?? []) + (page.navigationItem.rightBarButtonItems ?? []))
            .filter { $0.accessibilityIdentifier != "shell.overflow" }
    }

    private func trigger(_ action: UIAction) {
        let button = UIButton(type: .system)
        button.addAction(action, for: .touchUpInside)
        button.sendActions(for: .touchUpInside)
    }

    private func glyph() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
            UIColor.systemOrange.setFill()
            UIBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 18, height: 18)).fill()
        }
    }
}

@MainActor
private final class ActionFixture: BoneViewController {
    var leading: [NavigationAction] = []
    var trailing: [NavigationAction] = []
    var trailingGroups: [NavigationButtonGroup] = []
    var navigationPresentation: ShellNavigationBarPresentation = .system
    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigationBarPresentation = navigationPresentation
        screen.navigation.title = "动作适配"
        screen.navigation.leadingModules = leading.map { .button($0) }
        screen.navigation.trailingModules = trailing.map { .button($0) } + trailingGroups.map { .group($0) }
    }
}

@MainActor
private final class HandlerToken {
    var calls = 0
}

@MainActor
final class NavigationMenuProviderTests: XCTestCase {
    private var retainedNavigation: BoneNavigationController?

    func testMenuBecomesStyledButtonAndThenPlainActionWithoutStaleMenu() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("System menu requires iOS 16") }
        let page = MenuFixture()
        var calls: [String] = []
        let menu = NavigationAction.menu(id: "more", title: "更多", icon: .systemSymbol("ellipsis"),
                                         fallback: { calls.append("fallback") }) { UIMenu(children: []) }
        page.trailing = [menu]
        host(page)
        let item = try XCTUnwrap(items(page).first)
        XCTAssertNotNil(item.menu)
        XCTAssertNil(item.customView)
        page.trailing = [NavigationAction(id: "more", title: "添加", icon: .systemSymbol("plus"),
            style: .init(size: .circle, material: .systemGlass)) { calls.append("add") }]
        page.refreshScreenConfiguration()
        XCTAssertNil(item.menu)
        let cluster = try XCTUnwrap(item.customView as? ShellNavButtonCluster)
        try XCTUnwrap(cluster.buttons.first).sendActions(for: .primaryActionTriggered)
        XCTAssertEqual(calls, ["add"])
        page.trailing = [menu]
        page.refreshScreenConfiguration()
        XCTAssertNotNil(item.menu)
        XCTAssertNil(item.customView)
        page.trailing = [NavigationAction(id: "more", title: "完成") { calls.append("done") }]
        page.refreshScreenConfiguration()
        XCTAssertNil(item.menu)
        XCTAssertNotNil(item.primaryAction)
        XCTAssertTrue(items(page).first === item)
    }

    func testGroupUsesItsOwnPolicyRegardlessOfWhichMemberHasAStyle() throws {
        let page = MenuFixture()
        let plain = NavigationAction(id: "plain", title: "A", priority: 100, visibility: .always, role: .confirmation) {}
        let styled = NavigationAction(id: "styled", title: "B", style: .init(size: .circle, material: .solid),
                                      sidebarStyle: .init(material: .systemGlass), priority: -50) {}
        host(page)
        for members in [[plain, styled], [styled, plain], [plain]] {
            let group = NavigationButtonGroup(id: "tools", actions: members, material: .systemGlass,
                                              priority: 7, visibility: .automatic)
            let run = try XCTUnwrap(ShellNavButtonRun.collect([.group(group)], moduleSpacing: 0).first)
            XCTAssertEqual(run.layoutAction.priority, 7)
            XCTAssertEqual(run.layoutAction.visibility, .automatic)
            XCTAssertEqual(run.layoutAction.role, .normal)
            page.trailingGroups = [group]
            page.refreshScreenConfiguration()
            let item = try XCTUnwrap(items(page).first)
            let cluster = try XCTUnwrap(item.customView as? ShellNavButtonCluster)
            XCTAssertEqual(cluster.buttons.map(\.actionID), members.map(\.id))
            XCTAssertEqual(cluster.subviews.compactMap { $0 as? ShellGlassView }.filter { !$0.isHidden }.count, 1)
            for button in cluster.buttons {
                for vertical in [false, true] {
                    button.setVertical(vertical)
                    XCTAssertTrue(button.subviews.compactMap { $0 as? ShellGlassView }.allSatisfy(\.isHidden))
                }
            }
            if #available(iOS 27.0, *), page.usesSystemNavigationActionLayout {
                XCTAssertNil(page.navigationItem.pinnedTrailingGroup)
                XCTAssertEqual(item.visibilityPriority.rawValue, 7)
            }
        }
    }

    /// 带 menuProvider 的单项动作由系统 item 承载菜单：不挂 customView，图标与标题仍来自动作。
    func testMenuProviderActionIsCarriedBySystemItemWithoutCustomView() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIBarButtonItem.menu requires iOS 16") }
        let page = MenuFixture()
        let image = glyph()
        page.trailing = [
            NavigationAction(id: "more", title: "更多",
                             navButton: .init(normal: .init(effect: .material(.systemGlass))),
                             icon: .image(image),
                             menuProvider: { UIMenu(children: [UIAction(title: "分享") { _ in }]) }) {}
        ]
        host(page)
        let item = try XCTUnwrap(items(page).first)
        XCTAssertNotNil(item.menu, "系统 item 应持有菜单入口")
        XCTAssertNil(item.customView, "菜单动作不再由自定义 cluster 承载")
        XCTAssertTrue(item.image === image, "图标沿用动作声明")
        XCTAssertEqual(item.accessibilityIdentifier, "action.more")
    }

    /// 刷新配置后重新读取 menuProvider：item 复用、菜单表示换成新实例；闭包在展开时才执行。
    func testMenuProviderIsReReadOnRefresh() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIBarButtonItem.menu requires iOS 16") }
        let page = MenuFixture()
        page.trailing = [
            NavigationAction(id: "more", title: "更多", symbol: "ellipsis", menuProvider: {
                UIMenu(children: [UIAction(title: "分享") { _ in }])
            }) {}
        ]
        host(page)
        let item = try XCTUnwrap(items(page).first)
        let firstMenu = try XCTUnwrap(item.menu)

        page.refreshScreenConfiguration()
        XCTAssertTrue(items(page).first === item, "刷新复用同一 item")
        let secondMenu = try XCTUnwrap(item.menu)
        XCTAssertFalse(secondMenu === firstMenu, "刷新后用新读取的菜单替换表示")
        XCTAssertEqual(secondMenu.children.count, 1)
    }

    /// 普通动作与菜单动作混排时，普通动作仍走原路径。
    func testMixedMenuAndPlainActionsKeepTheirOwnCarriers() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIBarButtonItem.menu requires iOS 16") }
        let page = MenuFixture()
        var plainCalls = 0
        page.trailing = [
            NavigationAction(id: "search", title: "搜索", symbol: "magnifyingglass") { plainCalls += 1 },
            NavigationAction(id: "more", title: "更多", symbol: "ellipsis",
                             menuProvider: { UIMenu(children: [UIAction(title: "分享") { _ in }]) }) {}
        ]
        host(page)
        // UIKit 把 rightBarButtonItems 的首项放在最外侧，SDK 逆序提交以保持视觉输入顺序。
        let all = items(page)
        XCTAssertEqual(Set(all.map(\.accessibilityIdentifier)), ["action.search", "action.more"])
        let search = try XCTUnwrap(all.first { $0.accessibilityIdentifier == "action.search" })
        let more = try XCTUnwrap(all.first { $0.accessibilityIdentifier == "action.more" })
        XCTAssertNil(search.menu, "普通动作不挂菜单")
        XCTAssertNotNil(search.primaryAction, "普通动作仍以 primaryAction 承载回调")
        XCTAssertNotNil(more.menu)
        XCTAssertNil(more.customView)
        let button = UIButton(type: .system)
        button.addAction(try XCTUnwrap(search.primaryAction), for: .touchUpInside)
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(plainCalls, 1)
    }

    /// 按钮组内不承载菜单：组内动作仍由 SDK 聚合为组菜单或回调。
    func testGroupMembersIgnoreMenuProvider() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("UIBarButtonItem.menu requires iOS 16") }
        let page = MenuFixture()
        page.trailingGroups = [
            NavigationButtonGroup(id: "tools", actions: [
                NavigationAction(id: "a", title: "A", symbol: "star",
                                 menuProvider: { UIMenu(children: [UIAction(title: "x") { _ in }]) }) {},
                NavigationAction(id: "b", title: "B", symbol: "star") {}
            ])
        ]
        host(page)
        let group = try XCTUnwrap(items(page).first)
        // 组菜单由 SDK 从成员生成，不使用成员自己的 menuProvider。
        if #available(iOS 27.0, *) {
            let inline = try XCTUnwrap(group.menuRepresentation as? UIMenu)
            let titles = inline.children.compactMap { ($0 as? UIAction)?.title }
            XCTAssertEqual(titles, ["A", "B"])
        } else {
            let inline = try XCTUnwrap(group.menuRepresentation as? UIMenu)
            let titles = inline.children.compactMap { ($0 as? UIAction)?.title }
            XCTAssertEqual(titles, ["A", "B"])
        }
    }

    private func host(_ page: MenuFixture, presentation: ShellNavigationBarPresentation = .system) {
        page.navigationPresentation = presentation
        let navigation = BoneNavigationController(rootViewController: page)
        retainedNavigation = navigation
        navigation.loadViewIfNeeded()
        navigation.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        page.loadViewIfNeeded()
        page.view.bounds = CGRect(x: 0, y: 0, width: 390, height: 650)
        page.refreshScreenConfiguration()
    }

    private func items(_ page: MenuFixture) -> [UIBarButtonItem] {
        if #available(iOS 27.0, *), page.usesSystemNavigationActionLayout {
            return page.navigationItem.leadingItemGroups.flatMap(\.barButtonItems)
                + page.navigationItem.trailingItemGroups.flatMap(\.barButtonItems)
                + (page.navigationItem.pinnedTrailingGroup?.barButtonItems ?? [])
        }
        return ((page.navigationItem.leftBarButtonItems ?? []) + (page.navigationItem.rightBarButtonItems ?? []))
            .filter { $0.accessibilityIdentifier != "shell.overflow" }
    }

    private func glyph() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
            UIColor.systemOrange.setFill()
            UIBezierPath(ovalIn: CGRect(x: 2, y: 2, width: 18, height: 18)).fill()
        }
    }
}

@MainActor
private final class MenuFixture: BoneViewController {
    var trailing: [NavigationAction] = []
    var trailingGroups: [NavigationButtonGroup] = []
    var navigationPresentation: ShellNavigationBarPresentation = .system
    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigationBarPresentation = navigationPresentation
        screen.navigation.title = "菜单动作"
        screen.navigation.trailingModules = trailing.map { .button($0) } + trailingGroups.map { .group($0) }
    }
}
