import AVFoundation
import BoneUIKit
import ImageIO
import UniformTypeIdentifiers
import UIKit

@MainActor
private struct ShellDemoSettings {
    enum StyleLocation: String, CaseIterable { case defaults, container, screen }
    enum Layer: String, CaseIterable { case inherit, teal, peach, sample }
    enum Side: String, CaseIterable { case leading, trailing }
    enum TitleView: Equatable { case system, compact, wide }
    enum Modules: Equatable { case button, groupAndButton, crowded, duplicate }
    enum GroupOrder: Equatable { case forward, reversed, single }
    enum Menu: Equatable { case none, flat, nested }
    enum ButtonContent: Equatable { case inherited, standard, custom }
    enum ButtonInsets: Equatable { case inherited, zero, symmetric, asymmetric }
    enum DuoStyle: Equatable { case none, inherited, vertical, iPhoneDuo, precedence }
    enum TabRoot: Equatable { case automatic, explicit }
    enum CustomTabContent: Equatable { case standard, badge, unavailable }
    enum Source: Equatable {
        case cleared, none, color, imageFile, alternateImage, imageAsset, animation, video
        case htmlString, htmlRelative, htmlFile, missingImage, remoteImage, remoteAnimation, remoteVideo, remoteHTML
    }
    enum Poster: Equatable { case none, file, asset, remote }
    enum PrefetchTarget: Equatable { case preview, thumbnail, wide }
    enum PrefetchTraits: Equatable { case preview, systemDefault, light, dark }

    var screenNavigationPresentation: ShellNavigationBarPresentation? = nil
    var screenTabPresentation: ShellTabBarPresentation? = nil
    var navigationPresentation: ShellNavigationBarPresentation? = nil
    var content: ShellContentPlacement = .safeArea
    var fadeHeight: CGFloat = 80
    var avoidsKeyboard = true
    var composition: ShellBackgroundComposition = .independent
    var screenBackground: Layer = .teal
    var navigationBackground: Layer = .inherit
    var tabBackground: Layer = .inherit
    var containerNavigationBackground: Layer = .inherit
    var containerTabBackground: Layer = .inherit

    var title = "导航样例"
    var subtitle = "Shell"
    var titleView = TitleView.system
    var largeTitle = false
    var moduleSpacing: CGFloat = 8
    var navigationMaterial = ShellMaterial.automatic
    var navigationStyleLocation = StyleLocation.screen
    var navigationStyle = ShellNavigationStyle()
    var modules = Modules.groupAndButton
    var actionSide = Side.trailing
    var actionID = "demo.shell.record"
    var actionTitle = "记录"
    var actionSymbol = "checkmark"
    var actionIcon = ShellDemoGlyph.inherit
    var priority: CGFloat = 10
    var visibility = ShellNavigationActionVisibility.always
    var actionEnabled = true
    var role = ShellNavigationActionRole.normal
    var actionSidebar = ShellNavigationSidebarBehavior.system
    var menu = Menu.none
    var maximumVisible: CGFloat = 2
    var groupSide = Side.leading
    var groupID = "demo.shell.group"
    var groupOrder = GroupOrder.forward
    var itemSpacing: CGFloat = 8
    var groupMaterial = ShellMaterial.automatic
    var groupSidebar = ShellNavigationSidebarBehavior.system
    var groupTint: UIColor?

    var usesButtonStyle = false
    var buttonSize = ShellNavButton.Size.inherited
    var buttonIconSize: CGSize?
    var buttonIcon = ShellDemoGlyph.inherit
    var buttonInsets = ButtonInsets.inherited
    var buttonEffect = ShellNavButton.Effect.inherited
    var buttonTint: UIColor?
    var buttonContent = ButtonContent.inherited
    var buttonRevision: CGFloat = 1
    var duoStyle = DuoStyle.none

    var tabPresentation = ShellTabBarPresentation.system
    var tabStyleLocation = StyleLocation.container
    var tabStyle = ShellTabBarStyle()
    var tabID = "demo.shell.sample"
    var tabTitle = "样例"
    var tabRoot = TabRoot.automatic
    var tabIcon = ShellDemoGlyph.symbol
    var selectedIcon = ShellDemoGlyph.inherit
    var selectedIconMode = ShellTabSelectedIconMode.automatic
    var itemLabelMode: ShellTabLabelDisplayMode?
    var customTab = CustomTabContent.standard
    var tabRevision: CGFloat = 1
    var initialTab = 0
    var accessoryInstalled = false
    var accessoryID = "demo.shell.accessory"
    var accessoryTitle = "附加"
    var accessoryLabel = "附加动作"
    var accessoryIcon = ShellDemoGlyph.symbol
    var accessorySide = ShellTabBarAccessory.Position.trailing
    var accessoryEnabled = true
    var customAccessory = CustomTabContent.standard
    var accessoryRevision: CGFloat = 1

    var glassMaterial = ShellMaterial.systemGlass
    var glassTint: UIColor?
    var resolutionSupportsGlass = ShellTabBarPresentation.supportsNativeCapsule
    var resolutionReduceTransparency = UIAccessibility.isReduceTransparencyEnabled
    var source = Source.color
    var sourceColor = UIColor.systemIndigo
    var poster = Poster.none
    var overlay = UIColor.clear
    var fallback = UIColor.secondarySystemBackground
    var contentMode = UIView.ContentMode.scaleAspectFill
    var transition: CGFloat = 0.15
    var remoteText = ""
    var remoteURL: URL?
    var remotePosterText = ""
    var remotePosterURL: URL?
    var playback = true
    var playbackPriority: CGFloat = 1
    var competingPlayback = false
    var competingPriority: CGFloat = 0
    var maximumPlayback: CGFloat = 1
    var backdropHidden = false
    var backdropAlpha: CGFloat = 1
    var cacheMiB: CGFloat = 48
    var prefetchTarget = PrefetchTarget.preview
    var prefetchScale: CGFloat = 0
    var prefetchTraits = PrefetchTraits.preview

    var splitRoot = TabRoot.automatic
    var splitDisplay = UISplitViewController.DisplayMode.oneBesideSecondary
    var splitStart = UISplitViewController.Column.secondary
}

private enum ShellDemoGlyph: Equatable {
    case inherit, symbol, image, asset, missing

    static let options: [(String, Self)] = [
        ("无 / 继承", .inherit), ("SF Symbol", .symbol), ("UIImage · 彩色图形", .image),
        ("asset · 本地资源包", .asset), ("asset · 缺失资源回退", .missing)
    ]
}

final class ShellDemoInfoController: ComponentDemoInfoController {
    private enum Scenario: Int, CaseIterable {
        case navigation, tabs, split, background

        var title: String {
            switch self {
            case .navigation: return "导航栏"
            case .tabs: return "标签栏"
            case .split: return "分栏"
            case .background: return "背景"
            }
        }
    }

    private typealias Settings = ShellDemoSettings
    private var settings = Settings()
    private var scenario = Scenario.navigation
    private var actionCount = 0
    private var lastAction = ""
    private var isVisible = false
    private var originalLimits: (playback: Int, cache: Int)?
    private weak var activeFixture: ShellDemoFixtureController?
    private weak var presentedFixtureRoot: UIViewController?
    private let backdrop = ShellBackgroundView()
    private let competitor = ShellBackgroundView()
    private let glass = ShellGlassView()
    private weak var competitorSurface: UIView?
    private lazy var mediaPreview = self.makeMediaPreview()
    private lazy var presentationOverrideHint = self.label("", style: .footnote, id: "demo.shell.presentationOverride")
    private lazy var configurationStatus = self.label("", id: "demo.shell.configurationStatus")
    private lazy var actionStatus = self.label("", id: "demo.shell.actionStatus")
    private lazy var barStatus = self.label("", id: "demo.shell.barStatus")
    private lazy var layoutStatus = self.label("", id: "demo.shell.navigation.layoutStatus")
    private lazy var materialStatus = self.label("", style: .caption1, color: .label, id: "demo.shell.materialStatus")
    private lazy var resolutionStatus = self.label("", id: "demo.shell.material.resolution")
    private lazy var backgroundStatus = self.label("", style: .caption1, id: "demo.shell.backgroundStatus")
    private lazy var backgroundDetail = self.label("", id: "demo.shell.background.detail")
    private lazy var remoteStatus = self.label("", id: "demo.shell.background.remoteStatus")
    private weak var remoteForm: UIStackView?
    private weak var remoteSourceField: UIView?
    private weak var remotePosterField: UIView?
    private lazy var cacheStatus = self.label("", id: "demo.shell.background.cacheStatus")
    private lazy var media: Result<ShellDemoMedia, Error> = Result { try ShellDemoMedia() }
    private var videoTask: Task<Void, Never>?
    private var videoResult: Result<URL, Error>?
    private var cacheRefreshTask: Task<Void, Never>?
    private var sampleStatus = ""

