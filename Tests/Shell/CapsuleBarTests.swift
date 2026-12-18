import XCTest
import UIKit
@testable import BoneShellKit

@MainActor
final class CapsuleBarTests: XCTestCase {
    // MARK: - Resolution

    func testAutomaticFollowsSystemCapability() {
        XCTAssertEqual(ShellTabBarPresentation.automatic.resolved(supportsNativeCapsule: true), .capsule)
        XCTAssertEqual(ShellTabBarPresentation.automatic.resolved(supportsNativeCapsule: false), .classic)
        // The current runtime resolution matches its own capability.
        let expected: ShellTabBarPresentation = ShellTabBarPresentation.supportsNativeCapsule ? .capsule : .classic
        XCTAssertEqual(ShellTabBarPresentation.automatic.resolvedForCurrentSystem, expected)
    }

    func testExplicitPresentationKeepsItsAppearanceOnEverySystem() {
        for capability in [true, false] {
            XCTAssertEqual(ShellTabBarPresentation.classic.resolved(supportsNativeCapsule: capability), .classic)
            XCTAssertEqual(ShellTabBarPresentation.capsule.resolved(supportsNativeCapsule: capability), .capsule)
            XCTAssertEqual(ShellTabBarPresentation.system.resolved(supportsNativeCapsule: capability), .system)
        }
    }

    func testRenderersUseNativeCapsuleOnlyWhenAvailable() {
        XCTAssertEqual(ShellBarRendering.tabBar(.classic, supportsNativeCapsule: true), .classic)
        XCTAssertEqual(ShellBarRendering.tabBar(.classic, supportsNativeCapsule: false), .classic)
        XCTAssertEqual(ShellBarRendering.tabBar(.capsule, supportsNativeCapsule: true), .native)
        XCTAssertEqual(ShellBarRendering.tabBar(.capsule, supportsNativeCapsule: false), .capsule)
        XCTAssertEqual(ShellBarRendering.tabBar(.automatic, supportsNativeCapsule: true), .native)
        XCTAssertEqual(ShellBarRendering.tabBar(.automatic, supportsNativeCapsule: false), .classic)
        XCTAssertEqual(ShellBarRendering.tabBar(.system, supportsNativeCapsule: false), .native)
    }

    func testNavigationHasNoCapsuleForm() {
        XCTAssertEqual(ShellBarRendering.navigation(.system, supportsNativeNavigation: true), .native)
        XCTAssertEqual(ShellBarRendering.navigation(.automatic, supportsNativeNavigation: true), .native)
        XCTAssertEqual(ShellBarRendering.navigation(.automatic, supportsNativeNavigation: false), .classic)
        XCTAssertEqual(ShellBarRendering.navigation(.classic, supportsNativeNavigation: true), .classic)
    }

    func testTabBarOwnsCapsulePresentation() {
        XCTAssertEqual(ShellBarRendering.tabBar(.capsule, supportsNativeCapsule: true), .native)
        XCTAssertEqual(ShellBarRendering.tabBar(.capsule, supportsNativeCapsule: false), .capsule)
    }

    // MARK: - Containers

    func testClassicStaysClassicAndCapsuleStaysCapsuleRegardlessOfSystem() {
        let page = CapsuleFixture()
        let tabs = BoneTabBarController(tabs: [ShellTab(id: "one", title: "一", symbol: "circle", root: page)])
        tabs.loadViewIfNeeded()
        tabs.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)

        tabs.tabBarPresentation = .classic
        XCTAssertEqual(tabs.resolvedTabBarPresentation, .classic)
        XCTAssertNotNil(tabs.classicTabBarView)
        XCTAssertNil(tabs.capsuleTabBarView)

        tabs.tabBarPresentation = .capsule
        XCTAssertEqual(tabs.resolvedTabBarPresentation, .capsule)

        tabs.tabBarPresentation = .automatic
        let expected: ShellTabBarPresentation = ShellTabBarPresentation.supportsNativeCapsule ? .capsule : .classic
        XCTAssertEqual(tabs.resolvedTabBarPresentation, expected)

