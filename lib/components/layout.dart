part of 'components.dart';

class SliverGridViewWithFixedItemHeight extends StatelessWidget {
  const SliverGridViewWithFixedItemHeight(
      {required this.delegate,
        required this.maxCrossAxisExtent,
        required this.itemHeight,
        super.key});

  final SliverChildDelegate delegate;

  final double maxCrossAxisExtent;

  final double itemHeight;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
        builder: ((context, constraints) => SliverGrid(
          delegate: delegate,
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: maxCrossAxisExtent,
              childAspectRatio:
              calcChildAspectRatio(constraints.crossAxisExtent)),
        )));
  }

  double calcChildAspectRatio(double width) {
    var crossItems = width ~/ maxCrossAxisExtent;
    if (width % maxCrossAxisExtent != 0) {
      crossItems += 1;
    }
    final itemWidth = width / crossItems;
    return itemWidth / itemHeight;
  }
}

class SliverGridDelegateWithFixedHeight extends SliverGridDelegate{
  const SliverGridDelegateWithFixedHeight({
    required this.maxCrossAxisExtent,
    required this.itemHeight,
  });

  final double maxCrossAxisExtent;

  final double itemHeight;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    var crossItems = width ~/ maxCrossAxisExtent;
    if (width % maxCrossAxisExtent != 0) {
      crossItems += 1;
    }
    return SliverGridRegularTileLayout(
        crossAxisCount: crossItems,
        mainAxisStride: itemHeight,
        crossAxisStride: width / crossItems,
        childMainAxisExtent: itemHeight,
        childCrossAxisExtent: width / crossItems,
        reverseCrossAxis: false
    );
  }

  @override
  bool shouldRelayout(covariant SliverGridDelegate oldDelegate) {
    if(oldDelegate is! SliverGridDelegateWithFixedHeight) return true;
    if(oldDelegate.maxCrossAxisExtent != maxCrossAxisExtent
        || oldDelegate.itemHeight != itemHeight){
      return true;
    }
    return false;
  }

}

/// 全局界面文字缩放倍率（settings[119]，80%–150%，默认 100%）。
double currentUiTextScale() {
  if (appdata.settings.length <= 119) return 1.0;
  final percent = int.tryParse(appdata.settings[119].trim()) ?? 100;
  return percent.clamp(80, 150) / 100.0;
}

/// 读取当前桌面端漫画块配置（settings[118]）。
DesktopGridConfig currentDesktopGridConfig() {
  return DesktopGridConfig.parse(
    appdata.settings.length > DesktopGridConfig.settingIndex
        ? appdata.settings[DesktopGridConfig.settingIndex]
        : null,
  );
}

class SliverGridDelegateWithComics extends SliverGridDelegate{
  SliverGridDelegateWithComics([this.useBriefMode = false, this.scale]);

  final bool useBriefMode;

  final String? scale;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    if (!useBriefMode && App.isDesktop) {
      final cfg = currentDesktopGridConfig();
      switch (cfg.layout) {
        case 0:
          return getPosterModeLayout(constraints, cfg);
        case 1:
          return getDetailedModeLayout(constraints, 1.0);
        default:
          return getBriefModeLayout(constraints, 1.0);
      }
    }
    var setting = appdata.settings[44].split(',');
    if(setting.length == 1){
      setting.add("1.0");
    }
    if(setting[0] == "1" || setting[0] == "2" || useBriefMode){
      return getBriefModeLayout(constraints, double.parse(scale ?? setting[1]));
    } else {
      return getDetailedModeLayout(constraints, double.parse(scale ?? setting[1]));
    }
  }

  /// 桌面端海报网格：固定列数、卡片均分整行、等高对齐。
  ///
  /// 每个格子的宽高为「卡片尺寸 + 间距」，卡片自身在 tile 内通过
  /// `Padding(left: spacing, top: spacing)` 占据剩余区域，因此最左/最上、
  /// 右侧/行间都会留出 [DesktopGridConfig.spacing] 的间隔。
  SliverGridLayout getPosterModeLayout(
      SliverConstraints constraints, DesktopGridConfig cfg) {
    final width = constraints.crossAxisExtent;
    final cardWidth = cfg.cardWidthFor(width);
    final cellWidth = cardWidth + cfg.spacing;
    final cellHeight = cfg.coverHeightForWidth(cardWidth) +
        cfg.textBlockHeightForScale(currentUiTextScale()) +
        cfg.spacing;
    return SliverGridRegularTileLayout(
      crossAxisCount: cfg.columns,
      mainAxisStride: cellHeight,
      crossAxisStride: cellWidth,
      childMainAxisExtent: cellHeight,
      childCrossAxisExtent: cellWidth,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  SliverGridLayout getDetailedModeLayout(SliverConstraints constraints, double scale){
    const maxCrossAxisExtent = 650;
    final itemHeight = 164 * scale;
    final width = constraints.crossAxisExtent;
    var crossItems = width ~/ maxCrossAxisExtent;
    if (width % maxCrossAxisExtent != 0) {
      crossItems += 1;
    }
    return SliverGridRegularTileLayout(
        crossAxisCount: crossItems,
        mainAxisStride: itemHeight,
        crossAxisStride: width / crossItems,
        childMainAxisExtent: itemHeight,
        childCrossAxisExtent: width / crossItems,
        reverseCrossAxis: false
    );
  }

  SliverGridLayout getBriefModeLayout(SliverConstraints constraints, double scale){
    final maxCrossAxisExtent = 192.0 * scale;
    const childAspectRatio = 0.72;
    const crossAxisSpacing = 0.0;
    int crossAxisCount = (constraints.crossAxisExtent / (maxCrossAxisExtent + crossAxisSpacing)).ceil();
    // Ensure a minimum count of 1, can be zero and result in an infinite extent
    // below when the window size is 0.
    crossAxisCount = math.max(1, crossAxisCount);
    final double usableCrossAxisExtent = math.max(
      0.0,
      constraints.crossAxisExtent - crossAxisSpacing * (crossAxisCount - 1),
    );
    final double childCrossAxisExtent = usableCrossAxisExtent / crossAxisCount;
    final double childMainAxisExtent = childCrossAxisExtent / childAspectRatio;
    return SliverGridRegularTileLayout(
      crossAxisCount: crossAxisCount,
      mainAxisStride: childMainAxisExtent,
      crossAxisStride: childCrossAxisExtent + crossAxisSpacing,
      childMainAxisExtent: childMainAxisExtent,
      childCrossAxisExtent: childCrossAxisExtent,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(covariant SliverGridDelegate oldDelegate) {
    return true;
  }
}