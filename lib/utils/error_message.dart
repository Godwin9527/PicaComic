/// 统一的中文错误信息转换。
///
/// 目标：所有面向用户的报错都给出中文的「原因 / 可能原因 / 建议」，
/// 同时保留原始技术错误（`原始错误：...`）便于排查；已经是中文的错误原样返回。
library;

import 'dart:io';

final RegExp _cjk = RegExp(r'[\u4e00-\u9fff]');

bool _hasCjk(String s) => _cjk.hasMatch(s);

String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

class _ErrInfo {
  const _ErrInfo({
    required this.reason,
    required this.cause,
    required this.suggestion,
  });

  final String reason;
  final String? cause;
  final String suggestion;
}

String _render(String raw, _ErrInfo info, bool detailed) {
  if (!detailed) {
    final buffer = StringBuffer('原因：${info.reason}');
    if (info.cause != null) {
      buffer.write('（${info.cause}）');
    }
    buffer.write('；建议：${info.suggestion}');
    return buffer.toString();
  }
  final buffer = StringBuffer('原因：${info.reason}\n');
  if (info.cause != null) {
    buffer.write('可能原因：${info.cause}\n');
  }
  buffer.write('建议：${info.suggestion}\n');
  buffer.write('原始错误：${_collapse(raw)}');
  return buffer.toString();
}

/// 把面向用户的错误对象转为中文详细说明。
///
/// [detailed] 为 true（默认）时输出多行：原因 / 可能原因 / 建议 / 原始错误；
/// 为 false 时输出单行（适合 Toast）。
String describeError(Object? error, {bool detailed = true}) {
  if (error == null) {
    return '未知错误（没有可用的错误信息）';
  }
  if (error is String) {
    return humanizeErrorText(error, detailed: detailed);
  }
  // DioException 等带有 response/type 的异常，toString 已包含足够信息，
  // 这里直接解析文本；若本身是中文错误信息则原样返回。
  return humanizeErrorText(error.toString(), detailed: detailed);
}

/// 把英文/技术性的错误文本转为中文详细说明；无法识别且不像技术错误时原样返回。
String humanizeErrorText(String raw, {bool detailed = true}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return raw;
  }
  if (_hasCjk(trimmed)) {
    return trimmed;
  }

  final lower = trimmed.toLowerCase();
  final info = _classify(lower, trimmed);
  if (info == null) {
    // 非技术性英文短文本（如内部哨兵值），保持原样，避免破坏调用方判断
    return trimmed;
  }
  return _render(trimmed, info, detailed);
}

