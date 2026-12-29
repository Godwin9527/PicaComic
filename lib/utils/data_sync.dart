import 'package:pica_comic/base.dart';
import 'package:pica_comic/foundation/state_controller.dart';
import 'package:pica_comic/network/webdav.dart';
import 'package:pica_comic/utils/sync_status.dart';

class DataSync extends StateController {
  DataSync._() {
    // Initialize if needed
  }

  static DataSync? _instance;

  factory DataSync() => _instance ?? (_instance = DataSync._());

  bool _isUploading = false;

  bool get isUploading => _isUploading;

  bool _isDownloading = false;

  bool get isDownloading => _isDownloading;

  String? _lastError;

  String? get lastError => _lastError;

  SyncOutcome? _lastOutcome;

  SyncOutcome? get lastOutcome => _lastOutcome;

  bool get isEnabled {
    var config = appdata.settings[45];
    if (config.isEmpty) {
      return false;
    }
    var configs = config.split(';');
    return configs.length >= 4 && configs[0].isNotEmpty;
  }

  Future<void> uploadData() async {
    if (_isUploading || _isDownloading) return;

    _isUploading = true;
    _lastError = null;
    update();

    try {
      var outcome = await Webdav.uploadData();
      _lastOutcome = outcome;
      if (!outcome.success) {
        _lastError = _formatError(outcome);
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _isUploading = false;
      update();
    }
  }

  Future<void> downloadData() async {
    if (_isUploading || _isDownloading) return;

    _isDownloading = true;
    _lastError = null;
    update();

    try {
      var outcome = await Webdav.downloadData();
      _lastOutcome = outcome;
      if (!outcome.success) {
        _lastError = _formatError(outcome);
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _isDownloading = false;
      update();
    }
  }

  String _formatError(SyncOutcome outcome) {
    final buffer = StringBuffer(outcome.reason ?? outcome.summary);
    if (outcome.suggestion != null && outcome.suggestion!.isNotEmpty) {
      buffer.write('\n建议：${outcome.suggestion}');
    }
    if (outcome.detail != null && outcome.detail!.isNotEmpty) {
      buffer.write('\n${outcome.detail}');
    }
    return buffer.toString();
  }
}
