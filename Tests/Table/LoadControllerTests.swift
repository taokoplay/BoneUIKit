import XCTest
@testable import BoneTableKit

final class LoadControllerTests: XCTestCase {
    @MainActor
    func testEmptyAppearsOnlyAfterSuccessfulLoad() throws {
        let controller = BoneLoadController()
        XCTAssertEqual(controller.state.content, .idle)
        let request = try XCTUnwrap(controller.begin())
        XCTAssertEqual(controller.state.content, .loading)
        XCTAssertTrue(controller.finish(request, outcome: .success(itemCount: 0, hasMore: false)))
        XCTAssertEqual(controller.state.content, .empty)
        XCTAssertFalse(controller.state.isLoading)
    }

    @MainActor
    func testRefreshSupersedesAppendAndRejectsStaleData() throws {
        let controller = BoneLoadController()
        controller.setContent(itemCount: 8, hasMore: true)
        let append = try XCTUnwrap(controller.begin(.loadMore))
        let refresh = try XCTUnwrap(controller.begin(.refresh))
        var staleApplied = false
        XCTAssertFalse(controller.finish(append, outcome: .success(itemCount: 16, hasMore: true)) {
            staleApplied = true
        })
        XCTAssertFalse(staleApplied)
        XCTAssertTrue(controller.isCurrent(refresh))
        XCTAssertTrue(controller.finish(refresh, outcome: .success(itemCount: 4, hasMore: false)))
        XCTAssertEqual(controller.state.itemCount, 4)
        XCTAssertFalse(controller.state.hasMore)
    }

    @MainActor
    func testRepeatedRequestIsNotStartedTwice() throws {
        let controller = BoneLoadController()
        var calls = 0
        controller.onRequest = { _ in calls += 1 }
        let request = try XCTUnwrap(controller.begin(.initial))
        XCTAssertNil(controller.begin(.initial))
        XCTAssertNil(controller.begin(.loadMore))
        XCTAssertEqual(calls, 1)
        controller.finish(request, outcome: .success(itemCount: 3, hasMore: true))
        XCTAssertNotNil(controller.begin(.loadMore))
        XCTAssertNil(controller.begin(.loadMore))
        XCTAssertEqual(calls, 2)
    }

    @MainActor
    func testExhaustedAndEmptyListsDoNotAppend() {
        let controller = BoneLoadController()
        controller.setContent(itemCount: 4, hasMore: false)
        XCTAssertNil(controller.begin(.loadMore))
        controller.setContent(itemCount: 0, hasMore: true)
        XCTAssertNil(controller.begin(.loadMore))
    }

    @MainActor
    func testAppendFailureKeepsContentAndAllowsExplicitRetry() throws {
        let controller = BoneLoadController()
        controller.setContent(itemCount: 5, hasMore: true)
        let request = try XCTUnwrap(controller.begin(.loadMore))
        controller.finish(request, outcome: .failure(message: "离线"))
        XCTAssertEqual(controller.state.content, .content)
        XCTAssertEqual(controller.state.itemCount, 5)
        XCTAssertEqual(controller.state.failedKind, .loadMore)
        XCTAssertTrue(controller.state.hasMore)
        let retry = try XCTUnwrap(controller.begin(.loadMore))
        XCTAssertNotEqual(retry.id, request.id)
        controller.finish(retry, outcome: .success(itemCount: 10, hasMore: false))
        XCTAssertNil(controller.state.errorMessage)
        XCTAssertEqual(controller.state.itemCount, 10)
    }

    @MainActor
    func testInitialFailureIsNotEmptyAndDoesNotApplyData() throws {
        let controller = BoneLoadController()
        let request = try XCTUnwrap(controller.begin())
        var applied = false
        controller.finish(request, outcome: .failure(message: "请求失败")) { applied = true }
        XCTAssertFalse(applied)
        XCTAssertEqual(controller.state.content, .failed("请求失败"))
    }

    @MainActor
    func testCancelAfterSupersedingRequestRestoresOriginalState() throws {
        let controller = BoneLoadController()
        controller.setContent(itemCount: 12, hasMore: true)
        let original = controller.state
        let append = try XCTUnwrap(controller.begin(.loadMore))
        let refresh = try XCTUnwrap(controller.begin(.refresh))
        XCTAssertEqual(controller.cancel(), refresh)
        XCTAssertEqual(controller.state, original)
        XCTAssertFalse(controller.finish(append, outcome: .success(itemCount: 24, hasMore: false)))
        XCTAssertFalse(controller.finish(refresh, outcome: .success(itemCount: 1, hasMore: false)))
    }

    @MainActor
    func testSetContentInvalidatesInFlightRequest() throws {
        let controller = BoneLoadController()
        let request = try XCTUnwrap(controller.begin())
        controller.setContent(itemCount: 7, hasMore: false)
        XCTAssertFalse(controller.finish(request, outcome: .failure(message: "旧错误")))
        XCTAssertEqual(controller.state.content, .content)
        XCTAssertNil(controller.state.errorMessage)
    }

    @MainActor
    func testStateObserverCanCancelBeforeTaskStarts() {
        let controller = BoneLoadController()
        var requests = 0
        controller.onRequest = { _ in requests += 1 }
        controller.onStateChange = { [weak controller] state in
            if state.isLoading { controller?.cancel() }
        }
        controller.begin()
        XCTAssertEqual(requests, 0)
        XCTAssertEqual(controller.state.content, .idle)
    }

    @MainActor
    func testSuccessfulDataCommitRunsExactlyOnce() throws {
        let controller = BoneLoadController()
        let request = try XCTUnwrap(controller.begin())
        var commits = 0
        XCTAssertTrue(controller.finish(request, outcome: .success(itemCount: 2, hasMore: true)) { commits += 1 })
        XCTAssertFalse(controller.finish(request, outcome: .success(itemCount: 9, hasMore: false)) { commits += 1 })
        XCTAssertEqual(commits, 1)
        XCTAssertEqual(controller.state.itemCount, 2)
    }

    @MainActor
    func testIndependentControllersDoNotShareState() throws {
        let first = BoneLoadController()
        let second = BoneLoadController()
        let request = try XCTUnwrap(first.begin())
        XCTAssertFalse(second.isCurrent(request))
        XCTAssertEqual(second.state.content, .idle)
        first.finish(request, outcome: .success(itemCount: 3, hasMore: false))
        XCTAssertEqual(second.state.itemCount, 0)
    }
}
