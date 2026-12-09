import BoneUIKit

final class SwitchDemoInfoController: ComponentDemoInfoController {
    private let control = BoneSwitch()
    private var animated = true
    private var events = 0
    private lazy var status = self.label("", id: "demo.switch.status")

    init() { super.init(title: "Switch") }
    required init?(coder: NSCoder) { nil }

    override func makePreview() -> UIView? {
        self.control.accessibilityIdentifier = "demo.switch.control"
        self.control.accessibilityLabel = "开关预览"
        self.control.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.events += 1
            self.updateStatus()
        }, for: .valueChanged)
        self.control.setContentHuggingPriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [self.label("开关", style: .body, color: .label), self.control])
        row.alignment = .center
        row.spacing = 12
        self.updateStatus()
        return self.section("实时预览", [row, self.status])
    }

    override func installSamples(in stack: UIStackView) {
        stack.addArrangedSubview(DemoParameters.action("恢复默认参数", id: "demo.switch.resetAll") { [weak self] in
            self?.resetAll()
        })
        stack.addArrangedSubview(DemoParameters.section("状态与事件", [
            DemoParameters.action("setOn · 静默切换", id: "demo.switch.setOn") { [weak self] in
                guard let self else { return }
                self.control.setOn(!self.control.isOn, animated: self.animated)
                self.updateStatus()
            },
            DemoParameters.toggle("animated", self.animated) { [weak self] in self?.animated = $0 },
            DemoParameters.toggle("isEnabled", self.control.isEnabled) { [weak self] in self?.control.isEnabled = $0 },
            DemoParameters.toggle("isHapticFeedbackEnabled", self.control.isHapticFeedbackEnabled) { [weak self] in
                self?.control.isHapticFeedbackEnabled = $0
            }
        ]))
        stack.addArrangedSubview(DemoParameters.section("Appearance · 颜色与尺寸", self.appearanceControls()))
    }

    private func appearanceControls() -> [UIView] {
        let defaults = BoneSwitch.Appearance()
        let colors: [(String, UIColor?)] = [("继承 tintColor", nil), ("绿色", .systemGreen), ("蓝色", .systemBlue), ("青色", .systemTeal)]
        let sizes: [(String, CGFloat?)] = [("自动", nil), ("16 pt", 16), ("24 pt", 24), ("32 pt", 32)]
        return [
            DemoParameters.color("Appearance.trackColor", defaults.trackColor) { [weak self] in self?.control.appearance.trackColor = $0 },
            DemoParameters.choice("Appearance.onColor", colors) { [weak self] in self?.control.appearance.onColor = $0 },
            DemoParameters.color("Appearance.thumbColor", defaults.thumbColor) { [weak self] in self?.control.appearance.thumbColor = $0 },
            DemoParameters.choice("Appearance.trackHeight", sizes) { [weak self] in self?.control.appearance.trackHeight = $0 },
            DemoParameters.choice("Appearance.thumbWidth", sizes) { [weak self] in self?.control.appearance.thumbWidth = $0 },
            DemoParameters.number("Appearance.padding", defaults.padding, range: 0...12) { [weak self] in self?.control.appearance.padding = $0 }
        ]
    }

    private func updateStatus() {
        let state = self.control.isOn ? "开" : "关"
        self.status.text = "状态 \(state) · 回调 \(self.events)"
    }

    private func resetAll() {
        self.animated = true
        self.events = 0
        self.control.appearance = .init()
        self.control.isEnabled = true
        self.control.isHapticFeedbackEnabled = false
        self.control.setOn(false)
        self.updateStatus()
        self.rebuildParameters()
    }
}
