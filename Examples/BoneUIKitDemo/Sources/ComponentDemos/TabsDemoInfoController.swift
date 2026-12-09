import BoneUIKit

final class TabsDemoInfoController: ComponentDemoInfoController {
    private typealias Appearance = BoneTabsView.Appearance
    private let tabs = BoneTabsView(items: [])
    private var firstID = "sample.a"
    private var firstTitle = "Alpha"
    private var richTitle = ""
    private var selectedRichTitle = ""
    private var firstImage: UIImage?
    private var firstAccessibilityLabel = ""
    private var plainTitles = "Alpha, Beta, Gamma"
    private var usesTitles = false
    private var extraItems = false
    private var reversed = false
    private var selectionEvents = 0
    private var programIndex = 1
    private var programID = "sample.b"
    private var animated = true
    private lazy var status = self.label("", id: "demo.tabs.status")

    init() { super.init(title: "Tabs") }
    required init?(coder: NSCoder) { nil }

    override func makePreview() -> UIView? {
        self.tabs.accessibilityIdentifier = "demo.tabs.control"
        self.tabs.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        self.setCallback(true)
        self.applyItems()
        return self.section("实时预览", [self.tabs, self.status])
    }

    override func installSamples(in stack: UIStackView) {
        stack.addArrangedSubview(DemoParameters.action("恢复默认参数", id: "demo.tabs.reset") { [weak self] in self?.reset() })
        stack.addArrangedSubview(DemoParameters.section("样式与条目", self.itemControls()))
        stack.addArrangedSubview(DemoParameters.section("选择与回调", self.selectionControls()))
        stack.addArrangedSubview(DemoParameters.section("Appearance · 颜色", self.colorControls()))
        stack.addArrangedSubview(DemoParameters.section("Appearance · 尺寸与字体", self.geometryControls()))
    }

    private func itemControls() -> [UIView] {
        let styles: [(String, BoneTabsView.Style)] = [
            ("分段", .segmented), ("下划线", .underline), ("滚动下划线", .scrollingUnderline), ("胶囊", .capsule)
        ]
        let images: [(String, UIImage?)] = [("无图标", nil), ("星形", UIImage(systemName: "star")), ("圆形", UIImage(systemName: "circle.fill"))]
        return [
            DemoParameters.choice("BoneTabsView.style", styles) { [weak self] in self?.tabs.style = $0 },
            DemoParameters.choice("BoneTabsView 初始化数据", [("items", false), ("titles", true)]) { [weak self] mode in
                self?.usesTitles = mode
                self?.applyItems()
            },
            DemoParameters.text("BoneTabsView.titles", self.plainTitles) { [weak self] text in
                self?.plainTitles = text
                if self?.usesTitles == true { self?.applyItems() }
            },
            DemoParameters.text("Item.id", self.firstID) { [weak self] in self?.firstID = $0; self?.applyItems() },
            DemoParameters.text("Item.title", self.firstTitle) { [weak self] in self?.firstTitle = $0; self?.applyItems() },
            DemoParameters.text("Item.attributedTitle", self.richTitle) { [weak self] in self?.richTitle = $0; self?.applyItems() },
            DemoParameters.text("Item.selectedAttributedTitle", self.selectedRichTitle) { [weak self] in self?.selectedRichTitle = $0; self?.applyItems() },
            DemoParameters.choice("Item.image", images) { [weak self] in self?.firstImage = $0; self?.applyItems() },
            DemoParameters.text("Item.accessibilityLabel", self.firstAccessibilityLabel) { [weak self] in self?.firstAccessibilityLabel = $0; self?.applyItems() },
            DemoParameters.toggle("长列表样例", self.extraItems) { [weak self] in self?.extraItems = $0; self?.applyItems() },
            DemoParameters.toggle("反转条目顺序", self.reversed) { [weak self] in self?.reversed = $0; self?.applyItems() },
            DemoParameters.action("清空条目", id: "demo.tabs.empty") { [weak self] in self?.tabs.items = []; self?.updateStatus() },
            DemoParameters.action("应用条目输入", id: "demo.tabs.applyItems") { [weak self] in self?.applyItems() }
        ]
    }

    private func selectionControls() -> [UIView] {
        [
            DemoParameters.number("select(index:)", CGFloat(self.programIndex), range: 0...12) { [weak self] in self?.programIndex = Int($0) },
            DemoParameters.text("select(id:)", self.programID) { [weak self] in self?.programID = $0 },
            DemoParameters.toggle("select(animated:)", self.animated) { [weak self] in self?.animated = $0 },
            DemoParameters.toggle("onSelectionChanged", true) { [weak self] in self?.setCallback($0) },
            DemoParameters.action("按索引选择", id: "demo.tabs.selectIndex") { [weak self] in
                guard let self else { return }
                self.tabs.select(index: self.programIndex, animated: self.animated)
                self.updateStatus()
            },
            DemoParameters.action("按 ID 选择", id: "demo.tabs.selectID") { [weak self] in
                guard let self else { return }
                self.tabs.select(id: self.programID, animated: self.animated)
                self.updateStatus()
            }
        ]
    }

