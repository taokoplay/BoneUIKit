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
    let minus = UIImageView()
    let plus = UIImageView()
    private let markers = UIView()
    private(set) var markerViews: [UIView] = []
    private(set) var axis = SliderAxis()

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
            for (view, name) in [(minus, "BoneSliderMinus"), (plus, "BoneSliderPlus")] {
                view.image = UIImage(named: name, in: .module, compatibleWith: traitCollection)
                view.contentMode = .center
                view.clipsToBounds = true
                addSubview(view)
            }
        }
    }

    func apply(_ style: BoneSlider.Appearance, tint: UIColor) {
        track.backgroundColor = style.trackColor
        buffer.backgroundColor = style.bufferColor
        thumb.backgroundColor = style.thumbColor
        label.textColor = style.textColor
        label.font = style.valueFont ?? .preferredFont(forTextStyle: .caption1, compatibleWith: traitCollection)
        for view in markerViews { view.backgroundColor = style.markerColor }
        minus.backgroundColor = style.thumbColor
        plus.backgroundColor = style.thumbColor
        applyTint(style.progressColor ?? tint)
    }

    func applyTint(_ color: UIColor) {
        progress.backgroundColor = color
        minus.tintColor = color
        plus.tintColor = color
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
        let trackHeight = length(style.trackHeight, fallback: height, limit: height)
        let padding = length(style.padding, fallback: 2, limit: min(width, height) / 2)
        track.frame = CGRect(x: 0, y: (height - trackHeight) / 2, width: width, height: trackHeight)
        track.layer.cornerRadius = trackHeight / 2

        let innerWidth = max(0, width - 2 * padding)
        let innerHeight = max(0, height - 2 * padding)
        if slider.mode == .stepper {
            let buttonWidth = innerWidth / 3
            let first = CGRect(x: padding, y: padding, width: buttonWidth, height: innerHeight)
            let last = CGRect(x: width - padding - buttonWidth, y: padding, width: buttonWidth, height: innerHeight)
            minus.frame = rtl ? last : first
            plus.frame = rtl ? first : last
            minus.layer.cornerRadius = min(buttonWidth, innerHeight) / 2
            plus.layer.cornerRadius = minus.layer.cornerRadius
            minus.alpha = slider.value > slider.minimumValue ? 1 : 0.45
            plus.alpha = slider.value < slider.maximumValue ? 1 : 0.45
            label.frame = CGRect(x: first.maxX, y: 0, width: buttonWidth, height: height)
            return
        }

        let labelWidth = label.isHidden ? 0 : min(ceil(label.intrinsicContentSize.width) + 12, innerWidth / 2)
        let thumbWidth = length(style.thumbWidth, fallback: max(innerHeight, labelWidth), limit: innerWidth)
        let edge = padding + thumbWidth / 2
        axis = SliderAxis(left: edge, right: max(edge, width - edge), isRTL: rtl)
        thumb.frame = CGRect(x: axis.x(at: fraction) - thumbWidth / 2, y: padding, width: thumbWidth, height: innerHeight)
        thumb.layer.cornerRadius = min(thumbWidth, innerHeight) / 2
        label.frame = thumb.frame

        func barFrame(_ fraction: CGFloat) -> CGRect {
            let barWidth = width * fraction
            return CGRect(x: rtl ? width - barWidth : 0, y: 0, width: barWidth, height: trackHeight)
        }
        progress.frame = barFrame(fraction)
        buffer.frame = barFrame(slider.bufferProgress)
        markers.frame = bounds
        let diameter = min(6, trackHeight + 2, height, width)
        let geometry = MarkerGeometry(axis: axis, midY: height / 2, diameter: diameter)
        if slider.mode == .slide, geometry != lastMarkerGeometry {
            for (index, ratio) in slider.markerRatios.enumerated() {
                let marker = markerViews[index]
                let x = min(max(axis.x(at: ratio), diameter / 2), width - diameter / 2)
                marker.frame = CGRect(x: x - diameter / 2, y: (height - diameter) / 2, width: diameter, height: diameter)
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