    init() { super.init(title: "Shell") }
    required init?(coder: NSCoder) { nil }

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        super.configureScreen(&screen)
        screen.navigation.trailingModules = [.button(NavigationAction(
            id: "demo.shell.reset", title: "恢复默认", symbol: "arrow.counterclockwise", visibility: .always
        ) { [weak self] in self?.confirmReset() })]
    }

    override func makePreview() -> UIView? {
        let picker = self.selector(Scenario.allCases.map(\.title), id: "demo.shell.scenario", selected: self.scenario.rawValue) { [weak self] index in
            guard let self, let scenario = Scenario(rawValue: index), scenario != self.scenario else { return }
            self.view.endEditing(true)
            self.scenario = scenario
            self.rebuildParameters()
            self.updatePlayback()
        }
        picker.accessibilityLabel = "测试场景"
        picker.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        let header = UIStackView(arrangedSubviews: [picker])
        header.axis = .vertical
        return header
    }

    private func makeMediaPreview() -> UIView {
        let surface = UIView()
        surface.backgroundColor = .tertiarySystemFill
        surface.layer.cornerRadius = 12
        surface.clipsToBounds = true
        let challenger = UIView()
        challenger.backgroundColor = .tertiarySystemFill
        challenger.layer.cornerRadius = 12
        challenger.clipsToBounds = true
        let mediaRow = UIStackView(arrangedSubviews: [surface, challenger])
        mediaRow.distribution = .fillEqually
        mediaRow.spacing = 8
        let preferredHeight = mediaRow.heightAnchor.constraint(equalToConstant: 82)
        preferredHeight.priority = .defaultHigh
        preferredHeight.isActive = true
        self.competitorSurface = challenger
        self.embed(self.backdrop, in: surface)
        self.embed(self.competitor, in: challenger)
        self.materialStatus.numberOfLines = 1
        self.materialStatus.adjustsFontSizeToFitWidth = true
        self.materialStatus.textAlignment = .center
        self.glass.layer.cornerRadius = 13
        self.glass.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(self.glass)
        let glassWidth = self.glass.widthAnchor.constraint(equalTo: surface.widthAnchor, multiplier: 0.74)
        glassWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            glassWidth,
            self.glass.widthAnchor.constraint(lessThanOrEqualToConstant: 170),
            self.glass.heightAnchor.constraint(equalTo: surface.heightAnchor, multiplier: 0.6),
            self.glass.centerXAnchor.constraint(equalTo: surface.centerXAnchor),
            self.glass.centerYAnchor.constraint(equalTo: surface.centerYAnchor)
        ])
        self.embed(self.materialStatus, in: self.glass.contentView, horizontalInset: 5)
        let other = self.label("竞争样本 · GIF", style: .caption1, color: .white)
        other.textAlignment = .center
        other.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        other.translatesAutoresizingMaskIntoConstraints = false
        challenger.addSubview(other)
        NSLayoutConstraint.activate([
            other.leadingAnchor.constraint(equalTo: challenger.leadingAnchor),
            other.trailingAnchor.constraint(equalTo: challenger.trailingAnchor),
            other.bottomAnchor.constraint(equalTo: challenger.bottomAnchor)
        ])
        self.backdrop.accessibilityIdentifier = "demo.shell.preview.background"
        self.competitor.accessibilityIdentifier = "demo.shell.preview.competitor"
        self.glass.accessibilityIdentifier = "demo.shell.preview.glass"
        self.backdrop.onStatusChange = { [weak self] _ in self?.updateBackgroundStatus() }
        self.competitor.onStatusChange = { [weak self] _ in self?.updateBackgroundStatus() }
        let preview = UIStackView(arrangedSubviews: [mediaRow, self.backgroundStatus])
        preview.axis = .vertical
        preview.spacing = 4
        self.applyGlass()
        self.applyBackground()
        return preview
    }

    override func installSamples(in stack: UIStackView) {
        let summary: String
        let controls: [UIView]
        let advanced: [UIView]
        switch self.scenario {
        case .navigation:
            summary = "调整标题和栏位样式，再试试返回按钮和导航动作。"
            controls = [
                self.field("navigation.title", \.title, title: "导航标题"),
                self.pick("navigationController.navigationBarPresentation", \.navigationPresentation, self.navigationPresentations, title: "导航栏样式"),
                self.presentationOverrideHint,
                self.previewButton("预览导航栏", id: "demo.shell.navigation") { [weak self] in self?.showNavigation() }
            ]
            advanced = self.navigationSections() + self.screenSections(showsTabBar: false)
        case .tabs:
            summary = "切换底部标签，或加一个按钮来测试独立动作。"
            controls = [
                self.pick("tabBarController.tabBarPresentation", \.tabPresentation, self.tabBarPresentations, title: "标签栏样式"),
                self.flag("tabBarController.tabBarAccessories", \.accessoryInstalled, title: "显示附加按钮"),
                self.presentationOverrideHint,
                self.previewButton("预览标签栏", id: "demo.shell.tabs") { [weak self] in self?.showTabs() }
            ]
            advanced = self.tabSections() + self.screenSections(showsTabBar: true)
        case .split:
            summary = "选择主列和详情列的排列。窗口够宽时，可同时看到两列。"
            controls = [
                self.pick("split.preferredDisplayMode", \.splitDisplay, [("并排", .oneBesideSecondary),
                    ("主列叠加", .oneOverSecondary), ("仅详情列", .secondaryOnly)], title: "分栏布局"),
                self.pick("split.startColumn", \.splitStart, [("主列", .primary), ("详情列", .secondary)], title: "首先显示"),
                self.previewButton("预览分栏", id: "demo.shell.split") { [weak self] in self?.showSplit() }
            ]
            advanced = [self.splitSection()] + self.screenSections(showsTabBar: false)
        case .background:
            summary = "更换背景来源或材质，下方样例会立即更新。"
            controls = [
                self.mediaPreview,
                self.pick("background.source", \.source, self.backgroundSources, title: "背景来源") { $0.applyBackground() },
                self.makeRemoteFields(),
                self.pick("glass.material", \.glassMaterial, self.glassMaterials, title: "材质") { $0.applyGlass() }
            ]
            advanced = self.backgroundSections()
        }

        let intro = self.label(summary, style: .subheadline)
        let diagnostics = DemoParameters.section("运行信息", [self.configurationStatus, self.barStatus, self.actionStatus])
        stack.addArrangedSubview(self.section(self.scenario == .background ? "实时预览" : "常用设置", [intro] + controls))
        stack.addArrangedSubview(DemoParameters.section("进阶参数", advanced + [diagnostics]))
        self.updateSettingsStatus()
        self.updateBackgroundStatus()
        self.updateCacheStatus()
        self.updateActionStatus()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(transparencyChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
    }

    @objc private func transparencyChanged() { self.applyGlass() }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if self.originalLimits == nil {
            self.originalLimits = (ShellBackgroundPlaybackBudget.maximumActivePerScene, ShellBackgroundCache.memoryCostLimit)
        }
        self.applyLimits()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.activeFixture = nil
        self.presentedFixtureRoot = nil
        self.isVisible = true
        self.applyGlass()
        self.updatePlayback()
        self.updateCacheStatus()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        self.isVisible = false
        self.updatePlayback()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard self.presentedFixtureRoot == nil, let limits = self.originalLimits else { return }
        ShellBackgroundPlaybackBudget.maximumActivePerScene = limits.playback
        ShellBackgroundCache.memoryCostLimit = limits.cache
        self.originalLimits = nil
    }

    private func confirmReset() {
        let alert = UIAlertController(title: "恢复默认设置？", message: "所有场景的参数都会恢复默认值。", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "恢复默认", style: .default) { [weak self] _ in self?.reset() })
        self.present(alert, animated: true)
    }

    private func previewButton(_ title: String, id: String, action: @escaping () -> Void) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.titleLineBreakMode = .byWordWrapping
        let button = UIButton(configuration: configuration, primaryAction: UIAction { _ in action() })
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        button.accessibilityIdentifier = id
        return button
    }

    private func reset() {
        self.cacheRefreshTask?.cancel()
        self.view.endEditing(true)
        self.settings = Settings()
        self.actionCount = 0
        self.lastAction = ""
        self.remoteStatus.text = nil
        self.backdrop.stopAndRelease()
        self.competitor.stopAndRelease()
        self.applyLimits()
        self.applyGlass()
        self.applyBackground()
        self.rebuildParameters()
    }

    private func record(_ action: String) {
        self.actionCount += 1
        self.lastAction = action
        self.updateActionStatus()
    }

    private var actionMessage: String {
        "动作 \(self.actionCount) 次" + (self.lastAction.isEmpty ? "" : " · \(self.lastAction)")
    }

    private func updateActionStatus() {
        self.actionStatus.text = self.actionMessage
        self.activeFixture?.eventText = self.actionMessage
    }

    private func updateSettingsStatus() {
        let screenNavigationMode = self.settings.screenNavigationPresentation?.rawValue ?? "继承"
        let screenTabMode = self.settings.screenTabPresentation?.rawValue ?? "继承"
        let navMode = self.settings.screenNavigationPresentation ?? self.settings.navigationPresentation ?? .system
        let tabMode = self.settings.screenTabPresentation ?? self.settings.tabPresentation
        self.configurationStatus.text = "页面导航 \(screenNavigationMode) · 页面标签 \(screenTabMode) · \(self.settings.content == .safeArea ? "safeArea" : "underBars") · \(self.settings.composition == .independent ? "independent" : "unified")"
        self.barStatus.text = "请求栏位 · 导航 \(navMode.rawValue) · 标签 \(tabMode.rawValue)"
        let hasOverride = self.settings.screenNavigationPresentation != nil || self.settings.screenTabPresentation != nil
        self.presentationOverrideHint.isHidden = !hasOverride
        self.presentationOverrideHint.text = hasOverride ? "页面级样式优先" : nil
        let actions = self.navigationModules(record: { _ in }).actions
        let ids = ShellActionLayout.visibleIDs(actions: actions, maximumVisible: Int(self.settings.maximumVisible))
        self.layoutStatus.text = "SDK visibleIDs · " + (ids.isEmpty ? "无" : ids.map(Self.shortID).joined(separator: "、"))
    }

    private static func navigationPresentationTitle(_ mode: ShellNavigationBarPresentation) -> String {
        switch mode {
        case .automatic: return "自动适配"
        case .classic: return "经典导航栏"
        case .system: return "系统导航栏"
        }
    }

    private static func tabPresentationTitle(_ mode: ShellTabBarPresentation) -> String {
        switch mode {
        case .automatic: return "自动适配"
        case .classic: return "经典标签栏"
        case .capsule: return "悬浮胶囊"
        case .system: return "系统标签栏"
        }
    }

    private var navigationPresentations: [(String, ShellNavigationBarPresentation?)] {
        [("继承默认", nil)] + ShellNavigationBarPresentation.allCases.map {
            (Self.navigationPresentationTitle($0), Optional($0))
        }
    }

    private var tabPresentations: [(String, ShellTabBarPresentation?)] {
        [("继承默认", nil)] + ShellTabBarPresentation.allCases.map {
            (Self.tabPresentationTitle($0), Optional($0))
        }
    }
    private var tabBarPresentations: [(String, ShellTabBarPresentation)] {
        ShellTabBarPresentation.allCases.map {
            (Self.tabPresentationTitle($0), $0)
        }
    }

    private static func shortID(_ id: String) -> String {
        id.hasPrefix("demo.shell.") ? String(id.dropFirst("demo.shell.".count)) : id
    }

    private func embed(_ child: UIView, in parent: UIView, horizontalInset: CGFloat = 0) {
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: horizontalInset),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -horizontalInset)
        ])
    }

    private func binding<Value>(_ path: WritableKeyPath<Settings, Value>, update: ((ShellDemoInfoController) -> Void)?) -> (Value) -> Void {
        { [weak self] value in
            guard let self else { return }
            self.settings[keyPath: path] = value
            update?(self)
            self.updateSettingsStatus()
        }
    }

    private func pick<Value: Equatable>(_ key: String, _ path: WritableKeyPath<Settings, Value>, _ choices: [(String, Value)],
                                         title: String? = nil, update: ((ShellDemoInfoController) -> Void)? = nil) -> UIView {
        let selected = choices.firstIndex { $0.1 == self.settings[keyPath: path] } ?? 0
        return DemoParameters.choice("shell.\(key)", choices, selected: selected, title: title, self.binding(path, update: update))
    }

    private func flag(_ key: String, _ path: WritableKeyPath<Settings, Bool>, title: String? = nil,
                      update: ((ShellDemoInfoController) -> Void)? = nil) -> UIView {
        DemoParameters.toggle("shell.\(key)", self.settings[keyPath: path], title: title, self.binding(path, update: update))
    }

    private func amount(_ key: String, _ path: WritableKeyPath<Settings, CGFloat>, _ range: ClosedRange<CGFloat>,
                        step: CGFloat = 1, update: ((ShellDemoInfoController) -> Void)? = nil) -> UIView {
        DemoParameters.number("shell.\(key)", self.settings[keyPath: path], range: range, step: step, self.binding(path, update: update))
    }

    private func field(_ key: String, _ path: WritableKeyPath<Settings, String>, title: String? = nil,
                       update: ((ShellDemoInfoController) -> Void)? = nil) -> UIView {
        DemoParameters.text("shell.\(key)", self.settings[keyPath: path], title: title, self.binding(path, update: update))
    }

    private func color(_ key: String, _ path: WritableKeyPath<Settings, UIColor>,
                       update: @escaping (ShellDemoInfoController) -> Void) -> UIView {
        DemoParameters.color("shell.\(key)", self.settings[keyPath: path], self.binding(path, update: update))
    }

    private func optionalColor(_ key: String, _ path: WritableKeyPath<Settings, UIColor?>,
                               update: ((ShellDemoInfoController) -> Void)? = nil) -> UIView {
        self.pick(key, path, [("继承", nil), ("蓝", .systemBlue), ("橙", .systemOrange), ("粉", .systemPink),
                              ("半透明青", UIColor.systemTeal.withAlphaComponent(0.3)), ("透明", .clear)], update: update)
    }

    private func enumOptions<E: CaseIterable & RawRepresentable>(_ type: E.Type) -> [(String, E)] where E.RawValue == String {
        type.allCases.map { ($0.rawValue, $0) }
    }

    private func optionalOptions<E: CaseIterable & RawRepresentable>(_ type: E.Type) -> [(String, E?)] where E.RawValue == String {
        [("继承", nil)] + self.enumOptions(type).map { ($0.0, Optional($0.1)) }
    }

    private func textStyle(_ title: String, _ key: String, _ path: WritableKeyPath<Settings, ShellTextStyle>, sizes: (CGFloat, CGFloat)) -> UIView {
        DemoParameters.section(title, [
            self.pick("\(key).font", path.appending(path: \.font), [
                ("系统字体", nil), ("\(Int(sizes.0)) pt · Medium", .systemFont(ofSize: sizes.0, weight: .medium)),
                ("\(Int(sizes.1)) pt · Bold", .systemFont(ofSize: sizes.1, weight: .bold)),
                ("\(Int(sizes.1)) pt · 等宽", .monospacedSystemFont(ofSize: sizes.1, weight: .semibold))
            ]),
            self.optionalColor("\(key).color", path.appending(path: \.color)),
            self.flag("\(key).scalesWithDynamicType", path.appending(path: \.scalesWithDynamicType))
        ])
    }
}

