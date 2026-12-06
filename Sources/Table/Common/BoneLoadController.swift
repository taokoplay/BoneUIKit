import Foundation

/// 本次加载的用途；分页页码和游标由宿主管理。
public enum BoneLoadKind: Hashable, Sendable {
    case initial
    case refresh
    case loadMore
}

/// 加载请求标识。重新刷新、重置或取消后，旧标识不能再提交结果。
public struct BoneLoadRequest: Equatable, Hashable, Sendable {
    public let id: UUID
    public let kind: BoneLoadKind

    internal init(kind: BoneLoadKind) {
        self.id = UUID()
        self.kind = kind
    }
}

/// 列表内容的展示状态，与当前是否正在刷新分开。
public enum BoneContentState: Equatable, Sendable {
    case idle
    case loading
    case content
    case empty
    case failed(String)
}

/// 宿主提交的加载结果。itemCount 为更新后的总条目数，而不是本页数量。
public enum BoneLoadOutcome: Equatable, Sendable {
    case success(itemCount: Int, hasMore: Bool)
    case failure(message: String)
}

/// 当前状态快照；保留已有内容时，错误通过 errorMessage 和 failedKind 提供。
public struct BoneListState: Equatable, Sendable {
    public internal(set) var content: BoneContentState = .idle
    public internal(set) var activeRequest: BoneLoadRequest?
    public internal(set) var itemCount: Int = 0
    public internal(set) var hasMore: Bool = false
    public internal(set) var errorMessage: String?
    public internal(set) var failedKind: BoneLoadKind?

    public var isLoading: Bool { self.activeRequest != nil }
}

/// 两种原生视图共用的状态控制器。只管理展示和请求有效性，不执行网络请求。
@MainActor
public final class BoneLoadController {
    public private(set) var state = BoneListState()

    /// 开始请求时同步调用；宿主在此启动自己的任务。
    public var onRequest: ((BoneLoadRequest) -> Void)?
    /// 状态更新通知。修改此回调不会影响 SDK 内部展示。
    public var onStateChange: ((BoneListState) -> Void)?

    internal var renderState: ((BoneListState) -> Void)?
    private var cancellationState: BoneListState?

    public init() {}

    /// 开始加载。相同操作防重；刷新可取代加载更多；加载更多要求有数据且 hasMore 为 true。
    /// - Returns: 新请求，或因重复操作/分页条件不满足返回 nil。
    @discardableResult
    public func begin(_ kind: BoneLoadKind = .initial) -> BoneLoadRequest? {
        if let active = self.state.activeRequest {
            guard kind != .loadMore, active.kind != kind else { return nil }
        }
        if kind == .loadMore {
            guard !self.state.isLoading, self.state.itemCount > 0, self.state.hasMore else { return nil }
        }
        if self.cancellationState == nil {
            self.cancellationState = self.state
        }
        let request = BoneLoadRequest(kind: kind)
        self.state.activeRequest = request
        self.state.errorMessage = nil
        self.state.failedKind = nil
        if self.state.itemCount == 0 {
            self.state.content = .loading
        }
        self.notify()
        // 状态监听方可能已取消或取代请求；仅启动仍有效的请求。
        if self.isCurrent(request) {
            self.onRequest?(request)
        }
        return request
    }

    /// 判断请求是否仍属于本次列表状态；异步处理数据前也可使用此方法。
    public func isCurrent(_ request: BoneLoadRequest) -> Bool {
        self.state.activeRequest == request
    }

    /// 提交结果；过期请求不会执行 applyData，也不会改变展示状态。
    /// - Parameters:
    ///   - request: begin 返回的请求。
    ///   - outcome: 结果及更新后的总条目数。
    ///   - applyData: 成功时同步更新宿主数据和列表。不要在此闭包中开始新请求或等待异步任务。
    /// - Returns: 请求有效且结果已接受时为 true。
    @discardableResult
    public func finish(
        _ request: BoneLoadRequest,
        outcome: BoneLoadOutcome,
        applyData: (() -> Void)? = nil
    ) -> Bool {
        guard self.isCurrent(request) else { return false }
        switch outcome {
        case .success(let count, let hasMore):
            applyData?()
            guard self.isCurrent(request) else { return false }
            self.state.itemCount = max(0, count)
            self.state.hasMore = hasMore
            self.state.content = count > 0 ? .content : .empty
            self.state.errorMessage = nil
            self.state.failedKind = nil
        case .failure(let message):
            self.state.errorMessage = message
            self.state.failedKind = request.kind
            self.state.content = self.state.itemCount > 0 ? .content : .failed(message)
        }
        self.state.activeRequest = nil
        self.cancellationState = nil
        self.notify()
        return true
    }

    /// 取消本次结果消费并恢复加载前状态；底层网络任务仍由宿主取消。
    @discardableResult
    public func cancel() -> BoneLoadRequest? {
        guard let request = self.state.activeRequest else { return nil }
        self.state = self.cancellationState ?? BoneListState()
        self.state.activeRequest = nil
        self.cancellationState = nil
        self.notify()
        return request
    }

    /// 展示宿主已有数据，同时使未完成请求失效。原生 reloadData 不会隐式调用本方法。
    public func setContent(itemCount: Int, hasMore: Bool = false) {
        self.state = BoneListState()
        self.state.itemCount = max(0, itemCount)
        self.state.hasMore = hasMore
        self.state.content = itemCount > 0 ? .content : .empty
        self.cancellationState = nil
        self.notify()
    }

    private func notify() {
        let snapshot = self.state
        self.renderState?(snapshot)
        self.onStateChange?(snapshot)
    }
}

/// Table 与 Collection 共用的加载入口；不统一两者的数据源和 Cell 类型。
@MainActor
public protocol BoneListLoading: AnyObject {
    var loadController: BoneLoadController { get }
}

public extension BoneListLoading {
    var loadState: BoneListState { self.loadController.state }

    var onLoad: ((BoneLoadRequest) -> Void)? {
        get { self.loadController.onRequest }
        set { self.loadController.onRequest = newValue }
    }

    @discardableResult
    func beginLoading(_ kind: BoneLoadKind = .initial) -> BoneLoadRequest? {
        self.loadController.begin(kind)
    }

    @discardableResult
    func finishLoading(
        _ request: BoneLoadRequest,
        outcome: BoneLoadOutcome,
        applyData: (() -> Void)? = nil
    ) -> Bool {
        self.loadController.finish(request, outcome: outcome, applyData: applyData)
    }

    @discardableResult
    func cancelLoading() -> BoneLoadRequest? {
        self.loadController.cancel()
    }

    func setContentState(itemCount: Int, hasMore: Bool = false) {
        self.loadController.setContent(itemCount: itemCount, hasMore: hasMore)
    }
}
