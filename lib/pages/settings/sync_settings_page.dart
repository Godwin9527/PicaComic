import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pica_comic/base.dart';
import 'package:pica_comic/components/components.dart'
    show AdaptiveSwitch, showToast;
import 'package:pica_comic/components/sync_dialogs.dart';
import 'package:pica_comic/foundation/app.dart';
import 'package:pica_comic/network/webdav.dart';
import 'package:pica_comic/utils/sync_scope.dart';
import 'package:pica_comic/utils/sync_status.dart';
import 'package:pica_comic/utils/translations.dart';

enum _SyncAction { upload, download, downloadForce }

/// 数据同步设置页：WebDAV 连接 + 同步操作 + 同步状态 + 同步范围分组开关。
class SyncSettingsPage extends StatefulWidget {
  const SyncSettingsPage({super.key});

  @override
  State<SyncSettingsPage> createState() => _SyncSettingsPageState();
}

class _SyncSettingsPageState extends State<SyncSettingsPage> {
  late final TextEditingController _urlController;
  late final TextEditingController _userController;
  late final TextEditingController _pwdController;
  late final TextEditingController _pathController;

  bool _autoSync = false;
  _SyncAction _action = _SyncAction.upload;
  bool _isTesting = false;

  @override
  void initState() {
    super.initState();
    var configs = ["", "", "", ""];
    if (appdata.settings[45].isNotEmpty) {
      final parts = appdata.settings[45].split(';');
      for (var i = 0; i < 4; i++) {
        if (i < parts.length) {
          configs[i] = parts[i];
        }
      }
    }
    _urlController = TextEditingController(text: configs[0]);
    _userController = TextEditingController(text: configs[1]);
    _pwdController = TextEditingController(text: configs[2]);
    _pathController = TextEditingController(text: configs[3]);
    _autoSync = appdata.implicitData[15] == '1';
    // 修复旧版本失败时写入的 ";0" 等多余分段
    final sanitized =
        "${configs[0]};${configs[1]};${configs[2]};${configs[3]}";
    if (configs[0].isNotEmpty && sanitized != appdata.settings[45]) {
      appdata.settings[45] = sanitized;
      appdata.updateSettings(false);
    }
    unawaited(SyncStatus.instance.ensureLoaded());
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _pwdController.dispose();
    super.dispose();
  }

  void _saveConfig() {
    appdata.settings[45] =
        "${_urlController.text};${_userController.text};${_pwdController.text};${_pathController.text}";
    // 只保存配置，不触发上传
    appdata.updateSettings(false);
  }

  void _setGroupEnabled(String id, bool enabled) {
    final disabled = disabledSyncScopeIds(appdata.settings);
    if (enabled) {
      disabled.remove(id);
    } else {
      disabled.add(id);
    }
    while (appdata.settings.length <= syncScopeSettingIndex) {
      appdata.settings.add("");
    }
    appdata.settings[syncScopeSettingIndex] =
        encodeDisabledSyncScopeIds(disabled);
    // 范围配置只保存到本机，不触发上传
    appdata.updateSettings(false);
    setState(() {});
  }

