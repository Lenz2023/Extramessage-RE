import 'dart:convert';
import 'dart:io';

import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/asset_cipher.dart';

Future<void> main(List<String> args) async {
  final files = Directory(args.single)
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.dat'));
  final payloads = <String, dynamic>{};
  for (final file in files) {
    final decoded = await AssetCipher.decryptToUtf8(await file.readAsBytes());
    payloads[file.uri.pathSegments.last] = jsonDecode(decoded);
  }
  final manifest = payloads['b01.dat'] as Map<String, dynamic>;
  for (final raw in manifest['chapters'] as List) {
    final chapter = ChapterMeta.fromJson(raw as Map<String, dynamic>);
    final story = StoryGraph.fromJson(
      payloads[chapter.storyFile] as Map<String, dynamic>,
    );
    if (chapter.id != story.id) {
      throw FormatException('章节 ID 不一致：${chapter.id}');
    }
  }
  stdout.add(utf8.encode(jsonEncode(payloads)));
}
