import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';

class PickedImageResult {
  const PickedImageResult({
    required this.dataUrl,
    required this.suggestedName,
    required this.byteLength,
    required this.mimeType,
  });

  final String dataUrl;
  final String suggestedName;
  final int byteLength;
  final String mimeType;

  String get readableSize {
    if (byteLength < 1024) return '$byteLength B';
    if (byteLength < 1024 * 1024) {
      return '${(byteLength / 1024).toStringAsFixed(1)} KB';
    }
    return '${(byteLength / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

class WorkshopImageImporter {
  static final ImagePicker _picker = ImagePicker();

  /// 从相册或本地文件选择图片，自动适度缩放并编码为可直接内嵌进 MOD 包的 Base64 DataURL。
  static Future<PickedImageResult?> pickAndEncodeImage({
    int maxDimension = 720,
    int jpegQuality = 78,
  }) async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: maxDimension.toDouble(),
      maxHeight: maxDimension.toDouble(),
      imageQuality: jpegQuality,
    );
    if (file == null) return null;

    var bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;

    var mime = _detectMime(bytes, file.name);

    // Web / 桌面端 image_picker 可能返回原图，若体积偏大则通过引擎解码缩放一次。
    if (bytes.length > 320 * 1024 && mime != 'image/gif') {
      final resized = await _tryDownscalePng(bytes, maxDimension);
      if (resized != null && resized.length < bytes.length) {
        bytes = resized;
        mime = 'image/png';
      }
    }

    final baseName = _stripExtension(file.name);
    final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
    return PickedImageResult(
      dataUrl: dataUrl,
      suggestedName: baseName,
      byteLength: bytes.length,
      mimeType: mime,
    );
  }

  static Future<Uint8List?> _tryDownscalePng(
    Uint8List sourceBytes,
    int maxDimension,
  ) async {
    try {
      final probeCodec = await ui.instantiateImageCodec(sourceBytes);
      final probeFrame = await probeCodec.getNextFrame();
      final srcW = probeFrame.image.width;
      final srcH = probeFrame.image.height;
      probeFrame.image.dispose();
      probeCodec.dispose();

      if (srcW <= maxDimension && srcH <= maxDimension) {
        return null;
      }

      final targetW = srcW >= srcH ? maxDimension : null;
      final targetH = srcH > srcW ? maxDimension : null;

      final codec = await ui.instantiateImageCodec(
        sourceBytes,
        targetWidth: targetW,
        targetHeight: targetH,
      );
      final frame = await codec.getNextFrame();
      final byteData =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  static String _detectMime(Uint8List bytes, String fileName) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46) {
      return 'image/gif';
    }
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  static String _stripExtension(String name) {
    final cleaned = name.replaceAll('\\', '/').split('/').last;
    final dot = cleaned.lastIndexOf('.');
    if (dot <= 0) return cleaned;
    return cleaned.substring(0, dot);
  }
}
