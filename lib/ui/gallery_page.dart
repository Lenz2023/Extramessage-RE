import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'widgets/smart_asset_image.dart';

void openPhotoViewer(BuildContext context, String asset, String title) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PhotoViewerPage(asset: asset, title: title),
    ),
  );
}

class PhotoViewerPage extends StatefulWidget {
  final String asset;
  final String title;

  const PhotoViewerPage({
    super.key,
    required this.asset,
    required this.title,
  });

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  Size? _naturalSize;
  int? _manualQuarterTurns;
  bool _showChrome = true;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _naturalSize = SmartAssetImage.cachedSizeFor(widget.asset);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveSize();
  }

  @override
  void didUpdateWidget(covariant PhotoViewerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset != widget.asset) {
      _naturalSize = SmartAssetImage.cachedSizeFor(widget.asset);
      _manualQuarterTurns = null;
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
    final cached = SmartAssetImage.cachedSizeFor(widget.asset);
    if (cached != null) {
      _naturalSize = cached;
      return;
    }
    final provider = SmartAssetImage.providerFor(widget.asset);
    if (provider == null) return;
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        final size = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        );
        SmartAssetImage.rememberSize(widget.asset, size);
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

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isLandscapeImage =
        _naturalSize != null && _naturalSize!.width > _naturalSize!.height;
    final isPortraitScreen = screen.height > screen.width;
    final quarterTurns =
        _manualQuarterTurns ?? ((isLandscapeImage && isPortraitScreen) ? 1 : 0);

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _showChrome
          ? AppBar(
              backgroundColor: Colors.black.withValues(alpha: 0.45),
              elevation: 0,
              title: Text(widget.title.isEmpty ? '查看图片' : widget.title),
              actions: [
                IconButton(
                  tooltip: '旋转90°',
                  icon: const Icon(Icons.rotate_right_rounded),
                  onPressed: () {
                    setState(() {
                      _manualQuarterTurns = (quarterTurns + 1) % 4;
                    });
                  },
                ),
              ],
            )
          : null,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showChrome = !_showChrome),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.5,
              child: SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: RotatedBox(
                  quarterTurns: quarterTurns,
                  child: SmartAssetImage(
                    widget.asset,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class GalleryPage extends StatelessWidget {
  const GalleryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final unlocked = game.unlockedGallery;
    final isDev = game.settings.developerMode;
    final unlockedItems = game.gallery
        .where((item) => unlocked.contains(item.id))
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('聊天相册'),
      ),
      body: unlockedItems.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_library_outlined,
                        size: 44, color: AppTheme.textSecondary),
                    SizedBox(height: 12),
                    Text(
                      '暂未收到任何影像',
                      style: TextStyle(
                        fontSize: 15,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '通讯中收到的照片与动态影像将自动保存在这里',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.78,
              ),
              itemCount: unlockedItems.length,
              itemBuilder: (context, index) {
                final item = unlockedItems[index];
                return GestureDetector(
                  onTap: () => openPhotoViewer(
                    context,
                    item.asset,
                    isDev ? item.id : '影像记录',
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(item.asset, fit: BoxFit.cover),
                        if (isDev)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 4),
                              color: Colors.black.withValues(alpha: 0.6),
                              child: Text(
                                item.id,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
