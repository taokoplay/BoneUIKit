import CoreGraphics
import XCTest
@testable import BoneSliderKit

final class SliderScaleTests: XCTestCase {
    func testDragAndStepShareLowerBoundAnchoredGridAndPartialLastStep() {
        let scale = SliderScale(minimum: -0.35, maximum: 0.6, step: 0.2)
        XCTAssertEqual(scale.value(at: 0), -0.35)
        XCTAssertEqual(scale.value(at: 0.39 / 0.95), 0.05, accuracy: 1e-12)
        XCTAssertEqual(scale.value(at: 0.88 / 0.95), 0.6, accuracy: 1e-12)
        XCTAssertEqual(scale.value(at: 1), 0.6)
        XCTAssertEqual(scale.advanced(from: 0.45, increasing: true), 0.6, accuracy: 1e-12)
        XCTAssertEqual(scale.advanced(from: 0.6, increasing: false), 0.45, accuracy: 1e-12)
        XCTAssertEqual(scale.advanced(from: 0.21, increasing: true), 0.25, accuracy: 1e-12)
        XCTAssertEqual(scale.advanced(from: 0.21, increasing: false), 0.05, accuracy: 1e-12)
    }

    func testDecimalStepsDoNotStallOrSkipOnTheWayBack() {
        let scale = SliderScale(minimum: 0, maximum: 1, step: 0.1)
        var value: CGFloat = 0
        for index in 1...10 {
            value = scale.advanced(from: value, increasing: true)
            XCTAssertEqual(value, CGFloat(index) / 10, accuracy: 1e-12)
        }
        XCTAssertEqual(scale.advanced(from: value, increasing: true), 1)
        for index in (0..<10).reversed() {
            value = scale.advanced(from: value, increasing: false)
            XCTAssertEqual(value, CGFloat(index) / 10, accuracy: 1e-12)
        }
        XCTAssertEqual(scale.advanced(from: value, increasing: false), 0)
    }

    func testSingleValueAndStepLargerThanRange() {
        let fixed = SliderScale(minimum: 0, maximum: 0, step: 1)
        XCTAssertEqual(fixed.value(at: 0.9), 0)
        XCTAssertEqual(fixed.fraction(of: 0), 0)
        XCTAssertEqual(fixed.advanced(from: 0, increasing: true), 0)

        let short = SliderScale(minimum: 2, maximum: 2.25, step: 3)
        XCTAssertEqual(short.value(at: 0.49), 2)
        XCTAssertEqual(short.value(at: 0.51), 2.25)
        XCTAssertEqual(short.advanced(from: 2.25, increasing: false), 2)
    }

    func testOverflowingSpanAndSubnormalStepProduceFiniteValues() {
        let largest = CGFloat.greatestFiniteMagnitude
        let wide = SliderScale(minimum: -largest, maximum: largest, step: largest)
        XCTAssertEqual(wide.fraction(of: -largest), 0)
        XCTAssertEqual(wide.fraction(of: 0), 0.5)
        XCTAssertEqual(wide.fraction(of: largest), 1)
        XCTAssertEqual(wide.value(at: 0.5), 0)
        XCTAssertEqual(wide.advanced(from: largest, increasing: false), 0)
        XCTAssertEqual(wide.advanced(from: 0, increasing: true), largest)

        let fine = SliderScale(minimum: -largest, maximum: largest, step: .leastNonzeroMagnitude)
        XCTAssertTrue(fine.value(at: 0.4).isFinite)
        XCTAssertEqual(fine.advanced(from: 1, increasing: true), CGFloat(1).nextUp)
        XCTAssertEqual(fine.advanced(from: 1, increasing: false), CGFloat(1).nextDown)
    }
}
