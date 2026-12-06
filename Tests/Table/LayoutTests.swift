import UIKit
import XCTest
import BoneTableKit

@MainActor
final class LayoutTests: XCTestCase {
    func testGridUsesActualColumnsAndSpacing() throws {
        let fixture = LayoutFixture(
            width: 360,
            layout: BoneCollectionLayouts.grid(
                columns: 3,
                itemHeight: 48,
                spacing: 10,
                insets: NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
            ),
            sizes: self.items(7)
        )
        let first = try self.attributes(0, in: fixture)
        let second = try self.attributes(1, in: fixture)
        let third = try self.attributes(2, in: fixture)
        let fourth = try self.attributes(3, in: fixture)
        XCTAssertEqual(first.frame.minX, 16, accuracy: 1)
        XCTAssertEqual(first.frame.width, 102.6667, accuracy: 1)
        XCTAssertEqual(first.frame.height, 48, accuracy: 1)
        XCTAssertEqual(second.frame.minX - first.frame.maxX, 10, accuracy: 1)
        XCTAssertEqual(third.frame.minX - second.frame.maxX, 10, accuracy: 1)
        XCTAssertEqual(third.frame.minY, first.frame.minY, accuracy: 1)
        XCTAssertEqual(third.frame.maxX, 344, accuracy: 1)
        XCTAssertEqual(fourth.frame.minX, 16, accuracy: 1)
        XCTAssertEqual(fourth.frame.minY - first.frame.maxY, 10, accuracy: 1)
    }

    func testAdaptiveGridRespondsToContainerWidth() throws {
        let fixture = LayoutFixture(
            width: 320,
            layout: BoneCollectionLayouts.adaptiveGrid(
                minimumItemWidth: 100,
                aspectRatio: 2,
                spacing: 10,
                insets: NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
            ),
            sizes: self.items(8)
        )
        let narrowFirst = try self.attributes(0, in: fixture)
        let narrowThird = try self.attributes(2, in: fixture)
        XCTAssertEqual(narrowFirst.frame.width, 145, accuracy: 1)
        XCTAssertEqual(narrowFirst.frame.height, 72.5, accuracy: 1)
        XCTAssertGreaterThan(narrowThird.frame.minY, narrowFirst.frame.minY)

        fixture.resize(width: 500)
        XCTAssertEqual(fixture.collectionView.bounds.width, 500, accuracy: 0.5)
        let wideFirst = try self.attributes(0, in: fixture)
        let wideFourth = try self.attributes(3, in: fixture)
        let wideFifth = try self.attributes(4, in: fixture)
        XCTAssertEqual(wideFirst.frame.width, 112.5, accuracy: 1)
        XCTAssertEqual(wideFirst.frame.height, 56.25, accuracy: 1)
        XCTAssertEqual(wideFourth.frame.minY, wideFirst.frame.minY, accuracy: 1)
        XCTAssertGreaterThan(wideFifth.frame.minY, wideFirst.frame.minY)
    }

    func testListAcceptsPreferredHeightBeyondItsEstimate() throws {
        let fixture = LayoutFixture(
            width: 300,
            layout: BoneCollectionLayouts.list(estimatedHeight: 32, spacing: 8),
            sizes: self.items(3),
            cellClass: PreferredHeightLayoutCell.self
        )
        let first = try self.attributes(0, in: fixture)
        let second = try self.attributes(1, in: fixture)
        XCTAssertEqual(first.frame.width, 268, accuracy: 1)
        XCTAssertEqual(first.frame.height, 96, accuracy: 1)
        XCTAssertEqual(second.frame.minY - first.frame.maxY, 8, accuracy: 1)
    }

    func testMixedSectionsKeepHorizontalItemsInOneScrollingRow() throws {
        let fixture = LayoutFixture(
            width: 300,
            layout: BoneCollectionLayouts.mixed([
                .grid(columns: 2, itemHeight: 30),
                .horizontal(itemWidth: 90, itemHeight: 40),
                .list(estimatedHeight: 56)
            ]),
            sizes: [self.items(4)[0], self.items(6)[0], self.items(2)[0]]
        )
        let gridFirst = try self.attributes(0, in: fixture)
        let gridSecond = try self.attributes(1, in: fixture)
        let horizontalFirst = try self.attributes(0, section: 1, in: fixture)
        let horizontalFourth = try self.attributes(3, section: 1, in: fixture)
        let listFirst = try self.attributes(0, section: 2, in: fixture)
        XCTAssertEqual(gridFirst.frame.minY, gridSecond.frame.minY, accuracy: 1)
        XCTAssertEqual(horizontalFirst.frame.width, 90, accuracy: 1)
        XCTAssertEqual(horizontalFirst.frame.height, 40, accuracy: 1)
        XCTAssertEqual(horizontalFirst.frame.minY, horizontalFourth.frame.minY, accuracy: 1)
        XCTAssertGreaterThan(horizontalFourth.frame.maxX, fixture.collectionView.bounds.width)
        XCTAssertGreaterThan(listFirst.frame.minY, horizontalFirst.frame.maxY)
        XCTAssertEqual(listFirst.frame.width, 268, accuracy: 1)
        XCTAssertLessThanOrEqual(fixture.collectionView.contentSize.width, 301)
    }

