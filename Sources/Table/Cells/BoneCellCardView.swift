import UIKit

/// 为列表和网格共享的卡片背景、材质、圆角及分割线实现。
@MainActor
internal final class BoneCellCardView: UIView {
    internal var appearance = BoneCellAppearance() {
        didSet { self.applyAppearance() }
    }

    internal var isEmphasized = false {
        didSet { self.applyAppearance() }
    }

    internal let separatorView = UIView()
    internal let materialHighlightView = UIView()
    internal private(set) var materialView: UIVisualEffectView?
    internal private(set) var effectiveMaterial: BoneCellMaterial = .plain

    /// 仅供确定性回归覆盖无障碍状态；nil 时读取系统设置。
    internal var reduceTransparencyOverride: Bool? {
        didSet { self.applyAppearance() }
    }

    private var edgeConstraints: [NSLayoutConstraint] = []

    internal override init(frame: CGRect) {
        super.init(frame: frame)
        self.setUp()
    }

    internal required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.setUp()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// 将卡片四边连接到宿主，保持从内容到单元格的完整高度约束链。
    internal func install(in host: UIView) {
        self.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(self)
        self.edgeConstraints = [
            self.topAnchor.constraint(equalTo: host.topAnchor),
            self.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            self.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            self.trailingAnchor.constraint(equalTo: host.trailingAnchor)
        ]
        for constraint in self.edgeConstraints {
            constraint.priority = UILayoutPriority(999)
        }
        NSLayoutConstraint.activate(self.edgeConstraints + [
            self.topAnchor.constraint(greaterThanOrEqualTo: host.topAnchor),
            self.leadingAnchor.constraint(greaterThanOrEqualTo: host.leadingAnchor),
            self.bottomAnchor.constraint(lessThanOrEqualTo: host.bottomAnchor),
            self.trailingAnchor.constraint(lessThanOrEqualTo: host.trailingAnchor),
            self.widthAnchor.constraint(greaterThanOrEqualToConstant: 0),
            self.heightAnchor.constraint(greaterThanOrEqualToConstant: 0)
        ])
        self.applyAppearance()
    }

    internal override func layoutSubviews() {
        super.layoutSubviews()
        self.updateMaterialLayout()
        self.materialHighlightView.frame = self.bounds
        self.updateSeparatorLayout()
        self.bringSubviewToFront(self.separatorView)
    }

