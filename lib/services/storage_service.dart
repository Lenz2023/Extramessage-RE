import 'dart:convert';
import 'dart:typed_data';

import 'game_preferences.dart';
import 'save_archive.dart';

import '../models/changelog.dart';
import '../models/chat_models.dart';
import '../models/custom_content_models.dart';
import '../models/signal_trace_models.dart';
import '../models/story_models.dart';

class SaveBackupPreview {
  final String formatLabel;
  final int schema;
  final int? exportedAtMs;
  final String? appVersion;
  final String? activeChapterId;
  final int chapterSaveCount;
  final int completedChaptersCount;
  final int unlockedGalleryCount;
  final int unlockedDictCount;
  final int momentsCount;
  final int signalTracesCount;

  const SaveBackupPreview({
    required this.formatLabel,
    required this.schema,
    required this.exportedAtMs,
    required this.appVersion,
    required this.activeChapterId,
    required this.chapterSaveCount,
    required this.completedChaptersCount,
    required this.unlockedGalleryCount,
    required this.unlockedDictCount,
    required this.momentsCount,
    required this.signalTracesCount,
  });
}

class StorageService {
  StorageService({this.inMemory = false});

  final bool inMemory;
  // Device-local presentation state, deliberately excluded from save transfers.
  String? get playerName => _prefs.getString('local_player_name');
  Future<void> savePlayerName(String name) =>
      _prefs.setString('local_player_name', name);
  static const _avatarKey = 'local_player_avatar';
  String? get playerAvatar => _prefs.getString(_avatarKey);
  Future<void> savePlayerAvatar(String? value) => value == null
      ? _prefs.remove(_avatarKey)
      : _prefs.setString(_avatarKey, value);

  static const _launchSeen = 'signal_intro_seen';
  bool get hasSeenLaunch => _prefs.getBool(_launchSeen) ?? false;
  Future<void> markLaunchSeen() => _prefs.setBool(_launchSeen, true);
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
  // Legacy save transfers only. Gameplay ignores this value.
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

  Map<String, dynamic> _collectExportEntries() {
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
    return entries;
  }

