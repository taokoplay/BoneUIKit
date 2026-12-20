import UIKit

@MainActor
/// 管理导航栈、经典导航栏、系统导航栏和页面背景的 Shell 导航控制器。
open class BoneNavigationController: UINavigationController {
    /// 请求的导航栏呈现模式；为空时使用系统原生导航栏。
    public var navigationBarPresentation: ShellNavigationBarPresentation? {
        didSet { refreshCurrentBackground() }
    }
    /// 当前导航容器解析出的实际导航栏呈现模式。
    public var resolvedNavigationBarPresentation: ShellNavigationBarPresentation {
        let page = ShellBarBackgroundHost.topScreen(in: topViewController)
        let requested = page?.screenConfiguration.navigationBarPresentation
            ?? navigationBarPresentation ?? .system
        return requested.resolved(
            supportsNativeNavigation: ShellNavigationBarPresentation.supportsNativeNavigation
        )
    }
    /// SDK 绘制的经典导航栏视图；当前呈现模式不是经典栏时为空。
    public var classicNavigationBarView: UIView? {
        resolvedNavigationBarPresentation == .classic ? classicNavigationBar : nil
    }
    private var classicNavigationBar: ShellClassicNavigationBar?
    private var originalNavigationBarAlpha: CGFloat?
    private var originalNavigationBarAccessibilityHidden = false
    private lazy var classicNavigationMask = CALayer()
    private var originalNavigationBarMask: CALayer?
    private var layingOutClassicNavigationBar = false
    @MainActor private final class ClassicNavigationInset {
        weak var controller: UIViewController?
        var contribution: CGFloat = 0
        init(_ controller: UIViewController) { self.controller = controller }
        func restore() {
            guard let controller = controller, contribution != 0 else { return }
            var insets = controller.additionalSafeAreaInsets
            insets.top -= contribution
            contribution = 0
            controller.additionalSafeAreaInsets = insets
        }
    }
    private var classicNavigationInsets: [ObjectIdentifier: ClassicNavigationInset] = [:]
    private var updatingBarPresentation = false
    private var backgroundNavigationSurface: UIView {
        if resolvedNavigationBarPresentation == .classic, let bar = classicNavigationBar { return bar }
        return navigationBar
    }

