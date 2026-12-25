# 公开接口与默认行为

最低部署目标 iOS 15。界面创建与更新应在 UIKit 主线程进行。每个控件持有自己的配置，可在同一 Scene 混用外观。宿主链接 `BoneUIKit` 产品，在 Swift 文件中写 `import BoneUIKit` 即可访问组件、公开扩展及 UIKit 类型。

## Shell 和 Table

`BoneViewController` 通过 `configureScreen(_:)` 声明导航、栏位和页面，通过 `buildContent(in:)` 安装一次内容。`BoneNavigationController`、`BoneTabBarController(tabs:)`、`BoneSplitViewController` 管理各自的容器。`registerPrimaryScrollView(_:)` 使用当前真实栏位和安全区协调底部避让。iOS 16 起，`NavigationAction.menuProvider` 可返回一个 `UIMenu`。更早的系统调用 `handler`。

在 `BoneNavigationController` 上设定一份导航样式，栈内的 `BoneViewController` 页面就会继承标题对齐和分隔线设置。

```swift
navigationController.navigationStyle = ShellNavigationStyle(titleAlignment: .leading, hidesSeparator: true)
```

`.leading` 包括普通内联标题、副标题和自定义标题。iOS 26 起使用系统导航栏的前缘布局，包括 iPhone Duo 的侧栏适配。更早的系统使用经典导航栏，标签栏按自身配置呈现。实际边距随设备、语言方向和返回按钮位置调整。页面可用 `screen.navigation.style` 覆盖这两个字段，其他页面样式继续继承这两个值。

`hidesSeparator` 同时隐藏导航栏底线和已通过 `registerPrimaryScrollView(_:)` 注册的主列表顶部滚动效果。页面可设 `false` 恢复默认行为。

## 导航栏与标签栏呈现
两类栏位使用不同的枚举，不要用一个共享字段同时配置它们。
```swift
let page = LibraryViewController()
let navigation = BoneNavigationController(rootViewController: page)
navigation.navigationBarPresentation = .system
let tabs = BoneTabBarController(tabs: [
    ShellTab(id: "library", title: "书架", symbol: "books.vertical", root: navigation)
])
tabs.tabBarPresentation = .capsule
```
页面级配置使用：
```swift
override func configureScreen(_ screen: inout ScreenConfiguration) {
    screen.navigationBarPresentation = .classic
    screen.tabBarPresentation = .capsule
    screen.navigation.title = "书架"
    screen.navigation.style = ShellNavigationStyle(titleAlignment: .center)
}
```
`ShellNavigationBarPresentation` 的值为 `.automatic`、`.classic`、`.system`，不包含 `.capsule`。`ShellTabBarPresentation` 的值为 `.automatic`、`.classic`、`.capsule`、`.system`。页面没有指定对应字段时，分别继承导航控制器或标签栏控制器的配置。
标题材质与栏位呈现独立：`screen.navigation.material = .solid` 使用普通表面，`.systemGlass` 请求系统玻璃；材质不会改变标题对齐字段的含义。
导航动作的 ID 在页面内以首次声明为准，先读 leading 再读 trailing。独立取消动作放在 leading，独立确认动作放在 trailing，iOS 27 起原生栏固定首个确认动作。显式按钮组保留所在一侧、组内顺序和整体布局。兼容路径先扣除实际返回键占位，发生溢出时为「更多」按钮预留 44 pt。栏位覆盖应用语言方向时，兼容系统会按栏位的布局方向提交 trailing 模块。

### 导航按钮

`NavigationAction` 声明动作的标题、图标与点击行为。无样式的独立动作使用栏位标准按钮。需要控制外框时传入 `NavigationButtonStyle`；系统返回键不受此配置影响。

```swift
let add = NavigationAction(
    id: "add", title: "添加", icon: .systemSymbol("plus"),
    style: .init(size: .circle, material: .systemGlass),
    sidebarStyle: .init(size: .custom(width: 48, height: 72))
) { /* 添加 */ }
let save = NavigationAction(
    id: "save", title: "保存",
    style: .init(size: .custom(width: 72, height: 36), material: .systemGlass)
) { /* 保存 */ }
screen.navigation.trailingModules = [.button(add), .button(save)]
```

