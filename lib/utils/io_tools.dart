import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
//import 'package:file_picker_ohos/file_picker_ohos.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pica_comic/base.dart';
import 'package:pica_comic/foundation/comic_source/comic_source.dart';
import 'package:pica_comic/foundation/comic_details_cache.dart';
import 'package:pica_comic/components/components.dart';
import 'package:pica_comic/foundation/cache_manager.dart';
import 'package:pica_comic/foundation/history.dart';
import 'package:pica_comic/foundation/image_translation/translation_store.dart';
import 'package:pica_comic/foundation/local_favorites.dart';
import 'package:pica_comic/foundation/log.dart';
import 'package:pica_comic/foundation/platform_utils.dart';
import 'package:pica_comic/foundation/sqlite_connection.dart';
import 'package:pica_comic/network/cookie_jar.dart';
import 'package:pica_comic/network/download.dart';
import 'package:pica_comic/network/download_model.dart';
import 'package:pica_comic/utils/io_extensions.dart';
import 'package:pica_comic/utils/sync_scope.dart';
import 'package:pica_comic/utils/sync_status.dart';
import 'package:pica_comic/utils/zip_utils.dart';

import '../foundation/app.dart';

Future<double> getFolderSize(Directory path) async {
  double total = 0;
  for (var f in path.listSync(recursive: true)) {
    if (FileSystemEntity.typeSync(f.path) == FileSystemEntityType.file) {
      total += File(f.path).lengthSync() / 1024 / 1024;
    }
  }
  return total;
}

Future<bool> exportComic(String id, String name,
    [List<String>? epNames]) async {
  try {
    name = sanitizeFileName(name, maxLength: 251);
    var data = ExportComicData(
      id,
      downloadManager.path!,
      name,
      epNames,
      downloadManager.getDirectory(id),
    );
    var res = await compute(runningExportComic, data);
    if (!res) {
      return false;
    }

    if (PlatformUtils.isOhos) {
      await FilePicker.platform.saveFile(
        fileName: '$name.zip',
        type: FileType.any,
        bytes: await File('${data.path}$pathSep$name.zip').readAsBytes(),
      );
    } else if (App.isMobile) {
      var params =
          SaveFileDialogParams(sourceFilePath: '${data.path}$pathSep$name.zip');
      await FlutterFileDialog.saveFile(params: params);
    } else {
      final FileSaveLocation? result =
          await getSaveLocation(suggestedName: '$name.zip');

      if (result != null) {
        const String mimeType = 'application/zip';
        final XFile textFile =
            XFile('${data.path}$pathSep$name.zip', mimeType: mimeType);
        await textFile.saveTo(result.path);
      }
    }

    var file = File('${data.path}$pathSep$name.zip');
    file.delete();
    return true;
  } catch (e) {
    return false;
  }
}

Future<bool> exportComics(List<DownloadedItem> comics) async {
  try {
    var exportDatas = <ExportComicData>[];
    for (var comic in comics) {
      var id = comic.id;
      var name = sanitizeFileName(comic.name);
      var path = downloadManager.path;
      var epNames = comic.eps;
      exportDatas.add(ExportComicData(
        id,
        path!,
        name,
        epNames,
        downloadManager.getDirectory(id),
      ));
    }
    await Isolate.run(() => runningExportComics(exportDatas));
    if (PlatformUtils.isOhos) {
      await FilePicker.platform.saveFile(
        fileName: 'comics.zip',
        type: FileType.any,
        bytes: await File('${downloadManager.path}/comics.zip').readAsBytes(),
      );
    } else if (App.isMobile) {
      var params = SaveFileDialogParams(
          sourceFilePath: '${downloadManager.path}/comics.zip');
      await FlutterFileDialog.saveFile(params: params);
    } else {
      final FileSaveLocation? result =
          await getSaveLocation(suggestedName: 'comics.zip');

      if (result != null) {
        const String mimeType = 'application/zip';
        final XFile textFile =
            XFile('${downloadManager.path}/comics.zip', mimeType: mimeType);
        await textFile.saveTo(result.path);
      }
    }
    var file = File('${downloadManager.path}/comics.zip');
    if (file.existsSync()) {
      file.delete();
    }
    return true;
  } catch (e) {
    return false;
  }
}

