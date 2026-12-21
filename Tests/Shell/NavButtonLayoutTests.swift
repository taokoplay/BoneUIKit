import XCTest
import UIKit
@testable import BoneShellKit

@MainActor
final class NavButtonLayoutTests: XCTestCase {
    func testAutomaticIconSizeDoesNotDependOnMaterial() throws {
        let button = ShellNavButtonHost()
        let cluster = ShellNavButtonCluster()
        let surface = try XCTUnwrap(button.subviews.compactMap { $0 as? ShellGlassView }.first)
        var action = NavigationAction(id: "search", title: "搜索", icon: .systemSymbol("magnifyingglass"),
                                      style: .init(contentInsets: .zero)) {}
        XCTAssertEqual(action.style?.size, .automatic)
        XCTAssertNil(action.style?.iconSize)
        for material: ShellMaterial? in [nil, .solid, .systemGlass] {
            action.style?.material = material
            button.update(action: action, textStyle: .init()) {}
            cluster.update(buttons: [button], spacing: 0, tracksNativePlacement: false)
            cluster.frame.size = cluster.intrinsicContentSize
            cluster.layoutIfNeeded()
            XCTAssertEqual(button.bounds.size, CGSize(width: 44, height: 44))
            XCTAssertEqual(surface.isHidden, material == nil)
        }
    }

    func testClassicOverflowUsesGroupVisibilityAndPriorityNotMemberRoles() {
        let page = NavButtonPage()
        let nav = BoneNavigationController(rootViewController: page)
        nav.navigationBarPresentation = .classic
        nav.loadViewIfNeeded()
        page.loadViewIfNeeded()
        page.view.bounds.size = CGSize(width: 240, height: 650)
        let a = NavigationAction(id: "a", title: "A", style: .init(size: .circle),
                                 priority: 100, visibility: .always, role: .confirmation) {}
        let b = NavigationAction(id: "b", title: "B", style: .init(size: .circle)) {}
        let tail = NavigationAction(id: "tail", title: "C", style: .init(size: .circle), priority: 5) {}
        for members in [[a, b], [b, a]] {
            var group = NavigationButtonGroup(id: "tools", actions: members, priority: 1)
            page.modules = [.group(group), .button(tail)]
            page.refreshScreenConfiguration()
            XCTAssertEqual(page.visibleActionIDs, ["tail"])
            XCTAssertEqual(page.overflowActionIDs, members.map(\.id))
            group.visibility = .always
            page.modules = [.group(group), .button(tail)]
            page.refreshScreenConfiguration()
            XCTAssertEqual(page.visibleActionIDs, members.map(\.id))
            XCTAssertEqual(page.overflowActionIDs, ["tail"])
        }
        withExtendedLifetime(nav) {}
    }

    func testExplicitModulesKeepGroupAtomicAndUseGroupMaterial() throws {
        var filter = action("filter")
        filter.priority = 100
        filter.navButton?.normal.effect = .material(.systemGlass)
        var search = action("search")
        search.priority = -100
        search.navButton?.normal.effect = .material(.systemGlass)
        let more = action("more")
        let group = NavigationButtonGroup(
            id: "tools",
            actions: [filter, search],
            itemSpacing: 5,
            material: .systemGlass
        )
        let runs = ShellNavButtonRun.collect(
            [.group(group), .button(more)],
            moduleSpacing: 12
        )
        XCTAssertEqual(runs.map { $0.actions.map(\.id) }, [["filter", "search"], ["more"]])
        XCTAssertEqual(runs[0].groupID, "tools")
        XCTAssertEqual(runs[0].itemSpacing, 5)
        XCTAssertEqual(runs[0].moduleSpacingAfter, 12)
        XCTAssertNil(runs[1].groupID)

        let page = NavButtonPage()
        page.modules = [.group(group)]
        let nav = BoneNavigationController(rootViewController: page)
        nav.navigationBarPresentation = .classic
        nav.loadViewIfNeeded()
        page.loadViewIfNeeded()
        page.view.bounds.size = CGSize(width: 640, height: 640)
        page.refreshScreenConfiguration()
        let item = try XCTUnwrap(page.navigationItem.rightBarButtonItems?.first as? ShellNavigationBarItem)
        let cluster = try XCTUnwrap(item.classicSlot)
        XCTAssertTrue(cluster.subviews.contains { $0 is ShellGlassView })
        XCTAssertTrue(cluster.buttons.allSatisfy { button in
            button.subviews.compactMap { $0 as? UIVisualEffectView }.isEmpty
        })
        withExtendedLifetime(nav) {}
    }
    func testModuleSpacingIsExactBetweenCompatibilityModuleFrames() async throws {
        if #available(iOS 27.0, *) { throw XCTSkip("Compatibility spacing test runs below iOS 27") }
        for direction: UIUserInterfaceLayoutDirection in [.leftToRight, .rightToLeft] {
            let page = NavButtonPage()
            var calls: [String] = []
            func button(_ id: String) -> NavigationAction {
                action(id, width: 44) { calls.append(id) }
            }
            page.modules = [
                .group(NavigationButtonGroup(id: "tools", actions: [button("filter"), button("search")],
                                             itemSpacing: 5, material: .systemGlass)),
                .button(button("more"))
            ]
            let nav = BoneNavigationController(rootViewController: page)
            nav.navigationBarPresentation = .system
            let mount = try await MountedShellNavigation(nav, width: 375, direction: direction)
            defer { mount.unmount() }
            await mount.layout()

            let items = page.navigationItem.rightBarButtonItems ?? []
            let clusters = items.compactMap { $0.customView as? ShellNavButtonCluster }
            XCTAssertEqual(clusters.count, 2)
            let group = try XCTUnwrap(clusters.first { $0.buttons.count == 2 })
            let single = try XCTUnwrap(clusters.first { $0.buttons.count == 1 })
            let surface = try XCTUnwrap(group.subviews.compactMap { $0 as? ShellGlassView }.first { !$0.isHidden })
            let title = try XCTUnwrap(single.buttons.first?.titleLabel)
            let groupFrame = surface.convert(surface.bounds, to: nav.navigationBar)
            let singleFrame = title.convert(title.bounds, to: nav.navigationBar)
            let gap = direction == .rightToLeft ? groupFrame.minX - singleFrame.maxX : singleFrame.minX - groupFrame.maxX
            XCTAssertEqual(nav.navigationBar.effectiveUserInterfaceLayoutDirection, direction)
            XCTAssertEqual(group.effectiveUserInterfaceLayoutDirection, direction)
            XCTAssertEqual(gap, 12, accuracy: 0.1, "group=\(groupFrame) single=\(singleFrame)")
            for button in group.buttons + single.buttons {
                let label = try XCTUnwrap(button.titleLabel)
                let hit = try mount.hitButton(atCenterOf: label)
                XCTAssertTrue(hit === button)
                hit.sendActions(for: .primaryActionTriggered)
            }
            XCTAssertEqual(calls, ["filter", "search", "more"])
            mount.record("\(direction) group=\(groupFrame) single=\(singleFrame) gap=\(gap) calls=\(calls)")
        }
    }

