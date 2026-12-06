import UIKit

/// 只在转场时挂载。外层裁剪可见区，内层沿用同一张 UIImage 展示完整内容。
@MainActor
final class BoneZoomTransition: UIView {
    let imageView = UIImageView()
    private var startGeometry: BoneZoomSourceGeometry?

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        imageView.contentMode = .scaleToFill
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { nil }

    func begin(image: UIImage?, at geometry: BoneZoomSourceGeometry) {
        imageView.image = image
        startGeometry = geometry
        apply(geometry)
    }

    func apply(_ geometry: BoneZoomSourceGeometry) {
        frame = geometry.visibleFrame
        imageView.frame = geometry.contentFrame.offsetBy(dx: -geometry.visibleFrame.minX, dy: -geometry.visibleFrame.minY)
    }

    /// 进入动画被关闭打断时，从屏幕上的实际裁剪位置反向收起。
    func displayedGeometry() -> BoneZoomSourceGeometry? {
        guard superview != nil else { return nil }
        guard let visible = layer.presentation()?.frame, let image = imageView.layer.presentation()?.frame else {
            return startGeometry
        }
        let geometry = BoneZoomSourceGeometry(contentFrame: image.offsetBy(dx: visible.minX, dy: visible.minY),
                                              visibleFrame: visible)
        return geometry.isVisible ? geometry : startGeometry
    }

    func clear() {
        removeFromSuperview()
        imageView.image = nil
        startGeometry = nil
    }
}
