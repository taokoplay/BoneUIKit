import UIKit

/// 独立导航按钮的外观。图标来自 NavigationAction.icon，侧栏可以单独换图。
public struct NavigationButtonStyle {
    public enum Size: Equatable {
        case automatic
        case circle
        case custom(width: CGFloat, height: CGFloat)

        fileprivate var value: ShellNavButton.Size {
            switch self {
            case .automatic: return .automatic
            case .circle: return .circle
            case .custom(let w, let h): return .custom(width: w, height: h)
            }
        }

        fileprivate init?(_ size: ShellNavButton.Size) {
            switch size {
            case .inherited: return nil
            case .automatic, .fitting: self = .automatic
            case .circle: self = .circle
            case .custom(let w, let h): self = .custom(width: w, height: h)
            case .preferred(let size): self = .custom(width: size.width, height: size.height)
            }
        }
    }

    public enum Content {
        case standard
        case custom(revision: Int, makeView: @MainActor () -> UIView)

        fileprivate var value: ShellNavButton.Content {
            switch self {
            case .standard: return .standard
            case .custom(let revision, let makeView): return .custom(revision: revision, makeView: makeView)
            }
        }

        fileprivate init?(_ content: ShellNavButton.Content) {
            switch content {
            case .inherited: return nil
            case .standard: self = .standard
            case .custom(let revision, let makeView): self = .custom(revision: revision, makeView: makeView)
            }
        }
    }

    /// 只定义实际进入侧栏后与横栏不同的字段。
    public struct Sidebar {
        var storage: ShellNavButton.Style

        public var size: Size? {
            get { Size(storage.size) }
            set { storage.size = newValue?.value ?? .inherited }
        }
        public var icon: ShellNavigationIcon? {
            get { storage.icon }
            set { storage.icon = newValue }
        }
        public var iconSize: CGSize? {
            get { storage.iconSize }
            set { storage.iconSize = newValue }
        }
        public var contentInsets: NSDirectionalEdgeInsets? {
            get { storage.contentInsets }
            set { storage.contentInsets = newValue }
        }
        public var material: ShellMaterial? {
            get { storage.material }
            set { storage.material = newValue }
        }
        public var tintColor: UIColor? {
            get { storage.tintColor }
            set { storage.tintColor = newValue }
        }
        public var content: Content? {
            get { Content(storage.content) }
            set { storage.content = newValue?.value ?? .inherited }
        }

        /// 省略材质时沿用横栏，nil 的尺寸和内容也分别沿用横栏。
        public init(size: Size? = nil, iconSize: CGSize? = nil, icon: ShellNavigationIcon? = nil,
                    contentInsets: NSDirectionalEdgeInsets? = nil, tintColor: UIColor? = nil, content: Content? = nil) {
            storage = .init(size: size?.value ?? .inherited, iconSize: iconSize, icon: icon, contentInsets: contentInsets,
                            tintColor: tintColor, content: content?.value ?? .inherited)
        }

        /// 显式传入 material: nil 可只在侧栏关闭独立背景。
        public init(size: Size? = nil, iconSize: CGSize? = nil, icon: ShellNavigationIcon? = nil,
                    contentInsets: NSDirectionalEdgeInsets? = nil, material: ShellMaterial?,
                    tintColor: UIColor? = nil, content: Content? = nil) {
            self.init(size: size, iconSize: iconSize, icon: icon, contentInsets: contentInsets,
                      tintColor: tintColor, content: content)
            self.material = material
        }

        init(storage: ShellNavButton.Style) { self.storage = storage }
    }

    // 与旧版 navButton 共享同一份样式，保留旧调用的图标覆盖和嵌套写回。
    var storage: ShellNavButton.Style

    public var size: Size {
        get { Size(storage.size) ?? .automatic }
        set { storage.size = newValue.value }
    }
    /// 为 nil 时使用图片自身的 point 尺寸。绘制时保持宽高比。
    public var iconSize: CGSize? {
        get { storage.iconSize }
        set { storage.iconSize = newValue }
    }
    public var contentInsets: NSDirectionalEdgeInsets? {
        get { storage.contentInsets }
        set { storage.contentInsets = newValue }
    }
    /// 为 nil 时不绘制独立材质；栏位和按钮组仍可绘制各自的背景。
    public var material: ShellMaterial? {
        get { storage.material }
        set { storage.material = newValue }
    }
    public var tintColor: UIColor? {
        get { storage.tintColor }
        set { storage.tintColor = newValue }
    }
    public var content: Content {
        get { Content(storage.content) ?? .standard }
        set { storage.content = newValue.value }
    }

    public init(size: Size = .automatic, iconSize: CGSize? = nil, contentInsets: NSDirectionalEdgeInsets? = nil,
                material: ShellMaterial? = nil, tintColor: UIColor? = nil, content: Content = .standard) {
        storage = .init(size: size.value, iconSize: iconSize, contentInsets: contentInsets,
                        material: material, tintColor: tintColor, content: content.value)
    }

