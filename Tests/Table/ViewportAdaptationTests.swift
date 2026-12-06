import UIKit
import XCTest
@testable import BoneTableKit

final class ViewportAdaptationTests: XCTestCase {
    @MainActor
    func testTableFrameResizePreservesVisibleAnchorAndSelection() throws {
        let source = ViewportDataSource()
        let table = BoneTableView(frame: .zero, style: .plain)
        table.dataSource = source
        table.delegate = source
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        table.estimatedRowHeight = 0
        let fixture = ViewportFixture(view: table)
        defer { fixture.close() }
        table.reloadData()
        fixture.layout()
        table.setContentOffset(CGPoint(x: 0, y: 420), animated: false)
        fixture.layout()
        let anchor = try XCTUnwrap(table.captureScrollAnchor { $0 })
        table.selectRow(at: anchor.itemID, animated: false, scrollPosition: .none)
        fixture.resize(width: 720, height: 360)
        XCTAssertEqual(table.rectForRow(at: anchor.itemID).minY - table.contentOffset.y - table.adjustedContentInset.top, anchor.offset, accuracy: 1)
        XCTAssertTrue(table.indexPathsForSelectedRows?.contains(anchor.itemID) == true)
        fixture.resize(width: 320, height: 360)
        XCTAssertEqual(table.rectForRow(at: anchor.itemID).minY - table.contentOffset.y - table.adjustedContentInset.top, anchor.offset, accuracy: 1)
        XCTAssertTrue(table.indexPathsForSelectedRows?.contains(anchor.itemID) == true)
    }

    @MainActor
    func testAdaptiveGridFrameResizePreservesAnchorWithoutReplacingLayout() throws {
        let source = ViewportDataSource()
        let layout = BoneCollectionLayouts.adaptiveGrid(minimumItemWidth: 140, aspectRatio: 1)
        let collection = BoneCollectionView(frame: .zero, collectionViewLayout: layout)
        collection.dataSource = source
        collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "item")
        let fixture = ViewportFixture(view: collection)
        defer { fixture.close() }
        collection.reloadData()
        fixture.layout()
        collection.setContentOffset(CGPoint(x: 0, y: 500), animated: false)
        fixture.layout()
        let anchor = try XCTUnwrap(collection.captureScrollAnchor { $0 })
        let oldHeight = try XCTUnwrap(collection.layoutAttributesForItem(at: anchor.itemID)).frame.height
        fixture.resize(width: 720, height: 360)
        let attributes = try XCTUnwrap(collection.layoutAttributesForItem(at: anchor.itemID))
        let offset = attributes.frame.minY - collection.contentOffset.y - collection.adjustedContentInset.top
        XCTAssertEqual(offset / attributes.frame.height, anchor.offset / oldHeight, accuracy: 0.01)
        XCTAssertTrue(attributes.frame.intersects(collection.bounds.inset(by: collection.adjustedContentInset)))
        XCTAssertTrue(collection.collectionViewLayout === layout)
        XCTAssertEqual(collection.numberOfItems(inSection: 0), source.ids.count)
        fixture.resize(width: 320, height: 360)
        let restored = try XCTUnwrap(collection.layoutAttributesForItem(at: anchor.itemID))
        XCTAssertEqual(restored.frame.minY - collection.contentOffset.y - collection.adjustedContentInset.top, anchor.offset, accuracy: 1)
    }

    @MainActor
    func testUserScrollAfterResizeChoosesANewVisibleAnchor() throws {
        let source = ViewportDataSource()
        let collection = BoneCollectionView(frame: .zero, collectionViewLayout: BoneCollectionLayouts.adaptiveGrid())
        collection.dataSource = source
        collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "item")
        let fixture = ViewportFixture(view: collection)
        defer { fixture.close() }
        collection.reloadData()
        fixture.layout()
        collection.setContentOffset(CGPoint(x: 0, y: 400), animated: false)
        fixture.resize(width: 720, height: 360)
        collection.setContentOffset(CGPoint(x: 0, y: 650), animated: false)
        fixture.layout()
        let anchor = try XCTUnwrap(collection.captureScrollAnchor { $0 })
        let height = try XCTUnwrap(collection.layoutAttributesForItem(at: anchor.itemID)).frame.height
        fixture.resize(width: 320, height: 360)
        let current = try XCTUnwrap(collection.layoutAttributesForItem(at: anchor.itemID))
        let offset = current.frame.minY - collection.contentOffset.y - collection.adjustedContentInset.top
        XCTAssertEqual(offset / current.frame.height, anchor.offset / height, accuracy: 0.01)
        XCTAssertTrue(current.frame.intersects(collection.bounds.inset(by: collection.adjustedContentInset)))
    }

    @MainActor
    func testBoundsResizeKeepsInFlightRequestAndDoesNotRequestMore() throws {
        let source = ViewportDataSource()
        let table = BoneTableView(frame: .zero, style: .plain)
        table.dataSource = source
        table.delegate = source
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        let fixture = ViewportFixture(view: table)
        defer { fixture.close() }
        table.reloadData()
        table.setContentState(itemCount: source.ids.count, hasMore: true)
        table.loadMoreEnabled = true
        table.automaticallyLoadsMore = true
        var requests = 0
        table.onLoad = { _ in requests += 1 }
        let request = try XCTUnwrap(table.beginLoading(.refresh))
        let oldInsets = table.contentInset
        table.bounds.size = CGSize(width: 600, height: 260)
        fixture.layout()
        XCTAssertTrue(table.loadController.isCurrent(request))
        XCTAssertEqual(table.loadState.itemCount, source.ids.count)
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(table.contentInset, oldInsets)
        table.finishLoading(request, outcome: .success(itemCount: source.ids.count, hasMore: true))
    }

    @MainActor
    func testFocusedFormFieldKeepsDraftAndFocusThroughResize() throws {
        let source = ViewportDataSource()
        source.isForm = true
        let table = BoneTableView(frame: .zero, style: .plain)
        table.dataSource = source
        table.delegate = source
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        table.register(BoneTableCell.self, forCellReuseIdentifier: "form")
        table.estimatedRowHeight = 0
        let fixture = ViewportFixture(view: table)
        defer { table.endEditing(true); fixture.close() }
        table.reloadData()
        fixture.layout()
        let path = IndexPath(row: 1, section: 0)
        let cell = try XCTUnwrap(table.cellForRow(at: path) as? BoneTableCell)
        let field = try XCTUnwrap(cell.currentAccessoryView as? UITextField)
        XCTAssertTrue(field.becomeFirstResponder())
        field.text = "duo draft"
        field.sendActions(for: .editingChanged)
        fixture.resize(width: 720, height: 260)
        fixture.resize(width: 320, height: 360)
        let currentCell = try XCTUnwrap(table.cellForRow(at: path) as? BoneTableCell)
        let currentField = try XCTUnwrap(currentCell.currentAccessoryView as? UITextField)
        XCTAssertEqual(source.draft, "duo draft")
        XCTAssertEqual(currentField.text, "duo draft")
        XCTAssertTrue(currentField.isFirstResponder)
        let frame = currentField.convert(currentField.bounds, to: table)
        XCTAssertTrue(table.bounds.inset(by: table.adjustedContentInset).intersects(frame))
    }

    @MainActor
    func testAsymmetricInsetsRemainDistinctAfterResize() {
        let table = BoneTableView(frame: .zero, style: .plain)
        let fixture = ViewportFixture(view: table)
        defer { fixture.close() }
        let insets = UIEdgeInsets(top: 9, left: 41, bottom: 27, right: 7)
        table.contentInset = insets
        table.setContentState(itemCount: 0)
        fixture.resize(width: 720, height: 300)
        XCTAssertEqual(table.contentInset, insets)
        let expected = table.bounds.inset(by: table.adjustedContentInset)
        XCTAssertEqual(table.statusView.frame.minX, expected.minX, accuracy: 0.5)
        XCTAssertEqual(table.statusView.frame.width, expected.width, accuracy: 0.5)
        XCTAssertEqual(table.statusView.frame.height, expected.height, accuracy: 0.5)
        XCTAssertEqual(table.statusView.frame.width, table.bounds.width - 48, accuracy: 0.5)
    }

    @MainActor
    func testReloadWhileResizePendingUsesNewDataAndKeepsRequest() throws {
        let source = ViewportDataSource()
        let collection = BoneCollectionView(frame: .zero, collectionViewLayout: BoneCollectionLayouts.grid())
        collection.dataSource = source
        collection.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "item")
        let fixture = ViewportFixture(view: collection)
        defer { fixture.close() }
        collection.reloadData()
        collection.setContentState(itemCount: source.ids.count, hasMore: true)
        fixture.layout()
        collection.setContentOffset(CGPoint(x: 0, y: 600), animated: false)
        let request = try XCTUnwrap(collection.beginLoading(.refresh))
        collection.bounds.size.width = 720
        source.ids = [90, 91]
        collection.reloadData()
        fixture.layout()
        XCTAssertEqual(collection.numberOfItems(inSection: 0), 2)
        XCTAssertTrue(collection.loadController.isCurrent(request))
        XCTAssertTrue(collection.contentOffset.y.isFinite)
        collection.finishLoading(request, outcome: .success(itemCount: 2, hasMore: false))
    }
}

