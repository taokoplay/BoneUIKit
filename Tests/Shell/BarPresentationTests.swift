import XCTest
import UIKit
@testable import BoneShellKit

@MainActor
final class BarPresentationTests: XCTestCase {
    func testDefaultInheritanceAndPageOverrideRestoreNativeState() throws {
        let page = PresentationFixture()
        let (tabs, navigation) = containers(page)
        let nativeAlpha = navigation.navigationBar.alpha
        let nativeAccessibility = navigation.navigationBar.accessibilityElementsHidden
        let nativeMask = CALayer()
        nativeMask.frame = navigation.navigationBar.bounds
        nativeMask.backgroundColor = UIColor.black.cgColor
        navigation.navigationBar.layer.mask = nativeMask
        let tabAlpha = tabs.tabBar.alpha
        let accessibility = tabs.tabBar.accessibilityElementsHidden
        XCTAssertEqual(tabs.tabBarPresentation, .system)
        XCTAssertNil(navigation.navigationBarPresentation)
        XCTAssertEqual(page.resolvedNavigationBarPresentation, .system)
        XCTAssertEqual(page.resolvedTabBarPresentation, .system)
        tabs.tabBarPresentation = .classic
        navigation.navigationBarPresentation = .classic
        XCTAssertEqual(page.resolvedNavigationBarPresentation, .classic)
        XCTAssertEqual(page.resolvedTabBarPresentation, .classic)
        XCTAssertNotNil(navigation.classicNavigationBarView)
        XCTAssertNotNil(tabs.classicTabBarView)
        XCTAssertEqual(navigation.navigationBar.alpha, 0)
        XCTAssertEqual(tabs.tabBar.alpha, 0)
        page.navigationPresentation = .system
        page.tabPresentation = .system
        page.refreshScreenConfiguration()
        XCTAssertEqual(tabs.resolvedTabBarPresentation, .system)
        XCTAssertEqual(navigation.resolvedNavigationBarPresentation, .system)
        XCTAssertEqual(page.resolvedNavigationBarPresentation, .system)
        XCTAssertEqual(page.resolvedTabBarPresentation, .system)
        XCTAssertEqual(navigation.navigationBar.alpha, nativeAlpha)
        XCTAssertEqual(navigation.navigationBar.accessibilityElementsHidden, nativeAccessibility)
        XCTAssertTrue(navigation.navigationBar.layer.mask === nativeMask)
        XCTAssertEqual(tabs.tabBar.alpha, tabAlpha)
        XCTAssertEqual(tabs.tabBar.accessibilityElementsHidden, accessibility)
        page.navigationPresentation = nil
        page.tabPresentation = nil
        page.refreshScreenConfiguration()
        XCTAssertEqual(page.resolvedNavigationBarPresentation, .classic)
        XCTAssertEqual(page.resolvedTabBarPresentation, .classic)
        tabs.tabBarPresentation = .system
        navigation.navigationBarPresentation = .system
    }
    func testNavigationAndTabPresentationCanBeConfiguredIndependently() {
        let page = PresentationFixture()
        let (tabs, navigation) = containers(page)
        navigation.navigationBarPresentation = .classic
        tabs.tabBarPresentation = .capsule

        XCTAssertEqual(navigation.resolvedNavigationBarPresentation, .classic)
        XCTAssertEqual(tabs.resolvedTabBarPresentation, .capsule)
        XCTAssertEqual(page.resolvedNavigationBarPresentation, .classic)
        XCTAssertEqual(page.resolvedTabBarPresentation, .capsule)
    }

    func testRepeatedSwitchingPreservesControllersStackInputAndSelectedTab() {
        let page = PresentationFixture()
        let (tabs, navigation) = containers(page)
        let detail = PresentationFixture()
        detail.loadViewIfNeeded()
        detail.input.text = "retained input"
        navigation.pushViewController(detail, animated: false)
        let roots = tabs.viewControllers!
        tabs.selectedIndex = 1
        let selected = tabs.selectedViewController
        for _ in 0..<4 { tabs.tabBarPresentation = .classic; tabs.tabBarPresentation = .system }
        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertTrue(tabs.selectedViewController === selected)
        XCTAssertEqual(tabs.viewControllers?.count, roots.count)
        for (left, right) in zip(tabs.viewControllers!, roots) { XCTAssertTrue(left === right) }
        XCTAssertTrue(navigation.topViewController === detail)
        XCTAssertEqual(detail.input.text, "retained input")
        XCTAssertEqual(navigation.viewControllers.count, 2)
    }

