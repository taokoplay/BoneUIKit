// 图片预览与交互转场提取自 ParsingBook 的 BoneZoom（俞旭涛，2017）。
// Copyright © 2017年 鱼骨头. All rights reserved.
import UIKit

/// 附着在显式宿主中的单次图片预览。请在主线程展示、替换图片和关闭。
@MainActor
public final class BoneZoom: UIView {
    enum Phase { case presenting, shown, dragging, dismissing, finished }
    private(set) var phase: Phase = .presenting
    let viewport: BoneZoomViewport
    let backdrop = UIView()
    let closeButton = UIButton(type: .system)
    let transition = BoneZoomTransition()
    private let configuration: BoneZoomConfiguration
    private let source: BoneZoomSource
    private weak var presenter: UIViewController?
    private var onLongPress: ((BoneZoomActionContext) -> Void)?
    private lazy var gestures = BoneZoomGestures(owner: self)
    private var animator: UIViewPropertyAnimator?
    private var generation = 0
    private var hasHadWindow = false

    /// 在控制器或其指定容器中展示图片。宿主可以忽略返回值，也可以保留它以替换高清图或关闭。
    /// - Parameters:
    ///   - image: 立即展示的预览图片。
    ///   - presenter: 显式指定的控制器，也是长按操作的呈现者。
    ///   - sourceGeometry: 完整和可见区域，位于 containerView（默认 presenter.view）的 bounds 坐标系。优先于自动测量。
    ///   - sourceView: 来源缩略图。组件临时隐藏它，在结束或单元格换图时还原原有可见性。
    ///   - containerView: 承载预览的视图，留空时使用 presenter.view。
    ///   - configuration: 仅应用于本次预览的外观和交互配置。
    ///   - onLongPress: 长按开始时在主线程调用，参数包含当前图片、控制器、容器及触点锚区。
    /// - Returns: 本次预览的实例，关闭后不可再次展示。
    @discardableResult
    public static func present(
        image: UIImage, from presenter: UIViewController,
        sourceGeometry: BoneZoomSourceGeometry? = nil, sourceView: UIImageView? = nil,
        containerView: UIView? = nil, configuration: BoneZoomConfiguration = .init(),
        onLongPress: ((BoneZoomActionContext) -> Void)? = nil
    ) -> BoneZoom {
        let container: UIView = containerView ?? presenter.view
        let zoom = BoneZoom(image: image, presenter: presenter, container: container, sourceGeometry: sourceGeometry,
                            sourceView: sourceView, configuration: configuration, onLongPress: onLongPress)
        container.addSubview(zoom)
        zoom.setNeedsLayout()
        zoom.layoutIfNeeded()
        zoom.presentPreview()
        return zoom
    }

    private init(image: UIImage, presenter: UIViewController, container: UIView,
                 sourceGeometry: BoneZoomSourceGeometry?, sourceView: UIImageView?,
                 configuration: BoneZoomConfiguration, onLongPress: ((BoneZoomActionContext) -> Void)?) {
        self.presenter = presenter
        self.configuration = configuration
        self.onLongPress = onLongPress
        source = BoneZoomSource(view: sourceView, provided: sourceGeometry, container: container)
        viewport = BoneZoomViewport(image: image, configuration: configuration)
        super.init(frame: container.bounds)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        clipsToBounds = true
        accessibilityViewIsModal = true
        backdrop.backgroundColor = configuration.backgroundColor
        backdrop.isUserInteractionEnabled = false
        addSubview(backdrop)
        addSubview(viewport)
        viewport.imageView.isAccessibilityElement = true
        viewport.imageView.accessibilityTraits = .image
        viewport.imageView.accessibilityLabel = sourceView?.accessibilityLabel ?? "图片"
        closeButton.tintColor = configuration.closeButtonTintColor
        closeButton.isAccessibilityElement = true
        closeButton.accessibilityTraits.insert(.button)
        closeButton.accessibilityLabel = configuration.closeAccessibilityLabel
        closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeButton.setPreferredSymbolConfiguration(.init(pointSize: 28), forImageIn: .normal)
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        addSubview(closeButton)
        gestures.install(handlesLongPress: onLongPress != nil)
    }

