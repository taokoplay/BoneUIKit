/// 通用 Cell 的卡片材质；普通材质保持现有实色外观。
public enum BoneCellMaterial: String, CaseIterable, Sendable {
    /// 使用 backgroundColor 和 selectedBackgroundColor 绘制实色背景。
    case plain
    /// 使用系统模糊玻璃材质。
    case glass
    /// iOS 26 起使用原生液态玻璃；旧系统回退为玻璃材质。
    case liquidGlass
}
