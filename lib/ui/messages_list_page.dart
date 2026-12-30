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
  String _query = '';

  @override
  void dispose() {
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

    final contactItem = _MessageListItem(
      title: game.activeContactName,
      subtitle: _lastPreviewText(game),
      subtitleHighlight: game.isTyping || game.pendingChoice != null,
      time: lastTime,
      unreadCount: game.unreadChatCount,
      isPrimaryContact: true,
      avatarWidget: GestureDetector(
        onTap: () => openCharacter(
          context,
          game.activeContactName,
          _contactAvatar(game),
          () => _openLiveChat(context),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: game.isSignalLocked
                      ? AppTheme.dangerRed.withValues(alpha: 0.65)
                      : Colors.white.withValues(alpha: 0.22),
                  width: 1.2,
                ),
              ),
              child: ClipOval(
                child: SmartAssetImage(
                  _contactAvatar(game),
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: game.isSignalLocked
                      ? AppTheme.dangerRed
                      : (game.isWaiting
                            ? const Color(0xFF6B7280)
                            : AppTheme.onlineGreen),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF141519),
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      onTap: () => _openLiveChat(context),
    );

    final utilityItems = <_MessageListItem>[
      _MessageListItem(
        title: '通讯回忆',
        subtitle: game.completedChapters.isEmpty
            ? '当前连线：${game.activeChapter?.fullTitle ?? '第一章'}'
            : '当前连线：${game.activeChapter?.fullTitle ?? '第一章'} · ${game.completedChapters.length} 段回忆',
        time: '',
        avatarWidget: const _SquircleIconBadge(
          icon: Icons.forum_rounded,
          accent: Color(0xFF3B82F6),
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
        avatarWidget: const _SquircleIconBadge(
          icon: Icons.menu_book_rounded,
          accent: Color(0xFF10B981),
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
        avatarWidget: const _SquircleIconBadge(
          icon: Icons.photo_library_rounded,
          accent: Color(0xFFF59E0B),
        ),
        onTap: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const GalleryPage()));
        },
      ),
    ];

    final allItems = <_MessageListItem>[contactItem, ...utilityItems];
    final q = _query.trim().toLowerCase();
    final filteredItems = q.isEmpty
        ? null
        : allItems
              .where(
                (it) =>
                    it.title.toLowerCase().contains(q) ||
                    it.subtitle.toLowerCase().contains(q),
              )
              .toList(growable: false);

    final hasBg = game.isOriginalThemeUnlocked;
    final cardColor = hasBg
        ? const Color(0xCC14151A)
        : const Color(0xFF18181A);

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
                    // Top-heavier scrim keeps header & cards crisp while letting
                    // Miko's corridor silhouette shine cleanly below.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.0, 0.36, 0.68, 1.0],
                          colors: [
                            Color(0xDA000000),
                            Color(0xA6000000),
                            Color(0x42000000),
                            Color(0x99000000),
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
                // Top Header: Avatar + Name + Signal Pill + "+"
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                  child: Row(
                    children: [
                      const PlayerAvatar(40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '异次元终端',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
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
                                const SizedBox(width: 5),
                                Text(
                                  game.isSignalLocked
                                      ? 'NO SIGNAL'
                                      : '在线 - WiFi',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: game.isSignalLocked
                                        ? AppTheme.dangerRed
                                        : const Color(0xFFB4B8C2),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                SignalBarsIcon(
                                  bars: game.signalBars,
                                  height: 11,
                                  interference: game.signalInterference,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: hasBg
                              ? const Color(0xB31C1C22)
                              : const Color(0xFF1C1C1F),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                            width: 0.6,
                          ),
                        ),
                        child: PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.add_rounded,
                            size: 22,
                            color: AppTheme.textPrimary,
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
                      ),
                    ],
                  ),
                ),
                // Rounded Search Pill (aligned with SettingsPage)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: hasBg
                          ? const Color(0xCC1B1C22)
                          : const Color(0xFF1C1C1F),
                      borderRadius: BorderRadius.circular(19),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.07),
                        width: 0.6,
                      ),
                    ),
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _query = v),
                      textAlignVertical: TextAlignVertical.center,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜索会话或档案',
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF848790),
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: Color(0xFF848790),
                        ),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: Color(0xFF848790),
                                ),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.only(right: 12),
                      ),
                    ),
                  ),
                ),
                // Grouped translucent conversation cards
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    children: [
                      if (filteredItems != null) ...[
                        if (filteredItems.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            decoration: BoxDecoration(
                              color: cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.07),
                                width: 0.6,
                              ),
                            ),
                            child: const Center(
                              child: Text(
                                '未找到相关会话或档案',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: Color(0xFF848790),
                                ),
                              ),
                            ),
                          )
                        else
                          _FrostedListCard(
                            color: cardColor,
                            children: [
                              for (int i = 0; i < filteredItems.length; i++) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 0.5,
                                    thickness: 0.5,
                                    indent: 72,
                                    endIndent: 16,
                                    color: Color(0x16FFFFFF),
                                  ),
                                _ConversationRow(
                                  item: filteredItems[i],
                                  signalBars: game.signalBars,
                                ),
                              ],
                            ],
                          ),
                      ] else ...[
                        // Pinned primary live contact card
                        _FrostedListCard(
                          color: hasBg
                              ? const Color(0xD8151821)
                              : const Color(0xFF18181A),
                          borderColor:
                              (game.isTyping || game.pendingChoice != null)
                              ? AppTheme.accentBlue.withValues(alpha: 0.28)
                              : Colors.white.withValues(alpha: 0.09),
                          children: [
                            _ConversationRow(
                              item: contactItem,
                              signalBars: game.signalBars,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Grouped utility entries card
                        _FrostedListCard(
                          color: cardColor,
                          children: [
                            for (int i = 0; i < utilityItems.length; i++) ...[
                              if (i > 0)
                                const Divider(
                                  height: 0.5,
                                  thickness: 0.5,
                                  indent: 70,
                                  endIndent: 16,
                                  color: Color(0x14FFFFFF),
                                ),
                              _ConversationRow(
                                item: utilityItems[i],
                                signalBars: game.signalBars,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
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

class _FrostedListCard extends StatelessWidget {
  final Color color;
  final Color? borderColor;
  final List<Widget> children;

  const _FrostedListCard({
    required this.color,
    this.borderColor,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor ?? Colors.white.withValues(alpha: 0.07),
          width: 0.6,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}

class _SquircleIconBadge extends StatelessWidget {
  final IconData icon;
  final Color accent;

  const _SquircleIconBadge({required this.icon, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accent.withValues(alpha: 0.28), width: 0.7),
      ),
      child: Icon(icon, color: accent, size: 22),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  final _MessageListItem item;
  final int signalBars;

  const _ConversationRow({required this.item, required this.signalBars});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: item.onTap,
      splashColor: Colors.white.withValues(alpha: 0.05),
      highlightColor: Colors.white.withValues(alpha: 0.04),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: item.isPrimaryContact ? 13 : 11,
        ),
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
                          signalBars: signalBars,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: item.isPrimaryContact ? 16.5 : 15.5,
                            fontWeight: item.isPrimaryContact
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (item.time.isNotEmpty)
                        Text(
                          item.time,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF8C909A),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3.5),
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
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF9CA1AC),
                            fontWeight: item.subtitleHighlight
                                ? FontWeight.w500
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (item.unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.dangerRed,
                            borderRadius: BorderRadius.circular(10),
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
                      ] else if (!item.isPrimaryContact) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: Color(0xFF63666F),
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
  final bool isPrimaryContact;
  final Widget avatarWidget;
  final VoidCallback onTap;

  const _MessageListItem({
    required this.title,
    required this.subtitle,
    this.subtitleHighlight = false,
    required this.time,
    this.unreadCount = 0,
    this.isPrimaryContact = false,
    required this.avatarWidget,
    required this.onTap,
  });
}