    internal func refreshBarPresentation() {
        guard isViewLoaded, !updatingBarPresentation else { return }
        updatingBarPresentation = true
        defer { updatingBarPresentation = false }
        let page = ShellBarBackgroundHost.topScreen(in: topViewController)
        page?.refreshNavigationBarLayoutStyle()
        if resolvedNavigationBarPresentation == .classic {
            if originalNavigationBarAlpha == nil {
                originalNavigationBarAlpha = navigationBar.alpha
                originalNavigationBarAccessibilityHidden = navigationBar.accessibilityElementsHidden
            }
            if classicNavigationBar == nil {
                let bar = ShellClassicNavigationBar()
                bar.onBack = { [weak self] in self?.popViewController(animated: true) }
                classicNavigationBar = bar
                let center = NotificationCenter.default
                center.addObserver(self, selector: #selector(navigationEnvironmentDidActivate(_:)),
                                   name: UIWindow.didBecomeKeyNotification, object: nil)
                center.addObserver(self, selector: #selector(navigationEnvironmentDidActivate(_:)),
                                   name: UIScene.didActivateNotification, object: nil)
            }
            suppressNativeNavigationBar()
            navigationBar.accessibilityElementsHidden = true
            let configuration = page?.screenConfiguration.navigation
            let background = configuration?.background ?? backgroundConfiguration
            let media = page?.usesUnifiedBackground == true || (background.map { !$0.source.isEmpty } ?? false)
            let item = topViewController?.navigationItem
            classicNavigationBar?.tintColor = navigationBar.tintColor
            classicNavigationBar?.update(title: configuration?.title ?? item?.title ?? topViewController?.title ?? "",
                subtitle: configuration?.subtitle, largeTitle: configuration?.usesLargeTitle ?? false,
                showsBack: viewControllers.count > 1 && item?.hidesBackButton != true,
                leadingItems: item?.leftBarButtonItems ?? [], trailingItems: item?.rightBarButtonItems ?? [],
                style: page?.effectiveNavigationStyle ?? navigationStyle, material: configuration?.material ?? .automatic,
                showsMediaBackground: media, customTitleView: page?.customTitleForClassicBar())
            layoutClassicNavigationBar()
        } else {
            if let alpha = originalNavigationBarAlpha {
                if #available(iOS 26.0, *), navigationBar.layer.mask === classicNavigationMask {
                    setNativeNavigationBarMask(originalNavigationBarMask)
                }
                originalNavigationBarMask = nil
                navigationBar.alpha = alpha
                navigationBar.accessibilityElementsHidden = originalNavigationBarAccessibilityHidden
                originalNavigationBarAlpha = nil
            }
            classicNavigationBar?.isHidden = true
            classicNavigationBar?.clearCustomTitleView()
            classicNavigationBar?.detachCustomActions()
            classicNavigationBar?.removeFromSuperview()
            for inset in classicNavigationInsets.values { inset.restore() }
            classicNavigationInsets.removeAll()
            page?.installNativeCustomTitle()
        }
        if #available(iOS 27.1, *) { setNeedsUpdateOfVerticalBarConfiguration() }
    }

    private func suppressNativeNavigationBar() {
        // UIKit 的转场可以临时提升原生栏渲染层的 opacity。空遮罩保留栏位几何与原生手势，
        // 同时阻止原生栏参与绘制，直到经典栏退出。
        if #available(iOS 26.0, *), navigationBar.layer.mask !== classicNavigationMask {
            originalNavigationBarMask = navigationBar.layer.mask
            setNativeNavigationBarMask(classicNavigationMask)
        }
        navigationBar.alpha = 0
    }

    private func setNativeNavigationBarMask(_ mask: CALayer?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        navigationBar.layer.mask = mask
        CATransaction.commit()
    }

    @objc private func navigationEnvironmentDidActivate(_ notification: Notification) {
        guard let window = viewIfLoaded?.window, let source = notification.object as? NSObject,
              source === window || source === window.windowScene else { return }
        setNeedsClassicNavigationBarLayout()
    }

    private func setNeedsClassicNavigationBarLayout() {
        guard isViewLoaded, resolvedNavigationBarPresentation == .classic else { return }
        view.setNeedsLayout()
    }

    private var usesFixedNavigationBar: Bool {
        !hidesBarsOnSwipe && !hidesBarsOnTap && !hidesBarsWhenKeyboardAppears && !hidesBarsWhenVerticallyCompact
    }

    private func layoutClassicNavigationBar() {
        guard resolvedNavigationBarPresentation == .classic, let bar = classicNavigationBar,
              !layingOutClassicNavigationBar else { return }
        layingOutClassicNavigationBar = true
        defer { layingOutClassicNavigationBar = false }
        suppressNativeNavigationBar()
        if transitionCoordinator == nil { restoreRemovedClassicNavigationInsets() }

        // 非动画隐藏时 UIKit 可直接移除原生栏；先处理容器的显隐请求，再读取栏位几何。
        if isNavigationBarHidden {
            bar.isHidden = true
            if let page = topViewController { classicNavigationInsets[ObjectIdentifier(page)]?.restore() }
            return
        }
        guard let parent = navigationBar.superview else { return }
        if bar.isHidden && transitionCoordinator?.isInteractive == true { return }

        var frame = navigationBar.convert(navigationBar.bounds, to: parent)
        let containerFrame = navigationBar.convert(navigationBar.bounds, to: view)
        let nativeTop = containerFrame.minY - view.bounds.minY
        let safeTop = view.safeAreaInsets.top
        // 状态栏切换时，一侧已归零，另一侧可能还保留切换前的高度。
        let staleOrigin = min(nativeTop, safeTop) < 0.5 && abs(nativeTop - safeTop) > 0.5
        let isFullWidth = abs(containerFrame.width - view.bounds.width) < 1
        let top: CGFloat
        if staleOrigin, nativeTop >= 0, isFullWidth, usesFixedNavigationBar, transitionCoordinator == nil {
            frame.origin.y -= nativeTop
            top = safeTop
        } else {
            top = max(0, min(safeTop, nativeTop))
            frame.origin.y -= top
        }
        frame.size.height += top
        if bar.topInset != top { bar.topInset = top }
        if bar.superview !== parent { parent.insertSubview(bar, aboveSubview: navigationBar) }
        if bar.frame != frame { bar.frame = frame }
        // 原生视图的临时隐藏并不代表页面请求隐藏经典栏。
        bar.isHidden = false
        if let page = topViewController, page.isViewLoaded {
            let id = ObjectIdentifier(page)
            let inset = classicNavigationInsets[id] ?? ClassicNavigationInset(page)
            classicNavigationInsets[id] = inset
            let headerBottom = bar.convert(bar.bounds, to: page.view).maxY - page.view.bounds.minY
            // 容器与页面的原生安全区可能不同；从页面实测值扣除本 SDK 的旧贡献。
            // 保留宿主自己的 additionalSafeAreaInsets，避免遮挡或重复预留栏位高度。
            let pageSafeTopWithoutContribution = page.view.safeAreaInsets.top - inset.contribution
            let desired = max(0, headerBottom - max(0, pageSafeTopWithoutContribution))
            if abs(desired - inset.contribution) > 0.1 {
                var safe = page.additionalSafeAreaInsets
                safe.top += desired - inset.contribution
                inset.contribution = desired
                page.additionalSafeAreaInsets = safe
            }
        }
        parent.bringSubviewToFront(bar)
    }

    private func restoreRemovedClassicNavigationInsets() {
        let retained = Set(viewControllers.map { ObjectIdentifier($0) })
        for (id, inset) in classicNavigationInsets where !retained.contains(id) {
            inset.restore()
            classicNavigationInsets[id] = nil
        }
    }

    /// iOS 27.1+ 的竖向系统栏行为；经典栏位会关闭系统竖向迁移。
    @available(iOS 27.1, *)
    open override var preferredVerticalBarBehavior: UIVerticalBarBehavior {
        resolvedNavigationBarPresentation == .classic ? .disabled : .automatic
    }

    /// iOS 27.1+ 负责竖向栏行为的子控制器；经典栏位不交给子控制器迁移。
    @available(iOS 27.1, *)
    open override var childForPreferredVerticalBarBehavior: UIViewController? {
        resolvedNavigationBarPresentation == .classic ? nil : topViewController
    }


    internal var shellUnifiedBackgroundHost: ShellUnifiedBackgroundHost?
    /// 当前导航容器使用的统一背景视图；没有已应用配置时为空。
    public var unifiedBackgroundView: ShellBackgroundView? {
        guard let host = shellUnifiedBackgroundHost, host.view.configuration != nil else { return nil }
        return host.view
    }
    internal func ensureUnifiedBackgroundHost() -> ShellUnifiedBackgroundHost {
        if let host = shellUnifiedBackgroundHost { return host }
        let host = ShellUnifiedBackgroundHost(container: self)
        shellUnifiedBackgroundHost = host
        return host
    }

    /// 导航栏的默认样式，包括 Shell 页面的标题对齐和分隔线。
    public var navigationStyle = ShellNavigationStyle() {
        didSet { refreshCurrentBackground() }
    }
    private var originalButtonTint: UIColor?
    private var overridesButtonTint = false

    internal func applyShellButtonTint(_ color: UIColor?) {
        if let color = color {
            if !overridesButtonTint { originalButtonTint = navigationBar.tintColor; overridesButtonTint = true }
            navigationBar.tintColor = color
        } else if overridesButtonTint {
            navigationBar.tintColor = originalButtonTint
            originalButtonTint = nil
            overridesButtonTint = false
        }
    }
    /// 导航栏背景配置；为空时不显示独立导航栏背景。
    public var backgroundConfiguration: ShellBackgroundConfiguration? {
        didSet { refreshCurrentBackground() }
    }
    /// 当前导航栏使用的背景视图；没有背景配置时为空。
    public var backgroundView: ShellBackgroundView? { backgroundHost?.view }
    private var backgroundHost: ShellBarBackgroundHost?
    private var legacySnapshot: ShellNavigationBackgroundSnapshot?
    private var shellIsVisible = false

    /// 使用指定根控制器创建导航控制器。
    /// - Parameter rootViewController: 导航栈的根页面控制器。
    public override init(rootViewController: UIViewController) {
        super.init(rootViewController: rootViewController)
        navigationBar.prefersLargeTitles = true
    }

    /// 从归档恢复导航控制器。
    /// - Parameter coder: 用于解码控制器的归档对象。
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        navigationBar.prefersLargeTitles = true
    }

    /// 导航控制器即将显示时刷新栏位和背景。
    /// - Parameter animated: 导航控制器出现是否带有动画。
    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        shellIsVisible = false
        refreshCurrentBackground()
    }

    /// 导航控制器完成显示后恢复背景播放。
    /// - Parameter animated: 导航控制器出现是否带有动画。
    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        shellIsVisible = true
        refreshCurrentBackground()
    }

    /// 导航控制器即将隐藏时暂停背景播放。
    /// - Parameter animated: 导航控制器消失是否带有动画。
    open override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        shellIsVisible = false
        backgroundView?.setPlaybackActive(false)
        shellUnifiedBackgroundHost?.pause()
    }

    open override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        setNeedsClassicNavigationBarLayout()
    }

    /// 导航控制器布局完成后同步经典导航栏和背景位置。
    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutClassicNavigationBar()
        backgroundHost?.layout(in: backgroundNavigationSurface)
        shellUnifiedBackgroundHost?.layout()
    }

    /// 导航栏显隐变化后同步主滚动视图的顶部效果。
    open override func setNavigationBarHidden(_ hidden: Bool, animated: Bool) {
        let changed = isNavigationBarHidden != hidden
        super.setNavigationBarHidden(hidden, animated: animated)
        setNeedsClassicNavigationBarLayout()
        if #available(iOS 26.0, *), isViewLoaded, changed {
            ShellBarBackgroundHost.topScreen(in: topViewController)?.refreshNavigationBarLayoutStyle()
        }
    }

    /// 推入页面前预取其背景资源并刷新当前背景。
    /// - Parameters:
    ///   - viewController: 要推入导航栈的页面控制器。
    ///   - animated: 推入操作是否带有动画。
    open override func pushViewController(_ viewController: UIViewController, animated: Bool) {
        prepareBackgrounds(for: viewController)
        backgroundView?.setPlaybackActive(false)
        super.pushViewController(viewController, animated: animated)
        refreshAfterTransition()
    }

    /// 弹出当前页面并在转换完成后刷新背景。
    /// - Parameter animated: 弹出操作是否带有动画。
    /// - Returns: 被弹出的页面控制器；没有可弹出页面时返回 nil。
    @discardableResult
    open override func popViewController(animated: Bool) -> UIViewController? {
        if viewControllers.count > 1 { prepareBackgrounds(for: viewControllers[viewControllers.count - 2]) }
        backgroundView?.setPlaybackActive(false)
        let result = super.popViewController(animated: animated)
        refreshAfterTransition()
        return result
    }
    private func prepareBackgrounds(for controller: UIViewController) {
        guard isViewLoaded, let page = ShellBarBackgroundHost.topScreen(in: controller) else { return }
        page.prepareBackgroundAssets(pageSize: tabBarController?.view.bounds.size ?? view.bounds.size, navigationSize: navigationBar.bounds.size, tabSize: tabBarController?.tabBar.bounds.size ?? .zero, scale: traitCollection.displayScale, traits: traitCollection)
    }
    private func refreshAfterTransition() {
        guard isViewLoaded else { return }
        if let coordinator = transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { [weak self] _ in
                self?.restoreRemovedClassicNavigationInsets()
                self?.refreshCurrentBackground()
                self?.setNeedsClassicNavigationBarLayout()
            }
        } else {
            restoreRemovedClassicNavigationInsets()
            refreshCurrentBackground()
        }
    }
    private func refreshCurrentBackground() {
        guard isViewLoaded else { return }
        if let page = ShellBarBackgroundHost.topScreen(in: topViewController), page.isViewLoaded {
            page.refreshShellBarBackgrounds(playbackActive: shellIsVisible)
        } else {
            if topViewController == nil || !(topViewController is BoneViewController) {
                shellUnifiedBackgroundHost?.deactivate()
                if let tabs = tabBarController as? BoneTabBarController, tabs.selectedViewController === self {
                    tabs.shellUnifiedBackgroundHost?.deactivate()
                }
            }
            applyShellBackground(nil, playbackActive: shellIsVisible)
            applyShellButtonTint(navigationStyle.buttons.color)
        }
    }
    internal func applyShellBackground(_ override: ShellBackgroundConfiguration?, playbackActive: Bool, unifiedBackground: Bool = false) {
        guard isViewLoaded else { return }
        let configuration = override ?? backgroundConfiguration
        let enabled = !unifiedBackground && (configuration.map { !$0.source.isEmpty } ?? false)
        refreshBarPresentation()
        if enabled, backgroundHost == nil {
            backgroundHost = ShellBarBackgroundHost(bar: navigationBar, container: view, priority: 20, extendsToStatusArea: true)
            backgroundHost?.view.accessibilityIdentifier = "shell.background.navigation"
        }
        backgroundHost?.layout(in: backgroundNavigationSurface)
        backgroundHost?.view.apply(enabled ? configuration : nil)
        backgroundHost?.view.setPlaybackActive(playbackActive && enabled)
        if !(topViewController is BoneViewController), let top = topViewController {
            if enabled {
                if legacySnapshot?.controller !== top {
                    legacySnapshot?.restore()
                    legacySnapshot = ShellNavigationBackgroundSnapshot(controller: top)
                }
                let appearance = ShellBarBackgroundHost.navigationAppearance()
                top.navigationItem.standardAppearance = appearance
                top.navigationItem.scrollEdgeAppearance = appearance
                top.navigationItem.compactAppearance = appearance
                top.navigationItem.compactScrollEdgeAppearance = appearance
            } else {
                legacySnapshot?.restore()
                legacySnapshot = nil
            }
        }
    }

    /// 页面状态栏样式由当前顶部控制器决定。
    open override var childForStatusBarStyle: UIViewController? { topViewController }
    /// 状态栏隐藏状态由当前顶部控制器决定。
    open override var childForStatusBarHidden: UIViewController? { topViewController }
    /// Home Indicator 自动隐藏状态由当前顶部控制器决定。
    open override var childForHomeIndicatorAutoHidden: UIViewController? { topViewController }
}
