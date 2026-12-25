import UIKit

extension BoneSlider {
    /// 滑动模式下的呈现方式。
    public enum SlideStyle {
        /// 圆形或胶囊滑块和进度轨道。
        case standard
        /// 内嵌标题与数值，填充经过文字时反色，握把靠近文字时分为两点。
        case inlineFill
    }

    /// 步进器底板和按钮支持的材质。
    public enum StepperMaterial: Equatable, Sendable {
        case solid
        /// iOS 26 及以上使用系统液态玻璃，降低透明度时回退实色。
        case liquidGlass
    }

    /// 轨道、缓冲层、标记、滑块和文字的外观设置。
    public struct Appearance {
        /// 仅作用于 `.slide` 模式，默认使用圆形或胶囊滑块。
        public var slideStyle: SlideStyle = .standard
        /// 动感样式（`.inlineFill`）握把的颜色。为 `nil` 时与文字一样在轨道和填充上自动反色。
        public var inlineFillGripColor: UIColor?
        /// 动感样式（`.inlineFill`）已完成填充相对轨道四周的内缩距离，默认 0。填充圆角随内缩同步减小。
        public var inlineFillProgressInset: CGFloat = 0
        /// 空闲轨道的背景色。
        public var trackColor: UIColor = .tertiarySystemFill
        /// 已完成轨道及加减图标的颜色。为 `nil` 时跟随控件的 `tintColor`。
        public var progressColor: UIColor?
        /// 缓冲进度的颜色，绘制在已完成轨道下方。
        public var bufferColor: UIColor = .systemFill
        /// 轨道标记点的颜色。
        public var markerColor: UIColor = .secondaryLabel
        /// 标准滑块和步进按钮的背景色，也可作为按钮玻璃的着色。
        public var thumbColor: UIColor = .systemBackground
        /// 数值或自定义文本的颜色。
        public var textColor: UIColor = .label
        /// 显示文字的字体。为 `nil` 时，步进器使用系统标题字体，动感样式按轨道高度与动态字体设置缩放，其余使用系统说明文字字体。
        public var valueFont: UIFont?
        /// 轨道高度。步进器默认 40 点，滑动器默认使用控件高度，均限制在控件内。
        public var trackHeight: CGFloat?
        /// 标准滑块的宽度。填充样式下表示握把的命中宽度。
        public var thumbWidth: CGFloat?
        /// 滑块及步进按钮与控件边缘之间的间距。
        public var padding: CGFloat = 2

        /// 步进器的圆角半径。`nil` 时采用胶囊圆角，两侧按钮随轨道圆角调整。
        public var stepperCornerRadius: CGFloat?
        /// 步进器外框描边的宽度。0 表示关闭描边。液态玻璃的边缘高光由系统材质绘制。
        public var stepperBorderWidth: CGFloat = 0
        /// 步进器底板的材质，默认使用实色。
        public var stepperMaterial: StepperMaterial = .solid
        /// 两侧加减按钮的材质，默认使用实色。
        public var stepperButtonMaterial: StepperMaterial = .solid

        /// 创建跟随系统外观、强调色和字体大小的默认样式。
        public init() {}
    }
}
