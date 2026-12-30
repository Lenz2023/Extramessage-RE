import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../models/library_catalog.dart';
import '../../models/chat_models.dart';
import '../../state/game_controller.dart';

Future<void> openLibrary(
  BuildContext context,
  GameController game, [
  String? code,
]) async {
  try {
    if (await const MethodChannel('yishijie/website').invokeMethod<bool>(
          'openWebsite',
          code == null ? libraryUrl : '$libraryUrl#book-$code',
        ) ==
        true) {
      return;
    }
  } on PlatformException {
    // A local copy also works without a browser.
  } on MissingPluginException {
    // Desktop preview.
  }
  if (context.mounted) await _search(context, game, code);
}

Future<void> _search(
  BuildContext context,
  GameController game, [
  String? code,
]) async {
  var input = code ?? '';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: FractionallySizedBox(
          heightFactor: .68,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextFormField(
                  initialValue: code,
                  onChanged: (value) => refresh(() => input = value),
                  autofocus: code == null,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '书名、作者、书架或馆藏号',
                  ),
                ),
              ),
              Expanded(
                child: Builder(
                  builder: (_) {
                    final query = input
                        .trim()
                        .replaceFirst(
                          RegExp(r'^I546[／/ ]+|^第|^原架位?', caseSensitive: false),
                          '',
                        )
                        .replaceFirst(RegExp(r'(号书架|号架|号|书架|架)$'), '');
                    final italian = const [
                      'I546',
                      '意大利',
                      '意大利文学',
                    ].contains(query.toUpperCase());
                    final rows = libraryCopies.entries
                        .where(
                          (e) => italian
                              ? const {
                                  '539',
                                  '556',
                                  '557',
                                  '558',
                                }.contains(e.value.shelf)
                              : [
                                  e.key,
                                  e.value.author,
                                  e.value.title,
                                  e.value.shelf,
                                ].any((s) => s.contains(query)),
                        )
                        .toList();
                    if (rows.isEmpty) {
                      return const Center(child: Text('没找到这条馆藏记录'));
                    }
                    return ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) {
                        final e = rows[i];
                        return ListTile(
                          title: Text(e.value.title),
                          subtitle: Text(
                            '${e.key} · ${e.value.shelf} 架 · ${e.value.state}',
                          ),
                          trailing: game.sharedBooks.contains(e.key)
                              ? const Text('分享过了')
                              : null,
                          onTap: game.libraryActive
                              ? () async {
                                  Navigator.pop(ctx);
                                  await game.receiveBook(
                                    'yishijie://library/book-${e.key}',
                                    confirm: true,
                                  );
                                }
                              : null,
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class LibraryCard extends StatelessWidget {
  const LibraryCard(this.code, this.game, {super.key});
  final String code;
  final GameController game;
  @override
  Widget build(BuildContext context) {
    final book = libraryCopies[code]!;
    return InkWell(
      onTap: () => openLibrary(context, game, code),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.55),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              book.title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              '${book.shelf} 架  ·  $code',
              style: const TextStyle(fontSize: 13),
            ),
            Text(
              '市立图书馆 · ${book.state}  ↗',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class LibraryPanel extends StatelessWidget {
  const LibraryPanel(this.game, {super.key});
  final GameController game;
  void _history(BuildContext context, String code) {
    final messages = game.messages;
    final i = messages.lastIndexWhere(
      (m) => m.kind == ChatMessageKind.right && m.text == code,
    );
    final lines = messages
        .skip(i + 1)
        .takeWhile((m) => m.kind != ChatMessageKind.right)
        .where((m) => m.kind == ChatMessageKind.left)
        .map((m) => m.text)
        .take(5);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(libraryCopies[code]!.title),
        content: SingleChildScrollView(
          child: Text(
            i < 0 || lines.isEmpty ? '分享过了  ·  $code' : lines.join('\n\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final queue = game.pendingBooks;
    final code = queue.firstOrNull;
    final repeat = code != null && game.sharedBooks.contains(code);
    return Material(
      color: const Color(0xff111115),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (code != null)
              ListTile(
                title: Text(
                  '${libraryCopies[code]!.title} · $code',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
                subtitle: Text(
                  [
                    if (repeat) '分享过了 · 查看上次回复',
                    if (!game.libraryReady) '待发送',
                    if (queue.length > 1) '${queue.length} 条待发',
                    if (!repeat && game.libraryReady && queue.length == 1)
                      '待发送',
                  ].join('  '),
                ),
                onTap: repeat ? () => _history(context, code) : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '取消',
                      onPressed: () => game.resolveBook(code, send: false),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                    TextButton(
                      onPressed: () => game.resolveBook(code, send: true),
                      child: Text(repeat ? '再发一次' : '发送'),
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

Future<void> libraryAttachments(
  BuildContext context,
  GameController game,
) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.public),
            title: const Text('市立图书馆'),
            onTap: () => Navigator.pop(ctx, 'web'),
          ),
          ListTile(
            leading: const Icon(Icons.search),
            title: const Text('查找或粘贴馆藏号'),
            onTap: () => Navigator.pop(ctx, 'find'),
          ),
          const Divider(),
          for (final m
              in game.messages.reversed
                  .where(
                    (m) =>
                        m.text.toLowerCase().contains('pure rose') ||
                        m.text.toLowerCase().contains('i546/558') ||
                        m.text.toLowerCase().contains('rosa-munda'),
                  )
                  .take(3))
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: Text(m.text),
              subtitle: const Text('聊天记录'),
            ),
          for (final code in game.sharedBooks.toList().reversed.take(5))
            ListTile(
              title: Text(libraryCopies[code]!.title),
              subtitle: Text('原架 ${libraryCopies[code]!.shelf} · $code'),
              onTap: () => Navigator.pop(ctx, code),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted || action == null) return;
  if (action == 'find') {
    await _search(context, game);
  } else {
    await openLibrary(context, game, action == 'web' ? null : action);
  }
}
