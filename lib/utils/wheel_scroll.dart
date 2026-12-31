import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pica_comic/base.dart';

/// 界面滚轮滚动倍率（settings[122]，0.2×–5.0×，默认 1.0×）。
///
/// 作用于除阅读器连续阅读区域外的所有可滚动界面元素。
double currentInterfaceWheelMultiplier() {
  if (appdata.settings.length <= 122) return 1.0;
  final v = double.tryParse(appdata.settings[122].trim());
  if (v == null || v <= 0) return 1.0;
  return v.clamp(0.2, 5.0).toDouble();
}

/// 标记「由阅读器自己处理滚轮倍率（settings[120]）」的区域。
///
/// 全局界面滚轮倍率包装器会跳过该区域内的滚动，避免与阅读器倍率叠加。
class ReaderWheelArea extends InheritedWidget {
  const ReaderWheelArea({super.key, required super.child});

  static bool contains(BuildContext context) {
    return context.getInheritedWidgetOfExactType<ReaderWheelArea>() != null;
  }

  @override
  bool updateShouldNotify(ReaderWheelArea oldWidget) => false;
}

class _WheelAdjustment {
  _WheelAdjustment(this.rawDelta);

  final double rawDelta;
  ScrollPosition? position;
  double? anchorPixels;
  double? appliedDelta;
}

/// 全局界面滚轮倍率包装器。
///
/// 原理：内层 [Scrollable] 通过 `PointerSignalResolver` 先按原始 delta 滚动；
/// 本包装器在事件分发结束后的微任务中按 `原始 delta × 倍率` 修正滚动位置，
/// 不影响拖动、触控板惯性、Ctrl+滚轮缩放以及横向滚动。
class GlobalWheelScrollMultiplier extends StatefulWidget {
  const GlobalWheelScrollMultiplier({super.key, required this.child});

  final Widget child;

  @override
  State<GlobalWheelScrollMultiplier> createState() =>
      _GlobalWheelScrollMultiplierState();
}

class _GlobalWheelScrollMultiplierState
    extends State<GlobalWheelScrollMultiplier> {
  _WheelAdjustment? _pending;

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // 仅处理物理鼠标滚轮；触控板/捏合缩放不处理
    if (event.kind != PointerDeviceKind.mouse) return;
    if (HardwareKeyboard.instance.isControlPressed) return;
    if (event.scrollDelta.dy == 0) return;
    final mult = currentInterfaceWheelMultiplier();
    if ((mult - 1.0).abs() < 0.001) return;
    final adjustment = _WheelAdjustment(event.scrollDelta.dy);
    _pending = adjustment;
    scheduleMicrotask(() => _finishAdjustment(adjustment));
  }

  void _finishAdjustment(_WheelAdjustment adjustment) {
    if (identical(_pending, adjustment)) {
      _pending = null;
    }
    final position = adjustment.position;
    final anchor = adjustment.anchorPixels;
    final delta = adjustment.appliedDelta;
    if (position == null || anchor == null || delta == null) return;
    if (!position.hasPixels) return;
    if (axisDirectionToAxis(position.axisDirection) != Axis.vertical) return;
    final mult = currentInterfaceWheelMultiplier();
    final target = (anchor + delta * mult)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((target - position.pixels).abs() > 0.01) {
      position.jumpTo(target);
    }
  }

  bool _onNotification(ScrollNotification notification) {
    final adjustment = _pending;
    if (adjustment == null || adjustment.position != null) return false;
    if (notification is! ScrollUpdateNotification) return false;
    final delta = notification.scrollDelta;
    if (delta == null || delta == 0) return false;
    final context = notification.context;
    if (context == null) return false;
    if (ReaderWheelArea.contains(context)) return false;
    final scrollable = context.findAncestorStateOfType<ScrollableState>();
    if (scrollable == null) return false;
    adjustment.position = scrollable.position;
    adjustment.anchorPixels = notification.metrics.pixels - delta;
    adjustment.appliedDelta = delta;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onNotification,
      child: Listener(
        onPointerSignal: _onPointerSignal,
        child: widget.child,
      ),
    );
  }
}
