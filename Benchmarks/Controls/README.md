# UIKit 控件 Release 性能对照

该探针把 ParsingBook 原控件与 `BoneUIKit` 产品装入同一个 UIKit 应用，使用统一入口调用 Tabs、Slider 和 ZoomImage。每项负载在同一目标上分别启动原版与提取版，共十次启动。每个进程只跑一种实现的一项负载，先完整预热一轮，再连续记录五轮。`rounds/` 保留含预热的 60 份原始数据，统计表排除第 0 轮。

## 运行

需要 Xcode、XcodeGen、Python 3.9 以上，以及两份本地源码。`BOOK_ROOT` 指向含 `ParsingBook/Custom` 的仓库，`KIT_ROOT` 指向含 `Package.swift` 的 BoneUIKit 根目录。为工作区和结果目录各指定一个尚不存在的路径，二者均放在源码仓库之外。

```sh
python3 run.py --mode device --device "$DEVICE_ID" \
  --book "$BOOK_ROOT" --kit "$KIT_ROOT" \
  --work "$PRIVATE_BUILD_DIR" --output "$RESULT_DIR" --trace
```

真机须已配对、启用开发者模式、解锁并能让探针保持前台。脚本选择已安装且覆盖该设备与探针包名的开发描述文件及匹配私钥，验证 Release 签名。运行期间保持两端相同的动态效果、显示和电源设置。脚本拒绝覆盖已安装的同包名应用，结束时只卸载本次安装的探针并验证移除。

若真机需要密码，保留阻塞原因。在已启动的模拟器上执行相同负载并使用新的目录。

```sh
python3 run.py --mode simulator --device "$SIMULATOR_ID" \
  --book "$BOOK_ROOT" --kit "$KIT_ROOT" \
  --work "$SIM_BUILD_DIR" --output "$SIM_RESULT_DIR" --trace
python3 summarize.py "$SIM_RESULT_DIR"
```

`--trace` 在主比较完成后，使用本机的 `Animation Hitches` 模板单独采集探针。省略时仍会保存主线程耗时、显示回调间隔和内存。`--work` 包含本机路径、设备与签名信息和 Instruments 原始 trace，应留在本机。可归档 `--output`。

## 实际负载

| 负载 | 每轮操作 | 在代码中核对的效果 |
|---|---|---|
| Tabs | 在 340 × 44 pt 以内的可见栏中加载 50 个标题。按固定跨距执行 1,000 次无动画选择，覆盖所有索引 | ParsingBook 的 `BonePageView` 使用 `.button`，`BoneTabsView` 使用 `.capsule`。每批结束时核对原版真实选中按钮或提取版的选中索引 |
| Slider | `.slide`、`.stepper` 和 `.toggle` 各执行 1,000 次程序设值。数值范围同为 1…20、步长 1，开关在 0/1 间交替 | 数值模式显示文字，使用实现自身的格式化及布局。每批核对 `currentValue`。开关两端均保留内置动画，关闭触感 |
| Zoom | 20 次完整的裁剪缩略图展示 → 高清替换 → 2× → 1× → 关闭 | 400 × 300 缩略图与预先在后台填充的 4000 × 3000 RGB 位图。核对预览挂载、来源隐藏、实际 UIImageView 收到同一张高清位图、滚动视图的缩放倍率与关闭后的来源还原 |

Tabs 和 Slider 每次显示回调最多提交七次更新。每个调用都执行真实 setter 和 `layoutIfNeeded()`。这个奇数批量使开关在相邻提交帧间改变显示状态。Zoom 保留真实转场，通过已挂载预览中的 `UIScrollView.setZoomScale` 走控件的缩放委托路径。位图创建、等待动画、状态检查和写结果均在主线程计时区外。每轮开始前另执行 50 次短预热更新，Zoom 执行一个完整预热周期。

## 指标与判定

- **主线程 P95（µs）**。按单次同步 API 与即时布局的单调墙钟耗时计算最近秩 P95，再取五轮中位数。Zoom 单独给出展示、替换、放大、还原、关闭五个阶段。等待呈现的时间体现在显示观测区间内。
- **内存（MiB）**。`sampled_peak_MiB` 取各轮起止和每个显示回调读取的 `TASK_VM_INFO.phys_footprint` 最大值，然后汇总五轮中位数。`process_peak_MiB` 取同一负载进程的 `ledger_phys_footprint_peak` 最高值，包含启动、准备图片和预热。两者均含应用本身的占用，短时分配可能落在轮内采样点之间。
- **卡顿**。`CA_hitches` 来源是 Instruments 的 Apple hitch summary，按前台探针 `MeasuredWorkload` 区间计数。采集器同时要求存在该进程的活动 Core Animation 提交。模板缺失、目标拒绝录制或无法确认有效数据时，`instruments.json` 记为 `unavailable`。`display_gaps` 始终单列，表示 `CADisplayLink` 两次回调时间戳相距超过上一帧预期周期 1.5 倍的次数，反映主线程/调度延迟。显示回调间隔无法替代渲染器报告的 hitch 数。
- **10% 门槛**。比较提取版与原版的汇总值，严格超过 +10% 即标记。同时列出五个同序轮次中超线的次数。计数汇总五轮之和，基线为零而提取版为正时标记 `from zero`。系统级内存高水位为每端一个进程读数。

两端按负载相邻执行。Tabs、Stepper、Zoom 先原版，Slide、Toggle 先提取版。一次进程内连续五轮能够保留已热缓存，也使负载内先后顺序成为结果的一个限制。模拟器还共享宿主机的 CPU、内存带宽及显示调度。物理设备与模拟器应分别解读。

## 源码与证据

`build.py` 把 ParsingBook 原版文件及原始加减图标复制进临时工程。原版使用自身的 `BonePageView`、`BonePageButton`、`BoneSlider`、`HapticManager`、`BoneZoom`、视图坐标工具和颜色实现。`LegacyEnvironment.swift` 只提供独立构建所需的宿主入口，包括文字测量、跟随系统的主题状态、固定边界下的 `pin.all()` 及 Release 日志。未纳入负载的会员、菜单和照片操作一旦进入即失败。提取版链接来自同一份源码副本的真实 SwiftPM 产品与资源。

- `environment.json` 记录编译配置、机型、运行时和输入文件 SHA-256，可识别未提交的源码变更。
- `rounds/` 包含逐次主线程纳秒采样、逐显示回调间隔及预期周期、内存读数、前台及热状态、操作计数和图像尺寸。
- `per-round.csv` 包含全部原始轮次的统计，`comparison.csv` 和 `comparison.md` 给出五轮对照、比例和门槛标记。仅当数据集完整并通过校验时才生成对照表。
