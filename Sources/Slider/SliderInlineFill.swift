import UIKit

/// 同一套文字与握把在轨道和填充上各画一层，由填充本身裁切前景层。
@MainActor final class SliderInlineFill {
    final class Overlay: UIView {
        let titleLabel = UILabel()
        let valueLabel = UILabel()
        let upperGrip = UIView()
        let lowerGrip = UIView()

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            for label in [titleLabel, valueLabel] {
                label.adjustsFontForContentSizeCategory = true
                label.lineBreakMode = .byTruncatingTail
                addSubview(label)
            }
            addSubview(upperGrip)
            addSubview(lowerGrip)
        }

        required init?(coder: NSCoder) { nil }

        func applyTextColor(_ color: UIColor) {
            titleLabel.textColor = color
            valueLabel.textColor = color
        }

        func applyGripColor(_ color: UIColor) {
            upperGrip.backgroundColor = color
            lowerGrip.backgroundColor = color
        }

        func setText(title: String?, value: String?) {
            if titleLabel.text != title { titleLabel.text = title }
            if valueLabel.text != value { valueLabel.text = value }
        }

        func position(title: CGRect, value: CGRect, upperGrip: CGRect, lowerGrip: CGRect, isRTL: Bool) {
            titleLabel.textAlignment = isRTL ? .right : .left
            valueLabel.textAlignment = isRTL ? .left : .right
            titleLabel.frame = title
            valueLabel.frame = value
            self.upperGrip.frame = upperGrip
            self.lowerGrip.frame = lowerGrip
            self.upperGrip.layer.cornerRadius = upperGrip.width / 2
            self.lowerGrip.layer.cornerRadius = lowerGrip.width / 2
        }

    }

    let idle = Overlay()
    let filled = Overlay()
    var isVisible: Bool { !idle.isHidden }
    private var defaultFontLayout: (height: CGFloat, category: UIContentSizeCategory)?
    private var gripColor: UIColor?

    init(track: UIView, progress: UIView) {
        track.insertSubview(idle, belowSubview: progress)
        progress.addSubview(filled)
    }

    func setVisible(_ visible: Bool) {
        idle.isHidden = !visible
        filled.isHidden = !visible
    }

    func applyText(_ color: UIColor, font: UIFont?, gripColor: UIColor?) {
        self.gripColor = gripColor
        idle.applyTextColor(color)
        idle.applyGripColor(gripColor ?? color)
        if let font {
            setFont(font)
            defaultFontLayout = nil
        }
    }

    private func setFont(_ font: UIFont) {
        for overlay in [idle, filled] {
            overlay.titleLabel.font = font
            overlay.valueLabel.font = font
        }
    }

    private func updateDefaultFont(trackHeight: CGFloat) {
        guard trackHeight > 0 else { return }
        let traits = idle.traitCollection
        let category = traits.preferredContentSizeCategory
        if defaultFontLayout?.height == trackHeight, defaultFontLayout?.category == category { return }
        // 系统字体的可见大写字高约为字号的七成，对应参考图中约 21% 的轨道高度。
        let baseFont = UIFont.systemFont(ofSize: max(1, trackHeight * 0.29))
        setFont(UIFontMetrics(forTextStyle: .footnote).scaledFont(for: baseFont, compatibleWith: traits))
        defaultFontLayout = (trackHeight, category)
    }

    func applyFill(_ fill: UIColor, over track: UIColor) {
        let foreground = UIColor { traits in
            Self.foreground(against: fill, over: track, traits: traits)
        }
        filled.applyTextColor(foreground)
        filled.applyGripColor(gripColor ?? foreground)
    }

    func render(progress: UIView, in bounds: CGRect, axis: SliderAxis, fraction: CGFloat, cornerRadius: CGFloat,
                inset: CGFloat, title: String?, value: String?, usesDefaultFont: Bool, reduceMotion: Bool) {
        let width = bounds.width
        let height = bounds.height
        if usesDefaultFont { updateDefaultFont(trackHeight: height) }
        // 在最小值收尽填充，在最大值补齐两端圆角。握把始终沿命中轴移动。
        let capWidth = min(2 * axis.left, width * fraction)
        let fillWidth = (axis.right - axis.left) * fraction + capWidth
        let fillX = axis.isRTL ? width - fillWidth : 0
        // 内缩的填充与轨道共用同一圆心，圆角同步减小，四周露出轨道轮廓。
        progress.frame = CGRect(x: fillX + inset, y: inset, width: max(0, fillWidth - 2 * inset),
                                height: max(0, height - 2 * inset))
        progress.layer.cornerRadius = max(0, min(cornerRadius, fillWidth / 2) - inset)
        idle.frame = bounds
        // RTL 中填充从右侧扩展，反向补偿可让文字在屏幕上保持原位。
        filled.frame = CGRect(x: -(fillX + inset), y: -inset, width: width, height: height)
        idle.setText(title: title, value: value)
        filled.setText(title: title, value: value)

        let textInset = min(width / 2, axis.left + 8)
        let available = width - 2 * textInset
        let hasTitle = title?.isEmpty == false
        let hasValue = value?.isEmpty == false
        let gap = hasTitle && hasValue ? min(8, available) : 0
        let valueLimit = hasTitle ? (available - gap) / 2 : available
        let valueWidth = hasValue ? min(ceil(idle.valueLabel.intrinsicContentSize.width), valueLimit) : 0
        let titleWidth = hasTitle ? min(ceil(idle.titleLabel.intrinsicContentSize.width), available - gap - valueWidth) : 0
        let titleX = axis.isRTL ? width - textInset - titleWidth : textInset
        let valueX = axis.isRTL ? textInset : width - textInset - valueWidth
        let titleFrame = CGRect(x: titleX, y: 0, width: titleWidth, height: height)
        let valueFrame = CGRect(x: valueX, y: 0, width: valueWidth, height: height)

        let gripX = axis.x(at: fraction)
        // 参考图中合拢的握把约为 9 × 68 px，轨道高 154 px。
        let stroke = min(width, height * 0.058)
        let split = max(separation(at: gripX, near: titleFrame, stroke: stroke, reduceMotion: reduceMotion),
                        separation(at: gripX, near: valueFrame, stroke: stroke, reduceMotion: reduceMotion))
        let lineHeight = height * 0.44
        let closedHeight = (lineHeight + stroke) / 2
        let closedOffset = (lineHeight - closedHeight) / 2
        let openOffset = min((height - stroke) / 2, max(lineHeight / 2, idle.titleLabel.font.lineHeight / 2 + stroke))
        let gripHeight = closedHeight + split * (stroke - closedHeight)
        let gripOffset = closedOffset + split * (openOffset - closedOffset)
        let gripLeft = gripX - stroke / 2
        let upper = CGRect(x: gripLeft, y: bounds.midY - gripOffset - gripHeight / 2, width: stroke, height: gripHeight)
        let lower = upper.offsetBy(dx: 0, dy: 2 * gripOffset)
        idle.position(title: titleFrame, value: valueFrame, upperGrip: upper, lowerGrip: lower, isRTL: axis.isRTL)
        filled.position(title: titleFrame, value: valueFrame, upperGrip: upper, lowerGrip: lower, isRTL: axis.isRTL)
    }

    private func separation(at x: CGFloat, near text: CGRect, stroke: CGFloat, reduceMotion: Bool) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let clearance = max(text.minX - x, x - text.maxX) - stroke / 2 - 1
        if reduceMotion { return clearance <= 0 ? 1 : 0 }
        return 1 - min(max(clearance / 6, 0), 1)
    }

    private nonisolated static func foreground(against fill: UIColor, over track: UIColor, traits: UITraitCollection) -> UIColor {
        func components(_ color: UIColor) -> (rgb: SIMD3<Double>, alpha: Double)? {
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            guard color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
            return (SIMD3(Double(red), Double(green), Double(blue)), Double(alpha))
        }
        guard let fill = components(fill), let track = components(track), let background = components(.systemBackground) else {
            return .label
        }
        let backing = track.rgb * track.alpha + background.rgb * (1 - track.alpha)
        let mixed = fill.rgb * fill.alpha + backing * (1 - fill.alpha)
        func linear(_ component: Double) -> Double {
            let channel = min(max(component, 0), 1)
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(mixed.x) + 0.7152 * linear(mixed.y) + 0.0722 * linear(mixed.z)
        // 0.179 是黑白前景对比度相等的相对亮度。
        return luminance > 0.179 ? .black : .white
    }
}
