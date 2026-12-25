import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/story_models.dart';
import 'asset_cipher.dart';
import 'game_preferences.dart';

typedef DraftSource = ({
  String fileName,
  String version,
  Map<String, dynamic> story,
});

/// Defaults to `true` because `pubspec.yaml` bundles encrypted `assets/pak/*.dat`.
const bool kUseEncryptedPak =
    bool.fromEnvironment('USE_ENCRYPTED_PAK', defaultValue: true);

class AssetRepository {
  AssetRepository({this.drafts = const {}});

  final Map<String, DraftSource> drafts;
  bool get isDraftPlaytest => drafts.isNotEmpty;
  final _workshopSession = GamePreferences.memory();

  Future<GamePreferences> _workshopPreferences() async =>
      isDraftPlaytest ? _workshopSession : await GamePreferences.open();
  static const _customPrefix = 'custom_story_v1_';
  static const _customChaptersKey = 'custom_chapters_v1';
  final Map<String, StoryGraph> _storyCache = {};

  Future<String> _loadPackedJson(String pakFile) async {
    final byteData = await rootBundle.load('assets/pak/$pakFile');
    final bytes = Uint8List.view(
      byteData.buffer,
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    return AssetCipher.decryptToUtf8(bytes);
  }

  Future<String> _loadJsonAsset(String plainPath, String pakFile) async {
    if (kUseEncryptedPak) {
      return _loadPackedJson(pakFile);
    }
    try {
      return await rootBundle.loadString(plainPath);
    } catch (_) {
      return _loadPackedJson(pakFile);
    }
  }

  Future<List<ChapterMeta>> loadManifest() async {
    final raw = await _loadJsonAsset('assets/data/manifest.json', 'b01.dat');
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final builtIn = (map['chapters'] as List<dynamic>)
        .map((e) => ChapterMeta.fromJson(e as Map<String, dynamic>))
        .toList();
    if (isDraftPlaytest) {
      final chapters = [
        for (final chapter in builtIn)
          if (drafts[chapter.id] case final draft?)
            ChapterMeta.fromJson({
              ...draft.story,
              'storyFile': chapter.storyFile,
              'cover': chapter.cover,
              'order': chapter.order,
              'daysCount': (draft.story['days'] as List).length,
            }),
      ];
      if (chapters.length != drafts.length) {
        throw const FormatException('草稿章节未登记在游戏章节列表中');
      }
      return chapters;
    }
    final prefs = await _workshopPreferences();
    final customRaw = prefs.getString(_customChaptersKey);
    if (customRaw != null && customRaw.isNotEmpty) {
      final list = jsonDecode(customRaw) as List<dynamic>;
      for (final item in list) {
        builtIn.add(ChapterMeta.fromJson(item as Map<String, dynamic>));
      }
    }
    return builtIn;
  }

  Future<void> addCustomChapter(
      ChapterMeta meta, Map<String, dynamic> initialStory) async {
    final prefs = await _workshopPreferences();
    final customRaw = prefs.getString(_customChaptersKey);
    final list = customRaw != null && customRaw.isNotEmpty
        ? (jsonDecode(customRaw) as List<dynamic>)
            .map((e) => Map<String, dynamic>.from(e as Map<String, dynamic>))
            .toList()
        : <Map<String, dynamic>>[];
    list.add({
      'id': meta.id,
      'title': meta.title,
      'subtitle': meta.subtitle,
      'order': meta.order,
      'isExtra': meta.isExtra,
      'cover': meta.cover,
      'storyFile': meta.storyFile,
      'daysCount': meta.daysCount,
    });
    await prefs.setString(_customChaptersKey, jsonEncode(list));
    await saveCustomStory(meta.id, initialStory);
  }

  Future<bool> isCustomChapter(String chapterId) async {
    final prefs = await _workshopPreferences();
    final customRaw = prefs.getString(_customChaptersKey);
    if (customRaw == null || customRaw.isEmpty) return false;
    final list = jsonDecode(customRaw) as List<dynamic>;
    return list.any((e) => e is Map && e['id'] == chapterId);
  }

  Future<void> renameCustomChapter(
    String chapterId,
    String newTitle,
    String newSubtitle,
  ) async {
    final prefs = await _workshopPreferences();
    final customRaw = prefs.getString(_customChaptersKey);
    if (customRaw == null || customRaw.isEmpty) return;
    final list = (jsonDecode(customRaw) as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map<String, dynamic>))
        .toList();
    for (final item in list) {
      if (item['id'] == chapterId) {
        item['title'] = newTitle;
        item['subtitle'] = newSubtitle;
      }
    }
    await prefs.setString(_customChaptersKey, jsonEncode(list));
    final storyRaw = prefs.getString('$_customPrefix$chapterId');
    if (storyRaw != null && storyRaw.isNotEmpty) {
      final map = Map<String, dynamic>.from(
        jsonDecode(storyRaw) as Map<String, dynamic>,
      );
      map['title'] = newTitle;
      map['subtitle'] = newSubtitle;
      await prefs.setString('$_customPrefix$chapterId', jsonEncode(map));
    }
    _storyCache.remove(chapterId);
  }

