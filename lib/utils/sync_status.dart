/// 数据同步的状态记录与错误归类。
///
/// 这里集中保存最近一次同步的结果、步骤明细、错误翻译，供同步页面与启动同步弹窗展示。
/// 同步状态写在本地 `sync_status.json`，不进入同步包。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pica_comic/foundation/app.dart';

enum SyncOperation { upload, download }

extension SyncOperationLabel on SyncOperation {
  String get label {
    switch (this) {
      case SyncOperation.upload:
        return '上传数据';
      case SyncOperation.download:
        return '下载数据';
    }
  }

  String get shortLabel {
    switch (this) {
      case SyncOperation.upload:
        return '上传';
      case SyncOperation.download:
        return '下载';
    }
  }
}

String formatSyncTime(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

String formatClock(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

String formatSyncDuration(Duration d) {
  if (d.inSeconds < 1) {
    return '${d.inMilliseconds} ms';
  }
  if (d.inMinutes < 1) {
    final s = d.inMilliseconds / 1000;
    return '${s.toStringAsFixed(1)} 秒';
  }
  return '${d.inMinutes} 分 ${d.inSeconds % 60} 秒';
}

String formatSyncBytes(int size) {
  if (size < 1024) {
    return '$size B';
  } else if (size < 1024 * 1024) {
    return '${(size / 1024).toStringAsFixed(2)} KB';
  } else if (size < 1024 * 1024 * 1024) {
    return '${(size / 1024 / 1024).toStringAsFixed(2)} MB';
  }
  return '${(size / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

class SyncStep {
  SyncStep({
    required this.time,
    required this.message,
    this.isError = false,
    this.isProgress = false,
  });

  final DateTime time;
  String message;
  final bool isError;
  final bool isProgress;

  Map<String, dynamic> toJson() => {
        'time': time.millisecondsSinceEpoch,
        'message': message,
        'error': isError,
      };

  factory SyncStep.fromJson(Map<String, dynamic> json) => SyncStep(
        time: DateTime.fromMillisecondsSinceEpoch(
            (json['time'] as num?)?.toInt() ?? 0),
        message: json['message']?.toString() ?? '',
        isError: json['error'] == true,
      );
}

class SyncOutcome {
  SyncOutcome({
    required this.operation,
    required this.success,
    this.skipped = false,
    required this.summary,
    this.reason,
    this.suggestion,
    this.detail,
    this.stage,
    this.httpStatus,
    this.version,
    this.sizeBytes,
    required this.elapsed,
    this.historyAdded,
    this.historyUpdated,
    this.historySkipped,
    required this.finishedAt,
    this.retryable = false,
  });

  final SyncOperation operation;
  final bool success;

  /// 本次同步没有需要处理的内容（例如已是最新、远端没有同步包、未配置 WebDAV）。
  final bool skipped;

  /// 一行结果摘要，用于 toast 和列表展示。
  final String summary;

  /// 失败原因（中文，含错误码）。
  final String? reason;

  /// 处理建议。
  final String? suggestion;

  /// 技术详情（异常原文）。
  final String? detail;

  /// 失败发生的阶段。
  final String? stage;

  final int? httpStatus;
  final String? version;
  final int? sizeBytes;
  final Duration elapsed;
  final int? historyAdded;
  final int? historyUpdated;
  final int? historySkipped;
  final DateTime finishedAt;
  final bool retryable;

  String get toastMessage {
    if (success) {
      return summary;
    }
    return summary;
  }

  Map<String, dynamic> toJson() => {
        'operation': operation.name,
        'success': success,
        'skipped': skipped,
        'summary': summary,
        'reason': reason,
        'suggestion': suggestion,
        'detail': detail,
        'stage': stage,
        'httpStatus': httpStatus,
        'version': version,
        'sizeBytes': sizeBytes,
        'elapsedMs': elapsed.inMilliseconds,
        'historyAdded': historyAdded,
        'historyUpdated': historyUpdated,
        'historySkipped': historySkipped,
        'finishedAt': finishedAt.millisecondsSinceEpoch,
        'retryable': retryable,
      };

  factory SyncOutcome.fromJson(Map<String, dynamic> json) => SyncOutcome(
        operation: json['operation'] == SyncOperation.upload.name
            ? SyncOperation.upload
            : SyncOperation.download,
        success: json['success'] == true,
        skipped: json['skipped'] == true,
        summary: json['summary']?.toString() ?? '',
        reason: json['reason']?.toString(),
        suggestion: json['suggestion']?.toString(),
        detail: json['detail']?.toString(),
        stage: json['stage']?.toString(),
        httpStatus: (json['httpStatus'] as num?)?.toInt(),
        version: json['version']?.toString(),
        sizeBytes: (json['sizeBytes'] as num?)?.toInt(),
        elapsed: Duration(milliseconds: (json['elapsedMs'] as num?)?.toInt() ?? 0),
        historyAdded: (json['historyAdded'] as num?)?.toInt(),
        historyUpdated: (json['historyUpdated'] as num?)?.toInt(),
        historySkipped: (json['historySkipped'] as num?)?.toInt(),
        finishedAt: DateTime.fromMillisecondsSinceEpoch(
            (json['finishedAt'] as num?)?.toInt() ?? 0),
        retryable: json['retryable'] == true,
      );

  String toReport(List<SyncStep> steps) {
    final b = StringBuffer();
    b.writeln('===== 数据同步报告 =====');
    b.writeln('操作：${operation.label}');
    b.writeln('结果：${success ? (skipped ? '已跳过' : '成功') : '失败'}');
    b.writeln('摘要：$summary');
    b.writeln('时间：${formatSyncTime(finishedAt)}');
    b.writeln('耗时：${formatSyncDuration(elapsed)}');
    if (stage != null && stage!.isNotEmpty) b.writeln('阶段：$stage');
    if (httpStatus != null) b.writeln('HTTP 状态：$httpStatus');
    if (version != null) b.writeln('版本：v$version');
    if (sizeBytes != null) b.writeln('大小：${formatSyncBytes(sizeBytes!)}');
    if (historyAdded != null ||
        historyUpdated != null ||
        historySkipped != null) {
      b.writeln(
          '历史合并：新增 ${historyAdded ?? 0}，更新 ${historyUpdated ?? 0}，未变化 ${historySkipped ?? 0}');
    }
    if (reason != null && reason!.isNotEmpty) b.writeln('原因：$reason');
    if (suggestion != null && suggestion!.isNotEmpty) {
      b.writeln('建议：$suggestion');
    }
    if (detail != null && detail!.isNotEmpty) {
      b.writeln('技术详情：$detail');
    }
    if (steps.isNotEmpty) {
      b.writeln('--- 步骤明细 ---');
      for (final s in steps) {
        b.writeln('${formatClock(s.time)} ${s.isError ? '[错误] ' : ''}${s.message}');
      }
    }
    return b.toString();
  }
}

class SyncSnapshot {
  const SyncSnapshot({
    this.running = false,
    this.operation,
    this.steps = const [],
    this.outcome,
  });

  final bool running;
  final SyncOperation? operation;
  final List<SyncStep> steps;
  final SyncOutcome? outcome;

  SyncSnapshot copyWith({
    bool? running,
    SyncOperation? operation,
    List<SyncStep>? steps,
    SyncOutcome? outcome,
    bool clearOutcome = false,
  }) {
    return SyncSnapshot(
      running: running ?? this.running,
      operation: operation ?? this.operation,
      steps: steps ?? this.steps,
      outcome: clearOutcome ? null : (outcome ?? this.outcome),
    );
  }
}

class SyncStatus {
  SyncStatus._();

  static final SyncStatus instance = SyncStatus._();

  final ValueNotifier<SyncSnapshot> notifier =
      ValueNotifier(const SyncSnapshot());

  final List<SyncStep> _steps = [];
  bool _running = false;
  SyncOperation? _operation;
  bool _loaded = false;
  int _suppressDepth = 0;

  bool get autoUploadSuppressed => _suppressDepth > 0;

  void beginSuppressAutoUpload() {
    _suppressDepth++;
  }

  void endSuppressAutoUpload() {
    if (_suppressDepth > 0) {
      _suppressDepth--;
    }
  }

  SyncSnapshot get snapshot => notifier.value;

  void _emit() {
    notifier.value = SyncSnapshot(
      running: _running,
      operation: _operation,
      steps: List<SyncStep>.unmodifiable(_steps),
      outcome: _running ? null : notifier.value.outcome,
    );
  }

  /// 读取上次持久化的同步状态。
  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    if (_running) return;
    try {
      final file = _statusFile();
      if (file == null || !file.existsSync()) return;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return;
      final outcomeRaw = decoded['outcome'];
      final stepsRaw = decoded['steps'];
      final steps = <SyncStep>[];
      if (stepsRaw is List) {
        for (final item in stepsRaw) {
          if (item is Map) {
            steps.add(SyncStep.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      SyncOutcome? outcome;
      if (outcomeRaw is Map) {
        outcome = SyncOutcome.fromJson(Map<String, dynamic>.from(outcomeRaw));
      }
      if (_running) return;
      notifier.value = SyncSnapshot(
        running: false,
        operation: outcome?.operation,
        steps: List<SyncStep>.unmodifiable(steps),
        outcome: outcome,
      );
    } catch (_) {
      // 状态文件损坏时忽略，等待下一次同步覆盖
    }
  }

  File? _statusFile() {
    try {
      return File('${App.dataPath}/sync_status.json');
    } catch (_) {
      return null;
    }
  }

  void startOperation(SyncOperation operation) {
    _running = true;
    _operation = operation;
    _steps.clear();
    notifier.value = SyncSnapshot(
      running: true,
      operation: operation,
      steps: const [],
      outcome: null,
    );
  }

  void addStep(String message, {bool isError = false}) {
    if (!_running) return;
    _steps.add(SyncStep(
      time: DateTime.now(),
      message: message,
      isError: isError,
    ));
    if (_steps.length > 100) {
      _steps.removeRange(0, _steps.length - 100);
    }
    _emit();
  }

  /// 更新进度类步骤：替换最后一个进度步骤，避免步骤列表被进度刷屏。
  void updateProgress(String label, int percent) {
    if (!_running) return;
    final message = '$label $percent%';
    if (_steps.isNotEmpty && _steps.last.isProgress) {
      _steps.last.message = message;
    } else {
      _steps.add(SyncStep(
        time: DateTime.now(),
        message: message,
        isProgress: true,
      ));
    }
    _emit();
  }

  Future<void> finish(SyncOutcome outcome) async {
    _running = false;
    _operation = outcome.operation;
    final steps = List<SyncStep>.from(_steps);
    notifier.value = SyncSnapshot(
      running: false,
      operation: outcome.operation,
      steps: List<SyncStep>.unmodifiable(steps),
      outcome: outcome,
    );
    try {
      final file = _statusFile();
      if (file != null) {
        file.writeAsStringSync(jsonEncode({
          'outcome': outcome.toJson(),
          'steps': steps.map((e) => e.toJson()).toList(),
        }));
      }
    } catch (_) {
      // 状态写入失败不影响同步结果
    }
  }
}

class SyncErrorInfo {
  const SyncErrorInfo({
    required this.reason,
    required this.detail,
    this.suggestion,
    this.httpStatus,
    this.retryable = false,
  });

  final String reason;
  final String detail;
  final String? suggestion;
  final int? httpStatus;
  final bool retryable;
}

SyncErrorInfo classifySyncError(Object error, [StackTrace? stack]) {
  final detail = error.toString();
  if (error is DioException) {
    final status = error.response?.statusCode;
    if (status != null) {
      final statusMessage = error.response?.statusMessage;
      final extra = statusMessage == null || statusMessage.isEmpty
          ? ''
          : ' ${statusMessage.trim()}';
      switch (status) {
        case 401:
          return SyncErrorInfo(
            reason: 'WebDAV 认证失败（401 Unauthorized）',
            suggestion: '用户名或密码错误；坚果云需使用「应用密码」而非登录密码',
            detail: detail,
            httpStatus: status,
          );
        case 403:
          return SyncErrorInfo(
            reason: 'WebDAV 拒绝访问（403 Forbidden）',
            suggestion: '账号无权限或使用了不支持的请求方式，请检查应用密码与目录权限',
            detail: detail,
            httpStatus: status,
          );
        case 404:
          return SyncErrorInfo(
            reason: '远程目录或文件不存在（404 Not Found）',
            suggestion: '请检查「储存路径」是否存在；自动创建目录失败时请确认父目录权限',
            detail: detail,
            httpStatus: status,
          );
        case 405:
          return SyncErrorInfo(
            reason: '服务器不支持该操作（405 Method Not Allowed）',
            suggestion: '请确认 URL 填写的是 WebDAV 目录地址',
            detail: detail,
            httpStatus: status,
          );
        case 409:
          return SyncErrorInfo(
            reason: '远程路径冲突（409 Conflict）',
            suggestion: '父目录不存在或储存路径非法',
            detail: detail,
            httpStatus: status,
          );
        case 423:
          return SyncErrorInfo(
            reason: '远程资源被锁定（423 Locked）',
            suggestion: '稍后重试，或检查是否有其他客户端正在写入',
            detail: detail,
            httpStatus: status,
          );
        case 429:
          return SyncErrorInfo(
            reason: '请求过于频繁被服务器限流（429 Too Many Requests）',
            suggestion: '坚果云免费版有请求频率限制，请稍后再试',
            detail: detail,
            httpStatus: status,
            retryable: true,
          );
        case 500:
          return SyncErrorInfo(
            reason: 'WebDAV 服务器内部错误（500 Internal Server Error）',
            suggestion: '服务端异常，稍后重试',
            detail: detail,
            httpStatus: status,
            retryable: true,
          );
        case 502:
        case 503:
        case 504:
          return SyncErrorInfo(
            reason: 'WebDAV 服务器暂时不可用（HTTP $status$extra）',
            suggestion: '可能是网络波动或坚果云流量/频率限制，稍后重试',
            detail: detail,
            httpStatus: status,
            retryable: true,
          );
        default:
          return SyncErrorInfo(
            reason: 'WebDAV 请求失败（HTTP $status$extra）',
            suggestion: '请检查服务器状态与账号配置',
            detail: detail,
            httpStatus: status,
            retryable: status >= 500,
          );
      }
    }
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return SyncErrorInfo(
          reason: '网络请求超时',
          suggestion: '请检查网络连接、代理设置或稍后重试',
          detail: detail,
          retryable: true,
        );
      case DioExceptionType.connectionError:
        return SyncErrorInfo(
          reason: '无法连接到 WebDAV 服务器',
          suggestion: '请检查网络、URL 是否正确，以及代理是否拦截',
          detail: detail,
          retryable: true,
        );
      case DioExceptionType.badCertificate:
        return SyncErrorInfo(
          reason: 'HTTPS 证书校验失败',
          suggestion: '请检查系统时间、网络代理或服务器证书',
          detail: detail,
        );
      case DioExceptionType.cancel:
        return SyncErrorInfo(
          reason: '请求已被取消',
          detail: detail,
        );
      default:
        break;
    }
    final inner = error.error;
    if (inner != null) {
      final innerInfo = classifySyncError(inner);
      return SyncErrorInfo(
        reason: innerInfo.reason,
        suggestion: innerInfo.suggestion,
        detail: detail,
        httpStatus: innerInfo.httpStatus,
        retryable: innerInfo.retryable,
      );
    }
    return SyncErrorInfo(
      reason: '网络请求失败',
      detail: detail,
      retryable: true,
    );
  }
  if (error is SocketException) {
    final osMessage = error.osError?.message;
    return SyncErrorInfo(
      reason: '网络连接失败（无法访问服务器）',
      suggestion: '请检查网络连接、代理设置或域名解析',
      detail: osMessage == null ? detail : '$detail（$osMessage）',
      retryable: true,
    );
  }
  if (error is HandshakeException || error is TlsException) {
    return SyncErrorInfo(
      reason: 'HTTPS/TLS 握手失败',
      suggestion: '请检查系统时间、网络代理或服务器证书',
      detail: detail,
    );
  }
  if (error is TimeoutException) {
    return SyncErrorInfo(
      reason: '操作超时',
      suggestion: '请检查网络连接后重试',
      detail: detail,
      retryable: true,
    );
  }
  if (error is FileSystemException) {
    return SyncErrorInfo(
      reason: '本地文件读写失败',
      suggestion: '请检查设备存储空间与应用存储权限',
      detail: detail,
    );
  }
  if (error is FormatException) {
    return SyncErrorInfo(
      reason: '数据格式错误（同步包或配置解析失败）',
      suggestion: '请确认同步包未损坏；必要时重新上传',
      detail: detail,
    );
  }
  if (error is HttpException) {
    return SyncErrorInfo(
      reason: '网络请求异常',
      detail: detail,
      retryable: true,
    );
  }
  return SyncErrorInfo(
    reason: '未知错误',
    detail: detail,
  );
}
