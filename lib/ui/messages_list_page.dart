import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/chat_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'chapters_page.dart';
import 'chat_page.dart';
import 'dictionary_page.dart';
import 'gallery_page.dart';
import 'settings_page.dart';
import 'widgets/signal_widgets.dart';
import 'widgets/smart_asset_image.dart';

/// OLED dark IM message list home screen.
/// Tapping the live story contact pushes the full ChatPage.
class MessagesListPage extends StatefulWidget {
  final VoidCallback onOpenMoments;

  const MessagesListPage({super.key, required this.onOpenMoments});

  @override
  State<MessagesListPage> createState() => _MessagesListPageState();
}

class _MessagesListPageState extends State<MessagesListPage> {
  String _query = '';

  String _formatClock(int timestampMs) {
    if (timestampMs <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _contactAvatar(GameController game) {
    final name = game.activeContactName;
    final custom = game.findCustomCharacter(name);
    if (custom != null) {
      return game.resolveImageSource(custom.avatarSource);
    }
    if (name == '未知用户') return 'assets/icon/未知用户.webp';
    if (name == 'Lily') return 'assets/icon/Lily.webp';
    if (name == 'Iris') return 'assets/icon/头像6.webp';
    final idx = game.effectiveMikoAvatarIndex.clamp(1, 8);
    return 'assets/icon/头像$idx.webp';
  }

  String _lastPreviewText(GameController game) {
    if (game.isSignalLocked) return '[ERR 0x00] NO SIGNAL';
    if (game.reachedBe) return '[ERR 0x04] 连接中断';
    if (game.isTyping) return '[对方正在输入...]';
    if (game.pendingChoice != null) return '[等待你回复]';
    if (game.isWaiting) {
      return (game.settings.developerMode && game.settings.showWaitEta)
          ? '[对方已下线] ${game.waitLabel}'
          : '[对方已离线]';
    }
    if (game.messages.isEmpty) return '点击开始通讯';
    final last = game.messages.last;
    switch (last.kind) {
      case ChatMessageKind.image:
        return '[图片]';
      case ChatMessageKind.voice:
        return '[语音] ${last.text}';
      default:
        return last.text;
    }
  }

  void _openLiveChat(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => ChatPage(
          onOpenMoments: () {
            Navigator.of(ctx).pop();
            widget.onOpenMoments();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final lastTime = game.messages.isNotEmpty
        ? _formatClock(game.messages.last.timestampMs)
        : '';

    final allItems = <_MessageListItem>[
      _MessageListItem(
        title: game.activeContactName,
        subtitle: _lastPreviewText(game),
        subtitleHighlight: game.isTyping || game.pendingChoice != null,
        time: lastTime,
        unreadCount: game.unreadChatCount,
        avatarWidget: ClipOval(
          child: SmartAssetImage(
            _contactAvatar(game),
            width: 50,
            height: 50,
            fit: BoxFit.cover,
          ),
        ),
        onTap: () => _openLiveChat(context),
      ),
      _MessageListItem(
        title: '通讯回忆',
        subtitle: game.completedChapters.isEmpty
            ? '当前连线：${game.activeChapter?.fullTitle ?? '第一章'}'
            : '当前连线：${game.activeChapter?.fullTitle ?? '第一章'} · ${game.completedChapters.length} 段回忆',
        time: '',
        avatarWidget: const CircleAvatar(
          radius: 25,
          backgroundColor: Color(0xFF1D74F5),
          child: Icon(Icons.forum_rounded, color: Colors.white, size: 24),
        ),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (ctx) => ChaptersPage(
                onChapterSelected: () {
                  Navigator.of(ctx).pop();
                  _openLiveChat(context);
                },
              ),
            ),
          );
        },
      ),
      _MessageListItem(
        title: '词典备忘',
        subtitle: game.unlockedDict.isEmpty
            ? '对话中出现蓝色词条时自动记录'
            : '已记录 ${game.unlockedDict.length} 条 · 最近：${game.unlockedDict.last}',
        time: '',
        avatarWidget: const CircleAvatar(
          radius: 25,
          backgroundColor: Color(0xFF129982),
          child: Icon(Icons.menu_book_rounded, color: Colors.white, size: 23),
        ),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const DictionaryPage()),
          );
        },
      ),
      _MessageListItem(
        title: '我的相册',
        subtitle: game.unlockedGallery.isEmpty
            ? '暂未收到影像'
            : '已保存 ${game.unlockedGallery.length} 张影像',
        time: '',
        avatarWidget: const CircleAvatar(
          radius: 25,
          backgroundColor: Color(0xFFE59B24),
          child: Icon(Icons.photo_library_rounded,
              color: Colors.white, size: 23),
        ),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const GalleryPage()),
          );
        },
      ),
    ];

    final q = _query.trim().toLowerCase();
    final items = q.isEmpty
        ? allItems
        : allItems
            .where((it) =>
                it.title.toLowerCase().contains(q) ||
                it.subtitle.toLowerCase().contains(q))
            .toList(growable: false);

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 600),
                opacity: game.isOriginalThemeUnlocked ? 1.0 : 0.0,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/菜单背景.webp',
                      fit: BoxFit.cover,
                    ),
                    ColoredBox(
                      color: Colors.black.withValues(alpha: 0.56),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
          children: [
            // Top Header: Avatar + Name + "在线 - WiFi" + "+"
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF242834),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14)),
                    ),
                    child: const Icon(Icons.person_rounded,
                        size: 22, color: Colors.white70),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '异次元终端',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: game.isSignalLocked
                                    ? AppTheme.dangerRed
                                    : AppTheme.onlineGreen,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              game.isSignalLocked ? 'NO SIGNAL' : '在线 - WiFi',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: game.isSignalLocked
                                    ? AppTheme.dangerRed
                                    : AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 7),
                            SignalBarsIcon(bars: game.signalBars, height: 11,
                              interference: game.signalInterference),
                          ],
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.add_rounded,
                        size: 28, color: AppTheme.textPrimary),
                    color: AppTheme.surfaceElevated,
                    onSelected: (v) {
                      if (v == 'settings') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const SettingsPage()),
                        );
                      } else if (v == 'chapters') {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (ctx) => ChaptersPage(
                              onChapterSelected: () {
                                Navigator.of(ctx).pop();
                                _openLiveChat(context);
                              },
                            ),
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'chapters',
                        child: Text('通讯档案（章节）'),
                      ),
                      PopupMenuItem(
                        value: 'settings',
                        child: Text('聊天设置'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Search Pill
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
              child: SizedBox(
                height: 36,
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  textAlignVertical: TextAlignVertical.center,
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: '搜索',
                    hintStyle: const TextStyle(
                      fontSize: 13.5,
                      color: AppTheme.textSecondary,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: AppTheme.textSecondary,
                    ),
                    filled: true,
                    fillColor: AppTheme.surfaceDark,
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            // Conversation rows
            Expanded(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return InkWell(
                    onTap: item.onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
                      child: Row(
                        children: [
                          item.avatarWidget,
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: GlitchableText(
                                        item.title,
                                        signalBars: game.signalBars,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (item.time.isNotEmpty)
                                      Text(
                                        item.time,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: item.subtitleHighlight
                                              ? AppTheme.accentBlue
                                              : AppTheme.textSecondary,
                                        ),
                                      ),
                                    ),
                                    if (item.unreadCount > 0) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.dangerRed,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          item.unreadCount > 99
                                              ? '99+'
                                              : '${item.unreadCount}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }
}

class _MessageListItem {
  final String title;
  final String subtitle;
  final bool subtitleHighlight;
  final String time;
  final int unreadCount;
  final Widget avatarWidget;
  final VoidCallback onTap;

  const _MessageListItem({
    required this.title,
    required this.subtitle,
    this.subtitleHighlight = false,
    required this.time,
    this.unreadCount = 0,
    required this.avatarWidget,
    required this.onTap,
  });
}