// MARK: - 屏幕、导航与按钮

private extension ShellDemoInfoController {
    func screenSections(showsTabBar: Bool) -> [UIView] {
        let layers: [(String, Settings.Layer)] = [("无 / 继承", .inherit), ("浅青背景", .teal), ("浅橙背景", .peach), ("使用媒体样例", .sample)]
        var display: [UIView] = [
            self.pick("screen.navigationBarPresentation", \.screenNavigationPresentation, self.navigationPresentations),
            self.pick("screen.tabBarPresentation", \.screenTabPresentation, self.tabPresentations),
            self.pick("screen.content", \.content, [("安全区内", .safeArea), ("延伸到栏位下方", .underBars)]),
            self.flag("screen.avoidsKeyboard", \.avoidsKeyboard),
            self.label("页面栏位样式优先于容器样式。在预览里输入文字可检查键盘避让。", style: .footnote)
        ]
        var backgrounds: [UIView] = [
            self.pick("screen.backgroundComposition", \.composition, [("各层独立", .independent), ("共享页面背景", .unified)]),
            self.pick("screen.background", \.screenBackground, layers),
            self.pick("screen.navigation.background", \.navigationBackground, layers),
            self.pick("navigationController.backgroundConfiguration", \.containerNavigationBackground, layers)
        ]
        if showsTabBar {
            display += [self.amount("screen.floatingTabBarFadeHeight (pt)", \.fadeHeight, 0...160, step: 10),
                        self.label("在悬浮胶囊样式下滚动，可比较底栏渐隐。", style: .footnote)]
            backgrounds += [self.pick("screen.tabBarBackground", \.tabBackground, layers),
                            self.pick("tabBarController.backgroundConfiguration", \.containerTabBackground, layers)]
        }
        backgrounds.append(self.label("选“共享页面背景”时，页面背景会延伸到栏位。", style: .footnote))
        return [DemoParameters.section("页面布局与键盘", display), DemoParameters.section("页面与栏位背景", backgrounds)]
    }

    func navigationSections() -> [UIView] {
        let sides = self.enumOptions(Settings.Side.self)
        let materials = self.enumOptions(ShellMaterial.self)
        let sidebar = self.enumOptions(ShellNavigationSidebarBehavior.self)
        let effects: [(String, ShellNavButton.Effect)] = [("inherited", .inherited), ("none", .none)]
            + materials.map { ("material · \($0.0)", .material($0.1)) }
        return [
            DemoParameters.section("导航标题与材质", [
                self.field("navigation.subtitle", \.subtitle),
                self.pick("navigation.titleView", \.titleView, [("系统文字", .system), ("紧凑交互按钮", .compact), ("宽标题按钮", .wide)]),
                self.flag("navigation.usesLargeTitle", \.largeTitle),
                self.pick("navigation.material", \.navigationMaterial, materials),
                self.amount("navigation.moduleSpacing (pt)", \.moduleSpacing, 0...24)
            ]),
            DemoParameters.section("导航动作、角色与菜单", [
                self.field("navigationAction.id", \.actionID), self.field("navigationAction.title", \.actionTitle),
                self.field("navigationAction.symbol", \.actionSymbol), self.pick("navigationAction.icon", \.actionIcon, ShellDemoGlyph.options),
                self.amount("navigationAction.priority", \.priority, -5...20),
                self.pick("navigationAction.visibility", \.visibility, self.enumOptions(ShellNavigationActionVisibility.self)),
                self.flag("navigationAction.isEnabled", \.actionEnabled),
                self.pick("navigationAction.role", \.role, self.enumOptions(ShellNavigationActionRole.self)),
                self.pick("navigationAction.sidebarBehavior", \.actionSidebar, sidebar),
                self.pick("navigationAction.menuProvider", \.menu, [("无 · 执行 handler", .none), ("单层动作菜单", .flat), ("子菜单 · 选中与禁用项", .nested)]),
                self.label("动作、菜单项和自定义标题均会记录回调。iOS 15 使用 SDK 的菜单回退。测试按钮样式时可将菜单设为无。", style: .footnote)
            ]),
            DemoParameters.section("导航模块、按钮组与溢出", [
                self.pick("navigation.modules", \.modules, [("单独按钮", .button), ("按钮组与独立按钮", .groupAndButton),
                    ("拥挤栏 · 比较动作优先级", .crowded), ("重复 ID · 保留先声明的动作", .duplicate)]),
                self.pick("navigation.modules.actionSide", \.actionSide, sides),
                self.pick("navigation.modules.groupSide", \.groupSide, sides),
                self.field("navigationButtonGroup.id", \.groupID),
                self.pick("navigationButtonGroup.actions", \.groupOrder, [("前进 → 收藏", .forward), ("收藏 → 前进", .reversed), ("仅前进", .single)]),
                self.amount("navigationButtonGroup.itemSpacing (pt)", \.itemSpacing, 0...20),
                self.pick("navigationButtonGroup.material", \.groupMaterial, materials),
                self.pick("navigationButtonGroup.sidebarBehavior", \.groupSidebar, sidebar),
                self.optionalColor("navigationButtonGroup.tintColor", \.groupTint),
                self.amount("actionLayout.maximumVisible", \.maximumVisible, 0...8), self.layoutStatus,
                self.label("上方调用 ShellActionLayout.visibleIDs。预览另显示栏位布局实际提交和溢出的动作。", style: .footnote)
            ]),
            DemoParameters.section("ShellNavButton 外观", [
                self.flag("navigationAction.navButton", \.usesButtonStyle),
                self.pick("navButton.normal.size", \.buttonSize, [("inherited", .inherited), ("fitting", .fitting),
                    ("preferred · 44 × 44", .preferred(CGSize(width: 44, height: 44))),
                    ("preferred · 80 × 36", .preferred(CGSize(width: 80, height: 36)))]),
                self.pick("navButton.normal.iconSize", \.buttonIconSize, [("继承", nil), ("14 × 14", CGSize(width: 14, height: 14)),
                    ("28 × 20", CGSize(width: 28, height: 20))]),
                self.pick("navButton.normal.icon", \.buttonIcon, ShellDemoGlyph.options),
                self.pick("navButton.normal.contentInsets", \.buttonInsets, [("继承", .inherited), ("零", .zero),
                    ("上下 4 · 前后 12", .symmetric), ("上 1 · 前 2 · 下 7 · 后 16", .asymmetric)]),
                self.pick("navButton.normal.effect", \.buttonEffect, effects),
                self.optionalColor("navButton.normal.tintColor", \.buttonTint),
                self.pick("navButton.normal.content", \.buttonContent, [("inherited", .inherited), ("standard", .standard), ("custom · 徽标视图", .custom)]),
                self.amount("navButton.normal.content.revision", \.buttonRevision, 0...9),
                self.pick("navButton.vertical / iPhoneDuo", \.duoStyle, [("无侧栏样式", .none), ("继承横栏", .inherited),
                    ("vertical · 青色紧凑图标", .vertical), ("iPhoneDuo · 大号自定义内容", .iPhoneDuo),
                    ("两者同时声明 · iPhoneDuo 优先", .precedence)]),
                self.label("在支持侧栏的 iPhone 和系统上旋转预览，以查看侧栏样式。", style: .footnote)
            ]),
            DemoParameters.section("导航文字与颜色", [
                self.pick("navigationStyle.location", \.navigationStyleLocation, self.enumOptions(Settings.StyleLocation.self)),
                self.pick("navigationStyle.titleAlignment", \.navigationStyle.titleAlignment,
                    [("继承", nil), ("系统布局", .system), ("居中", .center), ("靠前对齐", .leading)], title: "标题对齐"),
                self.pick("navigationStyle.hidesSeparator", \.navigationStyle.hidesSeparator,
                    [("继承", nil), ("默认", false), ("隐藏", true)], title: "导航底线"),
                self.optionalColor("navigationStyle.backgroundColor", \.navigationStyle.backgroundColor),
                self.textStyle("普通标题", "navigationStyle.title", \.navigationStyle.title, sizes: (15, 22)),
                self.textStyle("大标题", "navigationStyle.largeTitle", \.navigationStyle.largeTitle, sizes: (27, 38)),
                self.textStyle("副标题", "navigationStyle.subtitle", \.navigationStyle.subtitle, sizes: (11, 17)),
                self.textStyle("导航按钮文字", "navigationStyle.buttons", \.navigationStyle.buttons, sizes: (13, 19))
            ])
        ]
    }

