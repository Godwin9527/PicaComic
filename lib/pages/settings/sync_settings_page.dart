import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:pica_comic/base.dart';
import 'package:pica_comic/components/components.dart'
    show AdaptiveSwitch, showToast;
import 'package:pica_comic/foundation/app.dart';
import 'package:pica_comic/network/webdav.dart';
import 'package:pica_comic/utils/sync_scope.dart';
import 'package:pica_comic/utils/translations.dart';

/// 数据同步设置页：WebDAV 连接 + 同步操作 + 同步范围分组开关。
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
  bool _upload = true;
  bool _isTesting = false;

  @override
  void initState() {
    super.initState();
    var configs = ["", "", "", ""];
    if (appdata.settings[45].isNotEmpty) {
      configs = appdata.settings[45].split(';');
      while (configs.length < 4) {
        configs.add("");
      }
    }
    _urlController = TextEditingController(text: configs[0]);
    _userController = TextEditingController(text: configs[1]);
    _pwdController = TextEditingController(text: configs[2]);
    _pathController = TextEditingController(text: configs[3]);
    _autoSync = appdata.implicitData[15] == '1';
  }

  @override
  void dispose() {
    _urlController.dispose();
    _userController.dispose();
    _pwdController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  void _saveConfig() {
    appdata.settings[45] =
        "${_urlController.text};${_userController.text};${_pwdController.text};${_pathController.text}";
    appdata.updateSettings();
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
      appdata.updateSettings();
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
    final res = _upload
        ? await Webdav.uploadData(configStr)
        : await Webdav.downloadData(configStr);
    if (!mounted) return;
    if (!res) {
      setState(() {
        _isTesting = false;
      });
      showToast(message: "Failed to sync data");
    } else {
      Navigator.of(context).pop();
    }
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

  Widget _operationSelector() {
    if (App.isFluent) {
      return Row(
        children: [
          Text("操作:".tl),
          const SizedBox(width: 8),
          fluent.RadioButton(
            checked: _upload,
            content: Text("上传数据".tl),
            onChanged: (_) => setState(() => _upload = true),
          ),
          const SizedBox(width: 8),
          fluent.RadioButton(
            checked: !_upload,
            content: Text("下载数据".tl),
            onChanged: (_) => setState(() => _upload = false),
          ),
        ],
      );
    }
    return Row(
      children: [
        Text("操作:".tl),
        const SizedBox(width: 8),
        Radio<bool>(
          value: true,
          groupValue: _upload,
          onChanged: (_) => setState(() => _upload = true),
        ),
        Text("上传数据".tl),
        const SizedBox(width: 8),
        Radio<bool>(
          value: false,
          groupValue: _upload,
          onChanged: (_) => setState(() => _upload = false),
        ),
        Text("下载数据".tl),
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

  Widget _buildBody(BuildContext context) {
    final disabled = disabledSyncScopeIds(appdata.settings);
    final configValid = appdata.settings[45].split(';').length == 4;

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
          hint: "请确保路径存在",
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 6),
              Text(configValid ? "将URL留空以禁用同步".tl : "已禁用".tl),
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