    func testTagsAlignDifferentWidthsAndPreserveSectionSupplementaries() throws {
        let layout = self.tagLayout()
        let fixture = self.tagFixture(layout: layout)
        let first = try self.attributes(0, in: fixture)
        let second = try self.attributes(1, in: fixture)
        let nextRow = try self.attributes(2, in: fixture)
        let nextSection = try self.attributes(0, section: 1, in: fixture)
        XCTAssertEqual(first.frame.minX, 14, accuracy: 0.5)
        XCTAssertEqual(second.frame.minX, 92, accuracy: 0.5)
        XCTAssertEqual(second.frame.midY, first.frame.midY, accuracy: 0.5)
        XCTAssertEqual(nextRow.frame.minX, 14, accuracy: 0.5)
        XCTAssertGreaterThan(nextRow.frame.minY, first.frame.maxY)
        XCTAssertEqual(nextSection.frame.minX, 26, accuracy: 0.5)
        XCTAssertGreaterThan(nextSection.frame.minY, nextRow.frame.maxY)

        let path = IndexPath(item: 0, section: 1)
        let header = try XCTUnwrap(layout.layoutAttributesForSupplementaryView(
            ofKind: UICollectionView.elementKindSectionHeader, at: path
        ))
        let footer = try XCTUnwrap(layout.layoutAttributesForSupplementaryView(
            ofKind: UICollectionView.elementKindSectionFooter, at: path
        ))
        XCTAssertEqual(header.frame.height, 20, accuracy: 0.5)
        XCTAssertEqual(footer.frame.height, 18, accuracy: 0.5)
        XCTAssertLessThanOrEqual(header.frame.maxY, nextSection.frame.minY)
        let all = layout.layoutAttributesForElements(in: CGRect(
            origin: .zero, size: fixture.collectionView.contentSize
        )) ?? []
        XCTAssertEqual(all.filter { $0.representedElementCategory == .supplementaryView }.count, 4)

        let originalFrame = first.frame
        first.frame.origin.x = 10_000
        XCTAssertEqual(try self.attributes(0, in: fixture).frame, originalFrame)
        let originalHeaderFrame = header.frame
        header.frame.origin.y = 10_000
        XCTAssertEqual(layout.layoutAttributesForSupplementaryView(
            ofKind: UICollectionView.elementKindSectionHeader, at: path
        )?.frame, originalHeaderFrame)
    }

