import UIKit
import XCTest
@testable import BoneZoomImageKit

@MainActor
final class ZoomImageTests: XCTestCase {
    func testInitialFitAndUnzoomedResizeCenterLandscapeImage() {
        let viewport = BoneZoomViewport(image: bitmap(400, 300), configuration: .init())
        let portrait = CGSize(width: 200, height: 300)
        viewport.fit(to: .zero)
        viewport.fit(to: portrait)
        XCTAssertEqual(viewport.zoomScale, 1)
        XCTAssertEqual(viewport.contentOffset, .zero)
        XCTAssertEqual(viewport.imageView.frame, CGRect(x: 0, y: 75, width: 200, height: 150))

        viewport.fit(to: CGSize(width: 300, height: 150))
        XCTAssertEqual(viewport.contentOffset, .zero)
        XCTAssertEqual(viewport.imageView.frame, CGRect(x: 50, y: 0, width: 200, height: 150))
        viewport.fit(to: portrait)
        XCTAssertEqual(viewport.imageView.frame, CGRect(x: 0, y: 75, width: 200, height: 150))
    }

    func testZoomedResizeRetainsScaleAndNormalizedVisibleCenter() {
        let host = WindowHost()
        defer { host.close() }
        let viewport = BoneZoomViewport(image: bitmap(100, 100), configuration: .init())
        host.container.addSubview(viewport)
        viewport.fit(to: CGSize(width: 300, height: 300))
        viewport.setZoomScale(2.2, animated: false)
        viewport.setContentOffset(CGPoint(x: 210, y: 145), animated: false)
        func focus() -> CGPoint {
            let center = CGPoint(x: viewport.bounds.midX, y: viewport.bounds.midY)
            let point = viewport.convert(center, to: viewport.imageView)
            return CGPoint(x: point.x / viewport.imageView.bounds.width, y: point.y / viewport.imageView.bounds.height)
        }
        let previous = focus()
        viewport.fit(to: CGSize(width: 420, height: 270))
        XCTAssertEqual(viewport.zoomScale, 2.2, accuracy: 0.001)
        XCTAssertEqual(focus().x, previous.x, accuracy: 0.003)
        XCTAssertEqual(focus().y, previous.y, accuracy: 0.003)
        let offset = viewport.contentOffset
        viewport.fit(to: viewport.bounds.size)
        XCTAssertEqual(viewport.contentOffset, offset)
    }

    func testCloseButtonFollowsSafeAreaAndSemanticTrailingEdge() {
        let host = WindowHost()
        defer { host.close() }
        host.presenter.additionalSafeAreaInsets = UIEdgeInsets(top: 14, left: 7, bottom: 5, right: 11)
        let zoom = BoneZoom.present(image: bitmap(80, 60), from: host.presenter, configuration: .init(reducesMotion: true))
        defer { zoom.dismiss() }
        for direction: UISemanticContentAttribute in [.forceLeftToRight, .forceRightToLeft] {
            zoom.semanticContentAttribute = direction
            zoom.setNeedsLayout()
            host.window.layoutIfNeeded()
            zoom.layoutIfNeeded()
            let safe = zoom.bounds.inset(by: zoom.safeAreaInsets)
            let button = zoom.closeButton.frame
            XCTAssertEqual(button.size, CGSize(width: 44, height: 44))
            XCTAssertEqual(button.minY, safe.minY + 4, accuracy: 0.5)
            if direction == .forceRightToLeft {
                XCTAssertEqual(button.minX, safe.minX + 8, accuracy: 0.5)
            } else {
                XCTAssertEqual(button.maxX, safe.maxX - 8, accuracy: 0.5)
            }
        }
    }

