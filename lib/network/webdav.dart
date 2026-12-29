import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:pica_comic/components/components.dart';
import 'package:pica_comic/components/sync_dialogs.dart';
import 'package:pica_comic/foundation/app.dart';
import 'package:pica_comic/foundation/log.dart';
import 'package:pica_comic/utils/io_tools.dart';
import 'package:pica_comic/utils/sync_status.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

import '../base.dart';

class _WebdavConfig {
  _WebdavConfig({
    required this.url,
    required this.user,
    required this.pwd,
    required this.path,
  });

  final String url;
  final String user;
  final String pwd;

  /// 规范化的储存路径：非空时一定以 '/' 结尾且不以 '/' 开头；根目录为空字符串。
  final String path;

  bool get hasDirectory => path.isNotEmpty;

  String get displayPath => path.isEmpty ? '（根目录）' : path;

  String remotePath(String name) => '$path$name';

  static _WebdavConfig? parse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final parts = raw.split(';');
    if (parts.length < 4 || parts[0].trim().isEmpty) {
      return null;
    }
    var path = parts[3].trim().replaceAll('\\', '/');
    while (path.startsWith('/')) {
      path = path.substring(1);
    }
    if (path.isNotEmpty && !path.endsWith('/')) {
      path = '$path/';
    }
    return _WebdavConfig(
      url: parts[0].trim(),
      user: parts[1],
      pwd: parts[2],
      path: path,
    );
  }
}

class _SyncTracker {
  _SyncTracker(this.operation) : _status = SyncStatus.instance;

  final SyncOperation operation;
  final SyncStatus _status;
  String stage = '准备';
  DateTime _lastProgressAt = DateTime.fromMillisecondsSinceEpoch(0);

  void step(String message, {bool isError = false}) {
    _status.addStep(message, isError: isError);
  }

  void progress(String label, int percent) {
    final now = DateTime.now();
    if (now.difference(_lastProgressAt).inMilliseconds < 200) {
      return;
    }
    _lastProgressAt = now;
    _status.updateProgress(label, percent.clamp(0, 100));
  }
}

class Webdav {
  static Future<void> _serial = Future.value();

  static Timer? _uploadDebounce;

  static bool _autoSyncRunning = false;

