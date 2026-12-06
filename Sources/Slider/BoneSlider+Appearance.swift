import UIKit

extension BoneSlider {
    /// 轨道、缓冲层、标记、滑块和文字的外观设置。
    public struct Appearance {
        /// 空闲轨道的背景色。
        public var trackColor: UIColor = .tertiarySystemFill
        /// 已完成轨道及加减图标的颜色。为 `nil` 时跟随控件的 `tintColor`。
        public var progressColor: UIColor?
        /// 缓冲进度的颜色，绘制在已完成轨道下方。
        public var bufferColor: UIColor = .systemFill
        /// 轨道标记点的颜色。
        public var markerColor: UIColor = .secondaryLabel
        /// 滑块和步进按钮的背景色。
        public var thumbColor: UIColor = .systemBackground
        /// 数值或自定义文本的颜色。
        public var textColor: UIColor = .label
        /// 显示文字的字体。为 `nil` 时使用支持动态字体的系统说明文字样式。
        public var valueFont: UIFont?
        /// 轨道高度，默认使用整个控件高度。显式高度会限制在控件内。
        public var trackHeight: CGFloat?
        /// 滑块宽度，默认使用圆形滑块，显示文字时按内容扩宽。
        public var thumbWidth: CGFloat?
        /// 滑块及步进按钮与控件边缘之间的间距。
        public var padding: CGFloat = 2

        /// 创建跟随系统外观、强调色和字体大小的默认样式。
        public init() {}
    }
}