    func testExplicitModulesSubmitOneNativeGroupPerModule() throws {
        guard #available(iOS 27.0, *) else { throw XCTSkip("Native module groups require iOS 27") }
        var filter = action("filter")
        filter.navButton?.normal.effect = .material(.systemGlass)
        var search = action("search")
        search.navButton?.normal.effect = .material(.systemGlass)
        let group = NavigationButtonGroup(
            id: "tools",
            actions: [filter, search],
            itemSpacing: 5,
            material: .systemGlass
        )
        let page = NavButtonPage()
        var more = action("more")
        more.navButton?.normal.effect = .material(.systemGlass)
        page.modules = [.group(group), .button(more)]
        let nav = BoneNavigationController(rootViewController: page)
        nav.navigationBarPresentation = .system
        nav.loadViewIfNeeded()
        page.loadViewIfNeeded()
        page.view.bounds.size = CGSize(width: 900, height: 650)
        page.refreshScreenConfiguration()
        XCTAssertTrue(page.usesSystemNavigationActionLayout)
        XCTAssertEqual(page.navigationItem.trailingItemGroups.count, 2)
        let item = try XCTUnwrap(page.navigationItem.trailingItemGroups.first?.barButtonItems.first)
        let cluster = try XCTUnwrap(item.customView as? ShellNavButtonCluster)
        XCTAssertTrue(cluster.buttons.allSatisfy { button in
            button.subviews.compactMap { $0 as? UIVisualEffectView }.isEmpty
        })
        XCTAssertTrue(item.hidesSharedBackground)
        let standaloneItem = try XCTUnwrap(page.navigationItem.trailingItemGroups[1].barButtonItems.first)
        let standaloneCluster = try XCTUnwrap(standaloneItem.customView as? ShellNavButtonCluster)
        XCTAssertTrue(standaloneItem.hidesSharedBackground)
        // 独立玻璃按钮的表面由 SDK 的 ShellGlassView 统一绘制，不再直接挂裸的 UIVisualEffectView。
        XCTAssertTrue(standaloneCluster.buttons.allSatisfy { button in
            button.subviews.contains { view in
                guard let surface = view as? ShellGlassView else { return false }
                return !surface.isHidden
            }
        })
        cluster.layoutIfNeeded()
        // 组表面始终是 SDK 的一整块 ShellGlassView：系统玻璃与回退材质只在裁剪和效果上不同。
        let surface = try XCTUnwrap(cluster.subviews.compactMap { $0 as? ShellGlassView }.first)
        XCTAssertFalse(surface.isHidden)
        XCTAssertGreaterThan(surface.layer.cornerRadius, 0)
        XCTAssertEqual(surface.contentView.layer.cornerRadius, surface.layer.cornerRadius)
        XCTAssertTrue(surface.contentView.layer.masksToBounds)
        if #available(iOS 26.0, *) { XCTAssertFalse(surface.layer.masksToBounds) }
        else { XCTAssertTrue(surface.layer.masksToBounds) }
        withExtendedLifetime(nav) {}
    }

