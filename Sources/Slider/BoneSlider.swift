import UIKit

/// 支持拖动和加减步进的数值控件。
///
/// 用户实际改值时发送一次 `.valueChanged`。程序设值、重置或调整范围均静默更新。
/// 拖动开始和正常结束还会发送 `.editingDidBegin` 和 `.editingDidEnd`，中断由代理通知。
@MainActor public final class BoneSlider: UIControl {
    /// 控件的交互方式。
    public enum Mode {
        /// 拖动滑块或点按轨道，初始范围为 0 到 1，步长为 0.01。
        case slide
        /// 点击减号或加号到达相邻刻度，初始范围为 0 到 100，步长为 1。
        case stepper
        /// 兼容旧开关调用。新接入使用 `BoneSwitch`。
        case toggle
    }

    /// 手指从轨道任意位置开始触摸时，滑块的定位方式。
    public enum SlideGestureMode: Equatable, Sendable {
        /// 点按轨道时动画移到触点，拖动滑块仍保留抓取偏移。
        case tapToSeek
        /// 按下时保留滑块位置，按手指的水平位移调整数值。
        case relativeDrag
    }

    /// 初始化时选定的交互方式。
    public let mode: Mode
    /// 接收用户操作及拖动生命周期的代理。
    public weak var delegate: BoneSliderDelegate?
    /// 当前值。程序更新请使用 `setValue(_:animated:)`。
    public var value: CGFloat {
        if let compatibilitySwitch { return compatibilitySwitch.isOn ? 1 : 0 }
        return numericValue
    }
    /// 当前值，与 `value` 相同。
    public var currentValue: CGFloat { value }
    /// 开关模式下是否处于开启状态。
    public var isOn: Bool { compatibilitySwitch?.isOn == true }
    /// 用户是否正在拖动滑块。
    public var isSliding: Bool {
        if case .slide = interaction { return true }
        return false
    }
    /// 是否接受滑动模式的触摸。关闭时会取消当前拖动，仍可通过辅助功能调整数值。
    public var isSlideGestureEnabled = true {
        didSet { if !isSlideGestureEnabled && isSliding { cancelInteraction() } }
    }
    /// 仅作用于滑动模式，默认点按定位。切换时取消正在进行的拖动。
    public var slideGestureMode: SlideGestureMode = .tapToSeek {
        didSet { if slideGestureMode != oldValue, isSliding { cancelInteraction() } }
    }

    /// 最小值。若超过现有上限，同时将上限移至此处。忽略非有限输入，开关范围固定。
    public var minimumValue: CGFloat {
        get { scale.minimum }
        set { setRange(minimum: newValue, maximum: max(newValue, scale.maximum)) }
    }
    /// 最大值。若低于现有下限，同时将下限移至此处。忽略非有限输入，开关范围固定。
    public var maximumValue: CGFloat {
        get { scale.maximum }
        set { setRange(minimum: min(newValue, scale.minimum), maximum: newValue) }
    }
    /// 从最小值起算的交互步长。非正数或非有限输入保留原步长，开关步长固定为 1。
    public var stepValue: CGFloat {
        get { scale.step }
        set { if compatibilitySwitch == nil, newValue.isFinite, newValue > 0 { scale.step = newValue } }
    }
    /// 重置目标。读取时限制在当前范围内，设置它不会修改当前值。
    public var defaultValue: CGFloat {
        get { effectiveValue(requestedDefault) }
        set { if newValue.isFinite { requestedDefault = newValue } }
    }
    /// 滑动模式下的缓冲进度，有限输入限制在 0 到 1，其他输入保留原进度。
    public var bufferProgress: CGFloat {
        get { bufferFraction }
        set {
            guard newValue.isFinite else { return }
            let fraction = min(max(newValue, 0), 1)
            guard fraction != bufferFraction else { return }
            bufferFraction = fraction
            setNeedsLayout()
        }
    }
    /// 滑动模式下按输入顺序保存的归一化标记位置，0 对应最小值端。
    public private(set) var markerRatios: [CGFloat] = []

