import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Universal image widget supporting built-in `assets/...`, inline Base64
/// `data:image/...;base64,...`, and remote `http(s)://...` URLs.
class SmartAssetImage extends StatelessWidget {
  final String source;
  final double? width;
  final double? height;
  final BoxFit fit;

  static final Map<String, Uint8List> _memCache = {};

  const SmartAssetImage(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  Uint8List? _decodeDataUri(String uri) {
    final cached = _memCache[uri];
    if (cached != null) return cached;
    final comma = uri.indexOf(',');
    if (comma < 0) return null;
    try {
      final bytes = base64Decode(uri.substring(comma + 1).trim());
      if (_memCache.length > 48) _memCache.clear();
      _memCache[uri] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Widget _fallback() => Container(
        width: width,
        height: height,
        color: const Color(0xFF242834),
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined,
            size: 20, color: Colors.white38),
      );

  @override
  Widget build(BuildContext context) {
    final s = source.trim();
    if (s.isEmpty) return _fallback();
    if (s.startsWith('data:image/')) {
      final bytes = _decodeDataUri(s);
      if (bytes == null) return _fallback();
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(),
      );
    }
    if (s.startsWith('http://') || s.startsWith('https://')) {
      return Image.network(
        s,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(),
      );
    }
    return Image.asset(
      s,
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      errorBuilder: (_, err, _) {
        debugPrint('[SmartAssetImage] failed to load asset "$s": $err');
        return _fallback();
      },
    );
  }
}
