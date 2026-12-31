/// 数据同步范围（WebDAV）分组定义。
///
/// 纯 Dart 实现，不依赖 Flutter，可在 isolate 中使用。
/// 关闭某个分组后：上传时该分组的设置项写为 [syncSkipMarker]、对应数据文件不打包；
/// 下载时该分组的设置项与数据文件保留本机值。
library;

/// 写入同步包的占位标记，导入时遇到则保留本机值。
const String syncSkipMarker = "__PICA_SYNC_SKIP__";

/// 保存同步范围配置的设置索引（逗号分隔的关闭分组 id）。
const int syncScopeSettingIndex = 113;

/// 不参与范围过滤的内部设置索引：WebDAV 配置、同步版本号、旧跳过字段、范围配置本身。
const Set<int> alwaysSyncSettingIndices = {45, 46, 100, 113};

class SyncScopeGroup {
  const SyncScopeGroup({
    required this.id,
    required this.title,
    required this.description,
    this.settingIndices = const [],
    this.files = const [],
    this.dirs = const [],
    this.appdataKeys = const [],
  });

  final String id;
  final String title;
  final String description;

  /// 归属该分组的 appdata.settings 索引。
  final List<int> settingIndices;

  /// 归属该分组的 appdata 数据文件（相对数据目录的文件名）。
  final List<String> files;

  /// 归属该分组的 appdata 数据目录（相对数据目录的目录名）。
  final List<String> dirs;

  /// 归属该分组的 appdata JSON 顶层字段。
  final List<String> appdataKeys;
}

/// 同步范围分组，顺序与设置页分类保持一致，数据类分组附在后面。
const List<SyncScopeGroup> syncScopeGroups = [
  SyncScopeGroup(
    id: 'browse',
    title: '浏览',
    description: '漫画列表、探索/分类/收藏页面、搜索与内容筛选、屏蔽词与标签',
    settingIndices: [
      1, 11, 23, 25, 44, 59, 62, 63, 66, 67, 68, 69, 72, 73, 74, 77, 83, 93, 94,
      97, 115, 116, 118, 121
    ],
    appdataKeys: ['blockingKeywords', 'favoriteTags'],
  ),
  SyncScopeGroup(
    id: 'comic_source',
    title: '漫画源',
    description: '各漫画源配置与源内账号数据（comic_source 目录）、内置源启停与源专属设置',
    settingIndices: [
      3, 5, 6, 15, 16, 17, 19, 20, 21, 29, 30, 31, 37, 39, 42, 47, 48, 56, 75,
      78, 80, 82, 85, 86, 87, 88, 89
    ],
    dirs: ['comic_source'],
  ),
  SyncScopeGroup(
    id: 'reading',
    title: '阅读',
    description: '翻页手势、阅读布局、阅读器显示、滚轮与自动翻页速度、已保存评论与详情缓存',
    settingIndices: [
      0, 4, 7, 9, 14, 18, 28, 33, 36, 40, 41, 43, 49, 55, 57, 64, 70, 76, 92,
      95, 98, 99, 102, 104, 120, 123
    ],
    files: ['details_cache.db'],
    dirs: ['chapter_comments', 'comic_comments'],
  ),
  SyncScopeGroup(
    id: 'ai',
    title: 'AI 翻译',
    description: '翻译服务、语言、模型、提示词、脚本配置与翻译结果库',
    files: ['image_translation.db'],
    appdataKeys: ['translationSettings', 'translationImplicitData'],
  ),
  SyncScopeGroup(
    id: 'image_enhance',
    title: '图片处理 / 增强',
    description: '阅读器图像增强开关及锐化、清晰度、对比度、鲜艳度',
    settingIndices: [107, 108, 109, 110, 111],
  ),
  SyncScopeGroup(
    id: 'appearance',
    title: '外观',
    description: '主题色、深色模式、纯黑背景、语言、Fluent UI、液态玻璃导航、高刷新率、全局界面文字大小、界面滚轮滚动倍率',
    settingIndices: [27, 32, 38, 50, 81, 84, 91, 103, 119, 122],
  ),
  SyncScopeGroup(
    id: 'local_favorites',
    title: '本地收藏',
    description: '本地收藏数据库、收藏文件夹与本地收藏相关设置',
    settingIndices: [51, 52, 53, 54, 60, 65, 71, 101, 117],
    files: ['local_favorite.db', 'local_comic_folders.json'],
  ),
  SyncScopeGroup(
    id: 'app',
    title: 'APP',
    description: '启动检查更新与签到、截图/生物识别、下载目录与并行、缓存限制、更新源等应用设置',
    settingIndices: [2, 10, 12, 13, 22, 24, 26, 34, 35, 61, 79, 90, 105, 114],
  ),
  SyncScopeGroup(
    id: 'network',
    title: '网络',
    description: '代理、hosts、忽略证书错误、网络请求日志',
    settingIndices: [8, 58, 106, 112],
  ),
  SyncScopeGroup(
    id: 'history',
    title: '主页阅读历史',
    description: '主页历史记录数据库与主页历史记录样式',
    settingIndices: [96],
    files: ['history.db'],
  ),
  SyncScopeGroup(
    id: 'account',
    title: '账号与登录',
    description: '各站点登录 Cookie（cookies.db）；漫画源账号随「漫画源」同步',
    files: ['cookies.db'],
  ),
  SyncScopeGroup(
    id: 'local_library',
    title: '本地漫画库',
    description: '手动添加的本地漫画及其界面数据',
    files: ['local_add_comic_ui.json'],
    dirs: ['local_add_comic'],
  ),
];

