/// nhentai 分类筛选组合（保存/套用），存于 settings[121]（JSON 数组）。
///
/// 每条组合包含：名称、筛选条件 param（与 NhentaiCategoryFilter.toParam() 一致）
/// 以及分类页排序 key（如 ''、'&sort=popular-today'）。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:pica_comic/base.dart';

const int nhentaiFilterPresetsSettingIndex = 121;

/// 组合列表变更计数：保存/删除后自增，供界面（如 NH 分类总览页）即时刷新。
final ValueNotifier<int> nhentaiFilterPresetsRevision = ValueNotifier<int>(0);

class NhentaiFilterPreset {
  const NhentaiFilterPreset({
    required this.id,
    required this.name,
    required this.param,
    required this.sort,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String param;
  final String sort;
  final int createdAt;

  NhentaiFilterPreset copyWith({
    String? name,
    String? param,
    String? sort,
  }) {
    return NhentaiFilterPreset(
      id: id,
      name: name ?? this.name,
      param: param ?? this.param,
      sort: sort ?? this.sort,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'param': param,
        'sort': sort,
        'createdAt': createdAt,
      };

  static NhentaiFilterPreset? fromJson(dynamic json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! String || name is! String || name.trim().isEmpty) return null;
    final param = json['param'];
    final sort = json['sort'];
    final createdAt = json['createdAt'];
    return NhentaiFilterPreset(
      id: id,
      name: name.trim(),
      param: param is String ? param : '',
      sort: sort is String ? sort : '',
      createdAt: createdAt is int ? createdAt : 0,
    );
  }
}

String newNhentaiFilterPresetId() =>
    DateTime.now().microsecondsSinceEpoch.toString();

List<NhentaiFilterPreset> parseNhentaiFilterPresets(String? raw) {
  final text = (raw ?? '').trim();
  if (text.isEmpty) return [];
  try {
    final decoded = jsonDecode(text);
    if (decoded is! List) return [];
    final result = <NhentaiFilterPreset>[];
    for (final item in decoded) {
      final preset = NhentaiFilterPreset.fromJson(item);
      if (preset != null) {
        result.add(preset);
      }
    }
    return result;
  } catch (_) {
    return [];
  }
}

String encodeNhentaiFilterPresets(List<NhentaiFilterPreset> presets) {
  return jsonEncode(presets.map((e) => e.toJson()).toList());
}

List<NhentaiFilterPreset> loadNhentaiFilterPresets() {
  if (appdata.settings.length <= nhentaiFilterPresetsSettingIndex) {
    return [];
  }
  return parseNhentaiFilterPresets(
    appdata.settings[nhentaiFilterPresetsSettingIndex],
  );
}

Future<void> saveNhentaiFilterPresets(
    List<NhentaiFilterPreset> presets) async {
  while (appdata.settings.length <= nhentaiFilterPresetsSettingIndex) {
    appdata.settings.add('');
  }
  appdata.settings[nhentaiFilterPresetsSettingIndex] =
      encodeNhentaiFilterPresets(presets);
  await appdata.updateSettings();
  nhentaiFilterPresetsRevision.value++;
}