  Future<void> _continue() async {
    final url = _urlController.text.trim();
    final username = _userController.text.trim();
    final pwd = _pwdController.text;
    final path = _pathController.text.trim();

    if (url.isEmpty && username.isEmpty && pwd.isEmpty) {
      appdata.settings[45] = ";;;";
      appdata.implicitData[15] = '0';
      appdata.writeImplicitData();
      appdata.updateSettings(false);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    _saveConfig();
    appdata.implicitData[15] = _autoSync ? '1' : '0';
    appdata.writeImplicitData();

    if (!_autoSync) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    setState(() {
      _isTesting = true;
    });
    final configStr = "$url;$username;$pwd;$path";
    SyncOutcome outcome;
    switch (_action) {
      case _SyncAction.upload:
        outcome = await Webdav.uploadData(configStr);
        break;
      case _SyncAction.download:
        outcome = await Webdav.downloadData(configStr, false);
        break;
      case _SyncAction.downloadForce:
        outcome = await Webdav.downloadData(configStr, true);
        break;
    }
    if (!mounted) return;
    setState(() {
      _isTesting = false;
    });
    await showSyncResultDialog(context, outcome);
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Text(
        title.tl,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }

  Widget _input({
    required String label,
    required TextEditingController controller,
    bool obscure = false,
    String? hint,
  }) {
    if (App.isFluent) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: fluent.TextBox(
          controller: controller,
          obscureText: obscure,
          placeholder: hint,
          prefix: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(label.tl),
          ),
          onChanged: (_) => _saveConfig(),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        onChanged: (_) => _saveConfig(),
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          labelText: label.tl,
          hintText: hint?.tl,
        ),
      ),
    );
  }

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    if (App.isFluent) {
      return fluent.ListTile(
        title: Text(title.tl),
        subtitle: Text(subtitle.tl),
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        trailing: AdaptiveSwitch(value: value, onChanged: onChanged),
      );
    }
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(title.tl),
      subtitle: Text(subtitle.tl),
      trailing: AdaptiveSwitch(value: value, onChanged: onChanged),
    );
  }

  Widget _radioOption({
    required _SyncAction value,
    required String label,
  }) {
    if (App.isFluent) {
      return fluent.RadioButton(
        checked: _action == value,
        content: Text(label.tl),
        onChanged: (_) => setState(() => _action = value),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Radio<_SyncAction>(
          value: value,
          groupValue: _action,
          onChanged: (v) {
            if (v != null) {
              setState(() => _action = v);
            }
          },
        ),
        Text(label.tl),
      ],
    );
  }

  Widget _operationSelector() {
    final upload = _radioOption(
      value: _SyncAction.upload,
      label: "上传数据",
    );
    final download = _radioOption(
      value: _SyncAction.download,
      label: "下载数据",
    );
    final force = _radioOption(
      value: _SyncAction.downloadForce,
      label: "强制下载（忽略版本比较）",
    );
    if (App.isFluent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [Text("操作:".tl), const SizedBox(width: 8), upload, const SizedBox(width: 8), download]),
          const SizedBox(height: 4),
          force,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text("操作:".tl),
            const SizedBox(width: 8),
            upload,
            const SizedBox(width: 8),
            download,
          ],
        ),
        force,
      ],
    );
  }

  Widget _continueButton() {
    final child = _isTesting
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text("继续".tl);
    if (App.isFluent) {
      return fluent.FilledButton(
        onPressed: _isTesting ? null : _continue,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: child,
        ),
      );
    }
    return FilledButton(
      onPressed: _isTesting ? null : _continue,
      child: child,
    );
  }

  Widget _statusSection() {
    return ValueListenableBuilder<SyncSnapshot>(
      valueListenable: SyncStatus.instance.notifier,
      builder: (context, snap, _) {
        final running = snap.running || _isTesting;
        final outcome = snap.outcome;
        final steps = snap.steps;
        final colorScheme = Theme.of(context).colorScheme;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      snap.running
                          ? (snap.operation == SyncOperation.upload
                              ? '上传数据中…'.tl
                              : '同步数据中…'.tl)
                          : (running ? '同步中…'.tl : '上次同步结果'.tl),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (steps.isNotEmpty || outcome != null)
                    TextButton.icon(
                      onPressed: () {
                        final report = outcome != null
                            ? outcome.toReport(steps)
                            : steps
                                .map((s) =>
                                    '${formatClock(s.time)} ${s.message}')
                                .join('\n');
                        Clipboard.setData(ClipboardData(text: report));
                        showToast(message: '已复制'.tl);
                      },
                      icon: const Icon(Icons.copy, size: 16),
                      label: Text('复制详情'.tl),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              if (snap.running) ...[
                Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        steps.isNotEmpty ? steps.last.message : '正在准备…'.tl,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
                if (steps.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SyncStepList(steps: steps, maxHeight: 140),
                ],
              ] else if (outcome != null)
                SyncOutcomeView(
                  outcome: outcome,
                  steps: steps,
                  maxStepHeight: 140,
                )
              else
                Text(
                  '暂无可显示的同步记录，点击「继续」执行一次同步。'.tl,
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context) {
    final disabled = disabledSyncScopeIds(appdata.settings);
    final configValid = appdata.settings[45].split(';').length >= 4 &&
        appdata.settings[45].split(';')[0].trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _sectionHeader("WebDAV 连接"),
        _input(
          label: "URL",
          controller: _urlController,
          hint: "A valid WebDav directory URL",
        ),
        _input(label: "用户名", controller: _userController),
        _input(label: "密码", controller: _pwdController, obscure: true),
        _input(
          label: "储存路径",
          controller: _pathController,
          hint: "远程目录，不存在时自动创建（留空为根目录）",
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(configValid ? "将URL留空以禁用同步".tl : "已禁用".tl),
              ),
            ],
          ),
        ),
        const Divider(),
        _sectionHeader("同步操作"),
        _switchRow(
          title: "自动同步数据",
          subtitle: "开启后，更改设置或启动应用时会自动与服务器同步",
          value: _autoSync,
          onChanged: (v) {
            setState(() {
              _autoSync = v;
            });
            appdata.implicitData[15] = v ? '1' : '0';
            appdata.writeImplicitData();
          },
        ),
        _switchRow(
          title: "显示同步过程与结果",
          subtitle:
              "开启后，启动时的自动同步会弹出进度与结果窗口；关闭后自动同步在后台静默执行，成功不提示，失败仍弹出详细错误信息。此开关随同步包同步到其他设备；手动同步的结果始终显示。",
          value: Webdav.showSyncDialog,
          onChanged: (v) {
            while (appdata.settings.length <= 114) {
              appdata.settings.add("");
            }
            appdata.settings[114] = v ? '1' : '0';
            // 该开关随同步包同步
            appdata.updateSettings();
            setState(() {});
          },
        ),
        const SizedBox(height: 4),
        _operationSelector(),
        const SizedBox(height: 8),
        if (_autoSync)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text("操作成功后，应用将自动与服务器同步数据。".tl),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: _continueButton(),
        ),
        const Divider(),
        _sectionHeader("同步状态"),
        _statusSection(),
        const Divider(),
        _sectionHeader("同步范围"),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Text(
            "关闭的分组不会被上传，也不会在下载时覆盖本机数据；各设备可分别设置。".tl,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        for (final group in syncScopeGroups)
          _switchRow(
            title: group.title,
            subtitle: group.description,
            value: !disabled.contains(group.id),
            onChanged: (v) => _setGroupEnabled(group.id, v),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (App.isFluent) {
      return fluent.ScaffoldPage(
        header: fluent.PageHeader(title: Text("数据同步".tl)),
        content: _buildBody(context),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text("数据同步".tl)),
      body: _buildBody(context),
    );
  }
}
