import BoneUIKit

final class TableDemoListController: BoneViewController, UITableViewDataSource, UITableViewDelegate,
    UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UITextFieldDelegate {
    private typealias Surface = UIScrollView & BoneListView

    private enum Mode: Int {
        case list, grid, tags, mixed
    }

    private enum Fixture {
        case page, empty, failure
    }

    private enum ParameterGroup: Int {
        case loading, viewport, status, content, card, accessory, layout
    }

    private static let pageSize = 8
    private static let titles = [
        "基础项目", "分组容器", "可编辑标签", "数量项目", "自定义操作", "备注",
        "分区项目", "用于观察文字折行的长标题", "校验项", "筛选条件", "标签组", "日期",
        "优先级", "区域", "分类选项", "状态", "辅助信息", "尺寸参考", "间距", "长标签示例",
        "显示选项", "字段", "组合项目", "最后一项"
    ]

    private let listHost = UIView()
    private let regionGuide = TableDemoRegionGuide()
    private let modeControl = UISegmentedControl(items: ["列表", "网格", "标签", "混排"])
    private let categoryControl = UISegmentedControl(items: ["请求", "视口", "状态", "内容", "卡片", "附件", "布局"])
    private let statusLabel = UILabel()
    private let eventLabel = UILabel()
    private let settingsScroll = TableDemoSettingsScrollView()
    private let settingsStack = UIStackView()
    private let tagSizer = BoneTextContentView(frame: .zero)
    private var settingsHeight: NSLayoutConstraint?
    private var regularWidth: NSLayoutConstraint?
    private var narrowWidth: NSLayoutConstraint?

    private lazy var settingsButton = compactButton("收起参数", id: "demo.table.parameters") { [weak self] in
        self?.toggleParameters()
    }
    private lazy var refreshButton = requestButton("刷新", id: "demo.table.refresh", kind: .refresh)
    private lazy var moreButton = requestButton("加载更多", id: "demo.table.more", kind: .loadMore)
    private lazy var actionButtons = [
        refreshButton, moreButton,
        requestButton("空态", id: "demo.table.empty", kind: .refresh, fixture: .empty),
        requestButton("模拟失败", id: "demo.table.fail", kind: .initial, fixture: .failure)
    ]
    private lazy var quickActions = horizontalStack(actionButtons)

    private var surface: Surface?
    private var mode = Mode.list
    private var settings = Settings()
    private var itemOrder = Array(TableDemoListController.titles.indices)
    private var itemCount = 0
    private var selectedID: Int?
    private var accessoryValues: [Int: BoneCellAccessoryValue] = [:]
    private var savedAnchor: BoneScrollAnchor<Int>?
    private var nextFixture = Fixture.page

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigation.title = "Table 列表组件"
        screen.avoidsKeyboard = settings.avoidsKeyboard
    }

    override func buildContent(in contentView: UIView) {
        contentView.backgroundColor = .systemGroupedBackground
        modeControl.accessibilityIdentifier = "demo.table.mode"
        modeControl.selectedSegmentIndex = Mode.list.rawValue
        modeControl.addTarget(self, action: #selector(modeChanged), for: .valueChanged)
        categoryControl.accessibilityIdentifier = "demo.table.parameters.category"
        categoryControl.selectedSegmentIndex = ParameterGroup.loading.rawValue
        categoryControl.addTarget(self, action: #selector(rebuildParameters), for: .valueChanged)

        for label in [statusLabel, eventLabel] {
            label.font = .preferredFont(forTextStyle: .footnote)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .secondaryLabel
        }
        statusLabel.accessibilityIdentifier = "demo.table.status"
        statusLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        statusLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        eventLabel.accessibilityIdentifier = "demo.table.event"
        eventLabel.textAlignment = .right
        eventLabel.lineBreakMode = .byTruncatingTail
        let statusRow = UIStackView(arrangedSubviews: [statusLabel, eventLabel])
        statusRow.spacing = 8

        let reset = compactButton("恢复默认", id: "demo.table.reset") { [weak self] in self?.resetDemo() }
        let toolbar = horizontalStack([settingsButton, reset])
        configureSettingsScroll()

        listHost.accessibilityIdentifier = "demo.table.preview"
        listHost.backgroundColor = .secondarySystemGroupedBackground
        listHost.layer.cornerRadius = 12
        listHost.clipsToBounds = true
        regionGuide.translatesAutoresizingMaskIntoConstraints = false
        regionGuide.isHidden = true
        listHost.addSubview(regionGuide)

        let stack = UIStackView(arrangedSubviews: [modeControl, quickActions, statusRow, listHost,
                                                    toolbar, categoryControl, settingsScroll])
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        let previewMinimum = listHost.heightAnchor.constraint(greaterThanOrEqualToConstant: 112)
        previewMinimum.priority = UILayoutPriority(800)
        let inspectorMinimum = settingsScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 64)
        inspectorMinimum.priority = UILayoutPriority(810)
        let inspectorHeight = settingsScroll.heightAnchor.constraint(equalTo: contentView.heightAnchor, multiplier: 0.34)
        inspectorHeight.priority = UILayoutPriority(730)
        settingsHeight = inspectorHeight
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
            settingsScroll.heightAnchor.constraint(lessThanOrEqualToConstant: 296),
            previewMinimum, inspectorMinimum, inspectorHeight,
            regionGuide.topAnchor.constraint(equalTo: listHost.topAnchor),
            regionGuide.bottomAnchor.constraint(equalTo: listHost.bottomAnchor)
        ])
        show(.list, preservingState: false)
        surface?.beginLoading()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let hidesActions = contentView.bounds.height < 250
        if quickActions.isHidden != hidesActions { quickActions.isHidden = hidesActions }
    }

    private func configureSettingsScroll() {
        settingsScroll.accessibilityIdentifier = "demo.table.parameters.scroll"
        settingsScroll.keyboardDismissMode = .interactive
        settingsScroll.scrollsToTop = false
        settingsScroll.contentInsetAdjustmentBehavior = .never
        settingsStack.axis = .vertical
        settingsStack.spacing = 12
        settingsStack.translatesAutoresizingMaskIntoConstraints = false
        settingsScroll.addSubview(settingsStack)
        NSLayoutConstraint.activate([
            settingsStack.topAnchor.constraint(equalTo: settingsScroll.contentLayoutGuide.topAnchor, constant: 4),
            settingsStack.leadingAnchor.constraint(equalTo: settingsScroll.contentLayoutGuide.leadingAnchor),
            settingsStack.trailingAnchor.constraint(equalTo: settingsScroll.contentLayoutGuide.trailingAnchor),
            settingsStack.bottomAnchor.constraint(equalTo: settingsScroll.contentLayoutGuide.bottomAnchor, constant: -12),
            settingsStack.widthAnchor.constraint(equalTo: settingsScroll.frameLayoutGuide.widthAnchor)
        ])
    }

    private func horizontalStack(_ views: [UIView]) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.distribution = .fillEqually
        stack.spacing = 6
        return stack
    }

    private func compactButton(_ title: String, id: String, handler: @escaping () -> Void) -> UIButton {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = title
        configuration.buttonSize = .small
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 2, bottom: 4, trailing: 2)
        let button = UIButton(configuration: configuration)
        button.accessibilityIdentifier = id
        let height = button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        height.priority = UILayoutPriority(900)
        height.isActive = true
        button.addAction(UIAction { _ in handler() }, for: .touchUpInside)
        return button
    }

    private func requestButton(_ title: String, id: String, kind: BoneLoadKind, fixture: Fixture = .page) -> UIButton {
        compactButton(title, id: id) { [weak self] in
            self?.start(kind, fixture: fixture, clear: kind == .initial)
        }
    }

    private func toggleParameters() {
        if settingsScroll.isHidden {
            categoryControl.isHidden = false
            settingsScroll.isHidden = false
            settingsHeight?.isActive = true
            settingsButton.configuration?.title = "收起参数"
        } else {
            settingsScroll.endEditing(true)
            settingsHeight?.isActive = false
            categoryControl.isHidden = true
            settingsScroll.isHidden = true
            settingsButton.configuration?.title = "展开参数"
        }
    }

    private func resetDemo() {
        view.endEditing(true)
        settings = Settings()
        itemOrder = Array(Self.titles.indices)
        itemCount = 0
        selectedID = nil
        accessoryValues.removeAll()
        savedAnchor = nil
        nextFixture = .page
        modeControl.selectedSegmentIndex = Mode.list.rawValue
        categoryControl.selectedSegmentIndex = ParameterGroup.loading.rawValue
        refreshScreenConfiguration()
        show(.list, preservingState: false)
        surface?.beginLoading()
    }

    @objc private func modeChanged() {
        guard let selection = Mode(rawValue: modeControl.selectedSegmentIndex), selection != mode else { return }
        if surface?.loadState.isLoading == true {
            modeControl.selectedSegmentIndex = mode.rawValue
            return
        }
        show(selection)
    }

    private func show(_ mode: Mode, preservingState: Bool = true) {
        let previousState = preservingState ? surface?.loadState : nil
        surface?.onLoad = nil
        surface?.loadController.onStateChange = nil
        surface?.cancelLoading()
        (surface as? UITableView)?.dataSource = nil
        (surface as? UICollectionView)?.dataSource = nil
        surface?.removeFromSuperview()
        self.mode = mode

        let list = makeSurface()
        surface = list
        list.backgroundColor = .clear
        list.keyboardDismissMode = .onDrag
        list.translatesAutoresizingMaskIntoConstraints = false
        listHost.insertSubview(list, belowSubview: regionGuide)
        let regular = list.widthAnchor.constraint(equalTo: listHost.widthAnchor)
        let narrow = list.widthAnchor.constraint(equalTo: listHost.widthAnchor, multiplier: 0.69)
        regularWidth = regular
        narrowWidth = narrow
        NSLayoutConstraint.activate([
            list.topAnchor.constraint(equalTo: listHost.topAnchor),
            list.centerXAnchor.constraint(equalTo: listHost.centerXAnchor),
            list.bottomAnchor.constraint(equalTo: listHost.bottomAnchor),
            regionGuide.leftAnchor.constraint(equalTo: list.leftAnchor),
            regionGuide.rightAnchor.constraint(equalTo: list.rightAnchor),
            settings.narrowPreview ? narrow : regular
        ])
        registerPrimaryScrollView(list)
        configurePresentationCallbacks(on: list)
        configureStateProvider(on: list)
        applyPresentation()
        regionGuide.setVisible(settings.showsRegionGuide)

        // Restore completed state without issuing an offline fixture request or discarding retained rows.
        if let state = previousState, state.content != .idle {
            list.setContentState(itemCount: itemCount, hasMore: state.hasMore)
            if let message = state.errorMessage, let request = list.beginLoading(state.failedKind ?? .initial) {
                list.finishLoading(request, outcome: .failure(message: message))
            }
        }
        list.onLoad = { [weak self] request in self?.loadFixture(for: request) }
        list.loadController.onStateChange = { [weak self] state in self?.updateControls(state) }
        updateControls(list.loadState)
        if selectedID != nil {
            view.layoutIfNeeded()
            restoreSelection()
        }
        rebuildParameters()
    }

    private func makeSurface() -> Surface {
        if let layout = makeCollectionLayout() {
            let collection = BoneCollectionView(frame: .zero, collectionViewLayout: layout)
            collection.accessibilityIdentifier = "demo.table.collection"
            collection.semanticContentAttribute = mode == .tags && settings.tagRTL ? .forceRightToLeft : .unspecified
            collection.register(TableDemoCollectionCell.self, forCellWithReuseIdentifier: "collection")
            for kind in [UICollectionView.elementKindSectionHeader, UICollectionView.elementKindSectionFooter] {
                collection.register(TableDemoSectionView.self, forSupplementaryViewOfKind: kind, withReuseIdentifier: kind)
            }
            collection.dataSource = self
            collection.delegate = self
            return collection
        }

        let table = BoneTableView(frame: .zero, style: .plain)
        table.accessibilityIdentifier = "demo.table.list"
        table.separatorStyle = .none
        table.sectionHeaderTopPadding = 0
        configureTableSizing(table)
        table.register(BoneTableCell.self, forCellReuseIdentifier: "table")
        table.register(TableDemoContainerCell.self, forCellReuseIdentifier: "container")
        table.dataSource = self
        table.delegate = self
        return table
    }

    private func start(_ kind: BoneLoadKind, fixture: Fixture = .page, clear: Bool = false) {
        guard let surface, !surface.loadState.isLoading else { return }
        if clear {
            itemCount = 0
            selectedID = nil
            reload(surface)
            surface.setContentState(itemCount: 0)
        }
        nextFixture = fixture
        if surface.beginLoading(kind) == nil { nextFixture = .page }
    }

    private func loadFixture(for request: BoneLoadRequest) {
        let fixture = nextFixture
        let failureMessage = settings.failureMessage
        nextFixture = .page
        setEvent("请求 · \(requestName(request.kind))")
        DispatchQueue.main.asyncAfter(deadline: .now() + settings.requestDelay) { [weak self] in
            guard let self, let surface = self.surface, surface.loadController.isCurrent(request) else { return }
            if fixture == .failure {
                surface.finishLoading(request, outcome: .failure(message: failureMessage))
                return
            }
            let start = request.kind == .loadMore ? self.itemCount : 0
            let count = fixture == .empty ? 0 : min(start + Self.pageSize, Self.titles.count)
            surface.finishLoading(request, outcome: .success(itemCount: count, hasMore: count > 0 && count < Self.titles.count)) {
                self.itemCount = count
                self.reload(surface)
                if request.kind != .loadMore {
                    let inset = surface.adjustedContentInset
                    surface.setContentOffset(CGPoint(x: -inset.left, y: -inset.top), animated: false)
                }
            }
        }
    }

    private func reload(_ surface: Surface) {
        (surface as? UITableView)?.reloadData()
        if let collection = surface as? UICollectionView {
            collection.reloadData()
            collection.collectionViewLayout.invalidateLayout()
        }
        restoreSelection()
    }

    private func updateControls(_ state: BoneListState) {
        modeControl.isEnabled = !state.isLoading
        actionButtons.forEach { $0.isEnabled = !state.isLoading }
        refreshButton.isEnabled = !state.isLoading && settings.refreshEnabled
        moreButton.isEnabled = !state.isLoading && state.hasMore && settings.loadMoreEnabled
        if let request = state.activeRequest {
            statusLabel.text = "\(requestName(request.kind))中…"
        } else if state.errorMessage != nil {
            statusLabel.text = state.itemCount > 0 ? "\(requestName(state.failedKind ?? .refresh))失败 · \(state.itemCount) 条" : "加载失败"
        } else {
            switch state.content {
            case .idle: statusLabel.text = "空闲"
            case .empty: statusLabel.text = "空态 · 0 条"
            default: statusLabel.text = "已加载 \(state.itemCount) 条"
            }
        }
    }

    private func requestName(_ kind: BoneLoadKind) -> String {
        switch kind {
        case .initial: return "初次加载"
        case .refresh: return "刷新"
        case .loadMore: return "加载更多"
        }
    }

    private func setEvent(_ text: String?) { eventLabel.text = text }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

