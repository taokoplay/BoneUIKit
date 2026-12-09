import BoneUIKit

final class ZoomDemoInfoController: ComponentDemoInfoController {
    private enum Artwork: String, CaseIterable {
        case portrait, landscape, square

        var size: CGSize {
            switch self {
            case .portrait: return CGSize(width: 360, height: 540)
            case .landscape: return CGSize(width: 600, height: 330)
            case .square: return CGSize(width: 420, height: 420)
            }
        }
    }

    private enum Geometry: Int {
        case inferred, projected, custom
    }

    private struct Settings {
        var artwork = Artwork.portrait
        var geometry = Geometry.inferred
        var includesSource = true
        var navigationPresenter = false
        var usesContentContainer = false
        var contentScale: CGFloat = 1
        var visibleFraction: CGFloat = 0.65
        var backgroundColor = UIColor.black
        var closeButtonTintColor = UIColor.white
        var closeAccessibilityLabel = "关闭测试预览"
        var maximumZoomScale: CGFloat = 3
        var animationDuration: CGFloat = 0.3
        var verticalDismissDistance: CGFloat = 180
        var reducesMotion: Bool?
        var onLongPress = true
    }

    private var settings = Settings()
    private weak var activePreview: BoneZoom?
    private var previewTask: Task<Void, Never>?
    private let thumbnail = UIImageView()
    private lazy var status = self.label("等待打开预览", id: "demo.zoom.status")

    init() { super.init(title: "ZoomImage") }
    required init?(coder: NSCoder) { nil }

    override func makePreview() -> UIView? {
        let clip = UIView()
        clip.clipsToBounds = true
        clip.layer.cornerRadius = 10
        self.thumbnail.contentMode = .scaleAspectFill
        self.thumbnail.accessibilityLabel = "几何测试图"
        self.thumbnail.translatesAutoresizingMaskIntoConstraints = false
        clip.addSubview(self.thumbnail)
        NSLayoutConstraint.activate([
            clip.heightAnchor.constraint(equalToConstant: 88),
            self.thumbnail.centerXAnchor.constraint(equalTo: clip.centerXAnchor),
            self.thumbnail.centerYAnchor.constraint(equalTo: clip.centerYAnchor),
            self.thumbnail.widthAnchor.constraint(equalTo: clip.widthAnchor),
            self.thumbnail.heightAnchor.constraint(equalToConstant: 132)
        ])
        self.updateArtwork()
        let open = DemoParameters.action("打开预览", id: "demo.zoom.open") { [weak self] in self?.openPreview() }
        return self.section("来源预览", [clip, open, self.status])
    }

    override func installSamples(in stack: UIStackView) {
        stack.addArrangedSubview(DemoParameters.action("恢复默认参数", id: "demo.zoom.reset") { [weak self] in
            guard let self else { return }
            self.settings = Settings()
            self.updateArtwork()
            self.status.text = "已恢复默认参数"
            self.rebuildParameters()
        })
        stack.addArrangedSubview(DemoParameters.section("图片与来源几何", self.sourceControls()))
        stack.addArrangedSubview(DemoParameters.section("BoneZoomConfiguration", self.configurationControls()))
        stack.addArrangedSubview(DemoParameters.section("预览会话与回调", self.sessionControls()))
    }

    private func sourceControls() -> [UIView] {
        let artworks: [(String, Artwork)] = [("竖图", .portrait), ("横图", .landscape), ("方图", .square)]
        let geometries: [(String, Geometry)] = [("自动推导", .inferred), ("投影裁剪区域", .projected), ("自定义两个矩形", .custom)]
        return [
            DemoParameters.choice("present.image", artworks) { [weak self] in self?.settings.artwork = $0; self?.updateArtwork() },
            DemoParameters.toggle("present.sourceView", self.settings.includesSource) { [weak self] in self?.settings.includesSource = $0 },
            DemoParameters.choice("present.sourceGeometry", geometries) { [weak self] in self?.settings.geometry = $0 },
            DemoParameters.number("sourceGeometry.contentFrame · 缩放", 1, range: 0.5...1.8, step: 0.05) { [weak self] in self?.settings.contentScale = $0 },
            DemoParameters.number("sourceGeometry.visibleFrame · 比例", 0.65, range: 0.1...1, step: 0.05) { [weak self] in self?.settings.visibleFraction = $0 },
            DemoParameters.choice("present.from", [("当前页面", false), ("导航控制器", true)]) { [weak self] in self?.settings.navigationPresenter = $0 },
            DemoParameters.choice("present.containerView", [("使用 presenter.view", false), ("使用内容区", true)]) { [weak self] in self?.settings.usesContentContainer = $0 }
        ]
    }

    private func configurationControls() -> [UIView] {
        let motions: [(String, Bool?)] = [("跟随系统", nil), ("减少动效", true), ("启用动效", false)]
        return [
            DemoParameters.color("backgroundColor", .black) { [weak self] in self?.settings.backgroundColor = $0 },
            DemoParameters.color("closeButtonTintColor", .white) { [weak self] in self?.settings.closeButtonTintColor = $0 },
            DemoParameters.text("closeAccessibilityLabel", self.settings.closeAccessibilityLabel) { [weak self] in self?.settings.closeAccessibilityLabel = $0 },
            DemoParameters.number("maximumZoomScale", 3, range: 1...8, step: 0.25) { [weak self] in self?.settings.maximumZoomScale = $0 },
            DemoParameters.number("animationDuration", 0.3, range: 0...1.5, step: 0.05) { [weak self] in self?.settings.animationDuration = $0 },
            DemoParameters.number("verticalDismissDistance", 180, range: 24...420) { [weak self] in self?.settings.verticalDismissDistance = $0 },
            DemoParameters.choice("reducesMotion", motions) { [weak self] in self?.settings.reducesMotion = $0 }
        ]
    }