_ErrInfo? _classify(String lower, String raw) {
  // ---------- 网络握手 / TLS / 证书 ----------
  if (lower.contains('handshake') ||
      lower.contains('tls') ||
      lower.contains('ssl') ||
      (lower.contains('certificate') &&
          (lower.contains('fail') ||
              lower.contains('invalid') ||
              lower.contains('verify') ||
              lower.contains('expired') ||
              lower.contains('reject')))) {
    final isCert = lower.contains('certificate') &&
        (lower.contains('fail') ||
            lower.contains('invalid') ||
            lower.contains('verify') ||
            lower.contains('expired') ||
            lower.contains('reject'));
    if (isCert) {
      return const _ErrInfo(
        reason: 'HTTPS 证书校验失败',
        cause: '系统时间不正确、代理软件劫持 HTTPS 证书，或目标站点证书已异常',
        suggestion: '检查系统时间是否准确；关闭或更换代理的 HTTPS 解密/证书功能后重试',
      );
    }
    return const _ErrInfo(
      reason: '网络在 HTTPS 握手阶段被中断（TLS 握手失败）',
      cause: '代理/VPN 节点不稳定或中途断开连接，或网络/防火墙拦截了到目标站点的加密连接；也可能是目标站点临时不可达或请求过于频繁。通常不是账号或漫画源本身的问题',
      suggestion: '检查并切换代理节点后重试；关闭或重开代理；稍等片刻再试。若仅该站点失败，多为网络环境问题，可导出日志进一步排查',
    );
  }

  // ---------- DNS ----------
  if (lower.contains('failed host lookup') ||
      lower.contains('getaddrinfo') ||
      lower.contains('nodename nor servname') ||
      lower.contains('no address associated with hostname')) {
    return const _ErrInfo(
      reason: '域名解析失败（无法找到服务器地址）',
      cause: '当前网络无法解析该站点域名，可能是断网、代理未开启或 DNS 被污染/拦截',
      suggestion: '检查网络连接与代理设置（开启或关闭代理后再试），必要时更换 DNS 或网络环境',
    );
  }

  // ---------- 连接被拒绝 ----------
  if (lower.contains('connection refused') ||
      lower.contains('errno = 111') ||
      lower.contains('os error: connection refused')) {
    return const _ErrInfo(
      reason: '服务器拒绝连接',
      cause: '目标站点可能正在维护、暂时不可用，或被网络/代理拦截',
      suggestion: '稍后重试；检查代理设置；如只在该站点出现，通常是站点或网络问题',
    );
  }

  // ---------- 连接中断/重置 ----------
  if (lower.contains('connection reset') ||
      lower.contains('connection closed') ||
      lower.contains('connection terminated') ||
      lower.contains('broken pipe') ||
      lower.contains('software caused connection abort') ||
      lower.contains('connection aborted') ||
      lower.contains('closed before full header')) {
    return const _ErrInfo(
      reason: '网络连接被中断',
      cause: '网络或代理不稳定、连接被中途断开，或目标站点/防火墙中断了请求',
      suggestion: '检查网络与代理后重试；稍后再试；若频繁出现可切换代理节点或网络',
    );
  }

  // ---------- 超时 ----------
  if (lower.contains('timeout') ||
      lower.contains('timed out') ||
      lower.contains('connectiontimeout') ||
      lower.contains('receivetimeout') ||
      lower.contains('sendtimeout')) {
    return const _ErrInfo(
      reason: '网络请求超时',
      cause: '网络较慢、代理延迟过高，或目标站点长时间没有响应',
      suggestion: '检查网络与代理后重试；稍后再试；可尝试切换网络或节点',
    );
  }

  // ---------- HTTP 状态码 ----------
  final status = _extractStatus(lower);
  if (status != null) {
    final extra = _statusInfo(status);
    return _ErrInfo(
      reason: '服务器返回异常（HTTP $status）',
      cause: extra.$1,
      suggestion: extra.$2,
    );
  }
  if (lower.contains('bad response') ||
      lower.contains('invalid status code') ||
      lower.contains('status code')) {
    return const _ErrInfo(
      reason: '服务器返回了异常响应',
      cause: '目标站点返回了非预期的状态码或错误页面（可能被防火墙/Cloudflare 拦截、需要登录，或站点改版）',
      suggestion: '稍后重试；检查是否需要重新登录；若持续失败可导出日志进一步排查',
    );
  }

  // ---------- Cloudflare / 验证 ----------
  if (lower.contains('cloudflare') ||
      lower.contains('challenge') && lower.contains('cf')) {
    return const _ErrInfo(
      reason: '被站点防护（Cloudflare 等）拦截',
      cause: '站点要求完成人机验证，或当前网络出口被判定为异常流量',
      suggestion: '在站点页面完成验证/重新登录后重试；切换网络或节点；稍后再试',
    );
  }

  // ---------- 登录 ----------
  if (lower.contains('login required') ||
      lower.contains('not logged in') ||
      lower.contains('login expired') ||
      lower.contains('unauthorized') ||
      lower.contains('please login')) {
    return const _ErrInfo(
      reason: '未登录或登录状态已过期',
      cause: '账号未登录、登录凭证（Cookie/token）失效，或站点要求重新验证',
      suggestion: '前往「账号与登录」重新登录该漫画源后重试',
    );
  }

  // ---------- 空数据 ----------
  if (lower.contains('empty data') ||
      lower.contains('no data') ||
      lower.contains('data is empty')) {
    return const _ErrInfo(
      reason: '未获取到有效数据',
      cause: '站点没有返回内容（可能无结果、需要登录、被拦截，或站点页面结构已变化）',
      suggestion: '稍后重试；检查是否已登录；若该源其他功能也异常，可能是站点改版，请反馈日志',
    );
  }

  // ---------- 解析/类型错误 ----------
  if (lower.contains('formatexception') ||
      lower.contains('jsonexception') ||
      lower.contains('unexpected character') ||
      lower.contains('failed to parse') ||
      lower.contains('is not a subtype') ||
      lower.contains('typeerror') ||
      lower.contains('null check operator') ||
      lower.contains('nosuchelement') ||
      lower.contains('rangeerror') ||
      lower.contains('index out of range') ||
      lower.contains('cannot be cast')) {
    return const _ErrInfo(
      reason: '数据解析失败',
      cause: '目标站点返回了异常页面（验证码/错误页/改版），或返回格式与应用预期不一致',
      suggestion: '稍后重试；确认已登录且站点可正常访问；若持续出现，可能是站点改版，请导出日志反馈',
    );
  }

  // ---------- 文件系统 ----------
  if (lower.contains('filesystemexception') ||
      lower.contains('pathnotfoundexception') ||
      lower.contains('no such file or directory') ||
      lower.contains('permission denied') ||
      lower.contains('os error: permission')) {
    return const _ErrInfo(
      reason: '文件读写失败',
      cause: '目标路径不存在、没有读写权限，或磁盘空间不足',
      suggestion: '检查存储路径、存储权限与剩余空间后重试',
    );
  }

  // ---------- 取消 ----------
  if (lower.contains('dioexceptiontype.cancel') ||
      lower.contains('request cancelled') ||
      lower.contains('request canceled') ||
      lower.contains('operation was cancelled')) {
    return const _ErrInfo(
      reason: '请求已取消',
      cause: '页面已关闭或操作被手动中断',
      suggestion: '重新操作即可',
    );
  }

  // ---------- 通用网络 ----------
  if (lower.contains('socketexception') ||
      lower.contains('dioexception') ||
      lower.contains('network is unreachable') ||
      lower.contains('failed to connect') ||
      lower.contains('connection error') ||
      lower.contains('network error') ||
      lower.contains('clientexception')) {
    return const _ErrInfo(
      reason: '网络请求失败',
      cause: '网络不可用、代理设置不当，或目标站点无法访问',
      suggestion: '检查网络与代理设置后重试；稍后再试；若仅该站点失败多为网络环境问题',
    );
  }

  // ---------- 其他技术异常 ----------
  if (lower.contains('exception') ||
      lower.contains('error:') ||
      lower.contains('error occurred') ||
      lower.contains('stacktrace')) {
    return const _ErrInfo(
      reason: '操作失败（技术性错误）',
      cause: '程序处理数据或调用接口时出现未预期的问题',
      suggestion: '重试一次；若反复出现，请导出日志反馈以便定位',
    );
  }

  return null;
}