/// 解析已关闭的分组 id 集合。
Set<String> disabledSyncScopeIds(List<String> settings) {
  if (settings.length <= syncScopeSettingIndex) {
    return {};
  }
  return settings[syncScopeSettingIndex]
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toSet();
}

/// 序列化已关闭的分组 id 集合。
String encodeDisabledSyncScopeIds(Set<String> ids) {
  final ordered = syncScopeGroups.map((e) => e.id).where(ids.contains).toList();
  return ordered.join(',');
}

bool isSyncGroupEnabled(List<String> settings, String id) =>
    !disabledSyncScopeIds(settings).contains(id);

/// 需要在上传时写占位标记 / 导入时跳过覆盖的设置索引。
Set<int> skippedSyncSettingIndices(List<String> settings) {
  final disabled = disabledSyncScopeIds(settings);
  if (disabled.isEmpty) {
    return {};
  }
  final indices = <int>{};
  for (final group in syncScopeGroups) {
    if (disabled.contains(group.id)) {
      indices.addAll(group.settingIndices);
    }
  }
  indices.removeAll(alwaysSyncSettingIndices);
  return indices;
}

/// 需要排除的数据文件名（相对数据目录）。
Set<String> skippedSyncDataFiles(List<String> settings) {
  final disabled = disabledSyncScopeIds(settings);
  final names = <String>{};
  for (final group in syncScopeGroups) {
    if (disabled.contains(group.id)) {
      names.addAll(group.files);
    }
  }
  return names;
}

/// 需要排除的数据目录名（相对数据目录）。
Set<String> skippedSyncDataDirs(List<String> settings) {
  final disabled = disabledSyncScopeIds(settings);
  final names = <String>{};
  for (final group in syncScopeGroups) {
    if (disabled.contains(group.id)) {
      names.addAll(group.dirs);
    }
  }
  return names;
}

/// 需要排除的 appdata 顶层字段名。
Set<String> skippedSyncAppdataKeys(List<String> settings) {
  final disabled = disabledSyncScopeIds(settings);
  final keys = <String>{};
  for (final group in syncScopeGroups) {
    if (disabled.contains(group.id)) {
      keys.addAll(group.appdataKeys);
    }
  }
  return keys;
}

/// 校验分组定义是否覆盖全部可同步设置索引（不含内部索引）。
List<int> uncoveredSyncSettingIndices() {
  final covered = <int>{};
  for (final group in syncScopeGroups) {
    covered.addAll(group.settingIndices);
  }
  return [
    for (var i = 0; i < 124; i++)
      if (!covered.contains(i) && !alwaysSyncSettingIndices.contains(i)) i
  ];
}