    /// 请使用 present 方法并传入明确的宿主创建预览。
    /// - Parameter coder: 界面归档解码器。
    @available(*, unavailable)
    public required init?(coder: NSCoder) { nil }

    /// 就地替换为宿主已解码的图片，保持缩放比例、滚动偏移和逻辑画布不变。
    /// 新图宽高比不同时会在原画布内等比适配。自开始关闭起忽略后续结果。
    /// - Parameter image: 宿主已经完成解码的图片。
    public func replacePreviewImage(_ image: UIImage) {
        guard phase != .dismissing, phase != .finished else { return }
        viewport.imageView.image = image
        if transition.superview != nil { transition.imageView.image = image }
    }

    /// 关闭本次预览并归还来源视图的可见性。可在进入动画或拖动期间调用，也可重复调用。
    public func dismiss() {
        guard phase != .dismissing, phase != .finished else { return }
        phase = .dismissing
        onLongPress = nil
        guard animates, let container = superview else { finishDismissal(); return }

        let start = transition.displayedGeometry() ?? viewport.imageView.boneZoomSourceGeometry(in: self)
        let target = source.geometry(in: self, container: container)
        let backgroundAlpha = backdrop.layer.presentation().map { CGFloat($0.opacity) } ?? backdrop.alpha
        stopAnimation()
        backdrop.alpha = backgroundAlpha
        if let start, let target {
            stageTransition(at: start)
            animate(damping: 1, changes: { [weak self] in
                self?.transition.apply(target)
                self?.backdrop.alpha = 0
                self?.closeButton.alpha = 0
            }, completion: { [weak self] in self?.finishDismissal() })
        } else {
            transition.clear()
            viewport.imageView.isHidden = false
            animate(damping: 1, changes: { [weak self] in
                self?.viewport.alpha = 0
                self?.backdrop.alpha = 0
                self?.closeButton.alpha = 0
            }, completion: { [weak self] in self?.finishDismissal() })
        }
    }

    /// 执行辅助功能的退出手势。
    /// - Returns: 当前预览可以响应退出时返回 true。
    public override func accessibilityPerformEscape() -> Bool {
        guard phase != .finished else { return false }
        dismiss()
        return true
    }

    /// 根据宿主尺寸重新适配画布，保留当前缩放焦点。
    public override func layoutSubviews() {
        super.layoutSubviews()
        guard phase != .finished else { return }
        let resized = viewport.bounds.size != bounds.size
        viewport.fit(to: bounds.size)
        let viewportCenter = CGPoint(x: bounds.midX, y: bounds.midY)
        if viewport.center != viewportCenter { viewport.center = viewportCenter }
        if backdrop.frame != bounds { backdrop.frame = bounds }
        let safe = bounds.inset(by: safeAreaInsets)
        let side: CGFloat = 44
        let x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? safe.minX + 8 : safe.maxX - 8 - side
        let closeFrame = CGRect(x: x, y: safe.minY + 4, width: side, height: side)
        if closeButton.frame != closeFrame { closeButton.frame = closeFrame }
        if resized, phase == .presenting, animator != nil { completeEntrance() }
    }

    /// 宿主直接移除预览时同步结束会话并恢复缩略图。
    /// - Parameter newSuperview: 新父视图，移除时为 nil。
    public override func willMove(toSuperview newSuperview: UIView?) {
        if newSuperview == nil { endSession() }
        super.willMove(toSuperview: newSuperview)
    }