    /// 轨道、滑块、标记和字体的样式。
    public var appearance = Appearance() {
        didSet { applyAppearance() }
    }
    /// `.inlineFill` 样式显示在最小值侧的标题。也用作默认的辅助功能标签。
    public var slideTitle: String? {
        didSet {
            if slideTitle != oldValue, usesInlineFill { setNeedsLayout() }
        }
    }
    public override var accessibilityLabel: String? {
        get { super.accessibilityLabel ?? (usesInlineFill ? slideTitle : nil) }
        set { super.accessibilityLabel = newValue }
    }
    /// 是否显示数值文字。步进模式默认显示，开关模式仅播报状态。
    public var showsValue: Bool {
        didSet {
            guard compatibilitySwitch == nil else { return }
            content.label.isHidden = !showsValue
            setNeedsLayout()
        }
    }
    /// 生成数值文字及辅助功能值的闭包。传入当前数值，返回显示文本。
    /// 为 `nil` 时复用当前地区的数字格式器，开关默认播报「开」或「关」。
    public var valueFormatter: ((_ value: CGFloat) -> String)? {
        didSet { refreshText() }
    }
    /// 是否启用用户改值时的触感。发生器按需创建并复用，相邻反馈至少间隔 50 毫秒。
    public var isHapticFeedbackEnabled = false {
        didSet { if !isHapticFeedbackEnabled { feedback.reset(in: self) } }
    }
    /// 控件是否接受用户操作。禁用时保留最后的值，正在进行的拖动会收到取消通知。
    public override var isEnabled: Bool {
        didSet {
            if !isEnabled { cancelInteraction() }
            updateEnabledAppearance()
        }
    }

