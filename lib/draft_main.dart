import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'main.dart' as game;
import 'models/story_models.dart';
import 'services/asset_repository.dart';
import 'services/draft_picker_stub.dart'
    if (dart.library.js_interop) 'services/draft_picker_web.dart';

Future<AssetRepository> loadReviewDrafts(Directory directory) async {
  final files = <String, List<int>>{};
  await for (final file in directory.list(followLinks: false)) {
    final fileName = file.uri.pathSegments.last;
    if (file is File && fileName.endsWith('_draft.json')) {
      files[fileName] = await file.readAsBytes();
    }
  }
  return decodeReviewDrafts(files);
}

AssetRepository decodeReviewDrafts(Map<String, List<int>> files) {
  final drafts = <String, DraftSource>{};
  final filePattern = RegExp(r'^(chapter_[0-9]{2})_draft\.json$');
  for (final MapEntry(key: fileName, value: bytes) in files.entries) {
    final match = filePattern.firstMatch(fileName);
    if (match == null) throw FormatException('请选择章节草稿：$fileName');
    final story = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final graph = StoryGraph.fromJson(story);
    if (story['schemaVersion'] != '1.0' ||
        graph.id != match[1] ||
        !graph.nodes.containsKey(graph.entryNode)) {
      throw FormatException('草稿格式、章节 ID 或入口有误：$fileName');
    }
    drafts[graph.id] = (
      fileName: fileName,
      version: sha256.convert(bytes).toString(),
      story: story,
    );
  }
  if (drafts.isEmpty) throw const FormatException('目录内没有可试玩的草稿');
  return AssetRepository(drafts: Map.unmodifiable(drafts));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (!kDebugMode) throw StateError('草稿试玩需要 Debug 构建');
    if (kIsWeb) {
      runApp(const MaterialApp(home: _DraftPicker()));
      return;
    }
    const path = String.fromEnvironment('REVIEW_DRAFT_DIR');
    const chapter = String.fromEnvironment(
      'REVIEW_DRAFT_CHAPTER',
      defaultValue: 'chapter_01',
    );
    if (path.isEmpty) throw StateError('请使用项目的草稿试玩启动脚本');
    final repo = await loadReviewDrafts(Directory(path));
    if (!repo.drafts.containsKey(chapter)) throw StateError('找不到 $chapter 草稿');
    await repo.loadManifest();
    game.runYishijie(repository: repo, chapter: chapter);
  } catch (error) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('无法启动草稿试玩\n$error'),
            ),
          ),
        ),
      ),
    );
  }
}

class _DraftPicker extends StatefulWidget {
  const _DraftPicker();

  @override
  State<_DraftPicker> createState() => _DraftPickerState();
}

class _DraftPickerState extends State<_DraftPicker> {
  bool _loading = false;
  String? _error;

  Future<void> _open() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await pickDraftFiles();
      if (files.isEmpty) return;
      final repo = decodeReviewDrafts(files);
      final chapters = await repo.loadManifest();
      if (mounted) {
        game.runYishijie(repository: repo, chapter: chapters.first.id);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('选择「剧情重构/drafts」里审稿台保存的草稿，可同时选两章。'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _loading ? null : _open,
              child: const Text('选择草稿并试玩'),
            ),
            if (_error case final error?) Text(error),
          ],
        ),
      ),
    ),
  );
}
