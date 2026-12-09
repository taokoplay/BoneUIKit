import UIKit
import BoneScrollSupport

/// 两种列表共用的展示协调器；不接管 delegate、dataSource、backgroundView 或 tableFooterView。
@MainActor
public final class BoneListPresentation: NSObject {
    public let statusView = BoneStatusView()
    public let loadMoreView = BoneLoadMoreView()
    public let refreshControl = UIRefreshControl()

    /// 稳定数据在尺寸切换后保留顶部条目；编辑中的控件优先保持可见，拖动时沿用原生行为。
    public var preservesVisibleContentOnResize: Bool {
        get { self.viewportCoordinator.isEnabled }
        set { self.viewportCoordinator.isEnabled = newValue }
    }

    /// iOS 26 起的顶部渐隐隐藏偏好。导航栏临时隐藏渐隐时，退出后采用最新偏好。
    public var hidesTopScrollEdgeEffect = false {
        didSet {
            if #available(iOS 26.0, *), let scrollView {
                ScrollEdgePolicy.top.setPreferredHidden(hidesTopScrollEdgeEffect, on: scrollView)
            }
        }
    }

    /// iOS 26 起的底部渐隐隐藏偏好，默认为 false。浮动标签栏临时隐藏渐隐，退出时采用最新偏好。
    public var hidesBottomScrollEdgeEffect = false {
        didSet {
            if #available(iOS 26.0, *), let scrollView {
                ScrollEdgePolicy.bottom.setPreferredHidden(hidesBottomScrollEdgeEffect, on: scrollView)
            }
        }
    }

    public var refreshEnabled = false {
        didSet { self.updateRefreshControl() }
    }
    public var loadMoreEnabled = false {
        didSet { self.render(self.controller.state) }
    }
    /// 仅由用户拖动或减速滚动触发；默认关闭，开启前需设置 onLoad。
    public var automaticallyLoadsMore = false
    /// 距内容末尾多少 pt 开始加载，默认 160；负数按 0 处理。
    public var loadMoreThreshold: CGFloat = 160
    /// 追加页脚的最小高度；会按当前页脚字体放大。
    public var footerHeight: CGFloat = 56 {
        didSet { self.render(self.controller.state) }
    }
    public var messages = BoneListMessages() {
        didSet {
            self.statusView.messages = self.messages
            self.loadMoreView.messages = self.messages
            self.render(self.controller.state)
        }
    }
    /// 仅在 loading/empty/failed 时调用；返回 nil 使用默认视图。自定义视图自行绑定重试事件。
    public var stateViewProvider: ((BoneListState) -> UIView?)? {
        didSet { self.render(self.controller.state) }
    }

    private weak var scrollView: UIScrollView?
    private let controller: BoneLoadController
    private let viewportCoordinator: BoneViewportCoordinator
    private var observations: [NSKeyValueObservation] = []
    private var preservedRefreshControl: UIRefreshControl?
    private var customStateView: UIView?
    private var footerInset: CGFloat = 0

    internal init(scrollView: UIScrollView, controller: BoneLoadController) {
        self.scrollView = scrollView
        self.controller = controller
        self.viewportCoordinator = BoneViewportCoordinator(scrollView: scrollView)
        super.init()
        scrollView.addSubview(self.statusView)
        scrollView.addSubview(self.loadMoreView)
        self.refreshControl.addTarget(self, action: #selector(self.refreshAction), for: .valueChanged)
        self.statusView.onRetry = { [weak self] in
            guard let self else { return }
            self.request(self.controller.state.failedKind ?? .refresh)
        }
        self.loadMoreView.onAction = { [weak self] in
            guard let self else { return }
            self.request(self.controller.state.failedKind ?? .loadMore)
        }
        controller.renderState = { [weak self] state in self?.render(state) }
        self.observations = [
            // UIKit 属性在主线程变更；KVO 同步交付，在此校验并恢复 MainActor 隔离。
            scrollView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    self?.layout()
                    self?.viewportCoordinator.contentOffsetDidChange()
                    self?.considerAutomaticLoadMore()
                }
            },
            scrollView.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scrollView?.setNeedsLayout() }
            }
        ]
        self.render(controller.state)
    }

    /// 根据当前状态重新应用文案和展示；不会发出加载请求。
    public func refreshAppearance() {
        self.render(self.controller.state)
    }

    internal func prepareForResize(to bounds: CGRect) {
        self.viewportCoordinator.prepareForResize(to: bounds)
    }

    internal func updateReservedRegions() {
        self.viewportCoordinator.updateReservedRegions()
    }

    internal func cancelPendingResize() {
        self.viewportCoordinator.cancelPendingResize()
    }

    internal func didLayoutContent() {
        self.viewportCoordinator.didLayoutContent()
        self.updateFooterHeightIfNeeded()
    }

    private func updateFooterHeightIfNeeded() {
        let showsFooter = self.loadMoreEnabled && self.controller.state.itemCount > 0
        let fontHeight = self.loadMoreView.button.titleLabel?.font.lineHeight ?? 18
        let height = showsFooter ? max(44, self.footerHeight.isFinite ? self.footerHeight : 56, fontHeight * 2 + 16) : 0
        self.updateFooterInset(height)
    }

    private func request(_ kind: BoneLoadKind) {
        guard self.controller.onRequest != nil else {
            self.refreshControl.endRefreshing()
            return
        }
        self.controller.begin(kind)
    }

    @objc private func refreshAction() {
        self.request(.refresh)
    }

    private func updateRefreshControl() {
        guard let scrollView else { return }
        if self.refreshEnabled {
            if scrollView.refreshControl !== self.refreshControl {
                self.preservedRefreshControl = scrollView.refreshControl
                scrollView.refreshControl = self.refreshControl
            }
            scrollView.alwaysBounceVertical = true
        } else if scrollView.refreshControl === self.refreshControl {
            self.refreshControl.endRefreshing()
            scrollView.refreshControl = self.preservedRefreshControl
            self.preservedRefreshControl = nil
        }
        self.render(self.controller.state)
    }

    private func render(_ state: BoneListState) {
        guard let scrollView else { return }
        self.statusView.render(state.content)
        let wantsOverlay: Bool
        switch state.content {
        case .loading, .empty, .failed: wantsOverlay = true
        case .idle, .content: wantsOverlay = false
        }
        let customView = wantsOverlay ? self.stateViewProvider?(state) : nil
        if customView !== self.customStateView {
            self.customStateView?.removeFromSuperview()
            self.customStateView = customView
            if let customView { scrollView.addSubview(customView) }
        }
        if customView != nil { self.statusView.isHidden = true }

        let showsFooter = self.loadMoreEnabled && state.itemCount > 0
        self.loadMoreView.isHidden = !showsFooter
        self.loadMoreView.render(state)
        self.updateFooterHeightIfNeeded()

        if self.refreshEnabled, state.activeRequest?.kind == .refresh {
            if !self.refreshControl.isRefreshing { self.refreshControl.beginRefreshing() }
        } else if self.refreshControl.isRefreshing {
            self.refreshControl.endRefreshing()
        }
        self.layout()
        scrollView.setNeedsLayout()
    }

    /// 只增减 SDK 自己的页脚份额，保留宿主当前其他边距和滚动条设置。
    private func updateFooterInset(_ value: CGFloat) {
        guard let scrollView, abs(value - self.footerInset) > 0.01 else { return }
        let difference = value - self.footerInset
        self.footerInset = value
        var insets = scrollView.contentInset
        insets.bottom += difference
        scrollView.contentInset = insets
    }

    /// 纯视图布局；由原生视图在 super.layoutSubviews 之后调用，不启动任务。
    internal func layout() {
        guard let scrollView else { return }
        let inset = scrollView.adjustedContentInset
        let rect = scrollView.bounds.inset(by: inset)
        let viewport = CGRect(x: rect.minX, y: rect.minY, width: max(0, rect.width), height: max(0, rect.height))
        self.statusView.frame = viewport
        self.customStateView?.frame = viewport
        self.loadMoreView.frame = CGRect(
            x: inset.left,
            y: max(0, scrollView.contentSize.height),
            width: max(0, scrollView.bounds.width - inset.left - inset.right),
            height: self.footerInset
        )
        if !self.statusView.isHidden { scrollView.bringSubviewToFront(self.statusView) }
        if let customStateView { scrollView.bringSubviewToFront(customStateView) }
        if !self.loadMoreView.isHidden { scrollView.bringSubviewToFront(self.loadMoreView) }
    }

    private func considerAutomaticLoadMore() {
        guard let scrollView,
              self.automaticallyLoadsMore, self.loadMoreEnabled,
              self.controller.onRequest != nil,
              scrollView.isDragging || scrollView.isDecelerating,
              !self.controller.state.isLoading,
              self.controller.state.errorMessage == nil,
              self.controller.state.hasMore, self.controller.state.itemCount > 0 else { return }
        let visibleBottom = scrollView.contentOffset.y + scrollView.bounds.height - scrollView.adjustedContentInset.bottom
        let threshold = self.loadMoreThreshold.isFinite ? max(0, self.loadMoreThreshold) : 160
        if visibleBottom >= scrollView.contentSize.height - threshold {
            self.controller.begin(.loadMore)
        }
    }
}

