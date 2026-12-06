import XCTest
import UIKit
@testable import BoneTableKit

@MainActor
final class ReservedRegionTests: XCTestCase {
    func testHelperReturnsBoundsWithoutUsableObstacles() {
        let bounds = CGRect(x: 30, y: 40, width: 300, height: 500)
        XCTAssertEqual(BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: []), bounds)
        let ignoredFrames: [CGRect] = [
            .zero,
            .null,
            CGRect(x: CGFloat.nan, y: 0, width: 20, height: 20),
            CGRect(x: 0, y: CGFloat.infinity, width: 20, height: 20),
            CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 20),
            CGRect(x: 0, y: 0, width: 20, height: CGFloat.nan),
            CGRect(x: -100, y: -100, width: 20, height: 20),
            CGRect(x: bounds.maxX, y: bounds.minY, width: 20, height: 100)
        ]
        XCTAssertEqual(BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: ignoredFrames), bounds)
        XCTAssertEqual(BoneReservedRegionLayout.preferredRect(in: .zero, avoiding: []), .zero)
        XCTAssertEqual(BoneReservedRegionLayout.preferredRect(in: .null, avoiding: []), .zero)
        XCTAssertEqual(BoneReservedRegionLayout.preferredRect(in: CGRect(x: CGFloat.infinity, y: 0, width: 100, height: 100), avoiding: []), .zero)
    }

    func testHelperChoosesPhysicalRightAndBottomForEqualFoldHalves() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 600)
        let verticalFold = CGRect(x: 190, y: 0, width: 20, height: 600)
        let horizontalFold = CGRect(x: 0, y: 290, width: 400, height: 20)
        XCTAssertEqual(
            BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: [verticalFold]),
            CGRect(x: 210, y: 0, width: 190, height: 600)
        )
        XCTAssertEqual(
            BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: [horizontalFold]),
            CGRect(x: 0, y: 310, width: 400, height: 290)
        )
        XCTAssertEqual(
            BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: [verticalFold, horizontalFold]),
            CGRect(x: 210, y: 310, width: 190, height: 290)
        )
    }

    func testHelperHandlesPartialClippedAndMultipleObstacles() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 600)
        XCTAssertEqual(
            BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: [
                CGRect(x: 320, y: 0, width: 80, height: 100)
            ]),
            CGRect(x: 0, y: 100, width: 400, height: 500)
        )
        let clippedFrames = [
            CGRect(x: -100, y: -100, width: 150, height: 800),
            CGRect(x: 350, y: -100, width: 150, height: 800)
        ]
        XCTAssertEqual(
            BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: clippedFrames),
            CGRect(x: 50, y: 0, width: 300, height: 600)
        )
        XCTAssertEqual(
            BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: [bounds]),
            .zero
        )
        XCTAssertEqual(
            BoneReservedRegionLayout.preferredRect(in: bounds, avoiding: [
                CGRect(x: 0, y: 0, width: 200, height: 600),
                CGRect(x: 200, y: 0, width: 200, height: 600)
            ]),
            .zero
        )
    }

    func testStatusContentAvoidsVerticalAndHorizontalFoldsAndPartialOcclusion() throws {
        let status = BoneStatusView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        XCTAssertTrue(status.avoidsReservedRegions)
        XCTAssertNil(status.reservedRegionFramesOverride)
        status.render(.failed("连接失败"))
        let cases: [(CGRect, CGRect)] = [
            (CGRect(x: 190, y: 0, width: 20, height: 600), CGRect(x: 210, y: 0, width: 190, height: 600)),
            (CGRect(x: 0, y: 290, width: 400, height: 20), CGRect(x: 0, y: 310, width: 400, height: 290)),
            (CGRect(x: 320, y: 0, width: 80, height: 100), CGRect(x: 0, y: 100, width: 400, height: 500))
        ]
        for (obstacle, available) in cases {
            status.reservedRegionFramesOverride = [obstacle]
            status.layoutIfNeeded()
            let scrollView = try self.contentScrollView(in: status)
            self.assertRect(scrollView.frame, equals: available)
            self.assertVisibleControls([status.imageView, status.titleLabel, status.retryButton], inside: available, in: status)
            let group = self.statusGroupFrame(in: status)
            XCTAssertEqual(group.midX, available.midX, accuracy: 0.5)
            XCTAssertEqual(group.midY, available.midY, accuracy: 0.5)
            XCTAssertFalse(group.intersects(obstacle))
        }
    }

    func testStatusRegionChangesAtSameBoundsAndOptOutRestoresFullArea() throws {
        let status = BoneStatusView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        // 保持未挂载，验证 layoutIfNeeded() 可以立即处理后续区域及开关变化。
        XCTAssertNil(status.window)
        status.render(.failed("请重试"))
        let originalBounds = status.bounds
        status.reservedRegionFramesOverride = [CGRect(x: 0, y: 0, width: 240, height: 600)]
        status.layoutIfNeeded()
        let scrollView = try self.contentScrollView(in: status)
        self.assertRect(scrollView.frame, equals: CGRect(x: 240, y: 0, width: 160, height: 600))
        status.reservedRegionFramesOverride = [CGRect(x: 0, y: 0, width: 400, height: 400)]
        status.layoutIfNeeded()
        XCTAssertEqual(status.bounds, originalBounds)
        self.assertRect(scrollView.frame, equals: CGRect(x: 0, y: 400, width: 400, height: 200))
        status.avoidsReservedRegions = false
        status.layoutIfNeeded()
        self.assertRect(scrollView.frame, equals: originalBounds)
        XCTAssertEqual(self.statusGroupFrame(in: status).midY, originalBounds.midY, accuracy: 0.5)
        status.avoidsReservedRegions = true
        status.layoutIfNeeded()
        self.assertRect(scrollView.frame, equals: CGRect(x: 0, y: 400, width: 400, height: 200))
        status.reservedRegionFramesOverride = []
        status.layoutIfNeeded()
        self.assertRect(scrollView.frame, equals: originalBounds)
    }

    func testBoundsAndFrameResizingRefreshBothControlLayouts() throws {
        let status = BoneStatusView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        status.reservedRegionFramesOverride = []
        status.render(.failed("请重试"))
        status.layoutIfNeeded()
        status.bounds = CGRect(x: 30, y: 50, width: 240, height: 300)
        status.layoutIfNeeded()
        self.assertRect(try self.contentScrollView(in: status).frame, equals: status.bounds)
        status.frame.size = CGSize(width: 300, height: 400)
        status.layoutIfNeeded()
        self.assertRect(try self.contentScrollView(in: status).frame, equals: status.bounds)

        let footer = BoneLoadMoreView(frame: CGRect(x: 0, y: 0, width: 400, height: 120))
        footer.reservedRegionFramesOverride = []
        var state = BoneListState()
        state.hasMore = true
        footer.render(state)
        footer.layoutIfNeeded()
        footer.bounds = CGRect(x: 30, y: 10, width: 240, height: 100)
        footer.layoutIfNeeded()
        self.assertRect(footer.button.convert(footer.button.bounds, to: footer), equals: CGRect(x: 46, y: 10, width: 208, height: 100))
        footer.frame.size = CGSize(width: 300, height: 80)
        footer.layoutIfNeeded()
        self.assertRect(footer.button.convert(footer.button.bounds, to: footer), equals: CGRect(x: 46, y: 10, width: 268, height: 80))
    }

    func testRTLDoesNotMirrorPhysicalObstaclesForStatusOrFooter() throws {
        for semantic in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            let status = BoneStatusView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
            status.semanticContentAttribute = semantic
            status.reservedRegionFramesOverride = [CGRect(x: 0, y: 0, width: 220, height: 600)]
            status.render(.failed("连接失败"))
            status.layoutIfNeeded()
            self.assertRect(try self.contentScrollView(in: status).frame, equals: CGRect(x: 220, y: 0, width: 180, height: 600))
            self.assertVisibleControls([status.imageView, status.titleLabel, status.retryButton], inside: CGRect(x: 220, y: 0, width: 180, height: 600), in: status)

            let footer = BoneLoadMoreView(frame: CGRect(x: 0, y: 0, width: 400, height: 100))
            footer.semanticContentAttribute = semantic
            footer.reservedRegionFramesOverride = [CGRect(x: 0, y: 0, width: 220, height: 100)]
            var state = BoneListState()
            state.hasMore = true
            footer.render(state)
            footer.layoutIfNeeded()
            self.assertRect(footer.button.convert(footer.button.bounds, to: footer), equals: CGRect(x: 236, y: 0, width: 148, height: 100))
            state.activeRequest = BoneLoadRequest(kind: .loadMore)
            footer.render(state)
            footer.layoutIfNeeded()
            self.assertVisibleControls([footer.activityIndicator], inside: CGRect(x: 220, y: 0, width: 180, height: 100), in: footer)
        }
    }

    func testShortStatusWithLargeTextScrollsCompleteErrorAndReachesRetry() throws {
        let status = BoneStatusView(frame: CGRect(x: 0, y: 0, width: 220, height: 120))
        status.reservedRegionFramesOverride = [CGRect(x: 0, y: 0, width: 220, height: 40)]
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        status.titleLabel.font = .preferredFont(forTextStyle: .body, compatibleWith: traits)
        status.retryButton.titleLabel?.font = .preferredFont(forTextStyle: .body, compatibleWith: traits)
        let message = String(repeating: "网络连接暂时不可用，请稍后重试。", count: 12)
        var retries = 0
        status.onRetry = { retries += 1 }
        status.render(.failed(message))
        status.layoutIfNeeded()
        let scrollView = try self.contentScrollView(in: status)
        self.assertRect(scrollView.frame, equals: CGRect(x: 0, y: 40, width: 220, height: 80))
        XCTAssertEqual(status.titleLabel.text, message)
        XCTAssertGreaterThan(scrollView.contentSize.height, scrollView.bounds.height + 44)
        XCTAssertLessThanOrEqual(scrollView.contentSize.width, scrollView.bounds.width + 0.5)
        let readableHeight = status.titleLabel.sizeThatFits(CGSize(width: status.titleLabel.bounds.width, height: .greatestFiniteMagnitude)).height
        XCTAssertGreaterThanOrEqual(status.titleLabel.bounds.height + 1, readableHeight)
        let retryRect = status.retryButton.convert(status.retryButton.bounds, to: scrollView)
        scrollView.scrollRectToVisible(retryRect, animated: false)
        status.layoutIfNeeded()
        XCTAssertGreaterThan(scrollView.contentOffset.y, 0)
        self.assertVisibleControls([status.retryButton], inside: scrollView.frame, in: status)
        let retryFrame = status.retryButton.convert(status.retryButton.bounds, to: status)
        let hitView = try XCTUnwrap(status.hitTest(CGPoint(x: retryFrame.midX, y: retryFrame.midY), with: nil))
        XCTAssertTrue(hitView === status.retryButton || hitView.isDescendant(of: status.retryButton))
        status.retryButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(retries, 1)
        XCTAssertEqual(status.accessibilityIdentifier, "bone.status")
        XCTAssertEqual(status.retryButton.accessibilityIdentifier, "bone.status.retry")
    }

    func testZeroAndNarrowViewsKeepNonnegativeGeometryAcrossHiddenStates() throws {
        let status = BoneStatusView(frame: .zero)
        status.reservedRegionFramesOverride = []
        status.render(.loading)
        status.layoutIfNeeded()
        self.assertNonnegativeGeometry(in: status)
        status.bounds.size = CGSize(width: 72, height: 100)
        status.layoutIfNeeded()
        let scrollView = try self.contentScrollView(in: status)
        let loadingContentSize = scrollView.contentSize
        let loadingTitleFrame = status.titleLabel.convert(status.titleLabel.bounds, to: scrollView)
        let loadingIndicatorFrame = status.activityIndicator.convert(status.activityIndicator.bounds, to: scrollView)
        for state in [BoneContentState.failed("长错误文案，需要滚动阅读"), .loading, .empty, .failed("再试一次")] {
            status.render(state)
            status.layoutIfNeeded()
            self.assertNonnegativeGeometry(in: status)
            XCTAssertFalse(status.titleLabel.hasAmbiguousLayout)
            XCTAssertGreaterThan(status.titleLabel.bounds.width, 0)
            if state == .loading || state == .empty {
                XCTAssertTrue(status.retryButton.isHidden)
                XCTAssertEqual(status.retryButton.bounds.height, 0, accuracy: 0.5)
            }
            if state == .loading {
                XCTAssertTrue(status.imageView.isHidden)
                // 隐藏图片的 bounds 仍可包含系统符号边距；比较可见内容，验证隐藏项不占位。
                XCTAssertEqual(scrollView.contentSize.width, loadingContentSize.width, accuracy: 0.5)
                XCTAssertEqual(scrollView.contentSize.height, loadingContentSize.height, accuracy: 0.5)
                self.assertRect(status.titleLabel.convert(status.titleLabel.bounds, to: scrollView), equals: loadingTitleFrame)
                self.assertRect(status.activityIndicator.convert(status.activityIndicator.bounds, to: scrollView), equals: loadingIndicatorFrame)
            }
        }
        let footer = BoneLoadMoreView(frame: .zero)
        footer.reservedRegionFramesOverride = []
        var state = BoneListState()
        state.hasMore = true
        footer.render(state)
        footer.layoutIfNeeded()
        self.assertNonnegativeGeometry(in: footer)
        footer.bounds.size = CGSize(width: 24, height: 32)
        footer.layoutIfNeeded()
        self.assertNonnegativeGeometry(in: footer)
        XCTAssertGreaterThan(footer.button.bounds.width, 0)
        XCTAssertTrue(footer.button.isEnabled)
        XCTAssertEqual(try self.contentScrollView(in: status).frame.width, 72, accuracy: 0.5)
    }

    func testFullyCoveredViewsHaveZeroUsableAreaAndRecover() throws {
        let status = BoneStatusView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        status.reservedRegionFramesOverride = [status.bounds]
        status.render(.failed("请重试"))
        status.layoutIfNeeded()
        let scrollView = try self.contentScrollView(in: status)
        XCTAssertEqual(scrollView.bounds.size, .zero)
        self.assertNonnegativeGeometry(in: status)
        status.reservedRegionFramesOverride = []
        status.layoutIfNeeded()
        self.assertVisibleControls([status.retryButton], inside: status.bounds, in: status)

        let footer = BoneLoadMoreView(frame: CGRect(x: 0, y: 0, width: 320, height: 80))
        footer.reservedRegionFramesOverride = [footer.bounds]
        var state = BoneListState()
        state.hasMore = true
        footer.render(state)
        footer.layoutIfNeeded()
        XCTAssertEqual(footer.button.bounds.size, .zero)
        XCTAssertTrue(footer.button.isEnabled)
        self.assertNonnegativeGeometry(in: footer)
        footer.reservedRegionFramesOverride = []
        footer.layoutIfNeeded()
        self.assertVisibleControls([footer.button], inside: footer.bounds, in: footer)
    }

    func testFooterMovesButtonAndIndicatorWithoutChangingParentOrDuplicatingActions() throws {
        let parent = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        parent.contentInsetAdjustmentBehavior = .never
        parent.contentSize = CGSize(width: 400, height: 1_500)
        parent.contentInset = UIEdgeInsets(top: 5, left: 8, bottom: 10, right: 9)
        parent.scrollIndicatorInsets = UIEdgeInsets(top: 2, left: 3, bottom: 4, right: 5)
        parent.contentOffset = CGPoint(x: 0, y: 200)
        let footer = BoneLoadMoreView(frame: CGRect(x: 0, y: 1_000, width: 400, height: 120))
        parent.addSubview(footer)
        XCTAssertTrue(footer.avoidsReservedRegions)
        XCTAssertNil(footer.reservedRegionFramesOverride)
        let originalFrame = parent.frame
        let originalBounds = parent.bounds
        let originalContentSize = parent.contentSize
        let originalInsets = parent.contentInset
        let originalIndicatorInsets = parent.scrollIndicatorInsets
        let originalFooterFrame = footer.frame
        var actions = 0
        footer.onAction = { actions += 1 }
        let cases: [(CGRect, CGRect)] = [
            (CGRect(x: 190, y: 0, width: 20, height: 120), CGRect(x: 210, y: 0, width: 190, height: 120)),
            (CGRect(x: 0, y: 50, width: 400, height: 20), CGRect(x: 0, y: 70, width: 400, height: 50)),
            (CGRect(x: 0, y: 0, width: 80, height: 120), CGRect(x: 80, y: 0, width: 320, height: 120))
        ]
        for (obstacle, available) in cases {
            footer.reservedRegionFramesOverride = [obstacle]
            var state = BoneListState()
            state.hasMore = true
            footer.render(state)
            footer.layoutIfNeeded()
            self.assertVisibleControls([footer.button], inside: available, in: footer)
            XCTAssertEqual(footer.button.convert(footer.button.bounds, to: footer).midX, available.midX, accuracy: 0.5)
            XCTAssertEqual(footer.button.bounds.height, available.height, accuracy: 0.5)
            XCTAssertEqual(footer.button.currentTitle, footer.messages.loadMore)
            state.activeRequest = BoneLoadRequest(kind: .loadMore)
            footer.render(state)
            footer.layoutIfNeeded()
            XCTAssertTrue(footer.button.isHidden)
            XCTAssertTrue(footer.activityIndicator.isAnimating)
            self.assertVisibleControls([footer.activityIndicator], inside: available, in: footer)
            state.activeRequest = nil
            state.errorMessage = "连接失败"
            footer.render(state)
            footer.layoutIfNeeded()
            XCTAssertTrue(footer.button.isEnabled)
            XCTAssertEqual(footer.button.currentTitle, footer.messages.retryPrefix + "连接失败")
            self.assertVisibleControls([footer.button], inside: available, in: footer)
        }
        let buttonFrame = footer.button.convert(footer.button.bounds, to: footer)
        let hitView = try XCTUnwrap(footer.hitTest(CGPoint(x: buttonFrame.midX, y: buttonFrame.midY), with: nil))
        XCTAssertTrue(hitView === footer.button || hitView.isDescendant(of: footer.button))
        footer.button.sendActions(for: .touchUpInside)
        XCTAssertEqual(actions, 1)
        XCTAssertEqual(footer.button.accessibilityIdentifier, "bone.loadMore")
        footer.avoidsReservedRegions = false
        footer.layoutIfNeeded()
        self.assertRect(footer.button.convert(footer.button.bounds, to: footer), equals: CGRect(x: 16, y: 0, width: 368, height: 120))
        footer.avoidsReservedRegions = true
        footer.layoutIfNeeded()
        self.assertRect(footer.button.convert(footer.button.bounds, to: footer), equals: CGRect(x: 96, y: 0, width: 288, height: 120))
        footer.reservedRegionFramesOverride = []
        footer.layoutIfNeeded()
        self.assertRect(footer.button.convert(footer.button.bounds, to: footer), equals: CGRect(x: 16, y: 0, width: 368, height: 120))
        XCTAssertEqual(parent.frame, originalFrame)
        XCTAssertEqual(parent.bounds, originalBounds)
        XCTAssertEqual(parent.contentSize, originalContentSize)
        XCTAssertEqual(parent.contentInset, originalInsets)
        XCTAssertEqual(parent.scrollIndicatorInsets, originalIndicatorInsets)
        XCTAssertEqual(footer.frame, originalFooterFrame)
        XCTAssertTrue(footer.superview === parent)
    }

    func testStatusRemainsDirectChildAndPreservesRenderControlsAndIdentifiers() {
        let parent = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 500))
        let status = BoneStatusView(frame: parent.bounds)
        status.reservedRegionFramesOverride = []
        parent.addSubview(status)
        status.messages.loading = "载入中"
        status.messages.empty = "没有记录"
        status.messages.refresh = "重新刷新"
        status.messages.retry = "再次尝试"
        status.render(.loading)
        status.layoutIfNeeded()
        XCTAssertTrue(status.superview === parent)
        XCTAssertTrue(status.titleLabel.isDescendant(of: status))
        XCTAssertEqual(status.titleLabel.text, "载入中")
        XCTAssertTrue(status.activityIndicator.isAnimating)
        XCTAssertTrue(status.imageView.isHidden)
        XCTAssertTrue(status.retryButton.isHidden)
        status.showsEmptyRetry = true
        status.emptyImage = nil
        status.render(.empty)
        status.layoutIfNeeded()
        XCTAssertEqual(status.titleLabel.text, "没有记录")
        XCTAssertTrue(status.imageView.isHidden)
        XCTAssertFalse(status.retryButton.isHidden)
        XCTAssertEqual(status.retryButton.currentTitle, "重新刷新")
        status.render(.failed("错误详情"))
        status.layoutIfNeeded()
        XCTAssertEqual(status.titleLabel.text, "错误详情")
        XCTAssertNotNil(status.imageView.image)
        XCTAssertFalse(status.imageView.isHidden)
        XCTAssertFalse(status.retryButton.isHidden)
        XCTAssertEqual(status.retryButton.currentTitle, "再次尝试")
        XCTAssertEqual(status.accessibilityIdentifier, "bone.status")
        XCTAssertEqual(status.retryButton.accessibilityIdentifier, "bone.status.retry")
        status.render(.idle)
        XCTAssertTrue(status.isHidden)
        status.render(.content)
        XCTAssertTrue(status.isHidden)
        XCTAssertTrue(status.superview === parent)
    }

    func testFooterPreservesNoMoreAndLoadingRenderSemantics() {
        let footer = BoneLoadMoreView(frame: CGRect(x: 0, y: 0, width: 320, height: 80))
        footer.reservedRegionFramesOverride = []
        var state = BoneListState()
        footer.render(state)
        footer.layoutIfNeeded()
        XCTAssertFalse(footer.button.isHidden)
        XCTAssertFalse(footer.button.isEnabled)
        XCTAssertEqual(footer.button.currentTitle, footer.messages.noMore)
        state.activeRequest = BoneLoadRequest(kind: .loadMore)
        footer.render(state)
        footer.layoutIfNeeded()
        XCTAssertTrue(footer.button.isHidden)
        XCTAssertTrue(footer.activityIndicator.isAnimating)
        state.activeRequest = nil
        state.hasMore = true
        footer.render(state)
        footer.layoutIfNeeded()
        XCTAssertFalse(footer.button.isHidden)
        XCTAssertTrue(footer.button.isEnabled)
        XCTAssertFalse(footer.activityIndicator.isAnimating)
        XCTAssertEqual(footer.button.currentTitle, footer.messages.loadMore)
    }

    private func contentScrollView(in status: BoneStatusView) throws -> UIScrollView {
        var ancestor = status.titleLabel.superview
        while let view = ancestor, view !== status {
            if let scrollView = view as? UIScrollView { return scrollView }
            ancestor = view.superview
        }
        return try XCTUnwrap(nil as UIScrollView?, "状态组应具有可滚动的内容容器")
    }

    private func statusGroupFrame(in status: BoneStatusView) -> CGRect {
        let controls: [UIView] = [status.imageView, status.titleLabel, status.retryButton]
        return controls.reduce(CGRect.null) { rect, view in
            rect.union(view.convert(view.bounds, to: status))
        }
    }

    private func assertRect(_ actual: CGRect, equals expected: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: 0.5, file: file, line: line)
    }

    private func assertVisibleControls(_ controls: [UIView], inside available: CGRect, in container: UIView, file: StaticString = #filePath, line: UInt = #line) {
        for control in controls {
            let frame = control.convert(control.bounds, to: container)
            XCTAssertFalse(control.isHidden, file: file, line: line)
            XCTAssertGreaterThan(frame.width, 0, file: file, line: line)
            XCTAssertGreaterThan(frame.height, 0, file: file, line: line)
            XCTAssertTrue(available.insetBy(dx: -0.5, dy: -0.5).contains(frame), "控件应在可用区域内：\(frame)，区域：\(available)", file: file, line: line)
        }
    }

    private func assertNonnegativeGeometry(in view: UIView, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(view.frame.minX.isFinite, file: file, line: line)
        XCTAssertTrue(view.frame.minY.isFinite, file: file, line: line)
        XCTAssertTrue(view.frame.width.isFinite, file: file, line: line)
        XCTAssertTrue(view.frame.height.isFinite, file: file, line: line)
        XCTAssertGreaterThanOrEqual(view.frame.width, 0, file: file, line: line)
        XCTAssertGreaterThanOrEqual(view.frame.height, 0, file: file, line: line)
        for subview in view.subviews {
            self.assertNonnegativeGeometry(in: subview, file: file, line: line)
        }
    }
}
