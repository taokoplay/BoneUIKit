import UIKit

/// 在原生垂直流式布局的每一行中，将不同宽度的标签按 leading 边缘对齐。
///
/// 间距、分区边距及头尾尺寸沿用继承属性和 `UICollectionViewDelegateFlowLayout`。
/// 从右向左的界面从右边缘开始排列，横向滚动模式保留原生流式布局行为。
/// 原生布局负责换行和垂直位置，因此 delegate 应使用 `constrainedItemSize(_:forSection:)`
/// 校正超宽或无效尺寸后再返回，避免原生布局在生成属性前拒绝这些尺寸。
@MainActor
open class BoneTagFlowLayout: UICollectionViewFlowLayout {
    private var cachedItems: [UICollectionViewLayoutAttributes] = []
    private var cachedItemsByIndexPath: [IndexPath: UICollectionViewLayoutAttributes] = [:]

    /// 创建默认垂直滚动的标签布局。
    public override init() {
        super.init()
        self.scrollDirection = .vertical
    }

    /// 从归档恢复标签布局及其继承配置。
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    /// 水平位置已按实际界面方向计算，避免系统再次镜像。
    open override var flipsHorizontallyInOppositeLayoutDirection: Bool {
        return false
    }

    /// 将尺寸约束到指定分区的可用宽度；无效或小于 1 点的尺寸按 1 点处理。
    ///
    /// 在尺寸代理方法中调用本方法即可在原生换行之前约束超长单项。
    /// 尚未挂载集合视图时只校正尺寸的有效性，挂载后会同时应用实际宽度约束。
    public func constrainedItemSize(_ proposedSize: CGSize, forSection section: Int = 0) -> CGSize {
        let width = self.dimension(proposedSize.width)
        let height = self.dimension(proposedSize.height)
        guard let collectionView = self.collectionView else {
            return CGSize(width: width, height: height)
        }
        let geometry = self.sectionGeometry(section, in: collectionView)
        return CGSize(width: min(width, geometry.width), height: height)
    }

    /// 复制原生单元格属性，按分区重建 leading 对齐缓存。
    open override func prepare() {
        super.prepare()
        self.cachedItems.removeAll(keepingCapacity: true)
        self.cachedItemsByIndexPath.removeAll(keepingCapacity: true)
        guard self.scrollDirection == .vertical, let collectionView = self.collectionView else {
            return
        }
        let isRightToLeft = collectionView.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let rowTolerance = 0.5 / max(1, collectionView.traitCollection.displayScale)
        for section in 0..<collectionView.numberOfSections {
            let geometry = self.sectionGeometry(section, in: collectionView)
            let delegate = collectionView.delegate as? UICollectionViewDelegateFlowLayout
            let spacing = self.nonnegative(delegate?.collectionView?(
                collectionView, layout: self, minimumInteritemSpacingForSectionAt: section
            ) ?? self.minimumInteritemSpacing)
            var row: [UICollectionViewLayoutAttributes] = []
            var rowCenter: CGFloat?
            for item in 0..<collectionView.numberOfItems(inSection: section) {
                let indexPath = IndexPath(item: item, section: section)
                guard let attributes = super.layoutAttributesForItem(at: indexPath)?.copy()
                    as? UICollectionViewLayoutAttributes else {
                    continue
                }
                let center = attributes.frame.midY
                if let rowCenter = rowCenter, abs(center - rowCenter) > rowTolerance {
                    self.cache(row: row, geometry: geometry, spacing: spacing, isRightToLeft: isRightToLeft)
                    row.removeAll(keepingCapacity: true)
                }
                attributes.frame.size.width = min(self.dimension(attributes.frame.width), geometry.width)
                attributes.frame.size.height = self.dimension(attributes.frame.height)
                row.append(attributes)
                rowCenter = center
            }
            self.cache(row: row, geometry: geometry, spacing: spacing, isRightToLeft: isRightToLeft)
        }
    }

