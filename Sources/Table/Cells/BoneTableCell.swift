import UIKit

/// 组合通用内容、分组卡片和可交互附件的表格单元格。
@MainActor
open class BoneTableCell: BoneCardContainerCell {
    /// 显示主要文字、次要文字和可选图片。
    public let textContentView = BoneTextContentView(frame: .zero)

    /// 仅由当前附件的用户事件触发，配置赋值不会触发此回调。
    public var onAccessoryValueChanged: ((BoneCellAccessoryValue) -> Void)?

    /// 当前附件视图，宿主可配置其键盘、无障碍信息等属性。
    public private(set) var currentAccessoryView: UIView?

    private let contentStackView = UIStackView()
    private let accessoryContainerView = UIView()
    private var activeAccessoryConstraints: [NSLayoutConstraint] = []
    private var accessoryWidthConstraint: NSLayoutConstraint?
    private var contentLeadingConstraint: NSLayoutConstraint?
    private var contentTrailingConstraint: NSLayoutConstraint?
    private var preferredAccessoryWidth: CGFloat = 0
    private var ownsCurrentAccessory = false

    private lazy var toggleControl: UISwitch = {
        let control = UISwitch()
        control.addTarget(self, action: #selector(self.toggleValueChanged(_:)), for: .valueChanged)
        return control
    }()

    private lazy var textFieldControl: UITextField = {
        let control = UITextField()
        control.font = .preferredFont(forTextStyle: .body)
        control.adjustsFontForContentSizeCategory = true
        control.borderStyle = .roundedRect
        control.textColor = .label
        control.addTarget(self, action: #selector(self.textValueChanged(_:)), for: .editingChanged)
        return control
    }()

    private lazy var stepperControl: UIStepper = {
        let control = UIStepper()
        control.addTarget(self, action: #selector(self.numberValueChanged(_:)), for: .valueChanged)
        return control
    }()

    private lazy var disclosureImageView: UIImageView = {
        let view = UIImageView(image: UIImage(systemName: "chevron.forward"))
        view.contentMode = .scaleAspectFit
        view.tintColor = .tertiaryLabel
        view.isAccessibilityElement = false
        return view
    }()

    public override init(style: UITableViewCell.CellStyle = .default, reuseIdentifier: String? = nil) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        self.setUpContent()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.setUpContent()
    }

    /// 完整替换内容和附件，保留宿主回调及当前选中状态。
    open func configure(_ content: BoneCellContent, accessory: BoneCellAccessory = .none) {
        self.removeCurrentAccessory()
        self.accessoryType = .none
        self.accessoryView = nil
        self.textContentView.configure(content)
        switch accessory {
        case .none:
            break
        case .disclosureIndicator:
            self.installAccessory(self.disclosureImageView, width: 12, owned: true)
        case .toggle(let isOn):
            self.toggleControl.setOn(isOn, animated: false)
            self.toggleControl.isEnabled = true
            self.installAccessory(self.toggleControl, width: self.toggleControl.intrinsicContentSize.width, owned: true)
        case .textField(let text, let placeholder):
            self.textFieldControl.text = text
            self.textFieldControl.placeholder = placeholder
            self.textFieldControl.isEnabled = true
            self.installAccessory(self.textFieldControl, width: 140, owned: true)
        case .stepper(let value, let range, let step):
            self.configureStepper(value: value, range: range, step: step)
            self.installAccessory(self.stepperControl, width: self.stepperControl.intrinsicContentSize.width, owned: true)
        case .custom(let view):
            let measuredWidth = view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width
            let intrinsicWidth = view.intrinsicContentSize.width
            let width = intrinsicWidth > 0 ? intrinsicWidth : measuredWidth
            self.installAccessory(view, width: width > 0 && width.isFinite ? width : 44, owned: false)
        }
        self.prepareContentLayout(width: self.bounds.width)
        self.setNeedsLayout()
    }

    /// 清理回调、附件、内容及旧布局，避免复用触发上一行的逻辑。
    open override func prepareForReuse() {
        self.onAccessoryValueChanged = nil
        self.removeCurrentAccessory()
        super.prepareForReuse()
        self.textContentView.reset()
        self.accessoryType = .none
        self.accessoryView = nil
        self.editingAccessoryType = .none
        self.editingAccessoryView = nil
        self.contentStackView.axis = .horizontal
        self.contentStackView.alignment = .center
        self.contentStackView.isHidden = false
        self.contentStackView.alpha = 1
        self.contentLeadingConstraint?.constant = 16
        self.contentTrailingConstraint?.constant = -16
    }

    open override func layoutSubviews() {
        self.prepareContentLayout(width: self.bounds.width)
        super.layoutSubviews()
    }

    /// 在自动布局测量前选择附件方向，保证窄宽度也可完整测高。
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
        self.contentStackView.axis = .horizontal
        self.contentStackView.alignment = .center
        self.contentStackView.spacing = 12
        self.contentStackView.translatesAutoresizingMaskIntoConstraints = false
        self.textContentView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.accessoryContainerView.clipsToBounds = true
        self.accessoryContainerView.isHidden = true
        self.contentStackView.addArrangedSubview(self.textContentView)
        self.contentStackView.addArrangedSubview(self.accessoryContainerView)
        self.cardContentView.addSubview(self.contentStackView)
        let leadingConstraint = self.contentStackView.leadingAnchor.constraint(
            equalTo: self.cardContentView.leadingAnchor, constant: 16
        )
        let trailingConstraint = self.contentStackView.trailingAnchor.constraint(
            equalTo: self.cardContentView.trailingAnchor, constant: -16
        )
        self.contentLeadingConstraint = leadingConstraint
        self.contentTrailingConstraint = trailingConstraint
        leadingConstraint.priority = UILayoutPriority(999)
        trailingConstraint.priority = UILayoutPriority(999)
        let bottomConstraint = self.contentStackView.bottomAnchor.constraint(
            equalTo: self.cardContentView.bottomAnchor, constant: -12
        )
        bottomConstraint.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            self.contentStackView.topAnchor.constraint(equalTo: self.cardContentView.topAnchor, constant: 12),
            leadingConstraint,
            bottomConstraint,
            trailingConstraint,
            self.contentStackView.leadingAnchor.constraint(greaterThanOrEqualTo: self.cardContentView.leadingAnchor),
            self.contentStackView.trailingAnchor.constraint(lessThanOrEqualTo: self.cardContentView.trailingAnchor),
            self.contentStackView.widthAnchor.constraint(greaterThanOrEqualToConstant: 0)
        ])
        let widthConstraint = self.accessoryContainerView.widthAnchor.constraint(equalToConstant: 0)
        widthConstraint.priority = .defaultHigh
        self.accessoryWidthConstraint = widthConstraint
    }

    private func installAccessory(_ view: UIView, width: CGFloat, owned: Bool) {
        self.currentAccessoryView = view
        self.ownsCurrentAccessory = owned
        let alignmentWidth = max(1, width.isFinite ? width : 44)
        self.accessoryContainerView.isHidden = false
        view.isHidden = false
        view.alpha = 1
        view.transform = .identity
        if let control = view as? UIControl, owned {
            control.isSelected = false
            control.isHighlighted = false
        }
        view.translatesAutoresizingMaskIntoConstraints = false
        self.accessoryContainerView.addSubview(view)
        // Auto Layout 约束的是 alignment rect；UISwitch 的实际边界可能更宽。
        // 为物理边缘留出完整空间，避免附件容器裁掉系统控件的圆角。
        let insets = view.alignmentRectInsets
        let left = max(0, insets.left)
        let right = max(0, insets.right)
        let isRTL = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        self.preferredAccessoryWidth = alignmentWidth + left + right
        let leadingConstraint = view.leadingAnchor.constraint(
            greaterThanOrEqualTo: self.accessoryContainerView.leadingAnchor, constant: isRTL ? right : left
        )
        leadingConstraint.priority = UILayoutPriority(999)
        let widthConstraint = view.widthAnchor.constraint(equalToConstant: alignmentWidth)
        widthConstraint.priority = .defaultHigh
        self.activeAccessoryConstraints = [
            view.topAnchor.constraint(equalTo: self.accessoryContainerView.topAnchor, constant: max(0, insets.top)),
            view.bottomAnchor.constraint(equalTo: self.accessoryContainerView.bottomAnchor, constant: -max(0, insets.bottom)),
            view.trailingAnchor.constraint(equalTo: self.accessoryContainerView.trailingAnchor, constant: -(isRTL ? left : right)),
            leadingConstraint,
            widthConstraint
        ]
        NSLayoutConstraint.activate(self.activeAccessoryConstraints)
        self.accessoryWidthConstraint?.constant = self.preferredAccessoryWidth
    }

    private func removeCurrentAccessory() {
        let oldView = self.currentAccessoryView
        self.currentAccessoryView = nil
        NSLayoutConstraint.deactivate(self.activeAccessoryConstraints)
        self.activeAccessoryConstraints.removeAll()
        self.accessoryWidthConstraint?.isActive = false
        oldView?.endEditing(true)
        oldView?.removeFromSuperview()
        if self.ownsCurrentAccessory {
            if let field = oldView as? UITextField {
                field.text = nil
                field.placeholder = nil
            }
            if let toggle = oldView as? UISwitch {
                toggle.setOn(false, animated: false)
            }
        }
        self.ownsCurrentAccessory = false
        self.preferredAccessoryWidth = 0
        self.accessoryContainerView.isHidden = true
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
        let contentWidth = max(1, cardWidth - 2 * padding)
        let hasAccessory = self.currentAccessoryView != nil
        let minimumTextWidth = max(80, self.textContentView.titleLabel.font.pointSize * 5)
        let usesVerticalAccessory = hasAccessory && contentWidth < self.preferredAccessoryWidth + 12 + minimumTextWidth
        let axis: NSLayoutConstraint.Axis = usesVerticalAccessory ? .vertical : .horizontal
        if self.contentStackView.axis != axis {
            self.accessoryWidthConstraint?.isActive = false
            self.contentStackView.axis = axis
            self.contentStackView.alignment = usesVerticalAccessory ? .fill : .center
        }
        self.accessoryWidthConstraint?.isActive = hasAccessory && !usesVerticalAccessory
        let textWidth = hasAccessory && !usesVerticalAccessory
            ? max(1, contentWidth - self.preferredAccessoryWidth - 12)
            : contentWidth
        self.textContentView.prepareForMeasurement(width: textWidth)
    }

    private func configureStepper(value: Double, range: ClosedRange<Double>, step: Double) {
        let lower = range.lowerBound.isFinite
            ? range.lowerBound
            : (range.upperBound.isFinite ? min(0, range.upperBound) : 0)
        let upper = range.upperBound.isFinite ? max(lower, range.upperBound) : max(lower, 100)
        let span = upper - lower
        var legalStep = step.isFinite && step > 0 ? step : 1
        if span.isFinite && span > 0 {
            legalStep = min(legalStep, span)
        }
        self.stepperControl.minimumValue = min(lower, self.stepperControl.minimumValue)
        self.stepperControl.maximumValue = upper
        self.stepperControl.minimumValue = lower
        self.stepperControl.stepValue = legalStep
        self.stepperControl.value = value.isNaN ? lower : min(upper, max(lower, value))
        self.stepperControl.isEnabled = lower < upper
        self.stepperControl.wraps = false
    }

    @objc private func toggleValueChanged(_ sender: UISwitch) {
        guard sender === self.currentAccessoryView else {
            return
        }
        self.onAccessoryValueChanged?(.toggle(sender.isOn))
    }

    @objc private func textValueChanged(_ sender: UITextField) {
        guard sender === self.currentAccessoryView else {
            return
        }
        self.onAccessoryValueChanged?(.text(sender.text ?? ""))
    }

    @objc private func numberValueChanged(_ sender: UIStepper) {
        guard sender === self.currentAccessoryView else {
            return
        }
        self.onAccessoryValueChanged?(.number(sender.value))
    }
}
