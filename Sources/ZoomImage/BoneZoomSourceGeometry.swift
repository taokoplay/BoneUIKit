// 来源几何与裁剪转场提取自 ParsingBook 的 BoneZoom（俞旭涛，2017）。
import UIKit

/// 同一容器坐标系内图片的完整布局区域和裁剪后的实际可见区域，单位为点。
public struct BoneZoomSourceGeometry: Equatable {
    /// 图片的完整布局区域，可能延伸至来源视图或容器外部。
    public let contentFrame: CGRect
    /// 可见区域与完整区域的交集。完全不可见时为 CGRect.null。
    public let visibleFrame: CGRect

    /// 创建来源几何。展示时请传入所选承载视图 bounds 坐标系内的矩形。
    /// - Parameters:
    ///   - contentFrame: 图片在被祖先裁剪之前的完整区域。
    ///   - visibleFrame: 当前实际可见的区域。
    public init(contentFrame: CGRect, visibleFrame: CGRect) {
        self.contentFrame = contentFrame.standardized
        let intersection = self.contentFrame.intersection(visibleFrame.standardized)
        self.visibleFrame = intersection.isZoomRect ? intersection : .null
    }

    var isVisible: Bool { contentFrame.isZoomRect && visibleFrame.isZoomRect }
}

extension CGRect {
    fileprivate var isZoomRect: Bool {
        !isNull && !isInfinite && minX.isFinite && minY.isFinite && width.isFinite && height.isFinite
            && width > 0 && height > 0
    }
}

extension UIView {
    /// 将局部图片矩形换算到指定容器，并与各级裁剪祖先、窗口和承载区域相交。
    /// - Parameters:
    ///   - contentRect: 图片在当前视图 bounds 坐标系内的完整区域。
    ///   - containerView: 与当前视图处于同一视图树的承载视图。
    /// - Returns: 完整及可见区域。视图树不同、区域无效或完全不可见时返回 nil。
    public func boneZoomSourceGeometry(for contentRect: CGRect, in containerView: UIView) -> BoneZoomSourceGeometry? {
        guard contentRect.standardized.isZoomRect, sharesZoomHierarchy(with: containerView) else { return nil }
        let content = convert(contentRect.standardized, to: containerView)
        var visible = content.intersection(containerView.bounds)
        var ancestor: UIView? = self
        while let view = ancestor, visible.isZoomRect {
            if view.clipsToBounds || view is UIWindow {
                visible = visible.intersection(view.convert(view.bounds, to: containerView))
            }
            ancestor = view.superview
        }
        let geometry = BoneZoomSourceGeometry(contentFrame: content, visibleFrame: visible)
        return geometry.isVisible ? geometry : nil
    }

    func sharesZoomHierarchy(with other: UIView) -> Bool {
        if let window { return window === other.window }
        var a: UIView = self
        var b: UIView = other
        while let next = a.superview { a = next }
        while let next = b.superview { b = next }
        return a === b
    }
}

extension UIImageView {
    /// 按来源图片的显示模式计算完整区域，再应用嵌套滚动视图等祖先的裁剪。
    /// - Parameter containerView: 与图片视图位于同一视图树的预览容器。
    /// - Returns: 容器坐标系内的完整及可见区域。完全不可见时返回 nil。
    public func boneZoomSourceGeometry(in containerView: UIView) -> BoneZoomSourceGeometry? {
        boneZoomSourceGeometry(for: zoomImageRect, in: containerView)
    }

    private var zoomImageRect: CGRect {
        guard var size = image?.size, size.width > 0, size.height > 0 else { return bounds }
        var xAlignment: CGFloat = 0.5
        var yAlignment: CGFloat = 0.5
        switch contentMode {
        case .scaleAspectFit, .scaleAspectFill:
            let sx = bounds.width / size.width
            let sy = bounds.height / size.height
            let scale = contentMode == .scaleAspectFit ? min(sx, sy) : max(sx, sy)
            size = CGSize(width: size.width * scale, height: size.height * scale)
        case .top: yAlignment = 0
        case .bottom: yAlignment = 1
        case .left: xAlignment = 0
        case .right: xAlignment = 1
        case .topLeft: xAlignment = 0; yAlignment = 0
        case .topRight: xAlignment = 1; yAlignment = 0
        case .bottomLeft: xAlignment = 0; yAlignment = 1
        case .bottomRight: xAlignment = 1; yAlignment = 1
        case .center: break
        default: return bounds
        }
        return CGRect(x: bounds.minX + (bounds.width - size.width) * xAlignment,
                      y: bounds.minY + (bounds.height - size.height) * yAlignment,
                      width: size.width, height: size.height)
    }
}
