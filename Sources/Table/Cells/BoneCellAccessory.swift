import UIKit

/// 声明单元格右侧附件；窄宽度下附件可移到文字下方。
public enum BoneCellAccessory {
    /// 不显示附件。
    case none
    /// 使用系统符号显示进入提示。
    case disclosureIndicator
    /// 显示开关。
    case toggle(isOn: Bool)
    /// 显示可编辑文字输入框。
    case textField(text: String, placeholder: String?)
    /// 显示数值步进控件，配置时会修正无效数值及步长。
    case stepper(value: Double, range: ClosedRange<Double>, step: Double)
    /// 显示宿主提供的视图；视图应提供固有尺寸或自身尺寸约束。
    case custom(UIView)
}

/// 附件由用户操作产生的新值，不包含配置时的赋值。
public enum BoneCellAccessoryValue {
    /// 开关状态。
    case toggle(Bool)
    /// 输入框文字。
    case text(String)
    /// 步进控件数值。
    case number(Double)
}
