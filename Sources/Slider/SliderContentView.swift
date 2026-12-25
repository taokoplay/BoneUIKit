import UIKit

/// 布局、命中测试与标记点共用同一条滑块中心线。
struct SliderAxis: Equatable {
    var left: CGFloat = 0
    var right: CGFloat = 0
    var isRTL = false

    func x(at ratio: CGFloat) -> CGFloat {
        left + (isRTL ? 1 - ratio : ratio) * (right - left)
    }

    func ratio(at x: CGFloat) -> CGFloat? {
        guard right > left, x.isFinite else { return nil }
        let ratio = min(max((x - left) / (right - left), 0), 1)
        return isRTL ? 1 - ratio : ratio
    }
}

final class SliderContentView: UIView {
    let track = UIView()
    let buffer = UIView()
    let progress = UIView()
    let thumb = UIView()
    let label = UILabel()
    let minus = UIView()
    let plus = UIView()
    let minusIcon = UIImageView()
    let plusIcon = UIImageView()
    private let markers = UIView()
    private(set) var markerViews: [UIView] = []
    private(set) var axis = SliderAxis()
    private(set) var inlineFill: SliderInlineFill?
    var stepperGlassView: UIVisualEffectView? { trackGlass.view }
    var minusGlassView: UIVisualEffectView? { minusGlass.view }
    var plusGlassView: UIVisualEffectView? { plusGlass.view }
    private var trackGlass = GlassSurface()
    private var minusGlass = GlassSurface()
    private var plusGlass = GlassSurface()

    /// 材质层位于对应内容的下方，以便系统高光和符号透明度分别绘制。
    private struct GlassSurface {
        private(set) var view: UIVisualEffectView?
        private var tintColor: UIColor?

        @MainActor
        mutating func apply(enabled: Bool, tint: UIColor?, in host: UIView, below content: UIView) {
            guard #available(iOS 26.0, *), enabled else {
                view?.removeFromSuperview()
                view = nil
                tintColor = nil
                return
            }
            let surface: UIVisualEffectView
            if let existing = view {
                surface = existing
            } else {
                surface = UIVisualEffectView(effect: nil)
                surface.isUserInteractionEnabled = false
                surface.accessibilityElementsHidden = true
                host.insertSubview(surface, belowSubview: content)
                view = surface
            }
            if surface.effect == nil || tintColor != tint {
                let effect = UIGlassEffect(style: .regular)
                effect.isInteractive = false
                effect.tintColor = tint
                surface.effect = effect
                tintColor = tint
            }
        }

