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

## 当前状态
- 默认分支 `master`，已快进同步上游并推送到 `origin/master`（`Godwin9527/PicaComic`）。
- 当前版本 5.1.5+46210；Windows 与 Android 双平台产物已本地编译并发布到 `v5.1.5`。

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

## 待办
- 手机端实际安装 `v5.1.5` APK 确认可正常进入主界面，并验证应用内更新指向本 fork Release（API 与签名已校验）。

## Windows 单文件夹约定（2026-12-30 用户要求）
- Windows 交付只保留一个固定目录 `PicaComic-Windows/`，**禁止再创建带版本号的 Windows 交付目录**。
- 每次发新版本必须清空覆盖 `PicaComic-Windows/` 内全部文件；桌面快捷方式只建一次，指向其中 `pica_comic.exe`。
- 覆盖前确认 `data/` 层级完整（`data/flutter_assets`、`data/app.so`、`data/icudtl.dat`）；PowerShell 5.1 的 `Copy-Item -Path "$dir\*" -Recurse` 会扁平化子目录，用 robocopy。
- Android 安装包仍按 `PicaComic-Android-<版本>/` 分目录，不做合并。