    func testClassicFullWidthBarTracksGeometryAndOwnsOnlyItsSafeAreaContribution() throws {
        let page = PresentationFixture()
        let (tabs, navigation) = containers(page)
        tabs.additionalSafeAreaInsets.bottom = 7
        let oldKey = keyWindow()
        let window = show(tabs)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        tabs.tabBarPresentation = .classic
        navigation.navigationBarPresentation = .classic
        tabs.view.layoutIfNeeded()
        let bar = try XCTUnwrap(tabs.classicTabBarView)
        XCTAssertEqual(bar.frame.minX, tabs.view.bounds.minX, accuracy: 0.5)
        XCTAssertEqual(bar.frame.width, tabs.view.bounds.width, accuracy: 0.5)
        XCTAssertEqual(bar.frame.maxY, tabs.view.bounds.maxY, accuracy: 0.5)
        if #available(iOS 18.0, *) {
            XCTAssertTrue(tabs.isTabBarHidden)
            XCTAssertGreaterThan(tabs.additionalSafeAreaInsets.bottom, 7)
        }
        XCTAssertTrue(navigation.navigationBar.accessibilityElementsHidden)
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let headerBottom = header.convert(header.bounds, to: tabs.view).maxY
            let contentTop = page.contentView.convert(page.contentView.bounds, to: tabs.view).minY
            return abs(contentTop - headerBottom) <= 0.5
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 2), .completed,
                       "UIKit safe-area updates must settle without covering or double-insetting content")
        let headerBottom = header.convert(header.bounds, to: tabs.view).maxY
        let contentTop = page.contentView.convert(page.contentView.bounds, to: tabs.view).minY
        XCTAssertGreaterThanOrEqual(contentTop, headerBottom - 0.5,
            "Classic header must not cover safe-area content: content=\(page.contentView.frame), safe=\(page.view.safeAreaInsets), header=\(header.frame)")
        XCTAssertLessThanOrEqual(contentTop, headerBottom + 0.5, "Classic top contribution must not double the navigation reservation")
        var external = tabs.additionalSafeAreaInsets
        external.bottom += 5
        tabs.additionalSafeAreaInsets = external
        tabs.tabBarPresentation = .system
        navigation.navigationBarPresentation = .system
        XCTAssertEqual(tabs.additionalSafeAreaInsets.bottom, 12, accuracy: 0.5)
        if #available(iOS 18.0, *) { XCTAssertFalse(tabs.isTabBarHidden) }
        XCTAssertNil(tabs.classicTabBarView?.superview)
    }

    func testClassicSurvivesTransientNativeHideWithoutAnotherLayout() throws {
        let (tabs, navigation) = containers(PresentationFixture())
        navigation.navigationBarPresentation = .classic
        navigation.backgroundConfiguration = ShellBackgroundConfiguration(source: .color(.cyan))
        let oldKey = keyWindow()
        let window = show(tabs)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        let page = PresentationFixture()
        navigation.pushViewController(page, animated: false)
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let background = try XCTUnwrap(navigation.backgroundView)
        for material in [ShellMaterial.solid, .systemGlass] {
            page.material = material
            page.refreshScreenConfiguration()
            window.layoutIfNeeded()
            let bottom = header.convert(header.bounds, to: window).maxY
            XCTAssertGreaterThan(bottom, window.safeAreaInsets.top)

            navigation.navigationBar.isHidden = true
            navigation.view.setNeedsLayout()
            navigation.view.layoutIfNeeded()
            // UIKit 恢复原生栏时不一定再触发导航容器布局。
            navigation.navigationBar.isHidden = false

            XCTAssertFalse(navigation.isNavigationBarHidden)
            XCTAssertFalse(header.isHidden)
            XCTAssertFalse(background.isHidden)
            XCTAssertEqual(navigation.navigationBar.alpha, 0)
            XCTAssertEqual(page.contentView.convert(page.contentView.bounds, to: window).minY, bottom, accuracy: 0.5)
            let title = try XCTUnwrap(descendants(header).first { $0.accessibilityIdentifier == "shell.classic.title" })
            XCTAssertFalse(title.isHidden)
            for id in ["shell.classic.back", "action.presentation.increment"] {
                let button = try XCTUnwrap(controls(in: header).first { $0.accessibilityIdentifier == id })
                let point = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: window)
                let hit = try XCTUnwrap(window.hitTest(point, with: nil))
                XCTAssertTrue(hit === button || hit.isDescendant(of: button), "\(id) unavailable under \(material)")
            }
        }
    }

    func testClassicExplicitHideRestoresHostInsetAndHidesBackground() throws {
        let page = PresentationFixture()
        page.additionalSafeAreaInsets.top = 11
        let (tabs, navigation) = containers(page)
        navigation.navigationBarPresentation = .classic
        navigation.backgroundConfiguration = ShellBackgroundConfiguration(source: .color(.orange))
        let oldKey = keyWindow()
        let window = show(tabs)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let background = try XCTUnwrap(navigation.backgroundView)
        navigation.setNavigationBarHidden(true, animated: false)
        navigation.view.layoutIfNeeded()
        XCTAssertTrue(header.isHidden)
        XCTAssertTrue(background.isHidden)
        XCTAssertEqual(page.additionalSafeAreaInsets.top, 11, accuracy: 0.5)

        NotificationCenter.default.post(name: UIWindow.didBecomeKeyNotification, object: window)
        navigation.view.layoutIfNeeded()
        XCTAssertTrue(header.isHidden)
        navigation.isNavigationBarHidden = false
        window.layoutIfNeeded()
        XCTAssertFalse(header.isHidden)
        XCTAssertFalse(background.isHidden)
        XCTAssertEqual(page.contentView.convert(page.contentView.bounds, to: window).minY,
                       header.convert(header.bounds, to: window).maxY, accuracy: 0.5)
    }

    func testClassicFixedBarClearsStatusAreaWhenNativeOriginIsStale() throws {
        let (tabs, navigation) = containers(PresentationFixture())
        navigation.navigationBarPresentation = .classic
        let oldKey = keyWindow()
        let window = show(tabs)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let native = navigation.navigationBar
        let safeTop = navigation.view.safeAreaInsets.top
        guard safeTop > 0 else { throw XCTSkip("This window has no top status area") }
        let original = native.frame
        defer { native.frame = original }
        native.frame.origin.y -= native.convert(native.bounds, to: navigation.view).minY - navigation.view.bounds.minY
        navigation.refreshBarPresentation()
        header.layoutIfNeeded()
        let title = try XCTUnwrap(descendants(header).first { $0.accessibilityIdentifier == "shell.classic.title" })
        XCTAssertGreaterThanOrEqual(title.convert(title.bounds, to: navigation.view).minY, safeTop)
        XCTAssertEqual(header.convert(header.bounds, to: navigation.view).maxY, safeTop + native.bounds.height, accuracy: 0.5)
    }

    func testClassicRechecksVisibilityOnlyForItsOwnWindow() throws {
        let (tabs, navigation) = containers(PresentationFixture())
        navigation.navigationBarPresentation = .classic
        let oldKey = keyWindow()
        let window = show(tabs)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        navigation.view.layoutIfNeeded()
        header.isHidden = true
        NotificationCenter.default.post(name: UIWindow.didBecomeKeyNotification, object: UIWindow(frame: .zero))
        navigation.view.layoutIfNeeded()
        XCTAssertTrue(header.isHidden)
        NotificationCenter.default.post(name: UIWindow.didBecomeKeyNotification, object: window)
        navigation.view.layoutIfNeeded()
        XCTAssertFalse(header.isHidden)
    }

    func testClassicActionsAndRuntimeItemsUseExistingModels() throws {
        let page = PresentationFixture()
        let (tabs, navigation) = containers(page)
        tabs.tabBarPresentation = .classic
        navigation.navigationBarPresentation = .classic
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let action = try XCTUnwrap(controls(in: header).first { $0.accessibilityIdentifier == "action.presentation.increment" })
        action.sendActions(for: .touchUpInside)
        XCTAssertEqual(page.events, 1)
        page.refreshScreenConfiguration()
        let updated = try XCTUnwrap(controls(in: header).first { $0.accessibilityIdentifier == "action.presentation.increment" })
        updated.sendActions(for: .touchUpInside)
        XCTAssertEqual(page.events, 2, "Model refresh must not install duplicate handlers")
        XCTAssertTrue(tabs.updateTabItem(id: "first", configuration: ShellTabItemConfiguration(title: "替换标题", icon: .systemSymbol("star"), selectedIcon: .systemSymbol("star.fill"))))
        let tab = try XCTUnwrap(controls(in: tabs.classicTabBarView!).first { $0.accessibilityIdentifier == "tab.first" })
        XCTAssertEqual(tab.accessibilityLabel, "替换标题")
        let other = try XCTUnwrap(controls(in: tabs.classicTabBarView!).first { $0.accessibilityIdentifier == "tab.second" })
        other.sendActions(for: .touchUpInside)
        XCTAssertEqual(tabs.selectedIndex, 1)
        tabs.tabBarPresentation = .system
        navigation.navigationBarPresentation = .system
    }

    func testUnifiedCanvasAndTextStylesSurvivePresentationChanges() throws {
        let page = PresentationFixture()
        page.shared = true
        let (tabs, navigation) = containers(page)
        let canvas = try XCTUnwrap(tabs.unifiedBackgroundView)
        let originalContent = page.contentView
        tabs.tabBarStyle = ShellTabBarStyle(normal: ShellTextStyle(size: 12, color: .gray, scalesWithDynamicType: false), selected: ShellTextStyle(size: 14, color: .orange, scalesWithDynamicType: false))
        tabs.tabBarPresentation = .classic
        navigation.navigationBarPresentation = .classic
        XCTAssertTrue(page.activeBackgroundView === canvas)
        XCTAssertTrue(page.contentView === originalContent)
        XCTAssertEqual(canvas.configuration?.source, .color(.cyan))
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let label = try XCTUnwrap(descendants(header).compactMap { $0 as? UILabel }.first { $0.accessibilityIdentifier == "shell.classic.title" })
        header.layoutIfNeeded()
        XCTAssertEqual(label.font.pointSize, 20, accuracy: 0.5)
        XCTAssertTrue(label.textColor.isEqual(UIColor.systemBlue))
        tabs.tabBarPresentation = .system
        navigation.navigationBarPresentation = .system
        XCTAssertTrue(page.activeBackgroundView === canvas)
        XCTAssertTrue(page.contentView === originalContent)
    }

    func testClassicBottomBarFollowsHidesBottomBarWhenPushed() throws {
        let page = PresentationFixture()
        let (tabs, navigation) = containers(page)
        tabs.tabBarPresentation = .classic
        let initial = tabs.additionalSafeAreaInsets.bottom
        let detail = PresentationFixture()
        detail.hidesBottomBarWhenPushed = true
        detail.loadViewIfNeeded()
        navigation.pushViewController(detail, animated: false)
        detail.refreshScreenConfiguration()
        tabs.view.layoutIfNeeded()
        XCTAssertTrue(tabs.classicTabBarView?.isHidden == true)
        XCTAssertLessThanOrEqual(tabs.additionalSafeAreaInsets.bottom, initial)
        navigation.popViewController(animated: false)
        page.refreshScreenConfiguration()
        XCTAssertTrue(tabs.classicTabBarView?.isHidden == false)
        tabs.tabBarPresentation = .system
    }

    func testAnimatedClassicPopKeepsNativeNavigationBarInvisibleWhenTabsReturn() async throws {
        let root = PresentationFixture()
        let (tabs, navigation) = containers(root)
        navigation.navigationBarPresentation = .classic
        tabs.tabBarPresentation = .capsule
        let oldKey = keyWindow()
        let window = show(tabs)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        try await Task.sleep(nanoseconds: 150_000_000)

        let detail = PresentationFixture()
        detail.navigationPresentation = .classic
        detail.hidesBottomBarWhenPushed = true
        navigation.pushViewController(detail, animated: true)
        let pushDeadline = CACurrentMediaTime() + 15
        while navigation.transitionCoordinator != nil || detail.viewIfLoaded?.window !== window {
            if CACurrentMediaTime() >= pushDeadline { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(navigation.transitionCoordinator)
        XCTAssertTrue(detail.viewIfLoaded?.window === window)
        try await Task.sleep(nanoseconds: 150_000_000)

        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let back = try XCTUnwrap(controls(in: header).first { $0.accessibilityIdentifier == "shell.classic.back" })
        XCTAssertFalse(back.isHidden)
        back.sendActions(for: .touchUpInside)

        let native = navigation.navigationBar
        let deadline = CACurrentMediaTime() + 15
        var sawTransition = false
        var exposedOpacity: Float = 0
        repeat {
            sawTransition = sawTransition || navigation.transitionCoordinator?.isAnimated == true
            let layer = native.layer.presentation() ?? native.layer
            if native.window === window, !layer.isHidden, layer.mask?.bounds.isEmpty != true {
                exposedOpacity = max(exposedOpacity, layer.opacity)
            }
            try await Task.sleep(nanoseconds: 12_000_000)
        } while CACurrentMediaTime() < deadline && (!sawTransition || navigation.transitionCoordinator != nil || navigation.topViewController !== root)

        XCTAssertTrue(sawTransition)
        XCTAssertTrue(navigation.topViewController === root)
        XCTAssertNil(navigation.transitionCoordinator)
        XCTAssertEqual(tabs.resolvedTabBarPresentation, .capsule)
        XCTAssertTrue(header.window === window && !header.isHidden)
        XCTAssertLessThanOrEqual(exposedOpacity, 0.001, "UIKit revived its own bar during a classic-to-classic pop")
    }

    func testInteractivePopRestoresClassicBarAndContentBeforeFinishing() throws {
        let root = PresentationFixture()
        root.navigationPresentation = .classic
        let navigation = BoneNavigationController(rootViewController: root)
        let oldKey = keyWindow()
        let window = show(navigation)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let bottom = header.convert(header.bounds, to: window).maxY
        XCTAssertGreaterThan(bottom, window.safeAreaInsets.top)

        let detail = PresentationFixture()
        detail.navigationPresentation = .system
        navigation.pushViewController(detail, animated: false)
        window.layoutIfNeeded()
        XCTAssertNil(header.superview)

        let pop = InteractivePop()
        navigation.delegate = pop
        navigation.popViewController(animated: true)
        let started = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            navigation.transitionCoordinator?.isInteractive == true && root.view.window === window
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 3), .completed)
        pop.update(0.5)
        window.layoutIfNeeded()
        XCTAssertTrue(header.window === window && !header.isHidden)
        XCTAssertEqual(header.convert(header.bounds, to: window).maxY, bottom, accuracy: 0.5)
        XCTAssertEqual(root.contentView.convert(root.contentView.bounds, to: window).minY, bottom, accuracy: 0.5)

        pop.cancel()
        let cancelled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            navigation.transitionCoordinator == nil && navigation.topViewController === detail
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [cancelled], timeout: 3), .completed)
        XCTAssertNil(header.superview)
        XCTAssertEqual(navigation.navigationBar.alpha, 1)
    }

    func testClassicManyTabsProvideMoreDestinationEntry() throws {
        let tabs = BoneTabBarController(tabs: (0..<8).map { ShellTab(id: "item\($0)", title: "Item \($0)", symbol: "circle", root: PresentationFixture()) })
        tabs.loadViewIfNeeded()
        tabs.tabBarPresentation = .classic
        let bar = try XCTUnwrap(tabs.classicTabBarView)
        let entries = controls(in: bar).filter { $0.accessibilityIdentifier?.hasPrefix("tab.") == true }
        XCTAssertEqual(entries.count, 5)
        XCTAssertNotNil(entries.first { $0.accessibilityIdentifier == "tab.more" })
        tabs.selectedIndex = 7
        XCTAssertEqual(tabs.viewControllers?.count, 8)
        let more = try XCTUnwrap(controls(in: bar).first { $0.accessibilityIdentifier == "tab.more" })
        XCTAssertTrue(more.accessibilityTraits.contains(.selected))
        tabs.tabBarPresentation = .system
    }

    func testPoppedClassicPageRestoresOnlyTheSDKTopInsetBeforeReuse() throws {
        let (tabs, navigation) = containers(PresentationFixture())
        let oldKey = keyWindow()
        let window = show(tabs)
        defer { window.isHidden = true; window.rootViewController = nil; oldKey?.makeKeyAndVisible() }
        tabs.tabBarPresentation = .classic
        navigation.navigationBarPresentation = .classic
        let detail = PresentationFixture()
        detail.loadViewIfNeeded()
        detail.additionalSafeAreaInsets = UIEdgeInsets(top: 11, left: 2, bottom: 7, right: 3)
        navigation.pushViewController(detail, animated: false)
        tabs.view.layoutIfNeeded()
        navigation.view.layoutIfNeeded()
        // 部分容器已由 UIKit 预留足够高度，SDK 的额外贡献可以为零。
        XCTAssertGreaterThanOrEqual(detail.additionalSafeAreaInsets.top, 11)
        let header = try XCTUnwrap(navigation.classicNavigationBarView)
        let headerBottom = header.convert(header.bounds, to: tabs.view).maxY
        let contentTop = detail.contentView.convert(detail.contentView.bounds, to: tabs.view).minY
        XCTAssertGreaterThanOrEqual(contentTop, headerBottom - 0.5,
            "Classic content must clear the header: content=\(contentTop), header=\(headerBottom), safe=\(detail.view.safeAreaInsets)")
        var external = detail.additionalSafeAreaInsets
        external.top += 4
        detail.additionalSafeAreaInsets = external

        XCTAssertTrue(navigation.popViewController(animated: false) === detail)
        tabs.view.layoutIfNeeded()
        XCTAssertEqual(detail.additionalSafeAreaInsets, UIEdgeInsets(top: 15, left: 2, bottom: 7, right: 3),
                       "A retained page must leave its old navigation without SDK-owned padding")

        let replacement = BoneNavigationController(rootViewController: detail)
        window.rootViewController = replacement
        replacement.navigationBarPresentation = .classic
        replacement.view.layoutIfNeeded()
        replacement.navigationBarPresentation = .system
        replacement.view.layoutIfNeeded()
        XCTAssertEqual(detail.additionalSafeAreaInsets.top, 15, accuracy: 0.5)
    }

    private func containers(_ page: PresentationFixture) -> (BoneTabBarController, BoneNavigationController) {
        let tabs = BoneTabBarController(tabs: [
            ShellTab(id: "first", title: "First", symbol: "1.circle", root: page),
            ShellTab(id: "second", title: "Second", symbol: "2.circle", root: PresentationFixture())
        ])
        tabs.loadViewIfNeeded()
        let navigation = tabs.viewControllers!.first as! BoneNavigationController
        navigation.loadViewIfNeeded()
        page.loadViewIfNeeded()
        page.view.bounds = CGRect(x: 0, y: 0, width: 390, height: 700)
        page.refreshScreenConfiguration()
        return (tabs, navigation)
    }

    private func descendants(_ view: UIView) -> [UIView] { view.subviews.flatMap { [$0] + descendants($0) } }
    private func controls(in view: UIView) -> [UIControl] { descendants(view).compactMap { $0 as? UIControl } }
    private func keyWindow() -> UIWindow? { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow) }
    private func show(_ root: UIViewController) -> UIWindow {
        let window: UIWindow
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first { window = UIWindow(windowScene: scene) }
        else { window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844)) }
        window.rootViewController = root
        window.makeKeyAndVisible()
        root.view.layoutIfNeeded()
        return window
    }
}

