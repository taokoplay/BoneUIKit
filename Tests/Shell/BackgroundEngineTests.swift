import XCTest
import UIKit
import ImageIO
import UniformTypeIdentifiers
import WebKit
@testable import BoneShellKit

@MainActor
final class BackgroundEngineTests: XCTestCase {
    func testResourceConfigurationEqualityAndSourceKinds() {
        let url = URL(fileURLWithPath: "/tmp/background.png")
        let sameColor = UIColor(red: 0.2, green: 0.3, blue: 0.4, alpha: 1)
        XCTAssertEqual(ShellBackgroundResource.asset("Sky", bundle: .main), .asset("Sky", bundle: .main))
        XCTAssertNotEqual(ShellBackgroundResource.file(url), .remote(url))
        let first = ShellBackgroundConfiguration(source: .color(sameColor), poster: .file(url))
        var second = ShellBackgroundConfiguration(
            source: .color(UIColor(red: 0.2, green: 0.3, blue: 0.4, alpha: 1)), poster: .file(url))
        XCTAssertEqual(first, second)
        second.overlayColor = .black
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(ShellBackgroundConfiguration(source: .image(.file(url))).transitionDuration, 0.15)
        let cases: [(ShellBackgroundSource, String, Bool)] = [
            (.none, "none", false), (.color(.red), "color", false),
            (.image(.file(url)), "image", false), (.animatedImage(.file(url)), "animatedImage", true),
            (.video(url), "video", true), (.htmlFile(url), "html", true),
            (.htmlString("<html></html>", baseURL: nil), "html", true), (.htmlURL(url), "html", true)
        ]
        for (source, kind, dynamic) in cases {
            XCTAssertEqual(source.kindName, kind)
            XCTAssertEqual(source.isDynamic, dynamic)
            XCTAssertEqual(source.isEmpty, kind == "none")
        }
    }

