# 变更记录

## 开发中

- 新增统一 Swift 模块 `BoneUIKit`。App 链接同名产品即可用一行 `import BoneUIKit` 访问五个组件和 UIKit 扩展。
- 源码和测试目录采用组件短名，SwiftPM 清单映射到各自的公开模块。

- 建立 iOS 15+ Swift Package，提供 Shell、Table、Tabs、Slider、ZoomImage 五个单选 library 及聚合产品 BoneUIKit。
- 基于 NiceBook 的锁定版本导入 Shell 与 Table。同步圆钮按压、经典导航返回、列表边缘效果及对应测试。每个来源提交记录在 [迁移说明](Documentation/Migration.md)。
- 提供稳定 ID 页内标签、数值及进度控件和基于显式宿主的缩放预览。弹层由组合 Demo 引用独立的 BonePopoverKit。
- 增加产品级消费验证、窗口组合 Demo 和宿主迁移说明。
