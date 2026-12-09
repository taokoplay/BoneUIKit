import UIKit
import XCTest
@testable import BoneSliderKit

@MainActor final class BoneSwitchTests: XCTestCase {
    func testStandaloneSwitchEmitsOnlyUserChangesAndCancelsInvalidTaps() {
        let control = BoneSwitch(frame: CGRect(x: 10, y: 20, width: 52, height: 32), isOn: true)
        let center = CGPoint(x: 26, y: 16)
        var changes: [Bool] = []
        control.addAction(UIAction { [weak control] action in
            guard let control else { return XCTFail("Missing switch") }
            XCTAssertTrue((action.sender as? BoneSwitch) === control)
            changes.append(control.isOn)
        }, for: .valueChanged)

        XCTAssertTrue(control.isOn)
        XCTAssertTrue(control.isAccessibilityElement)
        XCTAssertTrue(control.accessibilityTraits.contains(BoneSwitch.switchTrait))
        XCTAssertEqual(control.accessibilityValue, "开")
        control.setOn(false, animated: true)
        control.setOn(false)
        XCTAssertEqual(control.accessibilityValue, "关")
        XCTAssertTrue(changes.isEmpty)

        XCTAssertTrue(control.beginInteraction(at: center))
        control.finishInteraction(at: CGPoint(x: 60, y: center.y))
        XCTAssertTrue(control.beginInteraction(at: center))
        control.cancelTracking(with: nil)
        control.finishInteraction(at: center)
        XCTAssertFalse(control.isOn)
        XCTAssertTrue(changes.isEmpty)

        XCTAssertTrue(control.beginInteraction(at: center))
        control.finishInteraction(at: center)
        control.finishInteraction(at: center)
        XCTAssertTrue(control.accessibilityActivate())
        XCTAssertEqual(changes, [true, false])

        XCTAssertTrue(control.beginInteraction(at: center))
        control.isEnabled = false
        control.isEnabled = true
        control.finishInteraction(at: center)
        control.isEnabled = false
        XCTAssertFalse(control.beginInteraction(at: center))
        XCTAssertFalse(control.accessibilityActivate())
        XCTAssertTrue(control.accessibilityTraits.contains(.notEnabled))
        control.setOn(true)
        XCTAssertTrue(control.isOn)
        XCTAssertEqual(changes, [true, false])
    }
}
