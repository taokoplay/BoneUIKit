# 验证记录

## 包与消费工程

构建环境为 Xcode 27.1（27A9275）、Swift 5 语言模式、iOS 15 部署目标。等价基线的 Shell、Table 单选及双模块聚合共三种动态库消费者，均在干净消费包中编译链接。随后对五个模块逐项执行同类检查，再验证五模块聚合。六份实际构建图与根清单的声明一致。Demo 在应用层锁定 `BonePopoverKit 0.6.1`。详细依赖见 [产品验证结果](Verification/products.json)。

统一导入入口的独立消费工程只声明 `BoneUIKit` 产品，示例文件仅含 `import BoneUIKit`。示例编译并链接了五个组件、UIKit 类型、模块限定名称和图片扩展。五个兼容产品也分别完成单选编译链接。README 中的统一导入示例在 iOS 15 部署目标通过类型检查，改用该入口的 Demo 在 iOS 26.0 通过 8 项定向测试，0 失败、0 跳过。见 [消费示例](../Scripts/Fixtures/UnifiedConsumer.swift)。

## 运行时与交互

- iOS 18.6、iPhone 16 Pro 的定向组通过 41 项，按系统条件跳过 1 项。实际点击了书架菜单、倒序项、阅读设置、胶囊标签和封面预览，并返回来源页面。[测试摘要](Verification/ios18.6-targeted.json) · [界面截图](Verification/showcase-ios18.jpg)
- iOS 26.0、iPhone 17 Pro 的全量 Demo 测试通过 242 项，失败 5 项，按系统条件跳过 10 项。五个失败分别涉及减少透明度的材质、窄栏溢出、模块间距、玻璃组以及强制显示动作。相同五个用例在相同设备上的 Shell `v0.15.1` 原版 Demo 均复现。HTML 背景用例首轮超时，最终全量通过。[全量摘要](Verification/ios26-full.json) · [原版对照](Verification/shell-0.15.1-ios26-comparison.json)
- iOS 27.1、iPhone Duo 默认姿态实测了窗口遮挡、焦点恢复、最后一行可达、深色与辅助字号、RTL、图片预览和导航转场。调整测试窗口选择及等待 UIKit 完成转场的时机后，13 项定向复测全部通过。随后按最终测试宿主重跑完整定向套件，42 项全部通过，含真实 UI 自动化。[转场与窗口摘要](Verification/ios27.1-targeted.json) · [最终定向结果](Verification/ios27.1-acceptance.json)
- Tabs 的 50 个稳定 ID 在预热后选择 1,000 次，新增按钮数和追加测宽次数均为零。Slider 的 1,000 次更新复用格式化器和相同数量的标记视图。Zoom 的 XCTest 使用已解码的 4000 × 3000 图片，经 20 轮展示、拖动、关闭检查释放、迟到回调和缩略图恢复。
- 模拟器矩阵中的辅助字号、深色及 RTL 以实际视图 trait 检查。材质与动效降级覆盖显式设置和系统可用性分支。iOS 15 最低版本的运行、iPad 真实 Split View、Duo 全姿态及真机 VoiceOver 属于后续运行矩阵。

## 宿主验证副本

NiceBook 的原 App scheme 在通用 arm64 iOS Simulator 上构建成功，保留其余 8 个远端 pin 和独立 Popover 0.6.1。ParsingBook 的同类构建也通过，保留其余 28 个 pin。真实试点为 `AICharacterInfoAlbumCell` 的相册页签、`ReadChapterView` 的进度控件、`AIUnlinkedCharacterAssetController` 的高清图预览。两个旧阅读视图增加 `ParsingBook.BoneZoomSourceGeometry` 类型标注，继续使用原来的裁剪几何。试点验证覆盖宿主编译、链接和模块符号。两个原工程、锁文件及试点源码的 SHA-256 在构建前后一致。见 [结果](Verification/host-pilots.json) 和 [重建与回退脚本](../Scripts/HostPilots/README.md)。

统一导入改造后，NiceBook 验证副本链接 `BoneUIKit` 产品并通过 arm64 iOS 模拟器 Debug 构建。ParsingBook 验证副本通过 Xcode 产品引用、Swift 导入与语法、锁定版本检查。上文记录的 ParsingBook 完整构建使用当时的单组件接入方式。

## Release 性能对照

Xcode 27.1 下，同一 iPhone 18 Pro Max / iOS 27.0 模拟器完成五种负载。原版和提取版各有一轮预热、五轮正式采样。五十个计量轮次均处于前台。Tabs 保留 50 个按钮的复用指标与整条选择路径的耗时分别计量。选择更新 P95 从 0.674 增至 1.056 ms，轮内采样内存峰值增加 11.6%。Slider 滑动和步进 P95 分别降低 2.1%、62.5%，开关增加 61.6%。Zoom 的展示、高清替换、放大、关闭四项 P95 超过 10% 复核线，内存峰值变化小于 1%。

复核覆盖原始计时、轮次配对、图片尺寸、发布时资源和实际调用路径。Tabs 的复用计数通过时仍然包含按钮选中态绘制和滚动可见区调整。开关包含控件更新及即时布局。Zoom 的图像准备在计时区之外，手势响应与呈现阶段单独计量。模拟器采样期间主机负载较高。以上数据用于定位需要真机复核的路径。iPhone 13 Pro（iOS 26.5）补测时已通过 Release 构建和签名，设备处于亮屏且无需密码状态。Tabs 预热期间，探针窗口转为 `foregroundInactive`。诊断记录到 123 个非活跃帧，正式有效轮次为 0，已核实探针卸载。真机五轮及渲染卡顿指标需要在探针持续处于前台时采集。

[五轮对照报告](Verification/Performance/Acceptance.md) · [完整指标与轮次](Verification/Performance/comparison.md) · [真机和模拟器复跑工具](../Benchmarks/Controls/README.md)

## 复跑

在新输出目录运行 `bash Scripts/test-matrix.sh <输出目录> <模拟器UDID> ...` 即可生成每设备的日志、xcresult 与 JSON 摘要。独立产品检查用 `python3 Scripts/verify-products.py`。根包与旧仓的源码对应关系见 [迁移说明](Migration.md)。
