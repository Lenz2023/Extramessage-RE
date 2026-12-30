import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/chat_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'widgets/smart_asset_image.dart';
import 'gallery_page.dart';

class MomentsPage extends StatelessWidget {
  final String? speaker, avatar;
  final String displayName;
  const MomentsPage({
    super.key,
    this.speaker,
    this.avatar,
    this.displayName = 'Miko',
  });

  static const _quickReplies = [
    '拍得很好看！注意安全哦',
    '哈哈，这也太可爱了吧',
    '现在情况怎么样了？',
    '等有空一起去吃好吃的！',
  ];

  static String _formatMomentMeta(MomentPost m) {
    final chapterLabel = switch (m.chapterId) {
      'chapter_01' => '第一章',
      'chapter_02' => '第二章',
      'chapter_03' => '第三章',
      'chapter_04' => '第四章',
      'chapter_05' => '第五章',
      'chapter_06' => '第六章',
      'extra_01' => '番外一',
      'extra_02' => '番外二',
      'holiday' => '节日特别动态',
      _ => m.chapterId.isEmpty ? '好友动态' : m.chapterId,
    };
    if (m.timestampMs > 0) {
      final dt = DateTime.fromMillisecondsSinceEpoch(m.timestampMs);
      final clock =
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      return '$chapterLabel · $clock';
    }
    return chapterLabel;
  }

  void _openCommentSheet(
    BuildContext context,
    GameController game,
    MomentPost post,
  ) {
    final controller = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF18181A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            10,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                '回复 $displayName 的动态',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _quickReplies
                    .map(
                      (q) => ActionChip(
                        backgroundColor: const Color(0xFF232429),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        label: Text(
                          q,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFFDDE1EA),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          game.addMomentComment(post.id, q);
                        },
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      autofocus: false,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: '写一条评论...',
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF7D8088),
                        ),
                        filled: true,
                        fillColor: const Color(0xFF101114),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (v) {
                        if (v.trim().isEmpty) return;
                        Navigator.pop(ctx);
                        game.addMomentComment(post.id, v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.bubbleRight,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () {
                      final text = controller.text.trim();
                      if (text.isEmpty) return;
                      Navigator.pop(ctx);
                      game.addMomentComment(post.id, text);
                    },
                    child: const Text('发送'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final moments = speaker == null
        ? game.moments
        : game.moments
              .where((m) => m.speaker.toLowerCase() == speaker)
              .toList();
    final avatarIdx = game.effectiveMikoAvatarIndex.clamp(1, 8);

    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: const Color(0xFF000000),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          speaker == null ? '好友动态' : '$displayName 的动态',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
        actions: [
          if (moments.isNotEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  '共 ${moments.length} 条',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF7D8088),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: moments.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: const Color(0xFF18181A),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_outlined,
                        size: 28,
                        color: Color(0xFF7D8088),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      '暂无动态',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '推进剧情后，新的图文动态会自动同步到这里',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF7D8088),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              itemCount: moments.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final m = moments[index];
                final replied = m.comments.any((c) => c.author == '我');
                final avatarSrc =
                    avatar ??
                    (game.findCustomCharacter(m.speaker) != null
                        ? game.resolveImageSource(
                            game.findCustomCharacter(m.speaker)!.avatarSource,
                          )
                        : 'assets/icon/头像$avatarIdx.webp');
                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF18181A),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.06),
                      width: 0.6,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Post header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(1),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  width: 1,
                                ),
                              ),
                              child: ClipOval(
                                child: SmartAssetImage(
                                  avatarSrc,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 1.5),
                                  Text(
                                    _formatMomentMeta(m),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF7D8088),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (m.imageId.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  m.asset.isEmpty
                                      ? '待补图 · ${m.imageId}'
                                      : m.imageId,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: Color(0xFF8B909A),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Post text
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                        child: Text(
                          m.text,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.52,
                            color: Color(0xFFF1F3F7),
                          ),
                        ),
                      ),
                      // Post photo
                      if (m.asset.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 11, 14, 0),
                          child: GestureDetector(
                            onTap: () {
                              final photoMoments = moments
                                  .where((p) => p.asset.isNotEmpty)
                                  .toList(growable: false);
                              final idx = photoMoments.indexWhere(
                                (p) => p.id == m.id,
                              );
                              if (photoMoments.isEmpty || idx < 0) {
                                openPhotoViewer(
                                  context,
                                  game.resolveImageSource(m.asset),
                                  m.imageId,
                                );
                                return;
                              }
                              openPhotoGalleryViewer(
                                context,
                                items: [
                                  for (final pm in photoMoments)
                                    PhotoViewerItem(
                                      asset: game.resolveImageSource(pm.asset),
                                      title: pm.imageId,
                                    ),
                                ],
                                initialIndex: idx,
                              );
                            },
                            child: Stack(
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      width: 0.6,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: SmartAssetImage(
                                    game.resolveImageSource(m.asset),
                                    width: double.infinity,
                                    height: 214,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  right: 8,
                                  bottom: 8,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.48,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.open_in_full_rounded,
                                      size: 13,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Compact action bar with subtle divider
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 11, 14, 0),
                        child: const Divider(
                          height: 0.5,
                          thickness: 0.5,
                          color: Color(0x12FFFFFF),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _MomentActionBtn(
                                icon: m.liked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                label: m.liked ? '已赞' : '赞',
                                color: m.liked
                                    ? const Color(0xFFFF4D67)
                                    : const Color(0xFF9EA2AE),
                                onTap: () => game.toggleMomentLike(m.id),
                              ),
                            ),
                            Container(
                              width: 0.5,
                              height: 16,
                              color: const Color(0x14FFFFFF),
                            ),
                            Expanded(
                              child: _MomentActionBtn(
                                icon: replied
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.chat_bubble_outline_rounded,
                                label: replied ? '已回复' : '评论',
                                color: replied
                                    ? const Color(0xFF5D606A)
                                    : const Color(0xFF9EA2AE),
                                onTap: replied
                                    ? null
                                    : () => _openCommentSheet(context, game, m),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Likes & Comments tray
                      if (m.liked || m.comments.isNotEmpty)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF111114),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.05),
                              width: 0.5,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (m.liked)
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.favorite_rounded,
                                      size: 13,
                                      color: Color(0xFFFF4D67),
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      '我觉得很赞',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF93C5FD),
                                      ),
                                    ),
                                  ],
                                ),
                              if (m.liked && m.comments.isNotEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 6),
                                  child: Divider(
                                    height: 0.5,
                                    thickness: 0.5,
                                    color: Color(0x14FFFFFF),
                                  ),
                                ),
                              for (int ci = 0; ci < m.comments.length; ci++)
                                Padding(
                                  padding: EdgeInsets.only(
                                    bottom: ci < m.comments.length - 1 ? 5 : 0,
                                  ),
                                  child: Text.rich(
                                    TextSpan(
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.45,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: '${m.comments[ci].author}：',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: m.comments[ci].author ==
                                                    'Miko'
                                                ? AppTheme.accentCyan
                                                : const Color(0xFF60A5FA),
                                          ),
                                        ),
                                        TextSpan(
                                          text: m.comments[ci].text,
                                          style: const TextStyle(
                                            color: Color(0xFFE5E7EB),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _MomentActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _MomentActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      splashColor: Colors.white.withValues(alpha: 0.05),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17.5, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
