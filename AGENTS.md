# PicaComic — AI 协作约定

## 项目架构
- Flutter 多漫画源阅读器（picacg / e-hentai / jmcomic / hitomi / nhentai 等），源码在 `lib/`（278 个 Dart 文件）。
- 平台目录：`windows/`、`android/`、`ios/`、`macos/`、`linux/`、`web/`。
- 版本与资源：`pubspec.yaml`；应用内版本常量：`lib/foundation/def.dart`、`lib/request/config/api_endpoints.dart`。
- 更新源：`lib/network/update.dart` 指向 `https://github.com/Godwin9527/PicaComic` 与 `https://api.github.com/repos/Godwin9527/PicaComic/releases`。
- CI/Release：`.github/workflows/build-release.yml`（`workflow_dispatch` 或 `push tags v*` 触发，构建 Windows + Android 并发布 Release）。

## 构建环境（本机，项目外）
- SDK 根目录：`D:/A-02-APP/00-AI-APP/00-SDK/`
  - Flutter 3.50.4：`flutter/bin`
  - JDK 21：`jdk-21.0.13.1+2`（AGP 9.3 lint 需要 Java 21 的 `List.removeLast()`）
  - Android SDK：`android-sdk`（platform 28–36，NDK 28.2.13676358，CMake 3.22.1，build-tools 36.0.0）
  - Gradle 镜像：`gradle-home/init.d/aliyun-mirrors.gradle`（`GRADLE_USER_HOME` 指向 `gradle-home`）
  - NuGet：`tools/nuget.exe`
  - Windows 构建辅助：`build_windows_local.py`
- Android 签名：`android/key.properties` + `android/app/keystore.jks`（git 忽略），原始密钥备份在 `D:/A-01-save/03-AI备份/PicaComic/keystore/pica_comic_godwin.jks`，密钥密码已存入 GitHub Secrets（`ANDROID_KEYSTORE_BASE64` / `ANDROID_KEYSTORE_PASSWORD` / `ANDROID_KEY_ALIAS` / `ANDROID_KEY_PASSWORD`）。本地与 CI 共用同一密钥，保证覆盖安装。

## 常用命令
```bash
# Windows Release（本机需 mklink /J 目录联接 + nuget + CL=/wd4819）
python D:/A-02-APP/00-AI-APP/00-SDK/build_windows_local.py

# Android Release（JAVA_HOME 用 JDK 21）
export JAVA_HOME="D:/A-02-APP/00-AI-APP/00-SDK/jdk-21.0.13.1+2"
export ANDROID_HOME="D:/A-02-APP/00-AI-APP/00-SDK/android-sdk"
export GRADLE_USER_HOME="D:/A-02-APP/00-AI-APP/00-SDK/gradle-home"
flutter build apk --release
```
- 交付目录（git 忽略）：`PicaComic-Windows/`（固定单文件夹，无版本号，桌面快捷方式指向其中 `pica_comic.exe`）；`PicaComic-Android-<版本>/`（按版本分包）。
- 数据同步：设置 → APP → 数据同步进入独立页面 `lib/pages/settings/sync_settings_page.dart`，原弹窗已移除；连接字段仍为 `settings[45]`（各设备保留本机值，不被同步包覆盖），同步范围开关存 `settings[113]`（逗号分隔的关闭分组 id）。
- 同步状态与过程可视化：`lib/utils/sync_status.dart`（`SyncStatus` 单例 / `ValueNotifier<SyncSnapshot>` 实时状态 / `SyncStep` 步骤流 / `SyncOutcome` 结果含原因·建议·详情·阶段·HTTP 状态 / `classifySyncError` 错误归类）与 `lib/components/sync_dialogs.dart`（`SyncStepList`、`SyncOutcomeView`、`showSyncProgressDialog`、`showSyncResultDialog`）；失败时弹出原因+建议+可复制的技术详情（「复制详情」= `SyncOutcome.toReport(steps)`），不再只显示 `Failed to sync data`。
- WebDAV 同步（`lib/network/webdav.dart`）：操作串行化 `_serialize`；自动触发改为 `scheduleUpload()`（防抖 2 秒，退出阅读器/切后台 `flushScheduledUpload()` 立即上传）；`_ensureRemoteDirectory` 远端目录 404 自动 `mkdirAll`；上传成功后才写 `settings[46]`；版本号按 `max(now秒, local+1)` 单调递增；旧包保留最近 3 份（本次 + 2 份）；下载自动重试最多 3 次；导入期间 `beginSuppressAutoUpload()` 禁止上传；状态持久化 `sync_status.json`。
- 数据导出/导入（`lib/utils/io_tools.dart`）：导出前对各 SQLite 库 `PRAGMA wal_checkpoint(TRUNCATE)`；`importDataDetailed({filePath, applySyncScope, checkVersion})` 返回 `ImportResult`（含新增/更新/未变化统计）；版本检查跳过时**不复制任何文件**；历史合并 `lib/foundation/history.dart` 的 `tryUpdateDb()` 改为按时间合并（本地无则新增、远端更新则更新，`readEpisode` 取并集，返回 `HistoryMergeResult`），不再整库跳过。
- 发布：`gh release create v<版本> <产物>` 或触发 Actions 自动发布。
- Windows 本地更新：`update-windows.bat`（调用 `update-windows.ps1`）从 GitHub 最新 Release 下载 `*-windows.zip`，robocopy 暂存后整目录替换 `PicaComic-Windows/`；本地编译由 `build_windows_local.py` 自动同步到该目录。