Future<bool> exportPdf(String pdfPath) async {
  try {
    if (PlatformUtils.isOhos) {
      await FilePicker.platform.saveFile(
        fileName: File(pdfPath).name,
        type: FileType.any,
        bytes: await File(pdfPath).readAsBytes(),
      );
    } else if (App.isMobile) {
      var params = SaveFileDialogParams(sourceFilePath: pdfPath);
      await FlutterFileDialog.saveFile(params: params);
    } else {
      final FileSaveLocation? result = await getSaveLocation(
        suggestedName: File(pdfPath).name,
        acceptedTypeGroups: [
          const XTypeGroup(label: 'pdf', extensions: ['pdf'])
        ],
      );

      if (result != null) {
        const String mimeType = 'application/pdf';
        final XFile textFile = XFile(pdfPath, mimeType: mimeType);
        await textFile.saveTo(result.path);
      }
    }
    if (File(pdfPath).existsSync()) {
      File(pdfPath).delete();
    }
    return true;
  } catch (e) {
    return false;
  }
}

class ExportComicData {
  String id;
  String path;
  String name;
  String directory;
  List<String>? epNames;

  ExportComicData(this.id, this.path, this.name, this.epNames, this.directory);
}

Future<bool> runningExportComic(ExportComicData data) async {
  final fileName = '${data.path}/${data.name}.zip';
  try {
    final path = Directory("${data.path}/${data.directory}");
    var zipFile = createZipWriter(fileName);
    String? currentDirName;

    void walk(String path) {
      for (var entry in Directory(path).listSync()) {
        if (entry is Directory) {
          var index = int.parse(entry.name) - 1;
          currentDirName = sanitizeFileName(
              data.epNames?.elementAtOrNull(index) ?? "Chapter ${index + 1}");
          walk(entry.path);
        } else {
          var filePathInZip = sanitizeFileName(data.name);
          if (currentDirName != null) {
            filePathInZip += "/$currentDirName";
          }
          filePathInZip += "/${entry.name}";
          zipFile.addFile(filePathInZip, entry.path);
        }
      }
    }

    walk(path.path);
    zipFile.close();
    return true;
  } catch (e, s) {
    LogManager.addLog(LogLevel.error, "IO", "$e\n$s");
    return false;
  }
}

Future<bool> runningExportComics(List<ExportComicData> datas) async {
  try {
    var result = "${datas.first.path}/comics.zip";
    if (File(result).existsSync()) {
      File(result).deleteSync();
    }
    var zipFile = createZipWriter(result);
    for (var data in datas) {
      final directory = Directory('${data.path}/${data.directory}');

      String? currentDirName;

      void walk(String path) {
        for (var entry in Directory(path).listSync()) {
          if (entry is Directory) {
            var index = int.parse(entry.name) - 1;
            currentDirName = sanitizeFileName(
                data.epNames?.elementAtOrNull(index) ?? "Chapter ${index + 1}");
            walk(entry.path);
          } else {
            var filePathInZip = sanitizeFileName(data.name);
            if (currentDirName != null) {
              filePathInZip += "/$currentDirName";
            }
            filePathInZip += "/${entry.name}";
            zipFile.addFile(filePathInZip, entry.path);
          }
        }
      }

      walk(directory.path);
    }
    zipFile.close();
    return true;
  } catch (e, s) {
    LogManager.addLog(LogLevel.error, "IO", "$e\n$s");
    return false;
  }
}

Future<void> eraseCache() async {
  return CacheManager().clear();
}

Future<void> copyDirectory(Directory source, Directory destination) async {
  try {
    List<FileSystemEntity> contents = source.listSync();
    for (FileSystemEntity content in contents) {
      String newPath = destination.path +
          Platform.pathSeparator +
          content.path.split(Platform.pathSeparator).last;

      if (content is File) {
        content.copySync(newPath);
      } else if (content is Directory) {
        Directory newDirectory = Directory(newPath);
        newDirectory.createSync();
        copyDirectory(content.absolute, newDirectory.absolute);
      }
    }
  } catch (e, s) {
    LogManager.addLog(LogLevel.error, "IO", "$e\n$s");
    rethrow;
  }
}

/// move all files and directories from source to destination
Future<void> moveDirectory(Directory source, Directory destination) async {
  try {
    source = source.absolute;
    destination = destination.absolute;
    List<FileSystemEntity> contents = source.listSync();
    for (FileSystemEntity content in contents) {
      if (content is File) {
        await content
            .rename(destination.path + Platform.pathSeparator + content.name);
      } else if (content is Directory) {
        Directory newDirectory =
            Directory(destination.path + Platform.pathSeparator + content.name);
        newDirectory.createSync(recursive: true);
        await moveDirectory(content, newDirectory);
      }
    }
    await source.deleteIgnoreError(recursive: true);
  } catch (e, s) {
    LogManager.addLog(LogLevel.error, "IO", "$e\n$s");
    rethrow;
  }
}

///检查下载目录是否可用, 不可用则重置
Future<void> checkDownloadPath() async {
  var path = appdata.settings[22];
  if (PlatformUtils.isOhos) {
    if (path.isNotEmpty) {
      appdata.settings[22] = "";
      appdata.updateSettings();
    }
    return;
  }
  if (path.isNotEmpty) {
    var directory = Directory(path);
    if (!directory.existsSync()) {
      appdata.settings[22] = "";
      appdata.updateSettings();
    }
  }
}

