import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/story_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';

class DictionaryPage extends StatefulWidget {
  const DictionaryPage({super.key});

  @override
  State<DictionaryPage> createState() => _DictionaryPageState();
}

class _DictionaryPageState extends State<DictionaryPage> {
  String _query = '';

  void _showEntry(BuildContext context, DictionaryEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.term,
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.bold),
                  ),
                ),
                Chip(
                  label: Text(entry.chapterName,
                      style: const TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              entry.definition,
              style: const TextStyle(fontSize: 14.5, height: 1.65),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final unlocked = game.unlockedDict;
    final unlockedEntries = game.dictionary
        .where((d) => unlocked.contains(d.term))
        .toList(growable: false);
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? unlockedEntries
        : unlockedEntries
            .where((d) =>
                d.term.toLowerCase().contains(q) ||
                d.definition.toLowerCase().contains(q) ||
                d.chapterName.contains(_query.trim()))
            .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('词典备忘'),
      ),
      body: unlockedEntries.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.menu_book_outlined,
                        size: 44, color: AppTheme.textSecondary),
                    SizedBox(height: 12),
                    Text(
                      '暂未记录任何词条',
                      style: TextStyle(
                        fontSize: 15,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '对话中出现蓝色词条时将自动收入备忘',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: '搜索已记录的词条...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      filled: true,
                      fillColor: AppTheme.surfaceDark,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            '未找到匹配词条',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            return Card(
                              child: ListTile(
                                leading: const Icon(
                                  Icons.menu_book_rounded,
                                  color: AppTheme.accentBlue,
                                ),
                                title: Text(
                                  item.term,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                subtitle: Text(
                                  item.definition,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary),
                                ),
                                trailing:
                                    const Icon(Icons.chevron_right_rounded),
                                onTap: () => _showEntry(context, item),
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
