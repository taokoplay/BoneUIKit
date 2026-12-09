import UIKit

@MainActor struct ControlSelectionFeedback {
    private(set) var generator: UISelectionFeedbackGenerator?
    private(set) var lastTime: CFTimeInterval = -.infinity

    mutating func play(in view: UIView, at time: CFTimeInterval = CACurrentMediaTime()) {
        guard time - lastTime >= 0.05 else { return }
        if generator == nil {
            if #available(iOS 17.5, *) { generator = UISelectionFeedbackGenerator(view: view) }
            else { generator = UISelectionFeedbackGenerator() }
        }
        lastTime = time
        generator?.selectionChanged()
        generator?.prepare()
    }

    mutating func reset(in view: UIView) {
        if #available(iOS 17.5, *), let generator { view.removeInteraction(generator) }
        generator = nil
        lastTime = -.infinity
    }
}
