import UIKit

/// 默认状态文案；宿主可逐项替换以完成本地化。
public struct BoneListMessages {
    public var loading = "正在加载…"
    public var empty = "暂无内容"
    public var retry = "重试"
    public var refresh = "刷新"
    public var loadMore = "加载更多"
    public var noMore = "没有更多内容"
    public var retryPrefix = "点击重试："
    public init() {}
}

/// 默认加载、空数据和失败视图。作为滚动视图的独立子视图，不占用宿主 backgroundView。
@MainActor
open class BoneStatusView: UIView {
    public let titleLabel = UILabel()
    public let imageView = UIImageView()
    public let retryButton = UIButton(type: .system)
    public let activityIndicator = UIActivityIndicatorView(style: .medium)
    public var messages = BoneListMessages()
    public var emptyImage: UIImage? = UIImage(systemName: "tray")
    public var showsEmptyRetry = false
    public var onRetry: (() -> Void)?

    /// 默认避开活动保留区域，仅调整状态内容，不改变宿主列表布局。
    public var avoidsReservedRegions = true {
        didSet { self.invalidateContentLayout() }
    }

    /// 测试可注入视图坐标系中的区域；nil 使用 UIKit 的实时查询。
    internal var reservedRegionFramesOverride: [CGRect]? = nil {
        didSet { self.invalidateContentLayout() }
    }

    open override var bounds: CGRect {
        didSet {
            if oldValue != self.bounds { self.invalidateContentLayout() }
        }
    }

    open override var frame: CGRect {
        didSet {
            if oldValue.size != self.frame.size { self.invalidateContentLayout() }
        }
    }

    private let contentScrollView = UIScrollView()
    private let contentView = UIView()
    private lazy var viewportLeftConstraint = self.contentScrollView.leftAnchor.constraint(equalTo: self.leftAnchor)
    private lazy var viewportTopConstraint = self.contentScrollView.topAnchor.constraint(equalTo: self.topAnchor)
    private lazy var viewportWidthConstraint = self.contentScrollView.widthAnchor.constraint(equalToConstant: 0)
    private lazy var viewportHeightConstraint = self.contentScrollView.heightAnchor.constraint(equalToConstant: 0)
    private lazy var stackWidthConstraint = self.stackView.widthAnchor.constraint(equalTo: self.contentView.widthAnchor)

    private lazy var stackView: UIStackView = {
        let view = UIStackView(arrangedSubviews: [self.imageView, self.activityIndicator, self.titleLabel, self.retryButton])
        view.axis = .vertical
        view.alignment = .center
        view.spacing = 14
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.configureView()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.configureView()
    }

