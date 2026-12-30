import 'dart:typed_data';

import 'save_file_bridge_io.dart'
    if (dart.library.js_interop) 'save_file_bridge_web.dart' as impl;

class SaveExportOutcome {
  final bool saved;
  final bool cancelled;
  final String? displayLocation;
  final String? shareUri;
  final String? error;

  const SaveExportOutcome({
    required this.saved,
    this.cancelled = false,
    this.displayLocation,
    this.shareUri,
    this.error,
  });
}

class PickedBackupFile {
  final String name;
  final Uint8List bytes;

  const PickedBackupFile({required this.name, required this.bytes});
}

class SaveFileBridge {
  static bool get supportsDirectDownloads => impl.supportsDirectDownloads;
  static bool get supportsSystemPicker => impl.supportsSystemPicker;
  static bool get supportsShare => impl.supportsShare;

  /// Downloads/saves the archive directly into the device Downloads folder
  /// (Android `Download/异次元通讯/`, Web browser download, Desktop Downloads).
  static Future<SaveExportOutcome> saveToDownloads({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) => impl.saveToDownloads(
    filename: filename,
    bytes: bytes,
    mimeType: mimeType,
  );

  /// Opens the system "Save As" document picker (Android SAF) or falls back to
  /// standard download on Web/Desktop.
  static Future<SaveExportOutcome> saveWithPicker({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) => impl.saveWithPicker(
    filename: filename,
    bytes: bytes,
    mimeType: mimeType,
  );

  /// Opens the system share sheet for an exported Android content URI.
  static Future<bool> shareExportedUri({
    required String uri,
    required String mimeType,
    String? subject,
  }) => impl.shareExportedUri(
    uri: uri,
    mimeType: mimeType,
    subject: subject,
  );

  /// Opens a system file picker for `.zip`, `.json`, or `.txt` backup files.
  /// Returns `null` if the user cancels.
  static Future<PickedBackupFile?> pickBackupFile() => impl.pickBackupFile();
}
