import 'dart:convert';
import 'dart:typed_data';

import 'game_preferences.dart';

import '../models/chat_models.dart';
import '../models/custom_content_models.dart';
import '../models/signal_trace_models.dart';
import '../models/story_models.dart';

class StorageService {
  StorageService({this.inMemory = false});

  final bool inMemory;
  static const _kActiveChapter = 'v2_active_chapter';
  static const _kSettings = 'v2_settings';
  static const _kUnlockedDict = 'v2_unlocked_dict';
  static const _kUnlockedGallery = 'v2_unlocked_gallery';
  static const _kMoments = 'v2_moments';
  static const _kSeenMoments = 'v2_seen_moments';
  static const _kCompletedChapters = 'v2_completed_chapters';
  static const _kSignalBars = 'v2_signal_bars';
  static const _kChapterSignalPrefix = 'v2_chapter_signal_';
  static const _kSavePrefix = 'v2_chapter_save_';
  static const _kKeepAlivePrompted = 'v2_keepalive_prompted';
  static const _kLastSeenChangelog = 'v2_last_seen_changelog';
  static const _kWorkshopGuideSeen = 'v2_workshop_guide_seen';
  static const _kGlobalVars = 'v2_global_vars';
  static const _kSignalTraces = 'v2_signal_traces';
  static const _kCustomCharacters = 'v2_custom_characters';
  static const _kCustomImages = 'v2_custom_images';
  static const _kCustomDictionary = 'v2_custom_dictionary';
  static const _kUnreadSignalTraces = 'v2_unread_signal_traces';
  static const _kAutoMikoAvatar = 'v2_auto_miko_avatar';
  static const _kCustomChapters = 'custom_chapters_v1';
  static const _kCustomStoryPrefix = 'custom_story_v1_';

  late GamePreferences _prefs;

  Future<void> init() async {
    _prefs = inMemory ? GamePreferences.memory() : await GamePreferences.open();
  }

  String getActiveChapterId({String fallback = 'chapter_01'}) {
    return _prefs.getString(_kActiveChapter) ?? fallback;
  }

  Future<void> setActiveChapterId(String chapterId) async {
    await _prefs.setString(_kActiveChapter, chapterId);
  }

  AppSettings loadSettings() {
    final raw = _prefs.getString(_kSettings);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(_kSettings, jsonEncode(settings.toJson()));
  }

  Set<String> loadUnlockedDictionary() =>
      (_prefs.getStringList(_kUnlockedDict) ?? const []).toSet();

  Future<void> saveUnlockedDictionary(Set<String> terms) async {
    await _prefs.setStringList(_kUnlockedDict, terms.toList(growable: false));
  }

  Set<String> loadUnlockedGallery() =>
      (_prefs.getStringList(_kUnlockedGallery) ?? const []).toSet();

  Future<void> saveUnlockedGallery(Set<String> ids) async {
    await _prefs.setStringList(_kUnlockedGallery, ids.toList(growable: false));
  }

  Set<String> loadCompletedChapters() =>
      (_prefs.getStringList(_kCompletedChapters) ?? const []).toSet();

  Future<void> saveCompletedChapters(Set<String> ids) async {
    await _prefs.setStringList(
        _kCompletedChapters, ids.toList(growable: false));
  }