    func testAspectFillAndNestedClippingDriveTheExitTransition() throws {
        let host = WindowHost()
        defer { host.close() }
        let clip = UIView(frame: CGRect(x: 40, y: 55, width: 80, height: 65))
        clip.clipsToBounds = true
        host.container.addSubview(clip)
        let thumbnail = UIImageView(image: bitmap(100, 100))
        thumbnail.contentMode = .scaleAspectFill
        thumbnail.clipsToBounds = true
        thumbnail.frame = CGRect(x: -10, y: 10, width: 120, height: 80)
        clip.addSubview(thumbnail)
        let geometry = try XCTUnwrap(thumbnail.boneZoomSourceGeometry(in: host.container))
        XCTAssertEqual(geometry.contentFrame, CGRect(x: 30, y: 45, width: 120, height: 120))
        XCTAssertEqual(geometry.visibleFrame, CGRect(x: 40, y: 65, width: 80, height: 55))
        XCTAssertNil(thumbnail.boneZoomSourceGeometry(in: UIView()))

        let zoom = BoneZoom.present(image: try XCTUnwrap(thumbnail.image), from: host.presenter,
                                    sourceView: thumbnail, containerView: host.container, configuration: .init(reducesMotion: false))
        XCTAssertTrue(thumbnail.isHidden)
        XCTAssertTrue(zoom.transition.clipsToBounds)
        zoom.completeEntrance()
        // 来源在阅读器内滚动后，退出使用实时位置。
        clip.frame.origin.y += 17
        zoom.dismiss()
        XCTAssertEqual(zoom.transition.frame, geometry.visibleFrame.offsetBy(dx: 0, dy: 17))
        XCTAssertEqual(zoom.transition.imageView.frame, CGRect(x: -10, y: -20, width: 120, height: 120))
        zoom.removeFromSuperview()
        XCTAssertFalse(thumbnail.isHidden)
        clip.frame.origin.y += 800
        XCTAssertNil(thumbnail.boneZoomSourceGeometry(in: host.container))
    }

    func testExplicitGeometryAndBothPublicConveniences() throws {
        let host = WindowHost()
        defer { host.close() }
        let thumbnail = host.thumbnail()
        let image = try XCTUnwrap(thumbnail.image)
        let first = BoneZoom.present(image: image, from: host.presenter, sourceView: thumbnail)
        XCTAssertTrue(first.superview === host.presenter.view)
        first.removeFromSuperview()
        XCTAssertFalse(thumbnail.isHidden)
        let geometry = BoneZoomSourceGeometry(contentFrame: CGRect(x: 2, y: 3, width: 120, height: 90),
                                              visibleFrame: CGRect(x: 25, y: 30, width: 30, height: 20))
        let second = BoneZoom.present(image: image, from: host.presenter, sourceGeometry: geometry)
        XCTAssertTrue(second.superview === host.presenter.view)
        second.removeFromSuperview()

        host.container.bounds.origin = CGPoint(x: 9, y: 11)
        let third = BoneZoom.present(image: image, from: host.presenter, sourceGeometry: geometry,
                                     containerView: host.container, configuration: .init(reducesMotion: false))
        third.completeEntrance()
        third.dismiss()
        XCTAssertEqual(third.transition.frame, geometry.visibleFrame.offsetBy(dx: -9, dy: -11))
        XCTAssertEqual(third.transition.imageView.frame, CGRect(x: -23, y: -27, width: 120, height: 90))
        third.removeFromSuperview()
        let hidden = BoneZoomSourceGeometry(contentFrame: geometry.contentFrame, visibleFrame: .null)
        XCTAssertTrue(hidden.visibleFrame.isNull)
    }

    func testThumbnailReuseAndOverlappingSessionsRestoreTheOriginalVisibility() throws {
        let host = WindowHost()
        defer { host.close() }
        let thumbnail = host.thumbnail()
        let image = try XCTUnwrap(thumbnail.image)
        func open() -> BoneZoom {
            BoneZoom.present(image: image, from: host.presenter, sourceView: thumbnail,
                             containerView: host.container, configuration: .init(reducesMotion: true))
        }
        let first = open()
        let second = open()
        first.dismiss()
        XCTAssertTrue(thumbnail.isHidden)
        second.dismiss()
        XCTAssertFalse(thumbnail.isHidden)
        thumbnail.isHidden = true
        open().dismiss()
        XCTAssertTrue(thumbnail.isHidden)

        thumbnail.isHidden = false
        let old = open()
        let reused = bitmap(32, 32)
        thumbnail.image = reused
        XCTAssertFalse(thumbnail.isHidden)
        let current = BoneZoom.present(image: reused, from: host.presenter, sourceView: thumbnail,
                                       configuration: .init(reducesMotion: true))
        old.dismiss()
        XCTAssertTrue(thumbnail.isHidden)
        current.dismiss()
        XCTAssertFalse(thumbnail.isHidden)
        XCTAssertTrue(thumbnail.image === reused)
    }