| `style.size` | 视觉外框（pt） |
|---|---|
| `.automatic`（默认） | 标准图标按栏位与内容自适应，文字和自定义视图按内容拟合。 |
| `.circle` | 直径跟随栏位，受限时按短边等比缩小。图标、文字、内边距、材质和自定义内容不改变外形。 |
| `.custom(width:height:)` | 使用指定宽高，空间不足时等比缩小。不会为匹配栏高而单独拉伸某一边。 |

`iconSize` 默认 `nil`，按图片自身的 point 尺寸绘制；指定后等比适配到该区域。`contentInsets` 控制内容留白。`content: .custom(revision:makeView:)` 替换内容，更新 revision 可重建视图。触控区域与视觉尺寸分开计算，空间允许时至少 44 pt。

`material` 控制按钮自己的背景，`tintColor` 为该背景着色。`sidebarBehavior` 决定位置；实际进入侧栏后 `sidebarStyle` 只覆盖已填字段，可用 `icon` 替换横栏图标。省略 `material` 表示继承，`sidebarStyle: .init(material: nil)` 明确关闭独立背景。

`NavigationButtonGroup` 使用整组的 `material`、`tintColor`、`sidebarBehavior`、`priority`（默认 0）与 `visibility`（默认 `.automatic`），不取第一项的策略。成员保持自己的内容、启用状态与回调。组内不画单独的背景，也不展开成员的系统菜单。`itemSpacing` 是组内间距，`moduleSpacing` 是模块间距。

```swift
let more = NavigationAction.menu(id: "more", title: "更多", icon: .systemSymbol("ellipsis"),
                                 fallback: { /* 旧系统或兼容溢出入口 */ }) {
    UIMenu(children: [UIAction(title: "分享") { _ in /* 分享 */ }])
}
```

独立菜单在 iOS 16 起由系统 item 承载，不套用自绘外框。iOS 15、组内点击和兼容布局的「更多」菜单项执行 `fallback`。

### 列表与栏位背景

`BoneTableView` 和 `BoneCollectionView` 延续 UIKit 各自的 dataSource / delegate。宿主通过 `onLoad` 安排任务，使用 `finishLoading` 提交匹配请求的数据，保留原生列表复用。`hidesTopScrollEdgeEffect`、`hidesBottomScrollEdgeEffect` 分别控制 iOS 26 起的边缘效果，缺省均沿用系统值。

注册的主列表在浮动标签栏下会临时隐藏底部渐隐。宿主仍可通过 `hidesBottomScrollEdgeEffect` 修改表格或集合视图的业务偏好。切回经典栏、或用 `registerPrimaryScrollView(_:)` 注册另一张列表时，原列表立即采用最新偏好。

iOS 26 起，系统标签栏显示 SDK 附件时会暂存宿主原有的 `bottomAccessory`。撤下 SDK 附件时恢复原对象。如果宿主在此期间主动替换或清空附件，则保留宿主的选择。旧系统以标签项显示附件时，宿主仍可更换 `delegate`。附件执行动作并保持当前标签，普通标签及其他可选回调交给当前宿主代理。

`ShellBackgroundCache.removeAll()` 取消在途主图或海报加载后，可以再次调用 `ShellBackgroundView.apply(_:)` 传入相同配置。视图只会补发已取消的资源请求。同尺寸、同外观的布局或重复刷新继续复用已有请求，资源读取或解码错误仍按原配置报告。