    let compatibilitySwitch: BoneSwitch?
    private(set) lazy var content = SliderContentView()
    private(set) lazy var numberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        return formatter
    }()
    private var scale = SliderScale(minimum: 0, maximum: 1, step: 0.01)
    private var numericValue: CGFloat = 0
    private var usesInlineFill: Bool { mode == .slide && appearance.slideStyle == .inlineFill }
    private var requestedDefault: CGFloat = 0
    private var bufferFraction: CGFloat = 0
    private var fixedText: String?
    private struct SlideDrag {
        var offset: CGFloat
        var lastX: CGFloat
        var heldFraction: CGFloat?
    }
    private enum Interaction { case slide(SlideDrag), step(increasing: Bool) }
    private var slideAnimation: SlideAnimation?
    private var displayedSlideFraction: CGFloat {
        if case let .slide(drag) = interaction, let fraction = drag.heldFraction { return fraction }
        return slideAnimation?.fraction ?? scale.fraction(of: value)
    }
    private var interaction: Interaction?
    private var feedback = ControlSelectionFeedback()
    var feedbackGenerator: UISelectionFeedbackGenerator? { feedback.generator }
    var lastFeedbackTime: CFTimeInterval { feedback.lastTime }

    /// 创建数值控件，并将当前值初始化为有效的默认值。
    /// - Parameters:
    ///   - frame: 控件的初始位置与大小，也可以使用自动布局。
    ///   - mode: 滑动、步进或兼容开关模式。
    ///   - defaultValue: 初始值及重置目标，非有限值使用 0。
    public init(frame: CGRect = .zero, mode: BoneSlider.Mode = .slide, defaultValue: CGFloat = 0) {
        self.mode = mode
        self.showsValue = mode == .stepper
        self.requestedDefault = defaultValue.isFinite ? defaultValue : 0
        self.compatibilitySwitch = mode == .toggle ? BoneSwitch(isOn: self.requestedDefault >= 0.5) : nil
        super.init(frame: frame)
        configure()
    }

    /// 从归档创建默认滑动模式的控件。
    /// - Parameter coder: UIKit 提供的解码器。
    public required init?(coder: NSCoder) {
        mode = .slide
        showsValue = false
        compatibilitySwitch = nil
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        switch mode {
        case .slide:
            if #available(iOS 26.0, *) { addGestureRecognizer(SliderContentPan()) }
        case .stepper:
            scale = SliderScale(minimum: 0, maximum: 100, step: 1)
            NotificationCenter.default.addObserver(
                self, selector: #selector(refreshStepperMaterial),
                name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil
            )
        case .toggle: scale.step = 1
        }
        if let compatibilitySwitch {
            // 外层保留旧触摸事件和辅助功能入口。
            compatibilitySwitch.isUserInteractionEnabled = false
            compatibilitySwitch.isAccessibilityElement = false
            compatibilitySwitch.accessibilityElementsHidden = true
            compatibilitySwitch.addTarget(self, action: #selector(compatibilitySwitchChanged(_:)), for: .valueChanged)
            addSubview(compatibilitySwitch)
            accessibilityTraits.insert(BoneSwitch.switchTrait)
        } else {
            numericValue = defaultValue
            addSubview(content)
            content.configure(for: mode)
            content.label.isHidden = !showsValue
        }
        isAccessibilityElement = true
        accessibilityTraits.insert(.adjustable)
        applyAppearance()
        updateEnabledAppearance()
        refreshText()
    }

    /// 一次设置包含两个端点的数值范围，同时静默限制当前值。
    /// - Parameters:
    ///   - minimum: 第一个有限端点。若大于第二个端点会交换两端。
    ///   - maximum: 第二个有限端点。允许两端相同，非有限端点会让本次设置失效。
    public func setRange(minimum: CGFloat, maximum: CGFloat) {
        guard compatibilitySwitch == nil, minimum.isFinite, maximum.isFinite else { return }
        if minimumValue != min(minimum, maximum) || maximumValue != max(minimum, maximum) { stopSlideAnimation() }
        scale = SliderScale(minimum: min(minimum, maximum), maximum: max(minimum, maximum), step: scale.step)
        setValue(value)
        setNeedsLayout()
    }

    /// 静默设置当前值。数值模式保留范围内的精确值，交互操作才按刻度取整。
    /// - Parameters:
    ///   - value: 目标值。忽略非有限输入，开关以 0.5 为开启阈值。
    ///   - animated: 是否以动画过渡到新位置，开启「减弱动态效果」时直接更新。
    public func setValue(_ value: CGFloat, animated: Bool = false) {
        guard value.isFinite else { return }
        applyValue(effectiveValue(value), animated: animated && !isSliding)
    }

    private func applyValue(_ next: CGFloat, animated: Bool) {
        if let compatibilitySwitch {
            let changed = next != self.value
            layoutCompatibilitySwitch(compatibilitySwitch)
            compatibilitySwitch.setOn(next == 1, animated: animated)
            if changed { refreshText() }
            return
        }
        guard next != numericValue else {
            if mode == .slide, !animated, !isSliding { stopSlideAnimation() }
            return
        }
        let start = mode == .slide && animated ? displayedSlideFraction : nil
        let animateStepper = mode == .stepper && animated && allowsMotion
        if animateStepper { layoutIfNeeded() }
        numericValue = next
        refreshText()
        if let start {
            animateSlide(from: start)
        } else if mode == .slide {
            stopSlideAnimation()
        } else if animateStepper {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.layoutIfNeeded()
            }
        }
    }

    /// 静默设置开关状态，适用于开关模式。
    /// - Parameters:
    ///   - on: 是否开启。
    ///   - animated: 是否以动画移动滑块。
    public func setOn(_ on: Bool, animated: Bool = false) {
        if compatibilitySwitch != nil { setValue(on ? 1 : 0, animated: animated) }
    }

    /// 静默恢复默认值，也可在控件被禁用时使用。
    /// - Parameter animated: 是否以动画过渡到默认值。
    public func reset(animated: Bool = false) { setValue(defaultValue, animated: animated) }

    /// 响应外部重置按钮。用户改值时发送 `.valueChanged`，每次有效重置均通知代理。
    @objc public func resetButtonTapped() {
        guard isEnabled else { return }
        let target = defaultValue
        _ = commit(target, animated: !isSliding)
        delegate?.sliderDidReset?(self, value: target)
    }

    /// 设置轨道的归一化标记位置。视图在数量减少后留待下一次复用。
    /// - Parameter ratios: 从最小值端开始的 0 到 1 的比例。有限值限制在区间内，忽略非有限值。
    public func setMarkerRatios(_ ratios: [CGFloat]) {
        let normalized: [CGFloat] = ratios.compactMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        guard normalized != markerRatios else { return }
        markerRatios = normalized
        if mode == .slide { content.syncMarkers(count: normalized.count, color: appearance.markerColor) }
        setNeedsLayout()
    }

    /// 显示固定文本。填充样式显示在最大值侧，辅助功能仍播报格式化后的值。
    /// - Parameter text: 要显示的文字。传入 `nil` 恢复自动数值文本。
    public func setText(_ text: String?) {
        fixedText = text
        if text != nil { showsValue = true }
        refreshText()
    }

    private func effectiveValue(_ raw: CGFloat) -> CGFloat {
        compatibilitySwitch == nil ? scale.clamped(raw) : (raw >= 0.5 ? 1 : 0)
    }

    private func refreshText() {
        let formatted: String
        if let valueFormatter { formatted = valueFormatter(value) }
        else if let compatibilitySwitch { formatted = compatibilitySwitch.stateDescription }
        else { formatted = numberFormatter.string(from: NSNumber(value: Double(value))) ?? String(describing: value) }
        accessibilityValue = formatted
        guard compatibilitySwitch == nil else { return }
        content.label.text = fixedText ?? formatted
        setNeedsLayout()
    }

    private func applyAppearance() {
        if let compatibilitySwitch {
            var style = BoneSwitch.Appearance()
            style.trackColor = appearance.trackColor
            style.onColor = appearance.progressColor
            style.thumbColor = appearance.thumbColor
            style.trackHeight = appearance.trackHeight
            style.thumbWidth = appearance.thumbWidth
            style.padding = appearance.padding
            compatibilitySwitch.appearance = style
        } else {
            content.apply(appearance, tint: tintColor, for: mode)
            setNeedsLayout()
        }
    }

    @objc private func refreshStepperMaterial() {
        applyAppearance()
    }

    private func updateEnabledAppearance() {
        if let compatibilitySwitch { compatibilitySwitch.isEnabled = isEnabled }
        else if mode == .stepper { setNeedsLayout() }
        else { content.alpha = isEnabled ? 1 : 0.45 }
        if isEnabled { accessibilityTraits.remove(.notEnabled) }
        else { accessibilityTraits.insert(.notEnabled) }
    }

    /// 控件用于自动布局的推荐尺寸。
    public override var intrinsicContentSize: CGSize {
        switch mode {
        case .slide: return CGSize(width: 160, height: 32)
        case .stepper: return CGSize(width: 144, height: 44)
        case .toggle: return compatibilitySwitch?.intrinsicContentSize ?? .zero
        }
    }

    /// 依据当前大小和布局方向更新轨道、滑块、图标与标记。
    public override func layoutSubviews() {
        super.layoutSubviews()
        if let compatibilitySwitch {
            layoutCompatibilitySwitch(compatibilitySwitch)
            return
        }
        content.frame = bounds
        content.render(self, fraction: displayedSlideFraction)
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stopSlideAnimation() }
    }

    private func layoutCompatibilitySwitch(_ control: BoneSwitch) {
        let direction: UISemanticContentAttribute = effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? .forceRightToLeft : .forceLeftToRight
        if control.semanticContentAttribute != direction {
            control.semanticContentAttribute = direction
            control.setNeedsLayout()
        }
        if control.frame != bounds { control.frame = bounds }
    }

    /// 强调色变化时刷新跟随系统的轨道和图标颜色。
    public override func tintColorDidChange() {
        super.tintColorDidChange()
        if compatibilitySwitch == nil { content.applyTint(appearance.progressColor ?? tintColor) }
    }

    /// 字体大小或布局方向变化时重新测量控件。
    /// - Parameter previousTraitCollection: 变化前的环境特征。
    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsLayout()
    }

    /// 开始跟踪一次用户触摸。
    /// - Parameters:
    ///   - touch: 命中控件的触摸。
    ///   - event: UIKit 提供的触摸事件。
    /// - Returns: 是否接受本次跟踪。
    public override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        beginInteraction(at: touch.location(in: self))
    }

    /// 继续跟踪触摸位置并更新滑动值。
    /// - Parameters:
    ///   - touch: 正在跟踪的触摸。
    ///   - event: UIKit 提供的触摸事件。
    /// - Returns: 是否继续跟踪。
    public override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        moveInteraction(to: touch.location(in: self))
    }

    /// 完成拖动或提交一次有效的步进或开关点击。
    /// - Parameters:
    ///   - touch: 抬起的触摸，可为空。
    ///   - event: UIKit 提供的触摸事件。
    public override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        finishInteraction(at: touch?.location(in: self))
    }

    /// 取消本次跟踪，保留已发布的值。
    /// - Parameter event: 触发取消的系统事件。
    public override func cancelTracking(with event: UIEvent?) {
        super.cancelTracking(with: event)
        cancelInteraction()
    }

    /// 通过辅助功能增加一个刻度，开关模式下打开开关。
    public override func accessibilityIncrement() { adjust(increasing: true) }

    /// 通过辅助功能减少一个刻度，开关模式下关闭开关。
    public override func accessibilityDecrement() { adjust(increasing: false) }

    /// 通过辅助功能切换开关状态。
    /// - Returns: 是否已处理本次激活操作。
    public override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        if let compatibilitySwitch { return compatibilitySwitch.accessibilityActivate() }
        return super.accessibilityActivate()
    }
}

