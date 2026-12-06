import UIKit

/// 支持多行内容和自动尺寸的通用网格单元格。
@MainActor
open class BoneCollectionCell: UICollectionViewCell {
    /// 显示主要文字、次要文字和可选图片。
    public let textContentView = BoneTextContentView(frame: .zero)

    /// 承载内容的卡片区域，便于宿主扩展布局。
    public let cardContentView: UIView

    /// 卡片背景、圆角、外边距及分割线配置。
    public var cardAppearance = BoneCellAppearance() {
        didSet {
            self.cardView.appearance = self.cardAppearance
            self.setNeedsLayout()
        }
    }

    open override var isSelected: Bool {
        didSet {
            self.updateSelectionAppearance()
        }
    }

    open override var isHighlighted: Bool {
        didSet {
            self.updateSelectionAppearance()
        }
    }

    private let cardView: BoneCellCardView
    private var contentLeadingConstraint: NSLayoutConstraint?
    private var contentTrailingConstraint: NSLayoutConstraint?

    public override init(frame: CGRect) {
        let cardView = BoneCellCardView(frame: .zero)
        self.cardView = cardView
        self.cardContentView = cardView
        super.init(frame: frame)
        self.setUpContent()
    }

    public required init?(coder: NSCoder) {
        let cardView = BoneCellCardView(frame: .zero)
        self.cardView = cardView
        self.cardContentView = cardView
        super.init(coder: coder)
        self.setUpContent()
    }

    /// 完整替换内容，保留宿主配置的外观和当前选中状态。
    open func configure(_ content: BoneCellContent) {
        self.textContentView.configure(content)
        self.prepareContentLayout(width: self.bounds.width)
        self.setNeedsLayout()
    }

    /// 清空内容、选中状态和旧外观，恢复可见性。
    open override func prepareForReuse() {
        super.prepareForReuse()
        self.isSelected = false
        self.isHighlighted = false
        self.isHidden = false
        self.alpha = 1
        self.transform = .identity
        self.contentView.isHidden = false
        self.contentView.alpha = 1
        self.cardContentView.isHidden = false
        self.cardContentView.alpha = 1
        self.cardContentView.transform = .identity
        self.textContentView.reset()
        self.cardAppearance = BoneCellAppearance()
        self.contentLeadingConstraint?.constant = 16
        self.contentTrailingConstraint?.constant = -16
    }

    open override func layoutSubviews() {
        self.prepareContentLayout(width: self.bounds.width)
        super.layoutSubviews()
    }

    /// 保留布局指定的宽度，仅使用完整内容测量高度。
    open override func preferredLayoutAttributesFitting(
        _ layoutAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutAttributes {
        guard let attributes = layoutAttributes.copy() as? UICollectionViewLayoutAttributes else {
            return super.preferredLayoutAttributesFitting(layoutAttributes)
        }
        let width = layoutAttributes.size.width
        guard width.isFinite, width > 0 else {
            return super.preferredLayoutAttributesFitting(layoutAttributes)
        }
        let fitted = self.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        attributes.size = CGSize(width: width, height: ceil(fitted.height))
        return attributes
    }

    open override func systemLayoutSizeFitting(
        _ targetSize: CGSize,
        withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
        verticalFittingPriority: UILayoutPriority
    ) -> CGSize {
        if horizontalFittingPriority == .required {
            self.prepareContentLayout(width: targetSize.width)
        }
        return self.contentView.systemLayoutSizeFitting(
            targetSize,
            withHorizontalFittingPriority: horizontalFittingPriority,
            verticalFittingPriority: verticalFittingPriority
        )
    }

    private func setUpContent() {
        self.backgroundColor = .clear
        self.contentView.backgroundColor = .clear
        self.cardView.install(in: self.contentView)
        self.cardView.appearance = self.cardAppearance
        self.textContentView.translatesAutoresizingMaskIntoConstraints = false
        self.cardContentView.addSubview(self.textContentView)
        let leadingConstraint = self.textContentView.leadingAnchor.constraint(
            equalTo: self.cardContentView.leadingAnchor, constant: 16
        )
        let trailingConstraint = self.textContentView.trailingAnchor.constraint(
            equalTo: self.cardContentView.trailingAnchor, constant: -16
        )
        self.contentLeadingConstraint = leadingConstraint
        self.contentTrailingConstraint = trailingConstraint
        leadingConstraint.priority = UILayoutPriority(999)
        trailingConstraint.priority = UILayoutPriority(999)
        let bottomConstraint = self.textContentView.bottomAnchor.constraint(
            equalTo: self.cardContentView.bottomAnchor, constant: -12
        )
        bottomConstraint.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            self.textContentView.topAnchor.constraint(equalTo: self.cardContentView.topAnchor, constant: 12),
            leadingConstraint,
            bottomConstraint,
            trailingConstraint,
            self.textContentView.leadingAnchor.constraint(greaterThanOrEqualTo: self.cardContentView.leadingAnchor),
            self.textContentView.trailingAnchor.constraint(lessThanOrEqualTo: self.cardContentView.trailingAnchor),
            self.textContentView.widthAnchor.constraint(greaterThanOrEqualToConstant: 0)
        ])
    }

    private func prepareContentLayout(width: CGFloat) {
        guard width.isFinite, width > 0 else {
            return
        }
        let insets = self.cardAppearance.layoutEdgeInsets
        let cardWidth = max(0, width - insets.left - insets.right)
        let padding = min(16, cardWidth / 4)
        self.contentLeadingConstraint?.constant = padding
        self.contentTrailingConstraint?.constant = -padding
        self.textContentView.prepareForMeasurement(width: max(1, cardWidth - 2 * padding))
    }

    private func updateSelectionAppearance() {
        self.cardView.isEmphasized = self.isSelected || self.isHighlighted
    }
}