        @MainActor
        func layout(frame: CGRect, radius: CGFloat) {
            guard #available(iOS 26.0, *), let view else { return }
            view.frame = frame
            view.cornerConfiguration = .uniformCorners(radius: .fixed(radius))
        }
    }

    private struct MarkerGeometry: Equatable {
        let axis: SliderAxis
        let midY: CGFloat
        let diameter: CGFloat
    }
    private var lastMarkerGeometry: MarkerGeometry?

    func configure(for mode: BoneSlider.Mode) {
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        track.clipsToBounds = true
        addSubview(track)
        track.addSubview(buffer)
        track.addSubview(progress)
        addSubview(markers)
        addSubview(thumb)
        addSubview(label)
        label.textAlignment = .center
        label.adjustsFontForContentSizeCategory = true
        label.lineBreakMode = .byTruncatingTail
        thumb.isHidden = mode == .stepper
        markers.isHidden = mode != .slide
        buffer.isHidden = mode != .slide
        progress.isHidden = mode == .stepper

        if mode == .stepper {
            for (button, icon, name) in [(minus, minusIcon, "BoneSliderMinus"), (plus, plusIcon, "BoneSliderPlus")] {
                icon.image = UIImage(named: name, in: .module, compatibleWith: traitCollection)
                icon.contentMode = .scaleAspectFit
                button.clipsToBounds = true
                button.addSubview(icon)
                addSubview(button)
            }
        }
    }

    func apply(_ style: BoneSlider.Appearance, tint: UIColor, for mode: BoneSlider.Mode) {
        track.backgroundColor = style.trackColor
        buffer.backgroundColor = style.bufferColor
        thumb.backgroundColor = style.thumbColor
        label.textColor = style.textColor
        let useInlineFill = mode == .slide && style.slideStyle == .inlineFill
        let textStyle: UIFont.TextStyle = switch mode {
        case .stepper: .headline
        case .slide, .toggle: .caption1
        }
        label.font = style.valueFont ?? .preferredFont(forTextStyle: textStyle, compatibleWith: traitCollection)
        for view in markerViews { view.backgroundColor = style.markerColor }
        if mode == .stepper {
            applyStepperMaterial(style, reduceTransparency: UIAccessibility.isReduceTransparencyEnabled)
        }
        if mode == .slide {
            if useInlineFill != (inlineFill?.isVisible == true) {
                if useInlineFill, inlineFill == nil { inlineFill = SliderInlineFill(track: track, progress: progress) }
                inlineFill?.setVisible(useInlineFill)
                thumb.isHidden = useInlineFill
                label.alpha = useInlineFill ? 0 : 1
                progress.clipsToBounds = useInlineFill
                track.layer.cornerCurve = useInlineFill ? .continuous : .circular
                progress.layer.cornerCurve = track.layer.cornerCurve
            }
            if useInlineFill {
                inlineFill?.applyText(style.textColor, font: style.valueFont,
                                      gripColor: style.inlineFillGripColor)
            }
        }
        applyTint(style.progressColor ?? tint)
    }

    func applyStepperMaterial(_ style: BoneSlider.Appearance, reduceTransparency: Bool) {
        trackGlass.apply(enabled: !reduceTransparency && style.stepperMaterial == .liquidGlass,
                         tint: style.trackColor, in: self, below: track)

        let buttonsRequestGlass = !reduceTransparency && style.stepperButtonMaterial == .liquidGlass
        // 默认使用原生玻璃的无着色外观，自定义按钮色可作为玻璃着色。
        let buttonTint = style.thumbColor == .systemBackground ? nil : style.thumbColor
        minusGlass.apply(enabled: buttonsRequestGlass, tint: buttonTint, in: self, below: minus)
        plusGlass.apply(enabled: buttonsRequestGlass, tint: buttonTint, in: self, below: plus)

        track.backgroundColor = stepperGlassView == nil ? style.trackColor : .clear
        let solidButtonColor = stepperGlassView == nil
            ? style.thumbColor : style.thumbColor.withAlphaComponent(style.thumbColor.cgColor.alpha * 0.45)
        let buttonColor = plusGlassView == nil ? solidButtonColor : .clear
        minus.backgroundColor = buttonColor
        plus.backgroundColor = buttonColor
    }

    func applyTint(_ color: UIColor) {
        progress.backgroundColor = color
        minusIcon.tintColor = color
        plusIcon.tintColor = color
        if let inlineFill, inlineFill.isVisible, let trackColor = track.backgroundColor {
            inlineFill.applyFill(color, over: trackColor)
        }
    }

    func syncMarkers(count: Int, color: UIColor) {
        while markerViews.count < count {
            let marker = UIView()
            marker.backgroundColor = color
            markers.addSubview(marker)
            markerViews.append(marker)
        }
        for (index, marker) in markerViews.enumerated() { marker.isHidden = index >= count }
        lastMarkerGeometry = nil
    }

    func render(_ slider: BoneSlider, fraction: CGFloat) {
        let style = slider.appearance
        let rtl = slider.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let width = bounds.width
        let height = bounds.height
        let defaultTrackHeight: CGFloat = slider.mode == .stepper ? 40 : height
        let trackHeight = length(style.trackHeight, fallback: defaultTrackHeight, limit: height)
        let padding = length(style.padding, fallback: 2, limit: min(width, height) / 2)
        track.frame = CGRect(x: 0, y: (height - trackHeight) / 2, width: width, height: trackHeight)
        let activeInlineFill = inlineFill?.isVisible == true ? inlineFill : nil
        let trackRadius: CGFloat
        if slider.mode == .stepper {
            let maximumRadius = min(width, trackHeight) / 2
            trackRadius = length(style.stepperCornerRadius, fallback: maximumRadius, limit: maximumRadius)
        } else {
            trackRadius = activeInlineFill == nil ? trackHeight / 2 : min(trackHeight / 3, width / 2)
        }
        track.layer.cornerRadius = trackRadius

        let innerWidth = max(0, width - 2 * padding)
        if slider.mode == .stepper {
            let borderWidth = length(style.stepperBorderWidth, fallback: 0, limit: min(width, trackHeight) / 2)
            track.layer.borderWidth = borderWidth
            track.layer.borderColor = borderWidth > 0 ? UIColor.separator.resolvedColor(with: traitCollection).cgColor : nil
            trackGlass.layout(frame: track.frame, radius: trackRadius)
            let usesGlass = stepperGlassView != nil || plusGlassView != nil
            // 原生材质按完整透明度合成，禁用状态由数字和按钮符号反馈。
            alpha = slider.isEnabled || usesGlass ? 1 : 0.45
            let disabledAlpha: CGFloat = slider.isEnabled || !usesGlass ? 1 : 0.45
            label.alpha = disabledAlpha
            let buttonWidth = innerWidth / 3
            let buttonInset = min(padding, trackHeight / 2)
            let buttonHeight = trackHeight - 2 * buttonInset
            let buttonY = track.frame.minY + buttonInset
            let first = CGRect(x: padding, y: buttonY, width: buttonWidth, height: buttonHeight)
            let last = CGRect(x: width - padding - buttonWidth, y: buttonY, width: buttonWidth, height: buttonHeight)
            minus.frame = rtl ? last : first
            plus.frame = rtl ? first : last
            let maximumButtonRadius = min(buttonWidth, buttonHeight) / 2
            let buttonRadius = min(maximumButtonRadius, max(0, trackRadius - buttonInset))
            minusGlass.layout(frame: minus.frame, radius: buttonRadius)
            plusGlass.layout(frame: plus.frame, radius: buttonRadius)
            let iconSide = min(18, buttonWidth, buttonHeight)
            for (button, icon) in [(minus, minusIcon), (plus, plusIcon)] {
                button.layer.cornerRadius = buttonRadius
                icon.bounds.size = CGSize(width: iconSide, height: iconSide)
                icon.center = CGPoint(x: button.bounds.midX, y: button.bounds.midY)
            }
            minus.alpha = disabledAlpha * (slider.value > slider.minimumValue ? 1 : 0.45)
            plus.alpha = disabledAlpha * (slider.value < slider.maximumValue ? 1 : 0.45)
            label.frame = CGRect(x: first.maxX, y: 0, width: buttonWidth, height: height)
            return
        }

        let innerHeight = max(0, height - 2 * padding)
        let bufferWidth = slider.bufferProgress * width

        func barFrame(width barWidth: CGFloat) -> CGRect {
            CGRect(x: rtl ? width - barWidth : 0, y: 0, width: barWidth, height: trackHeight)
        }

        if let activeInlineFill {
            let edge = min(width / 2, padding + min(10, trackHeight / 4))
            axis = SliderAxis(left: edge, right: width - edge, isRTL: rtl)
            let hitWidth = length(style.thumbWidth, fallback: 24, limit: width)
            thumb.frame = CGRect(x: axis.x(at: fraction) - hitWidth / 2, y: 0, width: hitWidth, height: height)
            let inset = length(style.inlineFillProgressInset, fallback: 0, limit: min(width, trackHeight) / 2)
            activeInlineFill.render(progress: progress, in: track.bounds, axis: axis, fraction: fraction,
                                    cornerRadius: trackRadius, inset: inset, title: slider.slideTitle,
                                    value: slider.showsValue ? label.text : nil, usesDefaultFont: style.valueFont == nil,
                                    reduceMotion: UIAccessibility.isReduceMotionEnabled)
            // 缓冲层沿用已完成填充的内缩与圆角，露出轨道轮廓。
            let bufferX = (rtl ? width - bufferWidth : 0) + inset
            buffer.frame = CGRect(x: bufferX, y: inset, width: max(0, bufferWidth - 2 * inset),
                                  height: max(0, trackHeight - 2 * inset))
            buffer.layer.cornerRadius = max(0, min(trackRadius, bufferWidth / 2) - inset)
        } else {
            let labelWidth = label.isHidden ? 0 : min(ceil(label.intrinsicContentSize.width) + 12, innerWidth / 2)
            let thumbWidth = length(style.thumbWidth, fallback: max(innerHeight, labelWidth), limit: innerWidth)
            let edge = padding + thumbWidth / 2
            axis = SliderAxis(left: edge, right: max(edge, width - edge), isRTL: rtl)
            thumb.frame = CGRect(x: axis.x(at: fraction) - thumbWidth / 2, y: padding, width: thumbWidth, height: innerHeight)
            thumb.layer.cornerRadius = min(thumbWidth, innerHeight) / 2
            label.frame = thumb.frame

            // 让已完成轨道的圆头在按钮前方留出和上下相同的距离。
            let verticalInset = max(0, thumb.frame.minY - track.frame.minY)
            let thumbExtent = rtl ? width - thumb.frame.minX : thumb.frame.maxX
            let fillWidth: CGFloat = switch fraction {
            case 0: 0
            case 1: width
            default: min(width, thumbExtent + verticalInset)
            }
            progress.frame = barFrame(width: fillWidth)
            progress.layer.cornerRadius = min(trackRadius, thumb.layer.cornerRadius + verticalInset, fillWidth / 2)
            buffer.frame = barFrame(width: bufferWidth)
            buffer.layer.cornerRadius = min(trackRadius, thumb.layer.cornerRadius + verticalInset,
                                           bufferWidth / 2)
        }

        markers.frame = bounds
        // 填充样式的标记靠下，为轨道中央的文字和握把留出空间。
        let diameter = activeInlineFill == nil ? min(6, trackHeight + 2, height, width) : min(3, trackHeight / 5, width)
        let markerY = activeInlineFill == nil ? height / 2 : track.frame.minY + trackHeight * 0.84
        let geometry = MarkerGeometry(axis: axis, midY: markerY, diameter: diameter)
        if slider.mode == .slide, geometry != lastMarkerGeometry {
            for (index, ratio) in slider.markerRatios.enumerated() {
                let marker = markerViews[index]
                let x = min(max(axis.x(at: ratio), diameter / 2), width - diameter / 2)
                marker.frame = CGRect(x: x - diameter / 2, y: markerY - diameter / 2, width: diameter, height: diameter)
                marker.layer.cornerRadius = diameter / 2
            }
            lastMarkerGeometry = geometry
        }
    }


    private func length(_ proposed: CGFloat?, fallback: CGFloat, limit: CGFloat) -> CGFloat {
        let value = proposed.flatMap { $0.isFinite ? $0 : nil } ?? fallback
        return min(max(0, value), limit)
    }
}
