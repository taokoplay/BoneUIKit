# 现有 App 的迁移

## 同一 App 内只保留一个模块来源

NiceBook 的等价基线是 Shell `0.15.1`、Table `0.1.0`、Popover `0.6.1`。将原来的 Shell、Table 两条 package 引用同时改为本地包，App target 选择 `BoneUIKit` 产品。把业务 Swift 文件里对五个组件的导入合并为一行 `import BoneUIKit`。原来的五个单组件产品仍可供既有工程按原方式链接。保留独立的 `BonePopoverKit` 产品及版本锁。若其他 Swift Package 还间接依赖旧 Shell 或 Table，应先统一依赖图中的来源。

| 模块 | 初始源码 | 后续导入 |
|---|---|---|
| Shell | `a9e62c56705039b31ddb20019584c241182219d1` | `0c09a7d6e1d136cc6ee8157a012df1598d4000df` 的独立圆钮原生按压，`74f57bb85c88c8f52ceac32374278ca86d2741b5` 的经典返回栏修复 |
| Table | `ac2d4f193b66080ab3e267bf31ca1635e0a6f4c1` | `a972cc14db9099747e41a0393dfbef962a4e457b` 的列表上下边缘效果 |
| Popover（独立 Demo 依赖） | `b5e94d698a652d34771f796479d0d1b6b8d61b85` | Git 标签 `v0.6.1` |

打开修复后的组合 Demo 可以在实际导航栏里使用 `BoneMenuView.makeNavigationMenu`。旧系统通过 Shell 的 `handler` 打开阅读设置。列表只注册自身为主滚动视图，避免宿主额外写入固定 TabBar 高度。

## 导航按钮迁移

| 旧入口 | 新入口 |
|---|---|
| `symbol: "plus"` | `icon: .systemSymbol("plus")`；资源和图片用 `.asset`、`.image`。 |
| `navButton: .init(normal: ...)` | `style: .init(...)`；普通图标放在动作的 `icon`，标题仍作为无障碍名称及缺图回退。 |
| `.inherited`、`.fitting` | 新样式默认 `.automatic`。要求正圆用 `.circle`；需要旧的内容拟合规则时暂留 `.fitting`。 |
| `.preferred(CGSize(...))` | `.custom(width:height:)` 按比例缩小，不再补高。旧 `.preferred` 保留原有补齐行为。 |
| `effect: .material(.systemGlass)` | `material: .systemGlass`；不画独立背景用 `material: nil`。 |
| `vertical:`、`iPhoneDuo:` | `sidebarStyle:`，只传差异字段。旧组合接口也接受 `sidebar:`。 |
| `menuProvider:` 与 `handler:` | 独立菜单使用 `NavigationAction.menu(..., fallback: ...) { ... }`；点击动作继续用普通初始化器。 |

**按钮组**：请把过去放在首个动作上的 `priority`、`visibility` 移至 `NavigationButtonGroup`。即使组里只有一项，组也按自己的策略布局。旧动作初始化器仍可用；对 `ShellNavButton.Size` 做穷举匹配的代码要补齐新增分支。示例见[导航按钮](API-Reference.md#导航按钮)。

## v0.2.0 栏位 API 迁移

`ShellBarPresentation` 和共享的 `barPresentation` 已删除。导航栏、标签栏现在必须分别配置：

| 旧写法 | 新写法 |
|---|---|
| `screen.barPresentation = .classic` | `screen.navigationBarPresentation = .classic` 或 `screen.tabBarPresentation = .classic` |
| `navigation.barPresentation = .system` | `navigation.navigationBarPresentation = .system` |
| `tabs.barPresentation = .capsule` | `tabs.tabBarPresentation = .capsule` |
| `page.resolvedBarPresentation` | `page.resolvedNavigationBarPresentation` 或 `page.resolvedTabBarPresentation` |

枚举也分别命名：导航栏使用 `ShellNavigationBarPresentation`，值为 `.automatic`、`.classic`、`.system`；标签栏使用 `ShellTabBarPresentation`，额外提供 `.capsule`。导航栏没有胶囊模式。

页面同时包含导航栈和标签栏时，可以独立设置：

```swift
screen.navigationBarPresentation = .classic
screen.tabBarPresentation = .capsule
```

如果页面不设置对应字段，导航栏继承 `BoneNavigationController.navigationBarPresentation`，标签栏继承 `BoneTabBarController.tabBarPresentation`。更新所有调用点后，重新编译宿主和 Shell 测试目标。

## ParsingBook 的三个入口

| 旧调用 | 新调用与宿主职责 |
|---|---|
| `BonePageView(frame:styleType:)`、`titleArray`、`readData()` | `BoneTabsView(titles:)` 或有稳定 ID 的条目。`.system`、`.line`、`.slide`、`.button` 分别对应 `.segmented`、`.underline`、`.scrollingUnderline`、`.capsule`。以图标或富文本传入原会员标记。 |
| `setSelectIndex(index:isAnimation:)`、`selectAction` / 代理 | `select(index:animated:)` 恢复页面状态，`onSelectionChanged` 处理用户选择。筛选、重新加载和翻页由宿主绑定。胶囊支持独立的首尾间距。 |
| `BoneSlider`、`setValue` 和拖动代理 | 旧控件与 SDK 同名时，在试点页使用 `BoneUIKit.BoneSlider`。以 `setValue(_:animated:)` 恢复进度，通过 `.valueChanged` 处理实时值，按需处理编辑结束和取消。原 `.pedometer` 对应 `.stepper`，`.switch` 对应 `.toggle`。 |
| `BoneZoom.present`、`replacePreviewImage` | 使用 `BoneUIKit.BoneZoom.present(image:from:sourceView:)` 或传来源几何。宿主在后台准备高清图，弱持有预览实例，完成后在主线程调用 `replacePreviewImage(_:)`。保存、相册权限和业务菜单由宿主处理。 |

原 App 与 SDK 同时保留名字相同的 `UIView.boneZoomSourceGeometry(for:in:)` 扩展时，调用处用显式的结果类型消除重载歧义。新控件的类型可写为 `BoneUIKit.BoneZoomSourceGeometry`，旧页面仍可使用宿主原有类型。

逐个替换入口时，保持原有 model、网络、加载状态与业务回调。将更新后的 package 引用和试点页面作为同一项可回退改动。回退时恢复原 project、`Package.resolved` 和试点调用，再用原锁文件解析依赖。已运行的验证副本与命令见 [验证记录](Validation.md)。
