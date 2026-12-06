import UIKit

/// 原生 UITableView 分支。数据源、代理、编辑、侧滑与 Header/Footer 均由宿主按 UIKit API 配置。
@MainActor
open class BoneTableView: UITableView, BoneListView {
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

    public override init(frame: CGRect, style: UITableView.Style) {
        super.init(frame: frame, style: style)
        self.initialize()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.initialize()
    }

    private func initialize() {
        self.rowHeight = UITableView.automaticDimension
        self.estimatedRowHeight = 60
        self.sectionFooterHeight = 12
        self.estimatedSectionFooterHeight = 12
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