// MARK: - Loading, presentation, and viewport cases

private extension TableDemoListController {
    func applyPresentation() {
        guard let list = surface else { return }
        let presentation = list.presentation
        list.preservesVisibleContentOnResize = settings.preservesVisibleContent
        list.hidesTopScrollEdgeEffect = settings.hidesTopEdge
        list.hidesBottomScrollEdgeEffect = settings.hidesBottomEdge
        if list.refreshEnabled != settings.refreshEnabled { list.refreshEnabled = settings.refreshEnabled }
        if list.loadMoreEnabled != settings.loadMoreEnabled { list.loadMoreEnabled = settings.loadMoreEnabled }
        list.automaticallyLoadsMore = settings.automaticPaging
        presentation.loadMoreThreshold = settings.threshold
        if presentation.footerHeight != settings.footerHeight { presentation.footerHeight = settings.footerHeight }

        presentation.refreshControl.tintColor = settings.refreshTint
        presentation.refreshControl.attributedTitle = settings.refreshTitle.isEmpty
            ? nil : NSAttributedString(string: settings.refreshTitle)

        let status = list.statusView
        status.showsEmptyRetry = settings.showsEmptyRetry
        status.emptyImage = settings.emptySymbol.flatMap { UIImage(systemName: $0) }
        status.avoidsReservedRegions = settings.statusAvoidsRegions
        status.titleLabel.textColor = settings.statusTitleColor
        status.titleLabel.font = .preferredFont(forTextStyle: settings.statusFont)
        status.imageView.tintColor = settings.statusImageTint
        status.retryButton.tintColor = settings.statusActionTint
        status.activityIndicator.color = settings.statusSpinnerColor

        let footer = list.loadMoreView
        footer.avoidsReservedRegions = settings.footerAvoidsRegions
        footer.button.tintColor = settings.footerButtonTint
        footer.button.titleLabel?.font = .preferredFont(forTextStyle: settings.footerFont)
        footer.activityIndicator.color = settings.footerSpinnerColor

        list.messages = settings.messages
        if !settings.statusEmptyOverride.isEmpty || !settings.footerMoreOverride.isEmpty {
            var statusMessages = settings.messages
            var footerMessages = settings.messages
            if !settings.statusEmptyOverride.isEmpty { statusMessages.empty = settings.statusEmptyOverride }
            if !settings.footerMoreOverride.isEmpty { footerMessages.loadMore = settings.footerMoreOverride }
            status.messages = statusMessages
            footer.messages = footerMessages
            presentation.refreshAppearance()
        }
        updateControls(list.loadState)
    }

