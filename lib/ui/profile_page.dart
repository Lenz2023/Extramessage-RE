import 'widgets/player_avatar.dart';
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

  final VoidCallback? onDiagnostics;
  const ProfilePage({
    super.key,
    this.onDiagnostics,
    required this.onReturnToChat,
  });

  Future<void> _rename(BuildContext context, GameController game) async {
    var value = game.playerName ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('修改昵称'),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            maxLength: 20,
            decoration: const InputDecoration(hintText: '输入你的昵称'),
            onChanged: (s) => refresh(() => value = s),
            onFieldSubmitted: (s) {
              if (s.trim().isNotEmpty) Navigator.pop(ctx, s.trim());
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: value.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, value.trim()),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (result != null && context.mounted) {
      await game.setPlayerName(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final activeCh = game.activeChapter;

    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: const Color(0xFF000000),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          '我的',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
        children: [
          // User profile hero card
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF18181A),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.06),
                width: 0.6,
              ),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                  child: Row(
                    children: [
                      const PlayerAvatar(58),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () => _rename(context, game),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 3,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        game.playerName ?? '设置昵称',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 18.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    const Icon(
                                      Icons.edit_outlined,
                                      size: 15,
                                      color: Color(0xFF848790),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6.5,
                                    height: 6.5,
                                    decoration: BoxDecoration(
                                      color: game.isSignalLocked
                                          ? AppTheme.dangerRed
                                          : AppTheme.onlineGreen,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '当前连线：${activeCh?.fullTitle ?? '第一章'}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF9EA2AE),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(
                  height: 0.5,
                  thickness: 0.5,
                  indent: 16,
                  endIndent: 16,
                  color: Color(0x14FFFFFF),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      _ProfileStatCell(
                        label: '通讯回忆',
                        value: '${game.completedChapters.length}',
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
                      const _VerticalHairline(),
                      _ProfileStatCell(
                        label: '词典词条',
                        value: '${game.unlockedDict.length}',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DictionaryPage(),
                            ),
                          );
                        },
                      ),
                      const _VerticalHairline(),
                      _ProfileStatCell(
                        label: '相册影像',
                        value: '${game.unlockedGallery.length}',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const GalleryPage(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Padding(
            padding: EdgeInsets.fromLTRB(12, 20, 12, 8),
            child: Text(
              '通讯档案与收藏',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF7D8088),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          _ProfileGroupCard(
            children: [
              _ProfileRow(
                icon: Icons.folder_special_outlined,
                title: '通讯回忆',
                trailingText: game.completedChapters.isEmpty
                    ? (activeCh?.title ?? '第一章')
                    : '${game.completedChapters.length} 段回忆',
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
              const _ProfileInsetDivider(),
              _ProfileRow(
                icon: Icons.bookmark_border_rounded,
                title: '词典备忘',
                trailingText: game.unlockedDict.isEmpty
                    ? '未记录'
                    : '${game.unlockedDict.length} 条',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DictionaryPage(),
                    ),
                  );
                },
              ),
              const _ProfileInsetDivider(),
              _ProfileRow(
                icon: Icons.photo_library_outlined,
                title: '聊天相册',
                trailingText: game.unlockedGallery.isEmpty
                    ? '未收到'
                    : '${game.unlockedGallery.length} 张',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const GalleryPage(),
                    ),
                  );
                },
              ),
              const _ProfileInsetDivider(),
              _ProfileRow(
                icon: Icons.hub_outlined,
                title: '信号档案',
                trailingText: game.signalTraces.isEmpty
                    ? '暂未收录'
                    : (game.hasUnreadSignalTraces
                          ? '有新更新 · ${game.signalTraces.length} 条'
                          : '${game.signalTraces.length} 条记录'),
                trailingColor: game.hasUnreadSignalTraces
                    ? AppTheme.accentCyan
                    : null,
                showBadgeDot: game.hasUnreadSignalTraces,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SignalArchivePage(),
                    ),
                  );
                },
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.fromLTRB(12, 20, 12, 8),
            child: Text(
              '系统与支持',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF7D8088),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          _ProfileGroupCard(
            children: [
              if (onDiagnostics != null) ...[
                _ProfileRow(
                  icon: Icons.bug_report_outlined,
                  iconColor: const Color(0xFFF59E0B),
                  title: '诊断日志',
                  trailingText: '导出排查',
                  onTap: onDiagnostics!,
                ),
                const _ProfileInsetDivider(),
              ],
              _ProfileRow(
                icon: Icons.settings_outlined,
                title: '通用与聊天设置',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsPage(),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileGroupCard extends StatelessWidget {
  final List<Widget> children;

  const _ProfileGroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF18181A),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}

class _ProfileInsetDivider extends StatelessWidget {
  const _ProfileInsetDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(
      height: 0.5,
      thickness: 0.5,
      indent: 52,
      endIndent: 16,
      color: Color(0x12FFFFFF),
    );
  }
}

class _VerticalHairline extends StatelessWidget {
  const _VerticalHairline();

  @override
  Widget build(BuildContext context) {
    return Container(width: 0.5, height: 24, color: const Color(0x16FFFFFF));
  }
}

class _ProfileStatCell extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _ProfileStatCell({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF7D8088)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? trailingText;
  final Color? trailingColor;
  final bool showBadgeDot;
  final VoidCallback onTap;

  const _ProfileRow({
    required this.icon,
    this.iconColor,
    required this.title,
    this.trailingText,
    this.trailingColor,
    this.showBadgeDot = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: Colors.white.withValues(alpha: 0.04),
      highlightColor: Colors.white.withValues(alpha: 0.04),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14.5),
        child: Row(
          children: [
            Badge(
              isLabelVisible: showBadgeDot,
              backgroundColor: AppTheme.accentCyan,
              smallSize: 7,
              child: Icon(
                icon,
                size: 21,
                color: iconColor ?? const Color(0xFFE5E7EB),
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            if (trailingText != null && trailingText!.isNotEmpty) ...[
              Text(
                trailingText!,
                style: TextStyle(
                  fontSize: 13.5,
                  color: trailingColor ?? const Color(0xFF7D8088),
                ),
              ),
              const SizedBox(width: 4),
            ],
            const Icon(
              Icons.chevron_right_rounded,
              size: 19,
              color: Color(0xFF63666F),
            ),
          ],
        ),
      ),
    );
  }
}
