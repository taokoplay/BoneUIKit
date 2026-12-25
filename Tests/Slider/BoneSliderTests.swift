import UIKit
import XCTest
@testable import BoneSliderKit

@MainActor final class BoneSliderTests: XCTestCase {
    private let frame = CGRect(x: 0, y: 0, width: 240, height: 40)

    func testConfigurationClampsSilentlyAndRejectsNonfiniteInputs() {
        let slider = BoneSlider(defaultValue: .nan)
        let recorder = Recorder(slider)
        XCTAssertEqual(slider.mode, .slide)
        XCTAssertEqual(slider.value, 0)
        XCTAssertEqual(slider.maximumValue, 1)
        XCTAssertEqual(slider.stepValue, 0.01)
        slider.minimumValue = 3
        XCTAssertEqual(slider.maximumValue, 3)
        slider.maximumValue = 8
        slider.setValue(3.125, animated: true)
        XCTAssertEqual(slider.currentValue, 3.125)
        slider.stepValue = 0.2
        for bad: CGFloat in [0, -1, .nan, .infinity, -.infinity] { slider.stepValue = bad }
        XCTAssertEqual(slider.stepValue, 0.2)
        for bad: CGFloat in [.nan, .infinity, -.infinity] {
            slider.setRange(minimum: bad, maximum: 4)
            slider.maximumValue = bad
            slider.minimumValue = bad
            slider.setValue(bad)
        }
        XCTAssertEqual(slider.value, 3.125)
        XCTAssertEqual(slider.minimumValue, 3)
        XCTAssertEqual(slider.maximumValue, 8)
        slider.setRange(minimum: -1, maximum: -3)
        XCTAssertEqual(slider.minimumValue, -3)
        XCTAssertEqual(slider.value, -1)
        slider.maximumValue = -10
        XCTAssertEqual(slider.minimumValue, -10)
        slider.setValue(20)
        XCTAssertEqual(slider.value, -10)
        XCTAssertTrue(recorder.changed.isEmpty)
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testDragKeepsGrabOffsetSnapsAndCommitsFinalPointOnce() {
        let slider = BoneSlider(frame: frame)
        slider.setRange(minimum: 0.3, maximum: 1.5)
        slider.stepValue = 0.25
        slider.layoutIfNeeded()
        let recorder = Recorder(slider)
        let grabOffset: CGFloat = 6
        let start = point(on: slider, at: 0, offset: grabOffset)
        let middle = point(on: slider, at: 0.4, offset: grabOffset)
        XCTAssertTrue(slider.beginInteraction(at: start))
        XCTAssertTrue(slider.isSliding)
        XCTAssertTrue(recorder.changed.isEmpty)
        XCTAssertTrue(slider.moveInteraction(to: middle))
        XCTAssertTrue(slider.moveInteraction(to: middle))
        XCTAssertEqual(slider.value, 0.8, accuracy: 1e-12)
        XCTAssertEqual(recorder.changed.count, 1)
        slider.finishInteraction(at: CGPoint(x: frame.maxX + 100, y: 20))
        slider.endTracking(nil, with: nil)
        XCTAssertFalse(slider.isSliding)
        XCTAssertEqual(slider.value, 1.5)
        XCTAssertEqual(recorder.changed.count, 2)
        XCTAssertEqual(recorder.editing, ["begin", "end"])
        XCTAssertEqual(recorder.events, ["begin", "slide", "slide", "end"])
        XCTAssertEqual(recorder.eventValues.last, 1.5)
    }

    func testRelativeDragKeepsValueOnTapAndFollowsOffsetsInBothDirections() {
        for style: BoneSlider.SlideStyle in [.standard, .inlineFill] {
            for direction: UISemanticContentAttribute in [.forceLeftToRight, .forceRightToLeft] {
                let slider = BoneSlider(frame: frame, defaultValue: 0.35)
                slider.appearance.slideStyle = style
                slider.semanticContentAttribute = direction
                slider.slideGestureMode = .relativeDrag
                slider.stepValue = 0.05
                slider.layoutIfNeeded()
                let recorder = Recorder(slider)
                let start = point(on: slider, at: 0.72)
                tap(slider, at: start)
                XCTAssertEqual(slider.value, 0.35, accuracy: 1e-9)
                XCTAssertTrue(recorder.changed.isEmpty)

                XCTAssertTrue(slider.beginInteraction(at: start))
                XCTAssertTrue(slider.moveInteraction(to: point(on: slider, at: 0.87)))
                XCTAssertEqual(slider.value, 0.5, accuracy: 1e-9)
                XCTAssertTrue(slider.moveInteraction(to: point(on: slider, at: 1.7)))
                XCTAssertEqual(slider.value, 1)
                slider.finishInteraction(at: point(on: slider, at: 1.55))
                XCTAssertEqual(slider.value, 0.85, accuracy: 1e-9)
                XCTAssertEqual(recorder.changed.count, 3)
                XCTAssertEqual(recorder.editing, ["begin", "end", "begin", "end"])
            }
        }
    }

    func testTapSeekMovesVisuallyAndDragTakesOverFromItsCurrentPosition() async throws {
        guard UIView.areAnimationsEnabled, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("该用例需要系统允许动画")
        }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: frame)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }

        let slider = BoneSlider(frame: frame, defaultValue: 0.2)
        XCTAssertEqual(slider.slideGestureMode, .tapToSeek)
        slider.appearance.slideStyle = .inlineFill
        host.view.addSubview(slider)
        slider.layoutIfNeeded()
        let fill = try XCTUnwrap(slider.content.inlineFill)
        let startX = fill.idle.upperGrip.center.x
        let target = point(on: slider, at: 0.82)
        let recorder = Recorder(slider)
        tap(slider, at: target)
        slider.layoutIfNeeded()
        XCTAssertEqual(slider.value, 0.82, accuracy: 1e-9)
        XCTAssertEqual(fill.idle.upperGrip.center.x, startX, accuracy: 0.01)
        XCTAssertEqual(recorder.events, ["begin", "slide", "end"])

        try await Task.sleep(nanoseconds: 40_000_000)
        let intermediateX = fill.idle.upperGrip.center.x
        XCTAssertGreaterThan(intermediateX, startX)
        XCTAssertLessThan(intermediateX, target.x)
        XCTAssertEqual(recorder.changed.count, 1)

        tap(slider, at: point(on: slider, at: 0.05))
        slider.layoutIfNeeded()
        XCTAssertEqual(fill.idle.upperGrip.center.x, intermediateX, accuracy: 0.01)
        XCTAssertEqual(slider.value, 0.05, accuracy: 1e-9)
        try await Task.sleep(nanoseconds: 40_000_000)
        let grab = slider.convert(slider.content.thumb.center, from: slider.content)
        XCTAssertLessThan(grab.x, intermediateX)
        XCTAssertGreaterThan(grab.x, point(on: slider, at: 0.05).x)
        XCTAssertTrue(slider.beginInteraction(at: grab))
        slider.layoutIfNeeded()
        XCTAssertEqual(fill.idle.upperGrip.center.x, grab.x, accuracy: 0.01)
        XCTAssertEqual(recorder.changed.count, 2)

        let newPoint = CGPoint(x: grab.x + 12, y: grab.y)
        XCTAssertTrue(slider.moveInteraction(to: newPoint))
        slider.finishInteraction(at: newPoint)
        slider.layoutIfNeeded()
        let draggedX = fill.idle.upperGrip.center.x
        XCTAssertEqual(draggedX, newPoint.x, accuracy: 1.1)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(fill.idle.upperGrip.center.x, draggedX, accuracy: 0.01)
        XCTAssertEqual(recorder.changed.count, 3)

        UIView.performWithoutAnimation {
            let end = point(on: slider, at: 0.9)
            tap(slider, at: end)
            slider.layoutIfNeeded()
            XCTAssertEqual(fill.idle.upperGrip.center.x, end.x, accuracy: 0.01)
            XCTAssertEqual(recorder.changed.count, 4)
        }
    }

    func testCancelledDragKeepsLastValueAndNeverReportsNormalEnd() {
        let slider = BoneSlider(frame: frame)
        let recorder = Recorder(slider)
        slider.layoutIfNeeded()
        XCTAssertTrue(slider.beginInteraction(at: point(on: slider, at: 0)))
        slider.moveInteraction(to: point(on: slider, at: 0.6))
        let committed = slider.value
        slider.cancelTracking(with: nil)
        slider.cancelTracking(with: nil)
        slider.finishInteraction(at: CGPoint(x: 225, y: 20))
        XCTAssertFalse(slider.moveInteraction(to: .zero))
        XCTAssertFalse(slider.isSliding)
        XCTAssertEqual(slider.value, committed)
        XCTAssertEqual(recorder.changed, [committed])
        XCTAssertEqual(recorder.events, ["begin", "slide", "cancel"])
        XCTAssertEqual(recorder.editing, ["begin"])
    }

    func testDisablingOrSuspendingGestureCancelsTrackingAndGatesInput() {
        let slider = BoneSlider(frame: frame)
        let recorder = Recorder(slider)
        slider.layoutIfNeeded()
        let start = point(on: slider, at: 0)
        XCTAssertTrue(slider.beginInteraction(at: start))
        slider.isSlideGestureEnabled = false
        XCTAssertFalse(slider.isSliding)
        XCTAssertFalse(slider.beginInteraction(at: start))
        slider.isSlideGestureEnabled = true
        XCTAssertTrue(slider.beginInteraction(at: start))
        slider.isEnabled = false
        XCTAssertFalse(slider.isSliding)
        XCTAssertTrue(slider.accessibilityTraits.contains(.notEnabled))
        XCTAssertFalse(slider.beginInteraction(at: start))
        slider.accessibilityIncrement()
        slider.resetButtonTapped()
        XCTAssertEqual(recorder.events, ["begin", "cancel", "begin", "cancel"])
        XCTAssertTrue(recorder.changed.isEmpty)
        slider.setValue(0.4)
        XCTAssertEqual(slider.value, 0.4)
        slider.isEnabled = true
        XCTAssertFalse(slider.accessibilityTraits.contains(.notEnabled))
    }

    func testProgrammaticResetIsSilentAndUserResetHasItsOwnCallback() {
        let slider = BoneSlider(defaultValue: 0.75)
        let recorder = Recorder(slider)
        slider.setValue(0.11)
        slider.reset(animated: true)
        XCTAssertEqual(slider.value, 0.75)
        slider.defaultValue = 0.2
        slider.defaultValue = .infinity
        XCTAssertEqual(slider.value, 0.75)
        XCTAssertTrue(recorder.changed.isEmpty)
        XCTAssertTrue(recorder.events.isEmpty)
        slider.resetButtonTapped()
        slider.resetButtonTapped()
        XCTAssertEqual(recorder.changed, [0.2])
        XCTAssertEqual(recorder.events, ["reset", "reset"])
        XCTAssertEqual(recorder.eventValues, [0.2, 0.2])
        slider.isEnabled = false
        slider.setValue(1)
        slider.resetButtonTapped()
        XCTAssertEqual(slider.value, 1)
        slider.reset()
        XCTAssertEqual(slider.value, 0.2)
        XCTAssertEqual(recorder.changed.count, 1)
    }

    func testStepperPackageImagesAndTapReleaseAtBounds() {
        let slider = BoneSlider(mode: .stepper)
        let frame = CGRect(origin: .zero, size: slider.intrinsicContentSize)
        slider.frame = frame
        XCTAssertEqual(frame.height, 44)
        XCTAssertEqual(slider.maximumValue, 100)
        XCTAssertEqual(slider.content.plusIcon.image?.size, CGSize(width: 12, height: 12))
        XCTAssertEqual(slider.content.minusIcon.image?.size, CGSize(width: 14, height: 2))
        slider.setRange(minimum: 0.3, maximum: 1)
        slider.stepValue = 0.25
        slider.layoutIfNeeded()
        let recorder = Recorder(slider)
        XCTAssertEqual(slider.content.track.frame.height, 40)
        XCTAssertEqual(slider.content.track.frame.midY, frame.midY)
        XCTAssertEqual(slider.content.plusIcon.bounds.size, CGSize(width: 18, height: 18))
        XCTAssertEqual(slider.content.minusIcon.bounds.size, CGSize(width: 18, height: 18))
        XCTAssertEqual(slider.content.label.font, .preferredFont(forTextStyle: .headline, compatibleWith: slider.traitCollection))
        let plus = CGPoint(x: slider.content.plus.frame.midX, y: 1)
        let minus = CGPoint(x: slider.content.minus.frame.midX, y: frame.height - 1)
        XCTAssertFalse(slider.content.track.frame.contains(plus))
        XCTAssertFalse(slider.content.track.frame.contains(minus))
        XCTAssertFalse(slider.beginInteraction(at: CGPoint(x: frame.midX, y: frame.midY)))
        XCTAssertTrue(slider.beginInteraction(at: plus))
        slider.finishInteraction(at: minus)
        XCTAssertTrue(slider.beginInteraction(at: plus))
        slider.cancelTracking(with: nil)
        slider.finishInteraction(at: plus)
        XCTAssertTrue(recorder.changed.isEmpty)
        for _ in 0..<4 { tap(slider, at: plus) }
        XCTAssertEqual(slider.value, 1)
        XCTAssertEqual(recorder.changed.count, 3)
        tap(slider, at: minus)
        XCTAssertEqual(slider.value, 0.8, accuracy: 1e-12)
        XCTAssertEqual(recorder.changed.count, 4)
        XCTAssertEqual(recorder.events, Array(repeating: ["slide", "end"], count: 4).flatMap { $0 })
        slider.isEnabled = false
        XCTAssertFalse(slider.beginInteraction(at: plus))
        slider.accessibilityIncrement()
        XCTAssertEqual(recorder.changed.count, 4)
    }

    func testStepperCornerRadiusClampsToTheVisibleTrack() {
        let slider = BoneSlider(frame: CGRect(x: 0, y: 0, width: 144, height: 44), mode: .stepper)
        let cases: [(requested: CGFloat?, track: CGFloat, button: CGFloat)] = [
            (nil, 20, 18), (0, 0, 0), (10, 10, 8), (60, 20, 18), (-4, 0, 0), (.nan, 20, 18)
        ]
        for item in cases {
            slider.appearance.stepperCornerRadius = item.requested
            slider.layoutIfNeeded()
            XCTAssertEqual(slider.content.track.layer.cornerRadius, item.track)
            XCTAssertEqual(slider.content.minus.layer.cornerRadius, item.button)
            XCTAssertEqual(slider.content.plus.layer.cornerRadius, item.button)
        }
    }

    func testStepperBorderCanBeRemovedWithoutAffectingGeometry() {
        let slider = BoneSlider(frame: CGRect(x: 0, y: 0, width: 144, height: 44), mode: .stepper)
        slider.layoutIfNeeded()
        let track = slider.content.track
        let frame = track.frame
        let radius = track.layer.cornerRadius
        let buttonFrame = slider.content.plus.frame
        XCTAssertEqual(track.layer.borderWidth, 0)
        let cases: [(requested: CGFloat, expected: CGFloat)] = [(1, 1), (0, 0), (0.5, 0.5), (60, 20), (-1, 0), (.nan, 0)]
        for item in cases {
            slider.appearance.stepperBorderWidth = item.requested
            slider.layoutIfNeeded()
            XCTAssertEqual(track.layer.borderWidth, item.expected)
            XCTAssertEqual(track.layer.borderColor == nil, item.expected == 0)
            XCTAssertEqual(track.frame, frame)
            XCTAssertEqual(track.layer.cornerRadius, radius)
            XCTAssertEqual(slider.content.plus.frame, buttonFrame)
        }
    }


    func testStepperGlassUsesTheSameCornersAndFallsBackToSolid() throws {
        let slider = BoneSlider(frame: CGRect(x: 0, y: 0, width: 144, height: 44), mode: .stepper, defaultValue: 50)
        slider.appearance.stepperCornerRadius = 10
        slider.appearance.stepperMaterial = .liquidGlass
        slider.content.applyStepperMaterial(slider.appearance, reduceTransparency: false)
        slider.layoutIfNeeded()
        let trackFrame = CGRect(x: 0, y: 2, width: 144, height: 40)
        XCTAssertEqual(slider.content.track.frame, trackFrame)
        if #available(iOS 26.0, *) {
            let glass = try XCTUnwrap(slider.content.stepperGlassView)
            XCTAssertTrue(glass.effect is UIGlassEffect)
            XCTAssertEqual(glass.frame, trackFrame)
            XCTAssertEqual(glass.effectiveRadius(corner: .topLeft), 10, accuracy: 0.01)
            XCTAssertEqual(slider.content.track.backgroundColor, .clear)
            XCTAssertFalse(glass.isUserInteractionEnabled)
            tap(slider, at: CGPoint(x: slider.content.plus.frame.midX, y: 1))
            XCTAssertEqual(slider.value, 51)
            slider.layoutIfNeeded()
            XCTAssertTrue(slider.content.stepperGlassView === glass)
            slider.isEnabled = false
            slider.layoutIfNeeded()
            XCTAssertEqual(slider.content.alpha, 1)
            XCTAssertEqual(slider.content.label.alpha, 0.45, accuracy: 0.001)
        } else {
            XCTAssertNil(slider.content.stepperGlassView)
            XCTAssertEqual(slider.content.track.backgroundColor, slider.appearance.trackColor)
        }
        slider.content.applyStepperMaterial(slider.appearance, reduceTransparency: true)
        XCTAssertNil(slider.content.stepperGlassView)
        XCTAssertEqual(slider.content.track.backgroundColor, slider.appearance.trackColor)
        XCTAssertEqual(slider.content.plus.backgroundColor, slider.appearance.thumbColor)
        XCTAssertEqual(slider.content.track.layer.cornerRadius, 10)

        slider.appearance.stepperMaterial = .solid
        let slide = BoneSlider(frame: slider.frame, mode: .slide)
        slide.appearance.stepperMaterial = .liquidGlass
        slide.appearance.stepperCornerRadius = 0
        slide.layoutIfNeeded()
        XCTAssertNil(slider.content.stepperGlassView)
        XCTAssertNil(slide.content.stepperGlassView)
        XCTAssertEqual(slide.content.track.layer.cornerRadius, slider.frame.height / 2)
    }


    func testStepperButtonGlassIsIndependentFromTheTrack() throws {
        let slider = BoneSlider(frame: CGRect(x: 0, y: 0, width: 144, height: 44), mode: .stepper, defaultValue: 50)
        slider.appearance.stepperCornerRadius = 10
        slider.appearance.stepperButtonMaterial = .liquidGlass
        slider.content.applyStepperMaterial(slider.appearance, reduceTransparency: false)
        slider.layoutIfNeeded()

        XCTAssertNil(slider.content.stepperGlassView)
        XCTAssertEqual(slider.content.track.backgroundColor, slider.appearance.trackColor)
        if #available(iOS 26.0, *) {
            let minusGlass = try XCTUnwrap(slider.content.minusGlassView)
            let plusGlass = try XCTUnwrap(slider.content.plusGlassView)
            XCTAssertTrue(minusGlass.effect is UIGlassEffect)
            XCTAssertTrue(plusGlass.effect is UIGlassEffect)
            XCTAssertEqual(minusGlass.frame, slider.content.minus.frame)
            XCTAssertEqual(plusGlass.frame, slider.content.plus.frame)
            XCTAssertEqual(plusGlass.effectiveRadius(corner: .topLeft), 8, accuracy: 0.01)
            XCTAssertFalse(minusGlass.isUserInteractionEnabled)
            XCTAssertFalse(plusGlass.isUserInteractionEnabled)
            XCTAssertEqual(slider.content.plus.backgroundColor, .clear)
            tap(slider, at: slider.content.plus.center)
            XCTAssertEqual(slider.value, 51)

            slider.appearance.stepperMaterial = .liquidGlass
            slider.content.applyStepperMaterial(slider.appearance, reduceTransparency: false)
            slider.layoutIfNeeded()
            XCTAssertTrue(slider.content.stepperGlassView?.effect is UIGlassEffect)
            XCTAssertTrue(slider.content.minusGlassView === minusGlass)
            XCTAssertTrue(slider.content.plusGlassView === plusGlass)
            XCTAssertEqual(slider.content.plus.alpha, 1)
            slider.isEnabled = false
            slider.layoutIfNeeded()
            XCTAssertEqual(slider.content.alpha, 1)
            XCTAssertEqual(plusGlass.alpha, 1)
            XCTAssertEqual(slider.content.plus.alpha, 0.45, accuracy: 0.001)

            slider.appearance.stepperButtonMaterial = .solid
            slider.content.applyStepperMaterial(slider.appearance, reduceTransparency: false)
            slider.layoutIfNeeded()
            XCTAssertTrue(slider.content.stepperGlassView?.effect is UIGlassEffect)
            XCTAssertNil(minusGlass.superview)
            XCTAssertNil(plusGlass.superview)
        } else {
            XCTAssertNil(slider.content.minusGlassView)
            XCTAssertNil(slider.content.plusGlassView)
            XCTAssertEqual(slider.content.plus.backgroundColor, slider.appearance.thumbColor)
        }

        var reducedStyle = slider.appearance
        reducedStyle.stepperMaterial = .liquidGlass
        reducedStyle.stepperButtonMaterial = .liquidGlass
        slider.content.applyStepperMaterial(reducedStyle, reduceTransparency: true)
        XCTAssertNil(slider.content.stepperGlassView)
        XCTAssertNil(slider.content.minusGlassView)
        XCTAssertNil(slider.content.plusGlassView)
        XCTAssertEqual(slider.content.track.backgroundColor, reducedStyle.trackColor)
        XCTAssertEqual(slider.content.plus.backgroundColor, reducedStyle.thumbColor)
    }


    func testToggleTapCancellationAccessibilityAndDisabledState() {
        let slider = BoneSlider(frame: frame, mode: .toggle)
        let recorder = Recorder(slider)
        slider.setRange(minimum: -5, maximum: 6)
        slider.stepValue = 0.25
        XCTAssertEqual(slider.minimumValue, 0)
        XCTAssertEqual(slider.maximumValue, 1)
        XCTAssertEqual(slider.stepValue, 1)
        slider.setValue(0.49)
        XCTAssertFalse(slider.isOn)
        slider.setValue(0.5)
        XCTAssertTrue(slider.isOn)
        slider.setOn(false, animated: true)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        XCTAssertTrue(slider.beginInteraction(at: center))
        slider.finishInteraction(at: CGPoint(x: -15, y: 10))
        XCTAssertTrue(slider.beginInteraction(at: center))
        slider.cancelTracking(with: nil)
        slider.finishInteraction(at: center)
        XCTAssertTrue(recorder.changed.isEmpty)
        tap(slider, at: center)
        XCTAssertTrue(slider.isOn)
        XCTAssertEqual(slider.accessibilityValue, "开")
        XCTAssertTrue(slider.accessibilityActivate())
        slider.accessibilityIncrement()
        slider.accessibilityIncrement()
        slider.accessibilityDecrement()
        XCTAssertEqual(recorder.changed, [1, 0, 1, 0])
        XCTAssertEqual(recorder.events, ["on", "off", "on", "off"])
        slider.isEnabled = false
        XCTAssertFalse(slider.beginInteraction(at: center))
        XCTAssertFalse(slider.accessibilityActivate())
        slider.accessibilityIncrement()
        XCTAssertFalse(slider.isOn)
        XCTAssertEqual(recorder.changed.count, 4)
        slider.defaultValue = 0.75
        slider.isEnabled = true
        slider.resetButtonTapped()
        slider.resetButtonTapped()
        XCTAssertTrue(slider.isOn)
        XCTAssertEqual(recorder.changed, [1, 0, 1, 0, 1])
        XCTAssertEqual(recorder.events, ["on", "off", "on", "off", "reset", "reset"])
    }

    func testToggleUsesIndependentSwitchAndFormatsAccessibilityValue() throws {
        let slider = BoneSlider(frame: frame, mode: .toggle)
        let recorder = Recorder(slider)
        let control = try XCTUnwrap(slider.compatibilitySwitch)
        XCTAssertFalse(control.isAccessibilityElement)
        XCTAssertFalse(control.isUserInteractionEnabled)
        XCTAssertFalse(slider.subviews.contains { $0 is SliderContentView })
        slider.tintColor = .systemOrange
        XCTAssertEqual(control.progress.backgroundColor, .systemOrange)
        slider.appearance.progressColor = .systemTeal
        XCTAssertEqual(control.progress.backgroundColor, .systemTeal)
        slider.setText("固定文本")
        slider.valueFormatter = { $0 == 1 ? "允许" : "停用" }
        slider.layoutIfNeeded()
        let track = control.track.frame
        let off = control.thumb.frame
        slider.setOn(true)
        XCTAssertEqual(control.track.frame, track)
        XCTAssertEqual(control.progress.frame.width, track.width)
        XCTAssertGreaterThan(control.thumb.frame.minX, off.minX)
        XCTAssertEqual(slider.accessibilityValue, "允许")
        slider.setOn(false)
        XCTAssertEqual(control.thumb.frame, off)
        XCTAssertEqual(control.progress.frame.width, 0)
        XCTAssertEqual(slider.accessibilityValue, "停用")
        XCTAssertTrue(recorder.changed.isEmpty)
        XCTAssertTrue(recorder.events.isEmpty)
    }

    func testToggleInterruptsAnimationAndUsesNewBoundsAndDirection() async throws {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: frame)
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        let slider = BoneSlider(frame: frame, mode: .toggle)
        let control = try XCTUnwrap(slider.compatibilitySwitch)
        root.view.addSubview(slider)
        slider.layoutIfNeeded()
        slider.setOn(true, animated: true)
        slider.setOn(false, animated: false)
        slider.bounds.size = CGSize(width: 120, height: 48)
        slider.semanticContentAttribute = .forceRightToLeft
        slider.appearance.thumbWidth = 36
        slider.appearance.trackHeight = 6
        slider.setOn(true, animated: true)
        slider.setOn(false, animated: false)
        try await Task.sleep(nanoseconds: 260_000_000)
        slider.layoutIfNeeded()
        XCTAssertEqual(control.track.frame.height, 6)
        XCTAssertEqual(control.thumb.frame.width, 36)
        XCTAssertEqual(control.thumb.frame.maxX, 118, accuracy: 0.01)
        XCTAssertEqual(control.progress.frame, CGRect(x: 120, y: 0, width: 0, height: 6))
        XCTAssertFalse(slider.isOn)
        XCTAssertEqual(slider.accessibilityValue, "关")
    }

    func testRTLAlignsMarkersAndThumbAndMirrorsBothStepperActions() {
        let slider = BoneSlider(frame: frame)
        slider.semanticContentAttribute = .forceRightToLeft
        slider.appearance.trackHeight = 4
        slider.appearance.thumbWidth = 38
        slider.setValue(0.25)
        slider.setMarkerRatios([0, 0.25, 1])
        slider.bufferProgress = 0.75
        slider.layoutIfNeeded()
        let markers = slider.content.markerViews
        XCTAssertGreaterThan(markers[0].center.x, markers[2].center.x)
        XCTAssertEqual(markers[1].center.x, slider.content.thumb.center.x, accuracy: 1e-9)
        XCTAssertEqual(slider.content.buffer.frame.minX, frame.width * 0.25, accuracy: 1e-9)
        XCTAssertEqual(slider.content.progress.frame.minX, slider.content.thumb.frame.minX, accuracy: 1e-9)
        XCTAssertTrue(slider.beginInteraction(at: point(on: slider, at: 0.25)))
        slider.finishInteraction(at: CGPoint(x: -5, y: 20))
        XCTAssertEqual(slider.value, 1)

        let stepper = BoneSlider(frame: frame, mode: .stepper, defaultValue: 20)
        stepper.semanticContentAttribute = .forceRightToLeft
        stepper.layoutIfNeeded()
        XCTAssertLessThan(stepper.content.plus.center.x, stepper.content.minus.center.x)
        tap(stepper, at: stepper.content.plus.center)
        XCTAssertEqual(stepper.value, 21)
        tap(stepper, at: stepper.content.minus.center)
        XCTAssertEqual(stepper.value, 20)
        XCTAssertTrue(stepper.isAccessibilityElement)
        XCTAssertTrue(stepper.accessibilityTraits.contains(.adjustable))
        stepper.accessibilityIncrement()
        XCTAssertEqual(stepper.value, 21)
    }

    func testEmbeddedProgressRoundsAroundThumbWithEvenSpacing() {
        let slider = BoneSlider(frame: CGRect(x: 0, y: 0, width: 330, height: 52))
        slider.appearance.padding = 4
        for direction: UISemanticContentAttribute in [.forceLeftToRight, .forceRightToLeft] {
            slider.semanticContentAttribute = direction
            slider.setValue(0.58)
            slider.layoutIfNeeded()
            let track = slider.content.track
            let thumb = slider.content.thumb
            let progress = slider.content.progress
            let topInset = thumb.frame.minY - track.frame.minY
            let bottomInset = track.frame.maxY - thumb.frame.maxY
            let frontInset = direction == .forceRightToLeft
                ? thumb.frame.minX - progress.frame.minX : progress.frame.maxX - thumb.frame.maxX
            XCTAssertEqual(topInset, 4, accuracy: 1e-9)
            XCTAssertEqual(topInset, bottomInset, accuracy: 1e-9)
            XCTAssertEqual(topInset, frontInset, accuracy: 1e-9)
            XCTAssertEqual(progress.layer.cornerRadius, thumb.layer.cornerRadius + topInset, accuracy: 1e-9)

            slider.setValue(0)
            slider.layoutIfNeeded()
            XCTAssertEqual(progress.frame.width, 0)
            slider.setValue(1)
            slider.layoutIfNeeded()
            XCTAssertEqual(progress.frame, track.bounds)
        }
    }

    func testBufferMarkersAndLayoutRemainValidAcrossBoundsChanges() {
        let slider = BoneSlider()
        slider.setMarkerRatios([-.infinity, -1, 0.5, .nan, 2, .infinity])
        XCTAssertEqual(slider.markerRatios, [0, 0.5, 1])
        slider.bufferProgress = -1
        XCTAssertEqual(slider.bufferProgress, 0)
        slider.bufferProgress = 2
        slider.bufferProgress = .infinity
        XCTAssertEqual(slider.bufferProgress, 1)
        slider.setRange(minimum: 0, maximum: 0)
        slider.layoutIfNeeded()
        XCTAssertFalse(slider.beginInteraction(at: .zero))
        slider.accessibilityIncrement()
        XCTAssertEqual(slider.value, 0)
        slider.appearance.trackHeight = -.infinity
        slider.appearance.thumbWidth = .nan
        slider.appearance.padding = .greatestFiniteMagnitude
        for size in [CGSize.zero, CGSize(width: 0, height: 44), CGSize(width: 1, height: 1), frame.size] {
            slider.bounds = CGRect(origin: CGPoint(x: 17, y: 9), size: size)
            slider.setNeedsLayout()
            slider.layoutIfNeeded()
            for view in [slider.content.thumb, slider.content.track, slider.content.buffer] + slider.content.markerViews {
                let rect = view.frame
                XCTAssertTrue([rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite))
                XCTAssertGreaterThanOrEqual(rect.width, 0)
                XCTAssertGreaterThanOrEqual(rect.height, 0)
            }
            XCTAssertEqual(slider.content.buffer.frame.width, size.width)
        }
        slider.appearance.padding = 2
        slider.appearance.trackHeight = 3
        slider.appearance.thumbWidth = 54
        slider.setRange(minimum: 0, maximum: 1)
        slider.layoutIfNeeded()
        XCTAssertEqual(slider.content.track.frame.height, 3)
        XCTAssertEqual(slider.content.thumb.frame.width, 54)
        tap(slider, at: point(on: slider, at: 0.75))
        XCTAssertEqual(slider.value, 0.75, accuracy: 1e-12)
    }

    func testOneThousandUpdatesReuseTheFormatterAndMarkerViews() {
        let slider = BoneSlider(frame: frame)
        slider.setMarkerRatios([0, 0.5, 1])
        slider.showsValue = true
        let markers = slider.content.markerViews
        let formatter = slider.numberFormatter
        formatter.positivePrefix = "cached:"
        let recorder = Recorder(slider)
        for index in 1...1_000 {
            let ratio = CGFloat(index) / 1_000
            slider.setValue(ratio)
            slider.setMarkerRatios(index.isMultiple(of: 2) ? [0, ratio, 1] : [ratio])
            slider.layoutIfNeeded()
            XCTAssertTrue(zip(markers, slider.content.markerViews).allSatisfy { $0.0 === $0.1 })
            XCTAssertEqual(slider.content.markerViews.count, 3)
            XCTAssertEqual(slider.content.markerViews.filter { !$0.isHidden }.count, slider.markerRatios.count)
            XCTAssertTrue(slider.accessibilityValue?.hasPrefix("cached:") == true)
        }
        XCTAssertTrue(slider.numberFormatter === formatter)
        XCTAssertEqual(slider.content.label.text, slider.accessibilityValue)
        XCTAssertTrue(recorder.changed.isEmpty)
        XCTAssertNil(slider.feedbackGenerator)
    }

    func testCustomFormatterFixedTextAndDynamicAppearance() {
        let slider = BoneSlider(frame: frame)
        var calls = 0
        slider.valueFormatter = { value in
            calls += 1
            return "\(Int(value * 100))%"
        }
        slider.setText("播放进度")
        slider.setValue(0.25)
        XCTAssertEqual(slider.content.label.text, "播放进度")
        XCTAssertEqual(slider.accessibilityValue, "25%")
        slider.setText(nil)
        XCTAssertEqual(slider.content.label.text, "25%")
        let count = calls
        slider.layoutIfNeeded()
        slider.setValue(0.25)
        XCTAssertEqual(calls, count)
        XCTAssertTrue(slider.content.label.adjustsFontForContentSizeCategory)
        let color = slider.appearance.thumbColor
        XCTAssertNotEqual(color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)),
                          color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)))
        let font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .bold)
        slider.appearance.valueFont = font
        XCTAssertEqual(slider.content.label.font, font)
        slider.valueFormatter = nil
        XCTAssertEqual(slider.accessibilityValue, slider.numberFormatter.string(from: 0.25))
    }

    func testFeedbackIsLazyReusedAndThrottled() {
        let slider = BoneSlider(mode: .stepper)
        slider.isHapticFeedbackEnabled = true
        slider.setValue(5)
        XCTAssertNil(slider.feedbackGenerator)
        slider.accessibilityIncrement()
        let first = slider.feedbackGenerator
        XCTAssertNotNil(first)
        let time = slider.lastFeedbackTime
        slider.playTick(at: time + 0.02)
        XCTAssertEqual(slider.lastFeedbackTime, time)
        slider.playTick(at: time + 0.075)
        XCTAssertEqual(slider.lastFeedbackTime, time + 0.075)
        XCTAssertTrue(first === slider.feedbackGenerator)
        slider.isHapticFeedbackEnabled = false
        slider.accessibilityDecrement()
        XCTAssertNil(slider.feedbackGenerator)
    }
    func testInlineFillGripMakesRoomForBothLabelsDuringTheSameDrag() throws {
        let slider = BoneSlider(frame: frame, defaultValue: 0.5)
        XCTAssertNil(slider.content.inlineFill)
        slider.appearance.slideStyle = .inlineFill
        slider.slideTitle = "模糊"
        slider.setText("当前数值")
        slider.stepValue = 0.001
        slider.layoutIfNeeded()

        let recorder = Recorder(slider)
        let fill = try XCTUnwrap(slider.content.inlineFill)
        XCTAssertTrue(slider.content.progress.clipsToBounds)
        let font = fill.idle.titleLabel.font
        for overlay in [fill.idle, fill.filled] {
            XCTAssertEqual(overlay.titleLabel.font, font)
            XCTAssertEqual(overlay.valueLabel.font, font)
        }
        XCTAssertEqual(fill.idle.titleLabel.text, "模糊")
        XCTAssertEqual(fill.filled.valueLabel.text, "当前数值")
        XCTAssertEqual(slider.accessibilityLabel, "模糊")
        XCTAssertLessThanOrEqual(fill.idle.lowerGrip.frame.minY, fill.idle.upperGrip.frame.maxY)

        let offset: CGFloat = 5
        XCTAssertTrue(slider.beginInteraction(at: point(on: slider, at: 0.5, offset: offset)))
        XCTAssertTrue(recorder.changed.isEmpty)
        for label in [fill.idle.valueLabel, fill.idle.titleLabel] {
            let ratio = try XCTUnwrap(slider.content.axis.ratio(at: label.frame.midX))
            XCTAssertTrue(slider.moveInteraction(to: point(on: slider, at: ratio, offset: offset)))
            slider.layoutIfNeeded()
            XCTAssertEqual(slider.value, ratio, accuracy: 0.0005 + 1e-9)
            XCTAssertEqual(fill.idle.upperGrip.center.x, label.frame.midX, accuracy: 0.2)
            XCTAssertEqual(fill.idle.upperGrip.frame.height, fill.idle.upperGrip.frame.width, accuracy: 1e-9)
            XCTAssertGreaterThan(fill.idle.lowerGrip.frame.minY, fill.idle.upperGrip.frame.maxY)
        }
        slider.finishInteraction(at: point(on: slider, at: 0.5, offset: offset))
        slider.layoutIfNeeded()
        XCTAssertEqual(slider.value, 0.5)
        XCTAssertLessThanOrEqual(fill.idle.lowerGrip.frame.minY, fill.idle.upperGrip.frame.maxY)
        XCTAssertEqual(recorder.events, ["begin", "slide", "slide", "slide", "end"])
    }

    func testInlineFillDefaultsScaleWithTrackHeightAndDynamicType() throws {
        let slider = BoneSlider(frame: frame, defaultValue: 0.5)
        slider.appearance.slideStyle = .inlineFill
        slider.slideTitle = "Blur"
        slider.setText("78 px")
        let window = UIWindow(frame: frame)
        let host = UIViewController()
        window.rootViewController = host
        host.view.addSubview(slider)
        window.isHidden = false
        defer { window.isHidden = true }
        if #available(iOS 17.0, *) {
            slider.traitOverrides.preferredContentSizeCategory = .large
            slider.updateTraitsIfNeeded()
        }
        slider.layoutIfNeeded()

        let fill = try XCTUnwrap(slider.content.inlineFill)
        for height: CGFloat in [40, 16] {
            slider.appearance.trackHeight = height
            slider.layoutIfNeeded()
            let grip = fill.idle.upperGrip.frame.union(fill.idle.lowerGrip.frame)
            XCTAssertEqual(grip.width / height, 0.058, accuracy: 0.001)
            XCTAssertEqual(grip.height / height, 0.44, accuracy: 0.001)
            let baseFont = UIFont.systemFont(ofSize: height * 0.29)
            let expected = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: baseFont, compatibleWith: fill.idle.traitCollection)
            XCTAssertEqual(fill.idle.titleLabel.font, expected)
        }

        let label = fill.idle.titleLabel
        let compactFont = try XCTUnwrap(label.font)
        slider.setValue(try XCTUnwrap(slider.content.axis.ratio(at: label.frame.midX)))
        slider.layoutIfNeeded()
        let gap = fill.idle.lowerGrip.frame.minY - fill.idle.upperGrip.frame.maxY
        XCTAssertGreaterThan(gap, compactFont.lineHeight)

        let override = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        slider.appearance.valueFont = override
        slider.layoutIfNeeded()
        for overlay in [fill.idle, fill.filled] {
            XCTAssertEqual(overlay.titleLabel.font, override)
            XCTAssertEqual(overlay.valueLabel.font, override)
        }
        slider.appearance.valueFont = nil
        slider.layoutIfNeeded()
        XCTAssertEqual(label.font, compactFont)

        if #available(iOS 17.0, *) {
            slider.traitOverrides.preferredContentSizeCategory = .accessibilityMedium
            slider.updateTraitsIfNeeded()
            slider.layoutIfNeeded()
            XCTAssertGreaterThan(label.font.pointSize, compactFont.pointSize)
            XCTAssertEqual(fill.filled.titleLabel.font, label.font)
            XCTAssertEqual(fill.filled.valueLabel.font, label.font)
        }
    }

    func testInlineFillPinsTextOverRTLFillAndRestoresStandardTrack() throws {
        let slider = BoneSlider(frame: frame)
        slider.semanticContentAttribute = .forceRightToLeft
        slider.slideTitle = "Blur"
        slider.valueFormatter = { "\(Int($0 * 100)) px" }
        slider.showsValue = true
        slider.appearance.slideStyle = .inlineFill
        slider.appearance.progressColor = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        slider.setMarkerRatios([0, 0.5, 1])
        slider.bufferProgress = 0.75
        slider.layoutIfNeeded()

        let fill = try XCTUnwrap(slider.content.inlineFill)
        XCTAssertEqual(slider.content.progress.frame.minX, frame.width)
        XCTAssertEqual(slider.content.progress.frame.width, 0)
        XCTAssertGreaterThan(fill.idle.titleLabel.frame.midX, fill.idle.valueLabel.frame.midX)
        let foreground = try XCTUnwrap(fill.filled.titleLabel.textColor)
        XCTAssertEqual(foreground.resolvedColor(with: .init(userInterfaceStyle: .light)), .white)
        XCTAssertEqual(foreground.resolvedColor(with: .init(userInterfaceStyle: .dark)), .black)

        slider.setValue(0.5)
        slider.layoutIfNeeded()
        let track = slider.content.track
        XCTAssertEqual(fill.filled.convert(fill.filled.valueLabel.frame, to: track), fill.idle.valueLabel.frame)
        XCTAssertEqual(slider.content.buffer.frame.minX, frame.width * 0.25, accuracy: 1e-9)
        XCTAssertEqual(slider.content.markerViews[1].center.x, fill.idle.upperGrip.center.x, accuracy: 1e-9)

        tap(slider, at: point(on: slider, at: 1))
        slider.layoutIfNeeded()
        XCTAssertEqual(slider.value, 1)
        XCTAssertEqual(slider.content.progress.frame, track.bounds)
        XCTAssertEqual(slider.accessibilityValue, "100 px")
        slider.appearance.slideStyle = .standard
        slider.layoutIfNeeded()
        XCTAssertFalse(fill.isVisible)
        XCTAssertFalse(slider.content.thumb.isHidden)
        XCTAssertEqual(slider.content.label.alpha, 1)
        XCTAssertEqual(slider.content.progress.layer.cornerRadius, track.layer.cornerRadius)
        XCTAssertEqual(slider.content.markerViews[1].center.y, frame.midY, accuracy: 1e-9)
        XCTAssertEqual(slider.value, 1)
    }

    func testInlineFillGripColorOverridesOnlyGripAndKeepsTextContrast() throws {
        let slider = BoneSlider(frame: frame, defaultValue: 0.5)
        slider.slideTitle = "模糊"
        slider.showsValue = true
        slider.appearance.slideStyle = .inlineFill
        slider.appearance.progressColor = .white
        slider.layoutIfNeeded()

        let fill = try XCTUnwrap(slider.content.inlineFill)
        let idleText = try XCTUnwrap(fill.idle.titleLabel.textColor)
        let filledText = try XCTUnwrap(fill.filled.titleLabel.textColor)
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(fill.idle.upperGrip.backgroundColor, idleText)
        XCTAssertEqual(fill.idle.lowerGrip.backgroundColor, idleText)
        XCTAssertEqual(fill.filled.upperGrip.backgroundColor, filledText)
        XCTAssertEqual(fill.filled.lowerGrip.backgroundColor, filledText)

        let accent = UIColor.systemOrange
        slider.appearance.inlineFillGripColor = accent
        slider.layoutIfNeeded()
        for overlay in [fill.idle, fill.filled] {
            XCTAssertEqual(overlay.upperGrip.backgroundColor, accent)
            XCTAssertEqual(overlay.lowerGrip.backgroundColor, accent)
        }
        XCTAssertEqual(fill.idle.titleLabel.textColor, idleText)
        for traits in [light, dark] {
            XCTAssertEqual(fill.filled.titleLabel.textColor.resolvedColor(with: traits),
                           filledText.resolvedColor(with: traits))
        }

        // 改变填充颜色后，显式指定的握把颜色保持不变。
        slider.appearance.progressColor = .black
        slider.layoutIfNeeded()
        XCTAssertEqual(fill.idle.upperGrip.backgroundColor, accent)
        XCTAssertEqual(fill.filled.upperGrip.backgroundColor, accent)
        XCTAssertNotEqual(fill.filled.titleLabel.textColor.resolvedColor(with: light),
                          filledText.resolvedColor(with: light))

        slider.appearance.inlineFillGripColor = nil
        slider.layoutIfNeeded()
        XCTAssertEqual(fill.idle.upperGrip.backgroundColor, fill.idle.titleLabel.textColor)
        XCTAssertEqual(fill.idle.lowerGrip.backgroundColor, fill.idle.titleLabel.textColor)
        XCTAssertEqual(fill.filled.upperGrip.backgroundColor, fill.filled.titleLabel.textColor)
        XCTAssertEqual(fill.filled.lowerGrip.backgroundColor, fill.filled.titleLabel.textColor)
    }

    func testInlineFillProgressInsetShrinksFillAndKeepsLabelsAligned() throws {
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            let slider = BoneSlider(frame: frame, defaultValue: 0.5)
            slider.semanticContentAttribute = direction
            slider.slideTitle = "模糊"
            slider.showsValue = true
            slider.appearance.slideStyle = .inlineFill
            slider.appearance.trackHeight = 30
            slider.layoutIfNeeded()

            let fill = try XCTUnwrap(slider.content.inlineFill)
            let track = slider.content.track
            let progress = slider.content.progress
            let before = progress.frame
            let radius = progress.layer.cornerRadius
            XCTAssertEqual(radius, 10, accuracy: 1e-9)

            slider.appearance.inlineFillProgressInset = 2
            slider.layoutIfNeeded()
            assertRect(progress.frame, equals: before.insetBy(dx: 2, dy: 2))
            XCTAssertEqual(progress.frame.height, 26)
            XCTAssertEqual(progress.frame.minY, 2)
            XCTAssertEqual(progress.layer.cornerRadius, radius - 2, accuracy: 1e-9)
            assertRect(fill.filled.convert(fill.filled.titleLabel.frame, to: track), equals: fill.idle.titleLabel.frame)
            assertRect(fill.filled.convert(fill.filled.valueLabel.frame, to: track), equals: fill.idle.valueLabel.frame)
            XCTAssertEqual(fill.idle.frame, track.bounds)

            slider.setValue(0)
            slider.layoutIfNeeded()
            XCTAssertEqual(progress.frame.width, 0)
            XCTAssertEqual(progress.frame.height, 26)
            slider.setValue(1)
            slider.layoutIfNeeded()
            assertRect(progress.frame, equals: track.bounds.insetBy(dx: 2, dy: 2))
            XCTAssertEqual(progress.layer.cornerRadius, 8, accuracy: 1e-9)
        }
    }

    func testInlineFillProgressInsetClampsInvalidValuesAndSmallFills() throws {
        let slider = BoneSlider(frame: frame, defaultValue: 0.5)
        slider.appearance.slideStyle = .inlineFill
        slider.appearance.trackHeight = 30
        slider.layoutIfNeeded()
        let progress = slider.content.progress

        for invalid: CGFloat in [.nan, .infinity, -.infinity, -2] {
            slider.appearance.inlineFillProgressInset = invalid
            slider.layoutIfNeeded()
            XCTAssertEqual(progress.frame.minX, 0)
            XCTAssertEqual(progress.frame.minY, 0)
            XCTAssertEqual(progress.frame.height, 30)
        }

        slider.appearance.inlineFillProgressInset = 100
        slider.layoutIfNeeded()
        XCTAssertEqual(progress.frame.height, 0)
        XCTAssertEqual(progress.layer.cornerRadius, 0)

        // 很窄的填充内缩后仍保持胶囊形，圆角不会为负。
        slider.appearance.inlineFillProgressInset = 2
        slider.setValue(0.02)
        slider.layoutIfNeeded()
        XCTAssertGreaterThan(progress.frame.width, 0)
        XCTAssertEqual(progress.layer.cornerRadius, progress.frame.width / 2, accuracy: 1e-9)
    }

    func testInlineFillProgressInsetFollowsTapSeekAnimation() async throws {
        guard UIView.areAnimationsEnabled, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("该用例需要系统允许动画")
        }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: frame)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }

        let slider = BoneSlider(frame: frame, defaultValue: 0.2)
        slider.appearance.slideStyle = .inlineFill
        slider.appearance.trackHeight = 30
        slider.appearance.inlineFillProgressInset = 2
        host.view.addSubview(slider)
        slider.layoutIfNeeded()

        let progress = slider.content.progress
        let startWidth = progress.frame.width
        XCTAssertEqual(progress.frame.height, 26)
        XCTAssertEqual(progress.layer.cornerRadius, 8, accuracy: 1e-9)

        tap(slider, at: point(on: slider, at: 0.82))
        slider.layoutIfNeeded()
        var sawMovingFrame = false
        for _ in 0..<50 {
            try await Task.sleep(nanoseconds: 10_000_000)
            guard progress.frame.width > startWidth else { continue }
            sawMovingFrame = true
            XCTAssertEqual(progress.frame.height, 26)
            XCTAssertEqual(progress.frame.minY, 2)
            XCTAssertEqual(progress.layer.cornerRadius, 8, accuracy: 1e-9)
            break
        }
        XCTAssertTrue(sawMovingFrame, "点按定位动画应在内缩下逐帧重排填充")

        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(slider.value, 0.82, accuracy: 1e-9)
        XCTAssertEqual(progress.frame.height, 26)
        let fill = try XCTUnwrap(slider.content.inlineFill)
        let track = slider.content.track
        assertRect(fill.filled.convert(fill.filled.valueLabel.frame, to: track), equals: fill.idle.valueLabel.frame)
        slider.setValue(1)
        slider.layoutIfNeeded()
        assertRect(progress.frame, equals: track.bounds.insetBy(dx: 2, dy: 2))
    }

    func testInlineFillBufferMatchesProgressInsetAndCorners() throws {
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            let slider = BoneSlider(frame: frame, defaultValue: 1)
            slider.semanticContentAttribute = direction
            slider.appearance.slideStyle = .inlineFill
            slider.appearance.trackHeight = 30
            slider.appearance.inlineFillProgressInset = 2
            slider.bufferProgress = 1
            slider.layoutIfNeeded()
            let buffer = slider.content.buffer
            let progress = slider.content.progress
            // 满进度时缓冲条与已完成填充完全同形。
            assertRect(buffer.frame, equals: progress.frame)
            XCTAssertEqual(buffer.layer.cornerRadius, 8, accuracy: 1e-9)
            XCTAssertEqual(progress.layer.cornerRadius, 8, accuracy: 1e-9)

            slider.bufferProgress = 0.5
            slider.setValue(0.5)
            slider.layoutIfNeeded()
            XCTAssertEqual(buffer.frame.width, 240 * 0.5 - 4, accuracy: 1e-9)
            XCTAssertEqual(buffer.frame.height, 26)
            XCTAssertEqual(buffer.frame.minY, 2)
            XCTAssertEqual(buffer.frame.minX, direction == .forceRightToLeft ? 122 : 2, accuracy: 1e-9)
            XCTAssertEqual(buffer.layer.cornerRadius, 8, accuracy: 1e-9)

            slider.bufferProgress = 0.02
            slider.layoutIfNeeded()
            XCTAssertGreaterThan(buffer.frame.width, 0)
            XCTAssertEqual(buffer.layer.cornerRadius, buffer.frame.width / 2, accuracy: 1e-9)
        }
    }

    func testStandardBufferFollowsProgressArc() {
        let slider = BoneSlider(frame: CGRect(x: 0, y: 0, width: 330, height: 52))
        slider.appearance.padding = 4
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            slider.semanticContentAttribute = direction
            slider.setValue(0.58)
            slider.bufferProgress = 0.75
            slider.layoutIfNeeded()
            let track = slider.content.track
            let thumb = slider.content.thumb
            let buffer = slider.content.buffer
            let progress = slider.content.progress
            let topInset = thumb.frame.minY - track.frame.minY
            XCTAssertEqual(buffer.frame.height, track.bounds.height)
            XCTAssertEqual(buffer.layer.cornerRadius, progress.layer.cornerRadius, accuracy: 1e-9)
            XCTAssertEqual(buffer.layer.cornerRadius, thumb.layer.cornerRadius + topInset, accuracy: 1e-9)

            slider.bufferProgress = 0.01
            slider.layoutIfNeeded()
            XCTAssertEqual(buffer.layer.cornerRadius, buffer.frame.width / 2, accuracy: 1e-9)
        }
    }

    private func assertRect(_ actual: CGRect, equals expected: CGRect, accuracy: CGFloat = 1e-9,
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: accuracy, file: file, line: line)
    }

    private func point(on slider: BoneSlider, at ratio: CGFloat, offset: CGFloat = 0) -> CGPoint {
        let local = CGPoint(x: slider.content.axis.x(at: ratio) + offset, y: slider.content.bounds.midY)
        return slider.convert(local, from: slider.content)
    }

    private func tap(_ slider: BoneSlider, at point: CGPoint, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(slider.beginInteraction(at: point), file: file, line: line)
        slider.finishInteraction(at: point)
    }
}