    private func configurePresentationCallbacks(on list: Surface) {
        let sdkRetry = list.statusView.onRetry
        list.statusView.onRetry = { [weak self] in
            sdkRetry?()
            if self?.settings.observesActions == true { self?.setEvent("回调 · onRetry") }
        }
        let sdkAction = list.loadMoreView.onAction
        list.loadMoreView.onAction = { [weak self] in
            sdkAction?()
            if self?.settings.observesActions == true { self?.setEvent("回调 · onAction") }
        }
    }

    private func configureStateProvider(on list: Surface) {
        guard settings.overlay != .standard else {
            list.presentation.stateViewProvider = nil
            return
        }
        list.presentation.stateViewProvider = { [weak self] state in
            self?.makeCustomStateView(for: state)
        }
    }

    func makeCustomStateView(for state: BoneListState) -> UIView? {
        guard let status = surface?.statusView else { return nil }
        let title: String
        let retry: String?
        switch state.content {
        case .empty:
            title = status.messages.empty
            retry = settings.showsEmptyRetry ? status.messages.refresh : nil
        case .loading where settings.overlay == .all:
            title = status.messages.loading
            retry = nil
        case .failed(let message) where settings.overlay == .all:
            title = message
            retry = status.messages.retry
        default:
            return nil
        }

        let overlay = UIView()
        overlay.accessibilityIdentifier = "demo.table.state.custom"
        overlay.backgroundColor = .systemTeal.withAlphaComponent(0.09)
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.text = title
        label.textColor = .label
        label.textAlignment = .center
        label.numberOfLines = 2
        let stack = UIStackView(arrangedSubviews: [label])
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        if state.content == .loading {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            stack.insertArrangedSubview(spinner, at: 0)
        }
        if let retry {
            stack.addArrangedSubview(DemoParameters.action(retry, id: "demo.table.state.custom.retry") { [weak self] in
                self?.surface?.statusView.onRetry?()
            })
        }
        overlay.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: overlay.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -12),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor)
        ])
        return overlay
    }

    func showIdle() {
        nextFixture = .page
        itemCount = 0
        selectedID = nil
        show(mode, preservingState: false)
        setEvent("状态 · idle")
    }

    func showHostData(hasMore: Bool) {
        guard let surface else { return }
        itemCount = Self.pageSize
        reload(surface)
        surface.setContentState(itemCount: itemCount, hasMore: hasMore)
        setEvent(hasMore ? "已有数据 · 可续页" : "已有数据 · 已到末页")
        if !hasMore { scrollToFooter() }
    }

    func cancelRequest(checkStaleCompletion: Bool = false) {
        guard let surface else { return }
        if checkStaleCompletion && !surface.loadState.isLoading { surface.beginLoading() }
        guard let request = surface.cancelLoading() else {
            setEvent("没有进行中的请求")
            return
        }
        guard checkStaleCompletion else {
            setEvent("已取消 · \(requestName(request.kind))")
            return
        }
        var applied = false
        let accepted = surface.finishLoading(request, outcome: .success(itemCount: 0, hasMore: false)) {
            applied = true
        }
        setEvent(!accepted && !applied && !surface.loadController.isCurrent(request) ? "旧请求已拒绝" : "旧请求仍有效")
    }

    func failKeepingRows(_ kind: BoneLoadKind) {
        guard let state = surface?.loadState, !state.isLoading else { return }
        guard state.itemCount > 0 else {
            setEvent("先加载一页数据")
            return
        }
        if kind == .loadMore && (!state.hasMore || !settings.loadMoreEnabled) {
            setEvent("请启用分页并准备可续页数据")
            return
        }
        if settings.loadMoreEnabled { scrollToFooter() }
        start(kind, fixture: .failure)
    }

    func refreshSupersedingPage() {
        guard let surface, !surface.loadState.isLoading, let page = surface.beginLoading(.loadMore) else {
            setEvent("需要可续页的空闲列表")
            return
        }
        let duplicate = surface.beginLoading(.loadMore)
        if let refresh = surface.beginLoading(.refresh), duplicate == nil,
           surface.loadController.isCurrent(refresh), !surface.loadController.isCurrent(page) {
            setEvent("续页已防重 · 刷新接管")
        }
    }

    func scrollToFooter() {
        guard let surface, settings.loadMoreEnabled, itemCount > 0 else {
            setEvent("页脚需要已有数据及分页开关")
            return
        }
        // Estimated rows can refine contentSize as the last cells become visible.
        for _ in 0..<2 {
            surface.layoutIfNeeded()
            let inset = surface.adjustedContentInset
            let bottom = max(-inset.top, surface.contentSize.height - surface.bounds.height + inset.bottom)
            surface.setContentOffset(CGPoint(x: surface.contentOffset.x, y: bottom), animated: false)
        }
    }

    func capturePreviewAnchor() -> BoneScrollAnchor<Int>? {
        if let table = surface as? BoneTableView {
            return table.captureScrollAnchor { itemID(at: $0) }
        }
        if let collection = surface as? BoneCollectionView {
            return collection.captureScrollAnchor { itemID(at: $0) }
        }
        return nil
    }

    func restorePreviewAnchor(_ anchor: BoneScrollAnchor<Int>) {
        let restored: Bool
        if let table = surface as? BoneTableView {
            restored = table.restoreScrollAnchor(anchor) { indexPath(for: $0) }
        } else if let collection = surface as? BoneCollectionView {
            restored = collection.restoreScrollAnchor(anchor) { indexPath(for: $0) }
        } else {
            restored = false
        }
        setEvent(restored ? "已恢复 · 条目 \(anchor.itemID + 1)" : "目标条目不在当前数据中")
    }

    func storePreviewAnchor() {
        savedAnchor = capturePreviewAnchor()
        if let anchor = savedAnchor {
            setEvent("锚点 · 条目 \(anchor.itemID + 1)，偏移 \(Int(anchor.offset)) pt")
        } else {
            setEvent("没有可见条目")
        }
    }

    func reorderKeepingAnchor() {
        guard let surface, let anchor = capturePreviewAnchor(), let index = itemOrder.firstIndex(of: anchor.itemID),
              itemCount > 1 else {
            setEvent("先加载并滚动预览")
            return
        }
        itemOrder.swapAt(index, index == 0 ? 1 : index - 1)
        reload(surface)
        restorePreviewAnchor(anchor)
    }

    func applyPreviewWidth() {
        let previous = capturePreviewAnchor()?.itemID
        if settings.narrowPreview {
            regularWidth?.isActive = false
            narrowWidth?.isActive = true
        } else {
            narrowWidth?.isActive = false
            regularWidth?.isActive = true
        }
        view.layoutIfNeeded()
        let current = capturePreviewAnchor()?.itemID
        if let previous, let current {
            setEvent("顶部条目 · \(previous + 1) → \(current + 1)")
        } else if let surface {
            setEvent("预览宽度 · \(Int(surface.bounds.width)) pt")
        }
    }
}

// MARK: - Layouts, cells, and data sources

private extension TableDemoListController {
    func makeCollectionLayout() -> UICollectionViewLayout? {
        let insets = settings.sectionInsets
        let spacing = settings.collectionSpacing
        switch mode {
        case .list:
            return nil
        case .grid:
            if settings.gridStyle == .fixed {
                return BoneCollectionLayouts.grid(columns: Int(settings.columns), itemHeight: settings.gridHeight,
                                                  spacing: spacing, insets: insets)
            }
            return BoneCollectionLayouts.adaptiveGrid(minimumItemWidth: settings.minimumWidth, aspectRatio: settings.aspectRatio,
                                                      spacing: spacing, insets: insets)
        case .tags:
            let layout = BoneTagFlowLayout()
            let rtl = settings.tagRTL || view.effectiveUserInterfaceLayoutDirection == .rightToLeft
            layout.sectionInset = UIEdgeInsets(top: insets.top, left: rtl ? insets.trailing : insets.leading,
                                                bottom: insets.bottom, right: rtl ? insets.leading : insets.trailing)
            layout.minimumInteritemSpacing = settings.tagItemSpacing
            layout.minimumLineSpacing = settings.tagLineSpacing
            layout.headerReferenceSize = CGSize(width: 1, height: settings.tagHeaderHeight)
            layout.footerReferenceSize = CGSize(width: 1, height: settings.tagFooterHeight)
            return layout
        case .mixed:
            if settings.mixedStyle == .linear {
                return BoneCollectionLayouts.list(estimatedHeight: settings.estimatedHeight, spacing: spacing, insets: insets)
            }
            let sections: [BoneCollectionSection] = settings.mixedOrder.sections.map { kind in
                switch kind {
                case .grid: return .grid(columns: Int(settings.columns), itemHeight: settings.gridHeight)
                case .horizontal: return .horizontal(itemWidth: settings.horizontalWidth, itemHeight: settings.horizontalHeight)
                case .list: return .list(estimatedHeight: settings.estimatedHeight)
                }
            }
            return BoneCollectionLayouts.mixed(sections, spacing: spacing, insets: insets)
        }
    }

