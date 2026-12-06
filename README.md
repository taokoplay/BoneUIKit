# BoneUIKit

在 App target 链接 `BoneUIKit`，业务 Swift 文件统一写 `import BoneUIKit`，即可使用 Shell、Table、Tabs、Slider、ZoomImage 和原生 UIKit 类型。适用于 iOS / iPadOS 15 及以上。当前构建基线为 Xcode 27.1，包使用 Swift tools 5.9、Swift 5 语言模式。

源码和测试目录按职责命名为 `Shell`、`Table`、`Tabs`、`Slider`、`ZoomImage`。例如，页内标签的实现位于 `Sources/Tabs`，对应测试位于 `Tests/Tabs`。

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

组件默认采用 UIKit 语义色，样式按实例设置。书架把 `BoneTableView` 通过 `registerPrimaryScrollView(_:)` 注册到 Shell。导航菜单可接收任意 `UIMenu`。需要独立窗口、菜单或 Sheet 的 App 自行添加 `BonePopoverKit`。Demo 将该包锁定到 `0.6.1`。

## 运行与验证

打开 [组合 Demo 工程](Examples/BoneUIKitDemo/BoneUIKitDemo.xcodeproj/project.pbxproj) 所在的 `.xcodeproj`，运行 `BoneUIKitDemo` scheme。书架右上角可倒序排列，阅读设置可以切换页签风格并调整字号。点书名可以从裁剪缩略图打开完整封面。XcodeGen 工程定义和重新生成命令如下。

```sh
xcodegen generate --spec Examples/BoneUIKitDemo/project.yml --project Examples/BoneUIKitDemo
python3 Scripts/verify-products.py
xcodebuild test -project Examples/BoneUIKitDemo/BoneUIKitDemo.xcodeproj -scheme BoneUIKitDemo -destination "platform=iOS Simulator,id=$SIMULATOR_ID" -parallel-testing-enabled NO
```

消费验证为每个 library 编译并链接独立动态库，同时检查 Xcode 的实际依赖图。UIKit 行为、Demo 和手势验证使用 iOS 测试宿主。可查看 [公开接口](Documentation/API-Reference.md)、[旧项目迁移与回退](Documentation/Migration.md)、[验证记录](Documentation/Validation.md) 和 [变更记录](CHANGELOG.md)。
