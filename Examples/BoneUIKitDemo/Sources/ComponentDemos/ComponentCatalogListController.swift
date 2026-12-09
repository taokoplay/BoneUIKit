import BoneUIKit

final class ComponentCatalogListController: BoneViewController {
    private enum Component: String, CaseIterable {
        case shell, table, tabs, slider, toggle, zoom

        var content: BoneCellContent {
            switch self {
            case .shell:
                return .init(title: "Shell", detail: "导航、标签栏、分栏、背景和材质",
                             image: UIImage(systemName: "rectangle.split.3x1"))
            case .table:
                return .init(title: "Table", detail: "列表、网格、分页和加载状态",
                             image: UIImage(systemName: "list.bullet.rectangle"))
            case .tabs:
                return .init(title: "Tabs", detail: "四种样式、选中状态和动态条目",
                             image: UIImage(systemName: "rectangle.split.3x1.fill"))
            case .slider:
                return .init(title: "Slider", detail: "滑动、步进和填充样式",
                             image: UIImage(systemName: "slider.horizontal.3"))
            case .toggle:
                return .init(title: "Switch", detail: "开关状态、事件和外观",
                             image: UIImage(systemName: "switch.2"))
            case .zoom:
                return .init(title: "ZoomImage", detail: "裁剪来源、缩放、拖动和高清替换",
                             image: UIImage(systemName: "arrow.up.left.and.arrow.down.right"))
            }
        }

        @MainActor
        func makePage() -> UIViewController {
            switch self {
            case .shell: return ShellDemoInfoController()
            case .table: return TableDemoListController()
            case .tabs: return TabsDemoInfoController()
            case .slider: return SliderDemoInfoController()
            case .toggle: return SwitchDemoInfoController()
            case .zoom: return ZoomDemoInfoController()
            }
        }
    }

    private lazy var list: BoneTableView = {
        let list = BoneTableView(frame: .zero, style: .insetGrouped)
        list.accessibilityIdentifier = "demo.catalog"
        list.backgroundColor = .systemGroupedBackground
        list.separatorStyle = .none
        list.rowHeight = UITableView.automaticDimension
        list.estimatedRowHeight = 66
        list.register(BoneTableCell.self, forCellReuseIdentifier: "component")
        list.dataSource = self
        list.delegate = self
        return list
    }()

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigation.title = "组件测试"
    }

    override func buildContent(in contentView: UIView) {
        self.list.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(self.list)
        NSLayoutConstraint.activate([
            self.list.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            self.list.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            self.list.topAnchor.constraint(equalTo: contentView.topAnchor),
            self.list.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
        self.registerPrimaryScrollView(self.list)
    }
}

extension ComponentCatalogListController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        Component.allCases.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let component = Component.allCases[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "component", for: indexPath)
        if let componentCell = cell as? BoneTableCell {
            let position: BoneCellPosition
            switch indexPath.row {
            case 0: position = .first
            case Component.allCases.count - 1: position = .last
            default: position = .middle
            }
            componentCell.configure(component.content, accessory: .disclosureIndicator)
            componentCell.cardAppearance = .groupedCard(position: position, inset: 0, radius: 16)
            componentCell.backgroundConfiguration = .clear()
        }
        cell.accessibilityIdentifier = "demo.catalog.\(component.rawValue)"
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        self.navigationController?.pushViewController(Component.allCases[indexPath.row].makePage(), animated: true)
    }
}
