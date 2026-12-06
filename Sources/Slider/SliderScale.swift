import CoreGraphics

/// 所有交互共用同一条刻度。下限是刻度原点，上限始终是可选值。
struct SliderScale {
    let minimum: CGFloat
    let maximum: CGFloat
    var step: CGFloat

    func clamped(_ value: CGFloat) -> CGFloat {
        min(max(value, minimum), maximum)
    }

    func fraction(of value: CGFloat) -> CGFloat {
        guard maximum > minimum else { return 0 }
        let value = clamped(value)
        let width = maximum - minimum
        if width.isFinite { return (value - minimum) / width }
        // 两端本身有限，但其差可能超过 CGFloat 的表示范围。
        return (value / 2 - minimum / 2) / (maximum / 2 - minimum / 2)
    }

    func value(at fraction: CGFloat) -> CGFloat {
        guard fraction > 0, maximum > minimum else { return minimum }
        guard fraction < 1 else { return maximum }
        let width = maximum - minimum
        let raw = width.isFinite
            ? minimum.addingProduct(width, fraction)
            : (1 - fraction) * minimum + fraction * maximum
        return snapped(raw)
    }

    func advanced(from value: CGFloat, increasing: Bool) -> CGFloat {
        guard increasing ? value < maximum : value > minimum else { return value }
        // 刻度比当前位置的浮点精度更细时，至少移动到相邻的可表示值。
        let neighbor = increasing ? value.nextUp : value.nextDown
        let proposed: CGFloat
        if let index = gridIndex(of: value) {
            let next = increasing ? index.rounded(.down) + 1 : index.rounded(.up) - 1
            proposed = minimum.addingProduct(step, next)
        } else {
            proposed = value + (increasing ? step : -step)
        }
        return clamped(increasing ? max(neighbor, proposed) : min(neighbor, proposed))
    }

    private func snapped(_ value: CGFloat) -> CGFloat {
        let value = clamped(value)
        guard value > minimum, value < maximum, let index = gridIndex(of: value) else { return value }
        let lower = clamped(minimum.addingProduct(step, index.rounded(.down)))
        let upper = clamped(minimum.addingProduct(step, index.rounded(.up)))
        return value - lower < upper - value ? lower : upper
    }

    private func gridIndex(of value: CGFloat) -> CGFloat? {
        let distance = value - minimum
        let index = distance.isFinite
            ? distance / step
            : (value / 2 - minimum / 2) / (step / 2)
        guard index.isFinite, index.ulp < 1 else { return nil }
        // 例如十进制 0.3 / 0.1 可能略小于 3，向下步进时不能停在原刻度。
        let whole = index.rounded()
        return abs(index - whole) <= min(0.25, 4 * index.ulp) ? whole : index
    }
}