    init(storage: ShellNavButton.Style) { self.storage = storage }
}

/// 兼容原有组合式按钮配置。新调用直接在 NavigationAction 上声明 style 和 sidebarStyle。
public struct ShellNavButton {
    public enum Size: Equatable {
        /// 标准图标按栏位自适应，文字和自定义内容按内容测量。
        case automatic
        /// 直径跟随栏位厚度，内容大小和内边距不改变外框。
        case circle
        /// 指定视觉外框，空间不足时等比缩小，不补高或补宽。
        case custom(width: CGFloat, height: CGFloat)

        /// 兼容原有默认尺寸，侧栏中表示沿用横栏尺寸。
        case inherited
        @available(*, deprecated, message: "Use .automatic for new buttons; .fitting preserves legacy fitting")
        case fitting
        @available(*, deprecated, message: "Use .custom(width:height:) for proportional sizing")
        case preferred(CGSize)
    }

    /// 兼容旧版材质声明。新调用直接使用 material。
    public enum Effect: Equatable {
        case inherited
        case none
        case material(ShellMaterial)

        var material: ShellMaterial? {
            if case .material(let value) = self { return value }
            return nil
        }
    }

    public enum Content {
        /// 侧栏未指定内容时沿用横栏内容。
        case inherited
        /// 使用动作的图标，图标不可用时显示标题。
        case standard
        /// 由按钮统一管理交互，revision 变化时重新创建视图。
        case custom(revision: Int, makeView: @MainActor () -> UIView)
    }

    /// 侧栏的局部覆盖，也用于兼容旧版 normal 样式。
    public struct Style {
        public var size: Size
        public var iconSize: CGSize?
        public var icon: ShellNavigationIcon?
        public var contentInsets: NSDirectionalEdgeInsets?
        public var tintColor: UIColor?
        public var content: Content
        public var effect: Effect
        public var material: ShellMaterial? {
            get { effect.material }
            set { effect = newValue.map(Effect.material) ?? .none }
        }

        /// 省略材质时侧栏沿用横栏的材质。
        public init(size: Size = .inherited, iconSize: CGSize? = nil, icon: ShellNavigationIcon? = nil,
                    contentInsets: NSDirectionalEdgeInsets? = nil, effect: Effect = .inherited,
                    tintColor: UIColor? = nil, content: Content = .inherited) {
            self.size = size
            self.iconSize = iconSize
            self.icon = icon
            self.contentInsets = contentInsets
            self.effect = effect
            self.tintColor = tintColor
            self.content = content
        }

        /// 显式传入 material: nil 关闭侧栏独立背景，与省略 material 不同。
        public init(size: Size = .inherited, iconSize: CGSize? = nil, icon: ShellNavigationIcon? = nil,
                    contentInsets: NSDirectionalEdgeInsets? = nil, material: ShellMaterial?,
                    tintColor: UIColor? = nil, content: Content = .inherited) {
            self.init(size: size, iconSize: iconSize, icon: icon, contentInsets: contentInsets,
                      effect: material.map(Effect.material) ?? .none, tintColor: tintColor, content: content)
        }
    }

    public var normal: Style
    public var sidebar: Style?

    public init(normal: Style = .init(), sidebar: Style? = nil) {
        self.normal = normal
        self.sidebar = sidebar
    }

    @available(*, deprecated, renamed: "sidebar")
    public var vertical: Style? {
        get { sidebar }
        set { sidebar = newValue }
    }

    @available(*, deprecated, renamed: "sidebar")
    public var iPhoneDuo: Style? {
        get { sidebar }
        set { sidebar = newValue }
    }

    @available(*, deprecated, message: "Use init(normal:sidebar:)")
    public init(normal: Style = .init(), vertical: Style?, iPhoneDuo: Style? = nil) {
        self.init(normal: normal, sidebar: iPhoneDuo ?? vertical)
    }

    @available(*, deprecated, message: "Use init(normal:sidebar:)")
    public init(normal: Style = .init(), iPhoneDuo: Style?) {
        self.init(normal: normal, sidebar: iPhoneDuo)
    }

    func resolvedStyle(isVertical: Bool) -> Style {
        var result = normal
        if isVertical, let sidebar {
            if sidebar.size != .inherited { result.size = sidebar.size }
            result.icon = sidebar.icon ?? result.icon
            result.iconSize = sidebar.iconSize ?? result.iconSize
            result.contentInsets = sidebar.contentInsets ?? result.contentInsets
            if sidebar.effect != .inherited { result.effect = sidebar.effect }
            result.tintColor = sidebar.tintColor ?? result.tintColor
            switch sidebar.content {
            case .inherited: break
            case .standard, .custom: result.content = sidebar.content
            }
        }
        if result.effect == .inherited { result.effect = .none }
        if result.effect == .none { result.tintColor = nil }
        if case .inherited = result.content { result.content = .standard }
        return result
    }
}
