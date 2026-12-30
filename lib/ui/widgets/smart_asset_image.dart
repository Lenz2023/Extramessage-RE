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
  static final Map<String, Size> _sizeCache = {};

  const SmartAssetImage(
    this.source, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  static Uint8List? _decodeDataUri(String uri) {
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

  static Size? cachedSizeFor(String source) => _sizeCache[source.trim()];

  static void rememberSize(String source, Size size) {
    final key = source.trim();
    if (key.isEmpty || size.width <= 0 || size.height <= 0) return;
    if (_sizeCache.length > 128 && !_sizeCache.containsKey(key)) {
      _sizeCache.clear();
    }
    _sizeCache[key] = size;
  }

  static ImageProvider? providerFor(String source) {
    final s = source.trim();
    if (s.isEmpty) return null;
    if (s.startsWith('data:image/')) {
      final bytes = _decodeDataUri(s);
      if (bytes == null) return null;
      return MemoryImage(bytes);
    }
    if (s.startsWith('http://') || s.startsWith('https://')) {
      return NetworkImage(s);
    }
    return AssetImage(s);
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

/// Chat photo bubble that preserves landscape vs portrait framing naturally.
class AdaptiveChatPhoto extends StatefulWidget {
  final String source;
  final VoidCallback onTap;

  const AdaptiveChatPhoto({
    super.key,
    required this.source,
    required this.onTap,
  });

  @override
  State<AdaptiveChatPhoto> createState() => _AdaptiveChatPhotoState();
}

class _AdaptiveChatPhotoState extends State<AdaptiveChatPhoto> {
  Size? _naturalSize;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _naturalSize = SmartAssetImage.cachedSizeFor(widget.source);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveSize();
  }

  @override
  void didUpdateWidget(covariant AdaptiveChatPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _naturalSize = SmartAssetImage.cachedSizeFor(widget.source);
      _resolveSize();
    }
  }

  void _clearStream() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _resolveSize() {
    _clearStream();
    final cached = SmartAssetImage.cachedSizeFor(widget.source);
    if (cached != null) {
      _naturalSize = cached;
      return;
    }
    final provider = SmartAssetImage.providerFor(widget.source);
    if (provider == null) return;
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        final size = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        );
        SmartAssetImage.rememberSize(widget.source, size);
        if (mounted && _naturalSize != size) {
          setState(() => _naturalSize = size);
        }
      },
      onError: (_, _) {},
    );
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  @override
  void dispose() {
    _clearStream();
    super.dispose();
  }

  Size _displaySize() {
    final s = _naturalSize;
    if (s == null || s.width <= 0 || s.height <= 0) {
      return const Size(212, 159);
    }
    if (s.width > s.height) {
      const double w = 236;
      final double h = (w * s.height / s.width).clamp(112.0, 200.0);
      return Size(w, h);
    }
    const double w = 200;
    final double h = (w * s.height / s.width).clamp(150.0, 267.0);
    return Size(w, h);
  }

  @override
  Widget build(BuildContext context) {
    final box = _displaySize();
    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        width: box.width,
        height: box.height,
        decoration: BoxDecoration(
          color: const Color(0xFF1B1F2A),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 28,
                  color: Colors.white24,
                ),
              ),
              SmartAssetImage(
                widget.source,
                width: box.width,
                height: box.height,
                fit: BoxFit.cover,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
