import BoneUIKit

/// 供独立消费工程编译链接的示例，覆盖公开控件与 UIKit 扩展。
/// - Parameters:
///   - page: 承载列表与预览的 Shell 页面。
///   - thumbnail: 用于图片转场和几何测量的来源视图。
///   - image: 要预览的图像。
@MainActor
public func exerciseComponents(on page: BoneViewController, thumbnail: UIImageView, image: UIImage) {
    let table = BoneTableView(frame: .zero, style: .insetGrouped)
    page.registerPrimaryScrollView(table)
    let tabs = BoneTabsView(titles: ["目录", "书签"], style: .capsule)
    tabs.select(index: 1, animated: false)
    let slider: BoneUIKit.BoneSlider = BoneSlider(mode: .slide)
    slider.setRange(minimum: 12, maximum: 32)
    slider.setValue(18)
    let control: BoneUIKit.BoneSwitch = BoneSwitch()
    control.setOn(true, animated: false)
    let geometry: BoneUIKit.BoneZoomSourceGeometry? = thumbnail.boneZoomSourceGeometry(in: page.view)
    BoneZoom.present(image: image, from: page, sourceGeometry: geometry, sourceView: thumbnail).dismiss()
}