  /// 串行执行同步任务，避免并发请求互相覆盖或假成功。
  static Future<T> _serialize<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    final previous = _serial;
    _serial = previous.whenComplete(() async {
      try {
        final result = await action();
        if (!completer.isCompleted) {
          completer.complete(result);
        }
      } catch (e, s) {
        if (!completer.isCompleted) {
          completer.completeError(e, s);
        }
      }
    });
    return completer.future;
  }

  /// 数据变更后延迟合并上传（2 秒防抖）。
  static void scheduleUpload({Duration delay = const Duration(seconds: 2)}) {
    if (SyncStatus.instance.autoUploadSuppressed) {
      return;
    }
    if (_WebdavConfig.parse(appdata.settings[45]) == null) {
      return;
    }
    _uploadDebounce?.cancel();
    _uploadDebounce = Timer(delay, () {
      _uploadDebounce = null;
      unawaited(_runScheduledUpload());
    });
  }

  /// 立即执行尚未触发的防抖上传（退出阅读器/切后台时调用）。
  static void flushScheduledUpload() {
    final debounce = _uploadDebounce;
    if (debounce != null && debounce.isActive) {
      debounce.cancel();
      _uploadDebounce = null;
      unawaited(_runScheduledUpload());
    }
  }

  static Future<void> _runScheduledUpload() async {
    if (SyncStatus.instance.autoUploadSuppressed) {
      return;
    }
    final outcome = await uploadData();
    if (!outcome.success) {
      if (App.globalContext != null) {
        showToast(
          message: outcome.toastMessage,
          icon: const Icon(Icons.error_outline),
        );
      }
    }
  }

  static webdav.Client _createClient(_WebdavConfig cfg) {
    final client = webdav.newClient(
      cfg.url,
      user: cfg.user,
      password: cfg.pwd,
      debug: false,
    );
    client.setConnectTimeout(15000);
    client.setSendTimeout(120000);
    client.setReceiveTimeout(180000);
    client.setHeaders({'content-type': 'text/plain'});
    return client;
  }

  static int _nextVersion() {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final local = int.tryParse(appdata.settings[46]) ?? 0;
    return now > local ? now : local + 1;
  }

  static Future<List<webdav.File>> _ensureRemoteDirectory(
    webdav.Client client,
    _WebdavConfig cfg,
    _SyncTracker tracker,
  ) async {
    tracker.stage = '读取远程目录';
    tracker.step('读取远程目录：${cfg.displayPath}');
    try {
      return await client.readDir(cfg.path);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 404 && cfg.hasDirectory) {
        tracker.stage = '创建远程目录';
        tracker.step('远程目录不存在（404），正在自动创建：${cfg.path}');
        await client.mkdirAll(cfg.path);
        tracker.stage = '读取远程目录';
        tracker.step('远程目录已创建：${cfg.path}');
        return await client.readDir(cfg.path);
      }
      rethrow;
    }
  }

  static Future<SyncOutcome> _finishSkipped(
    SyncOperation operation,
    String summary,
    DateTime started, {
    String? version,
  }) async {
    final outcome = SyncOutcome(
      operation: operation,
      success: true,
      skipped: true,
      summary: summary,
      version: version,
      elapsed: DateTime.now().difference(started),
      finishedAt: DateTime.now(),
    );
    await SyncStatus.instance.finish(outcome);
    LogManager.addLog(LogLevel.info, 'Sync', '${operation.label}跳过：$summary');
    return outcome;
  }

  static Future<SyncOutcome> _fail(
    SyncOperation operation,
    Object error,
    StackTrace stack,
    _SyncTracker tracker,
    DateTime started,
  ) async {
    final outcome =
        buildSyncFailureOutcome(operation, error, stack, tracker.stage, started);
    await SyncStatus.instance.finish(outcome);
    return outcome;
  }

  /// 上传本地数据到 WebDAV。失败不会改动本机记录的同步版本号。
  static Future<SyncOutcome> uploadData([String? config]) {
    return _serialize(() => _runUpload(config));
  }

  static Future<SyncOutcome> _runUpload(String? config) async {
    final started = DateTime.now();
    SyncStatus.instance.startOperation(SyncOperation.upload);
    final tracker = _SyncTracker(SyncOperation.upload);
    final outPath = '${App.cachePath}/userdata.picadata';
    try {
      final cfg = _WebdavConfig.parse(config ?? appdata.settings[45]);
      if (cfg == null) {
        return await _finishSkipped(
            SyncOperation.upload, '未配置 WebDAV，已跳过上传', started);
      }
      tracker.stage = '连接服务器';
      tracker.step('目标服务器：${cfg.url}');
      tracker.step('储存路径：${cfg.displayPath}');
      final client = _createClient(cfg);

      tracker.stage = '读取远程目录';
      final files = await _ensureRemoteDirectory(client, cfg, tracker);

      final version = _nextVersion();
      tracker.stage = '导出数据';
      tracker.step('开始导出本地数据（已应用「同步范围」开关）');
      try {
        await exportDataToFile(
          false,
          outPath,
          applySyncScope: true,
          syncVersion: '$version',
        );
      } catch (e) {
        throw SyncStepException(
          '导出本地数据失败',
          detail: '$e',
          suggestion: '请检查设备存储空间；若某个数据库损坏，请查看应用日志',
        );
      }
      final size = await File(outPath).length();
      tracker.step('导出完成：${formatSyncBytes(size)}');

      tracker.stage = '上传同步包';
      final remoteName = cfg.remotePath('$version.picadata');
      tracker.step('开始上传：$remoteName');
      await client.writeFromFile(
        outPath,
        remoteName,
        onProgress: (sent, total) {
          if (total > 0) {
            tracker.progress('上传进度', (sent * 100 / total).round());
          }
        },
      );
      tracker.step('上传完成：$remoteName');

      tracker.stage = '清理旧同步包';
      await _pruneOldPackages(client, cfg, version, files, tracker);

      tracker.stage = '保存本地版本';
      appdata.settings[46] = '$version';
      await appdata.updateSettings(false);
      tracker.step('已记录本机同步版本：v$version');

      final elapsed = DateTime.now().difference(started);
      final outcome = SyncOutcome(
        operation: SyncOperation.upload,
        success: true,
        summary:
            '上传成功：版本 v$version，大小 ${formatSyncBytes(size)}，耗时 ${formatSyncDuration(elapsed)}',
        version: '$version',
        sizeBytes: size,
        elapsed: elapsed,
        finishedAt: DateTime.now(),
      );
      await SyncStatus.instance.finish(outcome);
      LogManager.addLog(LogLevel.info, 'Sync',
          '上传成功：v$version，${formatSyncBytes(size)}，${elapsed.inMilliseconds}ms');
      return outcome;
    } catch (e, s) {
      return await _fail(SyncOperation.upload, e, s, tracker, started);
    } finally {
      try {
        final f = File(outPath);
        if (await f.exists()) {
          await f.delete();
        }
      } catch (_) {}
    }
  }

  static Future<void> _pruneOldPackages(
    webdav.Client client,
    _WebdavConfig cfg,
    int newVersion,
    List<webdav.File> files,
    _SyncTracker tracker,
  ) async {
    final versions = <int>{};
    for (final file in files) {
      final name = file.name;
      if (name == null) continue;
      final base = name.split('.').first;
      final v = int.tryParse(base);
      if (v != null && v != newVersion) {
        versions.add(v);
      }
    }
    final sorted = versions.toList()..sort((a, b) => b.compareTo(a));
    // 保留最新 3 份（含本次上传）
    final toDelete = sorted.skip(2).toList();
    if (toDelete.isEmpty) {
      tracker.step('旧同步包数量正常，无需清理');
      return;
    }
    var deleted = 0;
    for (final v in toDelete) {
      final remote = cfg.remotePath('$v.picadata');
      try {
        await client.remove(remote);
        deleted++;
        tracker.step('已清理旧同步包：$v.picadata');
      } catch (e) {
        LogManager.addLog(
            LogLevel.warning, 'Sync', '清理旧同步包失败：$remote\n$e');
        tracker.step('清理旧同步包 $v 失败（不影响本次上传）：$e', isError: true);
      }
    }
    if (deleted > 0) {
      tracker.step('旧同步包清理完成，共删除 $deleted 份');
    }
  }

  /// 从 WebDAV 下载同步包并导入。
  static Future<SyncOutcome> downloadData([
    String? config,
    bool force = false,
    bool autoRetry = false,
  ]) {
    return _serialize(() => _runDownload(config, force, autoRetry));
  }

  static Future<SyncOutcome> _runDownload(
    String? config,
    bool force,
    bool autoRetry,
  ) async {
    final started = DateTime.now();
    SyncStatus.instance.startOperation(SyncOperation.download);
    final tracker = _SyncTracker(SyncOperation.download);
    try {
      final cfg = _WebdavConfig.parse(config ?? appdata.settings[45]);
      if (cfg == null) {
        return await _finishSkipped(
            SyncOperation.download, '未配置 WebDAV，已跳过同步', started);
      }
      final maxAttempts = autoRetry ? 3 : 1;
      SyncOutcome? last;
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        if (attempt > 1) {
          tracker.step('开始第 ${attempt - 1} 次重试…');
        }
        try {
          last = await _downloadAttempt(cfg, force, tracker, started);
        } catch (e, s) {
          last =
              buildSyncFailureOutcome(SyncOperation.download, e, s, tracker.stage, started);
        }
        if (last.success || !last.retryable || attempt == maxAttempts) {
          if (!last.skipped) {
            await SyncStatus.instance.finish(last);
          }
          return last;
        }
        tracker.step('本次失败：${last.reason ?? last.summary}，1 秒后重试',
            isError: true);
        await Future.delayed(const Duration(seconds: 1));
      }
      return last!;
    } catch (e, s) {
      return await _fail(SyncOperation.download, e, s, tracker, started);
    }
  }

  static Future<SyncOutcome> _downloadAttempt(
    _WebdavConfig cfg,
    bool force,
    _SyncTracker tracker,
    DateTime started,
  ) async {
    tracker.stage = '连接服务器';
    tracker.step('目标服务器：${cfg.url}');
    tracker.step('储存路径：${cfg.displayPath}');
    final client = _createClient(cfg);

    tracker.stage = '读取远程目录';
    final files = await _ensureRemoteDirectory(client, cfg, tracker);
    final versions = <int>[];
    for (final file in files) {
      final name = file.name;
      if (name == null) continue;
      final base = name.split('.').first;
      final v = int.tryParse(base);
      if (v != null && !versions.contains(v)) {
        versions.add(v);
      }
    }
    versions.sort((a, b) => b.compareTo(a));
    if (versions.isEmpty) {
      return await _finishSkipped(
          SyncOperation.download, '远端目录中没有同步包，无需下载', started);
    }
    final remoteVersion = versions.first;
    final localVersion = int.tryParse(appdata.settings[46]) ?? 0;
    tracker.step(
        '远端最新版本：v$remoteVersion（共 ${versions.length} 个同步包）；本机版本：${localVersion > 0 ? 'v$localVersion' : '无'}');
    if (!force) {
      if (remoteVersion == localVersion) {
        return await _finishSkipped(
          SyncOperation.download,
          '已是最新：本地与远端版本均为 v$remoteVersion',
          started,
          version: '$remoteVersion',
        );
      }
      if (remoteVersion < localVersion) {
        return await _finishSkipped(
          SyncOperation.download,
          '远端版本 v$remoteVersion 低于本机版本 v$localVersion，已跳过（如需用远端覆盖请勾选「强制下载」）',
          started,
          version: '$localVersion',
        );
      }
    } else {
      tracker.step('已启用强制下载：忽略版本比较');
    }

    tracker.stage = '下载同步包';
    final remoteFile = cfg.remotePath('$remoteVersion.picadata');
    tracker.step('开始下载：$remoteFile');
    final tmpPath =
        '${App.cachePath}/picadata_${DateTime.now().millisecondsSinceEpoch}.picadata';
    try {
      await client.read2File(
        remoteFile,
        tmpPath,
        onProgress: (received, total) {
          if (total > 0) {
            tracker.progress('下载进度', (received * 100 / total).round());
          }
        },
      );
      final size = await File(tmpPath).length();
      if (size == 0) {
        throw SyncStepException(
          '下载的同步包为空文件（0 字节）',
          detail: remoteFile,
          suggestion: '远端文件可能已损坏，请在另一台设备重新上传',
        );
      }
      tracker.step('下载完成：${formatSyncBytes(size)}');

      tracker.stage = '导入数据';
      tracker.step('开始解压并导入同步包（v$remoteVersion）');
      final result = await importDataDetailed(
        filePath: tmpPath,
        applySyncScope: true,
        checkVersion: false,
      );
      if (!result.success) {
        throw SyncStepException(
          '导入同步包失败',
          detail: result.message,
          suggestion: '同步包可能损坏或与本机数据不兼容；可尝试重新上传，如仍失败请提供技术详情',
        );
      }
      if (result.skipped) {
        return await _finishSkipped(
          SyncOperation.download,
          '跳过导入：${result.message}',
          started,
          version: '$remoteVersion',
        );
      }
      if (appdata.settings[46] != '$remoteVersion') {
        appdata.settings[46] = '$remoteVersion';
        await appdata.updateSettings(false);
      }
      tracker.step(
          '历史记录合并：新增 ${result.historyAdded}，更新 ${result.historyUpdated}，未变化 ${result.historySkipped}');

      final elapsed = DateTime.now().difference(started);
      final outcome = SyncOutcome(
        operation: SyncOperation.download,
        success: true,
        summary:
            '同步完成：版本 v$remoteVersion，历史新增 ${result.historyAdded}、更新 ${result.historyUpdated}，耗时 ${formatSyncDuration(elapsed)}',
        version: '$remoteVersion',
        sizeBytes: size,
        elapsed: elapsed,
        historyAdded: result.historyAdded,
        historyUpdated: result.historyUpdated,
        historySkipped: result.historySkipped,
        finishedAt: DateTime.now(),
      );
      LogManager.addLog(
        LogLevel.info,
        'Sync',
        '下载导入成功：v$remoteVersion，历史新增 ${result.historyAdded}、更新 ${result.historyUpdated}、未变化 ${result.historySkipped}，'
            '${formatSyncBytes(size)}，${elapsed.inMilliseconds}ms',
      );
      return outcome;
    } finally {
      try {
        final tmp = File(tmpPath);
        if (await tmp.exists()) {
          await tmp.delete();
        }
      } catch (_) {}
    }
  }

  /// 数据同步页「显示同步过程与结果」开关（设置 114，随同步包同步）。
  static bool get showSyncDialog =>
      appdata.settings.length <= 114 || appdata.settings[114] != '0';

  /// 启动/回到前台时的自动同步。
  ///
  /// 开启「显示同步过程与结果」时弹出带步骤明细的进度弹窗，结束后保留结果由用户确定；
  /// 关闭时在后台静默执行，成功/无变化不提示，失败仍弹出详细错误对话框。
  static Future<void> syncData() async {
    if (_autoSyncRunning) {
      return;
    }
    if (_WebdavConfig.parse(appdata.settings[45]) == null) {
      return;
    }
    final context = App.globalContext;
    if (context == null) {
      return;
    }
    _autoSyncRunning = true;
    try {
      if (showSyncDialog) {
        final controller = showSyncProgressDialog(context);
        final outcome = await downloadData(null, false, true);
        if (controller.hidden && App.globalContext != null) {
          showToast(
            message: outcome.toastMessage,
            icon: Icon(outcome.success
                ? Icons.cloud_done_outlined
                : Icons.error_outline),
          );
        }
      } else {
        final outcome = await downloadData(null, false, true);
        if (!outcome.success && App.globalContext != null) {
          try {
            await showSyncResultDialog(App.globalContext!, outcome);
          } catch (e) {
            LogManager.addLog(
                LogLevel.warning, 'Sync', '显示同步失败详情弹窗失败：$e');
          }
        }
      }
    } finally {
      _autoSyncRunning = false;
    }
  }
}

