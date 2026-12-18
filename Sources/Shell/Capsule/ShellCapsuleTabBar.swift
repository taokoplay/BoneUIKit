import UIKit

/// Floating capsule tab bar drawn by the SDK when the system has no native capsule.
///
/// The bar floats above the content instead of spanning edge to edge, keeps the
/// home-indicator area clear, and reports how much vertical space the container
/// must reserve so content is never hidden behind it.
@MainActor
final class ShellCapsuleTabBar: UIView {
    var onSelect: ((Int) -> Void)?
    var controllerIsVisible = false {
        didSet { if oldValue != controllerIsVisible { updateIconVisibility() } }
    }

    private var measuredContentSize = CGSize(width: 0, height: 56)

    /// Height of the capsule itself, excluding `bottomGap` and the safe area.
    var contentHeight: CGFloat { measuredContentSize.height }
    /// Width that fits the tab titles before the container accounts for the available space.
    var preferredContentWidth: CGFloat { measuredContentSize.width }
    var surfaceCornerRadius: CGFloat { min(bounds.height, bounds.width) / 2 }
    /// Home-indicator safe area the capsule floats above.
    var bottomInset: CGFloat = 0 {
        didSet {
            guard abs(bottomInset - oldValue) > 0.1 else { return }
            setNeedsLayout()
            invalidateIntrinsicContentSize()
        }
    }

    /// Vertical space the container must keep clear, measured above the safe area.
    var occupiedHeight: CGFloat { contentHeight + Self.bottomGap }

    static let horizontalMargin: CGFloat = 12
    static let bottomGap: CGFloat = 8
    static let minimumContentHeight: CGFloat = 52
    // Match the iOS 26 capsule's spacing for short titles before fitting the available width.
    private static let innerPadding: CGFloat = 8
    private static let minimumItemWidth: CGFloat = 86
    private static let captionSidePadding: CGFloat = 8
    private static let selectionDuration: TimeInterval = 0.22
    private static let selectionAnimationKey = "shell.capsule.selection"
    private static var usesSlidingSelection: Bool {
        if #available(iOS 26.0, *) { return false }
        return true
    }

    private struct Model {
        let items: [UITabBarItem]
        let selectedIndex: Int
        let labelDisplayModes: [ShellTabLabelDisplayMode]
        let customContents: [ObjectIdentifier: ShellTabBarCustomContent]
        let style: ShellTabBarStyle
        let material: ShellMaterial
        let showsMediaBackground: Bool

        func labelMode(at index: Int) -> ShellTabLabelDisplayMode {
            labelDisplayModes.indices.contains(index) ? labelDisplayModes[index] : style.labelDisplayMode
        }
    }

