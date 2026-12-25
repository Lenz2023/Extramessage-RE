import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/chat_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'widgets/smart_asset_image.dart';
import 'gallery_page.dart';

class MomentsPage extends StatelessWidget {
  const MomentsPage({super.key});

  static const _quickReplies = [
    '拍得很好看！注意安全哦',
    '哈哈，这也太可爱了吧',
    '现在情况怎么样了？',
    '等有空一起去吃好吃的！',
  ];

  void _openCommentSheet(
    BuildContext context,
    GameController game,
    MomentPost post,
  ) {
    final controller = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '回复 Miko 的动态',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _quickReplies
                    .map(
                      (q) => ActionChip(
                        backgroundColor: AppTheme.surfaceElevated,
                        label: Text(q, style: const TextStyle(fontSize: 12.5)),
                        onPressed: () {
                          Navigator.pop(ctx);
                          game.addMomentComment(post.id, q);
                        },
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      autofocus: false,
                      decoration: InputDecoration(
                        hintText: '写一条评论...',
                        filled: true,
                        fillColor: AppTheme.inputFill,
                        isDense: true,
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
    final moments = game.moments;
    final avatarIdx = game.effectiveMikoAvatarIndex.clamp(1, 8);

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(
        title: const Text('好友动态'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.6),
          child: Divider(height: 0.6),
        ),
      ),
      body: moments.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.star_outline_rounded,
                        size: 46, color: AppTheme.textSecondary),
                    SizedBox(height: 12),
                    Text(
                      '暂无动态',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '推进剧情后，Miko 发布的图文动态会自动同步到这里',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 13, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: moments.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final m = moments[index];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ClipOval(
                              child: SmartAssetImage(
                                game.findCustomCharacter(m.speaker) != null
                                    ? game.resolveImageSource(game
                                        .findCustomCharacter(m.speaker)!
                                        .avatarSource)
                                    : 'assets/icon/头像$avatarIdx.webp',
                                width: 38,
                                height: 38,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Miko',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14.5,
                                  ),
                                ),
                                Text(
                                  m.imageId.isNotEmpty
                                      ? m.imageId
                                      : m.chapterId,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          m.text,
                          style: const TextStyle(fontSize: 14.5, height: 1.5),
                        ),
                        if (m.asset.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          GestureDetector(
                            onTap: () =>
                                openPhotoViewer(context, m.asset, m.imageId),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SmartAssetImage(
                                game.resolveImageSource(m.asset),
                                width: double.infinity,
                                height: 210,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        // Action bar: Like + Comment
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              onPressed: () => game.toggleMomentLike(m.id),
                              icon: Icon(
                                m.liked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 18,
                                color: m.liked
                                    ? AppTheme.dangerRed
                                    : AppTheme.textSecondary,
                              ),
                              label: Text(
                                m.liked ? '已赞' : '赞',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: m.liked
                                      ? AppTheme.dangerRed
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Builder(
                              builder: (_) {
                                final replied = m.comments
                                    .any((c) => c.author == '我');
                                return TextButton.icon(
                                  onPressed: replied
                                      ? null
                                      : () =>
                                          _openCommentSheet(context, game, m),
                                  icon: Icon(
                                    replied
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.chat_bubble_outline_rounded,
                                    size: 17,
                                    color: AppTheme.textSecondary
                                        .withValues(alpha: replied ? 0.5 : 1),
                                  ),
                                  label: Text(
                                    replied ? '已回复' : '评论',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.textSecondary
                                          .withValues(alpha: replied ? 0.5 : 1),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        // Likes & Comments box
                        if (m.liked || m.comments.isNotEmpty)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (m.liked)
                                  const Row(
                                    children: [
                                      Icon(Icons.favorite_rounded,
                                          size: 13, color: AppTheme.accentBlue),
                                      SizedBox(width: 6),
                                      Text(
                                        '我觉得很赞',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.accentBlue,
                                        ),
                                      ),
                                    ],
                                  ),
                                if (m.liked && m.comments.isNotEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 5),
                                    child: Divider(height: 1),
                                  ),
                                ...m.comments.map(
                                  (c) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text.rich(
                                      TextSpan(
                                        style: const TextStyle(
                                            fontSize: 12.5, height: 1.45),
                                        children: [
                                          TextSpan(
                                            text: '${c.author}：',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: c.author == 'Miko'
                                                  ? AppTheme.accentCyan
                                                  : AppTheme.accentBlue,
                                            ),
                                          ),
                                          TextSpan(
                                            text: c.text,
                                            style: const TextStyle(
                                                color: AppTheme.textPrimary),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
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
    );
  }
}