/// 共享加载和展示入口。两个控件各自保留原生数据源、Cell 和布局 API。
@MainActor
public protocol BoneListView: BoneListLoading {
    var presentation: BoneListPresentation { get }
}

public extension BoneListView {
    var preservesVisibleContentOnResize: Bool {
        get { self.presentation.preservesVisibleContentOnResize }
        set { self.presentation.preservesVisibleContentOnResize = newValue }
    }

    /// 是否隐藏 iOS 26 起的顶部滚动边缘渐隐。
    var hidesTopScrollEdgeEffect: Bool {
        get { self.presentation.hidesTopScrollEdgeEffect }
        set { self.presentation.hidesTopScrollEdgeEffect = newValue }
    }

    /// 是否隐藏 iOS 26 起的底部滚动边缘渐隐。
    var hidesBottomScrollEdgeEffect: Bool {
        get { self.presentation.hidesBottomScrollEdgeEffect }
        set { self.presentation.hidesBottomScrollEdgeEffect = newValue }
    }

    var refreshEnabled: Bool {
        get { self.presentation.refreshEnabled }
        set { self.presentation.refreshEnabled = newValue }
    }
    var loadMoreEnabled: Bool {
        get { self.presentation.loadMoreEnabled }
        set { self.presentation.loadMoreEnabled = newValue }
    }
    var automaticallyLoadsMore: Bool {
        get { self.presentation.automaticallyLoadsMore }
        set { self.presentation.automaticallyLoadsMore = newValue }
    }
    var messages: BoneListMessages {
        get { self.presentation.messages }
        set { self.presentation.messages = newValue }
    }
    var statusView: BoneStatusView { self.presentation.statusView }
    var loadMoreView: BoneLoadMoreView { self.presentation.loadMoreView }
}