        tabs.tabBarPresentation = .system
        XCTAssertEqual(tabs.resolvedTabBarPresentation, .system)
    }

    func testCapsuleBarFloatsAndKeepsItsOwnSafeAreaContribution() throws {
        let page = CapsuleFixture()
        let tabs = BoneTabBarController(tabs: [
            ShellTab(id: "one", title: "一", symbol: "circle", root: page),
            ShellTab(id: "two", title: "二", symbol: "square", root: CapsuleFixture()),
            ShellTab(id: "three", title: "三", symbol: "triangle", root: CapsuleFixture())
        ])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        tabs.loadViewIfNeeded()
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        tabs.view.layoutIfNeeded()

        tabs.tabBarPresentation = .capsule
        guard let capsule = tabs.capsuleTabBarView else {
            // iOS 26+ uses the system capsule; there is no self-drawn view to measure.
            XCTAssertTrue(ShellTabBarPresentation.supportsNativeCapsule)
            XCTAssertEqual(tabs.extraBottomSpace, 0)
            return
        }
        XCTAssertEqual(capsule.frame.midX, tabs.view.bounds.midX, accuracy: 0.5)
        XCTAssertGreaterThan(capsule.frame.minX, ShellCapsuleTabBar.horizontalMargin)
        XCTAssertLessThan(capsule.frame.maxY, tabs.view.bounds.maxY)
        // 标签字体会影响胶囊的实际高度，底部须额外预留 8 pt 间距。
        XCTAssertGreaterThanOrEqual(capsule.frame.height, ShellCapsuleTabBar.minimumContentHeight)
        XCTAssertEqual(tabs.extraBottomSpace, capsule.frame.height + 8, accuracy: 0.5)

        tabs.tabBarPresentation = .system
        XCTAssertEqual(tabs.extraBottomSpace, 0, accuracy: 0.5)
        XCTAssertNil(tabs.capsuleTabBarView)
        window.isHidden = true
    }

    func testCapsuleSelectionKeepsControllersAndNavigationStacks() {
        let page = CapsuleFixture()
        let (tabs, navigation) = capsuleContainers(page)
        let detail = CapsuleFixture()
        detail.loadViewIfNeeded()
        navigation.pushViewController(detail, animated: false)
        let roots = tabs.viewControllers!
        tabs.selectedIndex = 1
        let selected = tabs.selectedViewController
        for _ in 0..<3 {
            tabs.tabBarPresentation = .capsule
            tabs.tabBarPresentation = .automatic
        }
        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertTrue(tabs.selectedViewController === selected)
        for (left, right) in zip(tabs.viewControllers!, roots) { XCTAssertTrue(left === right) }
        XCTAssertEqual(navigation.viewControllers.count, 2)
        XCTAssertTrue(navigation.topViewController === detail)
    }

    func testCapsuleModeRestoresNativeTabBarAndAccessibility() {
        let page = CapsuleFixture()
        let tabs = BoneTabBarController(tabs: [ShellTab(id: "one", title: "一", symbol: "circle", root: page)])
        tabs.loadViewIfNeeded()
        tabs.view.layoutIfNeeded()
        let alpha = tabs.tabBar.alpha
        let hidden = tabs.tabBar.accessibilityElementsHidden
        tabs.tabBarPresentation = .capsule
        if ShellTabBarPresentation.supportsNativeCapsule {
            // iOS 26+ draws the capsule natively, so the native bar stays fully functional.
            XCTAssertEqual(tabs.tabBar.alpha, alpha)
            XCTAssertEqual(tabs.tabBar.accessibilityElementsHidden, hidden)
            XCTAssertNil(tabs.capsuleTabBarView)
        } else {
            XCTAssertEqual(tabs.tabBar.alpha, 0)
            XCTAssertTrue(tabs.tabBar.accessibilityElementsHidden)
            XCTAssertNotNil(tabs.capsuleTabBarView)
        }
        tabs.tabBarPresentation = .system
        XCTAssertEqual(tabs.tabBar.alpha, alpha)
        XCTAssertEqual(tabs.tabBar.accessibilityElementsHidden, hidden)
        XCTAssertEqual(tabs.extraBottomSpace, 0, accuracy: 0.5)
    }

    func testCapsuleRendererBelowIOS26OwnsFloatingGeometryAndSelection() {
        // Inject the pre-iOS 26 capability so the SDK capsule renderer runs on any test device.
        ShellTabBarPresentation.capabilityOverride = false
        defer { ShellTabBarPresentation.capabilityOverride = nil }
        let page = CapsuleFixture()
        let tabs = BoneTabBarController(tabs: [
            ShellTab(id: "one", title: "一", symbol: "circle", root: page),
            ShellTab(id: "two", title: "二", symbol: "square", root: CapsuleFixture()),
            ShellTab(id: "three", title: "三", symbol: "triangle", root: CapsuleFixture())
        ])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        tabs.loadViewIfNeeded()
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        tabs.view.layoutIfNeeded()
        tabs.tabBarPresentation = .capsule
        tabs.view.layoutIfNeeded()
        XCTAssertEqual(tabs.resolvedTabBarPresentation, .capsule)
        XCTAssertEqual(tabs.tabBar.alpha, 0)
        guard let capsule = tabs.capsuleTabBarView else {
            XCTFail("The SDK capsule renderer should be visible below iOS 26")
            window.isHidden = true
            return
        }
        // The capsule is centered and sized for its items.
        XCTAssertEqual(capsule.frame.midX, tabs.view.bounds.midX, accuracy: 0.5)
        XCTAssertGreaterThan(capsule.frame.minX, ShellCapsuleTabBar.horizontalMargin)
        XCTAssertLessThan(capsule.frame.maxY, tabs.view.bounds.maxY)
        XCTAssertGreaterThanOrEqual(capsule.frame.height, 52)
        // Reserves only the floating height, not a full-width bar.
        XCTAssertEqual(tabs.extraBottomSpace, capsule.frame.height + 8, accuracy: 0.5)
        // Every destination stays reachable inside the capsule.
        let elements = capsule.accessibilityElements as? [UIView] ?? []
        XCTAssertEqual(elements.count, 3)
        for element in elements {
            XCTAssertGreaterThanOrEqual(element.frame.width, 44)
            XCTAssertTrue(capsule.bounds.insetBy(dx: -1, dy: -1).contains(element.frame))
        }
        XCTAssertTrue(elements.first?.accessibilityTraits.contains(.selected) == true)

        tabs.selectedIndex = 2
        tabs.view.layoutIfNeeded()
        let updated = capsule.accessibilityElements as? [UIView] ?? []
        XCTAssertEqual(updated.count, 3)
        XCTAssertTrue(updated[2].accessibilityTraits.contains(.selected))
        XCTAssertFalse(updated[0].accessibilityTraits.contains(.selected))

        tabs.tabBarPresentation = .system
        XCTAssertNil(tabs.capsuleTabBarView)
        XCTAssertEqual(tabs.extraBottomSpace, 0, accuracy: 0.5)
        XCTAssertEqual(tabs.tabBar.alpha, 1)
        window.isHidden = true
    }

    func testCompatibilityCapsuleMatchesNativeShortTitleWidthsWhenSpaceAllows() throws {
        let originalCapability = ShellTabBarPresentation.capabilityOverride
        ShellTabBarPresentation.capabilityOverride = false
        defer { ShellTabBarPresentation.capabilityOverride = originalCapability }
        let tabs = BoneTabBarController(tabs: (0..<4).map { index in
            ShellTab(id: "tab\(index)", title: "标签\(index + 1)", symbol: "circle", root: CapsuleFixture())
        })
        let controllers = try XCTUnwrap(tabs.viewControllers)
        tabs.tabBarPresentation = .capsule
        tabs.loadViewIfNeeded()
        tabs.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        // iOS 26.0 native capsule widths for one to four short titles on a 402 pt iPhone.
        let referenceWidths: [CGFloat] = [102, 188, 274, 360]
        for (index, width) in referenceWidths.enumerated() {
            let count = index + 1
            tabs.setViewControllers(Array(controllers.prefix(count)), animated: false)
            tabs.view.layoutIfNeeded()
            let capsule = try XCTUnwrap(tabs.capsuleTabBarView)
            capsule.layoutIfNeeded()
            XCTAssertEqual(capsule.frame.width, width, accuracy: 0.5)
            XCTAssertEqual(capsule.frame.midX, 201, accuracy: 0.5)
            let buttons = try XCTUnwrap(capsule.accessibilityElements as? [UIView])
            XCTAssertEqual(buttons.count, count)
            XCTAssertTrue(buttons.allSatisfy { $0.frame.width >= 44 && capsule.bounds.contains($0.frame) })
        }

        tabs.view.frame.size.width = 280
        tabs.view.setNeedsLayout()
        tabs.view.layoutIfNeeded()
        let capsule = try XCTUnwrap(tabs.capsuleTabBarView)
        XCTAssertEqual(capsule.frame.width, 280 - 2 * ShellCapsuleTabBar.horizontalMargin, accuracy: 0.5)
        XCTAssertEqual(capsule.frame.midX, 140, accuracy: 0.5)
        capsule.layoutIfNeeded()
        let buttons = try XCTUnwrap(capsule.accessibilityElements as? [UIView])
        XCTAssertEqual(buttons.count, 4)
        XCTAssertTrue(buttons.allSatisfy { $0.frame.width >= 44 && capsule.bounds.contains($0.frame) })
    }

    func testCompatibilityCapsuleUsesFrostedMaterialOverConfiguredBackground() throws {
        let originalCapability = ShellTabBarPresentation.capabilityOverride
        ShellTabBarPresentation.capabilityOverride = false
        defer { ShellTabBarPresentation.capabilityOverride = originalCapability }
        let (tabs, _) = capsuleContainers(CapsuleFixture())
        let capsule = try XCTUnwrap(tabs.capsuleTabBarView as? ShellCapsuleTabBar)
        let backdrop = try XCTUnwrap(capsule.subviews.compactMap { $0 as? ShellCapsuleBackdrop }.first)
        let effect = try XCTUnwrap(backdrop.subviews.compactMap { $0 as? UIVisualEffectView }.first)
        tabs.backgroundConfiguration = ShellBackgroundConfiguration(source: .color(.systemIndigo))
        tabs.view.layoutIfNeeded()
        XCTAssertEqual(effect.alpha, 1)
        let background = try XCTUnwrap(tabs.backgroundView)
        XCTAssertTrue(background.clipsToBounds)
        XCTAssertEqual(background.layer.cornerRadius, capsule.bounds.height / 2, accuracy: 0.5)
        if UIAccessibility.isReduceTransparencyEnabled {
            XCTAssertNil(effect.effect)
            XCTAssertEqual(backdrop.backgroundColor, .secondarySystemBackground)
        } else {
            XCTAssertTrue(effect.effect is UIBlurEffect)
            XCTAssertEqual(capsule.backdropBlurStyle, .systemThinMaterial)
            XCTAssertGreaterThan(backdrop.layer.borderWidth, 0)
        }
    }

    func testPrimaryScrollContentPassesUnderCapsuleAndRestoresClassic() throws {
        let nativeCapability = ShellTabBarPresentation.supportsNativeCapsule
        defer { ShellTabBarPresentation.capabilityOverride = nil }
        for capability in [nativeCapability, false] {
            ShellTabBarPresentation.capabilityOverride = capability
            let page = CapsuleScrollFixture()
            let tabs = BoneTabBarController(tabs: [
                ShellTab(id: "one", title: "一", symbol: "circle", root: page),
                ShellTab(id: "two", title: "二", symbol: "square", root: CapsuleFixture())
            ])
            tabs.tabBarPresentation = .classic
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            window.rootViewController = tabs
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            tabs.view.layoutIfNeeded()
            let content = page.contentView
            page.scrollView.contentInset.bottom = 13
            if #available(iOS 26.0, *) { page.scrollView.bottomEdgeEffect.isHidden = false }

            let action = ShellTabBarAccessory(id: "test.action", icon: .systemSymbol("plus"), position: .trailing) { }
            for actions in [[ShellTabBarAccessory](), [action]] {
                tabs.tabBarAccessories = actions
                tabs.tabBarPresentation = .capsule
                tabs.view.layoutIfNeeded()
                page.view.layoutIfNeeded()
                let viewport = page.scrollView.convert(page.scrollView.bounds, to: page.view)
                XCTAssertEqual(viewport.maxY, page.view.bounds.maxY, accuracy: 0.5,
                               "Capsule lists must continue through the reserved bar area")
                XCTAssertEqual(page.scrollView.contentInsetAdjustmentBehavior, .always)
                XCTAssertGreaterThanOrEqual(page.scrollView.adjustedContentInset.bottom,
                                             page.view.safeAreaInsets.bottom,
                                             "The last row must still scroll clear of the capsule")
                XCTAssertEqual(page.scrollView.contentInset.bottom, 13, "Preserve the host's own inset")
                XCTAssertNotNil(page.contentView.layer.mask, "Floating lists have a bottom opacity fade")
                page.fadeHeight = 0
                page.refreshScreenConfiguration()
                page.view.layoutIfNeeded()
                XCTAssertNil(page.contentView.layer.mask, "Setting the fade height to zero disables it")
                page.fadeHeight = 80
                page.refreshScreenConfiguration()
                page.view.layoutIfNeeded()
                XCTAssertNotNil(page.contentView.layer.mask)
                if #available(iOS 26.0, *) { XCTAssertTrue(page.scrollView.bottomEdgeEffect.isHidden) }
                if #available(iOS 17.0, *) {
                    XCTAssertEqual(page.view.keyboardLayoutGuide.layoutFrame.minY, page.view.bounds.maxY, accuracy: 0.5,
                                   "A dismissed keyboard must not shorten the under-glass viewport")
                }

                tabs.tabBarPresentation = .classic
                tabs.view.layoutIfNeeded()
                page.view.layoutIfNeeded()
                XCTAssertEqual(page.contentView.frame.maxY,
                               page.view.bounds.maxY - page.view.safeAreaInsets.bottom, accuracy: 0.5)
                XCTAssertEqual(page.scrollView.contentInsetAdjustmentBehavior, .never)
                XCTAssertNil(page.contentView.layer.mask, "Classic bars restore unmasked content")
                if #available(iOS 26.0, *) { XCTAssertFalse(page.scrollView.bottomEdgeEffect.isHidden) }
                XCTAssertGreaterThanOrEqual(page.view.keyboardLayoutGuide.layoutFrame.minY,
                                             page.contentView.frame.maxY - 0.5,
                                             "Classic content remains above the keyboard guide and bar safe area")
                XCTAssertTrue(page.contentView === content, "Mode changes preserve business content")
            }
        }
    }

    func testNonScrollingCapsuleContentKeepsItsSafeBottom() {
        let page = CapsuleFixture()
        let tabs = BoneTabBarController(tabs: [ShellTab(id: "one", title: "一", symbol: "circle", root: page)])
        tabs.tabBarPresentation = .capsule
        tabs.tabBarAccessories = [
            ShellTabBarAccessory(id: "test.action", icon: .systemSymbol("plus"), position: .trailing) { }
        ]
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        tabs.view.layoutIfNeeded()
        page.view.layoutIfNeeded()
        XCTAssertEqual(page.contentView.frame.maxY,
                       page.view.bounds.maxY - page.view.safeAreaInsets.bottom, accuracy: 0.5)
    }

    func testBottomFadeRespectsAndPreservesCustomMasks() {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 240))
        let custom = CALayer()
        view.layer.mask = custom
        let fade = ShellScrollBottomFade()
        fade.update(in: view, height: 80)
        XCTAssertTrue(view.layer.mask === custom)
        fade.remove()
        XCTAssertTrue(view.layer.mask === custom)

        view.layer.mask = nil
        fade.update(in: view, height: 80)
        XCTAssertNotNil(view.layer.mask)
        view.layer.mask = custom
        fade.update(in: view, height: 0)
        XCTAssertTrue(view.layer.mask === custom, "Removing the SDK fade cannot remove a newer host mask")
    }

    func testCompatibilityCapsuleKeepsHeightAndSelectionWidthAcrossLabelModes() throws {
        let originalCapability = ShellTabBarPresentation.capabilityOverride
        ShellTabBarPresentation.capabilityOverride = false
        defer { ShellTabBarPresentation.capabilityOverride = originalCapability }
        let (tabs, _) = capsuleContainers(CapsuleFixture())
        tabs.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        tabs.view.layoutIfNeeded()
        let capsule = try XCTUnwrap(tabs.capsuleTabBarView)
        let heightWithTitles = capsule.frame.height
        let bottomSpaceWithTitles = tabs.extraBottomSpace

        for mode in [ShellTabLabelDisplayMode.never, .selectedOnly, .always] {
            tabs.tabBarStyle.labelDisplayMode = mode
            tabs.view.layoutIfNeeded()
            capsule.layoutIfNeeded()

            XCTAssertEqual(capsule.frame.height, heightWithTitles, accuracy: 0.5)
            XCTAssertEqual(tabs.extraBottomSpace, bottomSpaceWithTitles, accuracy: 0.5)
            let buttons = try XCTUnwrap(capsule.accessibilityElements as? [ShellClassicTabButton])
            XCTAssertEqual(buttons.count, 2)
            for button in buttons {
                XCTAssertEqual(button.selectionPillFrame.width, button.bounds.width - 4, accuracy: 0.5)
            }
        }
    }

    func testCompatibilityCapsuleSlidesAndRetargetsDuringRapidTaps() async throws {
        if #available(iOS 26.0, *) { throw XCTSkip("滑动选中提示用于 iOS 26 以下的胶囊") }
        if UIAccessibility.isReduceMotionEnabled { throw XCTSkip("滑动验证需要关闭系统减弱动态效果") }
        let tabs = BoneTabBarController(tabs: [
            ShellTab(id: "one", title: "一", symbol: "circle", root: CapsuleFixture()),
            ShellTab(id: "two", title: "二", symbol: "square", root: CapsuleFixture()),
            ShellTab(id: "three", title: "三", symbol: "triangle", labelDisplayMode: .never, root: CapsuleFixture())
        ])
        tabs.tabBarPresentation = .capsule
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        let previousWindow = scene?.windows.first(where: \.isKeyWindow)
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previousWindow?.makeKeyAndVisible() }
        window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        let capsule = try XCTUnwrap(tabs.capsuleTabBarView)
        let indicator = try XCTUnwrap(capsule.subviews.first { $0.accessibilityIdentifier == "shell.capsule.selection" })
        let buttons = try XCTUnwrap(capsule.accessibilityElements as? [UIControl])
        XCTAssertEqual(indicator.center.x, buttons[0].center.x, accuracy: 0.5)
        let animationKey = "shell.capsule.selection"
        XCTAssertNil(indicator.layer.animation(forKey: animationKey))
        let originalWidth = indicator.bounds.width

        func tap(_ index: Int) {
            buttons[index].sendActions(for: .touchUpInside)
            window.layoutIfNeeded()
            capsule.layoutIfNeeded()
        }

        tap(2)
        XCTAssertEqual(tabs.selectedIndex, 2)
        XCTAssertTrue(buttons[2].accessibilityTraits.contains(.selected))
        XCTAssertEqual(indicator.center.x, buttons[2].center.x, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(indicator.layer.animation(forKey: animationKey)).duration, 0.22, accuracy: 0.001)
        XCTAssertEqual(indicator.bounds.width, buttons[2].bounds.width - 4, accuracy: 0.5)
        XCTAssertEqual(indicator.bounds.width, originalWidth, accuracy: 0.5)

        let leadingX = buttons[0].center.x
        let trailingX = buttons[2].center.x
        let margin = (trailingX - leadingX) * 0.18
        let deadline = CACurrentMediaTime() + 0.45
        var movingPosition: (x: CGFloat, width: CGFloat)?
        while CACurrentMediaTime() < deadline {
            if let visible = indicator.layer.presentation(),
               visible.position.x > leadingX + margin, visible.position.x < trailingX - margin {
                movingPosition = (visible.position.x, visible.bounds.width)
                break
            }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        let beforeRetarget = try XCTUnwrap(movingPosition)
        XCTAssertEqual(beforeRetarget.width, originalWidth, accuracy: 0.5)
        tap(0)
        XCTAssertEqual(tabs.selectedIndex, 0)
        XCTAssertEqual(indicator.center.x, buttons[0].center.x, accuracy: 0.5)
        let group = try XCTUnwrap(indicator.layer.animation(forKey: animationKey) as? CAAnimationGroup)
        let slide = try XCTUnwrap(group.animations?.first as? CABasicAnimation)
        XCTAssertEqual(try XCTUnwrap(slide.fromValue as? CGFloat), beforeRetarget.x, accuracy: 16)
        let completionDeadline = CACurrentMediaTime() + 1
        while indicator.layer.animation(forKey: animationKey) != nil && CACurrentMediaTime() < completionDeadline {
            try await Task.sleep(nanoseconds: 15_000_000)
        }
        XCTAssertNil(indicator.layer.animation(forKey: animationKey))
        let settled = indicator.layer.presentation() ?? indicator.layer
        XCTAssertEqual(settled.position.x, leadingX, accuracy: 0.5)
        XCTAssertEqual(settled.bounds.width, originalWidth, accuracy: 0.5)
        XCTAssertTrue(buttons[0].accessibilityTraits.contains(.selected))

        UIView.performWithoutAnimation { tap(1) }
        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertEqual(indicator.center.x, buttons[1].center.x, accuracy: 0.5)
        XCTAssertNil(indicator.layer.animation(forKey: animationKey))
    }

    // MARK: - Helpers

    private func capsuleContainers(_ page: CapsuleFixture) -> (BoneTabBarController, BoneNavigationController) {
        let tabs = BoneTabBarController(tabs: [
            ShellTab(id: "one", title: "一", symbol: "circle", root: page),
            ShellTab(id: "two", title: "二", symbol: "square", root: CapsuleFixture())
        ])
        tabs.tabBarPresentation = .capsule
        tabs.loadViewIfNeeded()
        tabs.view.layoutIfNeeded()
        guard let navigation = tabs.viewControllers?.first as? BoneNavigationController else {
            XCTFail("Expected the first tab to be a BoneNavigationController")
            return (tabs, BoneNavigationController(rootViewController: page))
        }
        return (tabs, navigation)
    }
}

@MainActor
private final class CapsuleFixture: BoneViewController {
    let input = UITextField()
    override func viewDidLoad() {
        super.viewDidLoad()
        input.text = "kept"
        contentView.addSubview(input)
    }
}

private extension BoneTabBarController {
    /// Bottom safe-area height this container adds on top of the host's own inset.
    var extraBottomSpace: CGFloat { additionalSafeAreaInsets.bottom }
}

@MainActor
private final class CapsuleScrollFixture: BoneViewController {
    let scrollView = UIScrollView()
    var fadeHeight: CGFloat = 80

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.avoidsKeyboard = true
        screen.floatingTabBarFadeHeight = fadeHeight
    }

    override func buildContent(in contentView: UIView) {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: contentView.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        scrollView.contentSize = CGSize(width: 390, height: 2000)
        registerPrimaryScrollView(scrollView)
    }
}