  /// Exports all player progress into a compact checksummed transfer code:
  /// `YSJ1.<8-hex-adler32>.<base64url(utf8(json))>`
  String exportSaveCode() {
    final entries = _collectExportEntries();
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

  /// Exports a human-readable, universal JSON backup document (schema 2) with
  /// checksum verification and summary metadata.
  Uint8List exportSaveJsonBytes() {
    final now = DateTime.now();
    final entries = _collectExportEntries();
    final entriesRaw = utf8.encode(jsonEncode(entries));
    final sumHex = _adler32(entriesRaw).toRadixString(16).padLeft(8, '0');

    final doc = <String, dynamic>{
      'app': '异次元通讯',
      'format': 'yishijie_save',
      'schema': 2,
      'appVersion': AppChangelog.currentVersion,
      'exportedAt': now.toIso8601String(),
      'exportedAtMs': now.millisecondsSinceEpoch,
      'summary': {
        'activeChapter': getActiveChapterId(),
        'completedChapters': loadCompletedChapters().length,
        'unlockedGallery': loadUnlockedGallery().length,
        'unlockedDict': loadUnlockedDictionary().length,
        'moments': loadMoments().length,
        'signalTraces': loadSignalTraces().length,
      },
      'checksum': sumHex,
      'entries': entries,
    };
    const encoder = JsonEncoder.withIndent('  ');
    return Uint8List.fromList(utf8.encode(encoder.convert(doc)));
  }

  /// Exports a standard universal `.zip` archive containing `save.json` and
  /// `README.txt` (compatible with Android, Windows, macOS, and standard zip tools).
  Future<Uint8List> exportSaveZipBytes() async {
    final now = DateTime.now();
    final saveJsonBytes = exportSaveJsonBytes();
    final completed = loadCompletedChapters().length;
    final gallery = loadUnlockedGallery().length;
    final dict = loadUnlockedDictionary().length;
    final moments = loadMoments().length;
    final traces = loadSignalTraces().length;
    final stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final readme = [
      '《异次元通讯》通用存档备份包',
      '==============================',
      '导出时间：$stamp',
      '客户端版本：${AppChangelog.currentVersion}',
      '当前章节：${getActiveChapterId()}',
      '包含内容：$completed 段通讯回忆 / $gallery 张相册 / $dict 条词典 / $moments 条动态 / $traces 条信号档案',
      '',
      '【恢复方法】',
      '打开《异次元通讯》→ 设置 → 存档与数据 → 导入存档，直接选择本 .zip 压缩包（或解压后的 save.json 文档）即可完整恢复。',
      '提示：请勿手动修改 save.json 中的 entries 字段，否则校验会失败以防存档损坏。',
    ].join('\n');

    return SaveArchive.encodeZip({
      'save.json': saveJsonBytes,
      'README.txt': Uint8List.fromList(utf8.encode(readme)),
    }, timestamp: now);
  }

  ({
    Map<String, dynamic> entries,
    SaveBackupPreview preview,
  }) _parseDecodedEnvelope(
    Map<String, dynamic> decoded, {
    required String formatLabel,
  }) {
    final schema = decoded['schema'];
    if ((schema != 1 && schema != 2) || decoded['entries'] is! Map) {
      throw const FormatException('不支持的存档格式或版本');
    }
    final entries = Map<String, dynamic>.from(decoded['entries'] as Map);

    final checksum = decoded['checksum'];
    if (checksum is String && checksum.isNotEmpty) {
      final actual = _adler32(
        utf8.encode(jsonEncode(entries)),
      ).toRadixString(16).padLeft(8, '0');
      if (actual != checksum.toLowerCase()) {
        throw const FormatException('存档文件校验未通过（文件可能已损坏或被修改）');
      }
    }

    int chapterSaves = 0;
    String? activeChapterId;
    int completedCount = 0;
    int galleryCount = 0;
    int dictCount = 0;
    int momentsCount = 0;
    int tracesCount = 0;

    for (final e in entries.entries) {
      final k = e.key;
      final wrapped = e.value;
      if (k.startsWith(_kSavePrefix)) chapterSaves++;
      if (wrapped is! Map) continue;
      final v = wrapped['v'];
      if (k == _kActiveChapter && v is String) {
        activeChapterId = v;
      } else if (k == _kCompletedChapters && v is List) {
        completedCount = v.length;
      } else if (k == _kUnlockedGallery && v is List) {
        galleryCount = v.length;
      } else if (k == _kUnlockedDict && v is List) {
        dictCount = v.length;
      } else if (k == _kMoments && v is String) {
        try {
          final parsed = jsonDecode(v);
          if (parsed is List) momentsCount = parsed.length;
        } catch (_) {}
      } else if (k == _kSignalTraces && v is String) {
        try {
          final parsed = jsonDecode(v);
          if (parsed is List) tracesCount = parsed.length;
        } catch (_) {}
      }
    }

    final exportedAtMs = decoded['exportedAtMs'] is num
        ? (decoded['exportedAtMs'] as num).toInt()
        : null;
    final appVersion = decoded['appVersion'] is String
        ? decoded['appVersion'] as String
        : null;

    return (
      entries: entries,
      preview: SaveBackupPreview(
        formatLabel: formatLabel,
        schema: schema as int,
        exportedAtMs: exportedAtMs,
        appVersion: appVersion,
        activeChapterId: activeChapterId,
        chapterSaveCount: chapterSaves,
        completedChaptersCount: completedCount,
        unlockedGalleryCount: galleryCount,
        unlockedDictCount: dictCount,
        momentsCount: momentsCount,
        signalTracesCount: tracesCount,
      ),
    );
  }

  ({
    Map<String, dynamic> entries,
    SaveBackupPreview preview,
  }) _parseSaveText(String rawText, {String? overrideFormatLabel}) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('存档内容为空');
    }
    if (trimmed.startsWith('{')) {
      final dynamic decoded;
      try {
        decoded = jsonDecode(trimmed);
      } catch (_) {
        throw const FormatException('JSON 存档文档解析失败，请确认文件完整');
      }
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('存档文档结构不正确');
      }
      return _parseDecodedEnvelope(
        decoded,
        formatLabel: overrideFormatLabel ?? 'JSON 存档文档',
      );
    }

    final cleaned = trimmed.replaceAll(RegExp(r'\s+'), '');
    final parts = cleaned.split('.');
    if (parts.length != 3 || parts[0] != 'YSJ1') {
      throw const FormatException('无法识别的存档格式（支持 .zip / .json 或 YSJ1. 密钥）');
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
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('不支持的存档版本');
    }
    return _parseDecodedEnvelope(
      decoded,
      formatLabel: overrideFormatLabel ?? 'YSJ1 备份密钥',
    );
  }

  Future<({Map<String, dynamic> entries, SaveBackupPreview preview})>
  _parseSaveBytes(Uint8List bytes) async {
    if (bytes.isEmpty) {
      throw const FormatException('所选文件为空');
    }
    if (SaveArchive.looksLikeZip(bytes)) {
      final files = await SaveArchive.decodeZip(bytes);
      Uint8List? target;
      for (final key in files.keys) {
        final lower = key.toLowerCase();
        if (lower == 'save.json' || lower.endsWith('/save.json')) {
          target = files[key];
          break;
        }
      }
      target ??= () {
        for (final e in files.entries) {
          if (e.key.toLowerCase().endsWith('.json')) return e.value;
        }
        for (final e in files.entries) {
          final lower = e.key.toLowerCase();
          if (lower.endsWith('.txt') && !lower.endsWith('readme.txt')) {
            return e.value;
          }
        }
        return null;
      }();
      if (target == null) {
        throw const FormatException('压缩包中未找到有效的 save.json 存档文件');
      }
      final text = utf8.decode(target);
      return _parseSaveText(text, overrideFormatLabel: 'ZIP 存档压缩包');
    }

    // Strip optional UTF-8 BOM (EF BB BF) from text/JSON documents
    final slice =
        bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF
        ? Uint8List.sublistView(bytes, 3)
        : bytes;
    final String text;
    try {
      text = utf8.decode(slice);
    } catch (_) {
      throw const FormatException('不支持的文件类型（请选择 .zip、.json 或 .txt 存档文件）');
    }
    return _parseSaveText(text);
  }

  Future<int> _applyImportedEntries(Map<String, dynamic> entries) async {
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

  /// Inspects a `.zip`, `.json`, or `YSJ1.` backup file without modifying local data.
  Future<SaveBackupPreview> inspectSaveBytes(Uint8List bytes) async {
    final parsed = await _parseSaveBytes(bytes);
    return parsed.preview;
  }

  /// Validates and restores a universal `.zip`, `.json`, or `YSJ1.` backup file.
  Future<int> importSaveBytes(Uint8List bytes) async {
    final parsed = await _parseSaveBytes(bytes);
    return _applyImportedEntries(parsed.entries);
  }

  /// Validates and restores a previously exported save code or JSON string.
  /// Throws [FormatException] with a user-facing message on invalid/corrupted input.
  Future<int> importSaveCode(String rawCode) async {
    final parsed = _parseSaveText(rawCode);
    return _applyImportedEntries(parsed.entries);
  }
}