## 已完成与提交号
- `f656aa86`：上游 `ccbkv/PicaComic` 同步点（5.1.3+46208）。
- `efe8bd62`：5.1.4+46209，更新源指向本 fork，初版双平台 Actions。
- `01f2e0d8`：补齐 Android 构建链（Gradle 9.5 / AGP 9.3.1 / KGP 2.4.20 / NDK 28.2.13676358 / compileSdk 36 / CMake 3.22.1 / JDK 21 / R8 / Kotlin 增量缓存），新增 `AGENTS.md`。
- `cb577ac1`：修复 Windows CI 在 MSVC 14.52 下的实验性协程弃用报错。
- `4998e1c0`：修复 Android CI 产物文件名变量大小写。
- Release `v5.1.4` 已发布，含 3 个签名 APK + Windows zip；Actions `52524356123` 双平台构建与发布全绿。
- `4fba9a5e`：5.1.5+46210，关闭 R8 裁剪（`minifyEnabled false` / `shrinkResources false` / `android.enableR8.fullMode=false`）修复 Android 启动即闪退（`androidx.startup.InitializationProvider` → `WorkDatabase` 反射实例化失败）；本地双平台重编成功并发布 `v5.1.5`。
- `3e4cc83c`：更新 `AGENTS.md` 记录 R8 崩溃修复。
- `ecbbcea9`：修复 workflow 通用 APK 命名变量边界（`$VER_sign` → `${VER}_sign`，否则产出 `PicaComic-.apk`）。
- Release `v5.1.5`（tag 指向 `4fba9a5e`）：Actions `52559846463` 四 job 全绿；已手动删除误命名资产 `PicaComic-.apk` 并补传 `PicaComic-5.1.5_sign.apk`，最终 4 个资产（arm64-v8a / x86_64 / 通用 APK + Windows zip）齐全；云端与本地 APK 签名一致（`4a9f3ab7…e377`）。
- 同步前完整备份：`D:/A-01-save/03-AI备份/PicaComic/2026-12-29_1942_v4.9.3_同步编译前/`（含 `master-before-sync.bundle`）；本次修复前备份：`D:/A-01-save/03-AI备份/PicaComic/2026-12-29_2352_v5.1.4_修复Android启动R8崩溃前/`。
- `5dab80cb`：5.1.5+46210，Windows 交付改为固定单文件夹 `PicaComic-Windows/`，新增 `update-windows.bat/.ps1`。
- `9b518d0b`：5.1.6+46211，数据同步弹窗改为独立页面，新增加权分组开关（浏览/漫画源/阅读/AI 翻译/图片处理/外观/本地收藏/APP/网络/主页阅读历史/账号与登录/本地漫画库），导出写入 `__PICA_SYNC_SKIP__` 占位并排除对应数据文件，导入按本机开关与占位保留本机值；改造前备份 `D:/A-01-save/03-AI备份/PicaComic/2026-12-30_0110_v5.1.5_数据同步分组开关改造前/`；Actions `52572695272` 四 job 全绿，Release `v5.1.6` 4 资产齐全（arm64 / x86_64 / 通用 APK + Windows zip）。

- `b6841ca5`：5.1.7+46212，重构 WebDAV 同步可靠性（自动建远程目录、上传成功后才写 `settings[46]`、下载版本比较方向修正、并发串行化、导入期间禁止上传、监控状态持久化）；失败直显原因/建议/技术详情+同步步骤弹窗；历史按时间合并取并集；阅读进度防抖 2 秒上传 + 切后台/退出立即上传；远端旧包保留最近 3 份；各设备保留本机 `settings[45]`；改造前备份 `D:/A-01-save/03-AI备份/PicaComic/2026-12-30_0212_v5.1.6_同步可靠性与过程可视化改造前/`。
  - v5.1.7 的 Actions `52590387627`：windows job 成功，android job 在 `:app:checkReleaseDuplicateClasses` 的 JetifyTransform 报 `Java heap space`（`org.gradle.jvmargs=-Xmx2048M` 不足），release 未执行，无 v5.1.7 Release。
- `72075539`：5.1.8+46213，`android/gradle.properties` 改 `org.gradle.jvmargs=-Xmx4G -XX:MaxMetaspaceSize=1G` 修复 CI Android 构建 OOM；备份 `D:/A-01-save/03-AI备份/PicaComic/2026-12-30_0305_v5.1.7_修复CI_Android构建OOM前/`。Actions `52592654095` 四 job 全绿，Release `v5.1.8` 4 资产齐全（arm64 69.2MB / x86_64 74.6MB / 通用 171.4MB / Windows zip 33.5MB），`/releases/latest` = v5.1.8。
- `2a2f6a5e`：5.1.9+46214，新增「显示同步过程与结果」开关（`settings[114]`，默认开，随同步包、归 APP 分组；关闭后启动自动同步静默执行，成功不提示、失败仍弹出详细错误对话框）；搜索数字 ID 新增「自动打开数字 ID」（`settings[115]`，默认关）与「数字 ID 优先源」（`settings[116]`，默认空），归「浏览」分组，数字 ID 规则优先于聚合搜索；探索设置附详细说明；备份 `D:/A-01-save/03-AI备份/PicaComic/2026-12-30_0350_v5.1.8_同步弹窗开关与数字ID搜索改造前/`。Actions `52600400792` 四 job 全绿，Release `v5.1.9` 4 资产齐全（arm64 69.2MB / x86_64 74.6MB / 通用 171.4MB / Windows zip 33.5MB），`/releases/latest` = v5.1.9。
- `2a403f3b`：5.1.10+46215，应用内检查更新抗限流：`_latestRelease()` 先走 GitHub API，失败（如未认证 403 限流/超时/不可达）自动回退请求 `github.com/.../releases/latest`（不跟随重定向，从 `Location` 解析 tag）；回退模式更新对话框改为「打开发布页面」浏览器下载；手动检查失败弹窗显示具体原因（`describeUpdateException`）并提供打开发布页按钮；更新历史页错误可读化 + 发布页入口；备份 `D:/A-01-save/03-AI备份/PicaComic/2026-12-30_0445_v5.1.9_检查更新回退网页与失败原因前/`。Actions `52610061000` 四 job 全绿，Release `v5.1.10` 4 资产齐全，`/releases/latest` = v5.1.10。
- `6d7ecfa2`：5.1.11+46216，漫画详情页操作栏「点赞」前新增「一键收藏」按钮，单向补充 点赞 + 平台默认收藏夹 + 本地收藏夹（已完成项跳过、不取消、不移动、不重复添加；全部完成时无动作无提示；有失败项弹「一键收藏结果」对话框逐项说明）；`settings[117]` 一键收藏默认本地收藏夹（空=默认收藏夹，不存在自动创建），本地收藏设置页新增下拉，归本地收藏分组；各源补充 `oneClickLike/oneClickIsPlatformFavorited/oneClickAddPlatformFavorite`（JM/PicACG/EH/NH/绅士漫画 + JS 源通用逻辑）；备份 `D:/A-01-save/03-AI备份/PicaComic/2026-12-31_0301_v5.1.10_一键收藏功能前/`。tag 触发的 Actions `52819198288` 长时间 queued 被取消，改 `gh workflow run build-release.yml` 手动触发 `52823286279` 四 job 全绿，Release `v5.1.11` 4 资产齐全（arm64 69.2MB / x86_64 74.6MB / 通用 171.4MB / Windows zip 33.5MB），`/releases/latest` = v5.1.11。

