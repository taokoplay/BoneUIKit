import UIKit

/// 原生 UICollectionView 分支。传入的 Layout 在加载、重载和状态更新期间保持不变。
@MainActor
open class BoneCollectionView: UICollectionView, BoneListView {
    public let loadController = BoneLoadController()
    private lazy var listPresentation = BoneListPresentation(scrollView: self, controller: self.loadController)
    public var presentation: BoneListPresentation { self.listPresentation }
    private var viewportReady = false

    open override var bounds: CGRect {
        willSet {
            if self.viewportReady { self.presentation.prepareForResize(to: newValue) }
        }
        didSet {
            if self.viewportReady, oldValue.size != self.bounds.size { self.setNeedsUpdateConstraints() }
        }
    }

    open override var frame: CGRect {
        willSet {
            if self.viewportReady, self.transform.isIdentity {
                self.presentation.prepareForResize(to: CGRect(origin: self.bounds.origin, size: newValue.size))
            }
        }
        didSet {
            if self.viewportReady, oldValue.size != self.frame.size { self.setNeedsUpdateConstraints() }
        }
    }

    public override init(frame: CGRect, collectionViewLayout layout: UICollectionViewLayout) {
        super.init(frame: frame, collectionViewLayout: layout)
        _ = self.presentation
        self.viewportReady = true
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        _ = self.presentation
        self.viewportReady = true
    }

    open override func updateConstraints() {
        if self.viewportReady { self.presentation.updateReservedRegions() }
        super.updateConstraints()
    }

    open override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        if self.viewportReady {
            self.collectionViewLayout.invalidateLayout()
            self.setNeedsUpdateConstraints()
            self.setNeedsLayout()
        }
    }

    open override func reloadData() {
        if self.viewportReady { self.presentation.cancelPendingResize() }
        super.reloadData()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        self.presentation.didLayoutContent()
        self.presentation.layout()
    }
}
