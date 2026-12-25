import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'widgets/smart_asset_image.dart';

void openPhotoViewer(BuildContext context, String asset, String title) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: Text(title.isEmpty ? '查看图片' : title),
        ),
        body: Center(
          child: InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: SmartAssetImage(asset, fit: BoxFit.contain),
          ),
        ),
      ),
    ),
  );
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