    func testTagPartialQueriesAgreeWithItemQueriesInBothDirections() throws {
        for semantic in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            let layout = self.tagLayout()
            let fixture = self.tagFixture(layout: layout, semantic: semantic)
            let first = try self.attributes(0, in: fixture)
            let second = try self.attributes(1, in: fixture)
            let nextRow = try self.attributes(2, in: fixture)
            let nextSection = try self.attributes(0, section: 1, in: fixture)
            if semantic == .forceRightToLeft {
                XCTAssertEqual(first.frame.maxX, 238, accuracy: 0.5)
                XCTAssertEqual(first.frame.minX - second.frame.maxX, 8, accuracy: 0.5)
                XCTAssertEqual(nextRow.frame.maxX, 238, accuracy: 0.5)
                XCTAssertEqual(nextSection.frame.maxX, 248, accuracy: 0.5)
            }
            var allItems: [UICollectionViewLayoutAttributes] = []
            for section in 0..<fixture.collectionView.numberOfSections {
                for item in 0..<fixture.collectionView.numberOfItems(inSection: section) {
                    allItems.append(try self.attributes(item, section: section, in: fixture))
                }
            }
            for target in [second, nextRow, nextSection] {
                let rect = CGRect(x: target.frame.minX + 1, y: target.frame.midY - 1, width: 1, height: 2)
                let queried = (layout.layoutAttributesForElements(in: rect) ?? []).filter {
                    $0.representedElementCategory == .cell
                }
                let expected = allItems.filter { $0.frame.intersects(rect) }
                XCTAssertEqual(Set(queried.map(\.indexPath)), Set(expected.map(\.indexPath)))
                for attributes in queried {
                    let individual = try XCTUnwrap(layout.layoutAttributesForItem(at: attributes.indexPath))
                    XCTAssertEqual(attributes.frame, individual.frame)
                    let originalFrame = individual.frame
                    attributes.frame.origin.x = -10_000
                    XCTAssertEqual(layout.layoutAttributesForItem(at: attributes.indexPath)?.frame, originalFrame)
                }
            }
        }
    }

    func testTagsReflowAfterWidthChanges() throws {
        let layout = BoneTagFlowLayout()
        layout.sectionInset = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        layout.minimumInteritemSpacing = 8
        let fixture = LayoutFixture(
            width: 260,
            layout: layout,
            sizes: [Array(repeating: CGSize(width: 100, height: 30), count: 3)]
        )
        let narrowFirst = try self.attributes(0, in: fixture)
        let narrowThird = try self.attributes(2, in: fixture)
        XCTAssertGreaterThan(narrowThird.frame.minY, narrowFirst.frame.minY)
        var newBounds = fixture.collectionView.bounds
        newBounds.size.width = 360
        XCTAssertTrue(layout.shouldInvalidateLayout(forBoundsChange: newBounds))
        fixture.resize(width: 360)
        let wideFirst = try self.attributes(0, in: fixture)
        let wideThird = try self.attributes(2, in: fixture)
        XCTAssertEqual(wideThird.frame.minY, wideFirst.frame.minY, accuracy: 0.5)
        XCTAssertEqual(wideThird.frame.minX, 232, accuracy: 0.5)
    }

    func testInvalidFactoryConfigurationDoesNotProduceNegativeSizes() throws {
        let excessiveInsets = NSDirectionalEdgeInsets(top: -.infinity, leading: 1_000, bottom: .nan, trailing: 1_000)
        let layouts = [
            BoneCollectionLayouts.grid(columns: Int.min, itemHeight: -.infinity, spacing: -.infinity),
            BoneCollectionLayouts.grid(columns: Int.max, itemHeight: 0, spacing: 1_000, insets: excessiveInsets),
            BoneCollectionLayouts.adaptiveGrid(
                minimumItemWidth: 0, aspectRatio: .nan, spacing: .infinity, insets: excessiveInsets
            ),
            BoneCollectionLayouts.mixed([
                .grid(columns: 0, itemHeight: .nan),
                .horizontal(itemWidth: .infinity, itemHeight: -10),
                .list(estimatedHeight: 0)
            ], spacing: -10, insets: excessiveInsets)
        ]
        for layout in layouts {
            let fixture = LayoutFixture(width: 24, layout: layout, sizes: [
                self.items(2)[0], self.items(2)[0], self.items(2)[0]
            ])
            for section in 0..<3 {
                for item in 0..<2 {
                    let attributes = try self.attributes(item, section: section, in: fixture)
                    XCTAssertTrue(attributes.frame.origin.x.isFinite)
                    XCTAssertTrue(attributes.frame.origin.y.isFinite)
                    XCTAssertTrue(attributes.frame.width.isFinite)
                    XCTAssertTrue(attributes.frame.height.isFinite)
                    XCTAssertGreaterThan(attributes.frame.width, 0)
                    XCTAssertGreaterThan(attributes.frame.height, 0)
                    XCTAssertLessThanOrEqual(attributes.frame.width, 24)
                }
            }
        }
    }

    func testTagSizeCorrectionConstrainsLongAndInvalidItemsBeforeNativeLayout() throws {
        let layout = BoneTagFlowLayout()
        layout.sectionInset = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 22)
        let fixture = LayoutFixture(width: 260, layout: layout, sizes: [[
            CGSize(width: 10_000, height: 30),
            CGSize(width: CGFloat.nan, height: -2),
            .zero
        ]])
        XCTAssertEqual(try self.attributes(0, in: fixture).frame.width, 224, accuracy: 0.5)
        for item in 0..<3 {
            let attributes = try self.attributes(item, in: fixture)
            XCTAssertTrue(attributes.frame.width.isFinite)
            XCTAssertTrue(attributes.frame.height.isFinite)
            XCTAssertGreaterThan(attributes.frame.width, 0)
            XCTAssertGreaterThan(attributes.frame.height, 0)
            XCTAssertLessThanOrEqual(attributes.frame.maxX, 238.5)
        }
    }

    private func items(_ count: Int) -> [[CGSize]] {
        return [Array(repeating: CGSize(width: 50, height: 30), count: count)]
    }

    private func attributes(
        _ item: Int,
        section: Int = 0,
        in fixture: LayoutFixture
    ) throws -> UICollectionViewLayoutAttributes {
        return try XCTUnwrap(fixture.collectionView.collectionViewLayout.layoutAttributesForItem(
            at: IndexPath(item: item, section: section)
        ))
    }

    private func tagLayout() -> BoneTagFlowLayout {
        let layout = BoneTagFlowLayout()
        layout.minimumLineSpacing = 10
        layout.minimumInteritemSpacing = 8
        layout.headerReferenceSize = CGSize(width: 0, height: 20)
        layout.footerReferenceSize = CGSize(width: 0, height: 18)
        return layout
    }

    private func tagFixture(
        layout: BoneTagFlowLayout,
        semantic: UISemanticContentAttribute = .forceLeftToRight
    ) -> LayoutFixture {
        return LayoutFixture(
            width: 260,
            layout: layout,
            sizes: [
                [
                    CGSize(width: 70, height: 24),
                    CGSize(width: 90, height: 40),
                    CGSize(width: 75, height: 24),
                    CGSize(width: 190, height: 30),
                    CGSize(width: 50, height: 24)
                ],
                [
                    CGSize(width: 60, height: 24),
                    CGSize(width: 80, height: 24),
                    CGSize(width: 150, height: 24)
                ]
            ],
            semantic: semantic,
            sectionInsets: [
                UIEdgeInsets(top: 10, left: 14, bottom: 12, right: 22),
                UIEdgeInsets(top: 10, left: 26, bottom: 12, right: 12)
            ]
        )
    }
}

