import XCTest
import UIKit
@testable import BoneTableKit

final class ViewIntegrationTests: XCTestCase {
    @MainActor
    func testTableKeepsNativeDataSourceDelegateBackgroundAndFooter() throws {
        let table = BoneTableView(frame: CGRect(x: 0, y: 0, width: 320, height: 500), style: .plain)
        XCTAssertNil(table.delegate)
        XCTAssertNil(table.dataSource)
        XCTAssertEqual(table.sectionFooterHeight, 12)
        XCTAssertEqual(table.estimatedSectionFooterHeight, 12)
        table.sectionFooterHeight = 24
        table.estimatedSectionFooterHeight = 24
        let source = NativeTableSource()
        let background = UIView()
        let footer = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 30))
        table.dataSource = source
        table.delegate = source
        table.backgroundView = background
        table.tableFooterView = footer
        table.refreshEnabled = true
        table.loadMoreEnabled = true
        let request = try XCTUnwrap(table.beginLoading())
        table.reloadData()
        XCTAssertTrue(table.loadController.isCurrent(request))
        table.finishLoading(request, outcome: .success(itemCount: source.ids.count, hasMore: true))
        XCTAssertTrue(table.delegate === source)
        XCTAssertTrue(table.dataSource === source)
        XCTAssertTrue(table.backgroundView === background)
        XCTAssertTrue(table.tableFooterView === footer)
        XCTAssertEqual(table.sectionFooterHeight, 24)
        XCTAssertEqual(table.estimatedSectionFooterHeight, 24)
    }

    @MainActor
    func testCustomCollectionLayoutSurvivesAllLoadingAndReloads() throws {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: 75, height: 80)
        let collection = BoneCollectionView(frame: CGRect(x: 0, y: 0, width: 320, height: 500), collectionViewLayout: layout)
        XCTAssertNil(collection.dataSource)
        XCTAssertNil(collection.delegate)
        collection.refreshEnabled = true
        collection.loadMoreEnabled = true
        let request = try XCTUnwrap(collection.beginLoading())
        collection.reloadData()
        collection.finishLoading(request, outcome: .success(itemCount: 5, hasMore: true))
        collection.setContentState(itemCount: 0)
        XCTAssertTrue(collection.collectionViewLayout === layout)
        XCTAssertEqual(layout.itemSize, CGSize(width: 75, height: 80))
    }

    @MainActor
    func testScrollEdgeEffectsAreIndependentOnBothLists() {
        let lists: [UIScrollView & BoneListView] = [
            BoneTableView(frame: .zero, style: .plain),
            BoneCollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
        ]
        for list in lists {
            XCTAssertFalse(list.hidesTopScrollEdgeEffect)
            XCTAssertFalse(list.hidesBottomScrollEdgeEffect)
            if #available(iOS 26.0, *) {
                XCTAssertFalse(list.topEdgeEffect.isHidden)
                XCTAssertFalse(list.bottomEdgeEffect.isHidden)
            }

            list.hidesTopScrollEdgeEffect = true
            XCTAssertTrue(list.presentation.hidesTopScrollEdgeEffect)
            XCTAssertFalse(list.hidesBottomScrollEdgeEffect)
            if #available(iOS 26.0, *) {
                XCTAssertTrue(list.topEdgeEffect.isHidden)
                XCTAssertFalse(list.bottomEdgeEffect.isHidden)
            }

            list.hidesBottomScrollEdgeEffect = true
            XCTAssertTrue(list.presentation.hidesBottomScrollEdgeEffect)
            if #available(iOS 26.0, *) {
                XCTAssertTrue(list.topEdgeEffect.isHidden)
                XCTAssertTrue(list.bottomEdgeEffect.isHidden)
            }

            list.presentation.hidesTopScrollEdgeEffect = false
            XCTAssertFalse(list.hidesTopScrollEdgeEffect)
            XCTAssertTrue(list.hidesBottomScrollEdgeEffect)
            if #available(iOS 26.0, *) {
                XCTAssertFalse(list.topEdgeEffect.isHidden)
                XCTAssertTrue(list.bottomEdgeEffect.isHidden)
            }

            list.presentation.hidesBottomScrollEdgeEffect = false
            XCTAssertFalse(list.hidesBottomScrollEdgeEffect)
            if #available(iOS 26.0, *) {
                XCTAssertFalse(list.topEdgeEffect.isHidden)
                XCTAssertFalse(list.bottomEdgeEffect.isHidden)
            }
        }
    }

    @MainActor
    func testFooterInsetIsIdempotentAndOnlyItsOwnContributionIsRemoved() {
        let table = BoneTableView(frame: .zero, style: .plain)
        table.contentInset = UIEdgeInsets(top: 11, left: 12, bottom: 23, right: 14)
        let indicators = UIEdgeInsets(top: 1, left: 2, bottom: 3, right: 4)
        table.scrollIndicatorInsets = indicators
        table.setContentState(itemCount: 10, hasMore: true)
        table.loadMoreEnabled = true
        let after = table.contentInset
        XCTAssertGreaterThan(after.bottom, 23)
        table.loadMoreEnabled = true
        table.presentation.refreshAppearance()
        XCTAssertEqual(table.contentInset, after)
        table.contentInset.bottom += 7
        table.loadMoreEnabled = false
        XCTAssertEqual(table.contentInset, UIEdgeInsets(top: 11, left: 12, bottom: 30, right: 14))
        XCTAssertEqual(table.scrollIndicatorInsets, indicators)
    }

    @MainActor
    func testExplicitRefreshOwnershipRestoresHostControl() {
        let table = BoneTableView(frame: .zero, style: .plain)
        let hostControl = UIRefreshControl()
        table.refreshControl = hostControl
        table.refreshEnabled = true
        XCTAssertTrue(table.refreshControl === table.presentation.refreshControl)
        table.refreshEnabled = false
        XCTAssertTrue(table.refreshControl === hostControl)
        let newControl = UIRefreshControl()
        table.refreshEnabled = true
        table.refreshControl = newControl
        table.refreshEnabled = false
        XCTAssertTrue(table.refreshControl === newControl)
    }

    @MainActor
    func testRefreshActionStartsOnceAndFinishingStopsIndicator() throws {
        let table = BoneTableView(frame: .zero, style: .plain)
        var requests: [BoneLoadRequest] = []
        table.onLoad = { requests.append($0) }
        table.refreshEnabled = true
        table.presentation.refreshControl.sendActions(for: .valueChanged)
        table.presentation.refreshControl.sendActions(for: .valueChanged)
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.kind, .refresh)
        table.finishLoading(request, outcome: .success(itemCount: 0, hasMore: false))
        XCTAssertFalse(table.presentation.refreshControl.isRefreshing)
        XCTAssertFalse(table.statusView.isHidden)
    }

    @MainActor
    func testCustomStatusIsRemovedWhenContentArrives() throws {
        let table = BoneTableView(frame: CGRect(x: 0, y: 0, width: 320, height: 500), style: .plain)
        let custom = UILabel()
        custom.text = "自定义状态"
        table.presentation.stateViewProvider = { _ in custom }
        let request = try XCTUnwrap(table.beginLoading())
        XCTAssertTrue(custom.superview === table)
        XCTAssertTrue(table.statusView.isHidden)
        table.finishLoading(request, outcome: .success(itemCount: 1, hasMore: false))
        XCTAssertNil(custom.superview)
        XCTAssertTrue(table.statusView.isHidden)
    }

    @MainActor
    func testStateCallbackDoesNotReplacePresentationBinding() throws {
        let table = BoneTableView(frame: .zero, style: .plain)
        var observed = 0
        table.loadController.onStateChange = { _ in observed += 1 }
        let request = try XCTUnwrap(table.beginLoading())
        table.finishLoading(request, outcome: .failure(message: "连接失败"))
        XCTAssertEqual(observed, 2)
        XCTAssertEqual(table.statusView.titleLabel.text, "连接失败")
        XCTAssertFalse(table.statusView.isHidden)
    }

    @MainActor
    func testPresentationDoesNotKeepListAlive() {
        weak var tableReference: BoneTableView?
        weak var collectionReference: BoneCollectionView?
        autoreleasepool {
            let table = BoneTableView(frame: .zero, style: .plain)
            table.refreshEnabled = true
            tableReference = table
            let collection = BoneCollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
            collection.loadMoreEnabled = true
            collectionReference = collection
        }
        XCTAssertNil(tableReference)
        XCTAssertNil(collectionReference)
    }

    @MainActor
    func testStableTableAnchorSurvivesInsertionAboveVisibleRows() throws {
        let source = NativeTableSource()
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 500))
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let table = BoneTableView(frame: root.view.bounds, style: .plain)
        root.view.addSubview(table)
        table.dataSource = source
        table.delegate = source
        table.estimatedRowHeight = 0
        table.reloadData()
        table.layoutIfNeeded()
        table.setContentOffset(CGPoint(x: 0, y: 300), animated: false)
        table.layoutIfNeeded()
        let anchor = try XCTUnwrap(table.captureScrollAnchor { source.ids[$0.row] })
        source.ids.insert(-1, at: 0)
        table.reloadData()
        table.layoutIfNeeded()
        XCTAssertTrue(table.restoreScrollAnchor(anchor) { id in
            source.ids.firstIndex(of: id).map { IndexPath(row: $0, section: 0) }
        })
        let restored = try XCTUnwrap(table.captureScrollAnchor { source.ids[$0.row] })
        XCTAssertEqual(restored.itemID, anchor.itemID)
        XCTAssertEqual(restored.offset, anchor.offset, accuracy: 1)
        let missing = BoneScrollAnchor(itemID: 999, offset: 0)
        XCTAssertFalse(table.restoreScrollAnchor(missing) { _ in nil })
    }
}

@MainActor
private final class NativeTableSource: NSObject, UITableViewDataSource, UITableViewDelegate {
    var ids = Array(0..<30)
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.ids.count }
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat { 44 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.textLabel?.text = "条目 \(self.ids[indexPath.row])"
        return cell
    }
}
