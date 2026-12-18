# BoneUIKit

在 App target 链接 `BoneUIKit`，业务 Swift 文件统一写 `import BoneUIKit`，即可使用 Shell、Table、Tabs、Slider、Switch、ZoomImage 和原生 UIKit 类型。适用于 iOS / iPadOS 15 及以上。当前构建基线为 Xcode 27.1，包使用 Swift tools 5.9、Swift 5 语言模式。

源码和测试目录按职责命名为 `Shell`、`Table`、`Tabs`、`Slider`、`ZoomImage`。例如，页内标签的实现位于 `Sources/Tabs`，对应测试位于 `Tests/Tabs`。
独立控件 `BoneSwitch` 位于 `Sources/Slider/Switch`，由 `BoneSliderKit` 与 `BoneUIKit` 产品公开。

## 接入

Xcode → File → Add Package Dependencies → Add Local，选择本仓目录，再为 App target 勾选 **BoneUIKit** 产品。也可从同级宿主 Swift Package 添加本地依赖。

```swift
.package(path: "../BoneUIKit")
// 宿主 target 的 dependencies 中
.product(name: "BoneUIKit", package: "BoneUIKit")
```

根包仅使用 Apple 系统框架。远端地址为 `https://github.com/taokoplay/BoneUIKit.git`，正式版本以该仓库实际发布的 Git 标签为准。

| 需求 | 最短调用（放在 UIKit 的主线程上下文中） |
|---|---|
| 根导航、标签、分栏 | `let nav = BoneNavigationController(rootViewController: home)` |
| 设置列表、网格、追加加载 | `let list = BoneTableView(frame: .zero, style: .insetGrouped)` |
| 页内选择 | `let tabs = BoneTabsView(titles: ["目录", "书签"])` |
| 数值及进度 | `let slider = BoneSlider(frame: .zero, mode: .slide, defaultValue: 0)` |
| 开关 | `let control = BoneSwitch(isOn: true)` |
| 图片缩放与交互关闭 | `BoneZoom.present(image: image, from: self, sourceView: thumbnail)` |

```swift
import BoneUIKit

@MainActor
func readingControls(onTab: @escaping (Int) -> Void) -> UIStackView {
    let tabs = BoneTabsView(titles: ["目录", "书签"], style: .capsule)
    tabs.onSelectionChanged = onTab

    let slider = BoneSlider(mode: .slide)
    slider.setRange(minimum: 12, maximum: 32)
    slider.setValue(18)

    let stack = UIStackView(arrangedSubviews: [tabs, slider])
    stack.axis = .vertical
    return stack
}
```

组件默认采用 UIKit 语义色，样式按实例设置。宿主可通过 `registerPrimaryScrollView(_:)` 将列表注册到 Shell。导航菜单可接收 `UIMenu`。需要独立窗口、菜单或 Sheet 的 App 可另行添加 `BonePopoverKit`。

## Shell 栏位配置
导航栏和标签栏使用独立的呈现类型。导航栏没有胶囊模式；`.capsule` 只用于标签栏。
```swift
let home = LibraryViewController()
let navigation = BoneNavigationController(rootViewController: home)
navigation.navigationBarPresentation = .system
let tabs = BoneTabBarController(tabs: [
    ShellTab(id: "library", title: "书架", symbol: "books.vertical", root: navigation)
])
tabs.tabBarPresentation = .capsule
```
页面级覆盖也分别设置：
```swift
override func configureScreen(_ screen: inout ScreenConfiguration) {
    screen.navigationBarPresentation = .classic
    screen.tabBarPresentation = .capsule
    screen.navigation.title = "书架"
    screen.navigation.style = ShellNavigationStyle(titleAlignment: .center)
}
```
`ShellNavigationBarPresentation` 只有 `.automatic`、`.classic`、`.system`；`ShellTabBarPresentation` 额外提供 `.capsule`。详情见 [公开接口](Documentation/API-Reference.md) 和 [迁移说明](Documentation/Migration.md)。
## 运行与验证

打开 [BoneUIKitDemo 工程](Examples/BoneUIKitDemo/BoneUIKitDemo.xcodeproj/project.pbxproj) 并运行 `BoneUIKitDemo` scheme。首页列出六个组件，每个组件有独立的预览与可展开的参数分组。参数名对应 SDK API，选择值后可观察预览或读取事件状态，点「恢复默认参数」可重置当前页。

| 组件 | 参数案例 |
| --- | --- |
| Shell | 页面、导航、标签栏、分栏、按钮与材质，以及媒体背景、播放和缓存 |
| Table | 表格与集合、加载与分页、状态文案、卡片、附件、滚动和布局 |
| Tabs | 模式、条目 ID、纯文本与富文本、图标、选中、回调及完整外观 |
| Slider | 滑动与步进、填充样式、范围、步长、值、缓冲、刻度和回调 |
| Switch | 布尔状态、用户事件、静默设值和开关外观 |
| ZoomImage | 来源与承载几何、`BoneZoomConfiguration`、高清替换、长按回调和关闭 |

XcodeGen 工程定义位于 `Examples/BoneUIKitDemo/project.yml`。`BoneUIKitDemo` scheme 同时包含 SDK 回归测试与组件目录的 UI 测试。

```sh
xcodegen generate --spec Examples/BoneUIKitDemo/project.yml --project Examples/BoneUIKitDemo
python3 Scripts/verify-products.py
xcodebuild test -project Examples/BoneUIKitDemo/BoneUIKitDemo.xcodeproj -scheme BoneUIKitDemo -destination "platform=iOS Simulator,id=$SIMULATOR_ID" -parallel-testing-enabled NO
```

消费验证为每个 library 编译并链接独立动态库，同时检查 Xcode 的实际依赖图。UIKit 行为、Demo 和手势验证使用 iOS 测试宿主。可查看 [公开接口](Documentation/API-Reference.md)、[旧项目迁移与回退](Documentation/Migration.md)、[验证记录](Documentation/Validation.md) 和 [变更记录](CHANGELOG.md)。
