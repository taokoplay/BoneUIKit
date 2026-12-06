import UIKit

/// 监听滑块的用户操作。只关心值的调用方也可以单独监听 `UIControl.Event.valueChanged`。
@MainActor @objc public protocol BoneSliderDelegate: AnyObject {
    /// 手指开始控制滑块，此时仍可读取触碰前的值。
    /// - Parameters:
    ///   - slider: 正在跟踪触摸的控件。
    ///   - value: 开始跟踪时的数值。
    @objc optional func sliderDidBeginSliding(_ slider: BoneSlider, value: CGFloat)

    /// 拖动、加减或辅助功能操作使数值发生变化。
    /// - Parameters:
    ///   - slider: 发生变化的控件。
    ///   - value: 操作后的数值。
    @objc optional func sliderDidSlide(_ slider: BoneSlider, value: CGFloat)

    /// 拖动正常结束，或一次数值步进已经完成。
    /// - Parameters:
    ///   - slider: 完成操作的控件。
    ///   - value: 操作结束时的数值。
    @objc optional func sliderDidEndSliding(_ slider: BoneSlider, value: CGFloat)

    /// 拖动被系统打断或因控件被禁用而取消，控件保留已发布的最后一个值。
    /// - Parameters:
    ///   - slider: 取消跟踪的控件。
    ///   - value: 中断时保留的数值。
    @objc optional func sliderDidCancelSliding(_ slider: BoneSlider, value: CGFloat)

    /// 用户切换了开关状态。
    /// - Parameters:
    ///   - slider: 开关模式的控件。
    ///   - on: 切换后是否开启。
    @objc optional func sliderTapGesture(_ slider: BoneSlider, on: Bool)

    /// 用户执行了重置操作，即使原值已经等于默认值也会调用一次。
    /// - Parameters:
    ///   - slider: 被重置的控件。
    ///   - value: 当前范围内的有效默认值。
    @objc optional func sliderDidReset(_ slider: BoneSlider, value: CGFloat)
}
