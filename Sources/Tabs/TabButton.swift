import UIKit

/// 使用 UIButton 自身的标题、图像和辅助功能激活行为，测量只随内容或字体失效。
final class TabButton: UIButton {
    var index = 0
    var horizontalInset: CGFloat = 0
    private(set) var item: BoneTabsView.Item?
    private(set) var measurementCount = 0
    private var cachedTitleSize: CGSize?
    private var font: UIFont = .systemFont(ofSize: 16)

    func configure(item: BoneTabsView.Item, appearance: BoneTabsView.Appearance,
                   font: UIFont, traits: UITraitCollection, invalidateMeasurement: Bool) {
        self.item = item
        self.font = font
        if invalidateMeasurement { cachedTitleSize = nil }
        setTitle(item.title, for: .normal)
        setTitleColor(appearance.textColor, for: .normal)
        setTitleColor(appearance.selectedTextColor, for: .selected)
        let normal = formatted(item.attributedTitle, color: appearance.textColor, traits: traits)
        let selected = formatted(item.selectedAttributedTitle ?? item.attributedTitle,
                                 color: appearance.selectedTextColor, traits: traits)
        setAttributedTitle(normal, for: .normal)
        setAttributedTitle(selected, for: .selected)
        setImage(item.image, for: .normal)
        titleLabel?.font = font
        titleLabel?.textAlignment = .center
        titleLabel?.lineBreakMode = .byTruncatingTail
        imageView?.contentMode = .scaleAspectFit
        isAccessibilityElement = true
        accessibilityIdentifier = item.id
        accessibilityLabel = item.accessibilityLabel ?? item.title
        setNeedsLayout()
    }

    private func formatted(_ source: NSAttributedString?, color: UIColor,
                           traits: UITraitCollection) -> NSAttributedString? {
        guard let source else { return nil }
        let result = NSMutableAttributedString(attributedString: source)
        source.enumerateAttributes(in: NSRange(location: 0, length: source.length)) { attributes, range, _ in
            let runFont = (attributes[.font] as? UIFont).map { tabFont($0, traits: traits) } ?? font
            result.addAttribute(.font, value: runFont, range: range)
            if attributes[.foregroundColor] == nil {
                result.addAttribute(.foregroundColor, value: color, range: range)
            }
        }
        return result
    }

    func display(selected: Bool, style: BoneTabsView.Style, appearance: BoneTabsView.Appearance,
                 traits: UITraitCollection) {
        if isSelected != selected { isSelected = selected }
        accessibilityTraits = selected ? [.button, .selected] : .button
        if let item, item.image != nil || item.attributedTitle != nil || item.selectedAttributedTitle != nil {
            tintColor = selected ? appearance.selectedTextColor : appearance.textColor
        }
        let showsCapsule = style == .capsule && !selected
        backgroundColor = showsCapsule ? appearance.capsuleBackgroundColor : .clear
        let width = showsCapsule ? tabLength(appearance.capsuleBorderWidth) : 0
        if layer.borderWidth != width { layer.borderWidth = width }
        if width > 0 { layer.borderColor = appearance.capsuleBorderColor.resolvedColor(with: traits).cgColor }
    }

    private var measuredTitleSize: CGSize {
        if let cachedTitleSize { return cachedTitleSize }
        let plain = ((item?.title ?? "") as NSString).size(withAttributes: [.font: font])
        let normal = attributedTitle(for: .normal)?.size() ?? plain
        let selected = attributedTitle(for: .selected)?.size() ?? normal
        // 预留两种状态的最大尺寸，切换富文本不会推动相邻按钮。
        let size = CGSize(width: ceil(max(tabLength(normal.width), tabLength(selected.width))),
                          height: ceil(max(tabLength(normal.height), tabLength(selected.height))))
        cachedTitleSize = size
        measurementCount += 1
        return size
    }

    private var iconSide: CGFloat { item?.image == nil ? 0 : ceil(tabLength(font.lineHeight)) }

    var naturalContentSize: CGSize {
        let title = measuredTitleSize
        let gap: CGFloat = iconSide > 0 && title.width > 0 ? 4 : 0
        return CGSize(width: title.width + gap + iconSide, height: max(title.height, iconSide))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard item != nil else { return }
        let width = tabLength(bounds.width)
        let height = tabLength(bounds.height)
        let available = max(0, width - 2 * horizontalInset)
        let icon = min(iconSide, height, available)
        let measured = measuredTitleSize.width
        let gap = icon > 0 && measured > 0 ? min(4, available - icon) : 0
        let labelWidth = min(measured, available - icon - gap)
        let start = bounds.midX - (icon + gap + labelWidth) / 2
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let titleX = rtl ? start : start + icon + gap
        let iconX = rtl ? start + labelWidth + gap : start
        titleLabel?.frame = CGRect(x: titleX, y: bounds.minY, width: labelWidth, height: height)
        imageView?.frame = CGRect(x: iconX, y: bounds.midY - icon / 2, width: icon, height: icon)
    }
}