    func glyph(_ choice: ShellDemoGlyph, symbol: String) -> ShellTabIcon? {
        switch choice {
        case .inherit: return nil
        case .symbol: return .systemSymbol(symbol)
        case .image: return .image(ShellDemoMedia.glyphImage)
        case .asset:
            guard let sample = try? self.media.get() else { return .asset("MissingShellGlyph.png", bundle: .main) }
            return .asset("ShellGlyph.png", bundle: sample.bundle)
        case .missing: return .asset("MissingShellGlyph.png", bundle: .main)
        }
    }

    func navigationButton() -> ShellNavButton? {
        guard self.settings.usesButtonStyle else { return nil }
        let revision = Int(self.settings.buttonRevision)
        let content: ShellNavButton.Content
        switch self.settings.buttonContent {
        case .inherited: content = .inherited
        case .standard: content = .standard
        case .custom: content = .custom(revision: revision) { ShellDemoBadge(text: "N\(revision)") }
        }
        let insets: NSDirectionalEdgeInsets?
        switch self.settings.buttonInsets {
        case .inherited: insets = nil
        case .zero: insets = .init(top: 0, leading: 0, bottom: 0, trailing: 0)
        case .symmetric: insets = .init(top: 4, leading: 12, bottom: 4, trailing: 12)
        case .asymmetric: insets = .init(top: 1, leading: 2, bottom: 7, trailing: 16)
        }
        let normal = ShellNavButton.Style(size: self.settings.buttonSize, iconSize: self.settings.buttonIconSize,
            icon: self.glyph(self.settings.buttonIcon, symbol: "sparkles"), contentInsets: insets,
            effect: self.settings.buttonEffect, tintColor: self.settings.buttonTint, content: content)
        let vertical = ShellNavButton.Style(size: .fitting, iconSize: CGSize(width: 17, height: 17), icon: .systemSymbol("bolt.fill"),
            contentInsets: .init(top: 4, leading: 4, bottom: 4, trailing: 4), effect: .material(.frostedGlass), tintColor: .systemTeal, content: .standard)
        let duo = ShellNavButton.Style(size: .preferred(CGSize(width: 52, height: 48)), effect: .material(.solid),
            content: .custom(revision: revision) { ShellDemoBadge(text: "D\(revision)") })
        switch self.settings.duoStyle {
        case .none: return .init(normal: normal)
        case .inherited: return .init(normal: normal, vertical: .init())
        case .vertical: return .init(normal: normal, vertical: vertical)
        case .iPhoneDuo: return .init(normal: normal, iPhoneDuo: duo)
        case .precedence: return .init(normal: normal, vertical: vertical, iPhoneDuo: duo)
        }
    }

    func navigationModules(record: @escaping (String) -> Void, includeStyle: Bool = false)
        -> (leading: [NavigationModule], trailing: [NavigationModule], actions: [NavigationAction]) {
        let id = self.identifier(self.settings.actionID, default: "demo.shell.record")
        let title = self.identifier(self.settings.actionTitle, default: "记录")
        var action = NavigationAction(id: id, title: title, symbol: self.settings.actionSymbol,
            priority: Int(self.settings.priority), visibility: self.settings.visibility, isEnabled: self.settings.actionEnabled,
            role: self.settings.role, sidebarBehavior: self.settings.actionSidebar) { record("\(title) [\(id)]") }
        if includeStyle {
            action.icon = self.glyph(self.settings.actionIcon, symbol: "star")
            action.navButton = self.navigationButton()
            let menu = self.settings.menu
            if menu != .none {
                action.menuProvider = { [weak self] in
                    let choice = UIAction(title: "记录菜单动作", state: (self?.actionCount ?? 0).isMultiple(of: 2) ? .off : .on) { _ in
                        record("菜单 · 记录 [\(id)]")
                    }
                    let children: [UIMenuElement] = menu == .flat ? [choice] : [choice, UIMenu(title: "更多选项", children: [
                        UIAction(title: "记录子菜单动作") { _ in record("菜单 · 子菜单 [\(id)]") },
                        UIAction(title: "禁用动作", attributes: .disabled) { _ in }
                    ])]
                    return UIMenu(title: title, children: children)
                }
            }
        }

        var leading: [NavigationModule] = []
        var trailing: [NavigationModule] = []
        var leadingActions: [NavigationAction] = []
        var trailingActions: [NavigationAction] = []
        func append(_ module: NavigationModule, actions: [NavigationAction], to side: Settings.Side) {
            switch side {
            case .leading:
                leading.append(module)
                leadingActions.append(contentsOf: actions)
            case .trailing:
                trailing.append(module)
                trailingActions.append(contentsOf: actions)
            }
        }
        append(.button(action), actions: [action], to: self.settings.actionSide)
        if self.settings.modules != .button {
            let first = NavigationAction(id: "\(id).next", title: "前进", symbol: "arrow.right", priority: 3) { record("组 · 前进") }
            let second = NavigationAction(id: "\(id).favorite", title: "收藏", symbol: "heart") { record("组 · 收藏") }
            let groupActions: [NavigationAction]
            switch self.settings.groupOrder {
            case .forward: groupActions = [first, second]
            case .reversed: groupActions = [second, first]
            case .single: groupActions = [first]
            }
            let group = NavigationButtonGroup(id: self.identifier(self.settings.groupID, default: "demo.shell.group"), actions: groupActions,
                itemSpacing: self.settings.itemSpacing, material: self.settings.groupMaterial,
                sidebarBehavior: self.settings.groupSidebar, tintColor: self.settings.groupTint)
            append(.group(group), actions: groupActions, to: self.settings.groupSide)
        }
        if self.settings.modules == .crowded {
            for (index, symbol) in ["flag", "bell", "moon", "gift", "bookmark"].enumerated() {
                let extra = NavigationAction(id: "\(id).extra.\(index + 1)", title: "候选 \(index + 1)", symbol: symbol,
                                             priority: index + 1) { record("候选 \(index + 1)") }
                append(.button(extra), actions: [extra], to: self.settings.actionSide)
            }
        } else if self.settings.modules == .duplicate {
            let duplicate = NavigationAction(id: id, title: "重复动作", symbol: "exclamationmark") { record("重复动作") }
            append(.button(duplicate), actions: [duplicate], to: self.settings.actionSide)
        }
        return (leading, trailing, leadingActions + trailingActions)
    }

    func identifier(_ value: String, default fallback: String) -> String {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? fallback : value
    }
}

// MARK: - 标签栏参数

private extension ShellDemoInfoController {
    private var tabContentOptions: [(String, Settings.CustomTabContent)] {
        [("标准内容", .standard), ("自定义视图 · 响应状态", .badge), ("视图已挂载 · unavailable", .unavailable)]
    }

    private var rootOptions: [(String, Settings.TabRoot)] {
        [("BoneViewController · 由 SDK 包装", .automatic), ("传入 BoneNavigationController", .explicit)]
    }

    func tabSections() -> [UIView] {
        [
            DemoParameters.section("标签栏文字与图标颜色", [
                self.pick("tabBarStyle.location", \.tabStyleLocation, self.enumOptions(Settings.StyleLocation.self)),
                self.pick("tabBarStyle.labelDisplayMode", \.tabStyle.labelDisplayMode, self.enumOptions(ShellTabLabelDisplayMode.self)),
                self.optionalColor("tabBarStyle.normalIconColor", \.tabStyle.normalIconColor),
                self.optionalColor("tabBarStyle.selectedIconColor", \.tabStyle.selectedIconColor),
                self.textStyle("未选标签文字", "tabBarStyle.normal", \.tabStyle.normal, sizes: (10, 15)),
                self.textStyle("选中标签文字", "tabBarStyle.selected", \.tabStyle.selected, sizes: (11, 17))
            ]),
            DemoParameters.section("标签项与自定义内容", [
                self.field("tab.id", \.tabID), self.field("tab.item.title", \.tabTitle),
                self.pick("tab.root", \.tabRoot, self.rootOptions),
                self.pick("tab.item.icon", \.tabIcon, ShellDemoGlyph.options),
                self.pick("tab.item.selectedIcon", \.selectedIcon, ShellDemoGlyph.options),
                self.pick("tab.item.selectedIconMode", \.selectedIconMode, self.enumOptions(ShellTabSelectedIconMode.self)),
                self.pick("tab.item.labelDisplayMode", \.itemLabelMode, self.optionalOptions(ShellTabLabelDisplayMode.self)),
                self.pick("tab.item.customContent.makeView", \.customTab, self.tabContentOptions),
                self.amount("tab.item.customContent.revision", \.tabRevision, 0...9),
                self.pick("tabBarController.selectedIndex", \.initialTab, [("0 · 样例", 0), ("1 · 对照", 1)]),
                self.label("标准样例与对照标签可来回切换。自定义视图可能让系统栏回退至兼容渲染。", style: .footnote)
            ]),
            DemoParameters.section("标签栏附加动作", [
                self.field("tabBarAccessory.id", \.accessoryID), self.field("tabBarAccessory.title", \.accessoryTitle),
                self.field("tabBarAccessory.accessibilityLabel", \.accessoryLabel),
                self.pick("tabBarAccessory.icon", \.accessoryIcon, ShellDemoGlyph.options),
                self.pick("tabBarAccessory.position", \.accessorySide, [("leading", .leading), ("trailing", .trailing)]),
                self.flag("tabBarAccessory.isEnabled", \.accessoryEnabled),
                self.pick("tabBarAccessory.customContent.makeView", \.customAccessory, self.tabContentOptions),
                self.amount("tabBarAccessory.customContent.revision", \.accessoryRevision, 0...9),
                self.label("点击栏中的附加动作查看回调计数与保持不变的标签选择。", style: .footnote)
            ])
        ]
    }