int? _extractStatus(String lower) {
  final patterns = <RegExp>[
    RegExp(r'status code[^0-9]{0,12}(\d{3})'),
    RegExp(r'statuscode[^0-9]{0,8}(\d{3})'),
    RegExp(r'status[^0-9]{0,4}(\d{3})'),
    RegExp(r'http[^0-9]{0,4}(\d{3})'),
    RegExp(r'code[^0-9]{0,4}(\d{3})'),
  ];
  for (final p in patterns) {
    final m = p.firstMatch(lower);
    if (m != null) {
      final v = int.tryParse(m.group(1)!);
      if (v != null && v >= 100 && v <= 599) return v;
    }
  }
  return null;
}

(String, String) _statusInfo(int status) {
  switch (status) {
    case 400:
      return ('请求参数不被服务器接受', '稍后重试；若持续失败可能是接口变化，请反馈日志');
    case 401:
      return ('未登录或登录凭证失效（401）', '重新登录该漫画源账号后重试');
    case 403:
      return ('服务器拒绝访问（403）', '可能被站点防护（Cloudflare/防火墙）拦截、需要登录，或当前网络/IP 被限制；尝试重新登录、切换网络或节点后重试');
    case 404:
      return ('请求的内容不存在（404）', '资源可能已下架或链接失效，返回上一页重试');
    case 405:
      return ('服务器不支持该请求方式（405）', '可能是站点接口变化，请反馈日志');
    case 408:
      return ('服务器等待请求超时（408）', '网络较慢或代理延迟高，稍后重试');
    case 429:
      return ('请求过于频繁，被服务器限流（429）', '稍等几分钟再试，避免短时间大量请求');
    case 451:
      return ('内容因地区/合规限制不可用（451）', '切换网络或节点后再试');
    case 500:
      return ('服务器内部错误（500）', '目标站点服务端异常，稍后重试');
    case 502:
    case 503:
    case 504:
      return ('服务器暂时不可用（$status）', '站点维护或网络网关异常，稍后重试；也可切换网络或节点');
    default:
      return ('服务器返回了非预期状态码（$status）', '稍后重试；若持续失败请导出日志反馈');
  }
}

/// 判断是否为网络类异常（供需要区分网络错误与逻辑错误的调用方使用）。
bool isNetworkError(Object? error) {
  if (error == null) return false;
  if (error is SocketException || error is HttpException || error is HandshakeException) {
    return true;
  }
  final text = error.toString().toLowerCase();
  return text.contains('dioexception') ||
      text.contains('socketexception') ||
      text.contains('handshake') ||
      text.contains('timeout') ||
      text.contains('connection');
}