Future<String?> _exportData(String path, String appdataString,
    String? downloadPath, String outPath, List<String> skippedFiles,
    List<String> skippedDirs) async {
  final skipFiles = skippedFiles.toSet();
  final skipDirs = skippedDirs.toSet();
  var encode = createPortableZipWriter(outPath);
  try {
    void addDirectoryToZip(Directory directory, String zipPath) {
      for (final entry in directory.listSync()) {
        if (entry is File) {
          encode.addFile('$zipPath/${entry.name}', entry.path);
        } else if (entry is Directory) {
          addDirectoryToZip(entry, '$zipPath/${entry.name}');
        }
      }
    }

    void addOptionalDirectoryWithMarker(String name) {
      if (skipDirs.contains(name)) {
        return;
      }
      final directory = Directory("$path${pathSep}$name");
      final marker = File("$path${pathSep}$name.marker");
      if (directory.existsSync()) {
        marker.writeAsStringSync("");
        encode.addFile(marker.name, marker.path);
        addDirectoryToZip(directory, name);
      }
    }

    var filePath = "$path${pathSep}appdata";
    var file = File(filePath);
    if (file.existsSync()) {
      file.deleteSync();
    }
    file.createSync();
    file.writeAsStringSync(appdataString);
    encode.addFile(file.uri.pathSegments.last, file.path);
    var localFavorite = File("$path${pathSep}local_favorite.db");
    var history = File("$path${pathSep}history.db");
    var translationStore = File("$path${pathSep}image_translation.db");
    var detailsCache = File("$path${pathSep}details_cache.db");
    var localComicFolders = File("$path${pathSep}local_comic_folders.json");
    var localAddComicUi = File("$path${pathSep}local_add_comic_ui.json");
    var localAddComic = Directory("$path${pathSep}local_add_comic");
    var localAddComicMarker = File("$path${pathSep}local_add_comic.marker");
    if (!localFavorite.existsSync()) {
      localFavorite.createSync();
    }
    if (!history.existsSync()) {
      history.createSync();
    }
    if (!localComicFolders.existsSync()) {
      localComicFolders.createSync();
      localComicFolders.writeAsStringSync("[]");
    }
    if (!localAddComicUi.existsSync()) {
      localAddComicUi.createSync();
      localAddComicUi.writeAsStringSync("{}");
    }
    if (!skipFiles.contains(localFavorite.name)) {
      encode.addFile(
          localFavorite.name, localFavorite.path.replaceAll("\\", "/"));
    }
    if (!skipFiles.contains(history.name)) {
      encode.addFile(history.name, history.path);
    }
    if (translationStore.existsSync() &&
        !skipFiles.contains(translationStore.name)) {
      encode.addFile(translationStore.name, translationStore.path);
    }
    if (detailsCache.existsSync() &&
        !skipFiles.contains(detailsCache.name)) {
      encode.addFile(detailsCache.name, detailsCache.path);
    }
    if (!skipFiles.contains(localComicFolders.name)) {
      encode.addFile(localComicFolders.name, localComicFolders.path);
    }
    if (!skipFiles.contains(localAddComicUi.name)) {
      encode.addFile(localAddComicUi.name, localAddComicUi.path);
    }
    if (!skipFiles.contains('cookies.db')) {
      encode.addFile('cookies.db', "$path/cookies.db");
    }
    if (!skipDirs.contains('comic_source') &&
        Directory("$path/comic_source").existsSync()) {
      await for (var entry in Directory("$path/comic_source").list()) {
        if (entry is File) {
          encode.addFile('comic_source/${entry.name}', entry.path);
        }
      }
    }
    if (!skipDirs.contains('local_add_comic') && localAddComic.existsSync()) {
      localAddComicMarker.writeAsStringSync("");
      encode.addFile(localAddComicMarker.name, localAddComicMarker.path);
      addDirectoryToZip(localAddComic, 'local_add_comic');
    }
    addOptionalDirectoryWithMarker('chapter_comments');
    addOptionalDirectoryWithMarker('comic_comments');
    if (downloadPath != null) {
      downloadPath = downloadPath.replaceAll('\\', '/');
      var sourceFolder =
          downloadPath.substring(0, downloadPath.lastIndexOf('/'));
      void walk(String path) {
        for (var entry in Directory(path).listSync()) {
          if (entry is Directory) {
            walk(entry.path);
          } else {
            var filePathInZip = entry.path.replaceFirst(sourceFolder, "");
            if (filePathInZip.startsWith('/') ||
                filePathInZip.startsWith('\\')) {
              filePathInZip = filePathInZip.substring(1);
            }
            encode.addFile(filePathInZip, entry.path);
          }
        }
      }

      walk(downloadPath);
    }
    return null;
  } catch (e) {
    return e.toString();
  } finally {
    final localAddComicMarker = File("$path${pathSep}local_add_comic.marker");
    if (localAddComicMarker.existsSync()) {
      localAddComicMarker.deleteSync();
    }
    for (final markerName in [
      'chapter_comments.marker',
      'comic_comments.marker'
    ]) {
      final marker = File("$path${pathSep}$markerName");
      if (marker.existsSync()) {
        marker.deleteSync();
      }
    }
    encode.close();
  }
}

