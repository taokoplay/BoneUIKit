import UIKit

/// 只处理可用尺寸变化，不接管数据、代理、选择状态或输入值。
@MainActor
internal final class BoneViewportCoordinator {
    internal var isEnabled = true {
        didSet { if !self.isEnabled { self.cancelPendingResize() } }
    }

    private struct Snapshot {
        let anchor: BoneScrollAnchor<IndexPath>
        let itemHeight: CGFloat
        let sectionCounts: [Int]

        func offset(for height: CGFloat) -> CGFloat {
            guard self.anchor.offset < 0, self.itemHeight > 0, height.isFinite, height > 0 else { return self.anchor.offset }
            return -min(1, max(0, -self.anchor.offset / self.itemHeight)) * height
        }
    }

    private weak var scrollView: UIScrollView?
    private var snapshot: Snapshot?
    private var pendingSize: CGSize?
    private var preferredItem: IndexPath?
    private var restoredOffset: CGPoint?
    private var needsFocusVisibility = false
    private var restoring = false
    private var reservedFrames: [CGRect] = []

    internal init(scrollView: UIScrollView) {
        self.scrollView = scrollView
    }

    internal func prepareForResize(to bounds: CGRect) {
        guard let scrollView, self.isEnabled, !self.restoring,
              scrollView.bounds.size != bounds.size,
              bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else { return }
        self.pendingSize = bounds.size
        self.needsFocusVisibility = true
        guard self.snapshot == nil, scrollView.window != nil,
              !scrollView.isTracking, !scrollView.isDragging, !scrollView.isDecelerating else { return }
        if let table = scrollView as? UITableView {
            let viewport = table.bounds.inset(by: table.adjustedContentInset)
            let paths = (table.indexPathsForVisibleRows ?? []).filter { table.rectForRow(at: $0).intersects(viewport) }
                .sorted { table.rectForRow(at: $0).minY < table.rectForRow(at: $1).minY }
            guard let path = self.anchorPath(in: paths) else { return }
            let frame = table.rectForRow(at: path)
            self.snapshot = Snapshot(
                anchor: BoneScrollAnchor(itemID: path, offset: frame.minY - table.contentOffset.y - table.adjustedContentInset.top),
                itemHeight: frame.height, sectionCounts: self.sectionCounts(in: table)
            )
        } else if let collection = scrollView as? UICollectionView {
            if let flow = collection.collectionViewLayout as? UICollectionViewFlowLayout, flow.scrollDirection == .horizontal { return }
            let viewport = collection.bounds.inset(by: collection.adjustedContentInset)
            let attributes = collection.indexPathsForVisibleItems.compactMap { collection.layoutAttributesForItem(at: $0) }
                .filter { $0.frame.intersects(viewport) }
                .sorted { $0.frame.minY == $1.frame.minY ? $0.indexPath < $1.indexPath : $0.frame.minY < $1.frame.minY }
            guard let path = self.anchorPath(in: attributes.map(\.indexPath)),
                  let frame = attributes.first(where: { $0.indexPath == path })?.frame else { return }
            self.snapshot = Snapshot(
                anchor: BoneScrollAnchor(itemID: path, offset: frame.minY - collection.contentOffset.y - collection.adjustedContentInset.top),
                itemHeight: frame.height, sectionCounts: self.sectionCounts(in: collection)
            )
        }
    }

    /// 同一次尺寸往返保持同一条目；业务或用户真正滚动后重新选择锚点。
    internal func contentOffsetDidChange() {
        guard !self.restoring, self.pendingSize == nil, let scrollView, let offset = self.restoredOffset else { return }
        if abs(offset.y - scrollView.contentOffset.y) > 1 || abs(offset.x - scrollView.contentOffset.x) > 1 {
            self.preferredItem = nil
            self.restoredOffset = nil
        }
    }

    /// 在 updateConstraints 中读取，交由 UIKit 跟踪区域变化。
    internal func updateReservedRegions() {
        guard let scrollView else { return }
        let frames = BoneReservedRegionLayout.activeFrames(in: scrollView)
        if frames != self.reservedFrames {
            self.reservedFrames = frames
            self.needsFocusVisibility = true
            scrollView.setNeedsLayout()
        }
    }