- `30f9224b`：5.1.12+46217，四项改动：① 桌面端（仅 Windows/桌面）漫画列表新增默认「海报网格」布局（`lib/utils/desktop_grid.dart`、`lib/components/layout.dart`、`lib/components/comic_tile.dart`；每行固定列数 2–8 默认 5、大封面 2:3、标题预留固定行数 1–4 默认 3 且超长省略+悬停完整标题、元信息 1 行、卡片间距 4–32 默认 14、标题字号 12–22 默认 15、元信息字号 10–18 默认 12、标签数量 0–10 默认 0，`settings[118]`；桌面保留经典详细列表/极简封面，手机不改；探索设置 `explore_settings.dart` 增加桌面漫画块设置）② 全局界面文字大小 80%–150% 步进 5% 默认 100%（`settings[119]`，`lib/main.dart` 的 `_applyGlobalTextScale` 包裹 `MediaQuery.textScaler`，设置→外观滑块）③ 阅读器滚轮滚动倍率 0.2×–5.0× 步进 0.1 默认 1.0×（`settings[120]`，仅桌面且「从上至下(连续)」模式在阅读设置的「阅读模式」下方显示，支持漫画特定设置，`image_view.dart` 滚轮/触控板均乘倍率）④ NH 筛选组合保存/载入/删除/重命名（`lib/utils/nhentai_filter_presets.dart`，`settings[121]`，筛选对话框「保存当前组合」+ NH 分类页顶部「我的组合」栏，随同步包归「浏览」分组）；同步更新 `sync_scope.dart`（`uncoveredSyncSettingIndices` 上限 122）、`settings_search.dart`、`me_page.dart` 翻译库横排卡片、`hitomi_search.dart`；备份 `D:/A-01-save/03-AI备份/PicaComic/2026-12-31_2220_v5.1.11_海报网格与滚轮倍率及NH筛选组合前/`。本地 Windows `PicaComic-Windows/` 与 Android `PicaComic-Android-5.1.12/`（versionCode 46217）已同步构建产物。GitHub 因「fork 的 Actions 用量规模」自动停用了本 fork 工作流（页面提示 Workflows are not currently being run on this fork due to the scale of GitHub Actions usage，`gh workflow run` 报 422 Actions has been disabled；API `PUT actions/permissions enabled=true` 无效，需 maintainer 在网页 Actions 页点重新启用或联系 GitHub Support）；本次 `v5.1.12` Release 由本地产物手动创建（`gh release create v5.1.12`，含 3 个签 APK + `PicaComic-5.1.12-windows.zip` 手动打包，`/releases/latest` = v5.1.12，4 资产均为 uploaded）。

- `76d5033d`：5.1.13+46218，滚轮倍率拆分为两个独立设置并修复阅读器失效：①「阅读器滚轮滚动倍率」`settings[120]` 仅作用于阅读器「从上至下(连续)」模式（支持漫画特定设置），修复失效原因：内层 `ScrollablePositionedList` 经 `PointerSignalResolver` 用原始 delta 覆盖外层 `smoothTo` 动画，改为外层记录滚动前位置后在微任务中按 `直实值 × 倍率` 修正（`image_view.dart`，`jumpTo` 补偿）；阅读设置标题改名「阅读器滚轮滚动倍率」。② 新增「界面滚轮滚动倍率」`settings[122]`（0.2×–5.0× 步进 0.1 默认 1.0×，仅桌面，设置→外观滑块 `_buildInterfaceWheelMultiplierTile()`），`lib/utils/wheel_scroll.dart` 的 `GlobalWheelScrollMultiplier` 挂在 `main.dart` builder（`App.isDesktop` 时包裹 MaterialApp/FluentApp），监听滚轮事件与 `ScrollUpdateNotification`，在微任务中按 `原始位移 × 倍率` 修正 `ScrollPosition`（跳过 Ctrl 缩放、非鼠标滚轮、横向滚动与 `ReaderWheelArea` 标记的阅读器区域）；阅读器 `buildComicView` 的 body 包 `ReaderWheelArea` 防两套倍率叠加。同步更新 `base.dart`（新增 122）、`sync_scope.dart`（122→外观，校验上限 123）、`settings_search.dart`（新增「界面滚轮滚动倍率」、阅读项改名）。备份 `D:/A-01-save/03-AI备份/PicaComic/20270101_0055_v5.1.12_滚轮倍率拆分与全局界面倍率前/`。本地 Windows `PicaComic-Windows/` 与 Android `PicaComic-Android-5.1.13/`（三签 APK，通用 versionCode 46218）已同步构建产物；用户已手动在网页 Actions 页重新启用工作流，tag `v5.1.13` 触发 Actions `53004910681` 四 job（version/windows/android/release）全绿并自动发布 Release `v5.1.13`（3 签 APK + `PicaComic-5.1.13-windows.zip`，4 资产可下载，`/releases/latest` = v5.1.13）。

