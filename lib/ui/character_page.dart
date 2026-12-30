import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'moments_page.dart';
import 'widgets/smart_asset_image.dart';

/// Resolve from the active save on every rebuild, including after rewinds.
List<String> characterTags(
  String speaker,
  String? chapter,
  Map<String, dynamic> flags,
) {
  if (speaker.toLowerCase() != 'miko') return const [];
  return [
    '甜品控',
    '高中生',
    '蓝带',
    '腿玩年',
    if (chapter == 'chapter_02' && flags['ch2_move_known'] == true) '追查书架',
    if (chapter == 'chapter_02' && flags['ch2_rose_known'] == true) '玫瑰的名字',
  ];
}

Future<void> openCharacter(
  BuildContext context,
  String name,
  String avatar,
  VoidCallback? chat, {
  String? speaker,
}) async {
  final id = (speaker ?? name).toLowerCase();
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (ctx) =>
          _CharacterPage(name: name, avatar: avatar, id: id, chat: chat),
    ),
  );
}

class _CharacterPage extends StatelessWidget {
  final String name, avatar, id;
  final VoidCallback? chat;
  const _CharacterPage({
    required this.name,
    required this.avatar,
    required this.id,
    required this.chat,
  });
  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final tags = characterTags(id, game.activeChapter?.id, game.storyVariables);
    final posts = game.moments
        .where((m) => m.speaker.toLowerCase() == id)
        .toList();
    final photos = posts.where((m) => m.asset.isNotEmpty).take(4).toList();
    void moments() {
      if (posts.length == game.moments.length && posts.isNotEmpty) {
        game.markMomentsAsRead();
      }
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              MomentsPage(speaker: id, displayName: name, avatar: avatar),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Stack(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height:
                          MediaQuery.sizeOf(context).width.clamp(300, 560) *
                          .72,
                      child: SmartAssetImage(
                        photos.isEmpty
                            ? 'assets/images/动态页.webp'
                            : game.resolveImageSource(photos.first.asset),
                        fit: BoxFit.cover,
                      ),
                    ),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x55000000),
                              Colors.transparent,
                              AppTheme.bgDark,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 20,
                      right: 20,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: AppTheme.surfaceElevated,
                              shape: BoxShape.circle,
                            ),
                            child: ClipOval(
                              child: SmartAssetImage(
                                avatar,
                                width: 78,
                                height: 78,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              name,
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (id == 'miko')
                        const Text(
                          '走在未知的道路上，不许停也不能回头',
                          style: TextStyle(fontSize: 16, height: 1.55),
                        ),
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final t in tags)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceElevated,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  t,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 24),
                      const Divider(height: 1),
                      InkWell(
                        onTap: moments,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.photo_library_outlined,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  const Text(
                                    '动态',
                                    style: TextStyle(fontSize: 17),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${posts.length} 条',
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right,
                                    color: AppTheme.textSecondary,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                posts.isEmpty ? '暂无动态' : posts.first.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              if (photos.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    for (int i = 0; i < 4; i++)
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            right: 5,
                                          ),
                                          child: AspectRatio(
                                            aspectRatio: 1,
                                            child: i >= photos.length
                                                ? const SizedBox()
                                                : ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    child: SmartAssetImage(
                                                      game.resolveImageSource(
                                                        photos[i].asset,
                                                      ),
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Align(
                alignment: Alignment.topLeft,
                child: CircleAvatar(
                  backgroundColor: Colors.black45,
                  child: BackButton(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: () {
              Navigator.pop(context);
              chat?.call();
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.bubbleRight,
              minimumSize: const Size.fromHeight(48),
            ),
            child: Text(chat == null ? '返回聊天' : '发消息'),
          ),
        ),
      ),
    );
  }
}