    func configureTableSizing(_ table: UITableView) {
        table.rowHeight = settings.rowHeight == 0 ? UITableView.automaticDimension : settings.rowHeight
        table.estimatedRowHeight = settings.estimatedRowHeight
        table.sectionHeaderHeight = settings.tableHeaderHeight
        table.estimatedSectionHeaderHeight = settings.tableHeaderHeight
        table.sectionFooterHeight = settings.tableFooterHeight
        table.estimatedSectionFooterHeight = settings.tableFooterHeight
    }

    func applyLayout() {
        guard let surface else { return }
        if let collection = surface as? BoneCollectionView, let layout = makeCollectionLayout() {
            collection.semanticContentAttribute = mode == .tags && settings.tagRTL ? .forceRightToLeft : .unspecified
            // Both old and new factories can produce the interim section indexes before the next layout.
            collection.reloadData()
            collection.setCollectionViewLayout(layout, animated: false)
            restoreSelection()
        } else if let table = surface as? BoneTableView {
            configureTableSizing(table)
            reload(surface)
        }
    }

    var sections: [Range<Int>] {
        guard itemCount > 0 else { return [] }
        if (mode == .list && settings.twoTableSections) || (mode == .tags && settings.twoTagSections) {
            let split = min(itemCount, 4)
            return [0..<split, split..<itemCount]
        }
        if mode == .mixed && settings.mixedStyle == .sections {
            var start = 0
            return settings.mixedOrder.sections.map { kind in
                let count = kind == .grid ? 2 : (kind == .horizontal ? 4 : max(0, itemCount - 6))
                let end = min(start + count, itemCount)
                defer { start = end }
                return start..<end
            }
        }
        return [0..<itemCount]
    }

    func itemID(at path: IndexPath) -> Int? {
        let ranges = sections
        guard ranges.indices.contains(path.section), path.item < ranges[path.section].count else { return nil }
        return itemOrder[ranges[path.section].lowerBound + path.item]
    }

    func indexPath(for id: Int) -> IndexPath? {
        guard let item = itemOrder.firstIndex(of: id) else { return nil }
        for (section, range) in sections.enumerated() where range.contains(item) {
            return IndexPath(item: item - range.lowerBound, section: section)
        }
        return nil
    }

    func restoreSelection() {
        guard let id = selectedID else { return }
        guard let path = indexPath(for: id) else {
            selectedID = nil
            return
        }
        (surface as? UITableView)?.selectRow(at: path, animated: false, scrollPosition: .none)
        (surface as? UICollectionView)?.selectItem(at: path, animated: false, scrollPosition: [])
    }

    func selectItem(at path: IndexPath) {
        guard let id = itemID(at: path) else { return }
        selectedID = id
        setEvent("已选中 · \(title(for: id))")
    }

    func title(for id: Int) -> String {
        id == 0 ? settings.firstTitle : Self.titles[id]
    }

    func cellContent(for id: Int) -> BoneCellContent {
        let detail = settings.detailMode == .always || (settings.detailMode == .automatic && mode != .tags)
            ? settings.detailText : nil
        let symbol: String?
        switch settings.cellImage {
        case .automatic: symbol = mode == .list ? "square.grid.2x2" : nil
        case .square: symbol = "square.grid.2x2"
        case .tag: symbol = "tag"
        case .none: symbol = nil
        }
        return BoneCellContent(title: title(for: id), detail: detail, image: symbol.flatMap { UIImage(systemName: $0) })
    }

    func styleText(_ text: BoneTextContentView) {
        let traits = surface?.traitCollection ?? traitCollection
        text.titleLabel.font = .preferredFont(forTextStyle: settings.titleFont, compatibleWith: traits)
        text.detailLabel.font = .preferredFont(forTextStyle: settings.detailFont, compatibleWith: traits)
        text.titleLabel.textColor = settings.titleColor
        text.detailLabel.textColor = settings.detailColor
        text.titleLabel.numberOfLines = settings.titleLines ?? (mode == .tags ? 1 : 0)
        text.detailLabel.numberOfLines = settings.detailLines
        text.titleLabel.textAlignment = settings.textAlignment
        text.detailLabel.textAlignment = settings.textAlignment
        text.imageView.tintColor = settings.imageTint
        text.imageView.contentMode = settings.imageMode
    }

    func cardAppearance(for path: IndexPath) -> BoneCellAppearance {
        let grouped = settings.cardStyle == .grouped || (settings.cardStyle == .automatic && mode == .list)
        let ranges = sections
        let count = ranges.indices.contains(path.section) ? ranges[path.section].count : 0
        let position: BoneCellPosition
        if let explicit = settings.cardPosition {
            position = explicit
        } else if !grouped || count <= 1 {
            position = .single
        } else if path.item == 0 {
            position = .first
        } else {
            position = path.item == count - 1 ? .last : .middle
        }
        var appearance = grouped
            ? BoneCellAppearance.groupedCard(position: position, inset: settings.groupedInset, radius: settings.radius)
            : BoneCellAppearance()
        if !grouped {
            appearance.position = position
            appearance.cornerRadius = settings.radius
        }
        appearance.material = settings.material
        appearance.backgroundColor = settings.cardColor
        appearance.selectedBackgroundColor = settings.selectedColor
        appearance.edgeInsets.top += settings.extraInsets.top
        appearance.edgeInsets.left += settings.extraInsets.left
        appearance.edgeInsets.bottom += settings.extraInsets.bottom
        appearance.edgeInsets.right += settings.extraInsets.right
        appearance.showsSeparator = settings.separatorVisible ?? appearance.showsSeparator
        appearance.separatorColor = settings.separatorColor
        appearance.separatorLeftInset = settings.separatorLeft
        appearance.separatorRightInset = settings.separatorRight
        return appearance
    }

    func accessoryKind(for id: Int) -> AccessoryKind {
        guard settings.accessory == .examples else { return settings.accessory }
        let examples: [AccessoryKind] = [.toggle, .disclosure, .text, .stepper, .custom, .none]
        return examples[id % examples.count]
    }

    func makeAccessory(_ kind: AccessoryKind, id: Int) -> BoneCellAccessory {
        let previous = accessoryValues[id]
        switch kind {
        case .examples, .none: return .none
        case .disclosure: return .disclosureIndicator
        case .toggle:
            if case .toggle(let value)? = previous { return .toggle(isOn: value) }
            return .toggle(isOn: settings.toggleValue)
        case .text:
            let text: String
            if case .text(let value)? = previous { text = value } else { text = settings.inputText }
            return .textField(text: text, placeholder: settings.placeholder.isEmpty ? nil : settings.placeholder)
        case .stepper:
            let value: Double
            if case .number(let number)? = previous { value = number } else { value = Double(settings.stepperValue) }
            return .stepper(value: value, range: Double(settings.stepperLower)...Double(settings.stepperUpper),
                            step: Double(settings.stepperStep))
        case .custom:
            let button = compactButton(settings.customTitle, id: "demo.table.accessory.custom.\(id + 1)") { [weak self] in
                self?.setEvent("自定义视图动作 · 条目 \(id + 1)")
            }
            return .custom(button)
        }
    }

    func handleAccessory(_ value: BoneCellAccessoryValue, id: Int) {
        accessoryValues[id] = value
        switch value {
        case .toggle(let on): setEvent("开关 · \(on ? "开" : "关")")
        case .text(let text): setEvent("输入 · \(text.isEmpty ? "空" : text)")
        case .number(let number): setEvent("数值 · \(String(format: "%g", number))")
        }
    }
}

extension TableDemoListController {
    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        let ranges = sections
        return ranges.indices.contains(section) ? ranges[section].count : 0
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let id = itemID(at: indexPath) ?? 0
        let content = cellContent(for: id)
        let appearance = cardAppearance(for: indexPath)
        if settings.tableCellStyle == .container || (settings.tableCellStyle == .examples && id % Self.pageSize == 1) {
            let cell = tableView.dequeueReusableCell(withIdentifier: "container", for: indexPath) as! TableDemoContainerCell
            cell.cardAppearance = appearance
            styleText(cell.bodyView)
            cell.bodyView.configure(content)
            if settings.blankContent { cell.bodyView.reset() }
            cell.accessibilityIdentifier = "demo.table.item.\(id + 1)"
            return cell
        }