class SyncStepException implements Exception {
  SyncStepException(this.title, {this.detail, this.suggestion});

  final String title;
  final String? detail;
  final String? suggestion;

  @override
  String toString() => detail == null || detail!.isEmpty ? title : '$title：$detail';
}

/// 根据异常生成失败结果（同时写入日志），不修改同步状态。
SyncOutcome buildSyncFailureOutcome(
  SyncOperation operation,
  Object error,
  StackTrace stack,
  String stage,
  DateTime started,
) {
  final SyncErrorInfo info;
  if (error is SyncStepException) {
    info = SyncErrorInfo(
      reason: error.title,
      detail: error.detail ?? error.toString(),
      suggestion: error.suggestion,
    );
  } else {
    info = classifySyncError(error, stack);
  }
  final outcome = SyncOutcome(
    operation: operation,
    success: false,
    summary: '${operation.shortLabel}失败：${info.reason}',
    reason: info.reason,
    suggestion: info.suggestion,
    detail: info.detail,
    stage: stage,
    httpStatus: info.httpStatus,
    elapsed: DateTime.now().difference(started),
    finishedAt: DateTime.now(),
    retryable: info.retryable,
  );
  LogManager.addLog(
    LogLevel.error,
    'Sync',
    '${operation.label}失败 [阶段=$stage] ${info.reason}\n'
        '建议：${info.suggestion ?? '-'}\n'
        '详情：${info.detail}\n'
        '$stack',
  );
  return outcome;
}
