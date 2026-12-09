# 验证记录

## 标签栏附件、列表渐隐与背景取消重试

同一份消费探针在 iOS 18.6、26.0 模拟器的 `UIWindowScene` 中读取修复前后的行为。两次构建之间仅替换消费包。[探针读数](Verification/ownership-fixes.json)

| 场景 | 修复前 | 修复后 |
|---|---|---|
| iOS 26，SDK 附件数为 0 时刷新样式 | 宿主附件被清除 | 保留同一个 `UITabAccessory` |
| iOS 18，SDK 显示附件期间查询宿主方向回调 | 可响应变为不可响应 | 可响应，返回当前宿主的方向设置 |
| iOS 18，两次选择附件，中间更换宿主代理 | SDK 只执行第一次，第二次传给新代理 | SDK 各执行一次，两次均阻止页面切换 |
| iOS 26，浮动期间将隐藏偏好改为 `true`，再回到经典栏 | 实际值回到 `false` | 实际值为 `true` |
| iOS 18 和 26，清缓存后再次应用同一图片配置 | 请求数停在 1，状态为 `failed` | 请求数增至 2，状态到达 `ready` |

iOS 18.6 的独立 XCUITest 实际点按系统栏。更换代理后再点附件，SDK 动作累计两次，首页保持选中。随后点普通标签，新代理收到一次选择并成功阻止切换。iOS 26 的宿主测试覆盖原附件归还、替换、清空、两个列表偏好双向切换与交接。背景测试覆盖主图和海报分开及合并加载、普通布局去重、显式重试和迟到回调。

| 模拟器 | Demo 范围 | 通过 | 失败 | 按系统条件跳过 |
|---|---|---:|---:|---:|
| iOS 26.0 / iPhone 17 Pro | 全量 | 263 | 0 | 13 |
| iOS 18.6 / iPhone 16 Pro | 定向 | 60 | 0 | 9 |

`python3 Scripts/verify-products.py` 实际编译并链接 6 个独立消费者。Shell 与 Table 分别使用包内的 `BoneScrollSupport`，两者也可单独链接。[产品构建图](Verification/products.json)

iOS 18.6 的胶囊栏安全区旧用例在修前快照同样测得 65 pt，原断言固定为 64 pt。回归现按字体决定的实际栏高加 8 pt 检查占用空间，同时校验栏的最小高度。

## 与 `a88c794` 的交互对照

两个版本编入同一个 Release `-O` 程序，在 iPhone 18 Pro Max / iOS 27.0 模拟器的同一前台窗口交替执行。每侧预热后，五轮测量共打开并关闭 100 次预览。页签和开关每种负载各更新 5,000 次。下表为每轮同步主线程 P95 的中位数。

| 路径 | 基线 | 优化后 | 优化后较低的轮数 |
|---|---:|---:|---:|
| Zoom 首次布局 | 2.302 ms | 1.182 ms | 4/5 |
| Zoom 同步打开，含调用方布局 | 22.349 ms | 8.359 ms | 5/5 |
| 屏内两项交替选中 | 0.706 ms | 0.550 ms | 5/5 |
| 重选同一可见页签 | 0.046 ms | 0.023 ms | 5/5 |
| 固定宽度的开关动画更新 | 1.435 ms | 1.101 ms | 5/5 |

跨屏选择 50 个页签中的远项，其主线程 P95 为 0.906 → 0.898 ms，五轮中四轮下降。Zoom 第一个可见运动帧的配对 P95 差值中位数为 −0.100 ms，第五轮从 66.704 增至 141.078 ms。完整显示时点的配对差值为 +0.039 ms。可见时延受主机负载与显示调度影响，真机收益仍待前台实测。本轮 iPhone 13 Pro 正式采样前系统要求密码，有效真机配对轮数为 0。[分轮对照](Verification/interaction-optimization-rounds.csv) · [汇总和源码指纹](Verification/interaction-optimization.json)

在 iOS 26.0 的真实导航窗口，12 pt 模块间距在 LTR 与 RTL 均量得 12 pt，组内与独立按钮各触发一次。320 pt 经典栏保留 44 pt 返回和「更多」入口；确认动作可直接点击，溢出菜单中的两项各执行一次。开启减少透明度时，实际效果为空，既有内容保留在不透明底色上。iOS 18.6 的封面、关闭按钮区及底部栏与同设备基线截图逐像素一致。

最终 Demo 在 iOS 26.0 串行执行全套测试，255 项通过、0 失败，10 项因系统版本跳过。iOS 18.6 的定向回归通过 70 项、跳过 10 项，iPhone Duo / iOS 27.1 的定向回归通过 79 项、跳过 1 项，两者均为 0 失败。三套均实际打开书架菜单、切换设置页签、展示并关闭封面。统一模块和五个兼容产品分别从独立消费包编译链接通过。

## 包与消费工程

构建环境为 Xcode 27.1（27A9275）、Swift 5 语言模式、iOS 15 部署目标。等价基线的 Shell、Table 单选及双模块聚合共三种动态库消费者，均在干净消费包中编译链接。随后对五个模块逐项执行同类检查，再验证五模块聚合。六份实际构建图与根清单的声明一致。Demo 在应用层锁定 `BonePopoverKit 0.6.1`。详细依赖见 [产品验证结果](Verification/products.json)。

