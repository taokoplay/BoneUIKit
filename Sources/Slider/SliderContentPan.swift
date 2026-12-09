import UIKit

/// 保留 UIControl 的触摸跟踪，仅协调 iOS 26 的全屏返回手势优先级。
@available(iOS 26.0, *)
final class SliderContentPan: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        maximumNumberOfTouches = 1
        delegate = self
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let slider = view as? BoneSlider, slider.canBeginSlide, contentPop != nil else { return false }
        let movement = translation(in: slider)
        return abs(movement.x) > abs(movement.y)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer === contentPop
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        preventedGestureRecognizer === contentPop
    }

    private var contentPop: UIGestureRecognizer? {
        var responder = view?.next
        while let current = responder {
            if let controller = current as? UIViewController,
               let navigation = (controller as? UINavigationController) ?? controller.navigationController {
                return navigation.interactiveContentPopGestureRecognizer
            }
            responder = current.next
        }
        return nil
    }
}