        let cell = tableView.dequeueReusableCell(withIdentifier: "table", for: indexPath) as! BoneTableCell
        let kind = accessoryKind(for: id)
        cell.cardAppearance = appearance
        styleText(cell.textContentView)
        cell.configure(content, accessory: makeAccessory(kind, id: id))
        if settings.blankContent { cell.textContentView.reset() }
        cell.accessibilityIdentifier = "demo.table.item.\(id + 1)"
        cell.currentAccessoryView?.accessibilityIdentifier = "demo.table.accessory.\(kind.rawValue).\(id + 1)"
        cell.currentAccessoryView?.accessibilityLabel = "\(kind.label) · 条目 \(id + 1)"
        if let field = cell.currentAccessoryView as? UITextField {
            field.keyboardType = settings.keyboardType
            field.returnKeyType = .done
            field.delegate = self
        }
        if settings.observesAccessory {
            cell.onAccessoryValueChanged = { [weak self] value in self?.handleAccessory(value, id: id) }
        } else {
            cell.onAccessoryValueChanged = nil
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        selectItem(at: indexPath)
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard settings.tableHeaderHeight > 0 else { return nil }
        return makeSectionLabel("表格分区 \(section + 1)", id: "demo.table.section.header.\(section + 1)")
    }

    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard settings.tableFooterHeight >= 24 else { return nil }
        return makeSectionLabel("表格分区末尾", id: "demo.table.section.footer.\(section + 1)")
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        let ranges = sections
        return ranges.indices.contains(section) ? ranges[section].count : 0
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "collection", for: indexPath) as! TableDemoCollectionCell
        let id = itemID(at: indexPath) ?? 0
        let content = cellContent(for: id)
        cell.cardAppearance = cardAppearance(for: indexPath)
        styleText(cell.textContentView)
        cell.configure(content)
        if settings.blankContent { cell.textContentView.reset() }
        cell.showsMarker = settings.collectionMarker
        cell.accessibilityIdentifier = "demo.table.item.\(id + 1)"
        cell.isAccessibilityElement = true
        cell.accessibilityLabel = settings.blankContent || content.title.isEmpty ? "条目 \(id + 1)" : content.title
        cell.accessibilityValue = settings.blankContent ? nil : content.detail
        cell.accessibilityTraits = .button
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectItem(at: indexPath)
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        let view = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: kind, for: indexPath) as! TableDemoSectionView
        let header = kind == UICollectionView.elementKindSectionHeader
        view.label.text = header ? "标签分区 \(indexPath.section + 1)" : "标签分区末尾"
        view.label.accessibilityIdentifier = "demo.table.tags.\(header ? "header" : "footer").\(indexPath.section + 1)"
        return view
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        guard let layout = collectionViewLayout as? BoneTagFlowLayout else { return .zero }
        guard let id = itemID(at: indexPath) else { return CGSize(width: 1, height: 1) }
        let cardInsets = cardAppearance(for: indexPath).edgeInsets
        styleText(tagSizer)
        tagSizer.configure(cellContent(for: id))
        if settings.blankContent { tagSizer.reset() }
        let naturalWidth = tagSizer.sizeThatFits(.zero).width
        let horizontalPadding = 32 + cardInsets.left + cardInsets.right
        let proposed = max(44, naturalWidth + horizontalPadding + settings.tagExtraWidth)
        let width = layout.constrainedItemSize(CGSize(width: proposed, height: 1), forSection: indexPath.section).width
        let textHeight = tagSizer.sizeThatFits(CGSize(width: max(1, width - horizontalPadding), height: 0)).height
        let height = max(settings.tagMinHeight, textHeight + 24 + cardInsets.top + cardInsets.bottom)
        return layout.constrainedItemSize(CGSize(width: width, height: height), forSection: indexPath.section)
    }
}

// MARK: - Parameter inspector

private extension TableDemoListController {
    @objc func rebuildParameters() {
        populateParameters(rewind: true)
    }

    func populateParameters(rewind: Bool) {
        let offset = settingsScroll.contentOffset
        settingsScroll.endEditing(true)
        for child in settingsStack.arrangedSubviews { child.removeFromSuperview() }
        let groups: [UIView]
        switch ParameterGroup(rawValue: categoryControl.selectedSegmentIndex) ?? .loading {
        case .loading: groups = loadingParameters()
        case .viewport: groups = viewportParameters()
        case .status: groups = statusParameters()
        case .content: groups = contentParameters()
        case .card: groups = cardParameters()
        case .accessory: groups = accessoryParameters()
        case .layout: groups = layoutParameters()
        }
        groups.forEach { settingsStack.addArrangedSubview($0) }
        if rewind {
            settingsScroll.setContentOffset(.zero, animated: false)
        } else {
            settingsScroll.layoutIfNeeded()
            let limit = max(0, settingsScroll.contentSize.height - settingsScroll.bounds.height)
            settingsScroll.setContentOffset(CGPoint(x: 0, y: min(limit, offset.y)), animated: false)
        }
    }

    func loadingParameters() -> [UIView] {
        [DemoParameters.section("刷新与分页", [
            toggle("refreshEnabled", "下拉刷新", \.refreshEnabled, .presentation),
            toggle("loadMoreEnabled", "SDK 加载更多页脚", \.loadMoreEnabled, .presentation),
            toggle("automaticallyLoadsMore", "滚动接近末尾时自动续页", \.automaticPaging, .presentation),
            number("loadMoreThreshold", "自动续页距离（pt）", \.threshold, 0...320, step: 16, .presentation),
            number("footerHeight", "页脚最小高度（pt）", \.footerHeight, 44...120, step: 4, .presentation),
            action("footer.reveal", "滚动到 SDK 页脚") { $0.scrollToFooter() }
        ]), DemoParameters.section("请求与结果", [
            toggle("slowRequest", "延长加载到 2 秒", \.slowRequest, .none),
            action("request.initial", "清空并开始初次加载") { $0.start(.initial, clear: true) },
            action("request.idle", "回到 idle 空闲状态") { $0.showIdle() },
            action("request.hostData", "展示已有的 8 条数据") { $0.showHostData(hasMore: true) },
            action("request.noMore", "展示已有数据并标记到达末页") { $0.showHostData(hasMore: false) },
            action("request.refreshFailure", "刷新失败，保留条目") { $0.failKeepingRows(.refresh) },
            action("request.pageFailure", "续页失败，从 SDK 页脚重试") { $0.failKeepingRows(.loadMore) },
            action("request.cancel", "取消当前请求") { $0.cancelRequest() },
            action("request.supersede", "拒绝重复续页，再用刷新替换") { $0.refreshSupersedingPage() },
            action("request.stale", "取消并尝试提交旧结果") { $0.cancelRequest(checkStaleCompletion: true) }
        ])]
    }

    func viewportParameters() -> [UIView] {
        [DemoParameters.section("可见区域", [
            toggle("preservesVisibleContentOnResize", "尺寸变化时保持可见条目", \.preservesVisibleContent, .presentation),
            toggle("narrowPreview", "缩窄预览", \.narrowPreview, .width),
            toggle("hidesTopScrollEdgeEffect", "隐藏顶部边缘渐隐（iOS 26+）", \.hidesTopEdge, .presentation),
            toggle("hidesBottomScrollEdgeEffect", "隐藏底部边缘渐隐（iOS 26+）", \.hidesBottomEdge, .presentation),
            toggle("avoidsKeyboard", "页面避开键盘", \.avoidsKeyboard, .keyboard),
            note("在列表预览中操作文本框附件，比较键盘出现时的位置。"),
            action("keyboard.dismiss", "收起键盘") { $0.view.endEditing(true) }
        ]), DemoParameters.section("系统保留区域", [
            toggle("status.avoidsReservedRegions", "状态视图避开保留区域", \.statusAvoidsRegions, .presentation),
            toggle("footer.avoidsReservedRegions", "追加页脚避开保留区域", \.footerAvoidsRegions, .presentation),
            toggle("reservedRegionGuide", "标出可用区域", \.showsRegionGuide, .region),
            note("保留区域由系统提供（iOS 27.1+）。虚线标出 SDK 计算的可用矩形。")
        ]), DemoParameters.section("滚动锚点", [
            action("anchor.capture", "保存顶部条目和偏移") { $0.storePreviewAnchor() },
            action("anchor.restore", "恢复保存的锚点") { demo in
                guard let anchor = demo.savedAnchor else { demo.setEvent("请先保存锚点"); return }
                demo.restorePreviewAnchor(anchor)
            },
            action("anchor.reorder", "交换条目后按原 ID 恢复") { $0.reorderKeepingAnchor() },
            action("anchor.offset", "定位条目 3（顶部偏移 −8 pt）") {
                $0.restorePreviewAnchor(BoneScrollAnchor(itemID: 2, offset: -8))
            }
        ])]
    }

