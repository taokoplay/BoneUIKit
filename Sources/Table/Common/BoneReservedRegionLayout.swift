import UIKit

/// 为固定状态或操作控件选择可用区域；连续滚动列表本身仍保留原生布局。
@MainActor
public enum BoneReservedRegionLayout {
    /// 返回避开当前活动保留区域的最大矩形；无区域可用时返回零矩形。
    ///
    /// 应在定位视图的 updateConstraints() 中调用，以便 UIKit 跟踪保留区域变化。
    /// frame 已包含系统交互 margins，不再重复添加。旧系统直接使用视图 bounds。
    public static func preferredRect(in view: UIView) -> CGRect {
        self.preferredRect(in: view.bounds, avoiding: self.activeFrames(in: view))
    }

    internal static func activeFrames(in view: UIView) -> [CGRect] {
        if #available(iOS 27.1, *) {
            return view.reservedRegions(kind: .division).filter { $0.isActive }.map { $0.frame }
                + view.reservedRegions(kind: .occlusion).filter { $0.isActive }.map { $0.frame }
        }
        return []
    }

    /// 使用同一坐标系的矩形计算；仅用于内部布局和确定性的几何回归。
    internal static func preferredRect(in bounds: CGRect, avoiding frames: [CGRect]) -> CGRect {
        guard self.isUsable(bounds) else { return .zero }
        var candidates = [bounds]
        for frame in frames where self.isUsable(frame) {
            let obstacle = frame.intersection(bounds)
            guard self.isUsable(obstacle) else { continue }
            var next: [CGRect] = []
            for candidate in candidates {
                let overlap = candidate.intersection(obstacle)
                guard self.isUsable(overlap) else {
                    if !next.contains(candidate) { next.append(candidate) }
                    continue
                }
                // 四条候选带可以互相重叠，但每条都不与障碍相交。
                // 保留整高/整宽候选，避免角落遮挡让可用空间被过度切碎。
                let pieces = [
                    CGRect(x: candidate.minX, y: candidate.minY, width: overlap.minX - candidate.minX, height: candidate.height),
                    CGRect(x: overlap.maxX, y: candidate.minY, width: candidate.maxX - overlap.maxX, height: candidate.height),
                    CGRect(x: candidate.minX, y: candidate.minY, width: candidate.width, height: overlap.minY - candidate.minY),
                    CGRect(x: candidate.minX, y: overlap.maxY, width: candidate.width, height: candidate.maxY - overlap.maxY)
                ]
                for piece in pieces where self.isUsable(piece) && !next.contains(piece) {
                    next.append(piece)
                }
            }
            candidates = next
            if candidates.isEmpty { return .zero }
        }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        return candidates.sorted { lhs, rhs in
            let leftArea = lhs.width * lhs.height
            let rightArea = rhs.width * rhs.height
            if abs(leftArea - rightArea) > 0.5 { return leftArea > rightArea }
            let leftDistance = self.distanceSquared(from: lhs, to: center)
            let rightDistance = self.distanceSquared(from: rhs, to: center)
            if abs(leftDistance - rightDistance) > 0.5 { return leftDistance < rightDistance }
            // 同面积且同距离时，固定选择底部/右侧，避免语言变化造成硬件区域镜像。
            if lhs.midY != rhs.midY { return lhs.midY > rhs.midY }
            return lhs.midX > rhs.midX
        }.first ?? .zero
    }

    private static func isUsable(_ rect: CGRect) -> Bool {
        !rect.isNull && rect.width > 0 && rect.height > 0
            && rect.minX.isFinite && rect.minY.isFinite && rect.maxX.isFinite && rect.maxY.isFinite
    }

    private static func distanceSquared(from rect: CGRect, to point: CGPoint) -> CGFloat {
        let x = rect.midX - point.x
        let y = rect.midY - point.y
        return x * x + y * y
    }
}