@MainActor
private final class InteractivePop: UIPercentDrivenInteractiveTransition, UINavigationControllerDelegate, UIViewControllerAnimatedTransitioning {
    func navigationController(_ navigationController: UINavigationController,
                              animationControllerFor operation: UINavigationController.Operation,
                              from fromVC: UIViewController, to toVC: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        operation == .pop ? self : nil
    }

    func navigationController(_ navigationController: UINavigationController,
                              interactionControllerFor animationController: UIViewControllerAnimatedTransitioning) -> UIViewControllerInteractiveTransitioning? {
        self
    }

    func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval { 0.3 }

    func animateTransition(using context: UIViewControllerContextTransitioning) {
        let from = context.view(forKey: .from)!
        let to = context.view(forKey: .to)!
        context.containerView.insertSubview(to, belowSubview: from)
        UIView.animate(withDuration: transitionDuration(using: context)) {
            from.frame.origin.x = context.containerView.bounds.width
        } completion: { _ in
            context.completeTransition(!context.transitionWasCancelled)
        }
    }
}

@MainActor
private final class PresentationFixture: BoneViewController {
    let input = UITextField()
    var navigationPresentation: ShellNavigationBarPresentation?
    var tabPresentation: ShellTabBarPresentation?
    var material: ShellMaterial = .automatic
    var events = 0
    var shared = false
    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigationBarPresentation = navigationPresentation
        screen.tabBarPresentation = tabPresentation
        screen.navigation.title = "类型与状态"
        screen.navigation.material = material
        screen.navigation.style = ShellNavigationStyle(title: ShellTextStyle(size: 20, color: .systemBlue, scalesWithDynamicType: false))
        screen.navigation.trailingModules = [NavigationAction(id: "presentation.increment", title: "增加", symbol: "plus", priority: 20, handler: { [weak self] in self?.events += 1 })].map(\.asNavigationModule)
        if shared { screen.backgroundComposition = .unified; screen.background = ShellBackgroundConfiguration(source: .color(.cyan)) }
    }
    override func buildContent(in contentView: UIView) {
        input.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(input)
        NSLayoutConstraint.activate([input.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20), input.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20), input.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20), input.heightAnchor.constraint(equalToConstant: 44)])
    }
}
