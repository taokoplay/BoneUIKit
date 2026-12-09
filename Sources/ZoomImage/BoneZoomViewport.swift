import UIKit

/// 滚动与双指缩放共用固定的逻辑画布。新位图只替换 UIImageView 的内容。
@MainActor
final class BoneZoomViewport: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    var zoomWillBegin: (() -> Void)?
    private let canvasSize: CGSize
    private var lastViewportSize: CGSize = .zero

    init(image: UIImage, configuration: BoneZoomConfiguration) {
        canvasSize = image.size
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = configuration.maximumZoomScale
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        alwaysBounceVertical = true
        alwaysBounceHorizontal = true
        imageView.contentMode = .scaleAspectFit
        imageView.image = image
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { nil }

    func fit(to size: CGSize) {
        guard size != lastViewportSize, size.width > 0, size.height > 0 else { return }
        lastViewportSize = size
        let fit = min(size.width / max(1, canvasSize.width), size.height / max(1, canvasSize.height))
        let fitted = CGSize(width: canvasSize.width * fit, height: canvasSize.height * fit)
        let oldScale = zoomScale
        if oldScale == minimumZoomScale {
            // 首次展示或 1× 重排时，画布完整可见，直接落在视口中心。
            bounds.size = size
            contentSize = fitted
            imageView.frame = CGRect(x: (size.width - fitted.width) / 2, y: (size.height - fitted.height) / 2,
                                     width: fitted.width, height: fitted.height)
            if contentOffset != .zero { setContentOffset(.zero, animated: false) }
            return
        }

        let focalPoint = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: imageView)
        let fraction = CGPoint(x: imageView.bounds.width > 0 ? focalPoint.x / imageView.bounds.width : 0.5,
                               y: imageView.bounds.height > 0 ? focalPoint.y / imageView.bounds.height : 0.5)
        setZoomScale(minimumZoomScale, animated: false)
        bounds.size = size
        imageView.bounds = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        centerImage()
        setZoomScale(oldScale, animated: false)
        centerImage()
        let point = imageView.convert(CGPoint(x: fraction.x * fitted.width, y: fraction.y * fitted.height), to: self)
        setContentOffset(CGPoint(x: min(max(0, point.x - size.width / 2), max(0, contentSize.width - size.width)),
                                 y: min(max(0, point.y - size.height / 2), max(0, contentSize.height - size.height))),
                         animated: false)
    }

    func toggleZoom(at pointInImage: CGPoint, animated: Bool) {
        if zoomScale > minimumZoomScale + 0.001 {
            setZoomScale(minimumZoomScale, animated: animated)
        } else {
            let scale = min(2, maximumZoomScale)
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: pointInImage.x - size.width / 2, y: pointInImage.y - size.height / 2,
                            width: size.width, height: size.height), animated: animated)
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { zoomWillBegin?() }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerImage() }

    private func centerImage() {
        imageView.center = CGPoint(x: max(bounds.width, contentSize.width) / 2,
                                   y: max(bounds.height, contentSize.height) / 2)
    }
}
