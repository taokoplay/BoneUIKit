import UIKit

/// 单次图片预览的外观、缩放及转场配置。
public struct BoneZoomConfiguration {
    /// 预览背景色。拖动时组件仅调整背景视图的透明度。
    public let backgroundColor: UIColor
    /// 关闭按钮的着色。
    public let closeButtonTintColor: UIColor
    /// 关闭按钮供辅助功能朗读的名称。
    public let closeAccessibilityLabel: String
    /// 相对于初始等比适配画布的最大缩放倍数，最小为 1。
    public let maximumZoomScale: CGFloat
    /// 进入、退出与取消拖动的动画时长，单位为秒。
    public let animationDuration: TimeInterval
    /// 完成下拉关闭需要的距离，单位为点。
    public let verticalDismissDistance: CGFloat
    /// 减少动态效果的实例级设置，nil 表示跟随系统。
    public let reducesMotion: Bool?

    /// 创建预览配置。
    /// - Parameters:
    ///   - backgroundColor: 预览背景色，默认为黑色。
    ///   - closeButtonTintColor: 关闭按钮着色，默认为白色。
    ///   - closeAccessibilityLabel: 关闭按钮的辅助功能名称，可传入宿主的本地化文本。
    ///   - maximumZoomScale: 最大放大倍数，默认为 3。
    ///   - animationDuration: 动画时长，传 0 可立即完成转场。
    ///   - verticalDismissDistance: 下拉关闭的距离阈值，默认为 180 点。
    ///   - reducesMotion: true 表示立即完成转场并省略拖动缩放，false 表示使用常规动画，nil 使用系统设置。
    public init(
        backgroundColor: UIColor = .black,
        closeButtonTintColor: UIColor = .white,
        closeAccessibilityLabel: String = "关闭图片预览",
        maximumZoomScale: CGFloat = 3,
        animationDuration: TimeInterval = 0.3,
        verticalDismissDistance: CGFloat = 180,
        reducesMotion: Bool? = nil
    ) {
        self.backgroundColor = backgroundColor
        self.closeButtonTintColor = closeButtonTintColor
        self.closeAccessibilityLabel = closeAccessibilityLabel
        self.maximumZoomScale = maximumZoomScale.isFinite ? max(1, maximumZoomScale) : 3
        self.animationDuration = animationDuration.isFinite ? max(0, animationDuration) : 0.3
        self.verticalDismissDistance = verticalDismissDistance.isFinite ? max(1, verticalDismissDistance) : 180
        self.reducesMotion = reducesMotion
    }
}

/// 长按预览时交给宿主的操作上下文，可直接用于系统分享面板或宿主自己的菜单。
@MainActor
public struct BoneZoomActionContext {
    /// 当前显示的图片，包含已完成的高清替换。
    public let image: UIImage
    /// 调用展示方法时指定的控制器，可用于呈现宿主界面。
    public let presenter: UIViewController
    /// 本次预览的承载视图，也是弹出界面定位时的来源视图。
    public let containerView: UIView
    /// 长按位置对应的一点大小矩形，位于 containerView 的 bounds 坐标系。
    public let anchorRect: CGRect
}