    internal override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        self.applyAppearance()
    }

    private func setUp() {
        self.clipsToBounds = true
        self.layer.cornerCurve = .continuous
        self.materialHighlightView.isUserInteractionEnabled = false
        self.materialHighlightView.isAccessibilityElement = false
        self.materialHighlightView.accessibilityElementsHidden = true
        self.materialHighlightView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.addSubview(self.materialHighlightView)
        self.separatorView.isUserInteractionEnabled = false
        self.separatorView.accessibilityIdentifier = "BoneCell.separator"
        self.addSubview(self.separatorView)
        NotificationCenter.default.addObserver(
            self, selector: #selector(self.accessibilitySettingsDidChange),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil
        )
        self.applyAppearance()
    }

    @objc private func accessibilitySettingsDidChange() {
        self.applyAppearance()
    }

    private func updateMaterial() {
        let usesSolidFallback = self.appearance.material != .plain
            && ((self.reduceTransparencyOverride ?? UIAccessibility.isReduceTransparencyEnabled)
                || self.traitCollection.accessibilityContrast == .high)
        var material = usesSolidFallback ? BoneCellMaterial.plain : self.appearance.material
        if material == .liquidGlass {
            if #available(iOS 26.0, *) {} else { material = .glass }
        }
        let changed = self.effectiveMaterial != material
        self.effectiveMaterial = material
        self.materialHighlightView.backgroundColor = self.appearance.selectedBackgroundColor
        self.materialHighlightView.frame = self.bounds

        if material == .plain {
            self.materialView?.removeFromSuperview()
            self.materialView = nil
            if usesSolidFallback {
                // 无障碍回退保留不透明底色，选中反馈覆盖在实色上。
                self.backgroundColor = self.appearance.backgroundColor.withAlphaComponent(1)
                self.materialHighlightView.isHidden = !self.isEmphasized
            } else {
                self.backgroundColor = self.isEmphasized
                    ? self.appearance.selectedBackgroundColor : self.appearance.backgroundColor
                self.materialHighlightView.isHidden = true
            }
            return
        }

        self.backgroundColor = .clear
        self.materialHighlightView.isHidden = !self.isEmphasized
        if let materialView = self.materialView {
            if changed { materialView.effect = self.makeEffect(for: material) }
        } else {
            let view = UIVisualEffectView(effect: self.makeEffect(for: material))
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.accessibilityElementsHidden = true
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.clipsToBounds = true
            view.layer.cornerCurve = .continuous
            view.frame = self.bounds
            self.insertSubview(view, at: 0)
            self.materialView = view
        }
        if let materialView = self.materialView {
            self.sendSubviewToBack(materialView)
            self.insertSubview(self.materialHighlightView, aboveSubview: materialView)
        }
    }

    private func makeEffect(for material: BoneCellMaterial) -> UIVisualEffect {
        if #available(iOS 26.0, *), material == .liquidGlass {
            let effect = UIGlassEffect(style: .regular)
            // 材质只承担背景；行点击和附件交互仍由原生 Cell / UIControl 处理。
            effect.isInteractive = false
            return effect
        }
        return UIBlurEffect(style: .systemMaterial)
    }

    private func updateCorners() {
        let radius = self.appearance.layoutCornerRadius
        let top: CGFloat
        let bottom: CGFloat
        switch self.appearance.position {
        case .single:
            top = radius
            bottom = radius
            self.layer.maskedCorners = [
                .layerMinXMinYCorner, .layerMaxXMinYCorner,
                .layerMinXMaxYCorner, .layerMaxXMaxYCorner
            ]
        case .first:
            top = radius
            bottom = 0
            self.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        case .middle:
            top = 0
            bottom = 0
            self.layer.maskedCorners = []
        case .last:
            top = 0
            bottom = radius
            self.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        }
        self.layer.cornerRadius = max(top, bottom)
        guard let materialView = self.materialView else { return }
        if #available(iOS 26.0, *) {
            materialView.cornerConfiguration = .corners(
                topLeftRadius: .fixed(top), topRightRadius: .fixed(top),
                bottomLeftRadius: .fixed(bottom), bottomRightRadius: .fixed(bottom)
            )
        } else {
            materialView.layer.cornerRadius = self.layer.cornerRadius
            materialView.layer.maskedCorners = self.layer.maskedCorners
        }
    }

    private func updateMaterialLayout() {
        guard let materialView = self.materialView else { return }
        var frame = self.bounds
        if self.effectiveMaterial == .liquidGlass {
            // 组内接缝不是玻璃外边缘；将原生折射高光延伸到裁切区域之外。
            // 单卡、组首上沿、组尾下沿仍保留原生玻璃轮廓。
            let extensionLength: CGFloat = 32
            switch self.appearance.position {
            case .single:
                break
            case .first:
                frame.size.height += extensionLength
            case .middle:
                frame.origin.y -= extensionLength
                frame.size.height += extensionLength * 2
            case .last:
                frame.origin.y -= extensionLength
                frame.size.height += extensionLength
            }
        }
        materialView.frame = frame
    }

    private func updateSeparatorLayout() {
        // 左右为物理边缘；空间不足时先保留左侧间距，再缩小右侧间距。
        let width = max(0, self.bounds.width)
        let left = min(width, self.appearance.layoutSeparatorLeftInset)
        let right = min(width - left, self.appearance.layoutSeparatorRightInset)
        let height = min(max(0, self.bounds.height), 1 / max(1, self.traitCollection.displayScale))
        self.separatorView.frame = CGRect(
            x: self.bounds.minX + left, y: self.bounds.maxY - height,
            width: width - left - right, height: height
        )
    }

    private func applyAppearance() {
        self.updateMaterial()
        self.separatorView.backgroundColor = self.appearance.separatorColor
        self.separatorView.isHidden = !self.appearance.showsSeparator
        self.updateCorners()
        self.updateMaterialLayout()
        if self.edgeConstraints.count == 4 {
            let insets = self.appearance.layoutEdgeInsets
            self.edgeConstraints[0].constant = insets.top
            self.edgeConstraints[1].constant = insets.left
            self.edgeConstraints[2].constant = -insets.bottom
            self.edgeConstraints[3].constant = -insets.right
        }
        self.updateSeparatorLayout()
        self.setNeedsLayout()
    }
}
