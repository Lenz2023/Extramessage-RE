import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'save_file_bridge.dart';

const MethodChannel _filesChannel = MethodChannel('yishijie/files');

bool get supportsDirectDownloads => true;
bool get supportsSystemPicker =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get supportsShare =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<SaveExportOutcome> saveToDownloads({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      final res = await _filesChannel.invokeMapMethod<String, dynamic>(
        'saveToDownloads',
        {'filename': filename, 'bytes': bytes, 'mimeType': mimeType},
      );
      if (res == null) {
        return const SaveExportOutcome(saved: false, error: '未收到系统返回结果');
      }
      if (res['saved'] == true) {
        return SaveExportOutcome(
          saved: true,
          displayLocation: res['location'] as String? ?? filename,
          shareUri: res['uri'] as String?,
        );
      }
      if (res['cancelled'] == true) {
        return const SaveExportOutcome(saved: false, cancelled: true);
      }
      return SaveExportOutcome(
        saved: false,
        error: res['error'] as String? ?? '保存失败',
      );
    } catch (e) {
      return SaveExportOutcome(saved: false, error: '导出失败：$e');
    }
  }

  // Desktop fallback: write to user's Downloads folder (or system temp)
  try {
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    final dir = home != null
        ? Directory('$home${Platform.pathSeparator}Downloads')
        : Directory.systemTemp;
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}$filename');
    await file.writeAsBytes(bytes, flush: true);
    return SaveExportOutcome(saved: true, displayLocation: file.path);
  } catch (e) {
    return SaveExportOutcome(saved: false, error: '写入文件失败：$e');
  }
}

Future<SaveExportOutcome> saveWithPicker({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    try {
      final res = await _filesChannel.invokeMapMethod<String, dynamic>(
        'saveWithPicker',
        {'filename': filename, 'bytes': bytes, 'mimeType': mimeType},
      );
      if (res == null || res['cancelled'] == true) {
        return const SaveExportOutcome(saved: false, cancelled: true);
      }
      if (res['saved'] == true) {
        return SaveExportOutcome(
          saved: true,
          displayLocation: res['location'] as String? ?? filename,
          shareUri: res['uri'] as String?,
        );
      }
      return SaveExportOutcome(
        saved: false,
        error: res['error'] as String? ?? '保存失败',
      );
    } catch (e) {
      return SaveExportOutcome(saved: false, error: '导出失败：$e');
    }
  }
  return saveToDownloads(
    filename: filename,
    bytes: bytes,
    mimeType: mimeType,
  );
}

Future<bool> shareExportedUri({
  required String uri,
  required String mimeType,
  String? subject,
}) async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    final ok = await _filesChannel.invokeMethod<bool>('shareContentUri', {
      'uri': uri,
      'mimeType': mimeType,
      'subject': subject ?? '异次元通讯存档备份',
    });
    return ok == true;
  } catch (_) {
    return false;
  }
}

Future<PickedBackupFile?> pickBackupFile() async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    final res = await _filesChannel.invokeMapMethod<String, dynamic>(
      'pickFile',
    );
    if (res == null || res['cancelled'] == true) return null;
    final raw = res['bytes'];
    if (raw is! Uint8List) {
      throw const FormatException('无法读取所选文件内容');
    }
    return PickedBackupFile(
      name: (res['name'] as String?) ?? 'backup',
      bytes: raw,
    );
  }
  throw UnsupportedError('当前平台请使用文件拖拽或备份密钥导入');
}
