import UIKit

/// 描述混合组合布局中各分区的排列方式。
public enum BoneCollectionSection {
    /// 按指定列数和固定高度排列单元格。
    case grid(columns: Int, itemHeight: CGFloat)
    /// 按固定尺寸连续横向滚动单元格。
    case horizontal(itemWidth: CGFloat, itemHeight: CGFloat)
    /// 使用预估高度，让单元格通过自适应尺寸确定实际高度。
    case list(estimatedHeight: CGFloat)
}

/// 根据集合视图实际可用宽度创建常用组合布局。
///
/// 尺寸至少为 1 点，非有限尺寸回退到 1 点，负数或非有限间距、边距按 0 处理。
/// 水平边距与列间距会按容器宽度缩减，确保极窄容器也不会生成负尺寸。
@MainActor
public enum BoneCollectionLayouts {
    /// 创建固定列数网格；容器不足以容纳每列 1 点时会减少列数。
    public static func grid(
        columns: Int = 2,
        itemHeight: CGFloat = 120,
        spacing: CGFloat = 12,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(
            top: 16, leading: 16, bottom: 16, trailing: 16
        )
    ) -> UICollectionViewCompositionalLayout {
        return BoneContainerCompositionalLayout { _, environment in
            return self.gridSection(
                columns: columns,
                itemHeight: itemHeight,
                spacing: spacing,
                geometry: self.geometry(in: environment, insets: insets)
            )
        }
    }

    /// 创建随容器宽度调整列数的网格；宽高比表示单元格宽度除以高度。
    public static func adaptiveGrid(
        minimumItemWidth: CGFloat = 140,
        aspectRatio: CGFloat = 1,
        spacing: CGFloat = 12,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(
            top: 16, leading: 16, bottom: 16, trailing: 16
        )
    ) -> UICollectionViewCompositionalLayout {
        return BoneContainerCompositionalLayout { _, environment in
            let geometry = self.geometry(in: environment, insets: insets)
            let minimumWidth = self.dimension(minimumItemWidth)
            let gap = self.nonnegative(spacing)
            let additionalColumns = max(0, geometry.width - minimumWidth) / (minimumWidth + gap)
            let columns: Int
            if additionalColumns.isFinite && additionalColumns < CGFloat(Int.max - 1) {
                columns = Int(additionalColumns.rounded(.down)) + 1
            } else {
                columns = 1
            }
            let metrics = self.gridMetrics(columns: columns, spacing: gap, width: geometry.width)
            let ratio = aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : 1
            return self.gridSection(
                columns: metrics.columns,
                itemHeight: self.dimension(metrics.itemWidth / ratio),
                spacing: gap,
                geometry: geometry
            )
        }
    }

    /// 创建预估高度列表；单元格的约束或自适应尺寸决定最终高度。
    public static func list(
        estimatedHeight: CGFloat = 56,
        spacing: CGFloat = 8,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(
            top: 16, leading: 16, bottom: 16, trailing: 16
        )
    ) -> UICollectionViewCompositionalLayout {
        return BoneContainerCompositionalLayout { _, environment in
            return self.listSection(
                estimatedHeight: estimatedHeight,
                spacing: spacing,
                geometry: self.geometry(in: environment, insets: insets)
            )
        }
    }

    /// 按数组顺序创建不同排列方式的分区；数据源分区应与数组一一对应。
    public static func mixed(
        _ sections: [BoneCollectionSection],
        spacing: CGFloat = 12,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(
            top: 16, leading: 16, bottom: 16, trailing: 16
        )
    ) -> UICollectionViewCompositionalLayout {
        return BoneContainerCompositionalLayout { sectionIndex, environment in
            guard sections.indices.contains(sectionIndex) else {
                return nil
            }
            let geometry = self.geometry(in: environment, insets: insets)
            switch sections[sectionIndex] {
            case let .grid(columns, itemHeight):
                return self.gridSection(
                    columns: columns,
                    itemHeight: itemHeight,
                    spacing: spacing,
                    geometry: geometry
                )
            case let .horizontal(itemWidth, itemHeight):
                return self.horizontalSection(
                    itemWidth: itemWidth,
                    itemHeight: itemHeight,
                    spacing: spacing,
                    geometry: geometry
                )
            case let .list(estimatedHeight):
                return self.listSection(
                    estimatedHeight: estimatedHeight,
                    spacing: spacing,
                    geometry: geometry
                )
            }
        }
    }

