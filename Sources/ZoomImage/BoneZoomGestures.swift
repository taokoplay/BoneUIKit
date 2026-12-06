import UIKit

/// 保留 ParsingBook 的手势优先级：双击优先于单击，双指优先于关闭，放大时先滚动到顶部。
@MainActor
final class BoneZoomGestures: NSObject, UIGestureRecognizerDelegate {
    private weak var owner: BoneZoom?
    private let directPan = UIPanGestureRecognizer()
    private var edgeOrigin: CGPoint?
    private var ignoreScrollUntilNextPan = false

    init(owner: BoneZoom) { self.owner = owner }

    func install(handlesLongPress: Bool) {
        guard let owner else { return }
        let single = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        let double = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        double.numberOfTapsRequired = 2
        single.delegate = self
        double.delegate = self
        owner.addGestureRecognizer(single)
        owner.addGestureRecognizer(double)
        single.require(toFail: double)
        if handlesLongPress {
            let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed(_:)))
            press.delegate = self
            owner.addGestureRecognizer(press)
            single.require(toFail: press)
            double.require(toFail: press)
        }
        directPan.maximumNumberOfTouches = 1
        directPan.delegate = self
        directPan.addTarget(self, action: #selector(directPanned(_:)))
        owner.addGestureRecognizer(directPan)
        let scrollPan = owner.viewport.panGestureRecognizer
        scrollPan.require(toFail: directPan)
        scrollPan.addTarget(self, action: #selector(scrollPanned(_:)))
        owner.viewport.zoomWillBegin = { [weak self] in self?.zoomBegan() }
    }

    private var isPinching: Bool {
        guard let viewport = owner?.viewport else { return false }
        let state = viewport.pinchGestureRecognizer?.state
        return viewport.isZooming || state == .began || state == .changed
    }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let owner, owner.phase == .shown || owner.phase == .presenting, !isPinching else { return false }
        return recognizer !== directPan || owner.viewport.zoomScale <= owner.viewport.minimumZoomScale + 0.001
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        guard let pinch = owner?.viewport.pinchGestureRecognizer else { return false }
        return (recognizer === directPan && other === pinch) || (other === directPan && recognizer === pinch)
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let owner else { return false }
        return touch.view?.isDescendant(of: owner.closeButton) != true
    }

    @objc func tapped(_ recognizer: UITapGestureRecognizer) {
        guard let owner, !isPinching, owner.phase == .shown || owner.phase == .presenting else { return }
        if recognizer.numberOfTapsRequired == 1 {
            owner.dismiss()
        } else {
            owner.completeEntrance()
            owner.viewport.toggleZoom(at: recognizer.location(in: owner.viewport.imageView), animated: owner.animates)
        }
    }

    @objc func pressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, !isPinching, let owner else { return }
        owner.longPressed(at: recognizer.location(in: owner))
    }

    private func zoomBegan() {
        ignoreScrollUntilNextPan = true
        edgeOrigin = nil
        owner?.completeEntrance()
        owner?.cancelDrag(animated: false)
    }

    @objc func directPanned(_ recognizer: UIPanGestureRecognizer) {
        guard let owner else { return }
        if isPinching || recognizer.numberOfTouches > 1 { zoomBegan(); return }
        let delta = recognizer.translation(in: owner)
        switch recognizer.state {
        case .began:
            owner.beginDrag()
            owner.updateDrag(delta)
        case .changed: owner.updateDrag(delta)
        case .ended: owner.endDrag(delta, velocity: recognizer.velocity(in: owner))
        case .cancelled, .failed: owner.cancelDrag()
        default: break
        }
    }

    @objc func scrollPanned(_ recognizer: UIPanGestureRecognizer) {
        guard let owner else { return }
        if recognizer.state == .began {
            edgeOrigin = nil
            ignoreScrollUntilNextPan = false
        }
        if isPinching || recognizer.numberOfTouches > 1 { zoomBegan(); return }
        guard !ignoreScrollUntilNextPan else { return }
        let translation = recognizer.translation(in: owner)
        let velocity = recognizer.velocity(in: owner)
        switch recognizer.state {
        case .changed:
            if edgeOrigin == nil {
                let top = -owner.viewport.adjustedContentInset.top
                guard owner.phase == .shown, velocity.y > abs(velocity.x), owner.viewport.contentOffset.y <= top + 0.5 else { return }
                let overscroll = max(0, top - owner.viewport.contentOffset.y)
                edgeOrigin = CGPoint(x: translation.x, y: translation.y - overscroll)
                owner.beginDrag()
            }
            if let edgeOrigin { owner.updateDrag(delta(from: edgeOrigin, to: translation)) }
        case .ended:
            if let edgeOrigin { owner.endDrag(delta(from: edgeOrigin, to: translation), velocity: velocity) }
            edgeOrigin = nil
        case .cancelled, .failed:
            if edgeOrigin != nil { owner.cancelDrag() }
            edgeOrigin = nil
        default: break
        }
    }

    private func delta(from start: CGPoint, to end: CGPoint) -> CGPoint {
        CGPoint(x: end.x - start.x, y: end.y - start.y)
    }
}