    /// Material style of the capsule surface, for diagnostics and consistency tests.
    var backdropBlurStyle: UIBlurEffect.Style? { backdrop.blurStyle }
    private let backdrop = ShellCapsuleBackdrop()
    private let selectionIndicator = UIView()
    private var animatesNextSelection = false
    private var buttons: [ShellClassicTabButton] = []
    private var model: Model?

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        configureView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureView()
    }

    func update(items: [UITabBarItem], selectedIndex: Int,
                labelDisplayModes: [ShellTabLabelDisplayMode] = [], style: ShellTabBarStyle,
                material: ShellMaterial, showsMediaBackground: Bool,
                customContents: [ObjectIdentifier: ShellTabBarCustomContent] = [:]) {
        if Self.usesSlidingSelection {
            if let model, model.items.elementsEqual(items, by: { $0 === $1 }) {
                if model.selectedIndex != selectedIndex { animatesNextSelection = UIView.areAnimationsEnabled }
            } else {
                resetSelectionIndicator()
            }
        }
        model = Model(items: items, selectedIndex: selectedIndex, labelDisplayModes: labelDisplayModes,
                      customContents: customContents, style: style, material: material, showsMediaBackground: showsMediaBackground)
        applyModel()
    }

    private func configureView() {
        isAccessibilityElement = false
        backgroundColor = .clear
        ShellCapsuleElevation.apply(to: layer)
        addSubview(backdrop)
        if Self.usesSlidingSelection {
            selectionIndicator.accessibilityIdentifier = "shell.capsule.selection"
            selectionIndicator.isUserInteractionEnabled = false
            selectionIndicator.isHidden = true
            selectionIndicator.layer.cornerCurve = .continuous
            addSubview(selectionIndicator)
            NotificationCenter.default.addObserver(self, selector: #selector(reduceMotionDidChange),
                name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func applyModel() {
        guard let model = model else { return }
        let style = model.style
        let normalFont = style.normal.resolvedFont(for: .caption2, traits: traitCollection)
            ?? UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: traitCollection)
        let selectedFont = style.selected.resolvedFont(for: .caption2, traits: traitCollection)
            ?? UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: traitCollection)
        updateContentSize(for: model, normalFont: normalFont, selectedFont: selectedFont)
        buttons = ShellClassicTabButton.reconcile(buttons, with: model.items) {
            let button = ShellClassicTabButton(frame: .zero)
            button.showsSelectionPill = !Self.usesSlidingSelection
            addSubview(button)
            return button
        }
        let pillColor = (tintColor ?? .systemBlue).withAlphaComponent(0.16)
        if Self.usesSlidingSelection { selectionIndicator.backgroundColor = pillColor }
        for (index, item) in model.items.enumerated() {
            let selected = index == model.selectedIndex
            let labelMode = model.labelMode(at: index)
            let role = selected ? style.selected : style.normal
            let color = role.color ?? (selected ? (tintColor ?? .systemBlue) : .secondaryLabel)
            let iconColor = (selected ? style.selectedIconColor : style.normalIconColor)
                ?? (selected ? (tintColor ?? .systemBlue) : .secondaryLabel)
            let button = buttons[index]
            button.onSelect = { [weak self] in self?.onSelect?(index) }
            if !Self.usesSlidingSelection { button.selectionPillColor = pillColor }
            button.update(item: item, selected: selected, font: selected ? selectedFont : normalFont,
                          color: color, iconColor: iconColor,
                          showsTitle: labelMode.isVisible(isSelected: selected),
                          customContent: model.customContents[ObjectIdentifier(item)])
        }
        backdrop.update(material: model.material, showsMediaBackground: model.showsMediaBackground)
        ShellCapsuleElevation.apply(to: layer, enabled: model.material != .systemGlass)
        accessibilityElements = buttons
        updateIconVisibility()
        setNeedsLayout()
    }

    private func updateContentSize(for model: Model, normalFont: UIFont, selectedFont: UIFont) {
        // Measure all supported caption states so selection keeps the same tab widths.
        var maximumCaptionWidth: CGFloat = 0
        for (index, item) in model.items.enumerated() {
            let mode = model.labelMode(at: index)
            guard mode != .never, model.customContents[ObjectIdentifier(item)] == nil,
                  let title = item.title, !title.isEmpty else { continue }
            let caption = title as NSString
            if mode.isVisible(isSelected: false) {
                maximumCaptionWidth = max(maximumCaptionWidth, caption.size(withAttributes: [.font: normalFont]).width)
            }
            if mode.isVisible(isSelected: true) {
                maximumCaptionWidth = max(maximumCaptionWidth, caption.size(withAttributes: [.font: selectedFont]).width)
            }
        }
        let itemWidth = max(Self.minimumItemWidth, ceil(maximumCaptionWidth) + 2 * Self.captionSidePadding)
        let width = model.items.isEmpty ? 0 : 2 * Self.innerPadding + CGFloat(model.items.count) * itemWidth
        // Reserve the caption line even when titles are hidden so the bar keeps its height.
        let captionHeight = 2 + max(normalFont.lineHeight, selectedFont.lineHeight)
        let height = max(Self.minimumContentHeight, ceil(25 + captionHeight + 16))
        let size = CGSize(width: width, height: height)
        guard size != measuredContentSize else { return }
        measuredContentSize = size
        invalidateIntrinsicContentSize()
        superview?.setNeedsLayout()
    }

    func contentMode(for item: UITabBarItem) -> ShellTabBarCustomContent.Mode? {
        buttons.first { $0.itemIdentity == ObjectIdentifier(item) }?.resolvedContentMode
    }

    func discardItems() {
        buttons.forEach { $0.unmount() }
        buttons = []
        measuredContentSize.width = 0
        model = nil
        resetSelectionIndicator()
        accessibilityElements = nil
    }

    override var isHidden: Bool {
        didSet {
            guard oldValue != isHidden else { return }
            if isHidden { finishSelectionAnimation() }
            updateIconVisibility()
        }
    }

    private func updateIconVisibility() {
        buttons.forEach { $0.setContentHostVisible(controllerIsVisible && !isHidden) }
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: occupiedHeight + max(0, bottomInset))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        backdrop.frame = bounds
        backdrop.layer.cornerRadius = surfaceCornerRadius
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: surfaceCornerRadius).cgPath
        guard !buttons.isEmpty else { return }
        let height = max(0, bounds.height - max(0, bottomInset))
        let padding = min(Self.innerPadding, bounds.width / 2)
        let innerWidth = bounds.width - 2 * padding
        let count = buttons.count
        let isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft
        for (index, button) in buttons.enumerated() {
            let visualIndex = isRTL ? count - 1 - index : index
            let left = innerWidth * CGFloat(visualIndex) / CGFloat(count)
            let right = innerWidth * CGFloat(visualIndex + 1) / CGFloat(count)
            button.frame = CGRect(x: bounds.minX + padding + left, y: bounds.minY,
                                  width: right - left, height: height)
        }
        if Self.usesSlidingSelection { layoutSelectionIndicator() }
    }

    private func layoutSelectionIndicator() {
        let requestedAnimation = animatesNextSelection
        animatesNextSelection = false
        guard let index = model?.selectedIndex, buttons.indices.contains(index),
              buttons[index].resolvedContentMode == .standard else {
            resetSelectionIndicator()
            return
        }
        let button = buttons[index]
        let target = button.convert(button.selectionPillFrame, to: self)
        guard !target.isEmpty else { resetSelectionIndicator(); return }
        selectionIndicator.alpha = button.isEnabled ? 1 : 0.45
        guard selectionIndicator.isHidden || selectionIndicator.frame != target else { return }

        let layer = selectionIndicator.layer
        let current = layer.presentation() ?? layer
        let initialX = current.position.x
        let initialWidth = current.bounds.width
        let shouldAnimate = requestedAnimation && !selectionIndicator.isHidden && !isHidden
            && controllerIsVisible && window != nil && UIView.areAnimationsEnabled && !UIAccessibility.isReduceMotionEnabled

        UIView.performWithoutAnimation {
            selectionIndicator.isHidden = false
            selectionIndicator.frame = target
            layer.cornerRadius = min(target.width, target.height) / 2
        }
        layer.removeAnimation(forKey: Self.selectionAnimationKey)
        guard shouldAnimate else { return }

        // Only the indicator layer moves. Starting at its presentation values
        // lets the next tap redirect an in-flight animation without a jump.
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = initialX
        slide.toValue = target.midX
        slide.duration = Self.selectionDuration
        let resize = CABasicAnimation(keyPath: "bounds.size.width")
        resize.fromValue = initialWidth
        resize.toValue = target.width
        resize.duration = Self.selectionDuration
        let transition = CAAnimationGroup()
        transition.animations = [slide, resize]
        transition.duration = Self.selectionDuration
        transition.timingFunction = CAMediaTimingFunction(controlPoints: 0.77, 0, 0.175, 1)
        layer.add(transition, forKey: Self.selectionAnimationKey)
    }

    private func resetSelectionIndicator() {
        finishSelectionAnimation()
        selectionIndicator.isHidden = true
    }

    private func finishSelectionAnimation() {
        animatesNextSelection = false
        selectionIndicator.layer.removeAnimation(forKey: Self.selectionAnimationKey)
    }

    @objc private func reduceMotionDidChange() {
        if UIAccessibility.isReduceMotionEnabled { finishSelectionAnimation() }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.hasDifferentColorAppearance(comparedTo: traitCollection) != false {
            layer.shadowColor = UIColor.black.cgColor
        }
        applyModel()
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        applyModel()
    }
}

