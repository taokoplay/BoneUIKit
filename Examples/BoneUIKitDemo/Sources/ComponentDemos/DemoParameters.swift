import BoneUIKit

/// 用系统控件编辑 SDK 参数。键名用于定位控件，可另设显示名称。
@MainActor
enum DemoParameters {
    static func toggle(_ key: String, _ initial: Bool, title: String? = nil, _ change: @escaping (Bool) -> Void) -> UIView {
        let control = UISwitch()
        control.isOn = initial
        identify(control, key, title: title)
        control.addAction(UIAction { [weak control] _ in
            if let control { change(control.isOn) }
        }, for: .valueChanged)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = horizontal([caption(title ?? key), control])
        row.alignment = .center
        return row
    }

    static func number(_ key: String, _ initial: CGFloat, range: ClosedRange<CGFloat>, step: CGFloat = 1,
                       title: String? = nil, _ change: @escaping (CGFloat) -> Void) -> UIView {
        let control = UISlider()
        control.minimumValue = Float(range.lowerBound)
        control.maximumValue = Float(range.upperBound)
        control.value = Float(initial)
        identify(control, key, title: title)
        let value = caption(format(initial))
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        control.accessibilityValue = format(initial)
        value.setContentCompressionResistancePriority(.required, for: .horizontal)
        control.addAction(UIAction { [weak control, weak value] _ in
            guard let control else { return }
            let offset = CGFloat(control.value) - range.lowerBound
            let snapped = range.lowerBound + (offset / step).rounded() * step
            let next = max(range.lowerBound, min(snapped, range.upperBound))
            if let value { value.text = format(next) }
            control.accessibilityValue = format(next)
            change(next)
        }, for: .valueChanged)
        return vertical([horizontal([caption(title ?? key), value]), control])
    }

    static func text(_ key: String, _ initial: String, title: String? = nil, _ change: @escaping (String) -> Void) -> UIView {
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.text = initial
        field.returnKeyType = .done
        identify(field, key, title: title)
        field.addAction(UIAction { [weak field] _ in change(field?.text ?? "") }, for: .editingChanged)
        field.addAction(UIAction { [weak field] _ in field?.resignFirstResponder() }, for: .editingDidEndOnExit)
        return vertical([caption(title ?? key), field])
    }

    static func choice<Value>(_ key: String, _ options: [(String, Value)], selected: Int = 0, title: String? = nil,
                              _ change: @escaping (Value) -> Void) -> UIView {
        precondition(options.indices.contains(selected))
        let button = UIButton(configuration: .gray())
        button.showsMenuAsPrimaryAction = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        identify(button, key, title: title)
        installChoice(button, options, selected: selected, change)
        return vertical([caption(title ?? key), button])
    }

    static func color(_ key: String, _ initial: UIColor, title: String? = nil, currentColor: UIColor? = nil,
                      _ change: @escaping (UIColor) -> Void) -> UIView {
        let options: [(String, UIColor)] = [
            ("默认颜色", initial), ("蓝色", .systemBlue), ("青色", .systemTeal), ("橙色", .systemOrange),
            ("粉色", .systemPink), ("白色", .white), ("黑色", .black), ("透明", .clear),
            ("半透明蓝色", UIColor.systemBlue.withAlphaComponent(0.35))
        ]
        let selected = currentColor.flatMap { color in options.firstIndex { $0.1 == color } } ?? 0
        return choice(key, options, selected: selected, title: title, change)
    }

    static func action(_ title: String, id: String, _ handler: @escaping () -> Void) -> UIButton {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = title
        configuration.titleLineBreakMode = .byWordWrapping
        let button = UIButton(configuration: configuration)
        button.addAction(UIAction { _ in handler() }, for: .touchUpInside)
        button.accessibilityIdentifier = id
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }

    static func section(_ title: String, _ views: [UIView]) -> UIView {
        let controls = vertical(views, spacing: 14)
        controls.isHidden = true
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
        configuration.image = UIImage(systemName: "chevron.down")
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 10
        configuration.contentInsets = .init(top: 6, leading: 0, bottom: 6, trailing: 0)
        let heading = UIButton(configuration: configuration)
        heading.contentHorizontalAlignment = .leading
        heading.accessibilityIdentifier = "parameter.section.\(title)"
        heading.accessibilityValue = "已收起"
        heading.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        heading.addAction(UIAction { [weak controls, weak heading] _ in
            guard let controls, let heading else { return }
            controls.isHidden.toggle()
            heading.configuration?.image = UIImage(systemName: controls.isHidden ? "chevron.down" : "chevron.up")
            heading.accessibilityValue = controls.isHidden ? "已收起" : "已展开"
        }, for: .touchUpInside)
        let stack = vertical([heading, controls])
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = .init(top: 8, leading: 14, bottom: 8, trailing: 14)
        stack.backgroundColor = .secondarySystemGroupedBackground
        stack.layer.cornerRadius = 14
        stack.layer.cornerCurve = .continuous
        return stack
    }

    private static func installChoice<Value>(_ button: UIButton, _ options: [(String, Value)], selected: Int,
                                             _ change: @escaping (Value) -> Void) {
        button.configuration?.title = options[selected].0
        button.accessibilityValue = options[selected].0
        button.menu = UIMenu(children: options.enumerated().map { index, option in
            UIAction(title: option.0, state: index == selected ? .on : .off) { [weak button] _ in
                if let button { installChoice(button, options, selected: index, change) }
                change(option.1)
            }
        })
    }

    private static func caption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        return label
    }

    private static func identify(_ control: UIControl, _ key: String, title: String? = nil) {
        control.accessibilityIdentifier = "parameter.\(key)"
        control.accessibilityLabel = title ?? key
    }

    private static func vertical(_ views: [UIView], spacing: CGFloat = 6) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = spacing
        return stack
    }

    private static func horizontal(_ views: [UIView]) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.spacing = 8
        return stack
    }

    private static func format(_ value: CGFloat) -> String {
        String(format: "%.2f", Double(value))
    }
}
