import UIKit

// Baseline only. The control implementations and geometry/color helpers are compiled verbatim.
// Reproduce the text measurement and Release logging environment of BoneTools.
struct BoneTools {
    static let shared = BoneTools()
    func getTextWidth(_ text: String, font: UIFont, height: CGFloat) -> CGFloat {
        let width = (text as NSString).boundingRect(with: CGSize(width: 1000, height: height),
            options: .usesLineFragmentOrigin, attributes: [.font: font], context: nil).width
        return CGFloat(ceilf(Float(width)))
    }
}
func printLog(_ message: Any...) {}

struct BoneThemeManager {
    static let shared = BoneThemeManager()
    let currentStyle: UIUserInterfaceStyle = .unspecified
}

// Only the single pin.all() call in the legacy slider is needed under fixed integral bounds.
extension UIView { var pin: ProbePin { ProbePin(view: self) } }
struct ProbePin {
    let view: UIView
    func all() {
        guard let parent = view.superview else { return }
        view.frame = parent.bounds
    }
}

extension UIImage {
    func color(_ color: UIColor?) -> UIImage? {
        guard let color else { return self }
        return withTintColor(color, renderingMode: .alwaysOriginal)
    }
}

// These application-only hooks are outside all workload paths. Fail if a workload enters one.
enum MemberFeatureBadge {
    static func attributedTitle(_ title: String, font: UIFont, color: UIColor,
                                requiresMembership: Bool) -> NSAttributedString {
        fatalError("Unexpected membership badge in benchmark")
    }
}
struct BoneDrawerSheetView {
    enum ButtonStyle { case `default` }
    init(title: String) { fatalError("Unexpected action sheet in benchmark") }
    func addButton(text: String, style: ButtonStyle = .default, action: @escaping () -> Void) {}
    func show() {}
}
enum BoneScanPermissions {
    static func jumpToSystemPrivacySetting(isCamera: Bool) { fatalError("Unexpected photo access") }
}
struct BoneHUD {
    enum Kind { case info, error }
    static let shared = BoneHUD()
    func show(status: String, showType: Kind) { fatalError("Unexpected photo result") }
}
