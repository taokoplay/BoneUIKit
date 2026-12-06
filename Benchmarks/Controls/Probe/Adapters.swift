import BoneUIKit

enum Scenario: String, CaseIterable { case tabs, slide, stepper, toggle, zoom }
enum Implementation: String { case original, extracted }

struct UpdateControl {
    let view: UIView
    let update: (Int) -> Void
    let verify: (Int) -> Bool
}

struct Preview {
    let view: UIView
    let replace: (UIImage) -> Void
    let dismiss: () -> Void
}

@MainActor
func makeControl(_ scenario: Scenario, _ implementation: Implementation, frame: CGRect) -> UpdateControl {
    if scenario == .tabs {
        let titles = (0..<50).map { "Tab \($0 + 1)" }
        if implementation == .original {
            let v = BonePageView(frame: frame, styleType: .button)
            v.selectAction { _ in }
            v.titleArray = titles
            v.readData()
            return UpdateControl(view: v, update: { v.setSelectIndex(index: $0, isAnimation: false) },
                                 verify: { v.getButton(index: $0)?.isSelected == true })
        } else {
            let v = BoneUIKit.BoneTabsView(titles: titles)
            v.style = .capsule
            v.appearance.font = .boldSystemFont(ofSize: 16)
            v.onSelectionChanged = { _ in }
            v.frame = frame
            return UpdateControl(view: v, update: { v.select(index: $0, animated: false) },
                                 verify: { v.selectedIndex == $0 })
        }
    }
    let toggle = scenario == .toggle
    if implementation == .original {
        let mode: BoneSlider.Mode = toggle ? .switch : (scenario == .slide ? .slide : .pedometer)
        let v = BoneSlider(frame: frame, mode: mode, defaultValue: toggle ? 0 : 1)
        v.minValue = toggle ? 0 : 1
        v.maxValue = toggle ? 1 : 20
        v.stepValue = 1
        v.isShowValue = scenario != .toggle
        return UpdateControl(view: v, update: { v.setValue(CGFloat($0)) }, verify: { v.currentValue == CGFloat($0) })
    } else {
        let v = BoneUIKit.BoneSlider(frame: frame, mode: toggle ? .toggle : (scenario == .slide ? .slide : .stepper),
                                         defaultValue: toggle ? 0 : 1)
        v.setRange(minimum: toggle ? 0 : 1, maximum: toggle ? 1 : 20)
        v.stepValue = 1
        v.showsValue = scenario != .toggle
        // The original's setValue implicitly animates toggle updates only.
        return UpdateControl(view: v, update: { v.setValue(CGFloat($0), animated: toggle) },
                             verify: { v.currentValue == CGFloat($0) })
    }
}

@MainActor
func presentPreview(_ implementation: Implementation, image: UIImage, host: UIViewController,
                    source: UIImageView, full: CGRect, visible: CGRect) -> Preview {
    if implementation == .original {
        let v = BoneZoom.present(image: image, from: host,
            sourceGeometry: BoneZoomSourceGeometry(contentFrame: full, visibleFrame: visible), sourceView: source)
        return Preview(view: v, replace: v.replacePreviewImage, dismiss: v.dismiss)
    } else {
        let v = BoneUIKit.BoneZoom.present(image: image, from: host,
            sourceGeometry: BoneUIKit.BoneZoomSourceGeometry(contentFrame: full, visibleFrame: visible), sourceView: source)
        return Preview(view: v, replace: v.replacePreviewImage, dismiss: v.dismiss)
    }
}
