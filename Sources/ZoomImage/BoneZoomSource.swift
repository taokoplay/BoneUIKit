import UIKit
import ObjectiveC

/// 两个预览可以同时借用同一个缩略图，最后离开的实例才恢复最初的隐藏状态。
@MainActor
private final class SourceVisibility {
    private static var key: UInt8 = 0
    private weak var view: UIImageView?
    private let originalHidden: Bool
    private var count = 0

    private init(_ view: UIImageView) {
        self.view = view
        originalHidden = view.isHidden
    }

    static func acquire(_ view: UIImageView) -> SourceVisibility {
        let visibility = objc_getAssociatedObject(view, &key) as? SourceVisibility ?? SourceVisibility(view)
        objc_setAssociatedObject(view, &key, visibility, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        visibility.count += 1
        view.isHidden = true
        return visibility
    }

    func release() {
        count -= 1
        guard count == 0, let view else { return }
        objc_setAssociatedObject(view, &Self.key, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        view.isHidden = originalHidden
    }
}

@MainActor
final class BoneZoomSource {
    private weak var view: UIImageView?
    private weak var originalParent: UIView?
    private let hadView: Bool
    private let originalImageID: ObjectIdentifier?
    private let provided: BoneZoomSourceGeometry?
    private var visibility: SourceVisibility?
    private var observation: NSKeyValueObservation?

    init(view: UIImageView?, provided: BoneZoomSourceGeometry?, container: UIView) {
        self.view = view
        self.provided = provided
        hadView = view != nil
        originalParent = view?.superview
        originalImageID = view?.image.map(ObjectIdentifier.init)
        guard let view, view.sharesZoomHierarchy(with: container) else { return }
        visibility = SourceVisibility.acquire(view)
        observation = view.observe(\.image) { [weak self] view, _ in
            MainActor.assumeIsolated {
                guard let self, view.image.map(ObjectIdentifier.init) != self.originalImageID else { return }
                // UIKit 在设置图片的主线程同步回调，单元格换图时归还可见性。
                self.release()
            }
        }
    }

    deinit {
        // 离屏宿主销毁时，即使 UIKit 没有可见窗口回调，也归还借用。
        if let visibility { Task { @MainActor in visibility.release() } }
    }

    func geometry(in overlay: UIView, container: UIView) -> BoneZoomSourceGeometry? {
        if hadView {
            guard visibility != nil, let view, view.superview === originalParent,
                  view.image.map(ObjectIdentifier.init) == originalImageID,
                  view.sharesZoomHierarchy(with: container) else {
                return nil
            }
        }
        guard let geometry = provided ?? view?.boneZoomSourceGeometry(in: container), geometry.isVisible else { return nil }
        let local = BoneZoomSourceGeometry(contentFrame: overlay.convert(geometry.contentFrame, from: container),
                                           visibleFrame: overlay.convert(geometry.visibleFrame, from: container).intersection(overlay.bounds))
        return local.isVisible ? local : nil
    }

    func release() {
        observation?.invalidate()
        observation = nil
        let borrowed = visibility
        visibility = nil
        borrowed?.release()
    }
}