    /// 宿主层级离开窗口时清理预览及其图片。
    public override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            hasHadWindow = true
        } else if hasHadWindow, phase != .finished {
            endSession()
            // UIKit 正在遍历宿主树，待本次遍历完成后再移除已失效的空视图。
            DispatchQueue.main.async { [weak self] in self?.removeFromSuperview() }
        }
    }

    private var reducesMotion: Bool { configuration.reducesMotion ?? UIAccessibility.isReduceMotionEnabled }
    var animates: Bool { !reducesMotion && configuration.animationDuration > 0 && UIView.areAnimationsEnabled && window != nil }

    private func presentPreview() {
        guard phase == .presenting, animates, let container = superview else { completeEntrance(); return }
        backdrop.alpha = 0
        if let start = source.geometry(in: self, container: container),
           let target = viewport.imageView.boneZoomSourceGeometry(in: self) {
            stageTransition(at: start)
            animate(damping: 0.88, changes: { [weak self] in
                self?.transition.apply(target)
                self?.backdrop.alpha = 1
            }, completion: { [weak self] in self?.completeEntrance() })
        } else {
            viewport.alpha = 0
            animate(damping: 1, changes: { [weak self] in
                self?.viewport.alpha = 1
                self?.backdrop.alpha = 1
            }, completion: { [weak self] in self?.completeEntrance() })
        }
    }

    private func stageTransition(at geometry: BoneZoomSourceGeometry) {
        transition.begin(image: viewport.imageView.image, at: geometry)
        insertSubview(transition, belowSubview: closeButton)
        viewport.imageView.isHidden = true
    }

    func completeEntrance() {
        guard phase == .presenting else { return }
        stopAnimation()
        transition.clear()
        viewport.imageView.isHidden = false
        viewport.alpha = 1
        backdrop.alpha = 1
        phase = .shown
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .screenChanged, argument: closeButton) }
    }

    private func finishDismissal() {
        endSession()
        removeFromSuperview()
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .screenChanged, argument: nil) }
    }

    private func endSession() {
        guard phase != .finished else { return }
        phase = .finished
        stopAnimation()
        transition.clear()
        viewport.imageView.image = nil
        viewport.zoomWillBegin = nil
        viewport.delegate = nil
        onLongPress = nil
        source.release()
        isHidden = true
        isUserInteractionEnabled = false
    }

    private func stopAnimation() {
        generation += 1
        animator?.stopAnimation(true)
        animator = nil
    }

    private func animate(damping: CGFloat, changes: @escaping () -> Void, completion: @escaping () -> Void = {}) {
        guard animates else { changes(); completion(); return }
        let token = generation
        let animation = UIViewPropertyAnimator(duration: configuration.animationDuration, dampingRatio: damping, animations: changes)
        animation.addCompletion { [weak self] _ in
            guard let self, self.generation == token else { return }
            self.animator = nil
            completion()
        }
        animator = animation
        animation.startAnimation()
    }

    @objc private func closeTapped() { dismiss() }

    func longPressed(at point: CGPoint) {
        guard phase == .shown, let onLongPress, let image = viewport.imageView.image,
              let presenter, let containerView = superview else { return }
        let anchor = convert(point, to: containerView)
        onLongPress(BoneZoomActionContext(image: image, presenter: presenter, containerView: containerView,
                                          anchorRect: CGRect(origin: anchor, size: CGSize(width: 1, height: 1))))
    }

    func beginDrag() {
        completeEntrance()
        guard phase == .shown else { return }
        stopAnimation()
        phase = .dragging
        viewport.transform = .identity
        viewport.bounces = false
        viewport.setContentOffset(CGPoint(x: viewport.contentOffset.x, y: -viewport.adjustedContentInset.top), animated: false)
    }

    func updateDrag(_ delta: CGPoint) {
        guard phase == .dragging else { return }
        let progress = min(max(0, delta.y / configuration.verticalDismissDistance), 1)
        if !reducesMotion {
            let scale = 1 - 0.18 * progress
            viewport.transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: delta.x, ty: delta.y)
        }
        backdrop.alpha = 1 - 0.72 * progress
    }

    func endDrag(_ delta: CGPoint, velocity: CGPoint) {
        guard phase == .dragging else { return }
        if delta.y >= configuration.verticalDismissDistance || (velocity.y > 900 && delta.y > 28) {
            dismiss()
        } else {
            cancelDrag()
        }
    }

    func cancelDrag(animated: Bool = true) {
        guard phase == .dragging else { return }
        phase = .shown
        viewport.bounces = true
        let reset = { [weak self] in
            self?.viewport.transform = .identity
            self?.backdrop.alpha = 1
        }
        if animated { animate(damping: 0.86, changes: reset) } else { reset() }
    }
}