    func statusParameters() -> [UIView] {
        [DemoParameters.section("状态视图", [
            choice("stateViewProvider", "状态覆盖层", \.overlay, [
                ("SDK 默认", .standard), ("仅自定义空态", .emptyOnly), ("自定义加载、空态、失败", .all)
            ], .provider),
            toggle("status.showsEmptyRetry", "空态显示刷新按钮", \.showsEmptyRetry, .presentation),
            choice("status.emptyImage", "空态图标", \.emptySymbol, [("托盘", "tray"), ("搜索", "magnifyingglass"), ("无", nil)], .presentation),
            toggle("observesActions", "显示 onRetry / onAction 回调", \.observesActions, .none),
            action("refreshAppearance", "重新渲染当前状态") { $0.surface?.presentation.refreshAppearance() }
        ]), DemoParameters.section("共享状态文案", [
            text("messages.loading", "正在加载", \.messages.loading, .presentation),
            text("messages.empty", "空态", \.messages.empty, .presentation),
            text("messages.retry", "错误覆盖层重试按钮", \.messages.retry, .presentation),
            text("messages.refresh", "空态刷新按钮", \.messages.refresh, .presentation),
            text("messages.loadMore", "续页按钮", \.messages.loadMore, .presentation),
            text("messages.noMore", "已到末页", \.messages.noMore, .presentation),
            text("messages.retryPrefix", "失败页脚重试前缀", \.messages.retryPrefix, .presentation),
            text("failureMessage", "模拟失败文案（下次请求）", \.failureMessage, .none)
        ]), DemoParameters.section("独立文案覆盖", [
            text("status.messages.empty", "状态视图的空态文案（留空使用共享）", \.statusEmptyOverride, .presentation),
            text("footer.messages.loadMore", "页脚的续页文案（留空使用共享）", \.footerMoreOverride, .presentation),
            text("refreshControl.title", "原生下拉控件文案（可留空）", \.refreshTitle, .presentation)
        ]), DemoParameters.section("默认控件样式", [
            choice("status.font", "状态标题字号", \.statusFont, fontChoices, .presentation),
            color("status.titleColor", "状态文字", \.statusTitleColor, .presentation),
            color("status.imageTint", "状态图标", \.statusImageTint, .presentation),
            color("status.retryTint", "重试按钮", \.statusActionTint, .presentation),
            color("status.spinnerColor", "状态指示器", \.statusSpinnerColor, .presentation),
            choice("footer.font", "页脚按钮字号", \.footerFont, fontChoices, .presentation),
            color("footer.buttonTint", "页脚按钮", \.footerButtonTint, .presentation),
            color("footer.spinnerColor", "页脚指示器", \.footerSpinnerColor, .presentation),
            color("refreshControl.tint", "下拉刷新指示器", \.refreshTint, .presentation)
        ])]
    }

    func contentParameters() -> [UIView] {
        let cellModels: [UIView] = mode == .list
            ? [choice("tableCell", "表格单元格", \.tableCellStyle, [
                ("混合示例", .examples), ("BoneTableCell", .standard), ("自定义卡片容器", .container)
            ], .cells)]
            : [toggle("collection.marker", "在卡片内容区显示扩展标记", \.collectionMarker, .cells)]
        return [DemoParameters.section("单元格内容", cellModels + [
            text("content.title", "首个条目标题", \.firstTitle, .cells),
            choice("content.detailVisibility", "副标题显示", \.detailMode, [("随布局", .automatic), ("显示", .always), ("隐藏", .hidden)], .cells),
            text("content.detail", "副标题文字", \.detailText, .cells),
            choice("content.image", "图片", \.cellImage, [("随布局", .automatic), ("网格", .square), ("标签", .tag), ("无", .none)], .cells),
            toggle("content.reset", "清空内容视图", \.blankContent, .cells)
        ]), DemoParameters.section("文字与图片样式", [
            choice("content.titleFont", "标题字号", \.titleFont, fontChoices, .cells),
            choice("content.detailFont", "副标题字号", \.detailFont, fontChoices, .cells),
            choice("content.titleLines", "标题最大行数", \.titleLines, [("随布局", nil), ("不限", 0), ("1 行", 1), ("2 行", 2)], .cells),
            choice("content.detailLines", "副标题最大行数", \.detailLines, [("不限", 0), ("1 行", 1), ("2 行", 2)], .cells),
            choice("content.alignment", "文字对齐", \.textAlignment, [("随文向", .natural), ("居中", .center), ("靠右", .right)], .cells),
            color("content.titleColor", "标题色", \.titleColor, .cells),
            color("content.detailColor", "副标题色", \.detailColor, .cells),
            choice("content.imageMode", "图片显示", \.imageMode, [("适合尺寸", .scaleAspectFit), ("原尺寸居中", .center)], .cells),
            color("content.imageTint", "图片色", \.imageTint, .cells)
        ])]
    }

    func cardParameters() -> [UIView] {
        [DemoParameters.section("卡片外观", [
            choice("appearance.factory", "卡片构造", \.cardStyle, [("随布局", .automatic), ("普通", .plain), ("分组", .grouped)], .cells),
            choice("appearance.material", "材质", \.material, [("实色", .plain), ("玻璃", .glass), ("液态玻璃", .liquidGlass)], .cells),
            choice("appearance.position", "组内位置", \.cardPosition, [
                ("自动", nil), ("独立", .single), ("首行", .first), ("中间", .middle), ("末行", .last)
            ], .cells),
            number("appearance.cornerRadius", "圆角（pt）", \.radius, 0...32, step: 2, .cells),
            color("appearance.backgroundColor", "背景色", \.cardColor, .cells),
            color("appearance.selectedBackgroundColor", "点击条目后的选中色", \.selectedColor, .cells)
        ]), DemoParameters.section("边距与分割线", [
            number("appearance.groupedInset", "分组卡片基础左右边距", \.groupedInset, 0...24, step: 2, .cells),
            number("appearance.edgeInsets.top", "额外上边距", \.extraInsets.top, 0...16, step: 2, .cells),
            number("appearance.edgeInsets.left", "额外左边距", \.extraInsets.left, 0...16, step: 2, .cells),
            number("appearance.edgeInsets.bottom", "额外下边距", \.extraInsets.bottom, 0...16, step: 2, .cells),
            number("appearance.edgeInsets.right", "额外右边距", \.extraInsets.right, 0...16, step: 2, .cells),
            choice("appearance.showsSeparator", "显示分割线", \.separatorVisible, [("默认", nil), ("显示", true), ("隐藏", false)], .cells),
            color("appearance.separatorColor", "分割线颜色", \.separatorColor, .cells),
            number("appearance.separatorLeftInset", "分割线左边距", \.separatorLeft, 0...60, step: 4, .cells),
            number("appearance.separatorRightInset", "分割线右边距", \.separatorRight, 0...60, step: 4, .cells)
        ])]
    }

    func accessoryParameters() -> [UIView] {
        guard mode == .list else { return [note("切到列表预览测试 BoneTableCell 的交互附件。")] }
        return [DemoParameters.section("附件类型", [
            choice("accessory.kind", "预览附件", \.accessory, AccessoryKind.allCases.map { ($0.label, $0) }, .accessory),
            toggle("accessory.onValueChanged", "显示附件值变化回调", \.observesAccessory, .cells),
            note("在预览中拨动开关、输入文字或点击步进器。选择自定义附件可触发宿主按钮动作。")
        ]), DemoParameters.section("附件输入", [
            toggle("accessory.toggle.isOn", "开关初始值", \.toggleValue, .accessory),
            text("accessory.textField.text", "文本框初始文字", \.inputText, .accessory),
            text("accessory.textField.placeholder", "文本框占位（可留空）", \.placeholder, .accessory),
            choice("accessory.textField.keyboardType", "文本框键盘", \.keyboardType, [("普通", .default), ("数字与标点", .numbersAndPunctuation)], .cells),
            number("accessory.stepper.value", "步进器初始值", \.stepperValue, -20...40, .accessory),
            number("accessory.stepper.lower", "步进器下限", \.stepperLower, -10...10, .accessory),
            number("accessory.stepper.upper", "步进器上限", \.stepperUpper, 10...30, .accessory),
            number("accessory.stepper.step", "步长（0 采用 SDK 回退值）", \.stepperStep, 0...10, .accessory),
            text("accessory.custom.title", "自定义附件按钮文字", \.customTitle, .accessory)
        ])]
    }

