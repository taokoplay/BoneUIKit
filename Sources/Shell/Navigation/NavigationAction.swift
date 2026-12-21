import UIKit

/// 导航与标签共用 SF Symbol、资源图片及 UIImage 的解析规则。
/// 导航动作使用的图标类型别名，复用标签栏图标解析规则。
public typealias ShellNavigationIcon = ShellTabIcon

/// 导航动作的语义角色。
public enum ShellNavigationActionRole: String, CaseIterable, Sendable {
    /// 普通动作，保留模块声明的位置。
    case normal
    /// 关闭、取消等操作，放在前侧并保留原生返回按钮。
    case cancellation
    /// 完成、保存等操作；原生布局固定首个确认操作，其余仍可溢出。
    case confirmation
}

/// 导航模块在横向栏和 iPhone Duo 侧栏之间的呈现策略。
///
/// 该策略属于模块：声明在 `NavigationButtonGroup` 上时对整个组生效，组内动作的
/// 同名值被忽略；只有独立声明的 `.button(_:)` 模块才使用动作自身的值。旧系统
/// 可以声明该值，但没有竖向栏位时按横向栏位呈现。
public enum ShellNavigationSidebarBehavior: String, CaseIterable, Sendable {
    /// 交给系统按动作内容和设备环境决定，SDK 不限制轴向。
    case system
    /// 只使用横向栏位；SDK 同时停止该模块的侧栏样式与侧栏位置判断。
    case disabled
    /// 横向和侧栏都允许；两者同时存在时优先侧栏。
    case preferred
}

/// 导航动作是否允许在空间不足时进入溢出区域。
public enum ShellNavigationActionVisibility: String, CaseIterable, Sendable {
    /// 由系统和兼容布局根据空间与优先级决定是否进入溢出菜单。
    case automatic
    /// 空间不足时仍要求动作保留在导航栏结构中。
    case always
}

/// 一个可放入导航栏或导航按钮组的用户操作。
@MainActor
public struct NavigationAction {
    /// 动作的稳定标识，用于刷新、复用和无障碍标识。
    public var id: String
    /// 动作标题，也用于菜单和无障碍名称。
    public var title: String
    private var legacySymbol = ""
    @available(*, deprecated, message: "Use icon: .systemSymbol(name)")
    public var symbol: String {
        get { legacySymbol }
        set { legacySymbol = newValue }
    }
    /// 空间不足时用于保留动作的优先级，不改变声明顺序。
    public var priority: Int
    /// 是否允许兼容宽度布局按空间和优先级将动作移入溢出菜单。
    public var visibility: ShellNavigationActionVisibility
    /// 是否允许用户触发动作。
    public var isEnabled: Bool
    /// 标准内容、菜单与溢出项共用的图标。图片解析失败时显示标题。
    public var icon: ShellNavigationIcon?
    var displayIcon: ShellNavigationIcon? {
        icon ?? (legacySymbol.isEmpty ? nil : .systemSymbol(legacySymbol))
    }

    /// 不提供样式时沿用栏位的标准按钮。
    public var style: NavigationButtonStyle?
    /// 侧栏只覆盖已声明的字段；material: nil 表示明确关闭独立背景。
    public var sidebarStyle: NavigationButtonStyle.Sidebar?

    var buttonAppearance: ShellNavButton? {
        guard style != nil || sidebarStyle != nil else { return nil }
        return ShellNavButton(normal: style?.storage ?? NavigationButtonStyle().storage, sidebar: sidebarStyle?.storage)
    }

    @available(*, deprecated, message: "Use style and sidebarStyle")
    public var navButton: ShellNavButton? {
        get { buttonAppearance }
        set {
            style = newValue.map { NavigationButtonStyle(storage: $0.normal) }
            sidebarStyle = newValue?.sidebar.map(NavigationButtonStyle.Sidebar.init(storage:))
        }
    }
    /// 动作角色，决定取消、普通或确认语义。
    public var role: ShellNavigationActionRole
    /// 独立按钮在这一动作上声明的侧栏策略；动作属于按钮组时以组声明为准。
    public var sidebarBehavior: ShellNavigationSidebarBehavior
    /// 轻点该按钮时由系统展开的菜单；每次展开重新调用，便于读取最新的选中与禁用状态。
    /// 为 nil 时按普通动作执行 `handler`。iOS 16 之前的系统没有按钮菜单，SDK 自动回退到 `handler`。
    public var menuProvider: (@MainActor () -> UIMenu)? = nil
    /// 点击动作的回调；菜单在旧系统、组内或兼容溢出入口也使用此回调。
    public var handler: () -> Void

