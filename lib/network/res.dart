import 'package:flutter/cupertino.dart';
import 'package:pica_comic/utils/error_message.dart';

@immutable
class Res<T> {
  /// 原始错误文本（英文技术异常或已是中文的业务提示）
  final String? _rawError;

  /// 面向用户的错误信息：英文/技术性异常会自动转成中文的「原因/可能原因/建议/原始错误」，
  /// 已是中文的错误或内部哨兵值（如 "Content Warning"）原样返回。
  String? get errorMessage {
    final raw = _rawError;
    if (raw == null) return null;
    return humanizeErrorText(raw);
  }

  String get errorMessageWithoutNull => errorMessage ?? "未知错误（没有可用的错误信息）";

  /// data
  final T? _data;

  /// is there an error
  bool get error => errorMessage != null;

  /// whether succeed
  bool get success => !error;

  /// data
  ///
  /// must be called when no error happened
  T get data => _data ?? (throw Exception(errorMessage));

  /// get data, or null if there is an error
  T? get dataOrNull => _data;

  final dynamic subData;

  @override
  String toString() => _data.toString();

  Res.fromErrorRes(Res another, {this.subData})
      : _data = null,
        _rawError = another._rawError ?? "未知错误（没有可用的错误信息）";

  /// network result
  const Res(this._data, {String? errorMessage, this.subData})
      : _rawError = errorMessage;

  const Res.error(String err)
      : _data = null,
        subData = null,
        _rawError = err;
}
