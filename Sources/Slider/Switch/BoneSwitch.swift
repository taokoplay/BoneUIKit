import UIKit

/// 表示开关状态的 UIKit 控件。用户切换时发送一次 `.valueChanged`。
@MainActor public final class BoneSwitch: UIControl {
    /// 开关的颜色和尺寸设置。
    public struct Appearance {
        /// 关闭时的轨道颜色。
        public var trackColor: UIColor = .tertiarySystemFill
        /// 开启时的填充颜色。为 `nil` 时跟随控件的 `tintColor`。
        public var onColor: UIColor?
        /// 滑块背景色。
        public var thumbColor: UIColor = .systemBackground
        /// 轨道高度。为 `nil` 时使用控件高度。
        public var trackHeight: CGFloat?
        /// 滑块宽度。为 `nil` 时使用滑块高度。
        public var thumbWidth: CGFloat?
        /// 滑块与控件边缘的间距。
        public var padding: CGFloat = 2

        public init() {}
    }

    /// 当前状态。通过 `setOn(_:animated:)` 同步状态。
    public private(set) var isOn: Bool
    /// 轨道与滑块的实例外观。
    public var appearance = Appearance() {
        didSet { applyAppearance() }
    }
    /// 是否在用户切换时提供触感反馈。
    public var isHapticFeedbackEnabled = false {
        didSet { if !isHapticFeedbackEnabled { feedback.reset(in: self) } }
    }
    /// 是否接受用户操作。禁用时保留当前状态。
    public override var isEnabled: Bool {
        didSet {
            if !isEnabled { cancelInteraction() }
            updateEnabledAppearance()
        }
    }

    private let visuals = UIView()
    let track = UIView()
    let progress = UIView()
    let thumb = UIView()
    private var offX: CGFloat = 0
    private var onX: CGFloat = 0
    private var isRTL = false
    private var feedback = ControlSelectionFeedback()
    private(set) var isPressActive = false

    /// 创建指定初始状态的开关。
    public init(frame: CGRect = .zero, isOn: Bool = false) {
        self.isOn = isOn
        super.init(frame: frame)
        configure()
    }

    /// 从归档创建初始关闭的开关。
    public required init?(coder: NSCoder) {
        isOn = false
        super.init(coder: coder)
        configure()
    }

    /// 静默设置状态。启用减弱动态效果时立即更新。
    public func setOn(_ on: Bool, animated: Bool = false) {
        let shouldAnimate = animated && window != nil && UIView.areAnimationsEnabled && !UIAccessibility.isReduceMotionEnabled
        guard on != isOn || !shouldAnimate && progress.layer.animationKeys()?.isEmpty == false else { return }
        // 尺寸、方向或外观待更新时先计算最新端点。
        if layer.needsLayout() || visuals.frame != bounds { layoutIfNeeded() }
        isOn = on
        accessibilityValue = stateDescription
        if shouldAnimate {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.positionSwitch()
            }
        } else {
            thumb.layer.removeAllAnimations()
            progress.layer.removeAllAnimations()
            UIView.performWithoutAnimation { self.positionSwitch() }
        }
    }

    public override var intrinsicContentSize: CGSize { CGSize(width: 52, height: 32) }

    public override func layoutSubviews() {
        super.layoutSubviews()
        visuals.frame = bounds
        let width = visuals.bounds.width
        let height = visuals.bounds.height
        let trackHeight = length(appearance.trackHeight, fallback: height, limit: height)
        let padding = length(appearance.padding, fallback: 2, limit: min(width, height) / 2)
        let thumbHeight = max(0, height - 2 * padding)
        let thumbWidth = length(appearance.thumbWidth, fallback: thumbHeight, limit: max(0, width - 2 * padding))
        let edge = padding + thumbWidth / 2
        isRTL = effectiveUserInterfaceLayoutDirection == .rightToLeft
        offX = isRTL ? width - edge : edge
        onX = isRTL ? edge : width - edge
        track.frame = CGRect(x: 0, y: (height - trackHeight) / 2, width: width, height: trackHeight)
        track.layer.cornerRadius = trackHeight / 2
        thumb.bounds.size = CGSize(width: thumbWidth, height: thumbHeight)
        thumb.center.y = height / 2
        thumb.layer.cornerRadius = min(thumbWidth, thumbHeight) / 2
        positionSwitch()
    }

    public override func tintColorDidChange() {
        super.tintColorDidChange()
        progress.backgroundColor = appearance.onColor ?? tintColor
    }

    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        setNeedsLayout()
    }

    public override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        beginInteraction(at: touch.location(in: self))
    }

    public override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool { isPressActive }

    public override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        finishInteraction(at: touch?.location(in: self))
    }

    public override func cancelTracking(with event: UIEvent?) {
        super.cancelTracking(with: event)
        cancelInteraction()
    }

    public override func accessibilityActivate() -> Bool { commitUserChange(to: !isOn) }

    static var switchTrait: UIAccessibilityTraits {
        if #available(iOS 17.0, *) { return .toggleButton }
        return .button
    }

    var stateDescription: String { isOn ? "开" : "关" }

    func beginInteraction(at point: CGPoint) -> Bool {
        guard isEnabled, !isPressActive, !bounds.isEmpty, bounds.contains(point) else { return false }
        isPressActive = true
        return true
    }

    func finishInteraction(at point: CGPoint?) {
        guard isPressActive else { return }
        isPressActive = false
        if let point, bounds.contains(point) { commitUserChange(to: !isOn) }
    }

    func cancelInteraction() { isPressActive = false }

    @discardableResult
    func commitUserChange(to on: Bool) -> Bool {
        guard isEnabled, isOn != on else { return false }
        setOn(on, animated: true)
        if isHapticFeedbackEnabled { feedback.play(in: self) }
        sendActions(for: .valueChanged)
        return true
    }

    private func configure() {
        visuals.isUserInteractionEnabled = false
        visuals.accessibilityElementsHidden = true
        track.clipsToBounds = true
        addSubview(visuals)
        visuals.addSubview(track)
        track.addSubview(progress)
        visuals.addSubview(thumb)
        isAccessibilityElement = true
        accessibilityTraits.insert(Self.switchTrait)
        accessibilityValue = stateDescription
        updateEnabledAppearance()
        applyAppearance()
    }

    private func applyAppearance() {
        track.backgroundColor = appearance.trackColor
        progress.backgroundColor = appearance.onColor ?? tintColor
        thumb.backgroundColor = appearance.thumbColor
        setNeedsLayout()
    }

    private func updateEnabledAppearance() {
        visuals.alpha = isEnabled ? 1 : 0.45
        if isEnabled { accessibilityTraits.remove(.notEnabled) }
        else { accessibilityTraits.insert(.notEnabled) }
    }

    private func positionSwitch() {
        let x = isOn ? onX : offX
        if thumb.center.x != x { thumb.center.x = x }
        let width = track.bounds.width
        let fill = CGRect(x: isRTL && !isOn ? width : 0, y: 0, width: isOn ? width : 0, height: track.bounds.height)
        if progress.frame != fill { progress.frame = fill }
    }

    private func length(_ proposed: CGFloat?, fallback: CGFloat, limit: CGFloat) -> CGFloat {
        let value = proposed.flatMap { $0.isFinite ? $0 : nil } ?? fallback
        return min(max(0, value), limit)
    }
}
