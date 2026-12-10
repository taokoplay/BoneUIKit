import UIKit

/// 管理动态背景在各窗口场景中的并发播放预算。
@MainActor
public enum ShellBackgroundPlaybackBudget {
    private static var limit = 1
    private static let coordinator = ShellBackgroundPlaybackCoordinator()

    /// 每个窗口场景最多同时播放的动态背景数量。
    /// 设置值会被限制在 0 到 3 之间，并立即触发重新分配。
    public static var maximumActivePerScene: Int {
        get { limit }
        set { limit = min(3, max(0, newValue)); coordinator.rebalance() }
    }

    /// 统计指定场景中当前正在播放的背景数量。
    /// - Parameter scene: 要统计的窗口场景；为空时统计所有场景及旧式窗口。
    /// - Returns: 当前正在播放的背景数量。
    public static func activeCount(in scene: UIWindowScene? = nil) -> Int {
        coordinator.activeCount(in: scene)
    }

    static func register(_ view: ShellBackgroundView) { coordinator.register(view) }
    static func rebalance() { coordinator.rebalance() }
}

@MainActor
private final class ShellBackgroundPlaybackCoordinator {
    private final class Entry {
        weak var view: ShellBackgroundView?
        init(_ view: ShellBackgroundView) { self.view = view }
    }
    private var entries: [Entry] = []
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var allocating = false
    private var allocationPending = false

    init() {
        let names: [Notification.Name] = [
            UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification,
            UIApplication.didEnterBackgroundNotification, UIApplication.willEnterForegroundNotification,
            UIApplication.didReceiveMemoryWarningNotification,
            UIScene.didActivateNotification, UIScene.willDeactivateNotification,
            UIScene.didEnterBackgroundNotification, UIScene.willEnterForegroundNotification,
            UIWindow.didBecomeVisibleNotification, UIWindow.didBecomeHiddenNotification,
            UIAccessibility.reduceMotionStatusDidChangeNotification,
            UIAccessibility.reduceTransparencyStatusDidChangeNotification,
            .NSProcessInfoPowerStateDidChange
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] notification in
                Task { @MainActor in self?.environmentChanged(notification.name) }
            })
        }
    }

    func register(_ view: ShellBackgroundView) {
        entries.removeAll { $0.view == nil }
        guard !entries.contains(where: { $0.view === view }) else { return }
        entries.append(Entry(view))
    }

    func activeCount(in scene: UIWindowScene?) -> Int {
        entries.removeAll { $0.view == nil }
        return entries.compactMap(\.view).filter {
            $0.isPlaybackRunning && (scene == nil || $0.window?.windowScene === scene)
        }.count
    }

    func rebalance() {
        if allocating { allocationPending = true; return }
        allocating = true
        repeat {
            allocationPending = false
            allocate()
        } while allocationPending
        allocating = false
    }

    private func allocate() {
        entries.removeAll { $0.view == nil }
        let live = entries.compactMap { entry -> ShellBackgroundView? in
            guard let view = entry.view, view.configuration?.source.isDynamic == true else { return nil }
            return view
        }
        let limit = ShellBackgroundPlaybackBudget.maximumActivePerScene
        var budgetReason: String { "Playback paused by scene budget (limit \(limit))." }
        if live.count == 1, let view = live.first {
            let reason = view.backgroundPlaybackBlockReason ?? (limit == 0 ? budgetReason : nil)
            view.backgroundSetBudgetGranted(reason == nil, reason: reason)
        } else if !live.isEmpty {
            // The stable sort preserves registration order for equal priorities.
            let candidates = live.filter { $0.backgroundPlaybackBlockReason == nil }
                .sorted { $0.playbackPriority > $1.playbackPriority }
            var counts: [ObjectIdentifier?: Int] = [:]
            var granted = Set<ObjectIdentifier>()
            for view in candidates {
                let scene = view.window?.windowScene.map(ObjectIdentifier.init)
                if counts[scene, default: 0] < limit {
                    counts[scene, default: 0] += 1
                    granted.insert(ObjectIdentifier(view))
                }
            }
            // Release slots before granting them. A status callback can invalidate the decision.
            for view in live where !granted.contains(ObjectIdentifier(view)) {
                view.backgroundSetBudgetGranted(false, reason: view.backgroundPlaybackBlockReason ?? budgetReason)
            }
            for view in candidates where granted.contains(ObjectIdentifier(view)) {
                guard !allocationPending, view.backgroundPlaybackBlockReason == nil else {
                    allocationPending = true
                    return
                }
                view.backgroundSetBudgetGranted(true, reason: nil)
            }
        }
        // An ancestor's visibility can change without notifying the background view.
        let needsTimer = live.contains { $0.backgroundRequestsPlayback && $0.window != nil }
        if needsTimer && timer == nil {
            let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.rebalance() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !needsTimer {
            timer?.invalidate()
            timer = nil
        }
    }

    private func environmentChanged(_ name: Notification.Name) {
        if name == UIApplication.didReceiveMemoryWarningNotification {
            ShellBackgroundCache.removeAll()
            for entry in entries { entry.view?.backgroundReleaseForMemoryPressure() }
        } else if name == UIApplication.didBecomeActiveNotification || name == UIScene.didActivateNotification {
            for entry in entries { entry.view?.backgroundResumeAfterActivation() }
        }
        rebalance()
    }

    deinit {
        timer?.invalidate()
        for token in observers { NotificationCenter.default.removeObserver(token) }
    }
}
