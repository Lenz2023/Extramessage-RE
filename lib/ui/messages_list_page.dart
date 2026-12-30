import 'widgets/player_avatar.dart';
import 'character_page.dart';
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
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';
  bool _searchFocused = false;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(() {
      if (mounted && _searchFocused != _searchFocus.hasFocus) {
        setState(() => _searchFocused = _searchFocus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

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

    final contactAvatarPath = _contactAvatar(game);
    final allItems = <_MessageListItem>[
      _MessageListItem(
        title: game.activeContactName,
        subtitle: _lastPreviewText(game),
        subtitleHighlight: game.isTyping || game.pendingChoice != null,
        time: lastTime,
        unreadCount: game.unreadChatCount,
        avatarWidget: GestureDetector(
          onTap: () => openCharacter(
            context,
            game.activeContactName,
            contactAvatarPath,
            () => _openLiveChat(context),
          ),
          child: ClipOval(
            child: SmartAssetImage(
              contactAvatarPath,
              width: 50,
              height: 50,
              fit: BoxFit.cover,
            ),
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
        avatarWidget: const _QqServiceCircle(
          color: Color(0xFF2989FF),
          icon: Icons.forum_rounded,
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
        avatarWidget: const _QqServiceCircle(
          color: Color(0xFF18A88C),
          icon: Icons.menu_book_rounded,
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
        avatarWidget: const _QqServiceCircle(
          color: Color(0xFFF5A623),
          icon: Icons.photo_library_rounded,
        ),
        onTap: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const GalleryPage()));
        },
      ),
    ];

    final q = _query.trim().toLowerCase();
    final items = q.isEmpty
        ? allItems
        : allItems
              .where(
                (it) =>
                    it.title.toLowerCase().contains(q) ||
                    it.subtitle.toLowerCase().contains(q),
              )
              .toList(growable: false);

    final hasBg = game.isOriginalThemeUnlocked;
    final headerName = (game.playerName != null && game.playerName!.trim().isNotEmpty)
        ? game.playerName!.trim()
        : '异次元终端';
    final onlineCount = (game.isSignalLocked || game.isWaiting) ? 0 : 1;
    final showCenteredHint = !_searchFocused && _query.isEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      body: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 600),
                opacity: hasBg ? 1.0 : 0.0,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset('assets/images/菜单背景.webp', fit: BoxFit.cover),
                    // Pure black across the top QQ header & chat rows, fading
                    // smoothly into the library corridor below.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.0, 0.44, 0.70, 1.0],
                          colors: [
                            Color(0xF5000000),
                            Color(0xDC000000),
                            Color(0x52000000),
                            Color(0x9E000000),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // QQ-style Top Header: Avatar + Nickname + "在线 - WiFi | [mini avatar] 1人在线" + bare "+"
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 10),
                  child: Row(
                    children: [
                      const PlayerAvatar(42),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 3.5),
                            Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: game.isSignalLocked
                                        ? AppTheme.dangerRed
                                        : const Color(0xFF4ADE80),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  game.isSignalLocked
                                      ? 'NO SIGNAL'
                                      : '在线 - WiFi',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: game.isSignalLocked
                                        ? AppTheme.dangerRed
                                        : const Color(0xFFB4B7C0),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  width: 0.7,
                                  height: 10,
                                  color: Colors.white.withValues(alpha: 0.24),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ClipOval(
                                        child: SmartAssetImage(
                                          contactAvatarPath,
                                          width: 13,
                                          height: 13,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '$onlineCount人在线',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: Color(0xFFD1D4DC),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SignalBarsIcon(
                                  bars: game.signalBars,
                                  height: 10,
                                  interference: game.signalInterference,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(
                          Icons.add_rounded,
                          size: 29,
                          color: Colors.white,
                        ),
                        color: const Color(0xFF1E1F24),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        onSelected: (v) {
                          if (v == 'settings') {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SettingsPage(),
                              ),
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
                            child: Row(
                              children: [
                                Icon(
                                  Icons.folder_special_outlined,
                                  size: 18,
                                  color: Color(0xFFE5E7EB),
                                ),
                                SizedBox(width: 10),
                                Text('通讯档案（章节）'),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'settings',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.settings_outlined,
                                  size: 18,
                                  color: Color(0xFFE5E7EB),
                                ),
                                SizedBox(width: 10),
                                Text('聊天设置'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // QQ-style centered Search Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B1C20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (showCenteredHint)
                          const IgnorePointer(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.search_rounded,
                                  size: 18,
                                  color: Color(0xFF7A7D85),
                                ),
                                SizedBox(width: 5),
                                Text(
                                  '搜索',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    color: Color(0xFF7A7D85),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        TextField(
                          controller: _searchCtrl,
                          focusNode: _searchFocus,
                          onChanged: (v) => setState(() => _query = v),
                          textAlignVertical: TextAlignVertical.center,
                          style: const TextStyle(
                            fontSize: 14.5,
                            color: Colors.white,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            prefixIcon: showCenteredHint
                                ? null
                                : const Icon(
                                    Icons.search_rounded,
                                    size: 18,
                                    color: Color(0xFF7A7D85),
                                  ),
                            suffixIcon: _query.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: Color(0xFF7A7D85),
                                    ),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _query = '');
                                    },
                                  )
                                : null,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: showCenteredHint ? 14 : 4,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // QQ-style compact status strip ("已连线 · 章节名 >")
                if (_query.isEmpty)
                  InkWell(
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
                    splashColor: Colors.white.withValues(alpha: 0.04),
                    highlightColor: Colors.white.withValues(alpha: 0.04),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(22, 11, 16, 11),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Color(0x12FFFFFF),
                            width: 0.5,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            game.isSignalLocked
                                ? Icons.signal_wifi_off_rounded
                                : Icons.sensors_rounded,
                            size: 19,
                            color: game.isSignalLocked
                                ? AppTheme.dangerRed
                                : const Color(0xFF8C8F98),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              game.isSignalLocked
                                  ? '跨次元信道已封锁'
                                  : '已连线  ${game.activeChapter?.fullTitle ?? '第一章'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: game.isSignalLocked
                                    ? AppTheme.dangerRed
                                    : const Color(0xFF8C8F98),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 19,
                            color: Color(0xFF63666F),
                          ),
                        ],
                      ),
                    ),
                  ),
                // Full-width flat QQ conversation rows (no card boxes or row chevrons)
                Expanded(
                  child: items.isEmpty
                      ? const Center(
                          child: Text(
                            '未找到相关会话',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Color(0xFF7A7D85),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(top: 2, bottom: 16),
                          itemCount: items.length,
                          itemBuilder: (context, index) => _QqConversationRow(
                            item: items[index],
                            signalBars: game.signalBars,
                          ),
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

class _QqServiceCircle extends StatelessWidget {
  final Color color;
  final IconData icon;

  const _QqServiceCircle({required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(icon, color: Colors.white, size: 25),
    );
  }
}

class _QqConversationRow extends StatelessWidget {
  final _MessageListItem item;
  final int signalBars;

  const _QqConversationRow({required this.item, required this.signalBars});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: item.onTap,
      splashColor: Colors.white.withValues(alpha: 0.05),
      highlightColor: Colors.white.withValues(alpha: 0.04),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11.5),
        child: Row(
          children: [
            item.avatarWidget,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: GlitchableText(
                          item.title,
                          signalBars: signalBars,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w400,
                            color: Color(0xFFF3F4F6),
                          ),
                        ),
                      ),
                      if (item.time.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          item.time,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF6B6E76),
                          ),
                        ),
                      ],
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
                            fontSize: 13.5,
                            color: item.subtitleHighlight
                                ? const Color(0xFF4B9BFF)
                                : const Color(0xFF7D8088),
                          ),
                        ),
                      ),
                      if (item.unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 1.5,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppTheme.dangerRed,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            item.unreadCount > 99
                                ? '99+'
                                : '${item.unreadCount}',
                            style: const TextStyle(
                              fontSize: 10.5,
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