Future<String> exportDataToFile(bool includeDownload, String outPath,
    {bool applySyncScope = false, String? syncVersion}) async {
  var path = App.dataPath;
  try {
    Map<String, dynamic> json = appdata.toJson();
    final needCopySettings = applySyncScope || syncVersion != null;
    final settingsList = needCopySettings
        ? List<String>.from(json['settings'] as List)
        : null;
    if (syncVersion != null && settingsList != null) {
      while (settingsList.length <= 46) {
        settingsList.add('0');
      }
      settingsList[46] = syncVersion;
    }
    final skippedFiles = <String>[];
    final skippedDirs = <String>[];
    if (applySyncScope && settingsList != null) {
      final settings = appdata.settings;
      final skippedIndices = skippedSyncSettingIndices(settings);
      for (final index in skippedIndices) {
        if (index >= 0 && index < settingsList.length) {
          settingsList[index] = syncSkipMarker;
        }
      }
      final skippedKeys = skippedSyncAppdataKeys(settings);
      if (skippedKeys.contains('blockingKeywords')) {
        json['blockingKeywords'] = <String>[];
      }
      if (skippedKeys.contains('favoriteTags')) {
        json['favoriteTags'] = <String>[];
      }
      if (skippedKeys.contains('translationSettings')) {
        json['translationSettings'] = syncSkipMarker;
      }
      if (skippedKeys.contains('translationImplicitData')) {
        json['translationImplicitData'] = syncSkipMarker;
      }
      skippedFiles.addAll(skippedSyncDataFiles(settings));
      skippedDirs.addAll(skippedSyncDataDirs(settings));
    }
    if (settingsList != null) {
      json['settings'] = settingsList;
    }
    var appdataString = const JsonEncoder().convert(json);
    var downloadPath = includeDownload ? DownloadManager().path : null;
    // 打包前对所有 SQLite 数据库执行 WAL checkpoint，避免把未落盘的旧内容打进同步包
    for (final dbName in [
      'history.db',
      'local_favorite.db',
      'cookies.db',
      'image_translation.db',
      'details_cache.db',
    ]) {
      final dbPath = "$path${pathSep}$dbName";
      if (File(dbPath).existsSync()) {
        try {
          await DatabaseGateway.instance.isolateOp(dbPath, (db) {
            db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
          });
        } catch (e, s) {
          Log.warning('Export Data', 'Failed to checkpoint $dbName: $e\n$s');
        }
      }
    }
    var res = await compute<List<dynamic>, String?>(
        (message) => _exportData(
            message[0] as String,
            message[1] as String,
            message[2] as String?,
            message[3] as String,
            List<String>.from(message[4] as List),
            List<String>.from(message[5] as List)),
        [path, appdataString, downloadPath, outPath, skippedFiles, skippedDirs]);

    if (res != null) {
      throw Exception(res);
    }
  } catch (e, s) {
    LogManager.addLog(LogLevel.error, "IO", "$e\n$s");
    rethrow;
  }
  return outPath;
}

Future<bool> runExportData(bool includeDownload) async {
  try {
    var outPath = '${App.cachePath}/userdata.picadata';
    if (App.isDesktop) {
      final FileSaveLocation? result =
          await getSaveLocation(suggestedName: 'userData.picadata');
      if (result == null) {
        return true;
      }
      outPath = result.path;
    }
    if (await File(outPath).exists()) {
      await File(outPath).delete();
    }
    await exportDataToFile(includeDownload, outPath);

    var dialog = showLoadingDialog(
      App.globalContext!,
      barrierDismissible: false,
      allowCancel: false,
    );

    if (PlatformUtils.isOhos) {
      await downloadManager.init();
      var downloadPath = downloadManager.path;
      if (downloadPath == null || downloadPath.isEmpty) {
        throw Exception("Download directory unavailable");
      }
      var targetFile = File("$downloadPath/userData.picadata");
      if (await targetFile.exists()) {
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        targetFile = File("$downloadPath/userData_$timestamp.picadata");
      }
      await File(outPath).copy(targetFile.path);
      await File(outPath).delete();
    } else if (App.isMobile) {
      var params = SaveFileDialogParams(sourceFilePath: outPath);
      await FlutterFileDialog.saveFile(params: params);
      File(outPath).delete();
    }

    dialog.close();
  } catch (e, s) {
    LogManager.addLog(LogLevel.error, "IO", "$e\n$s");
    return false;
  }
  return true;
}