    private func sessionControls() -> [UIView] {
        [
            DemoParameters.toggle("present.onLongPress", true) { [weak self] in self?.settings.onLongPress = $0 },
            DemoParameters.action("打开并替换高清图", id: "demo.zoom.hd") { [weak self] in self?.openPreview(replace: true) },
            DemoParameters.action("打开后调用 dismiss()", id: "demo.zoom.dismissCase") { [weak self] in self?.openPreview(dismiss: true) },
            self.label("双击或捏合缩放。回到 1× 后拖动测试关闭距离。长按可查看回调参数。")
        ]
    }

    private func openPreview(replace: Bool = false, dismiss: Bool = false) {
        guard self.activePreview?.superview == nil, let image = self.thumbnail.image else { return }
        self.view.endEditing(true)
        self.view.layoutIfNeeded()
        let settings = self.settings
        let presenter: UIViewController = settings.navigationPresenter ? (self.navigationController ?? self) : self
        let explicitContainer = settings.usesContentContainer ? self.contentView : nil
        let container = explicitContainer ?? presenter.view!
        let configuration = BoneZoomConfiguration(
            backgroundColor: settings.backgroundColor, closeButtonTintColor: settings.closeButtonTintColor,
            closeAccessibilityLabel: settings.closeAccessibilityLabel, maximumZoomScale: settings.maximumZoomScale,
            animationDuration: Double(settings.animationDuration), verticalDismissDistance: settings.verticalDismissDistance,
            reducesMotion: settings.reducesMotion
        )
        let source = self.makeGeometry(in: container)
        let handler: ((BoneZoomActionContext) -> Void)? = settings.onLongPress ? { [weak self] context in self?.showContext(context) } : nil
        let preview = BoneZoom.present(image: image, from: presenter, sourceGeometry: source,
                                       sourceView: settings.includesSource ? self.thumbnail : nil,
                                       containerView: explicitContainer, configuration: configuration, onLongPress: handler)
        preview.accessibilityIdentifier = "demo.zoom.preview"
        self.activePreview = preview
        self.status.text = "最大 \(settings.maximumZoomScale.formatted())× · \(Self.dimensions(image))"
        self.previewTask?.cancel()
        guard replace || dismiss else { return }
        let wait = Double(settings.animationDuration) + (dismiss ? 1.2 : 0.4)
        self.previewTask = Task { [weak self, weak preview] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled, let self, let preview, preview.superview != nil else { return }
            if dismiss {
                preview.dismiss()
                self.status.text = "已调用 dismiss()"
            } else {
                let detail = Self.makeArtwork(settings.artwork, scale: 3)
                preview.replacePreviewImage(detail)
                self.status.text = "已替换 \(Self.dimensions(detail))"
            }
        }
    }

    private func makeGeometry(in container: UIView) -> BoneZoomSourceGeometry? {
        switch self.settings.geometry {
        case .inferred:
            return nil
        case .projected:
            return self.thumbnail.boneZoomSourceGeometry(for: self.thumbnail.bounds, in: container)
        case .custom:
            guard let measured = self.thumbnail.boneZoomSourceGeometry(in: container) else { return nil }
            let content = Self.scaled(measured.contentFrame, by: self.settings.contentScale)
            let visible = Self.scaled(measured.visibleFrame, by: self.settings.visibleFraction)
            return BoneZoomSourceGeometry(contentFrame: content, visibleFrame: visible)
        }
    }

    private static func scaled(_ rect: CGRect, by scale: CGFloat) -> CGRect {
        let width = rect.width * scale
        let height = rect.height * scale
        return CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height)
    }

    private func showContext(_ context: BoneZoomActionContext) {
        guard context.presenter.presentedViewController == nil else { return }
        let anchor = String(format: "%.0f, %.0f", context.anchorRect.midX, context.anchorRect.midY)
        let message = "image \(Self.dimensions(context.image))\npresenter \(type(of: context.presenter))\ncontainerView \(type(of: context.containerView))\nanchorRect \(anchor)"
        let alert = UIAlertController(title: "onLongPress", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "返回预览", style: .default))
        context.presenter.present(alert, animated: true)
    }

    private func updateArtwork() { self.thumbnail.image = Self.makeArtwork(self.settings.artwork, scale: 1) }

    private static func dimensions(_ image: UIImage) -> String {
        "\(Int(image.size.width * image.scale)) × \(Int(image.size.height * image.scale)) px"
    }

    private static func makeArtwork(_ artwork: Artwork, scale: CGFloat) -> UIImage {
        let size = artwork.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { output in
            let bounds = CGRect(origin: .zero, size: size)
            UIColor(red: 0.07, green: 0.18, blue: 0.28, alpha: 1).setFill()
            output.fill(bounds)
            let rows = 12
            let columns = 9
            let dx = size.width / CGFloat(columns)
            let dy = size.height / CGFloat(rows)
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    UIColor.systemTeal.withAlphaComponent(0.31).setFill()
                    output.fill(CGRect(x: CGFloat(column) * dx, y: CGFloat(row) * dy, width: dx, height: dy))
                }
            }
            let side = min(size.width, size.height) * 0.58
            let circle = UIBezierPath(ovalIn: CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side))
            UIColor.systemOrange.setStroke()
            circle.lineWidth = 7
            circle.stroke()
            let label = "\(Int(size.width)) × \(Int(size.height))" as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.monospacedDigitSystemFont(ofSize: 26, weight: .semibold), .foregroundColor: UIColor.white]
            let measured = label.size(withAttributes: attributes)
            label.draw(at: CGPoint(x: bounds.midX - measured.width / 2, y: bounds.midY - measured.height / 2), withAttributes: attributes)
        }
    }
}
