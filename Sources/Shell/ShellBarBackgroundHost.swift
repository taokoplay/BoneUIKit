import UIKit

@MainActor
final class ShellBarBackgroundHost {
    let view = ShellBackgroundView()
    private weak var container: UIView?
    private let extendsToStatusArea: Bool

    init(bar: UIView, container: UIView, priority: Int, extendsToStatusArea: Bool = false) {
        self.container = container
        self.extendsToStatusArea = extendsToStatusArea
        view.playbackPriority = priority
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        layout(in: bar)
    }

    func layout(in bar: UIView) {
        guard let parent = bar.superview else { return }
        let bounds = bar.bounds
        var frame = bar.convert(bounds, to: parent)
        if extendsToStatusArea, bounds.width > bounds.height, let container {
            let yInContainer = parent === container ? frame.minY : bar.convert(bounds, to: container).minY
            let top = max(0, min(container.safeAreaInsets.top, yInContainer - container.bounds.minY))
            frame.origin.y -= top
            frame.size.height += top
        }

        // A bar manages its own subviews. Keep the background immediately behind it as a sibling.
        let siblings = parent.subviews
        let isBehindBar = siblings.firstIndex(where: { $0 === bar }).map {
            $0 > 0 && siblings[$0 - 1] === view
        } ?? false
        if !isBehindBar { parent.insertSubview(view, belowSubview: bar) }
        if view.frame != frame { view.frame = frame }
        if view.isHidden != bar.isHidden { view.isHidden = bar.isHidden }
        else { ShellBackgroundPlaybackBudget.rebalance() }
    }

    static func navigationAppearance() -> UINavigationBarAppearance {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundEffect = nil
        appearance.backgroundColor = .clear
        appearance.shadowColor = .clear
        return appearance
    }

    static func tabAppearance() -> UITabBarAppearance {
        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundEffect = nil
        appearance.backgroundColor = .clear
        appearance.shadowColor = .clear
        return appearance
    }

    static func topScreen(in controller: UIViewController?) -> BoneViewController? {
        guard let controller = controller else { return nil }
        if let page = controller as? BoneViewController { return page }
        if let nav = controller as? UINavigationController { return topScreen(in: nav.topViewController) }
        if let tabs = controller as? UITabBarController { return topScreen(in: tabs.selectedViewController) }
        if let split = controller as? UISplitViewController { return topScreen(in: split.viewControllers.last) }
        return nil
    }
}

@MainActor
final class ShellNavigationBackgroundSnapshot {
    weak var controller: UIViewController?
    let standard: UINavigationBarAppearance?
    let edge: UINavigationBarAppearance?
    let compact: UINavigationBarAppearance?
    let compactEdge: UINavigationBarAppearance?
    init(controller: UIViewController) {
        self.controller = controller
        standard = controller.navigationItem.standardAppearance?.copy() as? UINavigationBarAppearance
        edge = controller.navigationItem.scrollEdgeAppearance?.copy() as? UINavigationBarAppearance
        compact = controller.navigationItem.compactAppearance?.copy() as? UINavigationBarAppearance
        compactEdge = controller.navigationItem.compactScrollEdgeAppearance?.copy() as? UINavigationBarAppearance
    }
    func restore() {
        controller?.navigationItem.standardAppearance = standard
        controller?.navigationItem.scrollEdgeAppearance = edge
        controller?.navigationItem.compactAppearance = compact
        controller?.navigationItem.compactScrollEdgeAppearance = compactEdge
    }
}
