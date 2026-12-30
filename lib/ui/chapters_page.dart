import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/game_controller.dart';
import '../theme/app_theme.dart';

class ChaptersPage extends StatelessWidget {
  final VoidCallback onChapterSelected;

  const ChaptersPage({super.key, required this.onChapterSelected});

  Future<bool> _confirmRestart(
    BuildContext context, {
    required String chapterTitle,
    required bool isCleared,
    required int msgCount,
  }) async {
    final actionLabel = isCleared ? '重温回忆' : '重新连线';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF18181A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        title: Text(
          '确认$actionLabel？',
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
        ),
        content: Text(
          '将清空「$chapterTitle」当前的 $msgCount 条通讯记录并从本章开头重新开始。\n\n已解锁的词典、相册、动态及其他章节进度不会受到影响。',
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.5,
            color: AppTheme.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.dangerRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('确认$actionLabel'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final activeId = game.activeChapter?.id;
    final signalLocked = game.isSignalLocked;
    final isDev = game.settings.developerMode;

    // Only expose chapters that are currently unlocked, already experienced (memories), or active.
    // Never reveal future unreached chapters.
    final visibleChapters = game.chapters.where((ch) {
      if (game.isChapterUnlocked(ch.id)) return true;
      if (game.completedChapters.contains(ch.id)) return true;
      if (ch.id == activeId) return true;
      return false;
    }).toList(growable: false);

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(title: const Text('通讯回忆')),
      body: Column(
        children: [
          if (signalLocked)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: const Color(0xFF261015),
              child: const Row(
                children: [
                  Icon(Icons.signal_cellular_nodata_rounded,
                      size: 18, color: AppTheme.dangerRed),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ERR 0x00 · NO SIGNAL · 全部信道已锁定',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.dangerRed),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: visibleChapters.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final ch = visibleChapters[index];
                final isActive = ch.id == activeId;
                final isCleared = game.completedChapters.contains(ch.id);
                final isUnlocked = game.isChapterUnlocked(ch.id);
                final saved = game.peekChapterSave(ch.id);
                final msgCount = saved?.messages.length ?? 0;

                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      if (!isUnlocked) {
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                signalLocked
                                    ? 'ERR 0x00 · 信道锁定'
                                    : '需先通关上一章节后自动解锁本章节',
                              ),
                            ),
                          );
                        return;
                      }
                if (!isActive) {
                  await game.openChapter(ch.id);
                }
                onChapterSelected();
              },
              child: Opacity(
                opacity: isUnlocked ? 1.0 : 0.48,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Stack(
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 6.2,
                          child: Image.asset(
                            ch.cover,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.15),
                                  Colors.black.withValues(alpha: 0.82),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (!isUnlocked)
                          const Positioned.fill(
                            child: Center(
                              child: Icon(
                                Icons.lock_outline_rounded,
                                size: 32,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 10,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ch.fullTitle,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      !isUnlocked
                                          ? 'NO SIGNAL · 信道锁定'
                                          : isDev
                                              ? '选项 ${ch.choiceCount} · 等待 ${ch.waitCount} · BE ${ch.beCount}'
                                              : isCleared
                                                  ? '过往回忆 · 点击重温这段通讯'
                                                  : isActive
                                                      ? '当前信号连线中'
                                                      : '新信号已接入',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isUnlocked && signalLocked)
                                const Chip(
                                  label: Text('LOCKED',
                                      style: TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                )
                              else if (isCleared)
                                const Chip(
                                  label: Text('回忆',
                                      style: TextStyle(fontSize: 11)),
                                  backgroundColor: Color(0xFF1F6E5A),
                                  visualDensity: VisualDensity.compact,
                                )
                              else if (isActive)
                                const Chip(
                                  label: Text('连线中',
                                      style: TextStyle(fontSize: 11)),
                                  backgroundColor: AppTheme.bubbleRight,
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            !isUnlocked
                                ? Icons.lock_clock_outlined
                                : msgCount > 0
                                    ? Icons.bookmark_added_rounded
                                    : Icons.play_circle_outline_rounded,
                            size: 16,
                            color: !isUnlocked
                                ? AppTheme.textSecondary
                                : msgCount > 0
                                    ? AppTheme.accentCyan
                                    : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              !isUnlocked
                                  ? 'NO SIGNAL · 无法接入信道'
                                  : msgCount > 0
                                      ? (isCleared
                                          ? '回忆记录：已留存 $msgCount 条消息'
                                          : '已记录 $msgCount 条通讯消息')
                                      : '新信号待接入',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                          if (isUnlocked && msgCount > 0)
                            TextButton(
                              onPressed: () async {
                                final ok = await _confirmRestart(
                                  context,
                                  chapterTitle: ch.fullTitle,
                                  isCleared: isCleared,
                                  msgCount: msgCount,
                                );
                                if (!ok || !context.mounted) return;
                                await game.openChapter(ch.id, restart: true);
                                if (!context.mounted) return;
                                onChapterSelected();
                              },
                              child: Text(isCleared ? '重温回忆' : '重新连线',
                                  style: const TextStyle(fontSize: 12)),
                            ),
                        ],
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
        ],
      ),
    );
  }
}