    private func tabContent(_ sample: Settings.CustomTabContent, prefix: String, revision: Int) -> ShellTabBarCustomContent? {
        switch sample {
        case .standard: return nil
        case .badge: return .init(revision: revision) { ShellDemoBadge(text: "\(prefix)\(revision)") }
        case .unavailable:
            let owned = UIView()
            let child = UIView()
            owned.addSubview(child)
            return .init(revision: revision) { [owned] in
                // 保留已有父视图，让真实宿主报告不可用。
                owned.subviews[0]
            }
        }
    }

    var sampleTabID: String {
        let id = self.identifier(self.settings.tabID, default: "demo.shell.sample")
        return id == "demo.shell.reference" ? "\(id).sample" : id
    }

    func tabItem(title: String, revision: Int) -> ShellTabItemConfiguration {
        var item = ShellTabItemConfiguration(title: title, icon: self.glyph(self.settings.tabIcon, symbol: "square.dashed"),
            selectedIcon: self.glyph(self.settings.selectedIcon, symbol: "checkmark.square.fill"),
            selectedIconMode: self.settings.selectedIconMode, labelDisplayMode: self.settings.itemLabelMode)
        item.customContent = self.tabContent(self.settings.customTab, prefix: "T", revision: revision)
        return item
    }

    func accessory(for tabs: BoneTabBarController, revision: Int) -> ShellTabBarAccessory {
        let icon = self.glyph(self.settings.accessoryIcon, symbol: "bolt.fill")
        let id = self.identifier(self.settings.accessoryID, default: "demo.shell.accessory")
        var accessory = ShellTabBarAccessory(id: id, icon: icon ?? .systemSymbol("bolt.fill"),
            title: self.settings.accessoryTitle.isEmpty ? nil : self.settings.accessoryTitle,
            position: self.settings.accessorySide, isEnabled: self.settings.accessoryEnabled,
            accessibilityLabel: self.settings.accessoryLabel.isEmpty ? nil : self.settings.accessoryLabel) { [weak self, weak tabs] in
                self?.record("附加动作 [\(id)] · 标签 \(tabs?.selectedIndex ?? 0)")
            }
        accessory.icon = icon
        accessory.customContent = self.tabContent(self.settings.customAccessory, prefix: "A", revision: revision)
        return accessory
    }
}

// MARK: - SDK 容器预览

private extension ShellDemoInfoController {
    func splitSection() -> UIView {
        DemoParameters.section("分栏容器", [
            self.pick("split.primary / detail", \.splitRoot, self.rootOptions),
            self.label("旋转或在 iPad 上展开以比较折叠与双列。两列都可切换列及关闭预览。", style: .footnote)
        ])
    }

    func makeFixture(_ heading: String, title: String? = nil, tabStyleOverride: Bool = true) -> ShellDemoFixtureController {
        let record: (String) -> Void = { [weak self] in self?.record($0) }
        let modules = self.navigationModules(record: record, includeStyle: true)
        var screen = ScreenConfiguration()
        screen.navigationBarPresentation = self.settings.screenNavigationPresentation
        screen.tabBarPresentation = self.settings.screenTabPresentation
        screen.content = self.settings.content
        screen.avoidsKeyboard = self.settings.avoidsKeyboard
        screen.floatingTabBarFadeHeight = self.settings.fadeHeight
        screen.background = self.layer(self.settings.screenBackground)
        screen.backgroundComposition = self.settings.composition
        screen.tabBarBackground = self.layer(self.settings.tabBackground)
        screen.tabBarStyle = tabStyleOverride && self.settings.tabStyleLocation == .screen ? self.settings.tabStyle : nil
        screen.navigation.title = title ?? self.settings.title
        screen.navigation.subtitle = self.settings.subtitle.isEmpty ? nil : self.settings.subtitle
        screen.navigation.usesLargeTitle = self.settings.largeTitle
        screen.navigation.material = self.settings.navigationMaterial
        screen.navigation.background = self.layer(self.settings.navigationBackground)
        screen.navigation.style = self.settings.navigationStyleLocation == .screen ? self.settings.navigationStyle : nil
        screen.navigation.leadingModules = modules.leading
        screen.navigation.trailingModules = modules.trailing
        screen.navigation.moduleSpacing = self.settings.moduleSpacing
        if self.settings.titleView != .system {
            let wide = self.settings.titleView == .wide
            let title = UIButton(configuration: .tinted(), primaryAction: UIAction { _ in record("自定义导航标题") })
            title.configuration?.title = wide ? "自定义导航标题" : "标题"
            title.configuration?.image = UIImage(systemName: "sparkle")
            title.configuration?.imagePadding = 4
            title.accessibilityIdentifier = "demo.shell.navigation.titleView"
            screen.navigation.titleView = title
        }
        let fixture = ShellDemoFixtureController(heading: heading, screen: screen)
        fixture.eventText = self.actionMessage
        fixture.onAppear = { [weak self] fixture in
            self?.activeFixture = fixture
            if let self { fixture.eventText = self.actionMessage }
        }
        return fixture
    }

    func configure(_ navigation: BoneNavigationController) {
        navigation.navigationBarPresentation = self.settings.navigationPresentation
        navigation.navigationStyle = self.settings.navigationStyleLocation == .container ? self.settings.navigationStyle : .init()
        navigation.backgroundConfiguration = self.layer(self.settings.containerNavigationBackground)
    }

    func showNavigation() {
        let root = self.makeFixture("导航栏预览")
        let push = DemoParameters.action("打开详情页，测试返回", id: "demo.shell.navigation.push") { [weak self, weak root] in
            guard let self, let navigation = root?.navigationController, navigation.topViewController === root else { return }
            let detail = self.makeFixture("导航详情", title: "详情")
            let pop = DemoParameters.action("返回导航预览", id: "demo.shell.navigation.pop") { [weak navigation] in
                navigation?.popViewController(animated: true)
            }
            detail.setCommands([pop])
            navigation.pushViewController(detail, animated: true)
        }
        root.setCommands([push])
        let navigation = BoneNavigationController(rootViewController: root)
        self.configure(navigation)
        self.presentFixture(navigation)
    }

    func showTabs() {
        let sample = self.makeFixture("标签栏 · 样例")
        let reference = self.makeFixture("标签栏 · 对照", title: "对照", tabStyleOverride: false)
        let root: UIViewController = self.settings.tabRoot == .explicit ? BoneNavigationController(rootViewController: sample) : sample
        let id = self.sampleTabID
        let title = self.identifier(self.settings.tabTitle, default: "样例")
        let tabs = BoneTabBarController(tabs: [
            ShellTab(id: id, item: self.tabItem(title: title, revision: Int(self.settings.tabRevision)), root: root),
            ShellTab(id: "demo.shell.reference", title: "对照", symbol: "circle.grid.2x2", root: reference)
        ])
        for case let navigation as BoneNavigationController in tabs.viewControllers ?? [] { self.configure(navigation) }
        tabs.tabBarPresentation = self.settings.tabPresentation
        tabs.tabBarStyle = self.settings.tabStyleLocation == .container ? self.settings.tabStyle : .init()
        tabs.backgroundConfiguration = self.layer(self.settings.containerTabBackground)
        tabs.selectedIndex = self.settings.initialTab
        if self.settings.accessoryInstalled {
            tabs.tabBarAccessories = [self.accessory(for: tabs, revision: Int(self.settings.accessoryRevision))]
        }
        sample.sampleTabID = id
        reference.sampleTabID = id
        var edits = 0
        for fixture in [sample, reference] {
            fixture.setCommands([DemoParameters.action("更新样例标签的名称", id: "demo.shell.tabs.updateItem") { [weak self, weak tabs, weak fixture] in
                guard let self, let tabs else { return }
                edits += 1
                let updated = tabs.updateTabItem(id: id, configuration: self.tabItem(title: "\(title) \(edits)", revision: Int(self.settings.tabRevision) + edits))
                if self.settings.accessoryInstalled, self.settings.customAccessory != .standard {
                    tabs.tabBarAccessories = [self.accessory(for: tabs, revision: Int(self.settings.accessoryRevision) + edits)]
                }
                self.record("updateTabItem \(updated) · 标签 \(tabs.selectedIndex)")
                fixture?.refreshDiagnostics()
            }])
        }
        self.presentFixture(tabs)
    }

    func showSplit() {
        let primary = self.makeFixture("分栏 · 主列", title: "主列")
        let detail = self.makeFixture("分栏 · 详情列", title: "详情列")
        let explicit = self.settings.splitRoot == .explicit
        let primaryRoot: UIViewController = explicit ? BoneNavigationController(rootViewController: primary) : primary
        let detailRoot: UIViewController = explicit ? BoneNavigationController(rootViewController: detail) : detail
        let split = BoneSplitViewController(primary: primaryRoot, detail: detailRoot)
        split.preferredDisplayMode = self.settings.splitDisplay
        for column: UISplitViewController.Column in [.primary, .secondary] {
            if let navigation = split.viewController(for: column) as? BoneNavigationController { self.configure(navigation) }
        }
        for fixture in [primary, detail] {
            fixture.closeID = "demo.shell.split.close"
            fixture.setCommands([
                DemoParameters.action("显示主列", id: "demo.shell.split.primary") { [weak self, weak split] in
                    split?.show(.primary)
                    self?.record("分栏 · 显示主列")
                },
                DemoParameters.action("显示详情列", id: "demo.shell.split.detail") { [weak self, weak split] in
                    split?.show(.secondary)
                    self?.record("分栏 · 显示详情列")
                }
            ])
        }
        let start = self.settings.splitStart
        self.presentFixture(split) { [weak split] in
            if start == .primary { split?.show(.primary) }
        }
    }

