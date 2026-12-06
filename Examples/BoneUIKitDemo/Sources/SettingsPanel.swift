import BoneUIKit

/// 弹层里的控件只提供交互事件，宿主负责保存这次阅读设置。
final class SettingsPanel: UIView {
    let tabs = BoneTabsView(titles: ["分段", "下划线", "胶囊"])
    let slider: BoneSlider
    let sample = UILabel()
    let valueLabel = UILabel()
    var onChange: ((Int, CGFloat) -> Void)?
    var onDone: (() -> Void)?
    private var selectedStyle: Int
    private var size: CGFloat

    init(style: Int, value: CGFloat) {
        selectedStyle = style
        size = value
        slider = BoneSlider(frame: .zero, mode: .slide, defaultValue: value)
        super.init(frame: .zero)
        accessibilityIdentifier = "settings.panel"
        let title = UILabel()
        title.text = "阅读设置"
        title.font = .preferredFont(forTextStyle: .title2)
        title.adjustsFontForContentSizeCategory = true
        title.accessibilityTraits.insert(.header)
        sample.text = "山风轻轻穿过书页。"
        sample.numberOfLines = 0
        sample.accessibilityIdentifier = "settings.sample"
        valueLabel.font = .preferredFont(forTextStyle: .subheadline)
        valueLabel.textColor = .secondaryLabel
        valueLabel.adjustsFontForContentSizeCategory = true
        valueLabel.accessibilityIdentifier = "settings.size"
        tabs.accessibilityIdentifier = "settings.tabs"
        slider.accessibilityIdentifier = "settings.slider"
        slider.accessibilityLabel = "正文字号"
        slider.setRange(minimum: 12, maximum: 32)
        slider.stepValue = 1
        slider.setValue(value, animated: false)
        slider.addTarget(self, action: #selector(sizeChanged), for: .valueChanged)
        let done = UIButton(configuration: .tinted())
        done.setTitle("完成", for: .normal)
        done.accessibilityIdentifier = "settings.done"
        done.addAction(UIAction { [weak self] _ in self?.onDone?() }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [title, tabs, sample, valueLabel, slider, done])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -20),
            tabs.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            slider.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        tabs.select(index: style, animated: false)
        tabs.onSelectionChanged = { [weak self] index in
            guard let self else { return }
            selectedStyle = index
            applyStyle()
            onChange?(index, size)
        }
        applyStyle()
        updateText()
    }

    required init?(coder: NSCoder) { nil }

    private func applyStyle() {
        let styles: [BoneTabsView.Style] = [.segmented, .underline, .capsule]
        tabs.style = styles.indices.contains(selectedStyle) ? styles[selectedStyle] : .segmented
    }

    @objc private func sizeChanged() {
        size = slider.currentValue
        updateText()
        onChange?(selectedStyle, size)
    }

    private func updateText() {
        valueLabel.text = "正文字号  \(Int(size)) pt"
        sample.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: size))
        sample.adjustsFontForContentSizeCategory = true
    }
}
