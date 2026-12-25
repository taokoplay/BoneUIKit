# 变更记录

## v0.4.0 · 2026-12-25

### Slider
- `BoneSlider.Appearance` 新增 `inlineFillGripColor` 与 `inlineFillProgressInset`：动感样式可单独指定握把颜色，并让已完成填充相对轨道四周内缩、圆角同步收缩；默认行为保持不变。
- 缓冲进度层沿用已完成填充的圆角：动感样式与填充同样内缩，内嵌式跟随进度胶囊的圆弧。

## v0.3.0 · 2026-12-21

### 导航按钮
- `NavigationAction` 新增 `style` 和 `sidebarStyle`，图标统一用 `icon` 指定。侧栏可按字段覆盖横栏样式，显式传 `material: nil` 可关闭独立背景。
- `NavigationButtonStyle.Size` 提供 `.automatic`、`.circle` 和 `.custom(width:height:)`。正圆跟随栏位厚度，自定义外框在空间不足时等比缩小，`iconSize` 默认使用图标自身尺寸。
- 新增 `NavigationAction.menu`，区分系统菜单与普通点击动作，并提供旧系统回退回调。
- 按钮组由 `NavigationButtonGroup` 统一控制背景、侧栏策略及溢出。原先配置在首个成员上的 `priority` 和 `visibility` 需移到组上。
- 保留旧调用入口。穷举 `ShellNavButton.Size` 的代码需补齐新增分支，详见[导航按钮迁移](Documentation/Migration.md#导航按钮迁移)。

## v0.2.1 · 2026-12-20

### 修复
- 修复原生导航栏临时隐藏后，经典导航栏的标题、返回键和操作按钮可能持续消失的问题。所属窗口或场景重新激活时同步栏位布局。
- 主动隐藏经典导航栏时同步隐藏背景，只撤销 SDK 添加的顶部安全区，保留宿主设置的间距。
- 修复状态栏切换后，固定在顶部的全宽经典导航栏可能与状态栏重叠的问题。

## v0.2.0 · 2026-12-18
### 变更
- 破坏性 API 变更：导航栏和标签栏不再共用栏位呈现枚举。新增 `ShellNavigationBarPresentation`（`automatic`、`classic`、`system`）与 `ShellTabBarPresentation`（`automatic`、`classic`、`capsule`、`system`）。
- 页面配置拆分为 `ScreenConfiguration.navigationBarPresentation` 和 `ScreenConfiguration.tabBarPresentation`；容器配置拆分为 `BoneNavigationController.navigationBarPresentation` 与 `BoneTabBarController.tabBarPresentation`。
- 导航栏不再接受胶囊模式；`.capsule` 仅属于标签栏。导航标题居中使用 `ShellNavigationTitleAlignment.center`，在原生、经典、实色和玻璃材质下保持一致。
- 经典导航栏同步玻璃/磨砂背景着色，独立栏位配置和 Demo 参数说明同步更新。
- 定向 Shell 回归测试 59 项执行、58 项通过、1 项按系统能力跳过；核心库与 Demo 的 iOS Simulator 构建通过。
## v0.1.1

- iOS 26 以下的胶囊标签栏使用系统薄磨砂和细描边，并让独立背景沿胶囊圆角裁剪。
- 胶囊宽度随标签数量、可见标题和可用空间调整。有侧边附件时，胶囊与附件整组居中。

## v0.1.0

- Shell 提供统一的导航标题前缘对齐和分隔线设置，旧系统使用经典导航栏，iOS 26 起沿用系统布局。
- iOS 26 以下的胶囊标签栏在切换时滑动选中提示，连续点按可改变目标，并响应系统「减弱动态效果」。
- 抽出独立的 `BoneSwitch` 控件，提供布尔状态、外观和 `.valueChanged`。旧 `BoneSlider(mode: .toggle)` 转接到同一实现。Demo 分别展示 Slider 和 Switch。
- 修复系统标签栏刷新时清除宿主附件的问题。旧系统上，宿主可在显示附件期间更换标签栏代理，附件点击仍执行一次，普通标签及其他代理回调交给当前宿主。
- 浮动标签栏临时隐藏列表底部渐隐，切回经典栏或更换主列表时，按各列表最新的 `hidesBottomScrollEdgeEffect` 恢复显示。
- 缓存清理取消的背景主图和海报可通过再次 `apply` 同一配置重试。常规布局继续复用同尺寸、同外观的请求。

- 图片预览在 1× 时直接居中适配，放大后改变窗口尺寸会恢复原视野焦点。关闭按钮跟随安全区和布局方向定位。
- 页签依据布局和目标位置更新指示器与滚动视口。开关模式按值直接移动滑块和填充层，并同步辅助功能读数。
- 经典和兼容导航按实际返回键和按钮宽度分配空间，溢出时一次预留「更多」。原生与经典栏按首次声明的动作 ID 生成有序模块，独立的取消、确认动作依据角色归位。减少透明度时，栏位会清除系统残留的玻璃效果。

- 新增统一 Swift 模块 `BoneUIKit`。App 链接同名产品即可用一行 `import BoneUIKit` 访问组件和 UIKit 扩展。
- 源码和测试目录采用组件短名，SwiftPM 清单映射到各自的公开模块。

- 建立 iOS 15+ Swift Package，提供 Shell、Table、Tabs、Slider、ZoomImage 五个单选 library 及聚合产品 BoneUIKit。
- 基于 NiceBook 的锁定版本导入 Shell 与 Table。同步圆钮按压、经典导航返回、列表边缘效果及对应测试。每个来源提交记录在 [迁移说明](Documentation/Migration.md)。
- 提供稳定 ID 页内标签、数值及进度控件和基于显式宿主的缩放预览。弹层由组合 Demo 引用独立的 BonePopoverKit。
- 增加产品级消费验证、窗口组合 Demo 和宿主迁移说明。