- `af48d548`：5.1.14+46219 → 5.1.15+46220（同一提交合并两项改动，Windows 先测通过后一并发布）：
  - 5.1.14：NH「我的组合」从分类结果页移到 NH 分类总览页顶端（`lib/pages/category_page.dart` 的 `_NhPresetSection`，点击直接打开 `CategoryComicsPage(initialSort: preset.sort, displayTitle: preset.name)`；`lib/pages/category_comics_page.dart` 新增 `initialSort` 并在 `findData` 初始化排序后套用、移除原顶部组合栏；`lib/utils/nhentai_filter_presets.dart` 新增 `nhentaiFilterPresetsRevision` ValueNotifier，保存/删除后自增以即时刷新总览页）。
  - 5.1.15：① 修复 NH 组合结果页等列表界面滚轮倍率无效：`lib/components/scroll.dart` 的 `SmoothScrollProvider` 自己处理指针滚轮（`Listener.onPointerSignal` + `animateTo`）绕过全局包装器，现把位移乘 `currentInterfaceWheelMultiplier()`（仅桌面，`components.dart` 引入 `wheel_scroll.dart`）；② 海报卡片标签转中文：`lib/components/comic_tile.dart` 海报模式新增 `_posterTagText`（带 namespace 按命名空间、否则按标签表，幂等），`lib/foundation/comic_source/built_in/nhentai.dart` 的 `_NhentaiComicTile.description` 把 English/日本語 译为中文；③ 连续模式自动翻页改平滑滚动：新增 `settings[123]`「自动翻页滚动速度」（10–400 px/s 步进 10 默认 60，支持漫画特定设置），`lib/pages/reader/reading_logic.dart` 新增 `autoScrollSpeed`/`_autoScrollContinuously()`（16ms 循环 `jumpTo`，打开工具栏/设置面板或放大时暂停，章末 `jumpToNextChapter` 等加载后从章首继续，最后一章末自动停止），`lib/pages/reader/reading_settings.dart` 连续模式显示速度滑块（非连续才显示原「自动翻页时间间隔」），全局 `lib/pages/settings/reading_settings.dart` 新增同项，`lib/pages/reader/tool_bar.dart` 连续模式开启自动翻页时收起工具栏，`lib/pages/reader/image_view.dart` 自动翻页时不更新 `TapController.lastScrollTime` 保证单击可呼出工具栏暂停；`lib/utils/sync_scope.dart` 阅读加 123、`uncoveredSyncSettingIndices` 上限 124；`settings_search.dart` 新增「自动翻页滚动速度」。
  - 备份 `D:/A-01-save/03-AI备份/PicaComic/20270101_0123_v5.1.13_NH组合移至分类总览页前/`、`D:/A-01-save/03-AI备份/PicaComic/20270101_0130_v5.1.14_滚轮倍率与标签翻译修复前/`。
  - tag `v5.1.15` 触发 Actions `53010259654` 四 job（version/windows/android/release）全绿并自动发布 Release `v5.1.15`（3 签 APK + `PicaComic-5.1.15-windows.zip`，4 资产 uploaded）。

- `896b682d`：5.1.16+46221，全局错误信息中文化：新增 `lib/utils/error_message.dart`（`describeError` / `humanizeErrorText`：按 TLS 握手、DNS、连接被拒/中断、超时、HTTP 状态码（400–504）、Cloudflare、登录失效、空数据、解析/类型、文件系统、取消、通用网络等归类，输出中文「原因 / 可能原因 / 建议 / 原始错误」，已是中文或内部哨兵值（如 `Content Warning`）原样返回；`isNetworkError`）；
  `lib/network/res.dart`：`errorMessage` 改为基于 `_rawError` 的 getter，访问时自动中文化（原始英文保留在「原始错误」行，兼容 `contains("Login expired"/"Empty data"/"handshake")` 与 `== "Content Warning"` 等既有判断）；`errorMessageWithoutNull` 兜底改中文；
  `lib/pages/comic_page.dart`：一键收藏三项 catch 用 `describeError(e)`，结果对话框失败项改为「标题 + 多行中文详细原因 + 建议」排版；
  `lib/components/message.dart`：Toast 文本加最大宽度约束（屏宽−64）与 6 行省略，容纳多行错误；
  各页 `showToast(message: e.toString())` 统一改 `describeError(e, detailed: false)`，`error = e.toString()`、`Text(error.toString())`、`download.dart` 返回值同理；`"Unknown Error"/"Network Error"/"Error"` 英文兜底改中文；
  备份 `D:/A-01-save/03-AI备份/PicaComic/20270101_0152_v5.1.15_中文详细报错前/`；本地 Windows 已同步 5.1.16。
  - 文档提交 `ff0ce325`；tag `v5.1.16` 触发 Actions `53012301284` 四 job（version/windows/android/release）全绿并自动发布 Release `v5.1.16`（3 签 APK 66/71/163MB + `PicaComic-5.1.16-windows.zip` 32MB，4 资产 uploaded，`/releases/latest` = v5.1.16）。