    private struct SectionGeometry {
        let width: CGFloat
        let insets: NSDirectionalEdgeInsets
    }

    private struct GridMetrics {
        let columns: Int
        let itemWidth: CGFloat
        let spacing: CGFloat
    }

    private static func gridSection(
        columns: Int,
        itemHeight: CGFloat,
        spacing: CGFloat,
        geometry: SectionGeometry
    ) -> NSCollectionLayoutSection {
        let metrics = self.gridMetrics(columns: columns, spacing: spacing, width: geometry.width)
        let height = self.dimension(itemHeight)
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .absolute(metrics.itemWidth),
            heightDimension: .absolute(height)
        ))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(geometry.width),
                heightDimension: .absolute(height)
            ),
            subitem: item,
            count: metrics.columns
        )
        group.interItemSpacing = .fixed(metrics.spacing)
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = geometry.insets
        section.interGroupSpacing = self.nonnegative(spacing)
        return section
    }

    private static func horizontalSection(
        itemWidth: CGFloat,
        itemHeight: CGFloat,
        spacing: CGFloat,
        geometry: SectionGeometry
    ) -> NSCollectionLayoutSection {
        let height = self.dimension(itemHeight)
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .fractionalHeight(1)
        ))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(min(geometry.width, self.dimension(itemWidth))),
                heightDimension: .absolute(height)
            ),
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = geometry.insets
        section.interGroupSpacing = self.nonnegative(spacing)
        section.orthogonalScrollingBehavior = .continuous
        return section
    }

    private static func listSection(
        estimatedHeight: CGFloat,
        spacing: CGFloat,
        geometry: SectionGeometry
    ) -> NSCollectionLayoutSection {
        let height = self.dimension(estimatedHeight)
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .estimated(height)
        ))
        let group = NSCollectionLayoutGroup.vertical(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .absolute(geometry.width),
                heightDimension: .estimated(height)
            ),
            subitems: [item]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = geometry.insets
        section.interGroupSpacing = self.nonnegative(spacing)
        return section
    }

    private static func gridMetrics(columns: Int, spacing: CGFloat, width: CGFloat) -> GridMetrics {
        let requestedColumns = max(1, columns)
        let columnCount: Int
        if CGFloat(requestedColumns) <= width {
            columnCount = requestedColumns
        } else {
            columnCount = max(1, Int(width.rounded(.down)))
        }
        let gap: CGFloat
        if columnCount > 1 {
            gap = min(self.nonnegative(spacing), max(0, width - CGFloat(columnCount)) / CGFloat(columnCount - 1))
        } else {
            gap = 0
        }
        let itemWidth = max(1, (width - gap * CGFloat(columnCount - 1)) / CGFloat(columnCount))
        return GridMetrics(columns: columnCount, itemWidth: itemWidth, spacing: gap)
    }

    private static func geometry(
        in environment: NSCollectionLayoutEnvironment,
        insets: NSDirectionalEdgeInsets
    ) -> SectionGeometry {
        let containerWidth = self.dimension(environment.container.effectiveContentSize.width)
        let budget = max(0, containerWidth - 1)
        var leading = min(self.nonnegative(insets.leading), budget)
        var trailing = min(self.nonnegative(insets.trailing), budget)
        if leading > budget - trailing {
            let scale = max(leading, trailing)
            let totalWeight = leading / scale + trailing / scale
            leading = budget * (leading / scale) / totalWeight
            trailing = budget - leading
        }
        return SectionGeometry(
            width: max(1, containerWidth - leading - trailing),
            insets: NSDirectionalEdgeInsets(
                top: self.nonnegative(insets.top),
                leading: leading,
                bottom: self.nonnegative(insets.bottom),
                trailing: trailing
            )
        )
    }

    private static func dimension(_ value: CGFloat) -> CGFloat {
        return value.isFinite ? max(1, value) : 1
    }

    private static func nonnegative(_ value: CGFloat) -> CGFloat {
        return value.isFinite ? max(0, value) : 0
    }
}

/// 原生组合布局可能复用旧分区缓存，显式在容器尺寸变化时重新请求分区。
@MainActor
private final class BoneContainerCompositionalLayout: UICollectionViewCompositionalLayout {
    private var preparedSize: CGSize?

    override func prepare() {
        super.prepare()
        self.preparedSize = self.collectionView?.bounds.size
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        if self.preparedSize != newBounds.size {
            return true
        }
        return super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }
}