  List<MomentPost> loadMoments() {
    final raw = _prefs.getString(_kMoments);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => MomentPost.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMoments(List<MomentPost> moments) async {
    await _prefs.setString(
      _kMoments,
      jsonEncode(moments.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  Set<String> loadSeenMoments() =>
      (_prefs.getStringList(_kSeenMoments) ?? const []).toSet();

  Future<void> saveSeenMoments(Set<String> ids) async {
    await _prefs.setStringList(_kSeenMoments, ids.toList(growable: false));
  }

  ChapterSaveState? loadChapterSave(String chapterId) {
    final raw = _prefs.getString('$_kSavePrefix$chapterId');
    if (raw == null || raw.isEmpty) return null;
    try {
      return ChapterSaveState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveChapterState(ChapterSaveState state) async {
    await _prefs.setString(
      '$_kSavePrefix${state.chapterId}',
      jsonEncode(state.toJson()),
    );
  }

  Future<void> clearChapterSave(String chapterId) async {
    await _prefs.remove('$_kSavePrefix$chapterId');
  }

  int loadChapterSignalBars(String chapterId, {int defaultBars = 4}) {
    final v = _prefs.getInt('$_kChapterSignalPrefix$chapterId');
    if (v == null) return defaultBars;
    return v.clamp(0, defaultBars);
  }

  Future<void> saveChapterSignalBars(String chapterId, int bars) async {
    await _prefs.setInt('$_kChapterSignalPrefix$chapterId', bars.clamp(0, 4));
  }

  int loadSignalBars({int defaultBars = 4}) {
    final v = _prefs.getInt(_kSignalBars);
    if (v == null) return defaultBars;
    return v.clamp(0, defaultBars);
  }

  Future<void> saveSignalBars(int bars) async {
    await _prefs.setInt(_kSignalBars, bars.clamp(0, 4));
  }

  bool hasSeenKeepAlivePrompt() => _prefs.getBool(_kKeepAlivePrompted) ?? false;

  Future<void> markKeepAlivePromptSeen() async {
    await _prefs.setBool(_kKeepAlivePrompted, true);
  }

  String? getLastSeenChangelogVersion() =>
      _prefs.getString(_kLastSeenChangelog);

  Future<void> setLastSeenChangelogVersion(String version) async {
    await _prefs.setString(_kLastSeenChangelog, version);
  }

  bool hasSeenWorkshopGuide() => _prefs.getBool(_kWorkshopGuideSeen) ?? false;

  Future<void> markWorkshopGuideSeen() async {
    await _prefs.setBool(_kWorkshopGuideSeen, true);
  }

  Map<String, dynamic> loadGlobalVariables() {
    final raw = _prefs.getString(_kGlobalVars);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) return Map<String, dynamic>.from(map);
      return {};
    } catch (_) {
      return {};
    }
  }

  Future<void> saveGlobalVariables(Map<String, dynamic> vars) async {
    await _prefs.setString(_kGlobalVars, jsonEncode(vars));
  }

  List<SignalTraceRecord> loadSignalTraces() {
    final raw = _prefs.getString(_kSignalTraces);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => SignalTraceRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSignalTraces(List<SignalTraceRecord> traces) async {
    await _prefs.setString(
      _kSignalTraces,
      jsonEncode(traces.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  List<CustomCharacter> loadCustomCharacters() {
    final raw = _prefs.getString(_kCustomCharacters);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => CustomCharacter.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCustomCharacters(List<CustomCharacter> items) async {
    await _prefs.setString(
      _kCustomCharacters,
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  List<CustomImageAsset> loadCustomImages() {
    final raw = _prefs.getString(_kCustomImages);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => CustomImageAsset.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCustomImages(List<CustomImageAsset> items) async {
    await _prefs.setString(
      _kCustomImages,
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  List<DictionaryEntry> loadCustomDictionary() {
    final raw = _prefs.getString(_kCustomDictionary);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => DictionaryEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCustomDictionary(List<DictionaryEntry> items) async {
    await _prefs.setString(
      _kCustomDictionary,
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  bool hasUnreadSignalTraces() =>
      _prefs.getBool(_kUnreadSignalTraces) ?? false;

  Future<void> setHasUnreadSignalTraces(bool value) async {
    await _prefs.setBool(_kUnreadSignalTraces, value);
  }

  int loadAutoMikoAvatar() => _prefs.getInt(_kAutoMikoAvatar) ?? 0;

  Future<void> saveAutoMikoAvatar(int index) async {
    await _prefs.setInt(_kAutoMikoAvatar, index);
  }

  /// Clears every persisted key (saves, archives, gallery, dictionary,
  /// moments, signal traces, custom characters/images/chapters, flags).
  Future<void> clearAllData() async {
    await _prefs.clear();
  }

  static int _adler32(List<int> bytes) {
    const mod = 65521;
    var a = 1;
    var b = 0;
    for (var i = 0; i < bytes.length; i++) {
      a = (a + bytes[i]) % mod;
      b = (b + a) % mod;
    }
    return ((b << 16) | a) & 0xFFFFFFFF;
  }

  static const Set<String> _exportableStaticKeys = {
    _kActiveChapter,
    _kSettings,
    _kUnlockedDict,
    _kUnlockedGallery,
    _kMoments,
    _kSeenMoments,
    _kCompletedChapters,
    _kSignalBars,
    _kGlobalVars,
    _kSignalTraces,
    _kCustomCharacters,
    _kCustomImages,
    _kCustomDictionary,
    _kAutoMikoAvatar,
    _kCustomChapters,
  };

  bool _isExportableKey(String key) =>
      _exportableStaticKeys.contains(key) ||
      key.startsWith(_kSavePrefix) ||
      key.startsWith(_kChapterSignalPrefix) ||
      key.startsWith(_kCustomStoryPrefix);

  /// Exports all player progress into a compact checksummed transfer code:
  /// `YSJ1.<8-hex-adler32>.<base64url(utf8(json))>`
  String exportSaveCode() {
    final entries = <String, dynamic>{};
    for (final key in _prefs.getKeys()) {
      if (_isExportableKey(key)) {
        final val = _prefs.get(key);
        if (val is String) {
          entries[key] = {'t': 's', 'v': val};
        } else if (val is int) {
          entries[key] = {'t': 'i', 'v': val};
        } else if (val is bool) {
          entries[key] = {'t': 'b', 'v': val};
        } else if (val is List<String>) {
          entries[key] = {'t': 'l', 'v': val};
        } else if (val is List) {
          entries[key] = {'t': 'l', 'v': val.map((e) => '$e').toList()};
        }
      }
    }
    final envelope = {
      'schema': 1,
      'exportedAtMs': DateTime.now().millisecondsSinceEpoch,
      'entries': entries,
    };
    final utf8Bytes = Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
    final sumHex = _adler32(utf8Bytes).toRadixString(16).padLeft(8, '0');
    final b64 = base64UrlEncode(utf8Bytes);
    return 'YSJ1.$sumHex.$b64';
  }

  /// Validates and restores a previously exported save code.
  /// Throws [FormatException] with a user-facing message on invalid/corrupted input.
  Future<int> importSaveCode(String rawCode) async {
    final cleaned = rawCode.replaceAll(RegExp(r'\s+'), '');
    final parts = cleaned.split('.');
    if (parts.length != 3 || parts[0] != 'YSJ1') {
      throw const FormatException('备份密钥格式不正确（应以 YSJ1. 开头）');
    }
    final expectedHex = parts[1].toLowerCase();
    final Uint8List utf8Bytes;
    try {
      utf8Bytes = base64Url.decode(parts[2]);
    } catch (_) {
      throw const FormatException('备份密钥解码失败，请确认已完整复制');
    }
    final actualHex = _adler32(utf8Bytes).toRadixString(16).padLeft(8, '0');
    if (actualHex != expectedHex) {
      throw const FormatException('备份密钥校验未通过（可能漏字或被截断）');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(utf8Bytes));
    } catch (_) {
      throw const FormatException('存档数据解析失败');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['schema'] != 1 ||
        decoded['entries'] is! Map) {
      throw const FormatException('不支持的存档版本');
    }

    final entries = Map<String, dynamic>.from(decoded['entries'] as Map);

    // Clear existing save keys before applying imported snapshot
    for (final key in _prefs.getKeys().toList()) {
      if (_isExportableKey(key)) {
        await _prefs.remove(key);
      }
    }

    int chapterSaves = 0;
    for (final entry in entries.entries) {
      final k = entry.key;
      if (!_isExportableKey(k)) {
        continue;
      }
      final wrapped = entry.value;
      if (wrapped is! Map) continue;
      final t = wrapped['t'];
      final v = wrapped['v'];
      if (t == 's' && v is String) {
        await _prefs.setString(k, v);
      } else if (t == 'i' && v is num) {
        await _prefs.setInt(k, v.toInt());
      } else if (t == 'b' && v is bool) {
        await _prefs.setBool(k, v);
      } else if (t == 'l' && v is List) {
        await _prefs.setStringList(k, v.map((e) => '$e').toList());
      }
      if (k.startsWith(_kSavePrefix)) chapterSaves++;
    }
    return chapterSaves;
  }
}