    func presentFixture(_ controller: UIViewController, completion: (() -> Void)? = nil) {
        guard self.presentedViewController == nil, self.presentedFixtureRoot == nil else { return }
        self.view.endEditing(true)
        controller.modalPresentationStyle = .fullScreen
        self.presentedFixtureRoot = controller
        self.present(controller, animated: true, completion: completion)
    }
}

private final class ShellDemoFixtureController: BoneViewController {
    private let heading: String
    private let declaration: ScreenConfiguration
    private let commands = UIStackView()
    private let diagnostics = UILabel()
    private let events = UILabel()
    private let scroll = UIScrollView()
    private let close = UIButton(configuration: .tinted())
    var sampleTabID: String?
    var closeID = "demo.shell.fixture.close" { didSet { self.close.accessibilityIdentifier = self.closeID } }
    var eventText = "" { didSet { self.events.text = self.eventText } }
    var onAppear: ((ShellDemoFixtureController) -> Void)?

    init(heading: String, screen: ScreenConfiguration) {
        self.heading = heading
        self.declaration = screen
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func configureScreen(_ screen: inout ScreenConfiguration) { screen = self.declaration }

    func setCommands(_ buttons: [UIButton]) {
        self.commands.axis = .vertical
        self.commands.spacing = 8
        for view in self.commands.arrangedSubviews { view.removeFromSuperview() }
        for button in buttons { self.commands.addArrangedSubview(button) }
    }

    override func buildContent(in contentView: UIView) {
        self.scroll.alwaysBounceVertical = true
        self.scroll.keyboardDismissMode = .interactive
        self.scroll.accessibilityIdentifier = "demo.shell.fixture.scroll"
        let title = UILabel()
        title.font = .preferredFont(forTextStyle: .headline)
        title.adjustsFontForContentSizeCategory = true
        title.text = self.heading
        title.accessibilityTraits.insert(.header)
        title.numberOfLines = 0
        self.close.configuration?.title = "关闭预览"
        self.close.accessibilityIdentifier = self.closeID
        self.close.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        self.close.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let owner = (self.splitViewController as UIViewController?) ?? (self.tabBarController as UIViewController?)
                ?? (self.navigationController as UIViewController?) ?? self
            owner.dismiss(animated: true)
        }, for: .touchUpInside)
        let keyboard = UITextField()
        keyboard.borderStyle = .roundedRect
        keyboard.placeholder = "输入文字，观察键盘避让"
        keyboard.accessibilityIdentifier = "demo.shell.fixture.keyboard"
        keyboard.returnKeyType = .done
        keyboard.addAction(UIAction { [weak keyboard] _ in keyboard?.resignFirstResponder() }, for: .editingDidEndOnExit)
        self.diagnostics.accessibilityIdentifier = "demo.shell.fixture.status"
        self.events.accessibilityIdentifier = "demo.shell.fixture.events"
        for label in [self.diagnostics, self.events] {
            label.font = .preferredFont(forTextStyle: .footnote)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .label
            label.numberOfLines = 0
        }
        let details = DemoParameters.section("运行详情", [self.diagnostics])
        let stack = UIStackView(arrangedSubviews: [title, self.close, self.commands, self.events, keyboard, details])
        stack.axis = .vertical
        stack.spacing = 12
        for index in 1...16 {
            let stripe = UIView()
            stripe.backgroundColor = index.isMultiple(of: 2) ? UIColor.systemTeal.withAlphaComponent(0.2) : .tertiarySystemFill
            stripe.layer.cornerRadius = 8
            stripe.heightAnchor.constraint(equalToConstant: 40).isActive = true
            stack.addArrangedSubview(stripe)
        }
        self.scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(self.scroll)
        self.scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            self.scroll.topAnchor.constraint(equalTo: contentView.topAnchor), self.scroll.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            self.scroll.leadingAnchor.constraint(equalTo: contentView.leadingAnchor), self.scroll.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: self.scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: self.scroll.contentLayoutGuide.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: self.scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: self.scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: self.scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])
        self.registerPrimaryScrollView(self.scroll)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.onAppear?(self)
        self.activeBackgroundView.onStatusChange = { [weak self] _ in self?.refreshDiagnostics() }
        self.refreshDiagnostics()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.refreshDiagnostics()
    }

    func refreshDiagnostics() {
        let requestedNavigation = self.screenConfiguration.navigationBarPresentation
            ?? (self.navigationController as? BoneNavigationController)?.navigationBarPresentation ?? .system
        let layout = self.usesSystemNavigationActionLayout ? "系统候选" : "兼容布局"
        let submitted = self.visibleActionIDs.isEmpty ? "无" : self.visibleActionIDs.joined(separator: ", ")
        let overflow = self.overflowActionIDs.isEmpty ? "无" : self.overflowActionIDs.joined(separator: ", ")
        let background = self.activeBackgroundView.status
        var lines = [
            "导航 \(requestedNavigation.rawValue) → \(self.resolvedNavigationBarPresentation.rawValue) · \(layout)",
            "提交 \(submitted) · 溢出 \(overflow)",
            "内容 y \(Int(self.contentView.frame.minY)) · 高 \(Int(self.contentView.bounds.height)) · 底边距 \(Int(self.scroll.adjustedContentInset.bottom))",
            "\(self.usesUnifiedBackground ? "统一" : "独立")背景 · \(background.sourceKind) · \(background.phase.rawValue)"
        ]
        if let tabs = self.tabBarController as? BoneTabBarController, let id = self.sampleTabID {
            let requested = self.screenConfiguration.tabBarPresentation ?? tabs.tabBarPresentation
            let renderer = tabs.classicTabBarView != nil ? "classic" : tabs.capsuleTabBarView != nil ? "capsule" : tabs.dockBarView != nil ? "dock" : "native"
            let item = tabs.tabItemConfiguration(for: id)?.title ?? "无"
            let itemMode = tabs.tabItemContentMode(for: id).map { String(describing: $0) } ?? "未挂载"
            let accessory = tabs.tabBarAccessories.first
            let accessoryMode = accessory.flatMap { tabs.tabBarAccessoryContentMode(for: $0.id) }.map { String(describing: $0) } ?? "无"
            lines.append("标签 \(requested.rawValue) → \(tabs.resolvedTabBarPresentation.rawValue) / \(renderer) · 选中 \(tabs.selectedIndex)")
            lines.append("标签项 \(item) · \(itemMode) · 附加 \(accessoryMode)")
        }
        if let split = self.splitViewController {
            lines.append("分栏 \(split.isCollapsed ? "已折叠" : "已展开") · displayMode \(split.displayMode.rawValue)")
        }
        let text = lines.joined(separator: "\n")
        if self.diagnostics.text != text { self.diagnostics.text = text }
    }
}

private final class ShellDemoBadge: UILabel, ShellTabBarContentUpdating {
    init(text: String) {
        super.init(frame: .zero)
        self.text = text
        self.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        self.textAlignment = .center
        self.textColor = .label
        self.backgroundColor = UIColor.systemTeal.withAlphaComponent(0.20)
        self.layer.cornerRadius = 7
        self.clipsToBounds = true
        self.isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    func tabBarContentDidChange(_ state: ShellTabBarCustomContent.State) {
        self.alpha = state.isVisible ? (state.isEnabled ? 1 : 0.45) : 0
        self.backgroundColor = state.isHighlighted ? .systemOrange : state.isSelected ? .systemTeal : UIColor.systemTeal.withAlphaComponent(0.20)
    }
}

// MARK: - 材质、媒体、播放预算与缓存

private extension ShellDemoInfoController {
    private var backgroundSources: [(String, Settings.Source)] {
        [
            ("纯色", .color), ("本地图片", .imageFile), ("本地动图", .animation), ("本地短视频", .video),
            ("本地网页", .htmlFile), ("远程图片", .remoteImage), ("远程动图", .remoteAnimation),
            ("远程视频", .remoteVideo), ("远程网页", .remoteHTML),
            ("清除配置 · nil", .cleared), ("空来源 · none", .none), ("图片切换样例 · file", .alternateImage),
            ("资源包图片 · asset", .imageAsset), ("HTML 字符串 · 无 baseURL", .htmlString),
            ("HTML 字符串 · 本地 baseURL", .htmlRelative), ("缺失图片 · 检验回退", .missingImage)
        ]
    }

    private var glassMaterials: [(String, ShellMaterial)] {
        ShellMaterial.allCases.map { (Self.materialTitle($0), $0) }
    }

    private static func materialTitle(_ material: ShellMaterial) -> String {
        switch material {
        case .automatic: return "自动适配"
        case .systemDefault: return "系统默认"
        case .systemGlass: return "液态玻璃"
        case .frostedGlass: return "磨砂玻璃"
        case .solid: return "不透明"
        }
    }