参见 [Shell 完整公开字段](https://github.com/taokoplay/BoneShellKit/blob/74f57bb85c88c8f52ceac32374278ca86d2741b5/Documentation/API-Reference.md)、[导航动作与返回](https://github.com/taokoplay/BoneShellKit/blob/74f57bb85c88c8f52ceac32374278ca86d2741b5/Documentation/Navigation-Actions.md) 和 [Table 公开字段](https://github.com/taokoplay/BoneTableKit/blob/a972cc14db9099747e41a0393dfbef962a4e457b/Documentation/API-Reference.md)。

## Tabs

`BoneTabsView(titles:)` 适合固定的本地标题。动态集合使用 `BoneTabsView.Item(id:title:attributedTitle:selectedAttributedTitle:image:accessibilityLabel:)` 和 `items`。数据更新时保留稳定 ID，程序恢复选择使用 `select(id:animated:)` 或 `select(index:animated:)`。`selectedID`、`selectedIndex` 用于读取状态，`onSelectionChanged` 只响应用户改变选择。

`style` 可取 `.segmented`、`.underline`、`.scrollingUnderline`、`.capsule`。`appearance` 可调字体、前景色、选中背景、线宽和圆角。`itemSpacing` 控制项间距，胶囊的 `edgeSpacing` 为 nil 时沿用项间距。

## Slider

`BoneSlider(frame:mode:defaultValue:)` 提供 `.slide` 和 `.stepper` 数值交互。`setRange(minimum:maximum:)` 可一次更新边界。`stepValue` 控制步长，`setValue(_:animated:)` 静默同步值，`currentValue` 供读取。`bufferProgress` 和 `setMarkerRatios(_:)` 接收归一化位置，`valueFormatter`、`showsValue`、`appearance` 可按实例定制。`isHapticFeedbackEnabled` 默认关闭。

通过 `.valueChanged` 监听用户变化。仅在需要编辑边界时实现 `BoneSliderDelegate` 的开始、更新、结束、取消、切换或重置方法。实例的 `reset(animated:)` 可用于程序恢复。宿主主导业务提交，可选择只在结束反馈中保存设置。

使用 `slideGestureMode` 选择滑动手势。默认 `.tapToSeek` 在点按轨道时动画移到触点，横向拖动时直接跟随。开启系统「减弱动态效果」时直接定位。设为 `.relativeDrag` 后，按下轨道时保留当前值，拖动时按手指的水平位移调整数值。两种手势均支持刻度吸附和 RTL。

`.slide` 模式可选择 `.inlineFill`。标题位于最小值侧，`showsValue` 决定最大值侧是否显示格式化数值或 `setText(_:)` 提供的文字。填充经过文字时局部反色，握把靠近文字时分成上下两点。`appearance.thumbWidth` 调整握把的命中宽度，`slideTitle` 也用作默认的 VoiceOver 标签。`appearance.inlineFillGripColor` 单独指定握把颜色，`nil` 时与文字一起自动反色；`appearance.inlineFillProgressInset` 让已完成填充相对轨道四周内缩并同步减小圆角，默认 0，适合在白色背景上保留轨道轮廓。

`bufferProgress` 的缓冲层沿用已完成填充的形状：动感样式与填充使用同一内缩和圆角，内嵌式与进度胶囊的圆弧一致。

```swift
let slider = BoneSlider(mode: .slide)
slider.appearance.slideStyle = .inlineFill
slider.slideTitle = "模糊"
slider.showsValue = true
slider.setRange(minimum: 0, maximum: 100)
slider.valueFormatter = { "\(Int($0)) px" }
slider.setValue(35)
```

## Switch

`BoneSwitch` 使用 `Bool` 表示开关状态，支持 `BoneSwitch(isOn:)`、`isOn` 和 `setOn(_:animated:)`。程序设值静默，用户点击或通过 VoiceOver 切换时发送一次 `.valueChanged`。开关支持 RTL、减弱动态效果及可选触感反馈。`appearance` 可设置轨道、开启填充和滑块颜色，以及轨道高度、滑块宽度和边距。

```swift
import BoneUIKit

let control = BoneSwitch(isOn: true)
control.accessibilityLabel = "同步阅读进度"
control.addAction(UIAction { action in
    guard let control = action.sender as? BoneSwitch else { return }
    saveSyncPreference(control.isOn)
}, for: .valueChanged)
```

`BoneSlider(mode: .toggle)` 作为兼容入口，将 `BoneSwitch` 状态映射为原有的 `0` 与 `1`，并保留 `sliderTapGesture`、`.valueChanged`、重置和外观映射。迁移时以 `BoneSwitch(isOn:)` 初始化，用 `.valueChanged` 读取 `isOn`，将旧 `appearance.progressColor` 对应到 `appearance.onColor`。

## ZoomImage

`BoneZoom.present(image:from:sourceGeometry:sourceView:containerView:configuration:onLongPress:)` 返回本次预览会话。提供 `sourceView` 即可从缩略图展开。自绘文本中的插图可通过 `boneZoomSourceGeometry(for:in:)` 在对应容器坐标系中投影完整区和可见区。`configuration` 提供最大倍数、动画时长、关闭距离、背景颜色及实例级减少动态效果设置。

`replacePreviewImage(_:)` 接受宿主已完成解码的图片，保留缩放和滚动位置。`dismiss()` 归还来源视图，可用于宿主结束预览。`onLongPress` 接收当前图片、presenter、containerView 和位于容器内的 anchorRect。组合 Demo 用这些字段显示图片尺寸菜单。相册操作或高清图加载可由宿主自行实现。