统一导入入口的独立消费工程只声明 `BoneUIKit` 产品，示例文件仅含 `import BoneUIKit`。示例编译并链接了五个组件、UIKit 类型、模块限定名称和图片扩展。五个兼容产品也分别完成单选编译链接。README 中的统一导入示例在 iOS 15 部署目标通过类型检查，改用该入口的 Demo 在 iOS 26.0 通过 8 项定向测试，0 失败、0 跳过。见 [消费示例](../Scripts/Fixtures/UnifiedConsumer.swift)。

## 初始版本的运行时与交互

- iOS 18.6、iPhone 16 Pro 的定向组通过 41 项，按系统条件跳过 1 项。实际点击了书架菜单、倒序项、阅读设置、胶囊标签和封面预览，并返回来源页面。[测试摘要](Verification/ios18.6-targeted.json) · [界面截图](Verification/showcase-ios18.jpg)
- iOS 26.0、iPhone 17 Pro 的全量 Demo 测试通过 242 项，失败 5 项，按系统条件跳过 10 项。五个失败分别涉及减少透明度的材质、窄栏溢出、模块间距、玻璃组以及强制显示动作。相同五个用例在相同设备上的 Shell `v0.15.1` 原版 Demo 均复现。HTML 背景用例首轮超时，最终全量通过。[全量摘要](Verification/ios26-full.json) · [原版对照](Verification/shell-0.15.1-ios26-comparison.json)
- iOS 27.1、iPhone Duo 默认姿态实测了窗口遮挡、焦点恢复、最后一行可达、深色与辅助字号、RTL、图片预览和导航转场。调整测试窗口选择及等待 UIKit 完成转场的时机后，13 项定向复测全部通过。随后按最终测试宿主重跑完整定向套件，42 项全部通过，含真实 UI 自动化。[转场与窗口摘要](Verification/ios27.1-targeted.json) · [最终定向结果](Verification/ios27.1-acceptance.json)
- Tabs 的 50 个稳定 ID 在预热后选择 1,000 次，新增按钮数和追加测宽次数均为零。Slider 的 1,000 次更新复用格式化器和相同数量的标记视图。Zoom 的 XCTest 使用已解码的 4000 × 3000 图片，经 20 轮展示、拖动、关闭检查释放、迟到回调和缩略图恢复。
- 模拟器矩阵中的辅助字号、深色及 RTL 以实际视图 trait 检查。材质与动效降级覆盖显式设置和系统可用性分支。iOS 15 最低版本的运行、iPad 真实 Split View、Duo 全姿态及真机 VoiceOver 属于后续运行矩阵。

## 宿主验证副本

NiceBook 的原 App scheme 在通用 arm64 iOS Simulator 上构建成功，保留其余 8 个远端 pin 和独立 Popover 0.6.1。ParsingBook 的同类构建也通过，保留其余 28 个 pin。真实试点为 `AICharacterInfoAlbumCell` 的相册页签、`ReadChapterView` 的进度控件、`AIUnlinkedCharacterAssetController` 的高清图预览。两个旧阅读视图增加 `ParsingBook.BoneZoomSourceGeometry` 类型标注，继续使用原来的裁剪几何。试点验证覆盖宿主编译、链接和模块符号。两个原工程、锁文件及试点源码的 SHA-256 在构建前后一致。见 [结果](Verification/host-pilots.json) 和 [重建与回退脚本](../Scripts/HostPilots/README.md)。

统一导入改造后，NiceBook 验证副本链接 `BoneUIKit` 产品并通过 arm64 iOS 模拟器 Debug 构建。ParsingBook 验证副本通过 Xcode 产品引用、Swift 导入与语法、锁定版本检查。上文记录的 ParsingBook 完整构建使用当时的单组件接入方式。

## 初次提取控件的 Release 性能对照

Xcode 27.1 下，同一 iPhone 18 Pro Max / iOS 27.0 模拟器完成五种负载。原版和提取版各有一轮预热、五轮正式采样。五十个计量轮次均处于前台。Tabs 保留 50 个按钮的复用指标与整条选择路径的耗时分别计量。选择更新 P95 从 0.674 增至 1.056 ms，轮内采样内存峰值增加 11.6%。Slider 滑动和步进 P95 分别降低 2.1%、62.5%，开关增加 61.6%。Zoom 的展示、高清替换、放大、关闭四项 P95 超过 10% 复核线，内存峰值变化小于 1%。

复核覆盖原始计时、轮次配对、图片尺寸、发布时资源和实际调用路径。Tabs 的复用计数通过时仍然包含按钮选中态绘制和滚动可见区调整。开关包含控件更新及即时布局。Zoom 的图像准备在计时区之外，手势响应与呈现阶段单独计量。模拟器采样期间主机负载较高。以上数据用于定位需要真机复核的路径。iPhone 13 Pro（iOS 26.5）补测时已通过 Release 构建和签名，设备处于亮屏且无需密码状态。Tabs 预热期间，探针窗口转为 `foregroundInactive`。诊断记录到 123 个非活跃帧，正式有效轮次为 0，已核实探针卸载。真机五轮及渲染卡顿指标需要在探针持续处于前台时采集。

[五轮对照报告](Verification/Performance/Acceptance.md) · [完整指标与轮次](Verification/Performance/comparison.md) · [真机和模拟器复跑工具](../Benchmarks/Controls/README.md)

## 复跑

在新输出目录运行 `bash Scripts/test-matrix.sh <输出目录> <模拟器UDID> ...` 即可生成每设备的日志、xcresult 与 JSON 摘要。独立产品检查用 `python3 Scripts/verify-products.py`。根包与旧仓的源码对应关系见 [迁移说明](Migration.md)。
