# 在验证副本中复现宿主试点

这组脚本在 macOS 上复制当前工作树的原生源码、工程、资源和所需本地包。两个 App 副本各链接一次本地 `BoneUIKit` 产品，使用 SDK 的 Swift 文件只需 `import BoneUIKit`，也可直接使用 UIKit 类型。首次复制请使用一个全新的输出目录，保留两个宿主各自的 `Package.resolved` 和与其版本对应的 Xcode `SourcePackages` 缓存作为输入。

## 准备

将此目录的 Python 文件放在一起，使用支持当前宿主工程的 Xcode 和 Python 3。以下命令在该目录运行。`NICE` 指向包含 `NiceBook-iOS.xcodeproj` 的目录，`PARSING` 指向包含 `ParsingBook.xcodeproj` 的目录。还需保留 ParsingBook 工程原有的 `Frameworks/` 本地包和相邻的 `../ParsingBookLib/PromiseKit`。

```bash
# 将下面五个路径替换为本机实际位置
NICE=/path/to/NiceBook/NiceBook-iOS
PARSING=/path/to/ParsingBook
SDK=/path/to/BoneUIKit
NICE_CACHE=/path/to/NiceBook-derived-data/SourcePackages
PARSING_CACHE=/path/to/ParsingBook-derived-data/SourcePackages

PILOT_PARENT=$(mktemp -d "${TMPDIR:-/tmp}/bone-host-pilots.XXXXXX")
PILOT_RUN="$PILOT_PARENT/run"
python3 -B prepare.py --nice "$NICE" --parsing "$PARSING" --sdk "$SDK" \
  --nice-cache "$NICE_CACHE" --parsing-cache "$PARSING_CACHE" --out "$PILOT_RUN"
python3 -B migrate.py "$PILOT_RUN"
python3 -B verify.py "$PILOT_RUN"
```

`prepare.py` 校验可用空间和输出目录，优先使用 APFS 写时复制。仅收集原生工程所用的工作树，包括未提交和未跟踪的原生文件。每个宿主的 `SourcePackages` 独立存放，Git checkout 的本地 origin 和 alternates 重新指向副本。脚本逐一确认远端 pin 的 commit 对象，可以用 `--extra-repositories /path/to/repositories` 指定其他 SwiftPM 本地仓库缓存。默认补充来源为 `~/Library/Caches/org.swift.swiftpm/repositories`。缺少 commit 时脚本会给出缺失的包和 revision。

## 验证内容

| 宿主位置 | 接线及业务行为 |
| --- | --- |
| NiceBook 主 target | 将原 Shell 和 Table 产品合并为一个 `BoneUIKit`。使用两者的文件只保留一行 `import BoneUIKit`。`BonePopoverKit` 仍单独导入并链接远端 exact 0.6.1，其他包保留原 pin。 |
| ParsingBook 角色详情的「定妆照 / 其他照片」 | `AICharacterInfoAlbumCell` 通过 `BoneUIKit.BoneTabsView` 初始化选中第一项，用户切换时调用原 `onPageSelect`，由 `AICharacterInfoController` 更新相册页。 |
| ParsingBook 底部阅读进度 | `ReadChapterView` 使用 `BoneUIKit.BoneSlider` 和 `BoneUIKit.BoneSliderDelegate`，静默还原当前章节或页码。`.valueChanged` 刷新提示，通过滑动结束代理在一次交互结束时提交阅读位置。 |
| ParsingBook 待归档图片网格 | `AIUnlinkedCharacterAssetController` 点击实际资产时向本页显式呈现 `BoneUIKit.BoneZoom`，传入原 `UIImageView` 测量来源位置。原图交给已有服务异步解码，在主线程替换预览。加载失败时关闭并显示原有错误提示。 |

`migrate.py` 同时处理两个副本中原已接入 SDK 的源码和测试，保留条件导入的作用域。宿主旧版与 SDK 都提供 `UIView.boneZoomSourceGeometry(for:in:)`。阅读器继续使用自己的预览，`BookPageController` 和 `ReadChunkScrollController` 的两处可选绑定各增加 `: ParsingBook.BoneZoomSourceGeometry`，以选择宿主几何实现。

## 构建与结果

`verify.py` 会核对产品链接、保留的锁定版本及 Swift 文件指纹，并解析迁移后的 Swift 源码。需要构建时，以下两个命令分别构建原始 App scheme 的 arm64 通用 iOS Simulator Debug 产物。构建阶段使用离线 Git、本地包缓存和锁定版本，并记录统一入口及五个实现模块的源码指纹。

```bash
python3 -B build.py "$PILOT_RUN" NiceBook-iOS --list
python3 -B build.py "$PILOT_RUN" ParsingBook
python3 -B verify.py "$PILOT_RUN"
```

`hosts/` 是验证副本。`DerivedData/<宿主>/` 存放编译结果，`evidence/<宿主>-attempt-*/` 保存确切命令、构建日志、`Build.xcresult` 和 `result.json`。`evidence/static.json` 记录两个 App 的链接产品、统一导入文件数、pin 数量、原始文件指纹对比和副本变更路径。`evidence/*-expected-pins.json` 可核对每个包的版本及 revision。工程差异保存在 `evidence/*-project.diff`，Swift 文件的差异和输出指纹分别保存在 `evidence/*-sites.diff`、`evidence/*-swift.json`。

脚本验证源码快照和对原工程试点文件的保护。如果其他进程在试点期间改动宿主，`otherOriginalFileChangesSinceCopy` 和 Git 状态前后文件保留相应记录。保留整个输出目录即可检查当次构建所用的确切输入。回滚时丢弃本次创建的 `PILOT_PARENT` 即可，原工作树无需应用反向补丁。
