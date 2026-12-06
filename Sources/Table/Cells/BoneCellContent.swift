import UIKit

/// 描述通用单元格的文字和可选图片。
public struct BoneCellContent {
    /// 主要文字，支持多行显示。
    public var title: String

    /// 次要文字，为空时不占用布局空间。
    public var detail: String?

    /// 可选图片，为空时不保留图片位置。
    public var image: UIImage?

    /// 创建一份完整的单元格内容。
    public init(title: String, detail: String? = nil, image: UIImage? = nil) {
        self.title = title
        self.detail = detail
        self.image = image
    }
}