    func testSystemGlassGroupIsOneContinuousSurfaceAcrossItsWholeModule() async throws {
        var bookmark = action("bookmark")
        bookmark.navButton?.normal.effect = .material(.systemGlass)
        var share = action("share")
        share.navButton?.normal.effect = .material(.systemGlass)
        let group = NavigationButtonGroup(id: "tools", actions: [bookmark, share],
                                          itemSpacing: 8, material: .systemGlass)
        let page = NavButtonPage()
        page.modules = [.group(group)]
        let nav = BoneNavigationController(rootViewController: page)
        nav.navigationBarPresentation = .system
        let mount = try await MountedShellNavigation(nav, width: 375)
        defer { mount.unmount() }
        await mount.layout()
        let item = try XCTUnwrap(page.trailingBarItems.first)
        let cluster = try XCTUnwrap(item.customView as? ShellNavButtonCluster)
        XCTAssertTrue(cluster.window === mount.window)
        XCTAssertEqual(cluster.buttons.map(\.actionID), ["bookmark", "share"])
        // 组只画一整块表面：组内没有分隔线，多个玻璃元素相接会凹下或叠出暗带。
        let surfaces = cluster.subviews.compactMap { $0 as? ShellGlassView }.filter { !$0.isHidden }
        XCTAssertEqual(surfaces.count, 1)
        XCTAssertTrue(cluster.subviews.compactMap { $0 as? UIVisualEffectView }.isEmpty)
        let surface = try XCTUnwrap(surfaces.first)
        // 表面覆盖整个模块可见范围（含两侧 44 pt 触控补偿），内部按钮不再各自带表面。
        XCTAssertEqual(surface.frame, cluster.bounds)
        XCTAssertGreaterThan(surface.bounds.width, 2 * 44)
        XCTAssertGreaterThanOrEqual(surface.bounds.height, 32)
        let onBar = surface.convert(surface.bounds, to: nav.navigationBar)
        let first = try XCTUnwrap(cluster.buttons.first)
        let last = try XCTUnwrap(cluster.buttons.last)
        let gap = last.frame.minX - first.frame.maxX
        XCTAssertEqual(gap, 8, accuracy: 0.5)
        mount.record("group=\(onBar) buttons=\(cluster.buttons.map(\.frame)) innerGap=\(gap) surfaces=\(surfaces.count)")
        XCTAssertTrue(cluster.buttons.allSatisfy { button in
            button.subviews.compactMap { $0 as? ShellGlassView }.allSatisfy(\.isHidden)
        })
        // 胶囊圆角等于厚度的一半，整条轮廓是一条直线边而不是凹口。
        XCTAssertEqual(surface.layer.cornerRadius, surface.frame.height / 2, accuracy: 0.5)
        // 组内按钮在胶囊里左右对称，图标不会偏向一端。
        XCTAssertEqual(first.frame.minX, surface.frame.maxX - last.frame.maxX, accuracy: 0.5)
        if #available(iOS 26.0, *) {
            XCTAssertTrue(item.hidesSharedBackground)
            XCTAssertEqual(surface.resolution.resolved, .systemGlass)
            XCTAssertFalse(surface.layer.masksToBounds, "System glass draws its highlight outside its bounds")
        }
    }

    func testGroupSurfaceAndItsIconsFollowTheModuleOffset() throws {
        // 模块间距归一化只做视觉校正：组的胶囊与组内图标必须一起平移，槽位（触控区）不动。
        // 此前组的胶囊完全不参与偏移，导致独立按钮平移、组原地不动，末位按钮的胶囊被推出槽位。
        let bookmark = NavigationAction(id: "bookmark", title: "标记",
                                        navButton: .init(normal: .init(size: .preferred(.init(width: 44, height: 44)))),
                                        icon: .systemSymbol("bookmark")) {}
        let share = NavigationAction(id: "share", title: "分享",
                                     navButton: .init(normal: .init(size: .preferred(.init(width: 44, height: 44)))),
                                     icon: .systemSymbol("square.and.arrow.up")) {}
        let buttons = [bookmark, share].map { action -> ShellNavButtonHost in
            let button = ShellNavButtonHost(frame: .zero)
            button.update(action: action, textStyle: ShellTextStyle(), perform: {})
            return button
        }
        let cluster = ShellNavButtonCluster()
        cluster.update(buttons: buttons, spacing: 8, tracksNativePlacement: false, groupMaterial: .systemGlass)
        cluster.frame = CGRect(x: 0, y: 0, width: 96, height: 44)
        cluster.layoutIfNeeded()
        let surface = try XCTUnwrap(cluster.subviews.compactMap { $0 as? ShellGlassView }.first)
        let baseSlots = buttons.map(\.frame)
        let baseIcons = buttons.map { $0.imageView?.frame.minX ?? 0 }

        for offset in [6, -6] as [CGFloat] {
            cluster.setModuleVisualOffset(offset)
            cluster.layoutIfNeeded()
            XCTAssertEqual(surface.frame.minX, offset, accuracy: 0.5, "surface offset=\(offset)")
            XCTAssertEqual(surface.frame.width, 96, accuracy: 0.5)
            for (index, button) in buttons.enumerated() {
                XCTAssertEqual(button.frame, baseSlots[index],
                               "Slots stay put; only the visual surface moves")
                XCTAssertEqual(button.imageView?.frame.minX ?? 0, baseIcons[index] + offset, accuracy: 0.5,
                               "Icons must follow the surface, offset=\(offset)")
            }
            XCTAssertEqual(cluster.moduleVisualBounds.minX, offset, accuracy: 0.5)
        }
    }

    func testVerticalGroupUsesSquareItemsAsWideAsTheGroup() throws {
        // 侧栏里按钮组整体竖排：每个按钮与组玻璃同宽、并且是正方形，不额外加内边距。
        // 图标大小因此完全由调用方的 `iconSize` / `contentInsets` 控制。
        let bookmark = NavigationAction(id: "bookmark", title: "标记",
                                        navButton: .init(normal: .init(size: .preferred(.init(width: 44, height: 44)),
                                                                       iconSize: .init(width: 20, height: 20))),
                                        icon: .systemSymbol("bookmark")) {}
        let share = NavigationAction(id: "share", title: "分享",
                                     navButton: .init(normal: .init(size: .preferred(.init(width: 44, height: 44)),
                                                                    iconSize: .init(width: 20, height: 20))),
                                     icon: .systemSymbol("square.and.arrow.up")) {}
        let buttons = [bookmark, share].map { action -> ShellNavButtonHost in
            let button = ShellNavButtonHost(frame: .zero)
            button.update(action: action, textStyle: ShellTextStyle(), perform: {})
            return button
        }
        let cluster = ShellNavButtonCluster()
        cluster.update(buttons: buttons, spacing: 8, tracksNativePlacement: false, groupMaterial: .systemGlass)
        cluster.setVerticalForLayoutTesting(true)
        cluster.layoutIfNeeded()
        let surface = try XCTUnwrap(cluster.subviews.compactMap { $0 as? ShellGlassView }.first)
        // 玻璃宽 = 侧轨槽位 44 + 4；组高 = 两枚 48 方形 + 组内净距 8。
        XCTAssertEqual(surface.frame.width, 48, accuracy: 0.5)
        XCTAssertEqual(surface.frame.height, 48 * 2 + 8, accuracy: 0.5)
        for button in buttons {
            XCTAssertEqual(button.frame.width, 48, accuracy: 0.5, "\(button.actionID) 与组同宽")
            XCTAssertEqual(button.frame.height, 48, accuracy: 0.5, "\(button.actionID) 为正方形")
            XCTAssertEqual(button.frame.minX, surface.frame.minX, accuracy: 0.5, "左右无内边距")
        }
        // 上下两端也不留额外内边距：首枚贴玻璃顶端，末枚贴底端。
        XCTAssertEqual(buttons[0].frame.minY, surface.frame.minY, accuracy: 0.5)
        XCTAssertEqual(buttons[1].frame.maxY, surface.frame.maxY, accuracy: 0.5)
        // 组内按钮不自带表面，由组表面统一绘制。
        for button in buttons {
            let own = button.subviews.compactMap { $0 as? ShellGlassView }.first
            XCTAssertTrue(own?.isHidden ?? true, "\(button.actionID) must not paint its own surface")
        }
        // 图标仍按用户声明的 20×20 绘制，不随按钮变大而拉伸。
        let glyph = try XCTUnwrap(buttons[0].imageView)
        XCTAssertLessThanOrEqual(glyph.frame.width, 20.5)
        XCTAssertLessThanOrEqual(glyph.frame.height, 20.5)
        XCTAssertGreaterThan(glyph.frame.width, 5)
    }

    func testCircleIgnoresContentAndInsetsAndKeepsTheOriginalImageSize() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 18, height: 12)).image { _ in }
        let button = ShellNavButtonHost()
        let cluster = ShellNavButtonCluster()
        let surface = try XCTUnwrap(button.subviews.compactMap { $0 as? ShellGlassView }.first)
        let styles: [NavigationButtonStyle] = [
            .init(size: .circle, material: .systemGlass),
            .init(size: .circle, iconSize: CGSize(width: 90, height: 80), contentInsets: .zero, material: .solid),
            .init(size: .circle, contentInsets: .init(top: 1, leading: 8, bottom: 5, trailing: 12),
                  material: .frostedGlass, content: .custom(revision: 0) {
                      UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 36))
                  })
        ]
        for (index, style) in styles.enumerated() {
            let action = NavigationAction(id: "back", title: "返回", icon: .image(image), style: style) {}
            button.update(action: action, textStyle: .init()) {}
            cluster.update(buttons: [button], spacing: 0, tracksNativePlacement: false)
            XCTAssertEqual(cluster.intrinsicContentSize, CGSize(width: 44, height: 44))
            for width: CGFloat in [44, 32] {
                cluster.frame.size = CGSize(width: width, height: 44)
                cluster.layoutIfNeeded()
                button.layoutIfNeeded()
                XCTAssertEqual(surface.bounds.size, CGSize(width: width, height: width))
                XCTAssertEqual(surface.layer.cornerRadius, width / 2)
                XCTAssertEqual(cluster.touchRect(for: button)?.height, 44)
                if index == 0 && width == 44 { XCTAssertEqual(button.imageView?.frame.size, image.size) }
            }
        }
    }

    func testCustomFrameOnlyShrinksProportionallyAndNeverPadsToBarThickness() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        defer { window.isHidden = true }
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 0, width: 390, height: 58))
        window.addSubview(bar)
        window.makeKeyAndVisible()
        let button = ShellNavButtonHost()
        let cluster = ShellNavButtonCluster()
        cluster.navigationBar = bar
        let action = NavigationAction(id: "save", title: "保存",
            style: .init(size: .custom(width: 72, height: 36), material: .systemGlass),
            sidebarStyle: .init(size: .custom(width: 32, height: 64))) {}
        button.update(action: action, textStyle: .init()) {}
        cluster.update(buttons: [button], spacing: 0, tracksNativePlacement: false)
        let surface = try XCTUnwrap(button.subviews.compactMap { $0 as? ShellGlassView }.first)
        for (width, height, expectedWidth): (CGFloat, CGFloat, CGFloat) in [(72, 44, 72), (50, 44, 50), (72, 24, 48)] {
            cluster.frame.size = CGSize(width: width, height: height)
            cluster.layoutIfNeeded()
            button.layoutIfNeeded()
            XCTAssertEqual(surface.bounds.size, CGSize(width: expectedWidth, height: expectedWidth / 2))
            XCTAssertEqual(button.frame.midX, cluster.bounds.midX, accuracy: 0.1)
            XCTAssertEqual(button.frame.midY, cluster.bounds.midY, accuracy: 0.1)
            XCTAssertEqual(cluster.touchRect(for: button)?.height, height)
        }
        cluster.setVerticalForLayoutTesting(true)
        cluster.frame.size = cluster.intrinsicContentSize
        cluster.layoutIfNeeded()
        button.layoutIfNeeded()
        XCTAssertEqual(surface.bounds.size, CGSize(width: 32, height: 64))
        XCTAssertEqual(cluster.touchRect(for: button)?.width, 44)
        cluster.frame.size.height = 48
        cluster.layoutIfNeeded()
        button.layoutIfNeeded()
        XCTAssertEqual(cluster.bounds.height, 48)
        XCTAssertEqual(surface.bounds.size, CGSize(width: 24, height: 48))
        XCTAssertEqual(cluster.touchRect(for: button)?.size, CGSize(width: 44, height: 48))
    }

    func testDefaultIconSurfaceFollowsBarAndStaysCircularWhenCompressed() throws {
        let action = NavigationAction(id: "add", title: "新增", navButton: .init(normal: .init(
            iconSize: CGSize(width: 22, height: 22), effect: .material(.systemGlass)
        )), icon: .systemSymbol("plus")) {}
        let button = ShellNavButtonHost()
        button.update(action: action, textStyle: .init()) {}
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 678))
        defer { window.isHidden = true }
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 40, width: 466, height: 58))
        window.addSubview(bar)
        window.makeKeyAndVisible()
        let cluster = ShellNavButtonCluster()
        cluster.navigationBar = bar
        cluster.update(buttons: [button], spacing: 0, tracksNativePlacement: false)
        let surface = try XCTUnwrap(button.subviews.compactMap { $0 as? ShellGlassView }.first)
        let checkCircle: (CGFloat) throws -> Void = { diameter in
            let size = CGSize(width: diameter, height: diameter)
            cluster.layoutIfNeeded()
            button.layoutIfNeeded()
            XCTAssertEqual(button.bounds.size, size)
            XCTAssertEqual(surface.bounds.size, size)
            XCTAssertEqual(surface.layer.cornerRadius, diameter / 2)
            let image = try XCTUnwrap(button.imageView)
            XCTAssertEqual(image.frame.midX, surface.frame.midX, accuracy: 0.1)
            XCTAssertEqual(image.frame.midY, surface.frame.midY, accuracy: 0.1)
        }

        XCTAssertEqual(cluster.intrinsicContentSize, CGSize(width: 48, height: 48))
        cluster.frame.size = cluster.intrinsicContentSize
        try checkCircle(48)
        XCTAssertEqual(cluster.touchRect(for: button)?.size, CGSize(width: 48, height: 48))

        cluster.frame.size = CGSize(width: 34, height: 44)
        try checkCircle(34)
        XCTAssertEqual(cluster.touchRect(for: button)?.size, CGSize(width: 34, height: 44))

        bar.frame.size.height = 44
        cluster.setNeedsLayout()
        cluster.layoutIfNeeded()
        XCTAssertEqual(cluster.intrinsicContentSize, CGSize(width: 44, height: 44))
        cluster.frame.size = cluster.intrinsicContentSize
        try checkCircle(44)

        cluster.setVerticalForLayoutTesting(true)
        XCTAssertEqual(cluster.intrinsicContentSize, CGSize(width: 48, height: 48))
        cluster.frame.size = cluster.intrinsicContentSize
        try checkCircle(48)
        // UIKit may cap the cross-axis size. The surface fits the cap and the touch target uses the slot.
        cluster.frame.size.width = 44
        try checkCircle(44)
        XCTAssertEqual(cluster.touchRect(for: button)?.size, CGSize(width: 44, height: 48))
    }

    func testDefaultCircleRequiresInheritedSizeInsetsAndStandardImageSurface() throws {
        let cases: [(String, ShellNavButton.Style, ShellNavigationIcon?, CGSize)] = [
            ("fitting", .init(size: .fitting, effect: .material(.solid)), .systemSymbol("plus"),
             CGSize(width: 38, height: 30)),
            ("preferred", .init(size: .preferred(CGSize(width: 44, height: 72)), effect: .material(.solid)),
             .systemSymbol("plus"), CGSize(width: 44, height: 72)),
            ("insets", .init(contentInsets: .zero, effect: .material(.solid)), .systemSymbol("plus"),
             CGSize(width: 22, height: 22)),
            ("transparent", .init(effect: .none), .systemSymbol("plus"), CGSize(width: 38, height: 30)),
            ("custom", .init(contentInsets: nil, effect: .material(.solid), content: .custom(revision: 0, makeView: {
                UIView(frame: CGRect(x: 0, y: 0, width: 26, height: 20))
            })), .systemSymbol("plus"), CGSize(width: 42, height: 28)),
        ]
        for (name, options, icon, size) in cases {
            var style = options
            style.iconSize = CGSize(width: 22, height: 22)
            let action = NavigationAction(id: name, title: "新增", navButton: .init(normal: style), icon: icon) {}
            let button = ShellNavButtonHost()
            button.update(action: action, textStyle: .init()) {}
            let cluster = ShellNavButtonCluster()
            cluster.update(buttons: [button], spacing: 0, tracksNativePlacement: false)
            cluster.frame.size = cluster.intrinsicContentSize
            cluster.layoutIfNeeded()
            XCTAssertEqual(button.bounds.size, size, name)
        }

        let missing = NavigationAction(id: "fallback", title: "完成", navButton: .init(normal: .init(
            effect: .material(.solid)
        )), icon: .asset("nonexistent-default-circle-test", bundle: .main)) {}
        let fallback = ShellNavButtonHost()
        fallback.update(action: missing, textStyle: .init()) {}
        let cluster = ShellNavButtonCluster()
        cluster.update(buttons: [fallback], spacing: 0, tracksNativePlacement: false)
        cluster.layoutIfNeeded()
        XCTAssertEqual(fallback.title(for: .normal), "完成")
        XCTAssertEqual(fallback.bounds.size, fallback.preferredVisualSize)
    }

    func testGlassSurfaceMatchesTheSystemBarItemHeight() throws {
        let action = NavigationAction(id: "done", title: "完成",
                                      navButton: .init(normal: .init(size: .preferred(.init(width: 72, height: 44)),
                                                                     effect: .material(.systemGlass))),
                                      role: .confirmation) {}
        let button = ShellNavButtonHost(frame: .zero)
        button.update(action: action, textStyle: ShellTextStyle(), perform: {})
        let cluster = ShellNavButtonCluster()
        // Duo 的横栏 58 pt 高，系统条目玻璃 48 pt；我们拿到的槽位只有 44 pt。
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 466, height: 900))
        let bar = UINavigationBar(frame: CGRect(x: 0, y: 40, width: 466, height: 58))
        window.addSubview(bar)
        window.makeKeyAndVisible()
        cluster.navigationBar = bar
        cluster.update(buttons: [button], spacing: 0, tracksNativePlacement: false)
        cluster.frame = CGRect(x: 0, y: 0, width: 72, height: 44)
        cluster.layoutIfNeeded()
        let surface = try XCTUnwrap(button.subviews.compactMap { $0 as? ShellGlassView }.first)
        XCTAssertEqual(surface.frame.height, 48, accuracy: 0.5,
                       "Glass must match the system item so heights are consistent")
        XCTAssertEqual(surface.frame.width, 72, accuracy: 0.5)
        XCTAssertEqual(surface.frame.midX, button.bounds.midX, accuracy: 0.5)
        XCTAssertEqual(surface.frame.midY, button.bounds.midY, accuracy: 0.5)

        // 普通 iPhone 的栏高 44 pt：表面不能反而变高。
        let shortBar = UINavigationBar(frame: CGRect(x: 0, y: 40, width: 390, height: 44))
        window.addSubview(shortBar)
        cluster.navigationBar = shortBar
        cluster.setNeedsLayout()
        cluster.layoutIfNeeded()
        XCTAssertEqual(surface.frame.height, 44, accuracy: 0.5)
    }

    func testOverflowedModuleDoesNotShiftVisibleOnes() throws {
        // 进入溢出菜单的模块仍留在 item group 里。若参与间距归一化，会按幽灵位置求出
        // 一个巨大偏移，把可见模块推到相邻条目上（「完成」压在返回键上、文字跑出按钮）。
        let page = NavButtonPage()
        page.modules = [.button(action("a")), .button(action("b")), .button(action("c"))]
        let nav = BoneNavigationController(rootViewController: page)
        nav.navigationBarPresentation = .classic
        nav.loadViewIfNeeded()
        page.loadViewIfNeeded()
        page.view.bounds.size = CGSize(width: 320, height: 640)
        page.refreshScreenConfiguration()
        // 经典模式把模块放在左侧槽位，而不是 item.customView。
        let cluster = try XCTUnwrap((page.navigationItem.rightBarButtonItems ?? [])
            .compactMap { ($0 as? ShellNavigationBarItem)?.classicSlot }.first)
        cluster.layoutIfNeeded()
        let surface = try XCTUnwrap(cluster.subviews.compactMap { $0 as? ShellGlassView }.first)
        // 只有一个可见模块时不做归一化：表面必须与模块自身重合，不能被推走。
        XCTAssertEqual(surface.frame, cluster.bounds)
    }

    func testVisualSpacingAndSeparateTargetsInBothDirections() {
        let items = [action("short", width: 24), action("wide", width: 60)]
        let buttons = items.map { action -> ShellNavButtonHost in
            let button = ShellNavButtonHost(frame: .zero)
            button.update(action: action, textStyle: ShellTextStyle(), perform: {})
            return button
        }
        let cluster = ShellNavButtonCluster()
        for gap: CGFloat in [0, 8, 16] {
            for rtl in [false, true] {
                cluster.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
                cluster.update(buttons: buttons, spacing: gap, tracksNativePlacement: false)
                cluster.frame.size = cluster.intrinsicContentSize
                cluster.layoutIfNeeded()
                let first = buttons[0].frame, second = buttons[1].frame
                XCTAssertEqual(first.width, 24)
                XCTAssertEqual(second.width, 60)
                XCTAssertEqual(rtl ? first.minX - second.maxX : second.minX - first.maxX, gap, accuracy: 0.01)
                let targets = buttons.map { button in cluster.convert(cluster.touchRect(for: button)!, from: button) }
                XCTAssertGreaterThanOrEqual(targets[0].width, 44)
                XCTAssertGreaterThanOrEqual(targets[0].height, 44)
                XCTAssertTrue(targets[0].intersection(targets[1]).width <= 0)
                XCTAssertTrue(cluster.hitTest(.init(x: rtl ? targets[0].maxX - 1 : targets[0].minX + 1,
                                                    y: targets[0].midY), with: nil) === buttons[0])
            }
        }
    }

    func testClassicNarrowBarReservesBackAndMoreAndDispatchesEachMenuActionOnce() async throws {
        let page = NavButtonPage()
        var calls: [String] = []
        let done = NavigationAction(id: "done", title: "Done", navButton: .init(normal: .init(size: .preferred(.init(width: 58, height: 32)))), role: .confirmation) { calls.append("done") }
        page.modules = [.button(done), .button(action("a") { calls.append("a") }), .button(action("b") { calls.append("b") })]
        let root = UIViewController()
        let nav = BoneNavigationController(rootViewController: root)
        nav.navigationBarPresentation = .classic
        nav.setViewControllers([root, page], animated: false)
        let mount = try await MountedShellNavigation(nav, width: 320)
        defer { mount.unmount() }
        await mount.layout()
        XCTAssertEqual(page.view.bounds.width, 320)
        XCTAssertEqual(page.visibleActionIDs, ["done"])
        XCTAssertEqual(page.overflowActionIDs, ["a", "b"])
        let bar = try XCTUnwrap(nav.classicNavigationBarView)
        let back = try XCTUnwrap(bar.subviews.first { $0.accessibilityIdentifier == "shell.classic.back" })
        let more = try XCTUnwrap(bar.subviews.first { $0.accessibilityIdentifier == "shell.overflow" } as? UIButton)
        XCTAssertTrue(try mount.hitButton(atCenterOf: more) === more)
        XCTAssertTrue(more.showsMenuAsPrimaryAction)
        let entries = try XCTUnwrap(more.menu).children.compactMap { $0 as? UIAction }
        XCTAssertEqual(entries.map(\.identifier.rawValue), ["action.a", "action.b"])
        entries.forEach(invoke)
        XCTAssertEqual(calls, ["a", "b"])
        let doneItem = try XCTUnwrap(page.trailingBarItems.first { $0.accessibilityIdentifier == "action.done" } as? ShellNavigationBarItem)
        XCTAssertEqual(doneItem.style, .plain)
        XCTAssertNil(doneItem.primaryAction)
        let slot = try XCTUnwrap(doneItem.classicSlot)
        let button = try XCTUnwrap(slot.buttons.first)
        XCTAssertEqual(button.currentTitle, "Done")
        let title = try XCTUnwrap(bar.subviews.first { $0.accessibilityIdentifier == "shell.classic.title" })
        XCTAssertEqual(back.frame.width, 44)
        XCTAssertEqual(more.frame.width, 44)
        XCTAssertEqual(button.frame.width, 58)
        XCTAssertLessThanOrEqual(back.frame.maxX, title.frame.minX)
        XCTAssertLessThanOrEqual(title.frame.maxX, slot.frame.minX)
        XCTAssertLessThanOrEqual(slot.frame.maxX, more.frame.minX)
        let hit = try mount.hitButton(atCenterOf: button)
        XCTAssertTrue(hit === button)
        hit.sendActions(for: .primaryActionTriggered)
        XCTAssertEqual(calls, ["a", "b", "done"])
        mount.record("back=\(back.frame) title=\(title.frame) doneSlot=\(slot.frame) more=\(more.frame) calls=\(calls)")
        XCTAssertFalse(page.navigationItem.hidesBackButton)
        page.modules = [.button(done)]
        page.refreshScreenConfiguration()
        await mount.layout()
        XCTAssertTrue(page.overflowActionIDs.isEmpty)
        XCTAssertFalse(bar.subviews.contains { $0.accessibilityIdentifier == "shell.overflow" })
        entries.forEach(invoke)
        XCTAssertEqual(calls, ["a", "b", "done"])
        let backHit = try mount.hitButton(atCenterOf: back)
        XCTAssertTrue(backHit === back)
        UIView.performWithoutAnimation { backHit.sendActions(for: .touchUpInside) }
        XCTAssertTrue(nav.topViewController === root)
        await mount.layout()
    }

    func testClassicLeadingOverflowReservesMoreAndKeepsGroupsAtomic() async throws {
        let page = NavButtonPage()
        let group = NavigationButtonGroup(id: "tools", actions: [action("a", width: 44), action("b", width: 44)], itemSpacing: 8)
        let tail = action("tail", width: 60)
        page.leadingModules = [.button(action("first", width: 116)), .group(group), .button(tail)]
        let nav = BoneNavigationController(rootViewController: page)
        nav.navigationBarPresentation = .classic
        // 留出外屏的横向安全区，在同一可用宽度上分别构造强制溢出与整组可见两种状态。
        let mount = try await MountedShellNavigation(nav, width: 360)
        defer { mount.unmount() }
        await mount.layout()
        XCTAssertEqual(page.visibleActionIDs, ["first"])
        XCTAssertEqual(page.overflowActionIDs, ["a", "b", "tail"])
        let bar = try XCTUnwrap(nav.classicNavigationBarView)
        let more = try XCTUnwrap(bar.subviews.first { $0.accessibilityIdentifier == "shell.overflow" } as? UIButton)
        XCTAssertTrue(try mount.hitButton(atCenterOf: more) === more)
        let entries = try XCTUnwrap(more.menu).children.compactMap { $0 as? UIAction }
        XCTAssertEqual(entries.map(\.identifier.rawValue), ["action.a", "action.b", "action.tail"])

        // 同宽根页去掉首项后，组槽位（含组间距）和尾项一起放得下，无需再扣 More 的宽度。
        page.leadingModules = [.group(group), .button(tail)]
        page.refreshScreenConfiguration()
        await mount.layout()
        XCTAssertEqual(page.visibleActionIDs, ["a", "b", "tail"])
        XCTAssertTrue(page.overflowActionIDs.isEmpty)
        XCTAssertNil(more.superview)
        let slots = (page.navigationItem.leftBarButtonItems ?? []).compactMap { ($0 as? ShellNavigationBarItem)?.classicSlot }
        XCTAssertEqual(slots.map { $0.frame.width }, [44 + 8 + 44 + 12, 60])
        mount.record("leading slots=\(slots.map(\.frame)) visible=\(page.visibleActionIDs)")
    }

    func testExplicitGroupReordersBetweenRenderersAndRestoresStandardItem() throws {
        let page = NavButtonPage()
        let nav = BoneNavigationController(rootViewController: page)
        nav.navigationBarPresentation = .system
        nav.loadViewIfNeeded()
        nav.view.frame.size = CGSize(width: 800, height: 700)
        page.loadViewIfNeeded()
        page.view.bounds.size = nav.view.bounds.size
        var hits = 0
        let a = action("a") { hits += 1 }
        let b = action("b")
        func group(_ actions: [NavigationAction]) -> NavigationButtonGroup {
            NavigationButtonGroup(id: "actions", actions: actions, itemSpacing: 8, material: .systemGlass)
        }
        page.modules = [.group(group([a, b]))]
        page.refreshScreenConfiguration()
        func groupItem() throws -> ShellNavigationBarItem {
            if #available(iOS 27.0, *), page.usesSystemNavigationActionLayout {
                return try XCTUnwrap(page.navigationItem.trailingItemGroups.first?.barButtonItems.first as? ShellNavigationBarItem)
            }
            return try XCTUnwrap(page.navigationItem.rightBarButtonItems?.first as? ShellNavigationBarItem)
        }
        let initial = try groupItem()
        let original = try XCTUnwrap((initial.customView as? ShellNavButtonCluster)?.buttons.first)
        if #available(iOS 16.0, *) {
            let menu = try XCTUnwrap(initial.menuRepresentation as? UIMenu)
            XCTAssertEqual(menu.children.compactMap { ($0 as? UIAction)?.identifier.rawValue }, ["action.a", "action.b"])
        }
        var updated = action("a") { hits += 10 }
        page.modules = [.group(group([b, updated]))]
        page.refreshScreenConfiguration()
        let cluster = try XCTUnwrap(try groupItem().customView as? ShellNavButtonCluster)
        XCTAssertEqual(cluster.buttons.map(\.actionID), ["b", "a"])
        XCTAssertTrue(cluster.buttons.last === original)
        original.sendActions(for: .primaryActionTriggered)
        XCTAssertEqual(hits, 10)
        nav.navigationBarPresentation = .classic
        page.refreshScreenConfiguration()
        XCTAssertNil(try groupItem().customView)
        XCTAssertTrue(try groupItem().classicSlot === cluster)
        XCTAssertTrue(cluster.superview === nav.classicNavigationBarView)
        nav.navigationBarPresentation = .system
        page.refreshScreenConfiguration()
        XCTAssertTrue(try groupItem().customView === cluster)
        updated.isEnabled = false
        page.modules = [.group(group([b, updated]))]
        page.refreshScreenConfiguration()
        original.sendActions(for: .primaryActionTriggered)
        XCTAssertEqual(hits, 10)
        page.modules = [.button(NavigationAction(id: "a", title: "Standard") {})]
        page.refreshScreenConfiguration()
        XCTAssertNil(try groupItem().customView)
        XCTAssertNil(original.superview)
        withExtendedLifetime(nav) {}
    }

    private func action(_ id: String, width: CGFloat = 48, handler: @escaping () -> Void = {}) -> NavigationAction {
        NavigationAction(id: id, title: id, navButton: ShellNavButton(normal: .init(size: .preferred(.init(width: width, height: 32)))), handler: handler)
    }

    private func invoke(_ action: UIAction) {
        let control = UIButton()
        control.addAction(action, for: .primaryActionTriggered)
        control.sendActions(for: .primaryActionTriggered)
    }
}

