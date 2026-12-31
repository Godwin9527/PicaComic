/// 桌面端漫画块（列表卡片）布局配置，对应 settings[118]。
///
/// 存储格式（CSV，7 项）：
/// `布局,列数,间距,标题字号,标题行数,元信息字号,标签数量`
/// - 布局：0=海报网格，1=经典详细列表，2=极简封面
/// - 列数：2–8（固定列数，不随窗口宽度变化）
/// - 间距：4–32 px（横向与纵向一致）
/// - 标题字号：12–22 px
/// - 标题行数：1–4 行
/// - 元信息字号：10–18 px
/// - 标签数量：0–10（0 表示不显示）
library;

import 'dart:math' as math;

class DesktopGridConfig {
  const DesktopGridConfig({
    required this.layout,
    required this.columns,
    required this.spacing,
    required this.titleSize,
    required this.titleLines,
    required this.metaSize,
    required this.tagCount,
  });

  /// 设置索引。
  static const int settingIndex = 118;

  /// 默认值：海报网格 / 5 列 / 间距 14px / 标题 15px / 3 行 / 元信息 12px / 不显示标签。
  static const String defaultRaw = '0,5,14,15,3,12,0';

  static const List<String> layoutNames = ['海报网格', '经典详细列表', '极简封面'];

  /// 0=海报网格，1=经典详细列表，2=极简封面。
  final int layout;
  final int columns;
  final double spacing;
  final double titleSize;
  final int titleLines;
  final double metaSize;
  final int tagCount;

  bool get isPoster => layout == 0;
  bool get isClassicDetailed => layout == 1;
  bool get isClassicBrief => layout == 2;

  double get titleLineHeight => titleSize * 1.35;
  double get metaLineHeight => metaSize * 1.5;
  double get titleBlockHeight => titleLineHeight * titleLines;
  double get coverToTextGap => 8;
  double get blockGap => 2;
  double get tagBlockHeight => tagCount > 0 ? metaLineHeight : 0;

  /// 封面下方固定文字区总高度（含封面与标题的间距）。
  double get textBlockHeight => textBlockHeightForScale(1.0);

  /// 按全局界面文字缩放倍率 [textScale] 计算文字区高度，供网格委托与卡片
  /// 保持一致（标题/元信息/标签行高随文字缩放，固定间距不缩放）。
  double textBlockHeightForScale(double textScale) =>
      coverToTextGap +
      (titleBlockHeight +
              blockGap +
              metaLineHeight +
              (tagCount > 0 ? blockGap + tagBlockHeight : 0)) *
          textScale;

  /// 按 2:3 封面比例计算封面高度。
  double coverHeightForWidth(double cardWidth) => cardWidth * 1.5;

  /// 卡片内容高度（不含外层间距），[textScale] 为全局界面文字缩放倍率。
  double cardHeightForWidth(double cardWidth, {double textScale = 1.0}) =>
      coverHeightForWidth(cardWidth) + textBlockHeightForScale(textScale);

  /// 返回规范化后的新配置。
  DesktopGridConfig copyWith({
    int? layout,
    int? columns,
    double? spacing,
    double? titleSize,
    int? titleLines,
    double? metaSize,
    int? tagCount,
  }) {
    return DesktopGridConfig(
      layout: layout ?? this.layout,
      columns: columns ?? this.columns,
      spacing: spacing ?? this.spacing,
      titleSize: titleSize ?? this.titleSize,
      titleLines: titleLines ?? this.titleLines,
      metaSize: metaSize ?? this.metaSize,
      tagCount: tagCount ?? this.tagCount,
    ).normalized();
  }

  DesktopGridConfig normalized() {
    return DesktopGridConfig(
      layout: layout.clamp(0, 2).toInt(),
      columns: columns.clamp(2, 8).toInt(),
      spacing: spacing.clamp(4.0, 32.0).toDouble().roundToDouble(),
      titleSize: titleSize.clamp(12.0, 22.0).toDouble().roundToDouble(),
      titleLines: titleLines.clamp(1, 4).toInt(),
      metaSize: metaSize.clamp(10.0, 18.0).toDouble().roundToDouble(),
      tagCount: tagCount.clamp(0, 10).toInt(),
    );
  }

  String encode() {
    final n = normalized();
    return [
      n.layout,
      n.columns,
      n.spacing.round(),
      n.titleSize.round(),
      n.titleLines,
      n.metaSize.round(),
      n.tagCount,
    ].join(',');
  }

  /// 解析设置字符串；缺项或非法值回退到默认值。
  static DesktopGridConfig parse(String? raw) {
    final text = (raw ?? '').trim();
    final parts = text.isEmpty ? defaultRaw.split(',') : text.split(',');

    int readInt(int index, int fallback, int min, int max) {
      final value = index < parts.length ? int.tryParse(parts[index].trim()) : null;
      return (value ?? fallback).clamp(min, max).toInt();
    }

    double readDouble(
        int index, double fallback, double min, double max) {
      final value = index < parts.length ? double.tryParse(parts[index].trim()) : null;
      return (value ?? fallback).clamp(min, max).toDouble();
    }

    const defaults = DesktopGridConfig(
      layout: 0,
      columns: 5,
      spacing: 14,
      titleSize: 15,
      titleLines: 3,
      metaSize: 12,
      tagCount: 0,
    );

    return DesktopGridConfig(
      layout: readInt(0, defaults.layout, 0, 2),
      columns: readInt(1, defaults.columns, 2, 8),
      spacing: readDouble(2, defaults.spacing, 4, 32),
      titleSize: readDouble(3, defaults.titleSize, 12, 22),
      titleLines: readInt(4, defaults.titleLines, 1, 4),
      metaSize: readDouble(5, defaults.metaSize, 10, 18),
      tagCount: readInt(6, defaults.tagCount, 0, 10),
    );
  }

  /// 计算指定可用宽度下，单列卡片（不含 tile 内部左/上间距）的宽度。
  double cardWidthFor(double availableWidth) {
    final width = math.max(0.0, availableWidth);
    return math.max(
      24.0,
      (width - spacing * (columns + 1)) / columns,
    );
  }
}