/// Capsule surface: a rounded material that stays legible over photos and video.
@MainActor
final class ShellCapsuleBackdrop: UIView {
    /// Blur style in use, tracked because `UIBlurEffect.style` is not readable.
    private(set) var blurStyle: UIBlurEffect.Style?
    private let effectView = UIVisualEffectView(effect: nil)
    private let highlight = UIView()
    private var material: ShellMaterial = .automatic
    private var showsMediaBackground = false
    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        configureView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureView()
    }

    private func configureView() {
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        clipsToBounds = true
        layer.cornerCurve = .continuous
        effectView.isUserInteractionEnabled = false
        effectView.clipsToBounds = false
        if #available(iOS 26.0, *) {
            // Give UIKit the real contour so glass edges and the system shadow follow it.
            effectView.cornerConfiguration = .capsule()
        }
        highlight.isUserInteractionEnabled = false
        highlight.backgroundColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.10)
                : UIColor.white.withAlphaComponent(0.35)
        }
        addSubview(effectView)
        addSubview(highlight)
        NotificationCenter.default.addObserver(self, selector: #selector(reduceTransparencyDidChange),
                                               name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
                                               object: nil)
        refreshAppearance()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func update(material: ShellMaterial, showsMediaBackground: Bool) {
        guard self.material != material || self.showsMediaBackground != showsMediaBackground else { return }
        self.material = material
        self.showsMediaBackground = showsMediaBackground
        refreshAppearance()
    }

    private func refreshAppearance() {
        let resolvedMaterial: ShellMaterial = UIAccessibility.isReduceTransparencyEnabled ? .solid : material
        let solid = resolvedMaterial == .solid
        backgroundColor = solid ? .secondarySystemBackground : .clear
        highlight.isHidden = !solid || showsMediaBackground
        clipsToBounds = ShellMaterialRendering.clipsContent(resolvedMaterial)

        switch resolvedMaterial {
        case .solid:
            effectView.effect = nil
            blurStyle = nil
        case .systemGlass:
            if #available(iOS 26.0, *) {
                let glass = UIGlassEffect(style: .regular)
                glass.isInteractive = false
                effectView.effect = glass
                blurStyle = nil
            } else {
                setBlurStyle(.systemChromeMaterial)
            }
        case .systemDefault:
            setBlurStyle(.systemMaterial)
        case .frostedGlass:
            setBlurStyle(.systemThinMaterial)
        case .automatic:
            setBlurStyle(.systemChromeMaterial)
        }

        // The compatibility blur needs full opacity to sample the contents behind it.
        effectView.alpha = showsMediaBackground && material != .frostedGlass ? 0.85 : 1
        setNeedsLayout()
    }

    private func setBlurStyle(_ style: UIBlurEffect.Style) {
        guard blurStyle != style || !(effectView.effect is UIBlurEffect) else { return }
        effectView.effect = UIBlurEffect(style: style)
        blurStyle = style
    }

    @objc private func reduceTransparencyDidChange() {
        refreshAppearance()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        effectView.frame = bounds
        let pixel = 1 / max(1, window?.screen.scale ?? traitCollection.displayScale)
        if blurStyle == .systemThinMaterial {
            let color = traitCollection.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.24)
                : UIColor.black.withAlphaComponent(0.12)
            layer.borderColor = color.cgColor
            layer.borderWidth = pixel
        } else {
            layer.borderColor = nil
            layer.borderWidth = 0
        }
        highlight.frame = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: pixel * 2)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        refreshAppearance()
    }
}

/// Shared elevation for the compatibility capsule and its accessory circles.
@MainActor
enum ShellCapsuleElevation {
    static func apply(to layer: CALayer, enabled: Bool = true) {
        layer.shadowColor = enabled ? UIColor.black.cgColor : nil
        layer.shadowOpacity = enabled ? 0.12 : 0
        layer.shadowRadius = enabled ? 12 : 0
        layer.shadowOffset = enabled ? CGSize(width: 0, height: 4) : .zero
    }
}