extension BoneSlider {
    var canBeginSlide: Bool {
        mode == .slide && isEnabled && isSlideGestureEnabled && content.axis.right > content.axis.left && maximumValue > minimumValue
    }

    // UIControl 的触摸入口统一传入控件坐标，手势测试也可走完整的交互路径。
    func beginInteraction(at point: CGPoint) -> Bool {
        guard isEnabled, interaction == nil, !bounds.isEmpty, bounds.contains(point) else { return false }
        layoutIfNeeded()
        if let compatibilitySwitch {
            return compatibilitySwitch.beginInteraction(at: compatibilitySwitch.convert(point, from: self))
        }
        let local = content.convert(point, from: self)
        if mode == .stepper {
            guard let increasing = stepButton(at: local) else { return false }
            interaction = .step(increasing: increasing)
            return true
        }
        guard canBeginSlide else { return false }
        let grabsSlider = slideGestureMode == .relativeDrag || content.thumb.frame.contains(local)
        let visible = displayedSlideFraction
        let offset = grabsSlider ? local.x - content.axis.x(at: visible) : 0
        let heldFraction = grabsSlider && slideAnimation != nil ? visible : nil
        if grabsSlider { stopSlideAnimation() }
        interaction = .slide(SlideDrag(offset: offset, lastX: local.x, heldFraction: heldFraction))
        sendActions(for: .editingDidBegin)
        if isSliding { delegate?.sliderDidBeginSliding?(self, value: value) }
        if isSliding, !grabsSlider { seek(at: local.x, animated: true) }
        return isSliding
    }

