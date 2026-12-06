import BoneUIKit
import BonePopoverKit

final class CoverController: BoneViewController {
    private let coverTitle: String
    private let sourceImage = UIImageView()
    private let frameView = UIView()

    init(coverTitle: String = "海边的信") {
        self.coverTitle = coverTitle
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        screen.navigation.title = coverTitle
    }

    override func buildContent(in contentView: UIView) {
        frameView.clipsToBounds = true
        frameView.layer.cornerRadius = 14
        frameView.layer.cornerCurve = .continuous
        sourceImage.image = Self.cover(title: coverTitle)
        sourceImage.contentMode = .scaleAspectFill
        frameView.addSubview(sourceImage)
        let button = UIButton(configuration: .tinted())
        button.setTitle("查看完整封面", for: .normal)
        button.accessibilityIdentifier = "cover.open"
        button.addAction(UIAction { [weak self] _ in self?.openCover() }, for: .touchUpInside)
        frameView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openCover)))
        let caption = UILabel()
        caption.font = .preferredFont(forTextStyle: .body)
        caption.adjustsFontForContentSizeCategory = true
        caption.numberOfLines = 0
        caption.textColor = .secondaryLabel
        caption.text = "双击或捏合放大，拖动可关闭预览。"
        let stack = UIStackView(arrangedSubviews: [frameView, caption, button])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        sourceImage.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        let preferredHeight = frameView.heightAnchor.constraint(equalTo: frameView.widthAnchor, multiplier: 0.6)
        preferredHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            stack.topAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 480),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.leadingAnchor, constant: 20),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.safeAreaLayoutGuide.bottomAnchor, constant: -8),
            preferredHeight, sourceImage.centerXAnchor.constraint(equalTo: frameView.centerXAnchor),
            sourceImage.centerYAnchor.constraint(equalTo: frameView.centerYAnchor),
            sourceImage.widthAnchor.constraint(equalTo: frameView.widthAnchor),
            sourceImage.heightAnchor.constraint(equalTo: sourceImage.widthAnchor, multiplier: 1.25)
        ])
        let width = stack.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -40)
        width.priority = UILayoutPriority(999)
        width.isActive = true
    }

    @objc private func openCover() {
        guard let image = sourceImage.image else { return }
        let preview = BoneZoom.present(image: image, from: self, sourceView: sourceImage) { context in
            let menu = BoneMenuView(anchorRect: context.anchorRect, in: context.containerView)
            let dimensions = "\(Int(context.image.size.width * context.image.scale)) × \(Int(context.image.size.height * context.image.scale)) px"
            menu.setItems([BoneMenuView.Item(title: "复制图片尺寸", icon: UIImage(systemName: "doc.on.doc"), inSection: dimensions) {
                UIPasteboard.general.string = dimensions
            }])
            _ = menu.show(from: context.presenter)
        }
        preview.accessibilityIdentifier = "cover.preview"
    }

    /// 示例封面用固定大小的画布生成，可离线运行。
    private static func cover(title: String) -> UIImage {
        let size = CGSize(width: 480, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            let colors = [UIColor(red: 0.10, green: 0.24, blue: 0.26, alpha: 1), UIColor(red: 0.90, green: 0.76, blue: 0.55, alpha: 1)]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { $0.cgColor } as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.42).cgColor)
            context.setLineWidth(1.3)
            for i in 0..<17 {
                let y = CGFloat(168 + i * 12)
                context.move(to: CGPoint(x: 0, y: y))
                context.addCurve(to: CGPoint(x: size.width, y: y + 20), control1: CGPoint(x: 146, y: y + 118), control2: CGPoint(x: 290, y: y - 83))
                context.strokePath()
            }
            (title as NSString).draw(in: CGRect(x: 32, y: 364, width: 420, height: 120), withAttributes: [.font: UIFont.systemFont(ofSize: 48, weight: .semibold), .foregroundColor: UIColor.white])
        }
    }
}