    private func configureView() {
        self.isHidden = true
        self.titleLabel.font = .preferredFont(forTextStyle: .body)
        self.titleLabel.adjustsFontForContentSizeCategory = true
        self.titleLabel.textColor = .secondaryLabel
        self.titleLabel.textAlignment = .center
        self.titleLabel.numberOfLines = 0
        self.imageView.tintColor = .tertiaryLabel
        self.imageView.contentMode = .scaleAspectFit
        self.imageView.setContentHuggingPriority(.required, for: .vertical)
        self.retryButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
        self.retryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        self.retryButton.titleLabel?.numberOfLines = 0
        self.retryButton.titleLabel?.textAlignment = .center
        self.retryButton.addTarget(self, action: #selector(self.retryAction), for: .touchUpInside)
        self.retryButton.accessibilityIdentifier = "bone.status.retry"
        self.contentScrollView.translatesAutoresizingMaskIntoConstraints = false
        self.contentScrollView.contentInsetAdjustmentBehavior = .never
        self.contentScrollView.showsHorizontalScrollIndicator = false
        self.contentScrollView.scrollsToTop = false
        self.contentScrollView.delaysContentTouches = false
        self.contentView.translatesAutoresizingMaskIntoConstraints = false
        self.addSubview(self.contentScrollView)
        self.contentScrollView.addSubview(self.contentView)
        self.contentView.addSubview(self.stackView)

        // 空间足够时与可视区域等高并居中；长文案通过完整内容高度形成滚动范围。
        let preferredHeight = self.contentView.heightAnchor.constraint(equalTo: self.contentScrollView.frameLayoutGuide.heightAnchor)
        preferredHeight.priority = .defaultLow
        // UIStackView 隐藏 arrangedSubview 时会添加必需的零高度约束。
        let imageHeight = self.imageView.heightAnchor.constraint(equalToConstant: 44)
        let imageWidth = self.imageView.widthAnchor.constraint(equalToConstant: 44)
        let retryHeight = self.retryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        for constraint in [imageHeight, imageWidth, retryHeight] {
            constraint.priority = UILayoutPriority(999)
        }
        NSLayoutConstraint.activate([
            self.viewportLeftConstraint,
            self.viewportTopConstraint,
            self.viewportWidthConstraint,
            self.viewportHeightConstraint,
            self.contentView.leftAnchor.constraint(equalTo: self.contentScrollView.contentLayoutGuide.leftAnchor),
            self.contentView.rightAnchor.constraint(equalTo: self.contentScrollView.contentLayoutGuide.rightAnchor),
            self.contentView.topAnchor.constraint(equalTo: self.contentScrollView.contentLayoutGuide.topAnchor),
            self.contentView.bottomAnchor.constraint(equalTo: self.contentScrollView.contentLayoutGuide.bottomAnchor),
            self.contentView.widthAnchor.constraint(equalTo: self.contentScrollView.frameLayoutGuide.widthAnchor),
            self.contentView.heightAnchor.constraint(greaterThanOrEqualTo: self.contentScrollView.frameLayoutGuide.heightAnchor),
            preferredHeight,
            self.stackView.centerXAnchor.constraint(equalTo: self.contentView.centerXAnchor),
            self.stackView.centerYAnchor.constraint(equalTo: self.contentView.centerYAnchor),
            self.stackView.topAnchor.constraint(greaterThanOrEqualTo: self.contentView.topAnchor, constant: 16),
            self.contentView.bottomAnchor.constraint(greaterThanOrEqualTo: self.stackView.bottomAnchor, constant: 16),
            self.stackWidthConstraint,
            self.titleLabel.widthAnchor.constraint(equalTo: self.stackView.widthAnchor),
            self.imageView.widthAnchor.constraint(lessThanOrEqualTo: self.stackView.widthAnchor),
            self.retryButton.widthAnchor.constraint(lessThanOrEqualTo: self.stackView.widthAnchor),
            imageHeight,
            imageWidth,
            retryHeight
        ])
    }

    private func invalidateContentLayout() {
        // 未挂载视图的 layoutIfNeeded() 还需要布局脏标记，才会处理待更新的约束。
        self.setNeedsUpdateConstraints()
        self.setNeedsLayout()
    }

    open override func updateConstraints() {
        // 查询保留区域必须发生在约束更新阶段，使 UIKit 能跟踪同尺寸下的区域变化。
        let frames = self.avoidsReservedRegions
            ? (self.reservedRegionFramesOverride ?? BoneReservedRegionLayout.activeFrames(in: self)) : []
        let rect = BoneReservedRegionLayout.preferredRect(in: self.bounds, avoiding: frames)
        // 区域已经使用本视图坐标；减去 bounds 原点会使非零原点的位置偏移。
        self.viewportLeftConstraint.constant = rect.minX
        self.viewportTopConstraint.constant = rect.minY
        self.viewportWidthConstraint.constant = rect.width
        self.viewportHeightConstraint.constant = rect.height
        // 保留原有内容留白；极窄和初始零宽时缩小留白，避免产生负宽度。
        self.stackWidthConstraint.constant = -2 * min(16, rect.width / 4)
        super.updateConstraints()
    }

    /// 更新展示；idle/content 隐藏本视图。可覆盖以提供自己的展示规则。
    open func render(_ state: BoneContentState) {
        defer { self.setNeedsLayout() }
        self.activityIndicator.stopAnimating()
        self.imageView.isHidden = true
        self.retryButton.isHidden = true
        switch state {
        case .idle, .content:
            self.isHidden = true
            return
        case .loading:
            self.titleLabel.text = self.messages.loading
            self.activityIndicator.startAnimating()
        case .empty:
            self.titleLabel.text = self.messages.empty
            self.imageView.image = self.emptyImage
            self.imageView.isHidden = self.emptyImage == nil
            self.retryButton.setTitle(self.messages.refresh, for: .normal)
            self.retryButton.isHidden = !self.showsEmptyRetry
        case .failed(let message):
            self.titleLabel.text = message
            self.imageView.image = UIImage(systemName: "exclamationmark.circle")
            self.imageView.isHidden = false
            self.retryButton.setTitle(self.messages.retry, for: .normal)
            self.retryButton.isHidden = false
        }
        self.isHidden = false
        self.accessibilityIdentifier = "bone.status"
    }

    @objc private func retryAction() {
        self.onRetry?()
    }
}

/// 默认追加/失败重试页脚。业务可调整公开按钮和文案，布局与请求相互独立。
@MainActor
open class BoneLoadMoreView: UIView {
    public let button = UIButton(type: .system)
    public let activityIndicator = UIActivityIndicatorView(style: .medium)
    public var messages = BoneListMessages()
    public var onAction: (() -> Void)?