@MainActor private final class Recorder: NSObject, BoneSliderDelegate {
    var changed: [CGFloat] = []
    var events: [String] = []
    var eventValues: [CGFloat] = []
    var editing: [String] = []

    init(_ slider: BoneSlider) {
        super.init()
        slider.delegate = self
        slider.addTarget(self, action: #selector(changed(_:)), for: .valueChanged)
        slider.addTarget(self, action: #selector(began), for: .editingDidBegin)
        slider.addTarget(self, action: #selector(ended), for: .editingDidEnd)
    }

    @objc private func changed(_ slider: BoneSlider) { changed.append(slider.value) }
    @objc private func began() { editing.append("begin") }
    @objc private func ended() { editing.append("end") }
    private func record(_ name: String, _ value: CGFloat) { events.append(name); eventValues.append(value) }
    func sliderDidBeginSliding(_ slider: BoneSlider, value: CGFloat) { record("begin", value) }
    func sliderDidSlide(_ slider: BoneSlider, value: CGFloat) { record("slide", value) }
    func sliderDidEndSliding(_ slider: BoneSlider, value: CGFloat) { record("end", value) }
    func sliderDidCancelSliding(_ slider: BoneSlider, value: CGFloat) { record("cancel", value) }
    func sliderTapGesture(_ slider: BoneSlider, on: Bool) { record(on ? "on" : "off", slider.value) }
    func sliderDidReset(_ slider: BoneSlider, value: CGFloat) { record("reset", value) }
}