## 当前状态
- 默认分支 `master`，已快进同步上游并推送到 `origin/master`（`Godwin9527/PicaComic`）。
- 当前版本 5.1.16+46221。
- 本地 Android：`PicaComic-Android-5.1.13/`（versionCode 46218；5.1.14 起未本地构建 Android，由 Actions 构建发布）。
- 本地 Windows：`PicaComic-Windows/` 已覆盖同步 5.1.16（64 个核心文件与构建产物一致）。
- **WebDAV 同步行为约定（2026-12-30 用户确认）**：历史合并「新的覆盖旧的」（时间新者胜）；阅读进度退出/切后台防抖 2 秒后自动上传；远端旧包保留最近 3 份；删除历史不跨设备同步。

## 约定与坑
- 任何修改必须递增版本号（补丁位），提交信息写明版本变化；同步更新 `pubspec.yaml`、`lib/foundation/def.dart`、`lib/request/config/api_endpoints.dart`。
- 每次实质改动后更新本文件，同时把中文沟通细节写入 `.workbuddy/memory/` 日志并归档到 `D:/A-01-save/03-AI备份/_记忆存档/`。
- AI 操作前备份放 `D:/A-01-save/03-AI备份/<项目名>/<YYYY-MM-DD_HHmm>_v<版本>_<说明>/`，含 `_README.md`。
- 本机网络：`storage.googleapis.com`、`dl.google.com` 不可达；SDK 用腾讯云镜像，Gradle 用阿里云镜像。
- Git 必须开启 `core.longpaths=true`，否则 Windows Pub Cache 中长路径 Java 文件会静默丢失。
- Flutter 3.50.4 Windows 构建需预创建 `.plugin_symlinks` 目录联接（绕过开发者模式）。
- `pubspec.yaml` 末尾需临时追加 `fonts: font` 才能构建 Windows，构建后恢复。
- AGP 9 需 `android/gradle.properties` 中 `kotlin.incremental=false`、`android.r8.optimizedResourceShrinking=false`、`android.enableR8.fullMode=false`；Pub Cache 插件需补丁 `proguard-android-optimize.txt` 与统一 `compileSdk 36`（CI workflow 已自动执行）。
- **AGP 9.3 R8 full mode 会破坏 WorkManager/Room 反射**：`android/app/build.gradle` release 必须保留 `minifyEnabled false`、`shrinkResources false`，否则启动即崩（`Failed to create an instance of class androidx.work.impl.WorkDatabase.canonicalName`）。
- **Gradle 堆至少 4G**：`org.gradle.jvmargs=-Xmx2048M` 在 GitHub runner 上 jetify Flutter x86_64 引擎 jar 时会 `Java heap space`（5.1.7 CI 实际踩到），必须保持 `-Xmx4G -XX:MaxMetaspaceSize=1G`。
- `gh` 在仓库内默认解析到 `upstream`（ccbkv）而非 `origin`：所有查询/监听/发布必须显式 `-R Godwin9527/PicaComic`。

## 待办
- GitHub Actions 已于 2026-12-31 由用户在网页 Actions 页手动重新启用（fork 用量规模触发自动停用仍可能复发：复发时页面点重新启用，或本地构建后 `gh release create` 手动发版）。
- 手机端安装 `v5.1.16` APK（GitHub Release）：验证各页面报错均为中文详细原因；桌面端重启 `pica_comic.exe` 后复现网络失败（如断网/停代理）时一键收藏等提示应为中文说明。
- Windows 应用运行时会锁住 `PicaComic-Windows/` 内 exe/dll：本地构建同步前需先关闭正在运行的 `pica_comic.exe`（本次同步曾因此 `PermissionError: [WinError 32]`，构建产物在 `build/windows/x64/runner/Release` 可直接补拷）。

## Windows 单文件夹约定（2026-12-30 用户要求）
- Windows 交付只保留一个固定目录 `PicaComic-Windows/`，**禁止再创建带版本号的 Windows 交付目录**。
- 每次发新版本必须清空覆盖 `PicaComic-Windows/` 内全部文件；桌面快捷方式只建一次，指向其中 `pica_comic.exe`。
- 覆盖前确认 `data/` 层级完整（`data/flutter_assets`、`data/app.so`、`data/icudtl.dat`）；PowerShell 5.1 的 `Copy-Item -Path "$dir\*" -Recurse` 会扁平化子目录，用 robocopy。
- Android 安装包仍按 `PicaComic-Android-<版本>/` 分目录，不做合并。


## 本 fork 相对上游的本地改动清单（合并上游时逐项复核）
> 上游为 `ccbkv/PicaComic`（同步基点 `f656aa86` / 5.1.3+46208）。以下为本 fork 自有改动，合并上游新版本时必须保留或按其新实现适配，避免被覆盖或产生不一致。

1. **更新源指向本 fork**
   - `lib/network/update.dart`：`kProjectRepoUrl` / `kProjectReleasesApiUrl` 改为 `Godwin9527/PicaComic`（Codeberg 分支已去掉）。
   - `lib/foundation/def.dart`、`lib/request/config/api_endpoints.dart`：版本常量与 `githubOwner/githubRepo`。
   - 合并注意：若上游改了 update.dart 逻辑，保留本 fork 的仓库地址常量与新逻辑合并。