    /// 默认避开活动保留区域，仅移动页脚内部控件，保留连续滚动内容的布局。
    public var avoidsReservedRegions = true {
        didSet { self.invalidateContentLayout() }
    }

    /// 测试可注入视图坐标系中的区域；nil 使用 UIKit 的实时查询。
    internal var reservedRegionFramesOverride: [CGRect]? = nil {
        didSet { self.invalidateContentLayout() }
    }

    open override var bounds: CGRect {
        didSet {
            if oldValue != self.bounds { self.invalidateContentLayout() }
        }
    }

    open override var frame: CGRect {
        didSet {
            if oldValue.size != self.frame.size { self.invalidateContentLayout() }
        }
    }

    private let contentView = UIView()
    private lazy var contentLeftConstraint = self.contentView.leftAnchor.constraint(equalTo: self.leftAnchor)
    private lazy var contentTopConstraint = self.contentView.topAnchor.constraint(equalTo: self.topAnchor)
    private lazy var contentWidthConstraint = self.contentView.widthAnchor.constraint(equalToConstant: 0)
    private lazy var contentHeightConstraint = self.contentView.heightAnchor.constraint(equalToConstant: 0)
    private lazy var buttonLeftConstraint = self.button.leftAnchor.constraint(equalTo: self.contentView.leftAnchor)
    private lazy var buttonRightConstraint = self.button.rightAnchor.constraint(equalTo: self.contentView.rightAnchor)

    public override init(frame: CGRect) {
        super.init(frame: frame)
        self.configureView()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.configureView()
    }

    private func configureView() {
        self.button.translatesAutoresizingMaskIntoConstraints = false
        self.button.titleLabel?.font = .preferredFont(forTextStyle: .footnote)
        self.button.titleLabel?.adjustsFontForContentSizeCategory = true
        self.button.titleLabel?.numberOfLines = 2
        self.button.titleLabel?.textAlignment = .center
        self.button.accessibilityIdentifier = "bone.loadMore"
        self.button.addTarget(self, action: #selector(self.loadMoreAction), for: .touchUpInside)
        self.activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        self.contentView.translatesAutoresizingMaskIntoConstraints = false
        self.contentView.clipsToBounds = true
        self.addSubview(self.contentView)
        self.contentView.addSubview(self.button)
        self.contentView.addSubview(self.activityIndicator)
        NSLayoutConstraint.activate([
            self.contentLeftConstraint,
            self.contentTopConstraint,
            self.contentWidthConstraint,
            self.contentHeightConstraint,
            self.buttonLeftConstraint,
            self.buttonRightConstraint,
            self.button.topAnchor.constraint(equalTo: self.contentView.topAnchor),
            self.button.bottomAnchor.constraint(equalTo: self.contentView.bottomAnchor),
            self.activityIndicator.centerXAnchor.constraint(equalTo: self.contentView.centerXAnchor),
            self.activityIndicator.centerYAnchor.constraint(equalTo: self.contentView.centerYAnchor),
            self.activityIndicator.widthAnchor.constraint(lessThanOrEqualTo: self.contentView.widthAnchor),
            self.activityIndicator.heightAnchor.constraint(lessThanOrEqualTo: self.contentView.heightAnchor)
        ])
    }

    private func invalidateContentLayout() {
        self.setNeedsUpdateConstraints()
        self.setNeedsLayout()
    }

    open override func updateConstraints() {
        let frames = self.avoidsReservedRegions
            ? (self.reservedRegionFramesOverride ?? BoneReservedRegionLayout.activeFrames(in: self)) : []
        let rect = BoneReservedRegionLayout.preferredRect(in: self.bounds, avoiding: frames)
        self.contentLeftConstraint.constant = rect.minX
        self.contentTopConstraint.constant = rect.minY
        self.contentWidthConstraint.constant = rect.width
        self.contentHeightConstraint.constant = rect.height
        let inset = min(16, rect.width / 4)
        self.buttonLeftConstraint.constant = inset
        self.buttonRightConstraint.constant = -inset
        super.updateConstraints()
    }

    open func render(_ state: BoneListState) {
        defer { self.setNeedsLayout() }
        self.activityIndicator.stopAnimating()
        self.button.isHidden = false
        self.button.isEnabled = true
        if state.isLoading {
            self.button.isHidden = true
            self.activityIndicator.startAnimating()
        } else if let message = state.errorMessage {
            self.button.setTitle(self.messages.retryPrefix + message, for: .normal)
        } else if state.hasMore {
            self.button.setTitle(self.messages.loadMore, for: .normal)
        } else {
            self.button.setTitle(self.messages.noMore, for: .normal)
            self.button.isEnabled = false
        }
    }

    @objc private func loadMoreAction() {
        self.onAction?()
    }
}
