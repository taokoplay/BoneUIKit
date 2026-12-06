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
        let slider = BoneSlider(frame: frame, mode: .stepper)
        XCTAssertEqual(slider.maximumValue, 100)
        XCTAssertEqual(slider.content.plus.image?.size, CGSize(width: 12, height: 12))
        XCTAssertEqual(slider.content.minus.image?.size, CGSize(width: 14, height: 2))
        slider.setRange(minimum: 0.3, maximum: 1)
        slider.stepValue = 0.25
        slider.layoutIfNeeded()
        let recorder = Recorder(slider)
        let plus = slider.content.plus.center
        let minus = slider.content.minus.center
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
        XCTAssertEqual(slider.content.progress.frame.minX, frame.width * 0.75, accuracy: 1e-9)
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