2. **构建链修复（Android）**
   - `android/gradle/wrapper/gradle-wrapper.properties`（Gradle 9.5.0）、`android/settings.gradle`（AGP 9.3.1 / KGP 2.4.20）、`android/gradle.properties`（`kotlin.incremental=false`、`android.r8.optimizedResourceShrinking=false`、`android.enableR8.fullMode=false`）、`android/app/build.gradle`（`ndkVersion 28.2.13676358`、`minifyEnabled false`、`shrinkResources false`）。
   - 原因：Flutter 3.50.4 最低要求 + AGP 9.3 R8 full mode 破坏 WorkManager/Room 反射导致启动闪退。
   - 合并注意：若上游仍用旧 Gradle 8.x，优先采用上游构建配置，但必须保持「release 不裁剪/不混淆」与可启动；CI 的 pub cache 补丁（proguard-android-optimize.txt、统一 compileSdk 36）在 `.github/workflows/build-release.yml`。
3. **CI / Release**
   - `.github/workflows/build-release.yml`：Windows + Android 构建并上传 Release；Windows 需 `CL=/wd4819 /D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS`；JDK 21；Android 产物名 `${VER}_sign.apk` / `-arm64-v8a_sign.apk` / `-x86_64_sign.apk`；Windows `PicaComic-<ver>-windows.zip`。
   - 合并注意：上游若自带 workflow，按上游结构调整但保留本 fork 的签名 Secrets 恢复、NDK/Platform 安装与产物命名规则（应用内更新依赖 arm64 文件名）。
4. **Windows 固定单文件夹交付**
   - `.gitignore` 忽略 `/PicaComic-Windows/`；`update-windows.bat` / `update-windows.ps1`（下载最新 Release 的 windows.zip 覆盖固定目录）；项目外 `D:/A-02-APP/00-AI-APP/00-SDK/build_windows_local.py` 编译后自动覆盖。
   - 合并注意：这些文件上游没有，合并时不要删除。
5. **数据同步分组开关（5.1.6 新增）**
   - `lib/utils/sync_scope.dart`：分组定义 `syncScopeGroups`（id/title/description/settingIndices/files/dirs/appdataKeys）、`syncSkipMarker`、`syncScopeSettingIndex=113`、各 `skippedSync*` 读取函数。
   - `lib/base.dart`：`settings` 末尾新增 `settings[113]`（逗号分隔的关闭分组 id）；`readDataFromJson` 保留 `settings[113]`、跳过 `__PICA_SYNC_SKIP__` 占位项。
   - `lib/utils/io_tools.dart`：`exportDataToFile(..., {applySyncScope})` 与 `importData([filePath, applySyncScope])`；导出把关闭分组的设置索引写占位、对应数据文件/目录不打包、屏蔽词与翻译配置置空/占位；导入按本机开关与占位跳过覆盖（文件不存在/被排除则保留本机文件）。
   - `lib/network/webdav.dart`：上传/下载传 `applySyncScope: true`（手动导出/导入仍为完整备份，不过滤）。
   - `lib/pages/settings/sync_settings_page.dart`：数据同步独立页面（WebDAV 连接 + 同步操作 + 同步范围开关）；`lib/pages/settings/app_settings.dart` 的 `syncDataSettings` 改为跳转该页；`settings_page.dart` 导入该文件。
   - 合并注意：上游的 `settings[100]`（跳过同步字段）是空壳；若上游后续实现该功能或改同步文件格式，需把本 fork 的 `sync_scope.dart` 分组逻辑适配到上游新格式，并在上游新增设置索引时同步补充分组归属（可用 `uncoveredSyncSettingIndices()` 校验）。
6. **WebDAV 同步可靠性改造（5.1.7 新增）**
   - 新增 `lib/utils/sync_status.dart`、`lib/components/sync_dialogs.dart`；重写 `lib/network/webdav.dart`（串行队列 `_serialize`、`scheduleUpload()` 防抖 + `flushScheduledUpload()`、`_ensureRemoteDirectory` 404 自动建目录、上传成功后才写 `settings[46]`、`_pruneOldPackages` 保留最近 3 份、下载自动重试 3 次、`SyncStepException`）。
   - `lib/utils/io_tools.dart`：`exportDataToFile` 增加 `syncVersion` 与 WAL checkpoint；`importDataDetailed` + `ImportResult`，跳过版本时不复制文件；`lib/foundation/history.dart`：`tryUpdateDb()` 返回 `HistoryMergeResult`，按时间合并取并集。
   - `lib/base.dart`：`updateSettings`/`writeData` 触发 `Webdav.scheduleUpload()`；`readDataFromJson` 保留本机 `settings[45]` 与 `settings[113]`。`lib/main.dart`：`paused`/`detached` 时 `flushScheduledUpload()`。`me_page.dart`、`sync_settings_page.dart`、`data_sync.dart` 改用 `SyncOutcome` 展示。
   - 合并注意：上游若改了 `webdav.dart` 同步协议（目录布局/文件命名/版本字段），需保留本 fork 的自动建目录、失败原因归类与步骤记录；`settings[45]` 保留本机是为了避免换设备后被远端 WebDAV 配置覆盖。
