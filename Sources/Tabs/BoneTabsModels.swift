import UIKit

extension BoneTabsView {
    /// 标签的排列方式和选中标记。
    public enum Style: CaseIterable {
        /// 各项等宽，选中背景在分段轨道内移动。
        case segmented
        /// 各项等宽，在选中项下方显示短线。
        case underline
        /// 按内容宽度排列，可水平滚动，选中项带下划线。
        case scrollingUnderline
        /// 独立的胶囊按钮按内容宽度排列，可水平滚动。
        case capsule

        var usesContentWidths: Bool { self == .scrollingUnderline || self == .capsule }
    }

    /// 以稳定标识区分的标签。标题或装饰变化时，沿用同一标识可保留按钮和选择状态。
    public struct Item: Identifiable, Equatable {
        /// 在当前列表内唯一的业务标识，同时用作按钮的辅助功能标识符。
        public let id: String
        /// 纯文本标题，用作默认显示内容和 VoiceOver 朗读名称。
        public let title: String
        /// 常态富文本，可包含附件。缺少字体或颜色的区间使用控件外观。
        public let attributedTitle: NSAttributedString?
        /// 选中时的富文本。为空时沿用常态内容，并按选中态补全颜色。
        public let selectedAttributedTitle: NSAttributedString?
        /// 位于标题语义起始端的图标。模板图像沿用对应状态的文字颜色。
        public let image: UIImage?
        /// 可选的朗读名称。未指定时使用纯文本标题，不朗读装饰附件。
        public let accessibilityLabel: String?

        /// 创建一个标签，保存传入富文本的不可变副本。
        /// - Parameters:
        ///   - id: 在同一控件内唯一且跨更新稳定的标识。
        ///   - title: 纯文本标题，也用作辅助功能名称的默认值。
        ///   - attributedTitle: 可选的常态富文本，字体按动态字体类别缩放。
        ///   - selectedAttributedTitle: 可选的选中态富文本。
        ///   - image: 可选的装饰图标，按比例显示在标题前方。
        ///   - accessibilityLabel: 可选的本地化朗读名称，例如包含图标表达的业务含义。
        public init(id: String, title: String, attributedTitle: NSAttributedString? = nil,
                    selectedAttributedTitle: NSAttributedString? = nil, image: UIImage? = nil,
                    accessibilityLabel: String? = nil) {
            self.id = id
            self.title = title
            self.attributedTitle = attributedTitle.map(NSAttributedString.init(attributedString:))
            self.selectedAttributedTitle = selectedAttributedTitle.map(NSAttributedString.init(attributedString:))
            self.image = image
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// 单个控件的字体、语义颜色和尺寸。可直接修改 `tabs.appearance` 的成员。
    public struct Appearance {
        /// 标题的基准字体，默认 16 点半粗体，随系统动态字体设置缩放。
        public var font: UIFont = .systemFont(ofSize: 16, weight: .semibold)
        /// 未选中标题和模板图标的颜色。
        public var textColor: UIColor = .secondaryLabel
        /// 选中标题和模板图标的颜色。
        public var selectedTextColor: UIColor = .label
        /// 两种下划线样式的选中线颜色。
        public var underlineColor: UIColor = .systemBlue
        /// 分段和胶囊样式的选中项背景色。
        public var selectedBackgroundColor: UIColor = .systemBlue.withAlphaComponent(0.18)
        /// 分段样式的轨道背景色。
        public var segmentedBackgroundColor: UIColor = .tertiarySystemFill
        /// 胶囊样式的未选中项背景色。
        public var capsuleBackgroundColor: UIColor = .quaternarySystemFill
        /// 胶囊未选中时的描边颜色。
        public var capsuleBorderColor: UIColor = .separator
        /// 胶囊未选中时的描边宽度，零表示隐藏。
        public var capsuleBorderWidth: CGFloat = 0
        /// 分段轨道或胶囊的圆角半径。为空时分段使用 8 点，胶囊使用按钮高度的一半。
        public var cornerRadius: CGFloat?
        /// 选中线宽度，上限为选中按钮宽度。
        public var underlineWidth: CGFloat = 20
        /// 选中线高度，上限为按钮高度。
        public var underlineHeight: CGFloat = 3
        /// 按钮内容两侧的留白；内容宽度样式把它计入按钮宽度。
        public var horizontalInset: CGFloat = 10
        /// 胶囊上下两侧的留白，固定高度较小时自动收窄。
        public var verticalInset: CGFloat = 0

        /// 以系统语义颜色和可缩放字体创建外观。
        public init() {}
    }
}

// 限制输入的单个长度，使极端间距经累加后仍可安全写入 Core Animation 的坐标。
func tabLength(_ value: CGFloat) -> CGFloat {
    value.isFinite ? min(max(value, 0), CGFloat(Int32.max)) : 0
}

@MainActor
func tabFont(_ base: UIFont, traits: UITraitCollection) -> UIFont {
    // 系统定号字体的描述符也含有 textStyle 键，只有真正的文本样式才由首选字体提供字号。
    let styles: [UIFont.TextStyle] = [.largeTitle, .title1, .title2, .title3, .headline, .subheadline,
                                      .body, .callout, .footnote, .caption1, .caption2]
    if let name = base.fontDescriptor.object(forKey: .textStyle) as? String,
       let style = styles.first(where: { $0.rawValue == name }) {
        return base.withSize(UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).pointSize)
    }
    let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: base.pointSize, compatibleWith: traits)
    return base.withSize(size)
}
