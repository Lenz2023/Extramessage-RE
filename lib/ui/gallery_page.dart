import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'widgets/smart_asset_image.dart';

class PhotoViewerItem {
  final String asset;
  final String title;

  const PhotoViewerItem({required this.asset, required this.title});
}

void openPhotoViewer(BuildContext context, String asset, String title) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PhotoViewerPage(asset: asset, title: title),
    ),
  );
}

void openPhotoGalleryViewer(
  BuildContext context, {
  required List<PhotoViewerItem> items,
  int initialIndex = 0,
}) {
  if (items.isEmpty) return;
  final safeIndex = initialIndex.clamp(0, items.length - 1);
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          PhotoViewerPage.gallery(items: items, initialIndex: safeIndex),
    ),
  );
}

class PhotoViewerPage extends StatefulWidget {
  final List<PhotoViewerItem> items;
  final int initialIndex;

  PhotoViewerPage({
    super.key,
    required String asset,
    required String title,
  }) : items = [PhotoViewerItem(asset: asset, title: title)],
       initialIndex = 0;

  const PhotoViewerPage.gallery({
    super.key,
    required this.items,
    this.initialIndex = 0,
  });

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  late final PageController _pageController;
  late int _currentIndex;
  bool _showChrome = true;
  bool _currentZoomed = false;
  final Map<int, int> _manualQuarterTurnsByIndex = {};
  final Map<int, int> _effectiveTurnsByIndex = {};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _rotateCurrent() {
    setState(() {
      final curTurns = _effectiveTurnsByIndex[_currentIndex] ?? 0;
      _manualQuarterTurnsByIndex[_currentIndex] = (curTurns + 1) % 4;
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.items.length;
    final current = widget.items[_currentIndex];
    final titleText = current.title.isEmpty ? '查看图片' : current.title;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _showChrome
          ? AppBar(
              backgroundColor: Colors.black.withValues(alpha: 0.48),
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (total > 1) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${_currentIndex + 1} / $total',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                IconButton(
                  tooltip: '旋转90°',
                  icon: const Icon(Icons.rotate_right_rounded),
                  onPressed: _rotateCurrent,
                ),
              ],
            )
          : null,
      body: PageView.builder(
        controller: _pageController,
        itemCount: total,
        physics: _currentZoomed
            ? const NeverScrollableScrollPhysics()
            : const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
        onPageChanged: (i) {
          setState(() {
            _currentIndex = i;
            _currentZoomed = false;
          });
        },
        itemBuilder: (context, index) {
          final item = widget.items[index];
          return _PhotoSlide(
            key: ValueKey('${index}_${item.asset}'),
            asset: item.asset,
            manualQuarterTurns: _manualQuarterTurnsByIndex[index],
            onEffectiveTurnsResolved: (turns) {
              _effectiveTurnsByIndex[index] = turns;
            },
            onTap: () => setState(() => _showChrome = !_showChrome),
            onZoomedChanged: (zoomed) {
              if (index == _currentIndex && zoomed != _currentZoomed) {
                setState(() => _currentZoomed = zoomed);
              }
            },
          );
        },
      ),
    );
  }
}

class _PhotoSlide extends StatefulWidget {
  final String asset;
  final int? manualQuarterTurns;
  final ValueChanged<int> onEffectiveTurnsResolved;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoomedChanged;

  const _PhotoSlide({
    super.key,
    required this.asset,
    required this.manualQuarterTurns,
    required this.onEffectiveTurnsResolved,
    required this.onTap,
    required this.onZoomedChanged,
  });

  @override
  State<_PhotoSlide> createState() => _PhotoSlideState();
}

class _PhotoSlideState extends State<_PhotoSlide> {
  final TransformationController _transformCtrl = TransformationController();
  Size? _naturalSize;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _isZoomed = false;

  @override
  void initState() {
    super.initState();
    _naturalSize = SmartAssetImage.cachedSizeFor(widget.asset);
    _transformCtrl.addListener(_handleTransform);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveSize();
  }

  @override
  void didUpdateWidget(covariant _PhotoSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset != widget.asset) {
      _naturalSize = SmartAssetImage.cachedSizeFor(widget.asset);
      _transformCtrl.value = Matrix4.identity();
      _resolveSize();
    }
  }

  void _handleTransform() {
    final zoomed = _transformCtrl.value.storage[0].abs() > 1.03;
    if (zoomed != _isZoomed) {
      _isZoomed = zoomed;
      widget.onZoomedChanged(zoomed);
    }
  }

  void _toggleDoubleTapZoom(Size viewport, Offset localPosition) {
    if (_isZoomed) {
      _transformCtrl.value = Matrix4.identity();
    } else {
      const double s = 2.4;
      final tx = viewport.width / 2 - localPosition.dx * s;
      final ty = viewport.height / 2 - localPosition.dy * s;
      final m = Matrix4.translationValues(tx, ty, 0)
        ..multiply(Matrix4.diagonal3Values(s, s, s));
      _transformCtrl.value = m;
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
    _transformCtrl.removeListener(_handleTransform);
    _transformCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isLandscapeImage =
        _naturalSize != null && _naturalSize!.width > _naturalSize!.height;
    final isPortraitScreen = screen.height > screen.width;
    final quarterTurns =
        widget.manualQuarterTurns ??
        ((isLandscapeImage && isPortraitScreen) ? 1 : 0);
    widget.onEffectiveTurnsResolved(quarterTurns);

    return LayoutBuilder(
      builder: (context, constraints) {
        Offset? doubleTapPos;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTapDown: (d) => doubleTapPos = d.localPosition,
          onDoubleTap: () => _toggleDoubleTapZoom(
            Size(constraints.maxWidth, constraints.maxHeight),
            doubleTapPos ??
                Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
          ),
          child: InteractiveViewer(
            transformationController: _transformCtrl,
            minScale: 1.0,
            maxScale: 4.5,
            panEnabled: _isZoomed,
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
          ),
        );
      },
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
                  onTap: () => openPhotoGalleryViewer(
                    context,
                    items: [
                      for (final g in unlockedItems)
                        PhotoViewerItem(
                          asset: g.asset,
                          title: isDev ? g.id : '影像记录',
                        ),
                    ],
                    initialIndex: index,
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