7. **同步弹窗开关与数字 ID 搜索（5.1.9 新增）**
   - `lib/base.dart`：`settings` 新增 114（显示同步过程与结果，默认 `"1"`）、115（自动打开数字 ID，默认 `"0"`）、116（数字 ID 优先源 key，默认 `""`）；`lib/utils/sync_scope.dart`：114 归「APP」分组、115/116 归「浏览」分组，`uncoveredSyncSettingIndices` 上限改为 117。
   - `lib/network/webdav.dart`：`Webdav.showSyncDialog`，`syncData()` 关闭时后台静默下载（成功/跳过无提示，失败 `showSyncResultDialog` 展示详细错误）。
   - `lib/pages/settings/sync_settings_page.dart`：同步操作区新增该开关（`updateSettings()` 触发同步）。
   - `lib/pages/pre_search_page.dart`：`matchedIdSources`/`resolveIdSourceKey`/`autoOpenNumericId`/`defaultOptionsOf`；`search()` 在 `type == null` 时优先判数字 ID（命中→自动打开 `ComicPage` 或进优先源 `SearchResultPage`，优先于聚合搜索），建议列表保留并把优先源置顶标注；`lib/pages/settings/explore_settings.dart` 新增开关、优先源下拉与详细说明；`lib/pages/settings/settings_search.dart` 补两条搜索索引。
   - 合并注意：若上游改写 `pre_search_page.dart` 的 `search()`/`findSuggestions()` 或新增数字 ID 逻辑，保留本 fork 的规则（匹配各源 `idMatcher`、优先源仅在本轮命中源中生效、不匹配退回建议第一、建议列表不变）；新增设置索引时同步归入 `syncScopeGroups`。
8. **检查更新回退发布页（5.1.10 新增）**
   - `lib/pages/settings/app_updater.dart`：`_latestRelease()` API 失败后回退 `_fetchLatestReleaseFromReleasePage()`（`followRedirects:false` 读 `Location` 的 `/tag/<tag>`，不耗 API 配额）；`UpdateFetchException`/`describeUpdateException()` 归类 403 限流、404、超时、连接失败等；回退模式 `_showReleasePageFallbackDialog` 只能打开浏览器下载；手动检查失败弹 AlertDialog 显示具体原因 + 打开发布页。
   - `lib/pages/settings/app_updater_history.dart`：请求改走 `DioFactory.downloadDio` 并抛 `UpdateFetchException`，错误页显示具体原因 + 「前往 GitHub 发布页查看」按钮。
   - `lib/network/update.dart`：新增 `kProjectReleasesPageUrl`。
   - 合并注意：上游若重构更新器/更新协议，保留 API 失败回退发布页 302 解析与失败原因直显（`api.github.com` 未认证 60 次/小时/IP，共享出口必限流）。
9. **一键收藏（5.1.11 新增）**
   - `lib/pages/comic_page.dart`：`ComicPageLogic` 新增 `oneClickSupportsLike`、`oneClickLike()`、`oneClickSupportsPlatformFavorite`、`oneClickIsPlatformFavorited()`、`oneClickAddPlatformFavorite()`（基类默认不支持，各源覆盖）；`BaseComicPage.buildActions` 在点赞按钮前插入「一键收藏」按钮与 `oneClickFavorite()`（按项补充、全部完成无动作、有失败项弹 `showOneClickFavoriteResultDialog`、`oneClickFavoriteRunning` 防连点）；文件尾部新增 `OneClickFavoriteState`、`OneClickFavoriteItem`、`resolveOneClickLocalFolder()`、`pickDefaultPlatformFolder()`、`showOneClickFavoriteResultDialog()`。
   - 各源页面：`jm_comic_page.dart` / `picacg/comic_page.dart` / `ehentai/eh_gallery_page.dart` / `nhentai/comic_page.dart` / `htmanga/ht_comic_page.dart` 覆盖一键收藏三项；本地收藏用 `toLocalFavoriteItem()` + `LocalFavoritesManager().findWithModel(item)` 判重、`addComic(folder, item)` 写入；全部成功且至少有新增时 toast「一键收藏完成：…」，全部跳过则无任何提示。
   - `lib/base.dart`：`settings` 新增 117（一键收藏默认本地收藏夹，空=默认收藏夹）；`lib/utils/sync_scope.dart`：117 归「本地收藏」分组，`uncoveredSyncSettingIndices` 上限改为 118。
   - `lib/pages/settings/local_favorite_settings.dart`：新增「一键收藏默认收藏夹」下拉（含「默认收藏夹（没有时自动创建）」项）；`settings_search.dart` 补一条搜索索引。
   - 合并注意：上游若改写 `buildActions` 或各源 `openFavoritePanel`，保留按钮位置（点赞前）与单向补充语义；`settings[51]`（快速收藏）不得改动。
10. **桌面海报网格 / 全局文字大小 / 滚轮倍率 / NH 筛选组合（5.1.12 新增）**
   - `lib/utils/desktop_grid.dart`（`settings[118]` 编码 `layout,columns,spacing,titleSize,titleLines,metaSize,tagCount`，默认 `0,5,14,15,3,12,0`）；`lib/components/layout.dart` 的 `currentUiTextScale()`、`currentDesktopGridConfig()`、`getPosterModeLayout`；`lib/components/comic_tile.dart` 桌面按布局分发与 `_buildPosterMode`（`TextScaler.noScaling` + 手乘倍率，标题固定行高、Tooltip 完整标题）；`me_page.dart` 翻译库横排卡片；`hitomi_search.dart` 桌面走通用委托。
   - `lib/base.dart` 新增 `settings[118..121]`；`lib/utils/sync_scope.dart`：118/121 归「浏览」、119 归「外观」、120 归「阅读」，`uncoveredSyncSettingIndices` 上限 122。
   - `lib/pages/settings/explore_settings.dart` 桌面漫画块设置（`_DesktopComicBlockSettings`）；`settings_search.dart` 补索引。
   - `lib/main.dart`：`currentGlobalTextScaleFactor()`、`_applyGlobalTextScale()`（MaterialApp 与 FluentApp 的 builder 均包裹）；`lib/pages/settings/settings_page.dart`：`_buildUiTextScaleTile()`（外观页滑块）。
   - `lib/pages/reader/image_view.dart`：`wheelMultiplier()`（读 `settings[120]`，clamp 0.2–5.0）乘到滚轮/触控板；`lib/pages/reader/reading_settings.dart`：桌面且阅读模式为从上至下连续时显示倍率滑块（`setReaderSetting(...,120, ...)`，支持漫画特定设置）。
   - `lib/utils/nhentai_filter_presets.dart`、`nhentai_category_filter_dialog.dart`（保存/载入/删除组合、`onConfirm(param, sort)` 新签名）、`category_comics_page.dart`（NH 分类页顶部「我的组合」栏：套用/重命名/删除）、`search_result_page.dart`（适配新签名）。
   - 合并注意：上游若改写 `SliverGridDelegateWithComics`、`ComicTile`、阅读器手势或 NH 筛选对话框，保留本 fork 的桌面三布局、全局 `textScaler` 包裹、滚轮倍率与组合数据结构；手机端行为不得改变。
