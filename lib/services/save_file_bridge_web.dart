import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'save_file_bridge.dart';

bool get supportsDirectDownloads => true;
bool get supportsSystemPicker => false;
bool get supportsShare => false;

Future<SaveExportOutcome> saveToDownloads({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async {
  try {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = filename
      ..style.display = 'none';
    web.document.body?.appendChild(anchor);
    anchor.click();
    anchor.remove();
    Future<void>.delayed(const Duration(seconds: 5), () {
      web.URL.revokeObjectURL(url);
    });
    return SaveExportOutcome(saved: true, displayLocation: '浏览器下载 · $filename');
  } catch (e) {
    return SaveExportOutcome(saved: false, error: '浏览器下载失败：$e');
  }
}

Future<SaveExportOutcome> saveWithPicker({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) => saveToDownloads(
  filename: filename,
  bytes: bytes,
  mimeType: mimeType,
);

Future<bool> shareExportedUri({
  required String uri,
  required String mimeType,
  String? subject,
}) async => false;

Future<PickedBackupFile?> pickBackupFile() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..multiple = false
    ..accept = '.zip,.json,.txt';
  final selection = Completer<web.FileList?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      if (!selection.isCompleted) selection.complete(input.files);
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!selection.isCompleted) selection.complete(null);
    }).toJS,
  );
  input.click();
  final files = await selection.future;
  if (files == null || files.length == 0) return null;
  final file = files.item(0)!;
  final buf = await file.arrayBuffer().toDart;
  return PickedBackupFile(
    name: file.name,
    bytes: buf.toDart.asUint8List(),
  );
}