@MainActor
final class NavButtonPage: BoneViewController {
    var modules: [NavigationModule] = []
    var leadingModules: [NavigationModule] = []

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigation.title = "Source"
        screen.navigation.moduleSpacing = 12
        screen.navigation.leadingModules = leadingModules
        screen.navigation.trailingModules = modules
    }

    var trailingBarItems: [UIBarButtonItem] {
        if #available(iOS 27.0, *), usesSystemNavigationActionLayout {
            return navigationItem.trailingItemGroups.flatMap(\.barButtonItems)
                + (navigationItem.pinnedTrailingGroup?.barButtonItems ?? [])
        }
        return navigationItem.rightBarButtonItems ?? []
    }
}

@MainActor
struct MountedShellNavigation {
    let window: UIWindow

    private final class Parent: UIViewController {
        let appeared = XCTestExpectation(description: "Navigation container appeared")

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            appeared.fulfill()
        }
    }

    init(_ nav: BoneNavigationController, width: CGFloat, direction: UIUserInterfaceLayoutDirection = .leftToRight) async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try XCTUnwrap(scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)
        window = UIWindow(windowScene: scene)
        let semantic: UISemanticContentAttribute = direction == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        window.semanticContentAttribute = semantic
        let parent = Parent()
        parent.view.semanticContentAttribute = semantic
        parent.addChild(nav)
        parent.setOverrideTraitCollection(UITraitCollection(layoutDirection: direction == .rightToLeft ? .rightToLeft : .leftToRight), forChild: nav)
        nav.view.semanticContentAttribute = semantic
        nav.navigationBar.semanticContentAttribute = nav.view.semanticContentAttribute
        parent.view.addSubview(nav.view)
        nav.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            nav.view.widthAnchor.constraint(equalToConstant: width),
            nav.view.centerXAnchor.constraint(equalTo: parent.view.centerXAnchor),
            nav.view.topAnchor.constraint(equalTo: parent.view.topAnchor),
            nav.view.bottomAnchor.constraint(equalTo: parent.view.bottomAnchor)
        ])
        nav.didMove(toParent: parent)
        UIView.performWithoutAnimation {
            window.rootViewController = parent
            window.isHidden = false
            window.layoutIfNeeded()
        }
        let result = await XCTWaiter.fulfillment(of: [parent.appeared], timeout: 2)
        XCTAssertEqual(result, .completed)
        XCTAssertTrue(nav.view.window === window)
        XCTAssertEqual(nav.view.bounds.width, width, accuracy: 0.5)
    }

    func unmount() {
        UIView.performWithoutAnimation {
            window.isHidden = true
        }
    }

    func layout() async {
        window.layoutIfNeeded()
        // 栏位在页面布局之后还会在主队列校正一次模块间距。
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        window.layoutIfNeeded()
    }

    func hitButton(atCenterOf view: UIView) throws -> UIButton {
        XCTAssertTrue(view.window === window)
        let center = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: window)
        return try XCTUnwrap(window.hitTest(center, with: nil) as? UIButton, "Expected a button at \(center)")
    }

    func record(_ message: String) {
        XCTContext.runActivity(named: message) { _ in }
    }
}
