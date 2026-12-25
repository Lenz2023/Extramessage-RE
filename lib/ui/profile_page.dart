import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'chapters_page.dart';
import 'dictionary_page.dart';
import 'gallery_page.dart';
import 'settings_page.dart';
import 'signal_archive_page.dart';

/// "Me / Profile" tab that naturally houses archives (Chapters,
/// Dictionary, Gallery) and Settings without breaking IM immersion.
class ProfilePage extends StatelessWidget {
  final VoidCallback onReturnToChat;

  const ProfilePage({super.key, required this.onReturnToChat});

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final activeCh = game.activeChapter;

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(
        title: const Text('我的'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.6),
          child: Divider(height: 0.6),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // User profile header card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF242834),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14)),
                    ),
                    child: const Icon(Icons.person_rounded,
                        size: 32, color: Colors.white70),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '通讯终端用户',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppTheme.onlineGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '当前连线：${activeCh?.fullTitle ?? '第一章'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '通讯档案与收藏',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.folder_special_outlined,
                      color: AppTheme.accentBlue),
                  title: const Text('通讯回忆'),
                  subtitle: Text(
                    game.completedChapters.isEmpty
                        ? '当前连线：${activeCh?.title ?? '第一章'}'
                        : '已留存 ${game.completedChapters.length} 段回忆',
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (ctx) => ChaptersPage(
                          onChapterSelected: () {
                            Navigator.of(ctx).pop();
                            onReturnToChat();
                          },
                        ),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bookmark_border_rounded,
                      color: AppTheme.accentCyan),
                  title: const Text('词典备忘'),
                  subtitle: Text(
                    game.unlockedDict.isEmpty
                        ? '暂未记录词条'
                        : '已记录 ${game.unlockedDict.length} 条',
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const DictionaryPage()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined,
                      color: Colors.amberAccent),
                  title: const Text('聊天相册'),
                  subtitle: Text(
                    game.unlockedGallery.isEmpty
                        ? '暂未收到影像'
                        : '已保存 ${game.unlockedGallery.length} 张',
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const GalleryPage()),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Badge(
                    isLabelVisible: game.hasUnreadSignalTraces,
                    backgroundColor: AppTheme.accentCyan,
                    smallSize: 7,
                    child: const Icon(Icons.hub_outlined,
                        color: Color(0xFF26A69A)),
                  ),
                  title: const Text('信号档案'),
                  subtitle: Text(
                    game.signalTraces.isEmpty
                        ? '暂未收录线索与跨章回响'
                        : (game.hasUnreadSignalTraces
                            ? '有新更新 · 已收录 ${game.signalTraces.length} 条信号记录'
                            : '已收录 ${game.signalTraces.length} 条信号记录'),
                    style: TextStyle(
                      fontSize: 12,
                      color: game.hasUnreadSignalTraces
                          ? AppTheme.accentCyan
                          : AppTheme.textSecondary,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textSecondary),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const SignalArchivePage()),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.settings_outlined,
                  color: AppTheme.textSecondary),
              title: const Text('通用与聊天设置'),
              trailing: const Icon(Icons.chevron_right_rounded,
                  color: AppTheme.textSecondary),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
