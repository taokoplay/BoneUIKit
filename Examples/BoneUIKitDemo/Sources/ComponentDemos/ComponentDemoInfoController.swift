import BoneUIKit

/// 为控件测试提供可滚动的内容区，允许在紧凑窗口和较大字号下操作。
class ComponentDemoInfoController: BoneViewController {
    private let pageTitle: String
    private weak var parameterStack: UIStackView?
    private weak var parameterScrollView: UIScrollView?

    init(title: String) {
        self.pageTitle = title
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigation.title = self.pageTitle
        screen.avoidsKeyboard = true
    }

    override func buildContent(in contentView: UIView) {
        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        let canvas = UIView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 16
        // 在 iPad 和分栏中保留适合操作的控件宽度。
        for view in [scrollView, canvas, stack] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        contentView.backgroundColor = .systemGroupedBackground
        contentView.addSubview(scrollView)
        scrollView.addSubview(canvas)
        let preview = self.makePreview()
        if let preview {
            preview.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(preview)
            NSLayoutConstraint.activate([
                preview.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
                preview.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
                preview.widthAnchor.constraint(lessThanOrEqualTo: contentView.widthAnchor, constant: -32),
                preview.widthAnchor.constraint(lessThanOrEqualToConstant: 640)
            ])
            let fillPreview = preview.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -32)
            fillPreview.priority = .defaultHigh
            fillPreview.isActive = true
        }
        canvas.addSubview(stack)
        let fill = stack.widthAnchor.constraint(equalTo: canvas.widthAnchor, constant: -32)
        fill.priority = .defaultHigh
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: preview?.bottomAnchor ?? contentView.topAnchor, constant: preview == nil ? 0 : 6),
            scrollView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            canvas.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            canvas.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            stack.topAnchor.constraint(equalTo: canvas.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: -24),
            stack.centerXAnchor.constraint(equalTo: canvas.centerXAnchor),
            // 允许长文本换行，不能让固有宽度撑破滚动视口。
            stack.widthAnchor.constraint(lessThanOrEqualTo: canvas.widthAnchor, constant: -32),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 640),
            fill
        ])
        self.parameterStack = stack
        self.parameterScrollView = scrollView
        self.installSamples(in: stack)
        self.registerPrimaryScrollView(scrollView)
    }

    func makePreview() -> UIView? { nil }

    func rebuildParameters() {
        guard let stack = self.parameterStack else { return }
        for child in stack.arrangedSubviews { child.removeFromSuperview() }
        self.installSamples(in: stack)
        if let scroll = self.parameterScrollView {
            scroll.setContentOffset(CGPoint(x: -scroll.adjustedContentInset.left, y: -scroll.adjustedContentInset.top), animated: false)
        }
    }

    func installSamples(in stack: UIStackView) {}

    func section(_ title: String, _ views: [UIView]) -> UIView {
        let heading = self.label(title, style: .headline, color: .label)
        heading.accessibilityTraits.insert(.header)
        let section = UIStackView(arrangedSubviews: [heading] + views)
        section.axis = .vertical
        section.spacing = 12
        section.isLayoutMarginsRelativeArrangement = true
        section.directionalLayoutMargins = .init(top: 16, leading: 14, bottom: 16, trailing: 14)
        section.backgroundColor = .secondarySystemGroupedBackground
        section.layer.cornerRadius = 16
        section.layer.cornerCurve = .continuous
        return section
    }

    func label(_ text: String, style: UIFont.TextStyle = .subheadline,
               color: UIColor = .secondaryLabel, id: String? = nil) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.accessibilityIdentifier = id
        return label
    }

    func button(_ title: String, id: String, action: @escaping () -> Void) -> UIButton {
        var configuration = UIButton.Configuration.tinted()
        configuration.title = title
        configuration.titleLineBreakMode = .byWordWrapping
        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        button.accessibilityIdentifier = id
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }

    func selector(_ titles: [String], id: String, selected: Int = 0,
                  onChange: @escaping (Int) -> Void) -> UISegmentedControl {
        let control = UISegmentedControl(items: titles)
        control.selectedSegmentIndex = selected
        control.accessibilityIdentifier = id
        control.addAction(UIAction { [weak control] _ in
            if let control { onChange(control.selectedSegmentIndex) }
        }, for: .valueChanged)
        control.heightAnchor.constraint(greaterThanOrEqualToConstant: 36).isActive = true
        return control
    }
}
