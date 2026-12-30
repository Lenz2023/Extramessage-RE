import 'dart:convert';
import 'dart:ui' as ui;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../state/game_controller.dart';
import '../../theme/app_theme.dart';
import 'smart_asset_image.dart';

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar(this.size, {super.key});
  final double size;

  Future<void> _edit(BuildContext context) async {
    final game = context.read<GameController>();
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择头像'),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
            if (game.playerAvatar != null)
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('恢复默认头像'),
                onTap: () => Navigator.pop(ctx, 'reset'),
              ),
            ListTile(
              title: const Center(child: Text('取消')),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    try {
      if (action == 'reset') {
        await game.setPlayerAvatar(null);
        return;
      }
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (file == null || !context.mounted) return;
      final codec = await ui.instantiateImageCodec(
        await file.readAsBytes(),
        targetWidth: 1280,
        allowUpscaling: false,
      );
      final ui.Image image;
      try {
        image = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (!context.mounted) {
        image.dispose();
        return;
      }
      final route = MaterialPageRoute<Rect>(builder: (_) => AvatarCrop(image));
      final crop = await Navigator.push<Rect>(context, route);
      await route.completed;
      if (crop == null || !context.mounted) {
        image.dispose();
        return;
      }
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        image,
        crop,
        const Rect.fromLTWH(0, 0, 320, 320),
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final result = await picture.toImage(320, 320);
      picture.dispose();
      image.dispose();
      final bytes = await result.toByteData(format: ui.ImageByteFormat.png);
      result.dispose();
      if (bytes == null) throw const FormatException();
      if (!context.mounted) return;
      final data = bytes.buffer.asUint8List();
      if (context.mounted) {
        await game.setPlayerAvatar(
          'data:image/png;base64,${base64Encode(data)}',
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法设置头像，请换一张图片重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final src = context.select<GameController, String?>((g) => g.playerAvatar);
    return Semantics(
      button: true,
      label: '更换玩家头像',
      child: GestureDetector(
        onTap: () => _edit(context),
        child: Stack(
          children: [
            SizedBox(
              width: size,
              height: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipOval(
                    child: ColoredBox(
                      color: const Color(0xff242834),
                      child: src == null
                          ? Center(
                              child: Icon(
                                Icons.person_rounded,
                                size: size * .56,
                                color: Colors.white70,
                              ),
                            )
                          : SmartAssetImage(
                              src,
                              width: size,
                              height: size,
                              fit: BoxFit.cover,
                            ),
                    ),
                  ),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .14),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (size > 50)
              const Positioned(
                right: 0,
                bottom: 0,
                child: CircleAvatar(
                  radius: 10,
                  backgroundColor: AppTheme.bubbleRight,
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class AvatarCrop extends StatefulWidget {
  final ui.Image image;
  const AvatarCrop(this.image, {super.key});
  @override
  State<AvatarCrop> createState() => _AvatarCropState();
}

class _AvatarCropState extends State<AvatarCrop> {
  double zoom = 1, start = 1;
  Offset center = const Offset(.5, .5), anchor = Offset.zero;
  double get w => widget.image.width.toDouble();
  double get h => widget.image.height.toDouble();
  double get side => w < h ? w : h;
  Rect get crop => Rect.fromCenter(
    center: Offset(center.dx * w, center.dy * h),
    width: side / zoom,
    height: side / zoom,
  );
  void update(double scale, Offset src, Offset shift) {
    setState(() {
      zoom = scale.clamp(1.0, 6.0);
      final length = side / zoom;
      final half = length / 2;
      final next = src - shift * length;
      center = Offset(
        next.dx.clamp(half, w - half) / w,
        next.dy.clamp(half, h - half) / h,
      );
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTheme.bgDark,
    appBar: AppBar(
      title: const Text('调整头像'),
      actions: [
        TextButton(
          onPressed: () => update(1, Offset(w / 2, h / 2), Offset.zero),
          child: const Text('重置'),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: LayoutBuilder(
                    builder: (ctx, box) {
                      final size = box.maxWidth;
                      Offset relative(Offset p) =>
                          p / size - const Offset(.5, .5);
                      final scale = size / crop.width;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: (e) {
                          start = zoom;
                          anchor =
                              crop.center +
                              relative(e.localFocalPoint) * crop.width;
                        },
                        onScaleUpdate: (e) => update(
                          start * e.scale,
                          anchor,
                          relative(e.localFocalPoint),
                        ),
                        child: Container(
                          foregroundDecoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white70),
                          ),
                          child: ClipOval(
                            child: Stack(
                              children: [
                                Positioned(
                                  left: -crop.left * scale,
                                  top: -crop.top * scale,
                                  width: w * scale,
                                  height: h * scale,
                                  child: RawImage(
                                    image: widget.image,
                                    fit: BoxFit.fill,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const Text(
            '拖动调整位置，双指缩放',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                const Icon(Icons.remove),
                Expanded(
                  child: Slider(
                    min: 1,
                    max: 6,
                    value: zoom,
                    onChanged: (v) => update(v, crop.center, Offset.zero),
                  ),
                ),
                const Icon(Icons.add),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: AppTheme.bubbleRight,
              ),
              onPressed: () => Navigator.pop(context, crop),
              child: const Text('保存头像'),
            ),
          ),
        ],
      ),
    ),
  );
}