    func layoutParameters() -> [UIView] {
        let columns = { self.number("layout.columns", "固定列数", \.columns, 1...4, .layout) }
        let gridHeight = { self.number("layout.gridHeight", "网格项高度", \.gridHeight, 56...180, step: 4, .layout) }
        let estimate = { self.number("layout.estimatedHeight", "集合列表预估高度", \.estimatedHeight, 36...160, step: 4, .layout) }
        var controls: [UIView]
        switch mode {
        case .list:
            return [DemoParameters.section("表格分区与尺寸", [
                toggle("layout.table.twoSections", "展示两个分区", \.twoTableSections, .layout),
                choice("layout.table.rowHeight", "行高", \.rowHeight, [("内容自适应", 0), ("固定 60 pt", 60), ("固定 112 pt", 112)], .layout),
                number("layout.table.estimatedRowHeight", "预估行高", \.estimatedRowHeight, 32...160, step: 4, .layout),
                number("layout.table.headerHeight", "分区头高度", \.tableHeaderHeight, 0...64, step: 4, .layout),
                number("layout.table.footerHeight", "分区尾高度", \.tableFooterHeight, 0...64, step: 4, .layout)
            ])]
        case .grid:
            controls = [choice("layout.grid.factory", "网格布局", \.gridStyle, [("自适应列数", .adaptive), ("固定列数", .fixed)], .layoutOptions)]
            if settings.gridStyle == .adaptive {
                controls += [number("layout.minimumItemWidth", "自适应项最小宽度", \.minimumWidth, 72...280, step: 8, .layout),
                             number("layout.aspectRatio", "自适应项宽高比", \.aspectRatio, 0.6...2.4, step: 0.1, .layout)]
            } else {
                controls += [columns(), gridHeight()]
            }
        case .tags:
            controls = [
                toggle("layout.tags.rtl", "从右到左对齐", \.tagRTL, .layout),
                toggle("layout.tags.twoSections", "展示两个分区", \.twoTagSections, .layout),
                number("layout.tags.itemSpacing", "标签横向间距", \.tagItemSpacing, 0...24, step: 2, .layout),
                number("layout.tags.lineSpacing", "标签换行间距", \.tagLineSpacing, 0...32, step: 2, .layout),
                number("layout.tags.extraWidth", "增加候选宽度（超宽时自动限制）", \.tagExtraWidth, 0...320, step: 8, .cells),
                number("layout.tags.minimumHeight", "标签最小高度", \.tagMinHeight, 36...96, step: 4, .cells),
                number("layout.tags.headerHeight", "标签分区头高度", \.tagHeaderHeight, 0...64, step: 4, .layout),
                number("layout.tags.footerHeight", "标签分区尾高度", \.tagFooterHeight, 0...64, step: 4, .layout)
            ]
        case .mixed:
            controls = [choice("layout.mixed.factory", "集合布局", \.mixedStyle, [("混合分区", .sections), ("自适应高度列表", .linear)], .layoutOptions)]
            if settings.mixedStyle == .sections {
                controls += [choice("layout.mixed.sections", "分区顺序", \.mixedOrder, [
                    ("网格 → 横滑 → 列表", .gridFirst), ("横滑 → 列表 → 网格", .horizontalFirst), ("列表 → 网格 → 横滑", .listFirst)
                ], .layout), columns(), gridHeight(),
                number("layout.horizontalWidth", "横滑项宽度", \.horizontalWidth, 80...240, step: 8, .layout),
                number("layout.horizontalHeight", "横滑项高度", \.horizontalHeight, 56...180, step: 4, .layout)]
            }
            controls.append(estimate())
        }
        if mode != .tags {
            controls.append(number("layout.spacing", "单元格与分组间距", \.collectionSpacing, 0...32, step: 2, .layout))
        }
        return [DemoParameters.section("集合布局", controls), DemoParameters.section("分区边距（pt）", [
            number("layout.insets.top", "上", \.sectionInsets.top, 0...28, step: 2, .layout),
            number("layout.insets.leading", "前缘", \.sectionInsets.leading, 0...28, step: 2, .layout),
            number("layout.insets.bottom", "下", \.sectionInsets.bottom, 0...28, step: 2, .layout),
            number("layout.insets.trailing", "后缘", \.sectionInsets.trailing, 0...28, step: 2, .layout)
        ])]
    }
}

private extension TableDemoListController {
    enum Update {
        case none, presentation, provider, cells, accessory, layout, layoutOptions, keyboard, width, region
    }

    func change<Value>(_ key: WritableKeyPath<Settings, Value>, _ update: Update) -> (Value) -> Void {
        { [weak self] value in
            guard let self else { return }
            self.settings[keyPath: key] = value
            switch update {
            case .none: break
            case .presentation: self.applyPresentation()
            case .provider:
                if let surface = self.surface { self.configureStateProvider(on: surface) }
            case .cells, .accessory:
                if update == .accessory { self.accessoryValues.removeAll() }
                if let surface = self.surface { self.reload(surface) }
            case .layout, .layoutOptions:
                self.applyLayout()
                if update == .layoutOptions { self.populateParameters(rewind: false) }
            case .width: self.applyPreviewWidth()
            case .keyboard: self.refreshScreenConfiguration()
            case .region: self.regionGuide.setVisible(self.settings.showsRegionGuide)
            }
        }
    }

    func toggle(_ id: String, _ label: String, _ key: WritableKeyPath<Settings, Bool>, _ update: Update) -> UIView {
        identify(DemoParameters.toggle(label, settings[keyPath: key], change(key, update)), as: id)
    }

    func number(_ id: String, _ label: String, _ key: WritableKeyPath<Settings, CGFloat>,
                _ range: ClosedRange<CGFloat>, step: CGFloat = 1, _ update: Update) -> UIView {
        identify(DemoParameters.number(label, settings[keyPath: key], range: range, step: step, change(key, update)), as: id)
    }

    func text(_ id: String, _ label: String, _ key: WritableKeyPath<Settings, String>, _ update: Update) -> UIView {
        identify(DemoParameters.text(label, settings[keyPath: key], change(key, update)), as: id)
    }

    func choice<Value: Equatable>(_ id: String, _ label: String, _ key: WritableKeyPath<Settings, Value>,
                                   _ options: [(String, Value)], _ update: Update) -> UIView {
        let selected = options.firstIndex { $0.1 == settings[keyPath: key] } ?? 0
        return identify(DemoParameters.choice(label, options, selected: selected, change(key, update)), as: id)
    }

    func color(_ id: String, _ label: String, _ key: WritableKeyPath<Settings, UIColor>, _ update: Update) -> UIView {
        identify(DemoParameters.color(label, settings[keyPath: key], change(key, update)), as: id)
    }

    func action(_ id: String, _ label: String, _ perform: @escaping (TableDemoListController) -> Void) -> UIButton {
        DemoParameters.action(label, id: "demo.table.param.\(id)") { [weak self] in
            if let self { perform(self) }
        }
    }

    func note(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        return label
    }

    func identify(_ view: UIView, as key: String) -> UIView {
        let identifier = "demo.table.param.\(key)"
        func controls(in view: UIView) -> [UIControl] {
            if let control = view as? UIControl { return [control] }
            return view.subviews.flatMap { controls(in: $0) }
        }
        let parameterControls = controls(in: view)
        view.accessibilityIdentifier = view is UIControl || parameterControls.isEmpty ? identifier : identifier + ".row"
        for (index, control) in parameterControls.enumerated() {
            control.accessibilityIdentifier = index == 0 ? identifier : "\(identifier).\(index + 1)"
        }
        return view
    }

    var fontChoices: [(String, UIFont.TextStyle)] {
        [("正文", .body), ("强调", .headline), ("副标题", .subheadline), ("脚注", .footnote), ("大标题", .title2)]
    }
}

// MARK: - Inspector values and fixture views

private extension TableDemoListController {
    enum Overlay { case standard, emptyOnly, all }
    enum CardStyle { case automatic, plain, grouped }
    enum TableCellStyle { case examples, standard, container }
    enum DetailMode { case automatic, always, hidden }
    enum CellImage { case automatic, square, tag, none }
    enum GridStyle { case adaptive, fixed }
    enum MixedStyle { case sections, linear }
    enum MixedSection { case grid, horizontal, list }

    enum MixedOrder {
        case gridFirst, horizontalFirst, listFirst

        var sections: [MixedSection] {
            switch self {
            case .gridFirst: return [.grid, .horizontal, .list]
            case .horizontalFirst: return [.horizontal, .list, .grid]
            case .listFirst: return [.list, .grid, .horizontal]
            }
        }
    }

    enum AccessoryKind: String, CaseIterable {
        case examples, none, disclosure, toggle, text, stepper, custom

