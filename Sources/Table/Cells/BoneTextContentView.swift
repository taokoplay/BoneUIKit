import UIKit

/// 支持动态字体、多行文字和可选图片的通用内容视图。
@MainActor
open class BoneTextContentView: UIView {
    /// 主要文字标签，默认使用系统正文样式。
    public let titleLabel = UILabel()

    /// 次要文字标签，默认使用系统次级文字颜色。
    public let detailLabel = UILabel()

    /// 可选图片视图；无图片时从布局中移除占位。
    public let imageView = UIImageView()

    private let contentStackView = UIStackView()
    private let labelsStackView = UIStackView()
    private var imageSizeConstraints: [NSLayoutConstraint] = []
    private var verticalLabelsWidthConstraint: NSLayoutConstraint?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.setUp()
    }

    /// 完整替换文字和图片，恢复内容的可见状态。
    open func configure(_ content: BoneCellContent) {
        self.isHidden = false
        self.alpha = 1
        self.titleLabel.isHidden = content.title.isEmpty
        self.titleLabel.text = content.title
        self.detailLabel.text = content.detail
        self.detailLabel.isHidden = content.detail?.isEmpty != false
        self.imageView.image = content.image
        self.imageView.isHidden = content.image == nil
        if content.image == nil {
            NSLayoutConstraint.deactivate(self.imageSizeConstraints)
        } else {
            NSLayoutConstraint.activate(self.imageSizeConstraints)
        }
        self.prepareForMeasurement(width: self.bounds.width)
        self.invalidateIntrinsicContentSize()
        self.setNeedsLayout()
    }

    /// 清空全部内容和旧测量状态，可用于单元格复用。
    open func reset() {
        self.isHidden = false
        self.alpha = 1
        self.transform = .identity
        self.titleLabel.text = nil
        self.detailLabel.text = nil
        self.imageView.image = nil
        self.titleLabel.isHidden = true
        self.detailLabel.isHidden = true
        self.imageView.isHidden = true
        self.titleLabel.preferredMaxLayoutWidth = 0
        self.detailLabel.preferredMaxLayoutWidth = 0
        NSLayoutConstraint.deactivate(self.imageSizeConstraints)
        self.verticalLabelsWidthConstraint?.isActive = false
        self.contentStackView.axis = .horizontal
        self.contentStackView.alignment = .top
        self.contentStackView.spacing = 12
        self.invalidateIntrinsicContentSize()
        self.setNeedsLayout()
    }

    /// 按给定宽度测量完整高度；无限或非正宽度使用内容自然宽度。
    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = size.width.isFinite && size.width > 0
            ? size.width
            : max(1, self.naturalContentWidth())
        self.prepareForMeasurement(width: width)
        let fitted = super.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return CGSize(width: ceil(fitted.width), height: ceil(fitted.height))
    }

    /// 让自动布局测量与手动测量使用相同的换行宽度。
    open override func systemLayoutSizeFitting(
        _ targetSize: CGSize,
        withHorizontalFittingPriority horizontalFittingPriority: UILayoutPriority,
        verticalFittingPriority: UILayoutPriority
    ) -> CGSize {
        if horizontalFittingPriority == .required {
            self.prepareForMeasurement(width: targetSize.width)
        }
        return super.systemLayoutSizeFitting(
            targetSize,
            withHorizontalFittingPriority: horizontalFittingPriority,
            verticalFittingPriority: verticalFittingPriority
        )
    }

    open override func layoutSubviews() {
        self.prepareForMeasurement(width: self.bounds.width)
        super.layoutSubviews()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        self.invalidateIntrinsicContentSize()
        self.setNeedsLayout()
    }

    /// 在宿主测量前准备文字宽度，极窄空间内将图片放到文字上方。
    internal func prepareForMeasurement(width: CGFloat) {
        guard width.isFinite, width > 0 else {
            return
        }
        let hasImage = !self.imageView.isHidden
        let usesVerticalImage = hasImage && width < 52 + self.titleLabel.font.pointSize * 3
        let axis: NSLayoutConstraint.Axis = usesVerticalImage ? .vertical : .horizontal
        if self.contentStackView.axis != axis {
            self.verticalLabelsWidthConstraint?.isActive = false
            self.contentStackView.axis = axis
            self.contentStackView.alignment = usesVerticalImage ? .leading : .top
            self.contentStackView.spacing = usesVerticalImage ? 8 : 12
            self.verticalLabelsWidthConstraint?.isActive = usesVerticalImage
        }
        let labelWidth = max(1, width - (hasImage && !usesVerticalImage ? 52 : 0))
        if self.titleLabel.preferredMaxLayoutWidth != labelWidth {
            self.titleLabel.preferredMaxLayoutWidth = labelWidth
        }
        if self.detailLabel.preferredMaxLayoutWidth != labelWidth {
            self.detailLabel.preferredMaxLayoutWidth = labelWidth
        }
    }

    private func setUp() {
        self.backgroundColor = .clear
        self.titleLabel.font = .preferredFont(forTextStyle: .body)
        self.titleLabel.textColor = .label
        self.titleLabel.numberOfLines = 0
        self.titleLabel.adjustsFontForContentSizeCategory = true
        self.detailLabel.font = .preferredFont(forTextStyle: .subheadline)
        self.detailLabel.textColor = .secondaryLabel
        self.detailLabel.numberOfLines = 0
        self.detailLabel.adjustsFontForContentSizeCategory = true
        self.titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.detailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.imageView.contentMode = .scaleAspectFit
        self.imageView.clipsToBounds = true
        self.imageView.isAccessibilityElement = false
        self.labelsStackView.axis = .vertical
        self.labelsStackView.spacing = 4
        self.labelsStackView.addArrangedSubview(self.titleLabel)
        self.labelsStackView.addArrangedSubview(self.detailLabel)
        self.contentStackView.axis = .horizontal
        self.contentStackView.alignment = .top
        self.contentStackView.spacing = 12
        self.contentStackView.translatesAutoresizingMaskIntoConstraints = false
        self.contentStackView.addArrangedSubview(self.imageView)
        self.contentStackView.addArrangedSubview(self.labelsStackView)
        self.addSubview(self.contentStackView)
        self.imageSizeConstraints = [
            self.imageView.widthAnchor.constraint(equalToConstant: 40),
            self.imageView.heightAnchor.constraint(equalToConstant: 40)
        ]
        for constraint in self.imageSizeConstraints {
            constraint.priority = UILayoutPriority(999)
        }
        self.verticalLabelsWidthConstraint = self.labelsStackView.widthAnchor.constraint(
            equalTo: self.contentStackView.widthAnchor
        )
        NSLayoutConstraint.activate([
            self.contentStackView.topAnchor.constraint(equalTo: self.topAnchor),
            self.contentStackView.leadingAnchor.constraint(equalTo: self.leadingAnchor),
            self.contentStackView.bottomAnchor.constraint(equalTo: self.bottomAnchor),
            self.contentStackView.trailingAnchor.constraint(equalTo: self.trailingAnchor)
        ])
        self.reset()
    }

    private func naturalContentWidth() -> CGFloat {
        let proposal = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let titleWidth = self.titleLabel.isHidden ? 0 : self.titleLabel.sizeThatFits(proposal).width
        let detailWidth = self.detailLabel.isHidden ? 0 : self.detailLabel.sizeThatFits(proposal).width
        return max(titleWidth, detailWidth) + (self.imageView.isHidden ? 0 : 52)
    }
}