    func backgroundSections() -> [UIView] {
        let modes: [(String, UIView.ContentMode)] = [
            ("scaleAspectFill", .scaleAspectFill), ("scaleAspectFit", .scaleAspectFit), ("scaleToFill", .scaleToFill),
            ("center", .center), ("top", .top), ("bottom", .bottom), ("left", .left), ("right", .right),
            ("topLeft", .topLeft), ("topRight", .topRight), ("bottomLeft", .bottomLeft), ("bottomRight", .bottomRight), ("redraw", .redraw)
        ]
        let apply: (ShellDemoInfoController) -> Void = { $0.applyBackground() }
        let playback: (ShellDemoInfoController) -> Void = { $0.updatePlayback() }
        let glass: (ShellDemoInfoController) -> Void = { $0.applyGlass() }
        return [
            DemoParameters.section("材质与回退解析", [
                self.optionalColor("glass.glassTintColor", \.glassTint, update: glass),
                self.flag("materials.resolve.supportsSystemGlass", \.resolutionSupportsGlass, update: glass),
                self.flag("materials.resolve.reduceTransparency", \.resolutionReduceTransparency, update: glass),
                self.resolutionStatus,
                self.label("解析器的输入用于比较回退。实际玻璃遵循设备能力与系统辅助功能设置。", style: .footnote)
            ]),
            DemoParameters.section("背景外观与回退", [
                self.color("background.source.color", \.sourceColor, update: apply),
                self.pick("background.poster", \.poster, [("无", .none), ("本地 PNG · file", .file),
                    ("本地 PNG · bundle asset", .asset), ("远程图片", .remote)], update: apply),
                self.color("background.overlayColor", \.overlay, update: apply),
                self.color("background.fallbackColor", \.fallback, update: apply),
                self.pick("background.contentMode", \.contentMode, modes, update: apply),
                self.amount("background.transitionDuration (s)", \.transition, 0...2, step: 0.05, update: apply),
                self.backgroundDetail,
                self.label("切换两张静态 PNG 观察渐变，或将缺失图片与海报配合检验回退。", style: .footnote)
            ]),
            DemoParameters.section("背景播放与预算", [
                self.flag("backgroundView.setPlaybackActive", \.playback, update: playback),
                self.amount("backgroundView.playbackPriority", \.playbackPriority, -3...3, update: playback),
                self.flag("backgroundView.isHidden", \.backdropHidden, update: playback),
                self.amount("backgroundView.alpha", \.backdropAlpha, 0...1, step: 0.1, update: playback),
                self.flag("backgroundView.competingPlayback", \.competingPlayback, update: apply),
                self.amount("backgroundView.competingPriority", \.competingPriority, -3...3, update: playback),
                self.amount("backgroundPlaybackBudget.maximumActivePerScene", \.maximumPlayback, 0...3) { $0.applyLimits() },
                DemoParameters.action("停止并释放背景", id: "demo.shell.background.stop") { [weak self] in self?.releaseSample() },
                DemoParameters.action("重新应用背景", id: "demo.shell.background.apply") { [weak self] in self?.applyBackground() },
                self.label("选择 GIF 或视频并开启竞争样本。预算设为 1 时可通过优先级切换实际播放对象。", style: .footnote)
            ]),
            DemoParameters.section("图片缓存与预取", [
                self.amount("backgroundCache.memoryCostLimit (MiB)", \.cacheMiB, 0...64, step: 4) { $0.applyLimits() },
                self.pick("backgroundCache.prefetch.targetSize", \.prefetchTarget, [("当前预览尺寸", .preview), ("96 × 64 pt", .thumbnail), ("320 × 180 pt", .wide)]),
                self.pick("backgroundCache.prefetch.scale", \.prefetchScale, [("设备比例", 0), ("1×", 1), ("2×", 2), ("3×", 3)]),
                self.pick("backgroundCache.prefetch.traits", \.prefetchTraits, [("当前预览", .preview), ("SDK 默认", .systemDefault), ("浅色", .light), ("深色", .dark)]),
                DemoParameters.action("预取当前图片或海报", id: "demo.shell.cache.prefetch") { [weak self] in self?.prefetch() },
                DemoParameters.action("重新请求当前背景", id: "demo.shell.cache.reload") { [weak self] in
                    self?.releaseSample()
                    self?.applyBackground()
                    self?.trackCache()
                },
                DemoParameters.action("清空图片缓存", id: "demo.shell.cache.removeAll") { [weak self] in
                    ShellBackgroundCache.removeAll()
                    self?.updateCacheStatus()
                },
                DemoParameters.action("统计归零", id: "demo.shell.cache.resetStatistics") { [weak self] in
                    ShellBackgroundCache.resetStatistics()
                    self?.updateCacheStatus()
                },
                DemoParameters.action("刷新统计", id: "demo.shell.cache.refresh") { [weak self] in self?.updateCacheStatus() },
                self.cacheStatus
            ])
        ]
    }

    func applyGlass() {
        self.glass.material = self.settings.glassMaterial
        self.glass.glassTintColor = self.settings.glassTint
        let actual = self.glass.resolution
        self.materialStatus.text = Self.materialTitle(actual.resolved)
        self.materialStatus.accessibilityValue = actual.reason
        let comparison = ShellMaterials.resolve(actual.requested, supportsSystemGlass: self.settings.resolutionSupportsGlass,
                                                 reduceTransparency: self.settings.resolutionReduceTransparency)
        self.resolutionStatus.text = ["实际 \(actual.requested.rawValue) → \(actual.resolved.rawValue)", actual.reason,
            "解析器 \(comparison.requested.rawValue) → \(comparison.resolved.rawValue)", comparison.reason].compactMap { $0 }.joined(separator: "\n")
    }

    func applyLimits() {
        guard self.originalLimits != nil else { return }
        ShellBackgroundPlaybackBudget.maximumActivePerScene = Int(self.settings.maximumPlayback)
        ShellBackgroundCache.memoryCostLimit = Int(self.settings.cacheMiB) * 1_024 * 1_024
        self.updateBackgroundStatus()
    }

    private func layer(_ layer: Settings.Layer) -> ShellBackgroundConfiguration? {
        switch layer {
        case .inherit: return nil
        case .teal: return .init(source: .color(UIColor.systemTeal.withAlphaComponent(0.18)))
        case .peach: return .init(source: .color(UIColor.systemOrange.withAlphaComponent(0.25)))
        case .sample: return self.sampleConfiguration().configuration
        }
    }

    func sampleConfiguration() -> (configuration: ShellBackgroundConfiguration?, note: String) {
        let settings = self.settings
        guard settings.source != .cleared else { return (nil, "已清除背景配置。") }
        var source = ShellBackgroundSource.none
        var poster: ShellBackgroundResource?
        var note = ""
        do {
            switch settings.poster {
            case .none: break
            case .file: poster = .file(try self.media.get().alternate)
            case .asset: poster = .asset("ShellAlternate.png", bundle: try self.media.get().bundle)
            case .remote:
                if let url = settings.remotePosterURL { poster = .remote(url) }
                else { note = "远程海报等待 HTTPS 地址。" }
            }
            switch settings.source {
            case .cleared, .none: break
            case .color: source = .color(settings.sourceColor)
            case .imageFile: source = .image(.file(try self.media.get().image))
            case .alternateImage: source = .image(.file(try self.media.get().alternate))
            case .imageAsset: source = .image(.asset("ShellSample.png", bundle: try self.media.get().bundle))
            case .animation: source = .animatedImage(.file(try self.media.get().animation))
            case .video:
                if let result = self.videoResult { source = .video(try result.get()) }
                else { note += " 正在生成本地视频。" }
            case .htmlString: source = .htmlString(ShellDemoMedia.inlineHTML, baseURL: nil)
            case .htmlRelative: source = .htmlString(ShellDemoMedia.relativeHTML, baseURL: try self.media.get().bundle.bundleURL)
            case .htmlFile: source = .htmlFile(try self.media.get().html)
            case .missingImage: source = .image(.asset("MissingShellBackground.png", bundle: .main))
            case .remoteImage, .remoteAnimation, .remoteVideo, .remoteHTML:
                if let url = settings.remoteURL {
                    switch settings.source {
                    case .remoteImage: source = .image(.remote(url))
                    case .remoteAnimation: source = .animatedImage(.remote(url))
                    case .remoteVideo: source = .video(url)
                    case .remoteHTML: source = .htmlURL(url)
                    default: break
                    }
                } else { note += " 远程背景等待 HTTPS 地址。" }
            }
        } catch {
            note = "本地媒体准备失败 · \(error.localizedDescription)"
        }
        return (.init(source: source, poster: poster, overlayColor: settings.overlay, fallbackColor: settings.fallback,
                      contentMode: settings.contentMode, transitionDuration: Double(settings.transition)), note)
    }

    private func makeRemoteFields() -> UIView {
        let background = self.field("background.source.httpsURL", \.remoteText, title: "背景 HTTPS 地址") {
            $0.remoteStatus.text = "地址已修改，点“加载资源”查看结果。"
        }
        let poster = self.field("background.poster.httpsURL", \.remotePosterText, title: "海报 HTTPS 地址") {
            $0.remoteStatus.text = "地址已修改，点“加载资源”查看结果。"
        }
        let load = DemoParameters.action("加载资源", id: "demo.shell.background.applyRemote") { [weak self] in self?.applyRemote() }
        let form = UIStackView(arrangedSubviews: [background, poster, load, self.remoteStatus])
        form.axis = .vertical
        form.spacing = 8
        self.remoteForm = form
        self.remoteSourceField = background
        self.remotePosterField = poster
        self.updateRemoteFields()
        return form
    }

    private var hasRemoteSource: Bool {
        switch self.settings.source {
        case .remoteImage, .remoteAnimation, .remoteVideo, .remoteHTML: return true
        default: return false
        }
    }

    private func updateRemoteFields() {
        self.remoteSourceField?.isHidden = !self.hasRemoteSource
        self.remotePosterField?.isHidden = self.settings.poster != .remote
        self.remoteForm?.isHidden = !self.hasRemoteSource && self.settings.poster != .remote
    }

    func applyBackground() {
        self.updateRemoteFields()
        if self.settings.source == .video { self.prepareVideo() }
        let sample = self.sampleConfiguration()
        self.sampleStatus = sample.note
        self.backdrop.apply(sample.configuration)
        self.competitorSurface?.isHidden = !self.settings.competingPlayback
        if self.settings.competingPlayback, let media = try? self.media.get() {
            self.competitor.apply(.init(source: .animatedImage(.file(media.animation)), poster: .file(media.alternate)))
        } else {
            self.competitor.apply(nil)
        }
        self.updatePlayback()
    }

    func prepareVideo() {
        guard self.videoTask == nil, self.videoResult == nil else { return }
        do {
            let media = try self.media.get()
            self.videoTask = Task { @MainActor [weak self, media] in
                do {
                    try await ShellDemoMovie.write(to: media.video)
                    self?.videoResult = .success(media.video)
                } catch {
                    self?.videoResult = .failure(error)
                }
                self?.videoTask = nil
                if self?.settings.source == .video { self?.applyBackground() }
            }
        } catch { self.videoResult = .failure(error) }
    }

    func releaseSample() {
        self.sampleStatus = "已停止并释放资源。"
        self.backdrop.stopAndRelease()
        self.competitor.stopAndRelease()
        self.updateBackgroundStatus()
    }

    func updatePlayback() {
        self.backdrop.playbackPriority = Int(self.settings.playbackPriority)
        self.competitor.playbackPriority = Int(self.settings.competingPriority)
        self.backdrop.isHidden = self.settings.backdropHidden
        self.backdrop.alpha = self.settings.backdropAlpha
        let previewVisible = self.isVisible && self.scenario == .background
        self.backdrop.setPlaybackActive(previewVisible && self.settings.playback)
        self.competitor.setPlaybackActive(previewVisible && self.settings.competingPlayback)
        self.updateBackgroundStatus()
    }

