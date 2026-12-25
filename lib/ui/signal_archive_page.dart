import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/signal_trace_models.dart';
import '../state/game_controller.dart';
import '../theme/app_theme.dart';
import 'widgets/smart_asset_image.dart';

/// World-consistent "Signal Archive / Memory Echo" page.
/// Displays discovered clues, pivotal choices, special memories, and
/// cross-chapter callbacks without breaking IM terminal immersion.
class SignalArchivePage extends StatefulWidget {
  const SignalArchivePage({super.key});

  @override
  State<SignalArchivePage> createState() => _SignalArchivePageState();
}

class _SignalArchivePageState extends State<SignalArchivePage> {
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<GameController>().markSignalTracesRead();
      }
    });
  }

  static const _tabs = [
    ('all', '全部'),
    ('clue', '线索关联'),
    ('choice', '关键抉择'),
    ('memory', '特别回忆'),
  ];

  String _categoryLabel(String cat) {
    switch (cat) {
      case 'choice':
        return '关键抉择';
      case 'memory':
        return '特别回忆';
      case 'clue':
      default:
        return '线索关联';
    }
  }

  IconData _categoryIcon(String cat) {
    switch (cat) {
      case 'choice':
        return Icons.call_split_rounded;
      case 'memory':
        return Icons.auto_awesome_outlined;
      case 'clue':
      default:
        return Icons.hub_outlined;
    }
  }

  Color _categoryColor(String cat) {
    switch (cat) {
      case 'choice':
        return AppTheme.accentBlue;
      case 'memory':
        return Colors.amberAccent;
      case 'clue':
      default:
        return AppTheme.accentCyan;
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = context.watch<GameController>();
    final all = game.signalTraces;
    final filtered = _filter == 'all'
        ? all
        : all.where((t) => t.category == _filter).toList(growable: false);

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(
        title: const Text('信号档案'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.6),
          child: Divider(height: 0.6),
        ),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Row(
              children: [
                for (final (key, label) in _tabs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label, style: const TextStyle(fontSize: 12.5)),
                      selected: _filter == key,
                      onSelected: (_) => setState(() => _filter = key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.hub_outlined,
                            size: 42,
                            color: AppTheme.textSecondary.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '暂未收录相关信号记录',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            '在通讯过程中发现关键线索或触发跨章节照应时，终端会自动归档于此。',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) => _buildCard(filtered[idx]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(SignalTraceRecord rec) {
    final color = _categoryColor(rec.category);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_categoryIcon(rec.category), size: 18, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    rec.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: rec.isLinked
                        ? AppTheme.accentCyan.withValues(alpha: 0.16)
                        : AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: rec.isLinked
                          ? AppTheme.accentCyan.withValues(alpha: 0.5)
                          : AppTheme.hairline,
                    ),
                  ),
                  child: Text(
                    rec.isLinked ? '跨章已照应' : _categoryLabel(rec.category),
                    style: TextStyle(
                      fontSize: 11,
                      color: rec.isLinked
                          ? AppTheme.accentCyan
                          : AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < rec.entries.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _buildEchoRow(rec.entries[i], isCallback: i > 0),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEchoRow(SignalTraceEcho echo, {required bool isCallback}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: isCallback
            ? AppTheme.accentCyan.withValues(alpha: 0.08)
            : AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isCallback
              ? AppTheme.accentCyan.withValues(alpha: 0.35)
              : AppTheme.hairline,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCallback
                      ? '[${echo.chapterTitle} · 跨章照应]'
                      : '[${echo.chapterTitle}]',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isCallback
                        ? AppTheme.accentCyan
                        : AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  echo.text,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textPrimary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          if (echo.asset.isNotEmpty) ...[
            const SizedBox(width: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SmartAssetImage(
                context.read<GameController>().resolveImageSource(echo.asset),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