    @discardableResult
    func moveInteraction(to point: CGPoint) -> Bool {
        if let compatibilitySwitch { return compatibilitySwitch.isPressActive }
        guard isEnabled, let interaction else { return false }
        if case var .slide(drag) = interaction {
            layoutIfNeeded()
            let x = content.convert(point, from: self).x
            guard x.isFinite, x != drag.lastX else { return true }
            // 轻触时的微小抖动不应提前中断定位动画。
            if slideAnimation != nil || drag.heldFraction != nil, abs(x - drag.lastX) < 1 { return true }
            stopSlideAnimation()
            if drag.heldFraction != nil { setNeedsLayout() }
            drag.heldFraction = nil
            drag.lastX = x
            var targetX = x - drag.offset
            if slideGestureMode == .relativeDrag {
                // 超出端点后重置偏移，反向拖动无需先抵消超出的距离。
                targetX = min(max(targetX, content.axis.left), content.axis.right)
                drag.offset = x - targetX
            }
            self.interaction = .slide(drag)
            seek(at: targetX)
        }
        return self.interaction != nil
    }

    func finishInteraction(at point: CGPoint?) {
        if let compatibilitySwitch {
            compatibilitySwitch.finishInteraction(at: point.map { compatibilitySwitch.convert($0, from: self) })
            return
        }
        guard isEnabled, let interaction else { return }
        switch interaction {
        case .slide:
            if let point { moveInteraction(to: point) }
            guard case let .slide(drag) = self.interaction else { return }
            self.interaction = nil
            if let fraction = drag.heldFraction { animateSlide(from: fraction) }
            sendActions(for: .editingDidEnd)
            delegate?.sliderDidEndSliding?(self, value: value)
        case .step(let increasing):
            self.interaction = nil
            if let point, stepButton(at: content.convert(point, from: self)) == increasing { adjust(increasing: increasing) }
        }
    }

