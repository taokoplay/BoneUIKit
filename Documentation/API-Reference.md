# 公开接口与默认行为

最低部署目标 iOS 15。界面创建与更新应在 UIKit 主线程进行。每个控件持有自己的配置，可在同一 Scene 混用外观。宿主链接 `BoneUIKit` 产品，在 Swift 文件中写 `import BoneUIKit` 即可访问五个组件、公开扩展及 UIKit 类型。

## Shell 和 Table

`BoneViewController` 通过 `configureScreen(_:)` 声明导航、栏位和页面，通过 `buildContent(in:)` 安装一次内容。`BoneNavigationController`、`BoneTabBarController(tabs:)`、`BoneSplitViewController` 管理各自的容器。`registerPrimaryScrollView(_:)` 使用当前真实栏位和安全区协调底部避让。iOS 16 起，`NavigationAction.menuProvider` 可返回一个 `UIMenu`。更早的系统调用 `handler`。

`BoneTableView` 和 `BoneCollectionView` 延续 UIKit 各自的 dataSource / delegate。宿主通过 `onLoad` 安排任务，使用 `finishLoading` 提交匹配请求的数据，保留原生列表复用。`hidesTopScrollEdgeEffect`、`hidesBottomScrollEdgeEffect` 分别控制 iOS 26 起的边缘效果，缺省均沿用系统值。

参见 [Shell 完整公开字段](https://github.com/taokoplay/BoneShellKit/blob/74f57bb85c88c8f52ceac32374278ca86d2741b5/Documentation/API-Reference.md)、[导航动作与返回](https://github.com/taokoplay/BoneShellKit/blob/74f57bb85c88c8f52ceac32374278ca86d2741b5/Documentation/Navigation-Actions.md) 和 [Table 公开字段](https://github.com/taokoplay/BoneTableKit/blob/a972cc14db9099747e41a0393dfbef962a4e457b/Documentation/API-Reference.md)。

## Tabs

`BoneTabsView(titles:)` 适合固定的本地标题。动态集合使用 `BoneTabsView.Item(id:title:attributedTitle:selectedAttributedTitle:image:accessibilityLabel:)` 和 `items`。数据更新时保留稳定 ID，程序恢复选择使用 `select(id:animated:)` 或 `select(index:animated:)`。`selectedID`、`selectedIndex` 用于读取状态，`onSelectionChanged` 只响应用户改变选择。

`style` 可取 `.segmented`、`.underline`、`.scrollingUnderline`、`.capsule`。`appearance` 可调字体、前景色、选中背景、线宽和圆角。`itemSpacing` 控制项间距，胶囊的 `edgeSpacing` 为 nil 时沿用项间距。

## Slider

`BoneSlider(frame:mode:defaultValue:)` 提供 `.slide`、`.stepper`、`.toggle`。`setRange(minimum:maximum:)` 可一次更新边界。`stepValue` 控制步长，`setValue(_:animated:)` 静默同步值，`currentValue` 供读取。`bufferProgress` 和 `setMarkerRatios(_:)` 接收归一化位置，`valueFormatter`、`showsValue`、`appearance` 可按实例定制。`isHapticFeedbackEnabled` 默认关闭。

通过 `.valueChanged` 监听用户变化。仅在需要编辑边界时实现 `BoneSliderDelegate` 的开始、更新、结束、取消、切换或重置方法。实例的 `reset(animated:)` 可用于程序恢复。宿主主导业务提交，可选择只在结束反馈中保存设置。

## ZoomImage

`BoneZoom.present(image:from:sourceGeometry:sourceView:containerView:configuration:onLongPress:)` 返回本次预览会话。提供 `sourceView` 即可从缩略图展开。自绘文本中的插图可通过 `boneZoomSourceGeometry(for:in:)` 在对应容器坐标系中投影完整区和可见区。`configuration` 提供最大倍数、动画时长、关闭距离、背景颜色及实例级减少动态效果设置。

`replacePreviewImage(_:)` 接受宿主已完成解码的图片，保留缩放和滚动位置。`dismiss()` 归还来源视图，可用于宿主结束预览。`onLongPress` 接收当前图片、presenter、containerView 和位于容器内的 anchorRect。组合 Demo 用这些字段显示图片尺寸菜单。相册操作或高清图加载可由宿主自行实现。
