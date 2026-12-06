import UIKit

/// 描述单元格在同组卡片中的位置。
public enum BoneCellPosition {
    /// 独立卡片，四角均为圆角。
    case single
    /// 组内首行，仅上方两角为圆角。
    case first
    /// 组内中间行，不显示圆角。
    case middle
    /// 组内末行，仅下方两角为圆角。
    case last
}

/// 单元格独立持有的外观配置，默认颜色随系统外观变化。
public struct BoneCellAppearance {
    /// 卡片材质，默认普通实色；降低透明度或高对比度时玻璃材质回退为普通背景。
    public var material: BoneCellMaterial

    /// 普通状态下的卡片背景色。
    public var backgroundColor: UIColor

    /// 选中或高亮状态下的卡片背景色。
    public var selectedBackgroundColor: UIColor

    /// 卡片圆角半径，负数和非有限值按零处理。
    public var cornerRadius: CGFloat

    /// 卡片相对单元格内容区域的外边距。
    public var edgeInsets: UIEdgeInsets

    /// 是否显示卡片底部分割线。
    public var showsSeparator: Bool

    /// 分割线颜色。
    public var separatorColor: UIColor

    /// 分割线距卡片物理左边缘的距离，默认 0；负数与非有限值按 0。
    public var separatorLeftInset: CGFloat

    /// 分割线距卡片物理右边缘的距离，默认 0；负数与非有限值按 0。
    public var separatorRightInset: CGFloat

    /// 决定哪些角需要圆角。
    public var position: BoneCellPosition

    /// 创建使用动态系统颜色、无外边距的默认外观。
    public init() {
        self.material = .plain
        self.backgroundColor = .secondarySystemGroupedBackground
        self.selectedBackgroundColor = .tertiarySystemFill
        self.cornerRadius = 0
        self.edgeInsets = .zero
        self.showsSeparator = false
        self.separatorColor = .separator
        self.separatorLeftInset = 0
        self.separatorRightInset = 0
        self.position = .single
    }

    /// 创建连续分组卡片；首行和中间行显示底部分割线。
    public static func groupedCard(
        position: BoneCellPosition,
        inset: CGFloat = 12,
        radius: CGFloat = 14
    ) -> Self {
        var appearance = Self()
        appearance.position = position
        appearance.edgeInsets = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
        appearance.cornerRadius = radius
        switch position {
        case .single, .last:
            appearance.showsSeparator = false
        case .first, .middle:
            appearance.showsSeparator = true
        }
        return appearance
    }

    /// 提供可安全用于布局的非负有限外边距。
    internal var layoutEdgeInsets: UIEdgeInsets {
        return UIEdgeInsets(
            top: self.finiteNonnegative(self.edgeInsets.top),
            left: self.finiteNonnegative(self.edgeInsets.left),
            bottom: self.finiteNonnegative(self.edgeInsets.bottom),
            right: self.finiteNonnegative(self.edgeInsets.right)
        )
    }

    /// 提供可安全用于图层的圆角半径。
    internal var layoutCornerRadius: CGFloat {
        return self.finiteNonnegative(self.cornerRadius)
    }

    internal var layoutSeparatorLeftInset: CGFloat {
        self.finiteNonnegative(self.separatorLeftInset)
    }

    internal var layoutSeparatorRightInset: CGFloat {
        self.finiteNonnegative(self.separatorRightInset)
    }

    private func finiteNonnegative(_ value: CGFloat) -> CGFloat {
        return value.isFinite ? max(0, value) : 0
    }
}