    private func cancelInteraction() {
        compatibilitySwitch?.cancelInteraction()
        let wasSliding = isSliding
        interaction = nil
        if wasSliding { setNeedsLayout() }
        if wasSliding { delegate?.sliderDidCancelSliding?(self, value: value) }
    }

    private func stepButton(at point: CGPoint) -> Bool? {
        guard content.bounds.contains(point) else { return nil }
        let third = content.bounds.width / 3
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        if point.x < third { return rtl }
        if point.x > 2 * third { return !rtl }
        return nil
    }

    private func seek(at x: CGFloat, animated: Bool = false) {
        guard let ratio = content.axis.ratio(at: x) else { return }
        let target = scale.value(at: ratio)
        if commit(target, animated: animated) { delegate?.sliderDidSlide?(self, value: target) }
    }

    private func adjust(increasing: Bool) {
        guard isEnabled else { return }
        if let compatibilitySwitch {
            compatibilitySwitch.commitUserChange(to: increasing)
            return
        }
        let target = scale.advanced(from: value, increasing: increasing)
        guard commit(target) else { return }
        delegate?.sliderDidSlide?(self, value: target)
        delegate?.sliderDidEndSliding?(self, value: target)
    }

    @objc private func compatibilitySwitchChanged(_ sender: BoneSwitch) {
        let on = sender.isOn
        refreshText()
        playTick()
        sendActions(for: .valueChanged)
        delegate?.sliderTapGesture?(self, on: on)
    }

    private func commit(_ target: CGFloat, animated: Bool = false) -> Bool {
        guard isEnabled, target != value else { return false }
        applyValue(target, animated: animated)
        playTick()
        sendActions(for: .valueChanged)
        return true
    }

    func playTick(at time: CFTimeInterval = CACurrentMediaTime()) {
        guard isEnabled, isHapticFeedbackEnabled else { return }
        feedback.play(in: self, at: time)
    }
}

extension BoneSlider {
    private var allowsMotion: Bool {
        window != nil && UIView.areAnimationsEnabled && !UIAccessibility.isReduceMotionEnabled
    }

    private func animateSlide(from fraction: CGFloat) {
        stopSlideAnimation()
        setNeedsLayout()
        let target = scale.fraction(of: value)
        guard fraction != target, allowsMotion else { return }
        slideAnimation = SlideAnimation(slider: self, from: fraction, to: target)
    }

    private func stopSlideAnimation() {
        guard let slideAnimation else { return }
        slideAnimation.invalidate()
        self.slideAnimation = nil
        setNeedsLayout()
    }

    /// 动画只推进显示位置，逐帧复用进度裁切和握把避让的布局。
    @MainActor private final class SlideAnimation: NSObject {
        private static let duration: CFTimeInterval = 0.18
        private weak var slider: BoneSlider?
        private let from: CGFloat
        private let to: CGFloat
        private let start = CACurrentMediaTime()
        private var displayLink: CADisplayLink?
        private(set) var fraction: CGFloat

        init(slider: BoneSlider, from: CGFloat, to: CGFloat) {
            self.slider = slider
            self.from = from
            self.to = to
            self.fraction = from
            super.init()
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            displayLink = link
            link.add(to: .main, forMode: .common)
        }

        func invalidate() {
            displayLink?.invalidate()
            displayLink = nil
        }

        @objc private func tick(_ link: CADisplayLink) {
            guard let slider, slider.slideAnimation === self else { invalidate(); return }
            let time = CGFloat(max(0, (link.targetTimestamp - start) / Self.duration))
            if time >= 1 || !slider.allowsMotion {
                slider.stopSlideAnimation()
            } else {
                let remaining = 1 - time
                fraction = from + (to - from) * (1 - remaining * remaining * remaining)
                slider.setNeedsLayout()
            }
            slider.layoutIfNeeded()
        }
    }
}
