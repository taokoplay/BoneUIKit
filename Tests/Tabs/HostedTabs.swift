import UIKit
import XCTest
import BoneTabsKit

/// 把真实的控件放入窗口，让字体、布局方向、滚动和 UIControl 点击路径都参与测试。
@MainActor
final class HostedTabs {
    let view: BoneTabsView
    let window: UIWindow
    let scroll: UIScrollView
    let indicator: UIView

    init(_ view: BoneTabsView, width: CGFloat = 240, height: CGFloat = 44) throws {
        self.view = view
        let root = UIViewController()
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = root
        window.isHidden = false
        root.view.addSubview(view)
        view.frame = CGRect(x: 0, y: 80, width: width, height: height)
        window.layoutIfNeeded()
        view.layoutIfNeeded()
        scroll = try XCTUnwrap(view.subviews.compactMap { $0 as? UIScrollView }.first)
        indicator = try XCTUnwrap(scroll.subviews.first { type(of: $0) == UIView.self && !$0.isUserInteractionEnabled })
    }

    var buttons: [UIButton] { scroll.accessibilityElements?.compactMap { $0 as? UIButton } ?? [] }
    var installedButtons: [UIButton] { scroll.subviews.compactMap { $0 as? UIButton } }

    func tap(_ index: Int) {
        UIView.performWithoutAnimation { buttons[index].sendActions(for: .touchUpInside) }
        view.layoutIfNeeded()
    }
}
