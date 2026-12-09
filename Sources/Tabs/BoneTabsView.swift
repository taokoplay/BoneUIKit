import UIKit

/// 支持四种布局的单选标签栏。首次有数据时默认选择第一项。
@MainActor
public final class BoneTabsView: UIView {
    /// 当前布局样式。切换样式保留按钮、选中项和辅助功能焦点对应的元素。
    public var style: Style = .segmented {
        didSet { if oldValue != style { refreshAppearance(reloadTitles: false, invalidateMeasurements: false) } }
    }

    /// 当前实例的外观，修改后自动更新。
    public var appearance = Appearance() {
        didSet { refreshAppearance(reloadTitles: true, invalidateMeasurements: appearance.font != oldValue.font) }
    }

    /// 内容宽度样式（可滚动下划线、胶囊）的项间距。负数和非有限值按零处理。
    public var itemSpacing: CGFloat = 5 { didSet { invalidateGeometry() } }
    /// 内容宽度样式独立的首尾留白。`nil` 沿用 `itemSpacing`，显式传零即可贴边。
    public var edgeSpacing: CGFloat? { didSet { invalidateGeometry() } }

    /// 按逻辑顺序排列的标签。更新时按标识复用按钮，重复标识仅保留首次出现的项。
    /// 保留仍存在的选中标识；若已移除则选第一项，空列表清除选择。数据更新不触发回调。
    public var items: [Item] {
        get { storedItems }
        set { replaceItems(newValue) }
    }

    /// 纯文本便捷接口。按标题和同名项的出现次序生成标识；需支持重命名时请使用 `items`。
    public var titles: [String] {
        get { storedItems.map(\.title) }
        set {
            var occurrences = [String: Int]()
            items = newValue.map { title in
                let ordinal = occurrences[title, default: 0]
                occurrences[title] = ordinal + 1
                return Item(id: "title:\(ordinal):\(title)", title: title)
            }
        }
    }

    /// 当前选中项的逻辑索引，列表为空时为 `nil`。
    public private(set) var selectedIndex: Int?
    /// 当前选中项的稳定标识，列表为空时为 `nil`。
    public var selectedID: String? { selectedIndex.map { storedItems[$0].id } }
    /// 仅在用户切换到另一项时调用一次，参数为新选中项的逻辑索引。
    public var onSelectionChanged: ((Int) -> Void)?

    private let scrollView = UIScrollView()
    private let indicator = UIView()
    private var storedItems = [Item]()
    private var buttons = [TabButton]()
    private var geometryDirty = true
    private var lastRevealWasAnimated = false
    private var lastBounds = CGRect.null
    private var lastDirection: UIUserInterfaceLayoutDirection?
    // 实例级计数让回归测试能识别未留在视图树内的临时分配。
    private(set) var buttonCreationCount = 0

    /// 创建使用纯文本标题的标签栏。
    /// - Parameters:
    ///   - titles: 按显示顺序排列的本地化标题，可以为空。
    ///   - style: 初始布局样式，默认使用等宽分段。
    public convenience init(titles: [String], style: Style = .segmented) {
        self.init(frame: .zero)
        self.style = style
        self.titles = titles
    }

    /// 创建使用稳定标识和可选富文本、图标的标签栏。
    /// - Parameters:
    ///   - items: 按逻辑顺序排列的标签，可以为空。
    ///   - style: 初始布局样式，默认使用等宽分段。
    public convenience init(items: [Item], style: Style = .segmented) {
        self.init(frame: .zero)
        self.style = style
        self.items = items
    }

    /// 创建空标签栏，之后可设置 `titles` 或 `items`。
    /// - Parameter frame: 控件初始的外部位置和大小。
    public override init(frame: CGRect) {
        super.init(frame: frame)
        installViews()
    }