11. **滚轮倍率拆分为阅读器/界面两个独立设置（5.1.13 新增）**
    - `lib/utils/wheel_scroll.dart`（新增）：`currentInterfaceWheelMultiplier()` 读 `settings[122]`；`ReaderWheelArea` InheritedWidget 标记阅读器区域；`GlobalWheelScrollMultiplier` 全局包装器（滚轮后微任务按倍率修正 `ScrollPosition`，仅鼠标滚轮、非 Ctrl、跳过 `ReaderWheelArea` 内滚动；`position.jumpTo` 补偿）。
    - `lib/main.dart`：`_applyGlobalTextScale` 在桌面端最外层包 `GlobalWheelScrollMultiplier`（文字缩放仍在内部）。
    - `lib/pages/reader/image_view.dart`：连续模式滚轮改为微任务 `jumpTo(clamp(before + raw * wheelMultiplier()))` 补偿（原 `smoothTo` 会被内层 `ScrollablePositionedList` 的 `PointerSignalResolver` 滚动覆盖）；`buildComicView` 的 body 包 `ReaderWheelArea`。
    - `lib/base.dart` 新增 `settings[122]`；`sync_scope.dart`：122 归「外观」，`uncoveredSyncSettingIndices` 上限 123；`settings_search.dart`：阅读项改名「阅读器滚轮滚动倍率」、外观新增「界面滚轮滚动倍率」；`reading_settings.dart` 标题改名；`settings_page.dart` 新增 `_buildInterfaceWheelMultiplierTile()`（外观，仅桌面）。
    - 合并注意：上游若重写阅读器手势或滚动逻辑，保留「滚轮事件由阅读器接管并乘 `settings[120]`」与 `ReaderWheelArea` 包裹；`settings[120]`（阅读器）与 `settings[122]`（界面）不得混用。

12. **NH 组合移至分类总览页 / SmoothScroll 界面倍率 / 海报标签中文 / 连续模式自动翻页（5.1.14 + 5.1.15 新增）**
    - `lib/pages/category_page.dart`：`_NhPresetSection`（NH 分类总览页顶端「我的组合」，点击直接开 `CategoryComicsPage(initialSort: preset.sort)`，重命名/删除）；`category_comics_page.dart`：`initialSort` 参数 + 移除原顶部组合栏；`nhentai_filter_presets.dart`：`nhentaiFilterPresetsRevision` 通知刷新。
    - `lib/components/scroll.dart`：`SmoothScrollProvider` 滚轮位移乘 `currentInterfaceWheelMultiplier()`（仅桌面）；`components.dart` 引入 `wheel_scroll.dart`。
    - `lib/components/comic_tile.dart`：`_posterTagText`（海报标签中文翻译，幂等）；`nhentai.dart`：`_NhentaiComicTile.description` 语言中文化。
    - `lib/pages/reader/reading_logic.dart`：`autoScrollSpeed`（`settings[123]`，10–400 px/s 默认 60）、`_autoScrollContinuously()`；`reading_settings.dart`（阅读中/全局）连续模式「自动翻页滚动速度」滑块；`tool_bar.dart` 连续模式开启自动翻页时收起工具栏；`image_view.dart` 自动翻页时不更新 `lastScrollTime`；`base.dart` 新增 `settings[123]`；`sync_scope.dart` 123 归「阅读」、上限 124；`settings_search.dart` 新增条目。
    - 合并注意：上游若改 `SmoothCustomScrollView`/`SmoothScrollProvider` 滚轮处理或阅读器自动翻页逻辑，保留倍率与 `_autoScrollContinuously` 平滑滚动；NH 总览页组合栏依赖 `nhentaiFilterPresetsRevision` 刷新。

13. **全局错误信息中文化（5.1.16 新增）**
    - `lib/utils/error_message.dart`（新增）：`describeError(error, {detailed})`、`humanizeErrorText(raw, {detailed})`、`isNetworkError(error)`；英文技术异常按类别转中文「原因 / 可能原因 / 建议 / 原始错误」；中文文本与内部哨兵值原样返回。
    - `lib/network/res.dart`：`Res` 存 `_rawError`，`errorMessage` getter 自动调用 `humanizeErrorText`（保留原始文本于末行，兼容既有 `contains` 判断）；`Res.errorMessageWithoutNull` 兜底中文。
    - `lib/pages/comic_page.dart` 一键收藏 catch 用 `describeError`、结果对话框失败项分行展示；`lib/components/message.dart` Toast 约束宽度与行数；各页 `e.toString()` Toast/展示改 `describeError`；英文兜底文案改中文。
    - 合并注意：上游若新增错误展示点直接 `e.toString()` 或英文兜底，应改为 `describeError(...)`；`Res.errorMessage` 现有「原始错误」行不可删（逻辑判断依赖原文关键词）。