    func testInterruptionDuringEntranceAndDetachingHostReleaseTheSource() async throws {
        let host = WindowHost()
        defer { host.close() }
        let thumbnail = host.thumbnail()
        let image = try XCTUnwrap(thumbnail.image)
        let config = BoneZoomConfiguration(animationDuration: 0.08, reducesMotion: false)
        func open() -> BoneZoom {
            BoneZoom.present(image: image, from: host.presenter, sourceView: thumbnail,
                             containerView: host.container, configuration: config)
        }
        let first = open()
        XCTAssertEqual(first.phase, .presenting)
        first.dismiss()
        first.dismiss()
        XCTAssertEqual(first.phase, .dismissing)
        first.replacePreviewImage(bitmap(32, 32))
        XCTAssertTrue(first.viewport.imageView.image === image)
        first.removeFromSuperview()
        XCTAssertFalse(thumbnail.isHidden)
        XCTAssertNil(first.transition.imageView.image)

        let second = open()
        await waitUntil { second.phase == .shown }
        XCTAssertTrue(thumbnail.isHidden)
        second.dismiss()
        await waitUntil { second.superview == nil }
        XCTAssertFalse(thumbnail.isHidden)
        let third = open()
        host.container.removeFromSuperview()
        XCTAssertEqual(third.phase, .finished)
        XCTAssertFalse(thumbnail.isHidden)
        XCTAssertNil(third.viewport.imageView.image)
        await waitUntil { third.superview == nil }
    }

    func testDecodedTwelveMegapixelReplacementPreservesZoomAndOffsetAndRejectsLateResult() throws {
        let host = WindowHost()
        defer { host.close() }
        let thumbnail = host.thumbnail()
        let zoom = BoneZoom.present(image: try XCTUnwrap(thumbnail.image), from: host.presenter,
                                    sourceView: thumbnail, containerView: host.container, configuration: .init(reducesMotion: true))
        let viewport = zoom.viewport
        viewport.setZoomScale(2.6, animated: false)
        viewport.setContentOffset(CGPoint(x: 91, y: 77), animated: false)
        let scale = viewport.zoomScale
        let offset = viewport.contentOffset
        let canvas = viewport.imageView.frame
        XCTAssertGreaterThan(scale, 2)
        XCTAssertGreaterThan(offset.x, 80)
        XCTAssertGreaterThan(offset.y, 70)
        weak var released: UIImage?
        autoreleasepool {
            let large = bitmap(4_000, 3_000)
            released = large
            XCTAssertEqual(large.cgImage?.width, 4_000)
            XCTAssertEqual(large.cgImage?.height, 3_000)
            zoom.replacePreviewImage(large)
            zoom.setNeedsLayout()
            zoom.layoutIfNeeded()
            XCTAssertTrue(viewport.imageView.image === large)
            XCTAssertEqual(viewport.zoomScale, scale)
            XCTAssertEqual(viewport.contentOffset, offset)
            XCTAssertEqual(viewport.imageView.frame, canvas)
            XCTAssertNil(zoom.transition.imageView.image)
            zoom.dismiss()
            zoom.replacePreviewImage(large)
        }
        XCTAssertNil(viewport.imageView.image)
        XCTAssertNil(zoom.transition.imageView.image)
        XCTAssertNil(released)
        XCTAssertFalse(thumbnail.isHidden)
    }

    func testTwentyShowCancelAndDismissCyclesReleaseEveryPreview() async throws {
        let host = WindowHost()
        defer { host.close() }
        let thumbnail = host.thumbnail()
        let preview = try XCTUnwrap(thumbnail.image)
        let large = bitmap(4_000, 3_000)
        var previews: [WeakPreview] = []
        for index in 0..<20 {
            let originallyHidden = index.isMultiple(of: 3)
            thumbnail.isHidden = originallyHidden
            autoreleasepool {
                let zoom = BoneZoom.present(image: preview, from: host.presenter, sourceView: thumbnail,
                                            containerView: host.container, configuration: .init(animationDuration: 0, reducesMotion: false))
                previews.append(WeakPreview(zoom))
                zoom.replacePreviewImage(large)
                zoom.beginDrag()
                zoom.updateDrag(CGPoint(x: 21, y: 52))
                if index.isMultiple(of: 2) {
                    zoom.cancelDrag()
                    XCTAssertTrue(thumbnail.isHidden)
                    XCTAssertEqual(zoom.viewport.transform, .identity)
                    zoom.dismiss()
                } else {
                    zoom.endDrag(CGPoint(x: 21, y: 200), velocity: .zero)
                }
                XCTAssertNil(zoom.superview)
                XCTAssertNil(zoom.viewport.imageView.image)
                XCTAssertEqual(thumbnail.isHidden, originallyHidden)
            }
        }
        await waitUntil { previews.allSatisfy { $0.value == nil } }
        XCTAssertFalse(host.container.subviews.contains { $0 is BoneZoom })
    }