/// 导入结果：区分成功、跳过与失败，并带上历史记录合并统计。
class ImportResult {
  ImportResult({
    required this.success,
    this.skipped = false,
    this.message = '',
    this.fileVersion,
    this.historyAdded = 0,
    this.historyUpdated = 0,
    this.historySkipped = 0,
  });

  final bool success;
  final bool skipped;
  final String message;
  final int? fileVersion;
  final int historyAdded;
  final int historyUpdated;
  final int historySkipped;
}

/// import data, filePath is used for webdav
/// [applySyncScope] 为 true 时按「数据同步」的分组开关过滤数据
Future<bool> importData([String? filePath, bool applySyncScope = false]) async {
  final res = await importDataDetailed(
    filePath: filePath,
    applySyncScope: applySyncScope,
    checkVersion: filePath != null,
  );
  return res.success;
}

/// 详细导入：返回跳过/失败原因与历史记录合并统计。
///
/// - [checkVersion] 为 true 时，同步包版本不高于本机则跳过，且不会写入任何数据。
/// - 导入全程禁止触发自动上传，避免刚导入的数据被反向覆盖。
Future<ImportResult> importDataDetailed({
  String? filePath,
  bool applySyncScope = false,
  bool checkVersion = false,
}) async {
  final scopeSkippedFiles =
      applySyncScope ? skippedSyncDataFiles(appdata.settings) : <String>{};
  final scopeSkippedDirs =
      applySyncScope ? skippedSyncDataDirs(appdata.settings) : <String>{};
  var path = (await getApplicationSupportDirectory()).path;
  if (filePath == null) {
    if (PlatformUtils.isOhos) {
      try {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['picadata'],
          allowMultiple: false,
          withData: true,
        );
        if (result != null && result.files.isNotEmpty) {
          final picked = result.files.first;
          filePath = picked.path;
          if ((filePath == null || filePath.isEmpty) &&
              picked.bytes != null &&
              picked.bytes!.isNotEmpty) {
            final temp = File(
                '$path${pathSep}picked_${DateTime.now().millisecondsSinceEpoch}.picadata');
            temp.writeAsBytesSync(picked.bytes!);
            filePath = temp.path;
            LogManager.addLog(LogLevel.info, "importData",
                "OHOS picker fallback: wrote bytes to $filePath");
          }
        }
      } catch (e, s) {
        LogManager.addLog(
            LogLevel.error, "importData", "OHOS file picker failed: $e\n$s");
      }
      if (filePath == null) {
        return ImportResult(success: false, message: '未选择备份文件');
      }
    }
    if (filePath == null && App.isMobile) {
      var params = const OpenFileDialogParams();
      filePath = await FlutterFileDialog.pickFile(params: params);
    } else if (filePath == null && !PlatformUtils.isOhos) {
      const XTypeGroup typeGroup = XTypeGroup(
        label: 'data',
      );
      final XFile? file =
          await openFile(acceptedTypeGroups: <XTypeGroup>[typeGroup]);
      filePath = file?.path;
    }
    if (filePath == null) {
      LogManager.addLog(LogLevel.error, "importData", "filePath is null");
      return ImportResult(success: false, message: '未选择备份文件');
    }
  }
  try {
    final pickedFile = File(filePath);
    final exists = pickedFile.existsSync();
    final size = exists ? pickedFile.lengthSync() : 0;
    LogManager.addLog(LogLevel.info, "importData",
        "准备导入: $filePath, 存在=$exists, 大小=${size}B");
    if (!exists || size == 0) {
      LogManager.addLog(LogLevel.error, "importData", "选中的备份文件不存在或大小为0");
      return ImportResult(
          success: false, message: '备份文件不存在或为空（$filePath）');
    }
    final raf = pickedFile.openSync();
    try {
      final header = raf.readSync(4);
      LogManager.addLog(LogLevel.info, "importData",
          "文件头: ${header.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}");
    } finally {
      raf.closeSync();
    }
  } catch (e, s) {
    LogManager.addLog(
        LogLevel.error, "importData", "检查备份文件出错: $e\n$s\n路径: $filePath");
    return ImportResult(success: false, message: '检查备份文件失败：$e');
  }
  SingleInstanceCookieJar.instance?.dispose();
  DownloadManager().dispose();
  ComicDetailsCache().close();
  final downloadPath = DownloadManager().path ?? '';
  final dataTempPath = '$path${pathSep}dataTemp';
  SyncStatus.instance.beginSuppressAutoUpload();
  try {
    final result =
        await compute<List<String>, Map<String, dynamic>>((data) async {
      var path = data[0];
      final skipFiles = data[5].split('\n').where((e) => e.isNotEmpty).toSet();
      final skipDirs = data[6].split('\n').where((e) => e.isNotEmpty).toSet();
      await extractZipFile(data[1], "$path/dataTemp");
      _flattenExtractedRoot("$path/dataTemp");
      final downloadPathStr = data[2];
      final downloadPath = downloadPathStr.isEmpty
          ? null
          : Directory(downloadPathStr);
      List<FileSystemEntity> contents = Directory("$path/dataTemp").listSync();
      const knownDirectories = {
        "comic_source",
        "download",
        "local_add_comic",
        "chapter_comments",
        "comic_comments",
      };
      for (FileSystemEntity item in contents) {
        if (item is Directory) {
          if (!knownDirectories.contains(item.name) &&
              !Directory('$path/dataTemp/download').existsSync()) {
            item.renameSync('$path/dataTemp/download');
          }
        }
      }
      final appdataFile = File("$path/dataTemp/appdata");
      if (!appdataFile.existsSync()) {
        final dir = Directory("$path/dataTemp");
        final entries = dir.listSync(recursive: true).map((entity) {
          final relative =
              entity.path.replaceFirst("$path/dataTemp", "dataTemp");
          return "${entity is Directory ? "Dir" : "File"}:$relative";
        }).toList();
        final listing = entries.isEmpty ? "<empty>" : entries.join("\n");
        LogManager.addLog(
            LogLevel.error, "importData", "未找到appdata，目录结构:\n$listing");
        throw Exception("未找到appdata文件, 解压结果如下:\n$listing");
      }
      final json = appdataFile.readAsStringSync();
      final decoded = const JsonDecoder().convert(json);
      final rawSettings = decoded is Map ? decoded["settings"] : null;
      final rawVersion =
          rawSettings is List ? rawSettings.elementAtOrNull(46) : null;
      final fileVersion = int.tryParse(rawVersion?.toString() ?? "1") ?? 1;
      final checkEnabled = data[4] == "1";
      final localVersion = int.tryParse(data[3]) ?? 0;
      if (checkEnabled && fileVersion <= localVersion) {
        return <String, dynamic>{
          'skipped': true,
          'json': json,
          'fileVersion': fileVersion,
        };
      }
      var localFavorite = File('$path/dataTemp/localFavorite');
      if (localFavorite.existsSync()) {
        if (!skipFiles.contains('local_favorite.db')) {
          localFavorite.copySync('$path/localFavorite');
        }
      } else {
        var localFavorite2 = File('$path/dataTemp/local_favorite.db');
        if (localFavorite2.existsSync() &&
            !skipFiles.contains('local_favorite.db')) {
          localFavorite2.copySync('$path/local_favorite_temp.db');
        }
      }
      var history = File('$path/dataTemp/history.db');
      if (history.existsSync() && !skipFiles.contains('history.db')) {
        history.copySync('$path/history_temp.db');
      }
      var detailsCache = File('$path/dataTemp/details_cache.db');
      if (detailsCache.existsSync() &&
          !skipFiles.contains('details_cache.db')) {
        detailsCache.copySync('$path/details_cache.db');
      }
      var localComicFolders = File('$path/dataTemp/local_comic_folders.json');
      if (localComicFolders.existsSync() &&
          !skipFiles.contains('local_comic_folders.json')) {
        localComicFolders.copySync('$path/local_comic_folders.json');
      }
      var localAddComicUi = File('$path/dataTemp/local_add_comic_ui.json');
      if (localAddComicUi.existsSync() &&
          !skipFiles.contains('local_add_comic_ui.json')) {
        localAddComicUi.copySync('$path/local_add_comic_ui.json');
      }
      var comicSource = Directory('$path/dataTemp/comic_source');
      if (comicSource.existsSync() && !skipDirs.contains('comic_source')) {
        Directory("$path/comic_source").deleteSync(recursive: true);
        comicSource.renameSync('$path/comic_source');
      }
      var cookies = File('$path/dataTemp/cookies.db');
      if (cookies.existsSync() && !skipFiles.contains('cookies.db')) {
        cookies.copySync('$path/cookies.db');
      }
      var downloadData = Directory("$path/dataTemp/download");
      if (downloadData.existsSync() && downloadPath != null) {
        if (downloadPath.existsSync()) {
          downloadPath.deleteSync(recursive: true);
        }
        downloadPath.createSync(recursive: true);
        await moveDirectory(downloadData, downloadPath);
      }
      var localAddComicMarker = File('$path/dataTemp/local_add_comic.marker');
      var localAddComicData = Directory('$path/dataTemp/local_add_comic');
      if (!skipDirs.contains('local_add_comic') &&
          (localAddComicMarker.existsSync() ||
              localAddComicData.existsSync())) {
        var currentLocalAddComic = Directory('$path/local_add_comic');
        if (currentLocalAddComic.existsSync()) {
          currentLocalAddComic.deleteSync(recursive: true);
        }
        currentLocalAddComic.createSync(recursive: true);
        if (localAddComicData.existsSync()) {
          await moveDirectory(localAddComicData, currentLocalAddComic);
        }
      }
      for (final directoryName in ['chapter_comments', 'comic_comments']) {
        if (skipDirs.contains(directoryName)) {
          continue;
        }
        final marker = File('$path/dataTemp/$directoryName.marker');
        final backupDirectory = Directory('$path/dataTemp/$directoryName');
        if (marker.existsSync() || backupDirectory.existsSync()) {
          final currentDirectory = Directory('$path/$directoryName');
          if (currentDirectory.existsSync()) {
            currentDirectory.deleteSync(recursive: true);
          }
          currentDirectory.createSync(recursive: true);
          if (backupDirectory.existsSync()) {
            await moveDirectory(backupDirectory, currentDirectory);
          }
        }
      }
      return <String, dynamic>{
        'skipped': false,
        'json': json,
        'fileVersion': fileVersion,
      };
    }, [
      path,
      filePath,
      downloadPath,
      appdata.settings[46],
      checkVersion ? "1" : "0",
      scopeSkippedFiles.join('\n'),
      scopeSkippedDirs.join('\n'),
    ]);

    final fileVersion = (result['fileVersion'] as num?)?.toInt();
    if (result['skipped'] == true) {
      final message =
          '同步包版本 v$fileVersion 不高于本机版本 v${appdata.settings[46]}，已跳过';
      LogManager.addLog(LogLevel.info, "Appdata", message);
      return ImportResult(
        success: true,
        skipped: true,
        message: message,
        fileVersion: fileVersion,
      );
    }
    var translationStoreFile = File("$path/dataTemp/image_translation.db");
    if (await translationStoreFile.exists() &&
        !scopeSkippedFiles.contains('image_translation.db')) {
      if (!TranslationStore().isInitialized) {
        await TranslationStore().init();
      }
      await TranslationStore().mergeFrom(translationStoreFile.path);
    }
    final data = result['json'] as String;
    var json = const JsonDecoder().convert(data);
    if (applySyncScope && json is Map) {
      final settings = appdata.settings;
      final skippedIndices = skippedSyncSettingIndices(settings);
      final skippedKeys = skippedSyncAppdataKeys(settings);
      final rawSettings = json['settings'];
      if (rawSettings is List) {
        final merged = List<String>.from(rawSettings);
        for (var i = 0; i < merged.length; i++) {
          if (merged[i] == syncSkipMarker || skippedIndices.contains(i)) {
            if (i < settings.length) {
              merged[i] = settings[i];
            }
          }
        }
        json['settings'] = merged;
      }
      for (final key in skippedKeys) {
        if (key == 'blockingKeywords' || key == 'favoriteTags') {
          json.remove(key);
        } else {
          json[key] = syncSkipMarker;
        }
      }
    }
    var dataReadRes = await appdata.readDataFromJson(json);
    if (!dataReadRes) {
      LogManager.addLog(
          LogLevel.error, "Appdata", "appdata.readDataFromJson(json) failed");
      return ImportResult(
        success: false,
        message: '写入应用数据失败（appdata.readDataFromJson 返回 false）',
        fileVersion: fileVersion,
      );
    }
    await LocalFavoritesManager().readData();
    LocalFavoritesManager().updateUI();
    final merge = await HistoryManager().tryUpdateDb();
    return ImportResult(
      success: true,
      message: '导入完成',
      fileVersion: fileVersion,
      historyAdded: merge.added,
      historyUpdated: merge.updated,
      historySkipped: merge.skipped,
    );
  } catch (e, s) {
    Log.error("importData", "$e\n$s");
    return ImportResult(success: false, message: '导入失败：$e');
  } finally {
    await ComicSource.reload();
    SingleInstanceCookieJar.instance?.init();
    await DownloadManager().init();
    try {
      final dir = Directory(dataTempPath);
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    } catch (_) {}
    SyncStatus.instance.endSuppressAutoUpload();
  }
}