    /// 从归档创建空标签栏。
    /// - Parameter coder: 含有视图信息的解码器。
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        installViews()
    }

    private func installViews() {
        isAccessibilityElement = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.scrollsToTop = false
        scrollView.contentInsetAdjustmentBehavior = .never
        // 滚动坐标始终从物理左侧计算；按钮和行内图标按控件的语义方向显式布局。
        scrollView.semanticContentAttribute = .forceLeftToRight
        scrollView.clipsToBounds = true
        indicator.isUserInteractionEnabled = false
        indicator.isAccessibilityElement = false
        indicator.isHidden = true
        addSubview(scrollView)
        scrollView.addSubview(indicator)
        refreshAppearance(reloadTitles: false, invalidateMeasurements: false)
        if #available(iOS 17.0, *) {
            let observed = UITraitCollection.systemTraitsAffectingColorAppearance + [
                UITraitPreferredContentSizeCategory.self, UITraitLegibilityWeight.self, UITraitLayoutDirection.self
            ]
            registerForTraitChanges(observed) { (view: BoneTabsView, previous: UITraitCollection) in
                view.environmentDidChange(from: previous)
            }
        }
    }

    private func replaceItems(_ proposed: [Item]) {
        var seen = Set<String>()
        let next = proposed.filter { seen.insert($0.id).inserted }
        guard next != storedItems else { return }
        let previousID = selectedID
        let nextIndex = next.firstIndex { $0.id == previousID } ?? next.indices.first
        var previous = Dictionary(uniqueKeysWithValues: zip(storedItems.map(\.id), buttons))
        let font = tabFont(appearance.font, traits: traitCollection)
        var ordered = [TabButton]()
        ordered.reserveCapacity(next.count)
        for (index, item) in next.enumerated() {
            let button: TabButton
            if let retained = previous.removeValue(forKey: item.id) {
                button = retained
            } else {
                button = TabButton(frame: .zero)
                buttonCreationCount += 1
                button.addAction(UIAction(identifier: Self.tapIdentifier) { [weak self] action in
                    guard let sender = action.sender as? TabButton else { return }
                    self?.didTap(sender)
                }, for: .touchUpInside)
                scrollView.addSubview(button)
            }
            button.index = index
            if item != button.item {
                button.configure(item: item, appearance: appearance, font: font, traits: traitCollection,
                                 invalidateMeasurement: true)
            }
            button.display(selected: index == nextIndex, style: style, appearance: appearance, traits: traitCollection)
            ordered.append(button)
        }
        for button in previous.values {
            button.removeAction(identifiedBy: Self.tapIdentifier, for: .touchUpInside)
            button.removeFromSuperview()
        }
        storedItems = next
        buttons = ordered
        selectedIndex = nextIndex
        scrollView.accessibilityElements = ordered
        if next.isEmpty { resetViewport() }
        invalidateGeometry()
    }

    /// 安静地切换选择并使目标可见。无效索引会被忽略，重复选择仅恢复可见位置。
    /// - Parameters:
    ///   - index: 从零开始的逻辑索引，在从右向左布局中顺序保持一致。
    ///   - animated: 是否播放移动动画，默认关闭。开启系统「减弱动态效果」时立即切换。
    public func select(index: Int, animated: Bool = false) {
        guard buttons.indices.contains(index) else { return }
        if geometryDirty || bounds != lastBounds || effectiveUserInterfaceLayoutDirection != lastDirection {
            layoutIfNeeded()
        }
        if index != selectedIndex {
            if let old = selectedIndex {
                buttons[old].display(selected: false, style: style, appearance: appearance, traits: traitCollection)
            }
            selectedIndex = index
            buttons[index].display(selected: true, style: style, appearance: appearance, traits: traitCollection)
        }
        positionSelection(animated: animated)
    }

    /// 按稳定标识安静地切换选择。未知标识会被忽略。
    /// - Parameters:
    ///   - id: 目标标签的稳定标识。
    ///   - animated: 是否播放移动动画，默认关闭。
    public func select(id: String, animated: Bool = false) {
        guard let index = storedItems.firstIndex(where: { $0.id == id }) else { return }
        select(index: index, animated: animated)
    }

    private static let tapIdentifier = UIAction.Identifier("BoneTabsKit.select")

    private func didTap(_ sender: TabButton) {
        let index = sender.index
        guard buttons.indices.contains(index), buttons[index] === sender else { return }
        let changed = selectedIndex != index
        select(index: index, animated: true)
        if changed { onSelectionChanged?(index) }
    }

    private func refreshAppearance(reloadTitles: Bool, invalidateMeasurements: Bool) {
        scrollView.backgroundColor = style == .segmented ? appearance.segmentedBackgroundColor : .clear
        scrollView.isScrollEnabled = style.usesContentWidths
        indicator.backgroundColor = (style == .underline || style == .scrollingUnderline)
            ? appearance.underlineColor : appearance.selectedBackgroundColor
        let font = tabFont(appearance.font, traits: traitCollection)
        for (index, button) in buttons.enumerated() {
            if reloadTitles {
                button.configure(item: storedItems[index], appearance: appearance, font: font, traits: traitCollection,
                                 invalidateMeasurement: invalidateMeasurements)
            }
            button.display(selected: index == selectedIndex, style: style, appearance: appearance, traits: traitCollection)
        }
        invalidateGeometry()
    }

    private func environmentDidChange(from previous: UITraitCollection?) {
        let fontsChanged = previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory
            || previous?.legibilityWeight != traitCollection.legibilityWeight
        if fontsChanged || traitCollection.hasDifferentColorAppearance(comparedTo: previous) {
            refreshAppearance(reloadTitles: true, invalidateMeasurements: fontsChanged)
        } else {
            invalidateGeometry()
        }
    }

    /// 在旧系统的环境变化后更新字体、颜色和布局。
    /// - Parameter previousTraitCollection: 变化前的特征集合，首次更新时可能为空。
    @available(iOS, introduced: 15.0, deprecated: 17.0)
    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if #available(iOS 17.0, *) { return }
        environmentDidChange(from: previousTraitCollection)
    }

    private func invalidateGeometry() {
        geometryDirty = true
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    /// 高度容纳内容、动态字体和内边距，默认至少 44 点。宽度由宿主布局提供。
    public override var intrinsicContentSize: CGSize {
        let tallest = buttons.reduce(CGFloat.zero) { max($0, $1.naturalContentSize.height) }
        let inset = style == .capsule ? tabLength(appearance.verticalInset) : 0
        return CGSize(width: UIView.noIntrinsicMetric, height: max(44, tallest + 12 + 2 * inset))
    }

    /// 按当前边界和语义方向布局。尺寸为零的过渡帧清空可视区域，恢复后重新定位选中项。
    public override func layoutSubviews() {
        super.layoutSubviews()
        let direction = effectiveUserInterfaceLayoutDirection
        guard geometryDirty || bounds != lastBounds || direction != lastDirection else { return }
        geometryDirty = false
        lastBounds = bounds
        lastDirection = direction
        let width = tabLength(bounds.size.width)
        let height = tabLength(bounds.size.height)
        guard bounds.origin.x.isFinite, bounds.origin.y.isFinite, width > 0, height > 0 else {
            scrollView.frame = .zero
            for button in buttons { button.frame = .zero }
            resetViewport()
            return
        }
        scrollView.frame = CGRect(origin: bounds.origin, size: CGSize(width: width, height: height))
        scrollView.layer.cornerRadius = style == .segmented ? radius(for: height, default: 8) : 0
        guard !buttons.isEmpty else { resetViewport(); return }

        let scrolls = style.usesContentWidths
        let spacing = scrolls ? tabLength(itemSpacing) : 0
        let edge = scrolls ? tabLength(edgeSpacing ?? itemSpacing) : 0
        let inset = tabLength(appearance.horizontalInset)
        let widths = buttons.map { scrolls ? $0.naturalContentSize.width + 2 * inset : width / CGFloat(buttons.count) }
        let total = scrolls ? widths.reduce(2 * edge + spacing * CGFloat(buttons.count - 1), +) : width
        let canvasWidth = max(width, total)
        let vertical = style == .capsule ? min(height / 2, tabLength(appearance.verticalInset)) : 0
        let buttonHeight = height - 2 * vertical
        let rtl = direction == .rightToLeft
        var leading = edge
        for (button, buttonWidth) in zip(buttons, widths) {
            let x = rtl ? canvasWidth - leading - buttonWidth : leading
            button.horizontalInset = inset
            button.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            button.frame = CGRect(x: x, y: vertical, width: buttonWidth, height: buttonHeight)
            button.layer.cornerRadius = style == .capsule ? radius(for: buttonHeight, default: buttonHeight / 2) : 0
            button.setNeedsLayout()
            leading += buttonWidth + spacing
        }
        scrollView.contentSize = CGSize(width: canvasWidth, height: height)
        positionSelection(animated: false)
    }

    private func radius(for height: CGFloat, default defaultRadius: CGFloat) -> CGFloat {
        min(height / 2, tabLength(appearance.cornerRadius ?? defaultRadius))
    }

    private func resetViewport() {
        indicator.layer.removeAllAnimations()
        indicator.isHidden = true
        indicator.frame = .zero
        lastRevealWasAnimated = false
        scrollView.setContentOffset(.zero, animated: false)
        scrollView.contentSize = .zero
    }

    private func positionSelection(animated: Bool) {
        guard let index = selectedIndex, scrollView.bounds.width > 0, scrollView.bounds.height > 0 else { return }
        let frame = buttons[index].frame
        let marker: CGRect
        let corner: CGFloat
        switch style {
        case .segmented:
            marker = frame.insetBy(dx: min(2, frame.width / 2), dy: min(2, frame.height / 2))
            corner = min(marker.height / 2, max(0, scrollView.layer.cornerRadius - 2))
        case .underline, .scrollingUnderline:
            let width = min(frame.width, tabLength(appearance.underlineWidth))
            let height = min(frame.height, tabLength(appearance.underlineHeight))
            marker = CGRect(x: frame.midX - width / 2, y: frame.maxY - height, width: width, height: height)
            corner = height / 2
        case .capsule:
            marker = frame
            corner = buttons[index].layer.cornerRadius
        }
        if indicator.isHidden { indicator.isHidden = false }
        let animate = animated && window != nil && UIView.areAnimationsEnabled && !UIAccessibility.isReduceMotionEnabled
        if !animate, indicator.layer.animationKeys()?.isEmpty == false { indicator.layer.removeAllAnimations() }
        if indicator.frame != marker || indicator.layer.cornerRadius != corner {
            let move = {
                self.indicator.frame = marker
                if self.indicator.layer.cornerRadius != corner { self.indicator.layer.cornerRadius = corner }
            }
            if animate {
                UIView.animate(withDuration: 0.22, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: move)
            } else if UIView.inheritedAnimationDuration > 0 {
                UIView.performWithoutAnimation(move)
            } else {
                move()
            }
        }
        reveal(frame, at: index, animated: animate)
    }

    private func reveal(_ frame: CGRect, at index: Int, animated: Bool) {
        let width = scrollView.bounds.width
        let maxOffset = max(0, scrollView.contentSize.width - width)
        let current = scrollView.contentOffset.x
        let rtl = lastDirection == .rightToLeft
        let spacing = tabLength(itemSpacing)
        let edge = tabLength(edgeSpacing ?? itemSpacing)
        let leading = index == 0 ? edge : spacing
        let trailing = index == buttons.count - 1 ? edge : spacing
        let spare = max(0, (width - frame.width) / 2)
        let left = frame.minX - min(spare, rtl ? trailing : leading)
        let right = frame.maxX + min(spare, rtl ? leading : trailing)
        let target: CGFloat
        if frame.width > width {
            target = rtl ? frame.maxX - width : frame.minX
        } else if current > left {
            target = left
        } else {
            target = max(current, right - width)
        }
        let destination = CGPoint(x: min(max(target, 0), maxOffset), y: 0)
        let moves = destination != scrollView.contentOffset
        // 新选择可能落在屏内，此时仍要结束上一项尚在进行的卷动。
        guard moves || lastRevealWasAnimated else { return }
        lastRevealWasAnimated = moves && animated
        scrollView.setContentOffset(destination, animated: lastRevealWasAnimated)
    }
}