    private func colorControls() -> [UIView] {
        let fields: [(String, WritableKeyPath<Appearance, UIColor>)] = [
            ("textColor", \.textColor), ("selectedTextColor", \.selectedTextColor), ("underlineColor", \.underlineColor),
            ("selectedBackgroundColor", \.selectedBackgroundColor), ("segmentedBackgroundColor", \.segmentedBackgroundColor),
            ("capsuleBackgroundColor", \.capsuleBackgroundColor), ("capsuleBorderColor", \.capsuleBorderColor)
        ]
        return fields.map { field, path in
            DemoParameters.color("Appearance.\(field)", Appearance()[keyPath: path]) { [weak self] in
                self?.tabs.appearance[keyPath: path] = $0
            }
        }
    }

    private func geometryControls() -> [UIView] {
        let fields: [(String, WritableKeyPath<Appearance, CGFloat>, ClosedRange<CGFloat>, CGFloat)] = [
            ("capsuleBorderWidth", \.capsuleBorderWidth, 0...6, 0.5), ("underlineWidth", \.underlineWidth, 0...140, 1),
            ("underlineHeight", \.underlineHeight, 0...14, 1), ("horizontalInset", \.horizontalInset, 0...40, 1),
            ("verticalInset", \.verticalInset, 0...16, 1)
        ]
        let numbers = fields.map { field, path, range, step in
            DemoParameters.number("Appearance.\(field)", Appearance()[keyPath: path], range: range, step: step) { [weak self] in
                self?.tabs.appearance[keyPath: path] = $0
            }
        }
        let optional: [(String, CGFloat?)] = [("自动", nil), ("0 pt", 0), ("8 pt", 8), ("16 pt", 16), ("32 pt", 32)]
        let fonts: [(String, UIFont)] = [
            ("16 pt · semibold", Appearance().font), ("12 pt · regular", .systemFont(ofSize: 12)),
            ("22 pt · bold", .boldSystemFont(ofSize: 22)), ("Dynamic Type · body", .preferredFont(forTextStyle: .body))
        ]
        return numbers + [
            DemoParameters.choice("Appearance.font", fonts) { [weak self] in self?.tabs.appearance.font = $0 },
            DemoParameters.choice("Appearance.cornerRadius", optional) { [weak self] in self?.tabs.appearance.cornerRadius = $0 },
            DemoParameters.number("BoneTabsView.itemSpacing", 5, range: 0...32) { [weak self] in self?.tabs.itemSpacing = $0 },
            DemoParameters.choice("BoneTabsView.edgeSpacing", optional) { [weak self] in self?.tabs.edgeSpacing = $0 }
        ]
    }

    private func applyItems() {
        if self.usesTitles {
            let titles = self.plainTitles.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            self.tabs.titles = self.reversed ? Array(titles.reversed()) : titles
        } else {
            var items: [BoneTabsView.Item] = [
                .init(id: self.firstID, title: self.firstTitle,
                      attributedTitle: self.attributed(self.richTitle, color: .systemTeal),
                      selectedAttributedTitle: self.attributed(self.selectedRichTitle, color: .systemPink),
                      image: self.firstImage,
                      accessibilityLabel: self.firstAccessibilityLabel.isEmpty ? nil : self.firstAccessibilityLabel),
                .init(id: "sample.b", title: "Beta"), .init(id: "sample.c", title: "Gamma")
            ]
            if self.extraItems {
                items += (1...8).map { .init(id: "extra.\($0)", title: "Sample \($0)") }
            }
            self.tabs.items = self.reversed ? Array(items.reversed()) : items
        }
        self.updateStatus()
    }

    private func attributed(_ text: String, color: UIColor) -> NSAttributedString? {
        text.isEmpty ? nil : NSAttributedString(string: text, attributes: [.foregroundColor: color])
    }

    private func setCallback(_ isEnabled: Bool) {
        self.tabs.onSelectionChanged = isEnabled ? { [weak self] _ in
            self?.selectionEvents += 1
            self?.updateStatus()
        } : nil
    }

    private func updateStatus() {
        let selection = self.tabs.selectedID ?? "–"
        let index = self.tabs.selectedIndex.map(String.init) ?? "–"
        self.status.text = "ID \(selection) · 索引 \(index) · 回调 \(self.selectionEvents)"
    }

    private func reset() {
        self.tabs.appearance = .init()
        self.tabs.style = .segmented
        self.tabs.itemSpacing = 5
        self.tabs.edgeSpacing = nil
        self.firstID = "sample.a"
        self.firstTitle = "Alpha"
        self.richTitle = ""
        self.selectedRichTitle = ""
        self.firstImage = nil
        self.firstAccessibilityLabel = ""
        self.plainTitles = "Alpha, Beta, Gamma"
        self.usesTitles = false
        self.extraItems = false
        self.reversed = false
        self.selectionEvents = 0
        self.programIndex = 1
        self.programID = "sample.b"
        self.animated = true
        self.setCallback(true)
        self.applyItems()
        self.tabs.select(index: 0)
        self.updateStatus()
        self.rebuildParameters()
    }
}