    /// 用最终缓存范围筛选单元格，确保局部矩形查询与逐项查询一致。
    open override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        let nativeAttributes = super.layoutAttributesForElements(in: rect) ?? []
        guard self.scrollDirection == .vertical else {
            return nativeAttributes.compactMap { $0.copy() as? UICollectionViewLayoutAttributes }
        }
        var attributes = nativeAttributes.filter { $0.representedElementCategory != .cell }.compactMap {
            $0.copy() as? UICollectionViewLayoutAttributes
        }
        attributes.append(contentsOf: self.cachedItems.filter { $0.frame.intersects(rect) }.compactMap {
            $0.copy() as? UICollectionViewLayoutAttributes
        })
        return attributes
    }

    /// 返回独立属性副本，避免调用方修改缓存或原生布局属性。
    open override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        if self.scrollDirection == .vertical {
            return self.cachedItemsByIndexPath[indexPath]?.copy() as? UICollectionViewLayoutAttributes
        }
        return super.layoutAttributesForItem(at: indexPath)?.copy() as? UICollectionViewLayoutAttributes
    }

    /// 保留原生头尾的定位、悬停和其他属性，同时返回副本。
    open override func layoutAttributesForSupplementaryView(
        ofKind elementKind: String,
        at indexPath: IndexPath
    ) -> UICollectionViewLayoutAttributes? {
        return super.layoutAttributesForSupplementaryView(ofKind: elementKind, at: indexPath)?.copy()
            as? UICollectionViewLayoutAttributes
    }

    /// 保留原生装饰视图属性，同时返回副本。
    open override func layoutAttributesForDecorationView(
        ofKind elementKind: String,
        at indexPath: IndexPath
    ) -> UICollectionViewLayoutAttributes? {
        return super.layoutAttributesForDecorationView(ofKind: elementKind, at: indexPath)?.copy()
            as? UICollectionViewLayoutAttributes
    }

    /// 在宽度变化时重建换行与对齐，同时保留原生的其他失效条件。
    open override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        return newBounds.width != self.collectionView?.bounds.width
            || super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }

    private struct SectionGeometry {
        let minX: CGFloat
        let width: CGFloat
    }

    private func cache(
        row: [UICollectionViewLayoutAttributes],
        geometry: SectionGeometry,
        spacing: CGFloat,
        isRightToLeft: Bool
    ) {
        guard !row.isEmpty else {
            return
        }
        let totalWidth = row.reduce(CGFloat.zero) { $0 + $1.frame.width }
        let gap = row.count > 1
            ? min(spacing, max(0, geometry.width - totalWidth) / CGFloat(row.count - 1))
            : 0
        var cursor = isRightToLeft ? geometry.minX + geometry.width : geometry.minX
        for attributes in row {
            if isRightToLeft {
                attributes.frame.origin.x = cursor - attributes.frame.width
                cursor = attributes.frame.minX - gap
            } else {
                attributes.frame.origin.x = cursor
                cursor = attributes.frame.maxX + gap
            }
            self.cachedItems.append(attributes)
            self.cachedItemsByIndexPath[attributes.indexPath] = attributes
        }
    }

    private func sectionGeometry(_ section: Int, in collectionView: UICollectionView) -> SectionGeometry {
        let delegate = collectionView.delegate as? UICollectionViewDelegateFlowLayout
        let insets = delegate?.collectionView?(
            collectionView, layout: self, insetForSectionAt: section
        ) ?? self.sectionInset
        let contentInsets = collectionView.adjustedContentInset
        let containerWidth = self.dimension(
            collectionView.bounds.width - contentInsets.left - contentInsets.right
        )
        let budget = max(0, containerWidth - 1)
        var left = min(self.nonnegative(insets.left), budget)
        var right = min(self.nonnegative(insets.right), budget)
        if left > budget - right {
            let scale = max(left, right)
            let totalWeight = left / scale + right / scale
            left = budget * (left / scale) / totalWeight
            right = budget - left
        }
        return SectionGeometry(minX: left, width: max(1, containerWidth - left - right))
    }

    private func dimension(_ value: CGFloat) -> CGFloat {
        return value.isFinite ? max(1, value) : 1
    }

    private func nonnegative(_ value: CGFloat) -> CGFloat {
        return value.isFinite ? max(0, value) : 0
    }
}