    internal func cancelPendingResize() {
        self.snapshot = nil
        self.pendingSize = nil
        self.preferredItem = nil
        self.restoredOffset = nil
        self.needsFocusVisibility = false
    }

    /// 在原生列表完成目标尺寸的布局后执行一次，KVO 的视觉更新不消费锚点。
    internal func didLayoutContent() {
        guard let scrollView, self.isEnabled, !self.restoring else { return }
        if let size = self.pendingSize, size != scrollView.bounds.size { return }
        let snapshot = self.snapshot
        guard snapshot != nil || self.needsFocusVisibility else { return }
        self.snapshot = nil
        self.pendingSize = nil
        self.needsFocusVisibility = false
        guard !scrollView.isTracking, !scrollView.isDragging, !scrollView.isDecelerating else { return }
        self.restoring = true
        defer { self.restoring = false }
        if let focused = self.firstResponder(in: scrollView), focused !== scrollView {
            self.preferredItem = nil
            self.restoredOffset = nil
            self.keepVisible(focused, in: scrollView)
            return
        }
        guard let snapshot, snapshot.sectionCounts == self.sectionCounts(in: scrollView) else { return }
        let path = snapshot.anchor.itemID
        let restored: Bool
        if let table = scrollView as? BoneTableView {
            let anchor = BoneScrollAnchor(itemID: path, offset: snapshot.offset(for: table.rectForRow(at: path).height))
            restored = table.restoreScrollAnchor(anchor) { $0 }
        } else if let collection = scrollView as? BoneCollectionView,
                  let frame = collection.layoutAttributesForItem(at: path)?.frame {
            let anchor = BoneScrollAnchor(itemID: path, offset: snapshot.offset(for: frame.height))
            restored = collection.restoreScrollAnchor(anchor) { $0 }
        } else {
            restored = false
        }
        if restored {
            self.preferredItem = path
            self.restoredOffset = scrollView.contentOffset
        }
    }

    private func anchorPath(in paths: [IndexPath]) -> IndexPath? {
        if let preferred = self.preferredItem, paths.contains(preferred) { return preferred }
        return paths.first
    }

    private func keepVisible(_ focused: UIView, in scrollView: UIScrollView) {
        let frame = focused.convert(focused.bounds, to: scrollView)
        guard !frame.isEmpty else { return }
        scrollView.scrollRectToVisible(frame, animated: false)
        let viewport = scrollView.bounds.inset(by: scrollView.adjustedContentInset)
        let regions = BoneReservedRegionLayout.activeFrames(in: scrollView)
        guard regions.contains(where: { $0.intersects(frame) }) else { return }
        let usable = BoneReservedRegionLayout.preferredRect(in: viewport, avoiding: regions)
        // 纵向列表只调整纵向滚动，跨列控件的横向重排由宿主自定义内容负责。
        guard usable.width >= frame.width, usable.height >= frame.height,
              usable.minX <= frame.minX, usable.maxX >= frame.maxX else { return }
        var offset = scrollView.contentOffset.y
        if frame.minY < usable.minY { offset += frame.minY - usable.minY }
        if frame.maxY > usable.maxY { offset += frame.maxY - usable.maxY }
        let minimum = -scrollView.adjustedContentInset.top
        let maximum = max(minimum, scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom)
        offset = min(maximum, max(minimum, offset))
        if abs(offset - scrollView.contentOffset.y) > 0.5 {
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: offset), animated: false)
        }
    }

    private func firstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder { return view }
        for child in view.subviews {
            if let responder = self.firstResponder(in: child) { return responder }
        }
        return nil
    }

    private func sectionCounts(in view: UIScrollView) -> [Int] {
        if let table = view as? UITableView { return (0..<table.numberOfSections).map { table.numberOfRows(inSection: $0) } }
        if let collection = view as? UICollectionView { return (0..<collection.numberOfSections).map { collection.numberOfItems(inSection: $0) } }
        return []
    }
}