@MainActor
private final class LayoutFixture {
    let window: UIWindow
    let controller: UIViewController
    let collectionView: UICollectionView
    let dataSource: LayoutDataSource

    init(
        width: CGFloat,
        layout: UICollectionViewLayout,
        sizes: [[CGSize]],
        semantic: UISemanticContentAttribute = .forceLeftToRight,
        sectionInsets: [UIEdgeInsets] = [],
        cellClass: UICollectionViewCell.Type = UICollectionViewCell.self
    ) {
        self.window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 800))
        self.controller = UIViewController()
        self.dataSource = LayoutDataSource(sizes: sizes, sectionInsets: sectionInsets)
        self.collectionView = UICollectionView(frame: self.window.bounds, collectionViewLayout: layout)
        self.collectionView.semanticContentAttribute = semantic
        self.collectionView.contentInsetAdjustmentBehavior = .never
        self.collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.collectionView.register(cellClass, forCellWithReuseIdentifier: "Cell")
        for kind in [UICollectionView.elementKindSectionHeader, UICollectionView.elementKindSectionFooter] {
            self.collectionView.register(
                UICollectionReusableView.self,
                forSupplementaryViewOfKind: kind,
                withReuseIdentifier: kind
            )
        }
        self.collectionView.dataSource = self.dataSource
        self.collectionView.delegate = self.dataSource
        self.window.rootViewController = self.controller
        self.controller.view.addSubview(self.collectionView)
        self.window.isHidden = false
        self.resize(width: width)
        self.collectionView.reloadData()
        self.collectionView.layoutIfNeeded()
    }

    func resize(width: CGFloat) {
        self.window.frame.size.width = width
        self.controller.view.frame = self.window.bounds
        self.collectionView.frame = self.controller.view.bounds
        self.controller.view.setNeedsLayout()
        self.controller.view.layoutIfNeeded()
        self.collectionView.layoutIfNeeded()
    }
}

@MainActor
private final class LayoutDataSource: NSObject, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    let sizes: [[CGSize]]
    let sectionInsets: [UIEdgeInsets]

    init(sizes: [[CGSize]], sectionInsets: [UIEdgeInsets]) {
        self.sizes = sizes
        self.sectionInsets = sectionInsets
        super.init()
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return self.sizes.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return self.sizes[section].count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        return collectionView.dequeueReusableCell(withReuseIdentifier: "Cell", for: indexPath)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        return collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: kind, for: indexPath)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let size = self.sizes[indexPath.section][indexPath.item]
        if let layout = collectionViewLayout as? BoneTagFlowLayout {
            return layout.constrainedItemSize(size, forSection: indexPath.section)
        }
        return size
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        insetForSectionAt section: Int
    ) -> UIEdgeInsets {
        if self.sectionInsets.indices.contains(section) {
            return self.sectionInsets[section]
        }
        return (collectionViewLayout as? UICollectionViewFlowLayout)?.sectionInset ?? .zero
    }
}

/// 使用明确的首选高度验证组合列表的预估高度可以被实际尺寸替换。
@MainActor
private final class PreferredHeightLayoutCell: UICollectionViewCell {
    override func preferredLayoutAttributesFitting(
        _ layoutAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutAttributes {
        let attributes = layoutAttributes.copy() as! UICollectionViewLayoutAttributes
        attributes.frame.size.height = 96
        return attributes
    }
}