    /// 普通点击动作。需要系统菜单时使用 NavigationAction.menu。
    public init(
        id: String,
        title: String,
        icon: ShellNavigationIcon? = nil,
        style: NavigationButtonStyle? = nil,
        sidebarStyle: NavigationButtonStyle.Sidebar? = nil,
        priority: Int = 0,
        visibility: ShellNavigationActionVisibility = .automatic,
        isEnabled: Bool = true,
        role: ShellNavigationActionRole = .normal,
        sidebarBehavior: ShellNavigationSidebarBehavior = .system,
        handler: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.icon = icon
        self.style = style
        self.sidebarStyle = sidebarStyle
        self.priority = priority
        self.visibility = visibility
        self.isEnabled = isEnabled
        self.role = role
        self.sidebarBehavior = sidebarBehavior
        self.handler = handler
    }

    /// 独立菜单由系统 item 承载，不接受自绘样式。旧系统和兼容溢出入口执行 fallback。
    public static func menu(
        id: String, title: String, icon: ShellNavigationIcon? = nil,
        priority: Int = 0, visibility: ShellNavigationActionVisibility = .automatic,
        isEnabled: Bool = true, role: ShellNavigationActionRole = .normal,
        sidebarBehavior: ShellNavigationSidebarBehavior = .system,
        fallback: @escaping () -> Void, provider: @escaping @MainActor () -> UIMenu
    ) -> Self {
        var action = Self(id: id, title: title, icon: icon, priority: priority, visibility: visibility,
                          isEnabled: isEnabled, role: role, sidebarBehavior: sidebarBehavior, handler: fallback)
        action.menuProvider = provider
        return action
    }

    @available(*, deprecated, message: "Use NavigationAction.menu(..., fallback:provider:)")
    public init(
        id: String, title: String, icon: ShellNavigationIcon? = nil,
        priority: Int = 0, visibility: ShellNavigationActionVisibility = .automatic,
        isEnabled: Bool = true, role: ShellNavigationActionRole = .normal,
        sidebarBehavior: ShellNavigationSidebarBehavior = .system,
        menuProvider: (@MainActor () -> UIMenu)?, handler: @escaping () -> Void
    ) {
        self.init(id: id, title: title, icon: icon, priority: priority, visibility: visibility,
                  isEnabled: isEnabled, role: role, sidebarBehavior: sidebarBehavior, handler: handler)
        self.menuProvider = menuProvider
    }

    @available(*, deprecated, message: "Use icon: .systemSymbol(name)")
    public init(
        id: String, title: String, symbol: String,
        priority: Int = 0, visibility: ShellNavigationActionVisibility = .automatic,
        isEnabled: Bool = true, role: ShellNavigationActionRole = .normal,
        sidebarBehavior: ShellNavigationSidebarBehavior = .system,
        menuProvider: (@MainActor () -> UIMenu)? = nil, handler: @escaping () -> Void
    ) {
        self.init(id: id, title: title, priority: priority, visibility: visibility, isEnabled: isEnabled,
                  role: role, sidebarBehavior: sidebarBehavior, menuProvider: menuProvider, handler: handler)
        legacySymbol = symbol
    }

    /// 创建带自定义按钮外观的导航动作。
    /// - Parameters:
    ///   - id: 动作的稳定标识。
    ///   - title: 动作标题、菜单标题和无障碍名称。
    ///   - navButton: 横栏与 iPhone Duo 样式及自定义内容。
    ///   - icon: 自定义导航图标；解析失败时回退为标题。
    ///   - priority: 空间不足时的保留优先级。
    ///   - visibility: 是否允许动作进入溢出菜单。
    ///   - isEnabled: 是否允许触发动作。
    ///   - role: 动作角色。
    ///   - sidebarBehavior: 横向栏和 iPhone Duo 侧栏的呈现策略。
    ///   - handler: 动作触发回调。
    @available(*, deprecated, message: "Use icon:style:sidebarStyle: instead of navButton:")
    public init(
        id: String,
        title: String,
        navButton: ShellNavButton,
        icon: ShellNavigationIcon? = nil,
        priority: Int = 0,
        visibility: ShellNavigationActionVisibility = .automatic,
        isEnabled: Bool = true,
        role: ShellNavigationActionRole = .normal,
        sidebarBehavior: ShellNavigationSidebarBehavior = .system,
        menuProvider: (@MainActor () -> UIMenu)? = nil,
        handler: @escaping () -> Void
    ) {
        self.init(id: id, title: title, icon: icon, priority: priority, visibility: visibility,
                  isEnabled: isEnabled, role: role, sidebarBehavior: sidebarBehavior,
                  menuProvider: menuProvider, handler: handler)
        self.navButton = navButton
    }

    func resolvedImage(traits: UITraitCollection) -> UIImage? {
        displayIcon?.resolve(traits: traits)
    }
}