void saveLog(String log) async {
  var path = (await getTemporaryDirectory()).path;
  var file = File("$path${pathSep}logs.txt");
  file.writeAsStringSync(log);
  if (PlatformUtils.isOhos) {
    await FilePicker.platform.saveFile(
      fileName: "logs.txt",
      type: FileType.any,
      bytes: await file.readAsBytes(),
    );
  } else if (App.isMobile) {
    var params =
        SaveFileDialogParams(sourceFilePath: "$path${pathSep}logs.txt");
    await FlutterFileDialog.saveFile(params: params);
  } else {
    final String? directoryPath = await getDirectoryPath();
    if (directoryPath != null) {
      await file.copy("$directoryPath${pathSep}logs.txt");
    }
  }
}

Future<void> exportStringDataAsFile(String data, String fileName) async {
  if (PlatformUtils.isOhos) {
    final Uint8List fileData =
        Uint8List.fromList(const Utf8Encoder().convert(data));
    await FilePicker.platform.saveFile(
      fileName: fileName,
      type: FileType.any,
      bytes: fileData,
    );
  } else if (App.isMobile) {
    var cachePath = (await getApplicationCacheDirectory()).path;
    var file = File("$cachePath$pathSep$fileName");
    if (!file.existsSync()) {
      file.createSync();
    }
    file.writeAsStringSync(data);
    var params = SaveFileDialogParams(sourceFilePath: file.path);
    await FlutterFileDialog.saveFile(params: params);
  } else {
    final FileSaveLocation? result =
        await getSaveLocation(suggestedName: fileName);
    if (result == null) {
      return;
    }

    final Uint8List fileData =
        Uint8List.fromList(const Utf8Encoder().convert(data));
    const String mimeType = 'text/plain';
    final XFile textFile =
        XFile.fromData(fileData, mimeType: mimeType, name: fileName);
    await textFile.saveTo(result.path);
  }
}