    func testConcurrentRequestsMergeThenHitMemoryCache() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png()
        let both = expectation(description: "both clients receive the shared image")
        both.expectedFulfillmentCount = 2
        var images: [ShellBackgroundPreparedImage] = []
        for _ in 0..<2 {
            request(url) { result in
                if case .success(let image) = result { images.append(image) }
                else { XCTFail("Fixture did not decode: \(result)") }
                both.fulfill()
            }
        }
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        await fulfillment(of: [both], timeout: 5)
        XCTAssertEqual(images.count, 2)
        if images.count == 2 { XCTAssertTrue(images[0] === images[1]) }
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 1)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 2)
        _ = try await load(url)
        XCTAssertEqual(ShellBackgroundCache.statistics.cacheHitCount, 1)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 1)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 0)
    }

    func testRemoveAllRequiresAnotherDecode() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png()
        _ = try await load(url)
        ShellBackgroundCache.removeAll()
        _ = try await load(url)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 2)
        XCTAssertEqual(ShellBackgroundCache.statistics.cacheHitCount, 0)
    }

    func testClearingAnInFlightRequestCompletesItsClientsAndDoesNotReuseTheOldJob() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png()
        let other = try png()
        let ready = expectation(description: "replacement job completes")
        var jobs: [ShellBackgroundCache.Job] = []
        var replacement: ShellBackgroundCache.Job?
        var cancelledClients: [Int] = []
        for (client, resource) in [url, url, other].enumerated() {
            let job = request(resource) { result in
                guard case .failure = result else { return XCTFail("Cleared job delivered an image") }
                XCTAssertTrue(jobs.allSatisfy { $0.wasCancelledByReset })
                cancelledClients.append(client)
                if cancelledClients.count == 1 {
                    replacement = self.request(url) { result in
                        if case .failure(let error) = result { XCTFail("Replacement failed: \(error)") }
                        ready.fulfill()
                    }
                }
            }
            jobs.append(job)
        }
        XCTAssertTrue(jobs[0] === jobs[1])
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 2)
        ShellBackgroundCache.removeAll()
        XCTAssertEqual(cancelledClients.sorted(), [0, 1, 2])
        let newJob = try XCTUnwrap(replacement)
        XCTAssertFalse(newJob === jobs[0])
        XCTAssertFalse(newJob.wasCancelledByReset)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        await fulfillment(of: [ready], timeout: 5)
        XCTAssertEqual(cancelledClients.sorted(), [0, 1, 2])
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 0)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 4)
        XCTAssertEqual(ShellBackgroundCache.statistics.cacheHitCount, 0)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 1)
    }

    func testFileModificationAndAppearanceInvalidateMemoryEntry() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png()
        _ = try await load(url)
        _ = try await load(url)
        let modified = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        try FileManager.default.setAttributes([.modificationDate: (modified ?? Date()).addingTimeInterval(5)],
                                             ofItemAtPath: url.path)
        _ = try await load(url)
        _ = try await load(url, traits: UITraitCollection(userInterfaceStyle: .dark))
        XCTAssertEqual(ShellBackgroundCache.statistics.cacheHitCount, 1)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 3)
    }

    func testDamagedFileReportsFailureAndKeepsFallback() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try fixtureURL(extension: "png")
        try Data("This is not an image".utf8).write(to: url)
        let failed = expectation(description: "damaged image fails asynchronously")
        let view = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 100, height: 50))
        let video = ShellBackgroundView(frame: view.frame)
        let config = ShellBackgroundConfiguration(source: .image(.file(url)), fallbackColor: .magenta)
        let withPoster = ShellBackgroundConfiguration(source: .video(url), poster: .file(url))
        let posterFailed = expectation(description: "paused video receives the same resource failure")
        view.onStatusChange = { status in
            if status.phase == .failed {
                // The shared job has finished, but the poster subscriber is still awaiting delivery.
                ShellBackgroundCache.removeAll()
                video.apply(withPoster)
                failed.fulfill()
            }
        }
        video.onStatusChange = { status in
            if status.detail?.contains("Poster failed:") == true { posterFailed.fulfill() }
        }
        view.apply(config)
        video.apply(withPoster)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        await fulfillment(of: [failed, posterFailed], timeout: 5)
        XCTAssertEqual(view.status.phase, .failed)
        XCTAssertEqual(view.status.sourceKind, "image")
        XCTAssertFalse(view.status.detail?.isEmpty ?? true)
        XCTAssertTrue(view.backgroundColor?.isEqual(UIColor.magenta) == true)
        XCTAssertFalse(view.isPlaybackRunning)
        let resourceDetail = try XCTUnwrap(view.status.detail).replacingOccurrences(of: "Image failed: ", with: "")
        XCTAssertEqual(video.status.phase, .paused)
        XCTAssertTrue(video.status.detail?.contains("Poster failed: \(resourceDetail)") == true)
        let mainFailure = view.status, posterDiagnostic = video.status
        view.apply(config)
        video.apply(withPoster)
        XCTAssertEqual(view.status, mainFailure)
        XCTAssertEqual(video.status, posterDiagnostic)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 2)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 1)
        view.stopAndRelease()
    }

    func testOldImageCompletionCannotReplaceNewColorConfiguration() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png(width: 320, height: 160)
        let view = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 100, height: 50))
        let config = ShellBackgroundConfiguration(source: .image(.file(url)), poster: .file(url))
        view.apply(config)
        ShellBackgroundCache.removeAll()
        view.apply(config)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 4)
        view.apply(ShellBackgroundConfiguration(source: .color(.blue)))
        // Join the retried job after both view subscriptions, so both stale callbacks have run.
        _ = try await load(url, targetSize: view.bounds.size, traits: view.traitCollection,
                           scale: view.traitCollection.displayScale > 0 ? view.traitCollection.displayScale : UIScreen.main.scale)
        XCTAssertEqual(view.configuration?.source, .color(.blue))
        XCTAssertEqual(view.status.phase, .ready)
        XCTAssertEqual(view.status.sourceKind, "color")
        XCTAssertEqual(view.status.pixelSize, .zero)
        XCTAssertFalse(view.isPlaybackRunning)
        view.stopAndRelease()
    }

    func testApplyingSameConfigurationAndSmallResizeDoesNotRequestAgain() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png(width: 640, height: 320)
        let config = ShellBackgroundConfiguration(source: .image(.file(url)), transitionDuration: 0)
        let view = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 100, height: 50))
        let ready = expectation(description: "initial image ready")
        view.onStatusChange = { status in if status.phase == .ready { ready.fulfill() } }
        view.apply(config)
        await fulfillment(of: [ready], timeout: 5)
        view.onStatusChange = nil
        let requests = ShellBackgroundCache.statistics.requestCount
        view.apply(config)
        view.bounds.size.width += 0.1
        view.setNeedsLayout()
        view.layoutIfNeeded()
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, requests)
        let resized = expectation(description: "large resize creates a different thumbnail")
        view.onStatusChange = { status in if status.phase == .ready { resized.fulfill() } }
        view.bounds.size.width = 3000
        view.setNeedsLayout()
        view.layoutIfNeeded()
        await fulfillment(of: [resized], timeout: 5)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 2)
        XCTAssertLessThanOrEqual(view.status.pixelSize.width, 2048)
        view.stopAndRelease()
    }

    func testClearedImageRetriesOnlyOnTheNextExplicitApply() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png(width: 40, height: 40)
        let config = ShellBackgroundConfiguration(source: .image(.file(url)), transitionDuration: 0)
        let view = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 36, height: 36))
        let ready = expectation(description: "same image becomes ready without releasing the view")
        view.onStatusChange = { status in if status.phase == .ready { ready.fulfill() } }
        view.apply(config)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        ShellBackgroundCache.removeAll()
        XCTAssertEqual(view.status.phase, .failed)
        for _ in 0..<3 { view.setNeedsLayout(); view.layoutIfNeeded() }
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 1)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 0)

        view.apply(config)
        XCTAssertEqual(view.status.phase, .loading)
        view.apply(config)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 2)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        await fulfillment(of: [ready], timeout: 5)
        XCTAssertEqual(view.status.phase, .ready)
        XCTAssertGreaterThan(view.status.pixelSize.width, 0)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 1)
        ShellBackgroundCache.removeAll()
        view.apply(config)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 2)
    }

    func testReapplyDuringMergedResetIgnoresOldImageAndVideoPosterCallbacks() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png()
        let frame = CGRect(x: 0, y: 0, width: 36, height: 36)
        let first = ShellBackgroundView(frame: frame)
        let image = ShellBackgroundView(frame: frame)
        let video = ShellBackgroundView(frame: frame)
        let config = ShellBackgroundConfiguration(source: .image(.file(url)), transitionDuration: 0)
        let withPoster = ShellBackgroundConfiguration(source: .video(url), poster: .file(url))
        first.apply(config)
        image.apply(config)
        video.apply(withPoster)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        let imageReady = expectation(description: "replacement image is ready")
        let posterReady = expectation(description: "replacement video poster is visible")
        first.onStatusChange = { status in
            if status.phase == .failed {
                // These two subscribers have not received their old cancellation callbacks yet.
                image.apply(config)
                video.apply(withPoster)
            }
        }
        image.onStatusChange = { status in
            XCTAssertNotEqual(status.phase, .failed)
            if status.phase == .ready { imageReady.fulfill() }
        }
        video.onStatusChange = { status in
            XCTAssertFalse(status.detail?.contains("Poster failed:") == true)
            if status.pixelSize != .zero { posterReady.fulfill() }
        }
        ShellBackgroundCache.removeAll()
        first.setNeedsLayout()
        first.layoutIfNeeded()
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 5)
        video.apply(withPoster)
        XCTAssertEqual(image.status.phase, .loading)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 5)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        await fulfillment(of: [imageReady, posterReady], timeout: 5)
        XCTAssertEqual(first.status.phase, .failed)
        XCTAssertEqual(image.status.phase, .ready)
        XCTAssertEqual(video.status.phase, .paused)
        XCTAssertFalse(video.isPlaybackRunning)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 1)
    }

    func testExplicitVideoPosterRetryWaitsForNonemptyBounds() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try png()
        let view = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 36, height: 36))
        let config = ShellBackgroundConfiguration(source: .video(url), poster: .file(url))
        view.apply(config)
        ShellBackgroundCache.removeAll()
        XCTAssertEqual(view.status.phase, .paused)
        XCTAssertTrue(view.status.detail?.contains("Poster failed:") == true)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 1)

        let size = view.bounds.size
        view.bounds.size = .zero
        view.apply(config)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 1)
        let ready = expectation(description: "next usable layout starts the authorized poster retry")
        view.onStatusChange = { status in if status.pixelSize != .zero { ready.fulfill() } }
        view.bounds.size = size
        view.setNeedsLayout()
        view.layoutIfNeeded()
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
        view.apply(config)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 2)
        await fulfillment(of: [ready], timeout: 5)
        XCTAssertEqual(view.status.phase, .paused)
        XCTAssertFalse(view.status.detail?.contains("Poster failed:") == true)
    }

    func testReapplyRetriesOnlyThePendingResourceWhenImageAndPosterLoadSeparately() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let image = try png(), poster = try png()
        let view = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 36, height: 36))
        let config = ShellBackgroundConfiguration(source: .image(.file(image)), poster: .file(poster))
        let ready = expectation(description: "both image views have their resources")
        var didClear = false
        view.onStatusChange = { [weak view] status in
            guard let view = view, !didClear, status.pixelSize != .zero else { return }
            didClear = true
            // Either resource can finish first. Its job is already complete while the other is in flight.
            let remaining = status.phase == .ready ? poster : image
            XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 1)
            ShellBackgroundCache.removeAll()
            view.apply(config)
            XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 3)

            let traitScale = view.traitCollection.displayScale
            ShellBackgroundCache.load(.file(remaining), targetSize: view.bounds.size,
                                      scale: traitScale > 0 ? traitScale : UIScreen.main.scale,
                                      traits: view.traitCollection, animated: false) { result in
                if case .failure(let error) = result { XCTFail("Pending resource failed: \(error)") }
                ready.fulfill()
            }
        }
        view.apply(config)
        XCTAssertEqual(ShellBackgroundCache.statistics.inFlightCount, 2)
        await fulfillment(of: [ready], timeout: 5)
        XCTAssertEqual(view.status.phase, .ready)
        XCTAssertEqual(view.subviews.compactMap { ($0 as? UIImageView)?.image }.count, 2)
        XCTAssertEqual(ShellBackgroundCache.statistics.requestCount, 4)
    }

    func testGIFPrefetchPreparesTimingAndFirstFrameWithoutPlayback() async throws {
        resetCache()
        defer { ShellBackgroundCache.removeAll() }
        let url = try gif()
        let traits = UITraitCollection(userInterfaceStyle: .light)
        let config = ShellBackgroundConfiguration(source: .animatedImage(.file(url)))
        ShellBackgroundCache.prefetch(config, targetSize: CGSize(width: 64, height: 32), scale: 1, traits: traits)
        let done = expectation(description: "prefetched GIF metadata is ready")
        var result: Result<ShellBackgroundPreparedImage, Error>?
        ShellBackgroundCache.load(.file(url), targetSize: CGSize(width: 64, height: 32), scale: 1,
                                  traits: traits, animated: true) { result = $0; done.fulfill() }
        await fulfillment(of: [done], timeout: 5)
        let prepared = try XCTUnwrap(result).get()
        let animation = try XCTUnwrap(prepared.animation)
        XCTAssertEqual(animation.durations.count, 2)
        XCTAssertEqual(animation.durations[0], 0.04, accuracy: 0.011)
        XCTAssertEqual(animation.durations[1], 0.15, accuracy: 0.011)
        XCTAssertGreaterThan(prepared.pixelSize.width, 0)
        XCTAssertEqual(ShellBackgroundCache.statistics.decodeCount, 1)
        XCTAssertEqual(ShellBackgroundPlaybackBudget.activeCount(), 0)
    }

    func testBudgetClampsAndOffscreenHTMLRemainsStaticWithoutWebView() async {
        let original = ShellBackgroundPlaybackBudget.maximumActivePerScene
        defer { ShellBackgroundPlaybackBudget.maximumActivePerScene = original }
        ShellBackgroundPlaybackBudget.maximumActivePerScene = Int.max
        XCTAssertEqual(ShellBackgroundPlaybackBudget.maximumActivePerScene, 3)
        ShellBackgroundPlaybackBudget.maximumActivePerScene = Int.min
        XCTAssertEqual(ShellBackgroundPlaybackBudget.maximumActivePerScene, 0)
        let view = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 100, height: 50))
        view.apply(ShellBackgroundConfiguration(source: .htmlString("<p>Background</p>", baseURL: nil)))
        view.setPlaybackActive(true)
        let checked = expectation(description: "offscreen background remains paused on the next run loop")
        DispatchQueue.main.async { checked.fulfill() }
        await fulfillment(of: [checked], timeout: 2)
        XCTAssertEqual(view.status.phase, .paused)
        XCTAssertNotNil(view.status.detail)
        XCTAssertFalse(view.isPlaybackRunning)
        XCTAssertFalse(view.subviews.contains { $0 is WKWebView })
        XCTAssertEqual(ShellBackgroundPlaybackBudget.activeCount(), 0)
        view.apply(ShellBackgroundConfiguration(source: .color(.red)))
        XCTAssertEqual(view.status.phase, .ready)
        XCTAssertFalse(view.isPlaybackRunning)
        view.stopAndRelease()
        XCTAssertNil(view.configuration)
        XCTAssertEqual(view.status.phase, .idle)
    }

    func testPlaybackRegistrationDoesNotRetainView() async {
        weak var released: ShellBackgroundView?
        autoreleasepool {
            let view = ShellBackgroundView()
            view.apply(ShellBackgroundConfiguration(source: .htmlString("<div></div>", baseURL: nil)))
            view.setPlaybackActive(true)
            released = view
        }
        let checked = expectation(description: "weak registration releases its background view")
        DispatchQueue.main.async { checked.fulfill() }
        await fulfillment(of: [checked], timeout: 2)
        XCTAssertNil(released)
    }

    func testBarBackgroundRepairsSiblingOrderAndFollowsGeometry() {
        let parent = UIView(frame: CGRect(x: 0, y: 0, width: 600, height: 400))
        let bar = UIView(frame: CGRect(x: 12, y: 24, width: 400, height: 58))
        let foreground = UIView()
        parent.addSubview(bar)
        let host = ShellBarBackgroundHost(bar: bar, container: parent, priority: 20)
        parent.insertSubview(foreground, belowSubview: bar)
        host.layout(in: bar)
        XCTAssertEqual(parent.subviews.map(ObjectIdentifier.init), [foreground, host.view, bar].map(ObjectIdentifier.init))
        XCTAssertEqual(host.view.frame, bar.frame)

        bar.frame = CGRect(x: 0, y: 8, width: 590, height: 72)
        bar.isHidden = true
        host.layout(in: bar)
        XCTAssertEqual(host.view.frame, bar.frame)
        XCTAssertTrue(host.view.isHidden)
        XCTAssertEqual(parent.subviews.count, 3)

        let otherParent = UIView()
        otherParent.addSubview(bar)
        host.layout(in: bar)
        XCTAssertTrue(otherParent.subviews.first === host.view)
        XCTAssertTrue(otherParent.subviews.last === bar)
    }

    func testStableBarLayoutReevaluatesAncestorVisibilityAndTransfersBudget() async throws {
        let oldLimit = ShellBackgroundPlaybackBudget.maximumActivePerScene
        ShellBackgroundPlaybackBudget.maximumActivePerScene = 1
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        let previousWindow = scene?.windows.first { $0.isKeyWindow }
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previousWindow?.makeKeyAndVisible()
            ShellBackgroundPlaybackBudget.maximumActivePerScene = oldLimit
        }

        let ancestor = UIView(frame: root.view.bounds)
        let first = ShellBackgroundView(frame: CGRect(x: 0, y: 0, width: 100, height: 60))
        let second = ShellBackgroundView(frame: first.frame.offsetBy(dx: 0, dy: 60))
        let bar = UIView(frame: CGRect(x: 0, y: 120, width: 120, height: 44))
        root.view.addSubview(ancestor)
        root.view.addSubview(second)
        root.view.addSubview(bar)
        ancestor.addSubview(first)
        let host = ShellBarBackgroundHost(bar: bar, container: root.view, priority: 20)
        defer { first.stopAndRelease(); second.stopAndRelease() }

        let resource = try gif()
        let config = ShellBackgroundConfiguration(source: .animatedImage(.file(resource)), transitionDuration: 0)
        let running = expectation(description: "higher priority animation is playing")
        let standby = expectation(description: "standby animation has decoded its first frame")
        first.onStatusChange = { [weak first] status in
            if status.phase == .ready {
                first?.onStatusChange = nil
                running.fulfill()
            }
        }
        second.onStatusChange = { [weak second] status in
            if status.phase == .paused, status.pixelSize != .zero {
                second?.onStatusChange = nil
                standby.fulfill()
            }
        }
        first.playbackPriority = 1
        first.apply(config)
        second.apply(config)
        first.setPlaybackActive(true)
        second.setPlaybackActive(true)
        await fulfillment(of: [running, standby], timeout: 5)
        XCTAssertTrue(first.isPlaybackRunning)
        XCTAssertFalse(second.isPlaybackRunning)
        first.playbackPriority = second.playbackPriority
        XCTAssertTrue(first.isPlaybackRunning, "Equal priorities keep registration order")

        ancestor.alpha = 0
        host.layout(in: bar)
        XCTAssertFalse(first.isPlaybackRunning)
        XCTAssertTrue(second.isPlaybackRunning)

        ancestor.alpha = 1
        host.layout(in: bar)
        XCTAssertTrue(first.isPlaybackRunning)
        XCTAssertFalse(second.isPlaybackRunning)

        first.frame.origin.x = -10_000
        host.layout(in: bar)
        XCTAssertFalse(first.isPlaybackRunning)
        XCTAssertTrue(second.isPlaybackRunning)
        XCTAssertEqual(ShellBackgroundPlaybackBudget.activeCount(in: window.windowScene), 1)

        var didStartBeforeRecomputing = false
        first.onStatusChange = { status in
            if status.phase == .ready { didStartBeforeRecomputing = true }
        }
        second.onStatusChange = { [weak second] status in
            if status.phase == .paused {
                second?.onStatusChange = nil
                ancestor.isHidden = true
            }
        }
        first.frame.origin.x = 0
        host.layout(in: bar)
        XCTAssertFalse(didStartBeforeRecomputing, "A callback hid the candidate before its grant")
        XCTAssertFalse(first.isPlaybackRunning)
        XCTAssertTrue(second.isPlaybackRunning)

        first.frame.origin.x = -10_000
        ancestor.isHidden = false
        second.onStatusChange = { [weak second] status in
            if status.phase == .paused {
                second?.onStatusChange = nil
                ShellBackgroundPlaybackBudget.maximumActivePerScene = 0
            }
        }
        first.frame.origin.x = 0
        host.layout(in: bar)
        XCTAssertEqual(ShellBackgroundPlaybackBudget.maximumActivePerScene, 0)
        XCTAssertFalse(didStartBeforeRecomputing)
        XCTAssertEqual(ShellBackgroundPlaybackBudget.activeCount(in: window.windowScene), 0)
    }

    private func resetCache() {
        ShellBackgroundCache.removeAll()
        ShellBackgroundCache.memoryCostLimit = 48 * 1024 * 1024
        ShellBackgroundCache.resetStatistics()
    }

    @discardableResult
    private func request(_ url: URL, completion: @escaping ShellBackgroundCache.Completion) -> ShellBackgroundCache.Job {
        ShellBackgroundCache.load(.file(url), targetSize: CGSize(width: 64, height: 32), scale: 1,
                                  traits: UITraitCollection(userInterfaceStyle: .light), animated: false,
                                  completion: completion)
    }

    private func load(_ url: URL, targetSize: CGSize = CGSize(width: 64, height: 32),
                      traits: UITraitCollection = UITraitCollection(userInterfaceStyle: .light),
                      scale: CGFloat = 1) async throws -> ShellBackgroundPreparedImage {
        let done = expectation(description: "image request completes")
        var result: Result<ShellBackgroundPreparedImage, Error>?
        ShellBackgroundCache.load(.file(url), targetSize: targetSize, scale: scale, traits: traits, animated: false) {
            result = $0; done.fulfill()
        }
        await fulfillment(of: [done], timeout: 5)
        return try XCTUnwrap(result).get()
    }

    private func fixtureURL(extension ext: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("BoneBackgroundTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("fixture.\(ext)")
    }

    private func cgImage(width: Int = 64, height: Int = 32, red: CGFloat = 0.6) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                             bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: red, green: 0.2, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    private func png(width: Int = 64, height: Int = 32) throws -> URL {
        let url = try fixtureURL(extension: "png")
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try cgImage(width: width, height: height), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    private func gif() throws -> URL {
        let url = try fixtureURL(extension: "gif")
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 2, nil))
        for (red, delay) in [(CGFloat(0.3), 0.04), (CGFloat(0.8), 0.15)] {
            let properties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary
            CGImageDestinationAddImage(destination, try cgImage(red: red), properties)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }
}