  Future<void> deleteCustomChapter(String chapterId) async {
    final prefs = await _workshopPreferences();
    final customRaw = prefs.getString(_customChaptersKey);
    if (customRaw != null && customRaw.isNotEmpty) {
      final list = (jsonDecode(customRaw) as List<dynamic>)
          .where((e) => e is Map && e['id'] != chapterId)
          .toList();
      await prefs.setString(_customChaptersKey, jsonEncode(list));
    }
    await prefs.remove('$_customPrefix$chapterId');
    _storyCache.remove(chapterId);
  }

  Future<List<DictionaryEntry>> loadDictionary() async {
    final raw = await _loadJsonAsset('assets/data/dictionary.json', 'b02.dat');
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return (map['entries'] as List<dynamic>)
        .map((e) => DictionaryEntry.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<GalleryItem>> loadGallery() async {
    final raw = await _loadJsonAsset('assets/data/gallery.json', 'b03.dat');
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return (map['entries'] as List<dynamic>)
        .map((e) => GalleryItem.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<bool> hasCustomStory(String chapterId) async {
    final prefs = await _workshopPreferences();
    return prefs.containsKey('$_customPrefix$chapterId');
  }

  Future<Map<String, dynamic>> loadRawStoryJson(ChapterMeta chapter,
      {bool forceOriginal = false}) async {
    if (isDraftPlaytest) {
      final draft = drafts[chapter.id];
      if (draft == null) throw StateError('缺少 ${chapter.id} 草稿');
      return jsonDecode(jsonEncode(draft.story)) as Map<String, dynamic>;
    }
    if (!forceOriginal) {
      final prefs = await _workshopPreferences();
      final customRaw = prefs.getString('$_customPrefix${chapter.id}');
      if (customRaw != null && customRaw.isNotEmpty) {
        return jsonDecode(customRaw) as Map<String, dynamic>;
      }
    }
    if (chapter.storyFile.endsWith('.dat')) {
      final raw = await _loadPackedJson(chapter.storyFile);
      return jsonDecode(raw) as Map<String, dynamic>;
    }
    final raw = await rootBundle.loadString('assets/data/${chapter.storyFile}');
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> saveCustomStory(
      String chapterId, Map<String, dynamic> storyJson) async {
    final prefs = await _workshopPreferences();
    await prefs.setString('$_customPrefix$chapterId', jsonEncode(storyJson));
    _storyCache.remove(chapterId);
  }

  Future<void> resetCustomStory(String chapterId) async {
    final prefs = await _workshopPreferences();
    await prefs.remove('$_customPrefix$chapterId');
    _storyCache.remove(chapterId);
  }

  void invalidateStoryCache(String chapterId) {
    _storyCache.remove(chapterId);
  }

  Future<StoryGraph> loadStory(ChapterMeta chapter) async {
    final cached = _storyCache[chapter.id];
    if (cached != null) return cached;
    final map = await loadRawStoryJson(chapter);
    final graph = StoryGraph.fromJson(map);
    _storyCache[chapter.id] = graph;
    return graph;
  }
}
