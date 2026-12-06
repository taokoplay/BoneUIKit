import BoneUIKit
import BonePopoverKit

final class ShelfController: BoneViewController, UITableViewDataSource, UITableViewDelegate {
    let list = BoneTableView(frame: .zero, style: .insetGrouped)
    private let titles = ["海边的信", "沿河而行", "山的另一边", "岛屿地图", "小径与花园", "秋日手记", "木窗", "夜航", "纸间风景", "白日星图", "海岸线", "城市散步", "回声"]
    private(set) var reversed = false
    private(set) var sectionStyle = 0
    private(set) var readingValue: CGFloat = 18

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigation.title = "书架"
        var action = NavigationAction(id: "shelf.menu", title: "书架操作", symbol: "ellipsis.circle", visibility: .always) { [weak self] in
            self?.openSettings()
        }
        if #available(iOS 16, *) {
            action.menuProvider = { [weak self] in
                BoneMenuView.makeNavigationMenu { [weak self] in self?.menuItems() ?? [] }
            }
        }
        screen.navigation.trailingModules = [.button(action)]
    }

    func menuItems() -> [BoneMenuView.Item] {
        [BoneMenuView.Item(title: "倒序排列", icon: UIImage(systemName: "arrow.up.arrow.down"),
                           isSelected: reversed, accessibilityIdentifier: "shelf.reverse") { [weak self] in
            guard let self else { return }
            reversed.toggle()
            list.reloadSections(IndexSet(integer: 1), with: .none)
        }, BoneMenuView.Item(title: "阅读设置", icon: UIImage(systemName: "slider.horizontal.3")) { [weak self] in self?.openSettings() }]
    }

    override func buildContent(in contentView: UIView) {
        list.accessibilityIdentifier = "shelf.list"
        list.dataSource = self
        list.delegate = self
        list.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(list)
        NSLayoutConstraint.activate([list.leadingAnchor.constraint(equalTo: contentView.leadingAnchor), list.trailingAnchor.constraint(equalTo: contentView.trailingAnchor), list.topAnchor.constraint(equalTo: contentView.topAnchor), list.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)])
        registerPrimaryScrollView(list)
    }

    func numberOfSections(in tableView: UITableView) -> Int { 2 }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? 1 : titles.count }
    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { section == 0 ? nil : "我的藏书" }

    func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "book") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "book")
        var content = cell.defaultContentConfiguration()
        content.imageProperties.tintColor = .systemTeal
        if path.section == 0 {
            content.text = "阅读设置"
            content.secondaryText = "字号与页签样式"
            content.image = UIImage(systemName: "textformat.size")
            cell.accessibilityIdentifier = "shelf.settings"
        } else {
            let index = reversed ? titles.count - 1 - path.row : path.row
            content.text = titles[index]
            content.secondaryText = "预览封面"
            content.image = UIImage(systemName: "book.closed")
            cell.accessibilityIdentifier = "book.\(index)"
        }
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        if path.section == 0 { openSettings() }
        else {
            let index = reversed ? titles.count - 1 - path.row : path.row
            navigationController?.pushViewController(CoverController(coverTitle: titles[index]), animated: true)
        }
    }

    @discardableResult
    func openSettings(animated: Bool = true) -> BonePopoverView? {
        let panel = SettingsPanel(style: sectionStyle, value: readingValue)
        panel.onChange = { [weak self] style, value in self?.sectionStyle = style; self?.readingValue = value }
        let sheet = BonePopoverView(contentView: panel, configuration: .bottomSheet)
        sheet.backdropAccessibilityLabel = "关闭阅读设置"
        panel.onDone = { [weak sheet] in sheet?.dismissPopover() }
        return sheet.show(from: self, animated: animated) ? sheet : nil
    }
}
