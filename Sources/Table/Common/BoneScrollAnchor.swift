import UIKit

/// 由稳定业务 ID 与可见位置组成的锚点；不持有业务模型。
public struct BoneScrollAnchor<ItemID: Hashable> {
    public let itemID: ItemID
    /// 条目顶部相对可见内容顶部的偏移，单位 pt。
    public let offset: CGFloat

    public init(itemID: ItemID, offset: CGFloat) {
        self.itemID = itemID
        self.offset = offset
    }
}

@MainActor
public extension BoneTableView {
    /// 在修改数据前保存顶部可见行；identifier 可从 DiffableDataSource 或宿主模型取得。
    func captureScrollAnchor<ItemID: Hashable>(
        identifier: (IndexPath) -> ItemID?
    ) -> BoneScrollAnchor<ItemID>? {
        self.layoutIfNeeded()
        let viewport = self.bounds.inset(by: self.adjustedContentInset)
        let paths = (self.indexPathsForVisibleRows ?? [])
            .filter { self.rectForRow(at: $0).intersects(viewport) }
            .sorted { self.rectForRow(at: $0).minY < self.rectForRow(at: $1).minY }
        for path in paths {
            if let id = identifier(path) {
                return BoneScrollAnchor(itemID: id, offset: self.rectForRow(at: path).minY - self.contentOffset.y - self.adjustedContentInset.top)
            }
        }
        return nil
    }

    /// 数据和布局更新完成后恢复位置。条目已删除时返回 false，由宿主决定后备位置。
    @discardableResult
    func restoreScrollAnchor<ItemID: Hashable>(
        _ anchor: BoneScrollAnchor<ItemID>,
        indexPath: (ItemID) -> IndexPath?
    ) -> Bool {
        guard let path = indexPath(anchor.itemID), path.section >= 0, path.row >= 0,
              path.section < self.numberOfSections, path.row < self.numberOfRows(inSection: path.section) else { return false }
        self.layoutIfNeeded()
        self.setContentOffset(
            CGPoint(x: self.contentOffset.x, y: boneClampedOffset(
                self.rectForRow(at: path).minY - anchor.offset - self.adjustedContentInset.top, scrollView: self
            )), animated: false
        )
        return true
    }
}

@MainActor
public extension BoneCollectionView {
    func captureScrollAnchor<ItemID: Hashable>(
        identifier: (IndexPath) -> ItemID?
    ) -> BoneScrollAnchor<ItemID>? {
        self.layoutIfNeeded()
        let attributes = self.indexPathsForVisibleItems.compactMap { self.layoutAttributesForItem(at: $0) }
            .filter { $0.frame.intersects(self.bounds.inset(by: self.adjustedContentInset)) }
            .sorted { lhs, rhs in
                lhs.frame.minY == rhs.frame.minY ? lhs.indexPath < rhs.indexPath : lhs.frame.minY < rhs.frame.minY
            }
        for attribute in attributes {
            if let id = identifier(attribute.indexPath) {
                return BoneScrollAnchor(itemID: id, offset: attribute.frame.minY - self.contentOffset.y - self.adjustedContentInset.top)
            }
        }
        return nil
    }

    /// 此锚点用于纵向主滚动轴，不恢复混合分区内部的独立横向滚动位置。
    @discardableResult
    func restoreScrollAnchor<ItemID: Hashable>(
        _ anchor: BoneScrollAnchor<ItemID>,
        indexPath: (ItemID) -> IndexPath?
    ) -> Bool {
        guard let path = indexPath(anchor.itemID), path.section >= 0, path.item >= 0,
              path.section < self.numberOfSections, path.item < self.numberOfItems(inSection: path.section) else { return false }
        self.layoutIfNeeded()
        guard let attribute = self.layoutAttributesForItem(at: path) else { return false }
        self.setContentOffset(
            CGPoint(x: self.contentOffset.x, y: boneClampedOffset(
                attribute.frame.minY - anchor.offset - self.adjustedContentInset.top, scrollView: self
            )), animated: false
        )
        return true
    }
}

@MainActor
private func boneClampedOffset(_ value: CGFloat, scrollView: UIScrollView) -> CGFloat {
    let lower = -scrollView.adjustedContentInset.top
    let upper = max(lower, scrollView.contentSize.height - scrollView.bounds.height + scrollView.adjustedContentInset.bottom)
    return min(max(value, lower), upper)
}