@MainActor
private final class ViewportFixture {
    let window: UIWindow
    let controller = UIViewController()
    let view: UIScrollView

    init(view: UIScrollView) {
        self.view = view
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            self.window = UIWindow(windowScene: scene)
        } else {
            self.window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        }
        self.window.rootViewController = self.controller
        self.window.makeKeyAndVisible()
        self.view.contentInsetAdjustmentBehavior = .never
        self.controller.view.addSubview(view)
        self.resize(width: 320, height: 360)
    }

    func resize(width: CGFloat, height: CGFloat) {
        self.view.frame = CGRect(x: 0, y: 0, width: width, height: height)
        self.layout()
    }

    func layout() {
        self.controller.view.layoutIfNeeded()
        self.view.setNeedsLayout()
        self.view.layoutIfNeeded()
    }

    func close() {
        self.window.isHidden = true
        self.window.rootViewController = nil
    }
}

@MainActor
private final class ViewportDataSource: NSObject, UITableViewDataSource, UITableViewDelegate, UICollectionViewDataSource {
    var ids = Array(0..<80)
    var isForm = false
    var draft = ""

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { self.ids.count }
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat { self.isForm ? 64 : 44 }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if self.isForm && indexPath.row == 1 {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: "form", for: indexPath) as? BoneTableCell else {
                preconditionFailure("Cell 注册类型不匹配")
            }
            cell.configure(BoneCellContent(title: "名称"), accessory: .textField(text: self.draft, placeholder: "输入名称"))
            cell.onAccessoryValueChanged = { [weak self] value in
                if case .text(let text) = value { self?.draft = text }
            }
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        cell.textLabel?.text = "条目 \(self.ids[indexPath.row])"
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { self.ids.count }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueReusableCell(withReuseIdentifier: "item", for: indexPath)
    }
}