    func testGesturePrecedenceDoubleTapPinchTopEdgeCancelAndFlick() throws {
        let host = WindowHost()
        defer { host.close() }
        let thumbnail = host.thumbnail()
        let zoom = BoneZoom.present(image: try XCTUnwrap(thumbnail.image), from: host.presenter,
                                    sourceView: thumbnail, containerView: host.container,
                                    configuration: .init(animationDuration: 0, reducesMotion: false))
        let direct = try XCTUnwrap(zoom.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
        let driver = try XCTUnwrap(direct.delegate as? BoneZoomGestures)
        let pinch = try XCTUnwrap(zoom.viewport.pinchGestureRecognizer)
        let double = try XCTUnwrap(zoom.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first { $0.numberOfTapsRequired == 2 })
        XCTAssertEqual(direct.maximumNumberOfTouches, 1)
        XCTAssertTrue(driver.gestureRecognizerShouldBegin(direct))
        XCTAssertTrue(driver.gestureRecognizer(direct, shouldRecognizeSimultaneouslyWith: pinch))
        XCTAssertFalse(driver.gestureRecognizer(direct, shouldRecognizeSimultaneouslyWith: double))
        XCTAssertTrue(zoom.viewport.viewForZooming(in: zoom.viewport) === zoom.viewport.imageView)
        driver.tapped(double)
        XCTAssertEqual(zoom.viewport.zoomScale, 2, accuracy: 0.01)
        XCTAssertFalse(driver.gestureRecognizerShouldBegin(direct))

        let pan = PanInput()
        pan.inputState = .began
        driver.scrollPanned(pan)
        pan.inputState = .changed
        pan.speed = CGPoint(x: 0, y: 200)
        pan.distance = CGPoint(x: 0, y: 60)
        zoom.viewport.contentOffset.y = 40
        driver.scrollPanned(pan)
        XCTAssertEqual(zoom.phase, .shown)
        zoom.viewport.contentOffset.y = 0
        pan.speed = CGPoint(x: 300, y: 60)
        driver.scrollPanned(pan)
        XCTAssertEqual(zoom.phase, .shown)
        pan.speed = CGPoint(x: 0, y: 200)
        driver.scrollPanned(pan)
        pan.distance.y += 50
        driver.scrollPanned(pan)
        XCTAssertEqual(zoom.phase, .dragging)
        XCTAssertEqual(zoom.viewport.transform.ty, 50, accuracy: 0.01)
        zoom.viewport.scrollViewWillBeginZooming(zoom.viewport, with: zoom.viewport.imageView)
        XCTAssertEqual(zoom.phase, .shown)
        XCTAssertEqual(zoom.viewport.transform, .identity)
        pan.inputState = .ended
        pan.distance.y = 500
        driver.scrollPanned(pan)
        XCTAssertEqual(zoom.phase, .shown)
        driver.tapped(double)
        XCTAssertEqual(zoom.viewport.zoomScale, 1, accuracy: 0.01)

        pan.distance = CGPoint(x: -20, y: -30)
        pan.inputState = .began
        driver.directPanned(pan)
        XCTAssertEqual(zoom.viewport.transform.tx, -20, accuracy: 0.01)
        XCTAssertEqual(zoom.viewport.transform.ty, -30, accuracy: 0.01)
        pan.inputState = .cancelled
        driver.directPanned(pan)
        XCTAssertEqual(zoom.phase, .shown)
        XCTAssertTrue(zoom.viewport.bounces)
        pan.distance = CGPoint(x: 12, y: 40)
        pan.inputState = .began
        driver.directPanned(pan)
        pan.inputState = .ended
        pan.speed = CGPoint(x: 0, y: 950)
        driver.directPanned(pan)
        XCTAssertNil(zoom.superview)
        XCTAssertFalse(thumbnail.isHidden)
    }

    func testLongPressContextReducedMotionAndAccessibleCloseArePerInstance() throws {
        let host = WindowHost()
        defer { host.close() }
        let thumbnail = host.thumbnail()
        var contexts: [BoneZoomActionContext] = []
        let config = BoneZoomConfiguration(backgroundColor: .purple, closeButtonTintColor: .yellow,
                                           closeAccessibilityLabel: "退出插图", maximumZoomScale: 4, reducesMotion: true)
        host.container.bounds.origin = CGPoint(x: 7, y: 13)
        let zoom = BoneZoom.present(image: try XCTUnwrap(thumbnail.image), from: host.presenter, sourceView: thumbnail,
                                    containerView: host.container, configuration: config) { contexts.append($0) }
        XCTAssertEqual(zoom.phase, .shown)
        XCTAssertNil(zoom.transition.superview)
        XCTAssertEqual(zoom.backdrop.backgroundColor, .purple)
        XCTAssertEqual(zoom.closeButton.tintColor, .yellow)
        XCTAssertEqual(zoom.closeButton.accessibilityLabel, "退出插图")
        XCTAssertTrue(zoom.accessibilityViewIsModal)
        XCTAssertTrue(zoom.closeButton.accessibilityTraits.contains(.button))
        XCTAssertGreaterThanOrEqual(zoom.closeButton.bounds.width, 44)
        zoom.beginDrag()
        zoom.updateDrag(CGPoint(x: 50, y: 80))
        XCTAssertEqual(zoom.viewport.transform, .identity)
        XCTAssertLessThan(zoom.backdrop.alpha, 1)
        zoom.cancelDrag()
        let replacement = bitmap(48, 56)
        zoom.replacePreviewImage(replacement)
        let recognizer = try XCTUnwrap(zoom.gestureRecognizers?.compactMap { $0 as? UILongPressGestureRecognizer }.first)
        let driver = try XCTUnwrap(recognizer.delegate as? BoneZoomGestures)
        let press = PressInput()
        press.inputState = .began
        driver.pressed(press)
        press.inputState = .changed
        driver.pressed(press)
        XCTAssertEqual(contexts.count, 1)
        let context = try XCTUnwrap(contexts.first)
        XCTAssertTrue(context.image === replacement)
        XCTAssertTrue(context.presenter === host.presenter)
        XCTAssertTrue(context.containerView === host.container)
        XCTAssertEqual(context.anchorRect, CGRect(x: 27, y: 43, width: 1, height: 1))
        let other = BoneZoom.present(image: replacement, from: host.presenter, configuration: .init(reducesMotion: true))
        XCTAssertEqual(other.viewport.maximumZoomScale, 3)
        XCTAssertEqual(zoom.viewport.maximumZoomScale, 4)
        XCTAssertEqual(other.backdrop.backgroundColor, .black)
        XCTAssertFalse(other.gestureRecognizers?.contains { $0 is UILongPressGestureRecognizer } ?? true)
        XCTAssertTrue(other.accessibilityPerformEscape())
        XCTAssertNil(other.superview)
        // 独立 SwiftPM 测试宿主没有 UIApplicationMain，直接执行按钮实际注册的 action。
        let action = try XCTUnwrap(zoom.closeButton.actions(forTarget: zoom, forControlEvent: .touchUpInside)?.first)
        let selector = NSSelectorFromString(action)
        XCTAssertTrue(zoom.responds(to: selector))
        _ = zoom.perform(selector)
        XCTAssertNil(zoom.superview)
        XCTAssertFalse(thumbnail.isHidden)
    }

    private func waitUntil(file: StaticString = #filePath, line: UInt = #line, _ ready: () -> Bool) async {
        let end = CACurrentMediaTime() + 12
        while !ready(), CACurrentMediaTime() < end { try? await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertTrue(ready(), file: file, line: line)
    }
}

@MainActor
private final class WindowHost {
    let window: UIWindow
    let presenter = UIViewController()
    let container = UIView(frame: CGRect(x: 16, y: 20, width: 270, height: 300))

    init() {
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = presenter
        window.isHidden = false
        presenter.view.addSubview(container)
        window.layoutIfNeeded()
        XCTAssertTrue(container.window === window)
    }

    func thumbnail() -> UIImageView {
        let thumbnail = UIImageView(image: bitmap(80, 60))
        thumbnail.frame = CGRect(x: 10, y: 30, width: 80, height: 60)
        container.addSubview(thumbnail)
        return thumbnail
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }
}

/// 直接构造已解码的 RGBA 测试图，12 MP 用例不依赖文件、网络或系统相册。
private func bitmap(_ width: Int, _ height: Int) -> UIImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(red: 0.25, green: 0.5, blue: 0.75, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return UIImage(cgImage: context.makeImage()!)
}

private final class WeakPreview {
    weak var value: BoneZoom?
    init(_ value: BoneZoom) { self.value = value }
}

/// 通过注册到真实视图的处理器发送确定性的识别状态和位移。
private final class PanInput: UIPanGestureRecognizer {
    var inputState: State = .possible
    var distance: CGPoint = .zero
    var speed: CGPoint = .zero
    override var state: State { get { inputState } set { inputState = newValue } }
    override func translation(in view: UIView?) -> CGPoint { distance }
    override func velocity(in view: UIView?) -> CGPoint { speed }
}

private final class PressInput: UILongPressGestureRecognizer {
    var inputState: State = .possible
    override var state: State { get { inputState } set { inputState = newValue } }
    override func location(in view: UIView?) -> CGPoint { CGPoint(x: 20, y: 30) }
}