    func updateBackgroundStatus() {
        let state = self.backdrop.status
        let limit = ShellBackgroundPlaybackBudget.maximumActivePerScene
        let active = ShellBackgroundPlaybackBudget.activeCount(in: self.viewIfLoaded?.window?.windowScene)
        let pixels = state.pixelSize == .zero ? "" : " · \(Int(state.pixelSize.width))×\(Int(state.pixelSize.height))"
        let status: String
        switch state.phase {
        case .idle: status = "未加载"
        case .loading: status = "正在加载"
        case .ready: status = self.backdrop.isPlaybackRunning ? "正在播放" : "已就绪"
        case .paused: status = "已暂停"
        case .failed: status = "加载失败"
        }
        self.backgroundStatus.text = self.sampleStatus.isEmpty ? status : self.sampleStatus
        let details = ["背景 \(state.sourceKind) · \(state.phase.rawValue)\(pixels) · 播放 \(active)/\(limit)",
            self.sampleStatus, state.detail ?? "", self.settings.competingPlayback
            ? "竞争样本 · \(self.competitor.status.phase.rawValue) · \(self.competitor.isPlaybackRunning ? "播放中" : "未播放")" : ""]
        self.backgroundDetail.text = details.filter { !$0.isEmpty }.joined(separator: "\n")
        self.updateCacheStatus()
    }

    func applyRemote() {
        self.view.endEditing(true)
        func validated(_ text: String) -> URL? {
            guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
                  parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
                  parts.user == nil, parts.password == nil else { return nil }
            return parts.url
        }
        self.settings.remoteURL = validated(self.settings.remoteText)
        self.settings.remotePosterURL = validated(self.settings.remotePosterText)
        func status(_ url: URL?, _ input: String) -> String {
            if let url, let host = url.host { return "已应用 \(host)" }
            return input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未填写" : "无效，需有效的 HTTPS URL"
        }
        var feedback = [String]()
        if self.hasRemoteSource { feedback.append("背景 \(status(self.settings.remoteURL, self.settings.remoteText))") }
        if self.settings.poster == .remote { feedback.append("海报 \(status(self.settings.remotePosterURL, self.settings.remotePosterText))") }
        self.remoteStatus.text = feedback.joined(separator: "\n")
        self.applyBackground()
    }

    func prefetch() {
        guard let configuration = self.sampleConfiguration().configuration else {
            self.cacheStatus.text = "请选择图片来源或海报。"
            return
        }
        switch configuration.source {
        case .image, .animatedImage: break
        default:
            guard configuration.poster != nil else {
                self.cacheStatus.text = "预取适用于静态图片、动图和海报。"
                return
            }
        }
        let size: CGSize
        switch self.settings.prefetchTarget {
        case .preview: size = self.backdrop.bounds.size
        case .thumbnail: size = CGSize(width: 96, height: 64)
        case .wide: size = CGSize(width: 320, height: 180)
        }
        let traits: UITraitCollection?
        switch self.settings.prefetchTraits {
        case .preview: traits = self.backdrop.traitCollection
        case .systemDefault: traits = nil
        case .light, .dark:
            let style: UIUserInterfaceStyle = self.settings.prefetchTraits == .light ? .light : .dark
            traits = UITraitCollection(traitsFrom: [self.backdrop.traitCollection, .init(userInterfaceStyle: style)])
        }
        let scale = self.settings.prefetchScale == 0 ? self.backdrop.traitCollection.displayScale : self.settings.prefetchScale
        ShellBackgroundCache.prefetch(configuration, targetSize: size, scale: max(1, scale), traits: traits)
        self.trackCache()
    }

    func trackCache() {
        self.cacheRefreshTask?.cancel()
        self.updateCacheStatus()
        self.cacheRefreshTask = Task { @MainActor [weak self] in
            for _ in 0..<20 {
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled, let self else { return }
                self.updateCacheStatus()
                if ShellBackgroundCache.statistics.inFlightCount == 0 { return }
            }
        }
    }

    func updateCacheStatus() {
        let stats = ShellBackgroundCache.statistics
        self.cacheStatus.text = "图片请求 \(stats.requestCount) · 命中 \(stats.cacheHitCount) · 解码 \(stats.decodeCount) · 在途 \(stats.inFlightCount)"
    }
}

// MARK: - 沙盒内生成的离线媒体

@MainActor
private final class ShellDemoMedia {
    private let directory: URL
    let bundle: Bundle
    let image: URL
    let alternate: URL
    let animation: URL
    let video: URL
    let html: URL

    static let inlineHTML = """
    <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
    <style>html,body{height:100%;margin:0;background:linear-gradient(120deg,#10265c,#20c7ab,#ffc05f)}</style>
    """
    static let relativeHTML = """
    <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
    <style>html,body,img{width:100%;height:100%;margin:0}img{object-fit:cover}</style>
    <img src="ShellSample.png" alt="本地背景图">
    """

    static let glyphImage: UIImage = {
        UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            let cg = context.cgContext
            cg.setFillColor(CGColor(red: 0.05, green: 0.58, blue: 0.57, alpha: 1))
            cg.fillEllipse(in: CGRect(x: 1, y: 1, width: 22, height: 22))
            cg.setFillColor(CGColor(red: 1, green: 0.73, blue: 0.24, alpha: 1))
            cg.fill(CGRect(x: 8, y: 8, width: 8, height: 8))
        }.withRenderingMode(.alwaysOriginal)
    }()

    init() throws {
        let token = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ShellDemo-\(token).bundle", isDirectory: true)
        let image = directory.appendingPathComponent("ShellSample.png")
        let alternate = directory.appendingPathComponent("ShellAlternate.png")
        let animation = directory.appendingPathComponent("ShellAnimation.gif")
        let html = directory.appendingPathComponent("ShellPreview.html")
        let bundle: Bundle
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let info = ["CFBundleIdentifier": "com.taokoplay.shell-demo.\(token)", "CFBundleName": "ShellDemo",
                        "CFBundlePackageType": "BNDL", "CFBundleVersion": "1", "CFBundleInfoDictionaryVersion": "6.0"]
            let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            try plist.write(to: directory.appendingPathComponent("Info.plist"))
            try Self.writePNG(Self.frame(phase: 0.08), to: image)
            try Self.writePNG(Self.frame(phase: 0.78), to: alternate)
            try Self.writePNG(Self.glyphImage, to: directory.appendingPathComponent("ShellGlyph.png"))
            try Self.writeGIF(to: animation)
            try Self.relativeHTML.write(to: html, atomically: true, encoding: .utf8)
            guard let loaded = Bundle(url: directory) else { throw CocoaError(.fileReadCorruptFile) }
            bundle = loaded
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
        self.directory = directory
        self.bundle = bundle
        self.image = image
        self.alternate = alternate
        self.animation = animation
        self.html = html
        self.video = directory.appendingPathComponent("ShellMovie.mp4")
    }

    deinit { try? FileManager.default.removeItem(at: self.directory) }

    private static func frame(phase: CGFloat) -> UIImage {
        let size = CGSize(width: 240, height: 112)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            ShellDemoMovie.draw(in: context.cgContext, size: size, phase: phase)
        }
    }

    private static func writePNG(_ image: UIImage, to url: URL) throws {
        guard let data = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }

    private static func writeGIF(to url: URL) throws {
        let count = 8
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, count, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let options = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.16]] as CFDictionary
        for index in 0..<count {
            guard let frame = Self.frame(phase: CGFloat(index) / CGFloat(count)).cgImage else { throw CocoaError(.fileWriteUnknown) }
            CGImageDestinationAddImage(destination, frame, options)
        }
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}

private enum ShellDemoMovie {
    static func draw(in context: CGContext, size: CGSize, phase: CGFloat) {
        let palette = [CGColor(red: 0.08, green: 0.16, blue: 0.32, alpha: 1),
                       CGColor(red: 0.05, green: 0.59, blue: 0.58, alpha: 1),
                       CGColor(red: 0.98, green: 0.68, blue: 0.25, alpha: 1)]
        let third = size.width / 3
        for (index, color) in palette.enumerated() {
            context.setFillColor(color)
            context.fill(CGRect(x: CGFloat(index) * third, y: 0, width: third + 1, height: size.height))
        }
        context.setFillColor(CGColor(red: 1, green: 0.96, blue: 0.85, alpha: 0.95))
        let diameter = size.height * 0.4
        let travel = 1 - abs(phase * 2 - 1)
        context.fillEllipse(in: CGRect(x: 8 + travel * (size.width - diameter - 16), y: size.height * 0.3,
                                       width: diameter, height: diameter))
    }

    static func write(to url: URL) async throws {
        let width = 240, height = 112, frameCount = 24
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width, AVVideoHeightKey: height])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGImageCompatibilityKey as String: true, kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ])
        let failure = CocoaError(.fileWriteUnknown)
        guard writer.canAdd(input) else { throw failure }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? failure }
        writer.startSession(atSourceTime: .zero)
        let queue = DispatchQueue(label: "com.taokoplay.shell-demo.video")
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            var next = 0
            input.requestMediaDataWhenReady(on: queue) {
                guard next < frameCount else { return }
                while input.isReadyForMoreMediaData && next < frameCount {
                    let phase = CGFloat(next) / CGFloat(frameCount)
                    let time = CMTime(value: Int64(next), timescale: 12)
                    guard let buffer = Self.frame(from: adaptor.pixelBufferPool, width: width, height: height, phase: phase),
                          adaptor.append(buffer, withPresentationTime: time) else {
                        next = frameCount
                        let error = writer.error ?? failure
                        writer.cancelWriting()
                        continuation.resume(throwing: error)
                        return
                    }
                    next += 1
                }
                if next == frameCount {
                    input.markAsFinished()
                    writer.finishWriting {
                        if writer.status == .completed { continuation.resume() }
                        else { continuation.resume(throwing: writer.error ?? failure) }
                    }
                }
            }
        }
    }

    private static func frame(from pool: CVPixelBufferPool?, width: Int, height: Int, phase: CGFloat) -> CVPixelBuffer? {
        guard let pool else { return nil }
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer) == kCVReturnSuccess, let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: format) else { return nil }
        Self.draw(in: context, size: CGSize(width: width, height: height), phase: phase)
        return buffer
    }
}
