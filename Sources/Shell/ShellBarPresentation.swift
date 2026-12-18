/// SDK 管理的导航栏和标签栏的呈现模式。
///
/// 该值描述请求的外观，而不是系统版本。显式模式在所有支持的系统上保持一致，
/// `.automatic` 会根据当前运行环境的能力选择呈现方式。
/// 导航栏的呈现模式。导航栏没有独立的胶囊栏。
public enum ShellNavigationBarPresentation: String, CaseIterable, Sendable {
    /// 在当前系统能力下自动选择原生或经典导航栏。
    case automatic
    /// 使用 BoneUIKit 自绘的经典导航栏。
    case classic
    /// 使用 UIKit 原生导航栏。
    case system

    /// 当前运行环境是否支持自动选择的原生导航栏。
    public static var supportsNativeNavigation: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    /// 按系统能力解析自动模式。
    public func resolved(supportsNativeNavigation: Bool) -> Self {
        guard self == .automatic else { return self }
        return supportsNativeNavigation ? .system : .classic
    }

    /// 按当前系统解析自动模式。
    public var resolvedForCurrentSystem: Self {
        resolved(supportsNativeNavigation: Self.supportsNativeNavigation)
    }
}

/// 标签栏的呈现模式。标签栏支持悬浮胶囊。
public enum ShellTabBarPresentation: String, CaseIterable, Sendable {
    /// 在当前系统能力下自动选择系统胶囊或经典标签栏。
    case automatic
    /// 使用 BoneUIKit 自绘的经典标签栏。
    case classic
    /// 使用悬浮胶囊标签栏。
    case capsule
    /// 使用 UIKit 原生标签栏。
    case system

    /// 当前运行环境是否提供原生浮动胶囊标签栏。
    public static var supportsNativeCapsule: Bool {
        if let override = capabilityOverride { return override }
        if #available(iOS 26.0, *) { return true }
        return false
    }

    /// 测试用能力覆盖，不改变生产系统判断。
    static var capabilityOverride: Bool?

    /// 按系统能力解析自动模式。
    public func resolved(supportsNativeCapsule: Bool) -> Self {
        guard self == .automatic else { return self }
        return supportsNativeCapsule ? .capsule : .classic
    }

    /// 按当前系统解析自动模式。
    public var resolvedForCurrentSystem: Self {
        resolved(supportsNativeCapsule: Self.supportsNativeCapsule)
    }
}


/// 负责绘制容器栏位的内部渲染器。
enum ShellBarRendering: Equatable {
    case native
    case classic
    case capsule
    case dock

    static func tabBar(_ presentation: ShellTabBarPresentation, supportsNativeCapsule: Bool) -> ShellBarRendering {
        switch presentation {
        case .classic:
            return .classic
        case .capsule:
            return supportsNativeCapsule ? .native : .capsule
        case .system:
            return .native
        case .automatic:
            return supportsNativeCapsule ? .native : .classic
        }
    }

    static func navigation(_ presentation: ShellNavigationBarPresentation,
                           supportsNativeNavigation: Bool) -> ShellBarRendering {
        switch presentation {
        case .classic:
            return .classic
        case .system:
            return .native
        case .automatic:
            return supportsNativeNavigation ? .native : .classic
        }
    }
}
