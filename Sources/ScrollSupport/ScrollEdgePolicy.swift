import UIKit

/// 将列表的业务偏好与栏位的临时覆盖合成为 UIKit 的实际值。
@available(iOS 26.0, *)
@MainActor
package final class ScrollEdgePolicy {
    package static let top = ScrollEdgePolicy(effect: \.topEdgeEffect)
    package static let bottom = ScrollEdgePolicy(effect: \.bottomEdgeEffect)
    private final class Suppression {
        weak var owner: AnyObject?
        var preferredHidden: Bool

        init(owner: AnyObject, preferredHidden: Bool) {
            self.owner = owner
            self.preferredHidden = preferredHidden
        }
    }

    private let effect: KeyPath<UIScrollView, UIScrollEdgeEffect>
    private let suppressions = NSMapTable<UIScrollView, Suppression>(
        keyOptions: [.weakMemory, .objectPointerPersonality], valueOptions: .strongMemory
    )

    private init(effect: KeyPath<UIScrollView, UIScrollEdgeEffect>) {
        self.effect = effect
    }

    package func setPreferredHidden(_ hidden: Bool, on scrollView: UIScrollView) {
        let edgeEffect = scrollView[keyPath: effect]
        if let suppression = suppressions.object(forKey: scrollView), suppression.owner != nil {
            suppression.preferredHidden = hidden
            edgeEffect.isHidden = true
        } else {
            suppressions.removeObject(forKey: scrollView)
            edgeEffect.isHidden = hidden
        }
    }

    package func setSuppressed(_ suppressed: Bool, on scrollView: UIScrollView, by owner: AnyObject) {
        let current = suppressions.object(forKey: scrollView)
        guard suppressed || current != nil else { return }
        let edgeEffect = scrollView[keyPath: effect]
        if suppressed {
            if let current {
                current.owner = owner
            } else {
                let entry = Suppression(owner: owner, preferredHidden: edgeEffect.isHidden)
                suppressions.setObject(entry, forKey: scrollView)
            }
            if !edgeEffect.isHidden { edgeEffect.isHidden = true }
        } else if let current, current.owner === owner || current.owner == nil {
            suppressions.removeObject(forKey: scrollView)
            edgeEffect.isHidden = current.preferredHidden
        }
    }
}