Future<String?> getDataFromUserSelectedFile(List<String> extensions) async {
  if (PlatformUtils.isOhos) {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensions,
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        return null;
      }
      final picked = result.files.first;
      final path = picked.path;
      if (path != null && path.isNotEmpty) {
        return File(path).readAsStringSync();
      }
      final bytes = picked.bytes;
      if (bytes != null && bytes.isNotEmpty) {
        return utf8.decode(bytes, allowMalformed: true);
      }
    } catch (e, s) {
      LogManager.addLog(LogLevel.error, "getDataFromUserSelectedFile",
          "OHOS file picker failed: $e\n$s");
    }
    return null;
  }

  String? filePath;
  if (App.isMobile) {
    var params = const OpenFileDialogParams();
    filePath = await FlutterFileDialog.pickFile(params: params);
  } else {
    XTypeGroup typeGroup = XTypeGroup(
      label: 'data',
      extensions: extensions,
    );
    final XFile? file =
        await openFile(acceptedTypeGroups: <XTypeGroup>[typeGroup]);
    filePath = file?.path;
  }
  if (filePath == null) {
    return null;
  }
  return File(filePath).readAsStringSync();
}

void _flattenExtractedRoot(String dataTempPath) {
  final tempDir = Directory(dataTempPath);
  if (!tempDir.existsSync()) {
    return;
  }
  const appdataName = 'appdata';
  final appdataFile = File('$dataTempPath$pathSep$appdataName');
  if (appdataFile.existsSync()) {
    return;
  }
  final nestedAppdata = tempDir
      .listSync(recursive: true)
      .whereType<File>()
      .firstWhere(
          (file) =>
              file.name == appdataName && file.parent.path != dataTempPath,
          orElse: () => File(''));
  if (nestedAppdata.path.isEmpty) {
    return;
  }
  final nestedDir = nestedAppdata.parent;
  _moveDirectoryContentsToRoot(nestedDir, tempDir);
}

void _moveDirectoryContentsToRoot(Directory source, Directory targetRoot) {
  if (source.path == targetRoot.path) {
    return;
  }
  for (final entity in source.listSync()) {
    final targetPath = "${targetRoot.path}$pathSep${entity.name}";
    final targetType = FileSystemEntity.typeSync(targetPath);
    if (targetType == FileSystemEntityType.directory) {
      Directory(targetPath).deleteSync(recursive: true);
    } else if (targetType == FileSystemEntityType.file) {
      File(targetPath).deleteSync();
    }
    entity.renameSync(targetPath);
  }
  if (source.existsSync()) {
    source.deleteSync(recursive: true);
  }
}

extension FileExtension on File {
  String get name => uri.pathSegments.last;
}

String bytesLengthToReadableSize(int size) {
  if (size < 1024) {
    return "$size B";
  } else if (size < 1024 * 1024) {
    return "${(size / 1024).toStringAsFixed(2)} KB";
  } else if (size < 1024 * 1024 * 1024) {
    return "${(size / 1024 / 1024).toStringAsFixed(2)} MB";
  } else {
    return "${(size / 1024 / 1024 / 1024).toStringAsFixed(2)} GB";
  }
}