        var label: String {
            switch self {
            case .examples: return "轮换示例"
            case .none: return "无附件"
            case .disclosure: return "箭头"
            case .toggle: return "开关"
            case .text: return "文本框"
            case .stepper: return "步进器"
            case .custom: return "自定义按钮"
            }
        }
    }

    struct Settings {
        var refreshEnabled = true
        var loadMoreEnabled = true
        var automaticPaging = false
        var threshold: CGFloat = 160
        var footerHeight: CGFloat = 56
        var slowRequest = false
        var requestDelay: TimeInterval { slowRequest ? 2 : 0.35 }
        var failureMessage = "模拟加载失败"

        var preservesVisibleContent = true
        var narrowPreview = false
        var hidesTopEdge = false
        var hidesBottomEdge = false
        var avoidsKeyboard = true
        var statusAvoidsRegions = true
        var footerAvoidsRegions = true
        var showsRegionGuide = false

        var messages = BoneListMessages()
        var overlay = Overlay.standard
        var showsEmptyRetry = true
        var emptySymbol: String? = "tray"
        var observesActions = false
        var statusEmptyOverride = ""
        var footerMoreOverride = ""
        var refreshTitle = ""
        var statusFont = UIFont.TextStyle.body
        var statusTitleColor = UIColor.secondaryLabel
        var statusImageTint = UIColor.tertiaryLabel
        var statusActionTint = UIColor.systemBlue
        var statusSpinnerColor = UIColor.secondaryLabel
        var footerFont = UIFont.TextStyle.footnote
        var footerButtonTint = UIColor.systemBlue
        var footerSpinnerColor = UIColor.secondaryLabel
        var refreshTint = UIColor.secondaryLabel

        var tableCellStyle = TableCellStyle.examples
        var collectionMarker = false
        var firstTitle = "基础项目"
        var detailMode = DetailMode.automatic
        var detailText = "本地示例"
        var cellImage = CellImage.automatic
        var blankContent = false
        var titleFont = UIFont.TextStyle.body
        var detailFont = UIFont.TextStyle.subheadline
        var titleLines: Int?
        var detailLines = 0
        var titleColor = UIColor.label
        var detailColor = UIColor.secondaryLabel
        var textAlignment = NSTextAlignment.natural
        var imageTint = UIColor.systemTeal
        var imageMode = UIView.ContentMode.scaleAspectFit

        var cardStyle = CardStyle.automatic
        var material = BoneCellMaterial.plain
        var cardPosition: BoneCellPosition?
        var radius: CGFloat = 14
        var groupedInset: CGFloat = 12
        var extraInsets = UIEdgeInsets.zero
        var cardColor = UIColor.systemBackground
        var selectedColor = UIColor.systemTeal.withAlphaComponent(0.25)
        var separatorVisible: Bool?
        var separatorColor = UIColor.separator
        var separatorLeft: CGFloat = 0
        var separatorRight: CGFloat = 0

        var accessory = AccessoryKind.examples
        var observesAccessory = true
        var toggleValue = false
        var inputText = ""
        var placeholder = "输入内容"
        var keyboardType = UIKeyboardType.default
        var stepperValue: CGFloat = 4
        var stepperLower: CGFloat = 0
        var stepperUpper: CGFloat = 12
        var stepperStep: CGFloat = 2
        var customTitle = "操作"

        var twoTableSections = false
        var rowHeight: CGFloat = 0
        var estimatedRowHeight: CGFloat = 60
        var tableHeaderHeight: CGFloat = 0
        var tableFooterHeight: CGFloat = 12
        var gridStyle = GridStyle.adaptive
        var minimumWidth: CGFloat = 128
        var aspectRatio: CGFloat = 1.3
        var columns: CGFloat = 2
        var gridHeight: CGFloat = 104
        var collectionSpacing: CGFloat = 12
        var sectionInsets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        var tagRTL = false
        var twoTagSections = false
        var tagItemSpacing: CGFloat = 8
        var tagLineSpacing: CGFloat = 8
        var tagExtraWidth: CGFloat = 0
        var tagMinHeight: CGFloat = 44
        var tagHeaderHeight: CGFloat = 0
        var tagFooterHeight: CGFloat = 0
        var mixedStyle = MixedStyle.sections
        var mixedOrder = MixedOrder.gridFirst
        var horizontalWidth: CGFloat = 144
        var horizontalHeight: CGFloat = 96
        var estimatedHeight: CGFloat = 72
    }
}

@MainActor
private func makeSectionLabel(_ text: String, id: String) -> UILabel {
    let label = UILabel()
    label.text = text
    label.accessibilityIdentifier = id
    label.textAlignment = .center
    label.font = .preferredFont(forTextStyle: .caption1)
    label.adjustsFontForContentSizeCategory = true
    label.textColor = .secondaryLabel
    label.backgroundColor = .systemGroupedBackground
    return label
}

private final class TableDemoSectionView: UICollectionReusableView {
    let label = makeSectionLabel("", id: "demo.table.tags.section")

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(label)
        label.frame = bounds
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    }

    required init?(coder: NSCoder) { nil }
}

private final class TableDemoContainerCell: BoneCardContainerCell {
    let bodyView = BoneTextContentView(frame: .zero)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        let marker = UIImageView(image: UIImage(systemName: "square.on.square"))
        marker.tintColor = .systemTeal
        marker.accessibilityIdentifier = "demo.table.container.marker"
        let stack = UIStackView(arrangedSubviews: [bodyView, marker])
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        marker.setContentCompressionResistancePriority(.required, for: .horizontal)
        marker.setContentHuggingPriority(.required, for: .horizontal)
        marker.contentMode = .scaleAspectFit
        cardContentView.addSubview(stack)
        let bottom = stack.bottomAnchor.constraint(equalTo: cardContentView.bottomAnchor, constant: -12)
        bottom.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: cardContentView.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: cardContentView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: cardContentView.trailingAnchor, constant: -12),
            bottom
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func prepareForReuse() {
        super.prepareForReuse()
        bodyView.reset()
    }
}

private final class TableDemoCollectionCell: BoneCollectionCell {
    private let marker = UIView()
    var showsMarker: Bool {
        get { !marker.isHidden }
        set { marker.isHidden = !newValue }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        marker.accessibilityIdentifier = "demo.table.collection.marker"
        marker.isUserInteractionEnabled = false
        marker.backgroundColor = .systemTeal
        marker.layer.cornerRadius = 3
        marker.translatesAutoresizingMaskIntoConstraints = false
        cardContentView.addSubview(marker)
        NSLayoutConstraint.activate([
            marker.widthAnchor.constraint(equalToConstant: 6),
            marker.heightAnchor.constraint(equalToConstant: 6),
            marker.trailingAnchor.constraint(equalTo: cardContentView.trailingAnchor, constant: -5),
            marker.bottomAnchor.constraint(equalTo: cardContentView.bottomAnchor, constant: -5)
        ])
    }

    required init?(coder: NSCoder) { nil }
}

private final class TableDemoSettingsScrollView: UIScrollView {
    private weak var lastFocus: UITextField?
    private var lastSize = CGSize.zero

    override func layoutSubviews() {
        super.layoutSubviews()
        let focus = focusedField(in: self)
        guard focus !== lastFocus || bounds.size != lastSize else { return }
        lastFocus = focus
        lastSize = bounds.size
        if let focus, bounds.height > 0 {
            scrollRectToVisible(focus.convert(focus.bounds, to: self).insetBy(dx: 0, dy: -6), animated: false)
        }
    }

    private func focusedField(in view: UIView) -> UITextField? {
        if let field = view as? UITextField { return field.isFirstResponder ? field : nil }
        for child in view.subviews {
            if let focus = focusedField(in: child) { return focus }
        }
        return nil
    }
}

private final class TableDemoRegionGuide: UIView {
    private let outline = CAShapeLayer()
    private var lastSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        outline.strokeColor = UIColor.systemTeal.cgColor
        outline.fillColor = UIColor.clear.cgColor
        outline.lineWidth = 2
        outline.lineDashPattern = [5, 4]
        layer.addSublayer(outline)
    }

    required init?(coder: NSCoder) { nil }

    func setVisible(_ visible: Bool) {
        isHidden = !visible
        setNeedsUpdateConstraints()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        outline.frame = bounds
        if lastSize != bounds.size {
            lastSize = bounds.size
            if !isHidden { setNeedsUpdateConstraints() }
        }
    }

    override func updateConstraints() {
        if !isHidden {
            let rect = BoneReservedRegionLayout.preferredRect(in: self)
            outline.path = rect.width > 4 && rect.height > 4 ? UIBezierPath(rect: rect.insetBy(dx: 2, dy: 2)).cgPath : nil
        }
        super.updateConstraints()
    }
}
