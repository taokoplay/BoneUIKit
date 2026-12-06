import UIKit

/// 为自定义表格单元格提供可自动测高的卡片内容区域。
@MainActor
open class BoneCardContainerCell: UITableViewCell {
    /// 子类应将内容及完整的上下左右约束添加到此视图。
    public let cardContentView: UIView

    /// 当前卡片外观；赋值后立即更新背景、圆角、间距和分割线。
    public var cardAppearance = BoneCellAppearance() {
        didSet {
            self.cardView.appearance = self.cardAppearance
            self.setNeedsLayout()
        }
    }

    private let cardView: BoneCellCardView

    public override init(style: UITableViewCell.CellStyle = .default, reuseIdentifier: String? = nil) {
        let cardView = BoneCellCardView(frame: .zero)
        self.cardView = cardView
        self.cardContentView = cardView
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.setUpCard()
    }

    public required init?(coder: NSCoder) {
        let cardView = BoneCellCardView(frame: .zero)
        self.cardView = cardView
        self.cardContentView = cardView
        super.init(coder: coder)
        self.setUpCard()
    }

    open override func setSelected(_ selected: Bool, animated: Bool) {
        super.setSelected(selected, animated: animated)
        self.cardView.isEmphasized = self.isSelected || self.isHighlighted
    }

    open override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)
        self.cardView.isEmphasized = self.isSelected || self.isHighlighted
    }

    /// 恢复基础可见状态和默认外观，子类仍需清理自己的内容。
    open override func prepareForReuse() {
        super.prepareForReuse()
        self.setSelected(false, animated: false)
        self.setHighlighted(false, animated: false)
        self.isHidden = false
        self.alpha = 1
        self.transform = .identity
        self.contentView.isHidden = false
        self.contentView.alpha = 1
        self.cardContentView.isHidden = false
        self.cardContentView.alpha = 1
        self.cardContentView.transform = .identity
        self.cardAppearance = BoneCellAppearance()
    }

    private func setUpCard() {
        self.backgroundColor = .clear
        self.contentView.backgroundColor = .clear
        self.selectionStyle = .none
        self.cardView.install(in: self.contentView)
        self.cardView.appearance = self.cardAppearance
    }
}
