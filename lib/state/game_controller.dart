import 'dart:async';
import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../effects/device_feedback.dart';
import '../story/capabilities/story_effects.dart';
import '../models/chat_models.dart';
import '../models/library_catalog.dart';
import '../models/custom_content_models.dart';
import '../models/signal_trace_models.dart';
import '../models/story_models.dart';
import '../services/asset_repository.dart';
import '../services/audio_service.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../services/story_node_executor.dart';
import '../story/runtime/story_tasks.dart';
import '../story/memory/chapter_memory.dart';

class GameController extends ChangeNotifier implements StoryRuntimeBridge {
  final AssetRepository _repo;
  AssetRepository get assets => _repo;
  final StorageService _storage;
  final AudioService _audio;
  final NotificationService _notifications;
  final DeviceFeedback _feedback;
  late final _effects = StoryEffects({
    StoryEffects.pulse: () => _sendPulse(PulseKind.heavy),
    StoryEffects.interference: _showInterference,
  });

  GameController({
    AssetRepository? repo,
    StorageService? storage,
    AudioService? audio,
    NotificationService? notifications,
    DeviceFeedback feedback = const DeviceFeedback(),
    this.initialChapterId = 'chapter_01',
  }) : _repo = repo ?? AssetRepository(),
       _storage = repo?.isDraftPlaytest == true
           ? StorageService(inMemory: true)
           : storage ?? StorageService(),
       _audio = audio ?? AudioService(),
       _notifications = repo?.isDraftPlaytest == true
           ? NotificationService(enabled: false)
           : notifications ?? NotificationService(),
       _feedback = feedback;

  final String initialChapterId;
  bool get isDraftPlaytest => _repo.isDraftPlaytest;
  bool _initialized = false;
  bool get initialized => _initialized;
  bool get hasSeenLaunch => initialized && _storage.hasSeenLaunch;
  Future<void> markLaunchSeen() => _storage.markLaunchSeen();

  List<ChapterMeta> _chapters = const [];
  List<ChapterMeta> get chapters => _chapters;

  List<DictionaryEntry> _baseDictionary = const [];
  List<DictionaryEntry> _customDictionary = [];
  List<DictionaryEntry> _dictionary = const [];
  String? _cachedDictChapterId;
  List<DictionaryEntry> _cachedChapterDict = const [];
  List<DictionaryEntry> get dictionary => _dictionary;
  List<DictionaryEntry> get customDictionary =>
      List.unmodifiable(_customDictionary);
  bool _hasUnreadSignalTraces = false;
  bool get hasUnreadSignalTraces => _hasUnreadSignalTraces;
  final Map<String, DictionaryEntry> _dictByTerm = {};

  List<GalleryItem> _gallery = const [];
  List<GalleryItem> get gallery => _gallery;

  AppSettings _settings = const AppSettings();
  AppSettings get settings => _settings;

  Set<String> _unlockedDict = {};
  Set<String> get unlockedDict => _unlockedDict;

  Set<String> _unlockedGallery = {};
  Set<String> get unlockedGallery => _unlockedGallery;

  Set<String> _completedChapters = {};
  Set<String> get completedChapters => _completedChapters;

  List<MomentPost> _moments = [];
  List<MomentPost> get moments => _moments;

  Set<String> _seenMoments = {};
  int get unreadMomentsCount =>
      _moments.where((m) => !_seenMoments.contains(m.id)).length;

  bool _isChatPageOpen = false;
  bool _appInBackground = false;
  int _unreadChatCount = 0;
  int get unreadChatCount => _unreadChatCount;

  bool get hasSeenKeepAlivePrompt =>
      _initialized ? _storage.hasSeenKeepAlivePrompt() : true;

  Future<void> markKeepAlivePromptSeen() async {
    await _storage.markKeepAlivePromptSeen();
  }

  bool get hasSeenWorkshopGuide =>
      _initialized ? _storage.hasSeenWorkshopGuide() : true;

  Future<void> markWorkshopGuideSeen() async {
    await _storage.markWorkshopGuideSeen();
  }

  String? get lastSeenChangelogVersion =>
      _initialized ? _storage.getLastSeenChangelogVersion() : null;

  Future<void> markChangelogSeen(String version) async {
    await _storage.setLastSeenChangelogVersion(version);
  }

  void setChatPageOpen(bool open) {
    _isChatPageOpen = open;
    if (open) {
      unawaited(_notifications.clearDeliveredNotifications());
      if (_unreadChatCount > 0) {
        _unreadChatCount = 0;
        notifyListeners();
      }
    }
  }

  List<ScheduledNotificationItem> _collectUpcomingOfflineBurst(
    String? startNodeId,
  ) {
    final story = _story;
    if (story == null || startNodeId == null) return const [];
    final items = <ScheduledNotificationItem>[];
    String? curId = startNodeId;
    final visited = <String>{};
    int offsetMs = 0;
    String contact = _activeContactName;

    while (curId != null && items.length < 10 && visited.add(curId)) {
      final node = story.nodes[curId];
      if (node == null) break;
      if (node.type == 'choice' ||
          node.type == 'wait' ||
          node.type == 'ending' ||
          node.type == 'condition') {
        break;
      }
      if (node.type == 'message' && node.side == 'left') {
        if (node.speakerDisplay.isNotEmpty) {
          contact = node.speakerDisplay;
        }
        if (items.isNotEmpty) {
          offsetMs += 2600;
        }
        items.add(
          ScheduledNotificationItem(
            title: contact,
            body: node.text,
            delayOffsetMs: offsetMs,
          ),
        );
      } else if (node.type == 'voice') {
        if (node.speakerDisplay.isNotEmpty) {
          contact = node.speakerDisplay;
        }
        if (items.isNotEmpty) {
          offsetMs += 2600;
        }
        items.add(
          ScheduledNotificationItem(
            title: contact,
            body: '[语音] ${node.text}',
            delayOffsetMs: offsetMs,
          ),
        );
      } else if (node.type == 'media' && node.showInChat) {
        if (items.isNotEmpty) {
          offsetMs += 2200;
        }
        items.add(
          ScheduledNotificationItem(
            title: contact,
            body: '[图片]',
            delayOffsetMs: offsetMs,
          ),
        );
      } else if (node.type == 'moment') {
        if (items.isNotEmpty) {
          offsetMs += 2200;
        }
        items.add(
          ScheduledNotificationItem(
            title: 'Miko',
            body: '发布了一条新动态：${node.text}',
            delayOffsetMs: offsetMs,
          ),
        );
      }
      curId = node.next;
    }
    return items;
  }

  void _scheduleOfflineBurstFrom(
    String? startNodeId,
    int startAtMs, {
    bool fallbackOnlineBanner = false,
  }) {
    final items = _collectUpcomingOfflineBurst(startNodeId);
    final contact = _activeContactName;
    final sound = _settings.notifyEnabled;
    if (items.isNotEmpty) {
      unawaited(
        _reminders.schedule(
          () => _notifications.scheduleOfflineBurstNotifications(
            startAtMs: startAtMs,
            items: items,
            playSound: sound,
          ),
        ),
      );
    } else if (fallbackOnlineBanner) {
      unawaited(
        _reminders.schedule(
          () => _notifications.scheduleOnlineNotification(
            resumeAtMs: startAtMs,
            contactName: contact,
            playSound: sound,
          ),
        ),
      );
    }
  }

  void setAppInBackground(bool inBackground) {
    _appInBackground = inBackground;
    unawaited(_audio.setBackgroundPaused(inBackground));
    if (inBackground) {
      if (_waitResumeAtMs != null) {
        _scheduleOfflineBurstFrom(
          _waitNextNodeId,
          _waitResumeAtMs!,
          fallbackOnlineBanner: true,
        );
      } else if (_currentNodeId != null &&
          !_reachedBe &&
          !_chapterCompleted &&
          pendingChoice == null) {
        _scheduleOfflineBurstFrom(
          _currentNodeId,
          DateTime.now().millisecondsSinceEpoch + 5500,
        );
      }
    } else {
      unawaited(_reminders.cancel());
      if (_waitResumeAtMs != null &&
          DateTime.now().millisecondsSinceEpoch >= _waitResumeAtMs!) {
        unawaited(skipCurrentWait());
      }
    }
  }

  Future<void> sendTestNotification() async {
    await _notifications.showMessageNotification(
      title: _activeContactName,
      body: '通知栏提醒测试：收到一条新消息！',
      playSound: _settings.notifyEnabled,
    );
    _emitBanner('已发送测试系统通知');
    notifyListeners();
  }

  void _triggerIncomingAlert(String sender, String preview) {
    if (_appInBackground) {
      unawaited(
        _notifications.showMessageNotification(
          title: sender,
          body: preview,
          playSound: _settings.notifyEnabled,
        ),
      );
    } else if (!_isChatPageOpen) {
      unawaited(
        _audio.playMessageNotify(
          enabled: _settings.notifyEnabled,
          volume: _settings.notifyVolume,
        ),
      );
    }
  }

  ChapterMeta? _activeChapter;
  ChapterMeta? get activeChapter => _activeChapter;

  StoryGraph? _story;
  StoryGraph? get story => _story;

  List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => _messages;

  List<ChoiceHistoryEntry> _choiceHistory = [];
  List<ChoiceHistoryEntry> get choiceHistory => _choiceHistory;

  String? _currentNodeId;
  String? get currentNodeId => _currentNodeId;
  StoryNode? get pendingChoice {
    if (_story == null || _currentNodeId == null) return null;
    final node = _story!.nodes[_currentNodeId!];
    return (node != null && node.type == 'choice') ? node : null;
  }

  StoryNode? get pendingManualChoice {
    final node = pendingChoice;
    if (node != null && node.options.any((o) => o.externalAction.isNotEmpty)) {
      final manual = node.options
          .where((o) => o.externalAction.isEmpty)
          .toList();
      if (manual.isEmpty) return null;
      return StoryNode(id: node.id, type: node.type, options: manual);
    }
    return node;
  }

  bool get isChatPageOpen => _isChatPageOpen;

  static const _lookup = 'ch2_b_title_choice';
  static const _inboxKey = '_libraryInbox';
  List<String> get _inbox =>
      List<String>.from(_storyVariables[_inboxKey] as List? ?? const []);
  Timer? _fieldTimer;
  void _waitForBook(int token) {
    if (!libraryReady) return;
    final queued = _inbox;
    if (queued.isNotEmpty) {
      final code = queued.contains('00091376') ? '00091376' : queued.first;
      final option = pendingChoice!.options
          .where((o) => o.externalAction == 'library/book-$code')
          .firstOrNull;
      if (option != null) {
        unawaited(_commitChoice(option, alreadySent: true));
        return;
      }
    }
    if (_storyVariables['ch2_move_known'] == true || _settings.fastMode) return;
    _fieldTimer?.cancel();
    _fieldTimer = Timer(const Duration(seconds: 22), () async {
      if (token != _runToken || !libraryReady) return;
      _storyVariables['ch2_move_known'] = true;
      const text = '问到了！那排真搬走了，难怪我刚才怎么数都不对……';
      _messages.add(
        ChatMessage(
          id: 'ch2_field_${_messages.length}',
          kind: ChatMessageKind.left,
          speaker: 'miko',
          speakerDisplay: 'Miko',
          text: text,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      if (!_isChatPageOpen) _unreadChatCount++;
      _triggerIncomingAlert('Miko', text);
      notifyListeners();
      await _persistChapter();
    });
  }

  static const _draftKey = '_libraryPending';
  bool get libraryReady => libraryActive && pendingChoice?.id == _lookup;
  bool get libraryActive {
    if (isSignalLocked ||
        reachedBe ||
        _chapterCompleted ||
        _activeChapter?.id != 'chapter_02') {
      return false;
    }
    final id = currentNodeId ?? '';
    if (sharedBooks.contains('00091376')) return false;
    return id == _lookup ||
        id == 'ch2_b_site' ||
        id == 'ch2_b_terminal' ||
        const [
          'query',
          'checkin',
          'label',
          'move',
          'cafe',
          'intro_white',
          'copy_near',
          'rose_first',
          'rose_memory',
          'rose_cafe',
          'rose_rm',
          'rose_yes',
          'rose_recall',
          'rose_mark',
          'rose_which',
          'copy_right',
          'lookup_',
          'wrong_',
          'copy_wrong',
          'white',
          'pend',
          'borrowed',
        ].any((part) => id.startsWith('ch2_b_$part'));
  }

  List<String> get pendingBooks => libraryActive
      ? List<String>.from(_storyVariables[_draftKey] as List? ?? const [])
      : const [];
  Set<String> get sharedBooks => _choiceHistory
      .where(
        (e) =>
            e.choiceNodeId == _lookup &&
            libraryCopies.containsKey(e.chosenText),
      )
      .map((e) => e.chosenText)
      .toSet();

  // Repeat shares and locally selected records need confirmation.
  // A new record sent while she is busy is visible immediately, read on return.
  Future<void> _postBook(String code) async {
    if (libraryReady) {
      await applyWebsiteLink('yishijie://library/book-$code');
      return;
    }
    _storyVariables[_inboxKey] = [..._inbox, code];
    _messages.add(
      ChatMessage(
        id: 'ch2_b_title_choice_reply_${_messages.length}',
        kind: ChatMessageKind.right,
        speaker: 'player',
        text: code,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    unawaited(
      _audio.playMessageSend(
        enabled: _settings.sfxEnabled,
        volume: _settings.sfxVolume,
      ),
    );
    notifyListeners();
    await _persistChapter();
  }

  Future<bool> receiveBook(String link, {bool confirm = false}) async {
    if (!libraryActive) return false;
    final code = link.split('-').last;
    if (link != 'yishijie://library/book-$code' ||
        !libraryCopies.containsKey(code) ||
        _story?.nodes[_lookup]?.options.any(
              (o) => o.externalAction == 'library/book-$code',
            ) !=
            true) {
      return false;
    }
    final pending = pendingBooks;
    if (pending.contains(code) || _inbox.contains(code)) return true;
    final last = _choiceHistory.reversed
        .where((e) => e.choiceNodeId == _lookup)
        .firstOrNull;
    if (!libraryReady &&
        last?.choiceNodeId == _lookup &&
        last?.chosenText == code) {
      return true;
    }
    final early =
        currentNodeId == 'ch2_b_site' ||
        currentNodeId == 'ch2_b_terminal' ||
        currentNodeId!.startsWith('ch2_b_query');
    if (!confirm && !early && !sharedBooks.contains(code)) {
      await _postBook(code);
      return true;
    }
    _storyVariables[_draftKey] = [...pending, code];
    notifyListeners();
    await _persistChapter();
    return true;
  }

  Future<void> resolveBook(String code, {required bool send}) async {
    final pending = pendingBooks;
    if (!pending.contains(code)) return;
    if (send) {
      _storyVariables[_draftKey] = pending..remove(code);
      await _postBook(code);
    } else {
      _storyVariables[_draftKey] = pending..remove(code);
      notifyListeners();
      await _persistChapter();
    }
  }

  /// Only the currently pending story options can accept external input.
  /// URLs never carry node IDs, free-form replies, or state changes.
  Future<bool> applyWebsiteLink(String raw) async {
    final uri = Uri.tryParse(raw);
    final node = pendingChoice;
    if (uri == null ||
        uri.scheme != 'yishijie' ||
        uri.host != 'library' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        node == null ||
        reachedBe ||
        isSignalLocked ||
        _chapterCompleted) {
      return false;
    }
    final action = '${uri.host}${uri.path}';
    for (final option in node.options) {
      if (option.externalAction != action ||
          option.next == null ||
          !_story!.nodes.containsKey(option.next)) {
        continue;
      }
      if (option.externalOnce &&
          _choiceHistory.any(
            (entry) =>
                entry.choiceNodeId == node.id &&
                entry.chosenText == option.text,
          )) {
        return false;
      }
      await _commitChoice(option);
      return true;
    }
    return false;
  }

  String _activeContactName = '未知用户';
  String get activeContactName => _activeContactName;

  bool _isTyping = false;
  bool get isTyping => _isTyping;

  String _typingSpeaker = 'unknown';
  String get typingSpeaker => _typingSpeaker;

  String? _playerName;
  String? get playerName => _playerName;
  bool _disposed = false;
  Future<void> setPlayerName(String name) async {
    if (name.trim().isEmpty) return;
    await _storage.savePlayerName(name.trim());
    _playerName = name.trim();
    notifyListeners();
  }

  Future<void> _loadSystemPlayerName() async {
    final name = await _systemName();
    if (_disposed || name == null || _playerName != null) return;
    _playerName = name;
    notifyListeners();
  }

  Future<String?> _systemName() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final name = (await const MethodChannel(
        'yishijie/profile',
      ).invokeMethod<String>('userName'))?.trim();
      if (name == null ||
          {'', 'Owner', 'User', '机主', '用户', '所有者', '主人'}.contains(name)) {
        return null;
      }
      return name;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  String? _playerAvatar;
  String? get playerAvatar => _playerAvatar;
  Future<void> setPlayerAvatar(String? value) async {
    await _storage.savePlayerAvatar(value);
    _playerAvatar = value;
    notifyListeners();
  }

  /// True once Miko reveals her identity in Chapter 1 (or in later chapters),
  /// unlocking the original game's silhouette backgrounds on home & chat screens.
  bool get isOriginalThemeUnlocked =>
      _unlockedGallery.contains('S1-01') ||
      _completedChapters.contains('chapter_01') ||
      (_activeChapter != null && _activeChapter!.id != 'chapter_01') ||
      _activeContactName != '未知用户';

  int get effectiveMikoAvatarIndex {
    if (_settings.developerMode &&
        _settings.mikoAvatarIndex >= 1 &&
        _settings.mikoAvatarIndex <= 8) {
      return _settings.mikoAvatarIndex;
    }
    return 1;
  }

  int? _waitResumeAtMs;
  String? _waitNextNodeId;
  String? _waitLabel;
  bool get isWaiting => _waitResumeAtMs != null;
  String get waitLabel => _waitLabel ?? '对方已下线';

  int get remainingWaitSeconds {
    if (_waitResumeAtMs == null) return 0;
    final diff = _waitResumeAtMs! - DateTime.now().millisecondsSinceEpoch;
    return diff <= 0 ? 0 : (diff / 1000).ceil();
  }

  static const int maxSignalBars = 4;
  int _signalBars = maxSignalBars;
  int get signalBars => _signalBars;
  bool get isSignalLocked => _signalBars <= 0;

  /// True when replaying a chapter already stored in Memories; protects live signal bars.
  bool get isMemoryReplayMode =>
      _activeChapter != null && _completedChapters.contains(_activeChapter!.id);

  /// The next unlocked chapter immediately following the active chapter, if any.
  ChapterMeta? get nextChapterAfterActive {
    final curId = _activeChapter?.id;
    if (curId == null) return null;
    final idx = _chapters.indexWhere((c) => c.id == curId);
    if (idx < 0 || idx + 1 >= _chapters.length) return null;
    final next = _chapters[idx + 1];
    return isChapterUnlocked(next.id) ? next : null;
  }

  int _signalDropSeq = 0;
  int _signalDropFrom = maxSignalBars;
  int _signalDropTo = maxSignalBars;
  int get signalDropSeq => _signalDropSeq;
  int get signalDropFrom => _signalDropFrom;
  int get signalDropTo => _signalDropTo;
  int _ch2ClearNoticeSeq = 0;
  int get ch2ClearNoticeSeq => _ch2ClearNoticeSeq;

  bool _reachedBe = false;
  bool get reachedBe => _reachedBe;
  String? _beTitle;
  String? get beTitle => _beTitle;
  String? _lastBeNodeId;

  bool get hasSurvivableChoiceInHistory {
    final story = _story;
    if (story == null) return false;
    return _choiceHistory.any((e) => story.isNodeSurvivable(e.choiceNodeId));
  }

  bool _chapterCompleted = false;
  bool get chapterCompleted => _chapterCompleted;

  String? _lastBannerText;
  int _bannerSeq = 0;
  String? get lastBannerText => _lastBannerText;
  int get bannerSeq => _bannerSeq;

  int _runToken = 0;
  final _chapterWrites = StoryQueue();
  late final _reminders = StoryReminders(
    _notifications.cancelScheduledOnlineNotification,
  );

  int _interruptPlayback() {
    final token = ++_runToken;
    _resetEffects();
    _stopWaitTicker();
    _stopChoiceTimer();
    _isTyping = false;
    unawaited(_reminders.cancel());
    return token;
  }

  Timer? _waitTicker;
  Timer? _choiceTimer;
  int? _choiceDeadlineMs;
  int _choiceTotalTimeoutSec = 0;
  final Map<String, dynamic> _storyVariables = {};
  Set<String> _chapterGlobalKeys = {};
  final Map<String, dynamic> _globalVariables = {};
  List<SignalTraceRecord> _signalTraces = [];
  List<CustomCharacter> _customCharacters = [];
  List<CustomImageAsset> _customImages = [];

  @override
  Map<String, dynamic> get storyVariables => _storyVariables;

  @override
  Map<String, dynamic> get globalVariables => _globalVariables;

  List<SignalTraceRecord> get signalTraces => List.unmodifiable(_signalTraces);
  List<CustomCharacter> get customCharacters =>
      List.unmodifiable(_customCharacters);
  List<CustomImageAsset> get customImages => List.unmodifiable(_customImages);

  CustomCharacter? findCustomCharacter(String idOrName) {
    for (final c in _customCharacters) {
      if (c.id == idOrName || c.displayName == idOrName) return c;
    }
    return null;
  }

  String resolveImageSource(String rawAssetOrId) {
    if (rawAssetOrId.startsWith('custom_img:')) {
      final id = rawAssetOrId.substring('custom_img:'.length);
      for (final img in _customImages) {
        if (img.id == id) return img.source;
      }
    }
    return rawAssetOrId;
  }

  Future<void> upsertCustomCharacter(CustomCharacter item) async {
    final idx = _customCharacters.indexWhere((c) => c.id == item.id);
    if (idx >= 0) {
      _customCharacters[idx] = item;
    } else {
      _customCharacters.add(item);
    }
    await _storage.saveCustomCharacters(_customCharacters);
    notifyListeners();
  }

  Future<void> deleteCustomCharacter(String id) async {
    _customCharacters.removeWhere((c) => c.id == id);
    await _storage.saveCustomCharacters(_customCharacters);
    notifyListeners();
  }

  Future<void> upsertCustomImage(CustomImageAsset item) async {
    final idx = _customImages.indexWhere((i) => i.id == item.id);
    if (idx >= 0) {
      _customImages[idx] = item;
    } else {
      _customImages.add(item);
    }
    await _storage.saveCustomImages(_customImages);
    notifyListeners();
  }

  Future<void> deleteCustomImage(String id) async {
    _customImages.removeWhere((i) => i.id == id);
    await _storage.saveCustomImages(_customImages);
    notifyListeners();
  }

  void _rebuildDictionaryIndex() {
    final merged = <DictionaryEntry>[..._baseDictionary, ..._customDictionary];
    _dictionary = merged;
    _cachedDictChapterId = null;
    _cachedChapterDict = const [];
    _dictByTerm
      ..clear()
      ..addEntries(merged.map((d) => MapEntry(d.term, d)));
  }

  Future<void> upsertCustomDictionary(DictionaryEntry entry) async {
    final idx = _customDictionary.indexWhere((d) => d.term == entry.term);
    if (idx >= 0) {
      _customDictionary[idx] = entry;
    } else {
      _customDictionary.add(entry);
    }
    _rebuildDictionaryIndex();
    await _storage.saveCustomDictionary(_customDictionary);
    notifyListeners();
  }

  Future<void> deleteCustomDictionary(String term) async {
    _customDictionary.removeWhere((d) => d.term == term);
    _rebuildDictionaryIndex();
    await _storage.saveCustomDictionary(_customDictionary);
    notifyListeners();
  }

  Future<void> markSignalTracesRead() async {
    if (!_hasUnreadSignalTraces) return;
    _hasUnreadSignalTraces = false;
    await _storage.setHasUnreadSignalTraces(false);
    notifyListeners();
  }

  @override
  dynamic readVariable(String name) {
    if (name.startsWith('global.')) {
      return _globalVariables[name];
    }
    return _storyVariables[name];
  }

  @override
  Future<void> writeVariable(String name, dynamic value) async {
    final token = _runToken;
    if (name.startsWith('global.')) {
      _globalVariables[name] = value;
      await _storage.saveGlobalVariables(_globalVariables);
      if (token != _runToken) return;
    } else {
      _storyVariables[name] = value;
    }
    notifyListeners();
  }

  Future<void> deleteVariable(String name) async {
    if (name.startsWith('global.')) {
      _globalVariables.remove(name);
      await _storage.saveGlobalVariables(_globalVariables);
    } else {
      _storyVariables.remove(name);
    }
    notifyListeners();
  }

  @override
  Future<void> recordSignalTrace({
    required String nodeId,
    required String traceId,
    required String title,
    required String category,
    required String mode,
    required String text,
    required String asset,
  }) async {
    final token = _runToken;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final chId = _activeChapter?.id ?? 'unknown';
    final chTitle = _activeChapter?.title ?? '未知章节';
    final echo = SignalTraceEcho(
      chapterId: chId,
      chapterTitle: chTitle,
      text: text.isNotEmpty ? text : title,
      timestampMs: nowMs,
      asset: asset,
    );

    final idx = _signalTraces.indexWhere((t) => t.id == traceId);
    bool isCallback = false;
    if (idx >= 0) {
      final existing = _signalTraces[idx];
      final dup = existing.entries.any(
        (e) => e.chapterId == chId && e.text == echo.text,
      );
      if (!dup) {
        final nextEntries = [...existing.entries, echo];
        isCallback = mode == 'echo' || nextEntries.length > 1;
        _signalTraces[idx] = existing.copyWith(
          title: title.isNotEmpty ? title : existing.title,
          category: category.isNotEmpty ? category : existing.category,
          status: isCallback ? 'linked' : existing.status,
          entries: nextEntries,
          updatedAtMs: nowMs,
        );
      } else {
        return;
      }
    } else {
      isCallback = mode == 'echo';
      _signalTraces.insert(
        0,
        SignalTraceRecord(
          id: traceId,
          title: title,
          category: category,
          status: isCallback ? 'linked' : 'pending',
          entries: [echo],
          updatedAtMs: nowMs,
        ),
      );
    }

    await _storage.saveSignalTraces(_signalTraces);
    if (token != _runToken) return;
    _hasUnreadSignalTraces = true;
    await _storage.setHasUnreadSignalTraces(true);
    if (token != _runToken) return;
    emitSystemMessage(
      nodeId,
      isCallback ? '检测到历史信号照应 · $title' : '终端已归档线索 · $title',
    );
    _emitBanner(isCallback ? '信号档案已更新跨章照应：$title' : '已收录信号档案：$title');
    notifyListeners();
  }

  Future<void> clearSignalTraces() async {
    _signalTraces = [];
    await _storage.saveSignalTraces(_signalTraces);
    notifyListeners();
  }

  String exportSaveCode() => _storage.exportSaveCode();

  Uint8List exportSaveJsonBytes() => _storage.exportSaveJsonBytes();

  Future<Uint8List> exportSaveZipBytes() => _storage.exportSaveZipBytes();

  Future<SaveBackupPreview> inspectSaveBytes(Uint8List bytes) =>
      _storage.inspectSaveBytes(bytes);

  Future<int> importSaveBytes(Uint8List bytes) async {
    final chapterCount = await _storage.importSaveBytes(bytes);
    return _reloadAfterImport(chapterCount);
  }

  Future<int> importSaveCode(String rawCode) async {
    final chapterCount = await _storage.importSaveCode(rawCode);
    return _reloadAfterImport(chapterCount);
  }

  Future<int> _reloadAfterImport(int chapterCount) async {
    _settings = _storage.loadSettings();
    _unlockedDict = _storage.loadUnlockedDictionary();
    _unlockedGallery = _storage.loadUnlockedGallery();
    _completedChapters = _storage.loadCompletedChapters();
    _moments = _storage.loadMoments();
    _seenMoments = _storage.loadSeenMoments();
    await _migrateLegacyMediaAssets();
    _signalBars = _storage.loadSignalBars(defaultBars: maxSignalBars);
    _globalVariables
      ..clear()
      ..addAll(_storage.loadGlobalVariables());
    _signalTraces = _storage.loadSignalTraces();
    _customCharacters = _storage.loadCustomCharacters();
    _customImages = _storage.loadCustomImages();
    _customDictionary = _storage.loadCustomDictionary();
    _rebuildDictionaryIndex();
    _hasUnreadSignalTraces = _storage.hasUnreadSignalTraces();
    _storyVariables.clear();

    final savedChapterId = _storage.getActiveChapterId(
      fallback: initialChapterId,
    );
    final target = _chapters.firstWhere(
      (c) =>
          c.id == savedChapterId && (isSignalLocked || isChapterUnlocked(c.id)),
      orElse: () => _chapters.first,
    );
    await openChapter(target.id);

    if (isSignalLocked) {
      unawaited(_audio.setDeadBgmLocked(true));
    } else {
      unawaited(_audio.setDeadBgmLocked(false));
      unawaited(
        _audio.syncBgm(
          enabled: _settings.bgmEnabled,
          oldBgm: _settings.oldBgm,
          volume: _settings.bgmVolume,
        ),
      );
    }
    _emitBanner('聊天记录已恢复（含 $chapterCount 段通讯记录）');
    notifyListeners();
    return chapterCount;
  }

  int? get choiceRemainingSec {
    final dl = _choiceDeadlineMs;
    if (dl == null || pendingChoice == null) return null;
    final left = ((dl - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
    return left < 0 ? 0 : left;
  }

  int get choiceTotalTimeoutSec => _choiceTotalTimeoutSec;

  void _stopChoiceTimer() {
    _fieldTimer?.cancel();
    _choiceTimer?.cancel();
    _choiceTimer = null;
    _choiceDeadlineMs = null;
    _choiceTotalTimeoutSec = 0;
  }

  void _startChoiceTimer(StoryNode choiceNode, int token) {
    _stopChoiceTimer();
    if (choiceNode.timeoutSec <= 0) return;
    _choiceTotalTimeoutSec = choiceNode.timeoutSec;
    _choiceDeadlineMs =
        DateTime.now().millisecondsSinceEpoch + choiceNode.timeoutSec * 1000;
    _choiceTimer = Timer.periodic(const Duration(milliseconds: 250), (t) {
      if (token != _runToken || pendingChoice?.id != choiceNode.id) {
        _stopChoiceTimer();
        return;
      }
      final left = choiceRemainingSec ?? 0;
      if (left <= 0) {
        _stopChoiceTimer();
        unawaited(_commitChoice(null, timedOut: choiceNode));
      } else {
        notifyListeners();
      }
    });
  }

  @override
  void emitSystemMessage(String nodeId, String text) {
    _messages.add(
      ChatMessage(
        id: '${nodeId}_sys_${_messages.length}',
        kind: ChatMessageKind.system,
        speaker: 'system',
        text: text,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  void emitSystemBanner(String text) => _emitBanner(text);

  @override
  Future<void> triggerSystemNotification(String title, String body) async {
    await _notifications.showMessageNotification(
      title: title,
      body: body,
      playSound: _settings.notifyEnabled,
    );
  }

  @override
  Future<EffectResult> invokeStoryEffect(String id) => _effects.invoke(id);

  Future<EffectResult> _sendPulse(PulseKind kind) =>
      _feedback.send(kind, enabled: _settings.storyHaptics);

  // Preserve the existing overlay's paired impact + vibration. A previously
  // opened overlay must not buzz after a rewind or chapter switch.
  void Function(bool) signalFeedbackForCurrentRun() {
    final token = _runToken;
    return (heavy) {
      if (token != _runToken) return;
      unawaited(_sendPulse(heavy ? PulseKind.heavy : PulseKind.medium));
      if (heavy) unawaited(_sendPulse(PulseKind.vibration));
    };
  }

  Timer? _interference;
  bool get signalInterference => _interference != null;

  EffectResult _showInterference() {
    _interference?.cancel();
    _interference = Timer(const Duration(milliseconds: 1200), () {
      _interference = null;
      notifyListeners();
    });
    notifyListeners();
    return EffectResult.done;
  }

  void _resetEffects() {
    _effects.cancelPending();
    _interference?.cancel();
    _interference = null;
  }

  @override
  Future<void> triggerSignalGlitchDrop() async {
    final token = _runToken;
    if (isMemoryReplayMode) return;
    final prev = _signalBars;
    _signalBars = (_signalBars - 1).clamp(0, maxSignalBars);
    final chId = _activeChapter?.id;
    if (chId != null) {
      await _storage.saveChapterSignalBars(chId, _signalBars);
      if (token != _runToken) return;
    }
    _signalDropFrom = prev;
    _signalDropTo = _signalBars;
    _signalDropSeq++;
    unawaited(
      _audio.playSignalDrop(
        enabled: _settings.notifyEnabled,
        volume: _settings.notifyVolume,
      ),
    );
    notifyListeners();
  }

  @override
  Future<void> controlAudio(String actionType, String param) async {
    if (actionType == 'bgm_stop') {
      unawaited(
        _audio.syncBgm(
          enabled: false,
          oldBgm: _settings.oldBgm,
          volume: 0.0,
        ),
      );
    } else if (actionType == 'bgm_play') {
      final useOld = param == 'oldBgm';
      unawaited(
        _audio.syncBgm(
          enabled: _settings.bgmEnabled,
          oldBgm: useOld,
          volume: _settings.bgmVolume,
        ),
      );
    } else if (actionType == 'sfx') {
      if (param == 'signal_drop') {
        unawaited(
          _audio.playSignalDrop(
            enabled: _settings.notifyEnabled,
            volume: _settings.notifyVolume,
          ),
        );
      } else if (param == 'signal_zero') {
        unawaited(
          _audio.playSignalZero(
            enabled: _settings.notifyEnabled,
            volume: _settings.notifyVolume,
          ),
        );
      } else {
        unawaited(
          _audio.playMessageNotify(
            enabled: _settings.notifyEnabled,
            volume: _settings.notifyVolume,
          ),
        );
      }
    }
  }

  final math.Random _rng = math.Random();
  String _lastSentText = '';

  Future<void> reloadChapters() async {
    _chapters = await _repo.loadManifest();
    notifyListeners();
  }

  bool _launchPending = false;

  void startLaunchScan() {
    if (!_launchPending || !_settings.sfxEnabled) return;
    final scan = hasSeenLaunch ? 'short' : 'full';
    unawaited(
      _audio.playLaunchEffect(
        isSignalLocked ? '${scan}_lost' : scan,
        volume: _settings.sfxVolume,
      ),
    );
  }

  void finishLaunchAudio() {
    if (!_launchPending) return;
    _launchPending = false;
    unawaited(_audio.finishLaunch());
  }

  Future<void> init({bool withLaunch = false}) async {
    if (_initialized) return;
    _launchPending = withLaunch && !isDraftPlaytest;
    if (_launchPending) _audio.beginLaunch();
    await _storage.init();
    _playerAvatar = _storage.playerAvatar;
    _playerName = _storage.playerName;
    if (_playerName == null) {
      unawaited(_loadSystemPlayerName());
    }
    _settings = _storage.loadSettings();
    if (_launchPending && _settings.sfxEnabled) {
      unawaited(_audio.playLaunchEffect('sweep', volume: _settings.sfxVolume));
    }
    await _notifications.init();
    _chapters = await _repo.loadManifest();
    _baseDictionary = await _repo.loadDictionary();
    _customDictionary = _storage.loadCustomDictionary();
    _rebuildDictionaryIndex();
    _gallery = await _repo.loadGallery();

    _unlockedDict = _storage.loadUnlockedDictionary();
    _unlockedGallery = _storage.loadUnlockedGallery();
    _completedChapters = _storage.loadCompletedChapters();
    _moments = _storage.loadMoments();
    _seenMoments = _storage.loadSeenMoments();
    await _migrateLegacyMediaAssets();
    _signalBars = _storage.loadSignalBars(defaultBars: maxSignalBars);
    _globalVariables
      ..clear()
      ..addAll(_storage.loadGlobalVariables());
    _signalTraces = _storage.loadSignalTraces();
    _hasUnreadSignalTraces = _storage.hasUnreadSignalTraces();
    _customCharacters = _storage.loadCustomCharacters();
    _customImages = _storage.loadCustomImages();

    final savedChapterId = _storage.getActiveChapterId(fallback: 'chapter_01');
    final target = _chapters.firstWhere(
      (c) =>
          c.id == savedChapterId && (isSignalLocked || isChapterUnlocked(c.id)),
      orElse: () => _chapters.first,
    );

    await openChapter(target.id);
    await _checkHolidayEasterEgg();
    _initialized = true;
    notifyListeners();

    // Never block startup on browser autoplay policy
    if (isSignalLocked) {
      unawaited(_audio.setDeadBgmLocked(true));
    } else {
      unawaited(
        _audio.syncBgm(
          enabled: _settings.bgmEnabled,
          oldBgm: _settings.oldBgm,
          volume: _settings.bgmVolume,
        ),
      );
    }
  }

  DictionaryEntry? findDictionaryTerm(String term) => _dictByTerm[term];

  List<DictionaryEntry> dictionaryForCurrentChapter() {
    final cid = _activeChapter?.id;
    if (cid == null) return const [];
    if (_cachedDictChapterId == cid) return _cachedChapterDict;
    final list = _dictionary
        .where((d) => d.chapterId == cid || d.chapterId.isEmpty)
        .toList(growable: false);
    _cachedDictChapterId = cid;
    _cachedChapterDict = list;
    return list;
  }

  bool isChapterUnlocked(String chapterId) {
    if (isDraftPlaytest) return _repo.drafts.containsKey(chapterId);
    if (_settings.unlockAllChapters) return true;
    final idx = _chapters.indexWhere((c) => c.id == chapterId);
    if (idx <= 0) return true; // Chapter 1 is always unlocked
    final prevId = _chapters[idx - 1].id;
    return _completedChapters.contains(prevId) ||
        _completedChapters.contains(chapterId);
  }

  Future<void> markMomentsAsRead() async {
    bool changed = false;
    for (final m in _moments) {
      if (_seenMoments.add(m.id)) changed = true;
    }
    if (changed) {
      await _storage.saveSeenMoments(_seenMoments);
      notifyListeners();
    }
  }

  Future<void> toggleMomentLike(String momentId) async {
    final idx = _moments.indexWhere((m) => m.id == momentId);
    if (idx < 0) return;
    final cur = _moments[idx];
    _moments[idx] = cur.copyWith(liked: !cur.liked);
    await _storage.saveMoments(_moments);
    notifyListeners();
  }

  Future<void> addMomentComment(
    String momentId,
    String playerText, {
    String? mikoAutoReply,
  }) async {
    final idx = _moments.indexWhere((m) => m.id == momentId);
    if (idx < 0) return;
    final trimmed = playerText.trim();
    if (trimmed.isEmpty) return;

    unawaited(
      _audio.playMessageSend(
        enabled: _settings.sfxEnabled,
        volume: _settings.sfxVolume,
      ),
    );

    final cur = _moments[idx];
    if (cur.comments.any((c) => c.author == '我')) return;
    final nextComments = List<MomentComment>.from(cur.comments)
      ..add(
        MomentComment(
          author: '我',
          text: trimmed,
          timestampMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    _moments[idx] = cur.copyWith(comments: nextComments);
    await _storage.saveMoments(_moments);
    notifyListeners();

    // Miko replies naturally after a short pause (like original Moments interaction)
    final reply = mikoAutoReply ?? _pickMikoMomentReply(trimmed);
    Future<void>.delayed(const Duration(milliseconds: 1400), () async {
      final i2 = _moments.indexWhere((m) => m.id == momentId);
      if (i2 < 0) return;
      final latest = _moments[i2];
      final updated = List<MomentComment>.from(latest.comments)
        ..add(
          MomentComment(
            author: 'Miko',
            text: reply,
            timestampMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      _moments[i2] = latest.copyWith(comments: updated);
      await _storage.saveMoments(_moments);
      notifyListeners();
    });
  }

  String _pickMikoMomentReply(String playerText) {
    if (playerText.contains('小心') || playerText.contains('安全')) {
      return '放心啦，我会注意安全的～有情况第一时间找你！';
    }
    if (playerText.contains('好看') ||
        playerText.contains('赞') ||
        playerText.contains('不错')) {
      return '嘿嘿，我也觉得拍得超有感觉的！';
    }
    if (playerText.contains('吃') || playerText.contains('蛋糕')) {
      return '哼哼，等有空一定请你吃～';
    }
    if (playerText.contains('？') || playerText.contains('?')) {
      return '详细情况回聊天框跟你说！';
    }
    return '哈哈被你看到了～记得随时看消息哦！';
  }

  ChapterSaveState? peekChapterSave(String chapterId) =>
      _storage.loadChapterSave(chapterId);

  void _rememberChoice(StoryNode choice, String text) {
    _choiceHistory.add(
      ChoiceHistoryEntry(
        choiceNodeId: choice.id,
        chosenText: text,
        messageCountBefore: _messages.length,
        checkpoint: captureMemory(
          chapterId: _activeChapter!.id,
          variables: _storyVariables,
          globals: _globalVariables,
          keys: _chapterGlobalKeys,
          traces: _signalTraces,
        ),
      ),
    );
  }

  Future<void> _restoreChapterMemory(StoryChoiceCheckpoint? checkpoint) async {
    final token = _runToken;
    final chapterId = _activeChapter!.id;
    _storyVariables
      ..clear()
      ..addAll(checkpoint?.storyVariables ?? const {});
    _globalVariables.removeWhere((key, _) => _chapterGlobalKeys.contains(key));
    _globalVariables.addAll(checkpoint?.chapterGlobals ?? const {});

    final restored = restoreTraces(chapterId, _signalTraces, checkpoint);
    if (restored != null) _signalTraces = restored;
    await _storage.saveGlobalVariables(_globalVariables);
    if (token != _runToken) return;
    if (restored != null) {
      await _storage.saveSignalTraces(_signalTraces);
      if (token != _runToken) return;
      if (_signalTraces.isEmpty) {
        _hasUnreadSignalTraces = false;
        await _storage.setHasUnreadSignalTraces(false);
        if (token != _runToken) return;
      }
    }
  }

  Future<void> openChapter(String chapterId, {bool restart = false}) async {
    if (isDraftPlaytest && !_repo.drafts.containsKey(chapterId)) return;
    final meta = _chapters.firstWhere(
      (c) => c.id == chapterId,
      orElse: () => _chapters.first,
    );

    // Cancel any running playback loop cleanly
    final token = _interruptPlayback();
    _currentNodeId = null;
    _waitResumeAtMs = null;
    _waitNextNodeId = null;
    _waitLabel = null;
    await _chapterWrites.enqueue(() => _storage.setActiveChapterId(meta.id));
    if (token != _runToken) return;
    final loaded = await _repo.loadStory(meta);
    if (token != _runToken) return;
    _activeChapter = meta;
    _story = loaded;
    _chapterGlobalKeys = {
      for (final node in _story!.nodes.values)
        if ((node.type == 'set_var' || node.type == 'trace') &&
            node.varName.startsWith('global.'))
          node.varName,
    };
    _storyVariables.clear();

    // Signal bars are isolated per chapter; completed chapters in memory replay
    // always stay at full signal and never degrade.
    _signalBars = _completedChapters.contains(meta.id)
        ? maxSignalBars
        : _storage.loadChapterSignalBars(meta.id, defaultBars: maxSignalBars);
    if (isSignalLocked) {
      unawaited(_audio.setDeadBgmLocked(true));
    } else {
      unawaited(_audio.setDeadBgmLocked(false));
      if (_initialized) {
        unawaited(
          _audio.syncBgm(
            enabled: _settings.bgmEnabled,
            oldBgm: _settings.oldBgm,
            volume: _settings.bgmVolume,
          ),
        );
      }
    }

    if (restart) {
      await _chapterWrites.enqueue(() => _storage.clearChapterSave(meta.id));
      if (token != _runToken) return;
      await _restoreChapterMemory(null);
      if (token != _runToken) return;
    }

    final saved = restart ? null : _storage.loadChapterSave(meta.id);
    final remade = meta.id == 'chapter_01' || meta.id == 'chapter_02';
    if (saved != null) {
      _messages = [
        for (final msg in saved.messages)
          if (msg.imageId == 'S2-01' || msg.asset == 'assets/photo/S2-01.webp')
            ChatMessage(
              id: msg.id,
              kind: msg.kind,
              speaker: msg.speaker,
              speakerDisplay: msg.speakerDisplay,
              text: msg.text,
              asset: 'assets/photo/S2-NEW-02.webp',
              imageId: 'S2-NEW-02',
              timestampMs: msg.timestampMs,
              mediaType: msg.mediaType,
              effect: msg.effect,
              fallbackText: msg.fallbackText,
            )
          else
            msg,
      ];
      _choiceHistory = List.of(saved.choiceHistory);
      if (remade) {
        _choiceHistory.removeWhere(
          (turn) => loaded.nodes[turn.choiceNodeId]?.type != 'choice',
        );
      }
      _currentNodeId = saved.currentNodeId;
      _activeContactName = saved.activeContactName;
      _waitResumeAtMs = saved.waitResumeAtMs;
      _waitNextNodeId = saved.waitNextNodeId;
      _waitLabel = saved.waitLabel;
      _reachedBe = saved.reachedBe;
      _beTitle = saved.beTitle;
      _chapterCompleted = saved.completed;
      _storyVariables.addAll(saved.storyVariables);
      _typingSpeaker = meta.id == 'chapter_01' && _activeContactName == '未知用户'
          ? 'unknown'
          : 'miko';
    } else {
      _messages = [];
      _choiceHistory = [];
      _currentNodeId = _story!.entryNode;
      _activeContactName = meta.id == 'chapter_01' ? '未知用户' : 'Miko';
      _typingSpeaker = meta.id == 'chapter_01' ? 'unknown' : 'miko';
      _waitResumeAtMs = null;
      _waitNextNodeId = null;
      _waitLabel = null;
      _reachedBe = false;
      _beTitle = null;
      _chapterCompleted = false;
    }

    notifyListeners();

    if (_waitResumeAtMs != null) {
      _resumeOrTickWait(token);
      return;
    }

    // A removed scene can leave an older save pointing between two choices.
    if (saved != null &&
        !_chapterCompleted &&
        !_reachedBe &&
        _currentNodeId != null &&
        !loaded.nodes.containsKey(_currentNodeId) &&
        remade &&
        _legacyOnlineNode(loaded, _currentNodeId!) == null) {
      if (_choiceHistory.isNotEmpty) {
        await rewindToLastChoice();
        return;
      }
      final previous = _messages.reversed
          .map((message) => message.id.replaceFirst(RegExp(r'_\d+$'), ''))
          .firstWhere(loaded.nodes.containsKey, orElse: () => loaded.entryNode);
      _currentNodeId = loaded.nodes[previous]?.next ?? previous;
      _emitBanner('剧情已更新，已接回最近的通讯');
    }

    _resumeStoryOrChoice(token);
  }

  // Retain the original offline deadline and online bubble for pre-remake saves.
  StoryNode? _legacyOnlineNode(StoryGraph story, String id) {
    if (story.id != 'chapter_02') return null;
    final next = switch (id) {
      'n_0857' => 'ch2_d2_rm_lookup',
      'n_1052' || 'n_1057' => 'ch2_d2_r2_shift_arrive',
      'n_1247' => 'ch2_d2_shortcut_b2',
      'n_1931' => 'ch2_d3_wrong_book_2',
      _ => null,
    };
    if (next == null || !story.nodes.containsKey(next)) return null;
    return StoryNode(
      id: id,
      type: 'message',
      side: 'system',
      speaker: 'system',
      text: '对方已上线',
      next: next,
    );
  }

  void _resumeStoryOrChoice(int token) {
    if (token != _runToken || _reachedBe || _chapterCompleted) return;
    final choice = pendingChoice;
    if (choice == null) {
      unawaited(_runLoop(token));
    } else {
      _startChoiceTimer(choice, token);
      _waitForBook(token);
    }
  }

  Future<void> selectChoice(ChoiceOption option) async {
    if (option.externalAction.isNotEmpty) return;
    await _commitChoice(option);
  }

  // Claim manual, website and timer inputs before the first await.
  Future<void> _commitChoice(
    ChoiceOption? option, {
    StoryNode? timedOut,
    bool alreadySent = false,
  }) async {
    final choiceNode = pendingChoice;
    if (choiceNode == null) return;
    if (option == null) {
      if (!identical(choiceNode, timedOut)) return;
    } else if (!choiceNode.options.contains(option)) {
      return;
    }
    _stopChoiceTimer();
    final token = ++_runToken;
    final text = option?.text ?? '未及时回复';
    final sticker = option?.sticker ?? '';
    final suffix = option == null ? 'timeout' : 'reply';
    if (choiceNode.id == _lookup && libraryCopies.containsKey(text)) {
      final inbox = _inbox..remove(text);
      _storyVariables.remove(_inboxKey);
      final remaining = pendingBooks..remove(text);
      _storyVariables.remove(_draftKey);
      _rememberChoice(choiceNode, text);
      if (text != '00091376' && inbox.isNotEmpty) {
        _storyVariables[_inboxKey] = inbox;
      }
      if (text != '00091376' && remaining.isNotEmpty) {
        _storyVariables[_draftKey] = remaining;
      }
      // Old saves have a choice history but no per-copy marker.
      if (_choiceHistory
              .where((e) => e.choiceNodeId == _lookup && e.chosenText == text)
              .length >
          1) {
        _storyVariables['ch2_checked_$text'] = true;
      }
    } else {
      _rememberChoice(choiceNode, text);
    }
    if (!alreadySent) {
      _messages.add(
        ChatMessage(
          id: '${choiceNode.id}_${suffix}_${_messages.length}',
          kind: option == null ? ChatMessageKind.system : ChatMessageKind.right,
          speaker: option == null ? 'system' : 'player',
          text: text,
          asset: sticker,
          mediaType: sticker.isNotEmpty ? 'sticker' : '',
          timestampMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }
    if (option == null) {
      _currentNodeId =
          choiceNode.timeoutNext ?? choiceNode.options.lastOrNull?.next;
      unawaited(invokeStoryEffect(StoryEffects.pulse));
    } else {
      _currentNodeId = option.next;
      _lastSentText = text;
      if (!alreadySent) {
        unawaited(
          _audio.playMessageSend(
            enabled: _settings.sfxEnabled,
            volume: _settings.sfxVolume,
          ),
        );
      }
    }
    await _persistChapter();
    if (token != _runToken) return;
    notifyListeners();
    unawaited(_runLoop(token));
  }

  Future<void> rewindToLastChoice() async {
    if (_reachedBe) {
      await rewindFromBe();
      return;
    }
    if (_choiceHistory.isEmpty || _story == null) return;
    final token = _interruptPlayback();

    final last = _choiceHistory.removeLast();
    if (last.messageCountBefore <= _messages.length) {
      _messages = _messages.sublist(0, last.messageCountBefore);
    }
    _currentNodeId = last.choiceNodeId;
    _waitResumeAtMs = null;
    _waitNextNodeId = null;
    _waitLabel = null;
    _reachedBe = false;
    _beTitle = null;
    _lastBeNodeId = null;
    _chapterCompleted = false;

    if (last.checkpoint != null) {
      await _restoreChapterMemory(last.checkpoint);
    }
    if (token != _runToken) return;
    await _persistChapter();
    if (token != _runToken) return;
    _emitBanner('已回溯至上一处选择');
    notifyListeners();
    _resumeStoryOrChoice(token);
  }

  /// Rewinds from a BE ending back to the last decisive choice that still has
  /// a survivable (non-BE) route, skipping any intermediate doomed choices.
  /// If no survivable choice exists in history (e.g. jumped directly into a BE
  /// sub-branch), falls back to the start of the current day (or chapter).
  Future<void> rewindFromBe() async {
    final story = _story;
    if (story == null || isSignalLocked) return;

    int decisiveIdx = -1;
    for (int i = _choiceHistory.length - 1; i >= 0; i--) {
      if (story.isNodeSurvivable(_choiceHistory[i].choiceNodeId)) {
        decisiveIdx = i;
        break;
      }
    }

    if (decisiveIdx >= 0) {
      final token = _interruptPlayback();

      final target = _choiceHistory[decisiveIdx];
      _choiceHistory = _choiceHistory.sublist(0, decisiveIdx);
      if (target.messageCountBefore <= _messages.length) {
        _messages = _messages.sublist(0, target.messageCountBefore);
      }
      _currentNodeId = target.choiceNodeId;
      _waitResumeAtMs = null;
      _waitNextNodeId = null;
      _waitLabel = null;
      _reachedBe = false;
      _beTitle = null;
      _lastBeNodeId = null;
      _chapterCompleted = false;

      if (target.checkpoint != null) {
        await _restoreChapterMemory(target.checkpoint);
      }
      if (token != _runToken) return;
      await _persistChapter();
      if (token != _runToken) return;
      _emitBanner('LINK RESTORED · 已重连');
      notifyListeners();
      _resumeStoryOrChoice(token);
      return;
    }

    // Fallback: jump to the beginning of the current day (or restart chapter)
    final day = story.dayForNode(_lastBeNodeId);
    if (day != null) {
      await jumpToDay(day);
      _emitBanner('SYNC · ${day.label}');
    } else if (_activeChapter != null) {
      await openChapter(_activeChapter!.id, restart: true);
      _emitBanner('LINK RESTORED · 已重连');
    }
  }

  int _selectDeadBgmTrack(String chapterId, String beNodeId) {
    int h = 0;
    for (final unit in '$chapterId:$beNodeId'.codeUnits) {
      h = (h * 31 + unit) & 0x7fffffff;
    }
    return (h % 4) + 1;
  }

  /// Developer-only recovery: restores current chapter's signal bars to full.
  Future<void> restoreSignalAndUnlock() async {
    _signalBars = maxSignalBars;
    final chId = _activeChapter?.id;
    if (chId != null) {
      await _storage.saveChapterSignalBars(chId, _signalBars);
    }
    await _storage.saveSignalBars(_signalBars);
    await _audio.setDeadBgmLocked(false);
    unawaited(
      _audio.syncBgm(
        enabled: _settings.bgmEnabled,
        oldBgm: _settings.oldBgm,
        volume: _settings.bgmVolume,
      ),
    );
    _emitBanner('跨次元信号已恢复满格（$maxSignalBars/$maxSignalBars），信道封锁已解除');
    notifyListeners();
  }

  Future<void> _migrateLegacyMediaAssets() async {
    bool momentsChanged = false;
    for (int i = 0; i < _moments.length; i++) {
      final m = _moments[i];
      if (m.id == 'chapter_02_n_0201' ||
          m.imageId == 'S2-01' ||
          m.asset == 'assets/photo/S2-01.webp') {
        if (m.imageId != 'S2-NEW-02' ||
            m.asset != 'assets/photo/S2-NEW-02.webp') {
          _moments[i] = MomentPost(
            id: m.id,
            chapterId: m.chapterId,
            speaker: m.speaker,
            text: m.text,
            imageId: 'S2-NEW-02',
            asset: 'assets/photo/S2-NEW-02.webp',
            timestampMs: m.timestampMs,
            liked: m.liked,
            comments: m.comments,
          );
          momentsChanged = true;
        }
      }
    }
    if (momentsChanged) {
      await _storage.saveMoments(_moments);
    }
    if (_unlockedGallery.remove('S2-01')) {
      _unlockedGallery.add('S2-NEW-02');
      await _storage.saveUnlockedGallery(_unlockedGallery);
    }
  }

  List<StoryNode> _orderedMomentsInStory(
    StoryGraph story, {
    String? beforeNodeId,
  }) {
    final nodes = story.nodes;
    if (story.entryNode.isEmpty || !nodes.containsKey(story.entryNode)) {
      return const [];
    }
    final dist = <String, int>{story.entryNode: 0};
    final predecessors = <String, List<String>>{};
    final queue = <String>[story.entryNode];
    for (int i = 0; i < queue.length; i++) {
      final u = queue[i];
      // Do not expand past targetNodeId so downstream cycles cannot leak back.
      if (beforeNodeId != null && u == beforeNodeId) continue;
      final node = nodes[u];
      if (node == null) continue;
      final outgoing = <String>[
        if (node.next != null) node.next!,
        if (node.trueNext != null) node.trueNext!,
        if (node.falseNext != null) node.falseNext!,
        if (node.timeoutNext != null) node.timeoutNext!,
        for (final opt in node.options)
          if (opt.next != null && opt.next!.isNotEmpty) opt.next!,
      ];
      for (final v in outgoing) {
        if (!nodes.containsKey(v)) continue;
        (predecessors[v] ??= []).add(u);
        if (!dist.containsKey(v)) {
          dist[v] = dist[u]! + 1;
          queue.add(v);
        }
      }
    }

    Set<String>? ancestors;
    if (beforeNodeId != null) {
      if (!nodes.containsKey(beforeNodeId)) return const [];
      ancestors = <String>{beforeNodeId};
      final backQueue = <String>[beforeNodeId];
      for (int i = 0; i < backQueue.length; i++) {
        final v = backQueue[i];
        for (final u in predecessors[v] ?? const <String>[]) {
          if (ancestors.add(u)) {
            backQueue.add(u);
          }
        }
      }
    }

    final result = <StoryNode>[];
    for (final node in nodes.values) {
      if (node.type != 'moment') continue;
      if (!dist.containsKey(node.id)) continue;
      if (beforeNodeId != null) {
        if (node.id == beforeNodeId || !ancestors!.contains(node.id)) continue;
      }
      result.add(node);
    }
    result.sort((a, b) {
      final cmp = dist[a.id]!.compareTo(dist[b.id]!);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return result;
  }

  Future<void> _unlockPrecedingMoments(
    StoryGraph story,
    String targetNodeId,
    int token,
  ) async {
    final pending = <(String chapterId, StoryNode node)>[];

    // 1. All moments from earlier chapters in story order (skipping test_sandbox)
    if (story.id != 'test_sandbox') {
      final currentIdx = _chapters.indexWhere((c) => c.id == story.id);
      if (currentIdx > 0) {
        for (int i = 0; i < currentIdx; i++) {
          final prevMeta = _chapters[i];
          if (prevMeta.id == 'test_sandbox') continue;
          try {
            final prevStory = await _repo.loadStory(prevMeta);
            if (token != _runToken) return;
            for (final node in _orderedMomentsInStory(prevStory)) {
              pending.add((prevMeta.id, node));
            }
          } catch (_) {
            // Skip unavailable chapters in partial draft/test repositories.
          }
        }
      }
    }

    // 2. All moments strictly before targetNodeId in the current chapter
    for (final node in _orderedMomentsInStory(story, beforeNodeId: targetNodeId)) {
      pending.add((story.id, node));
    }

    if (pending.isEmpty) return;

    bool galleryChanged = false;
    bool momentsChanged = false;
    int ts = DateTime.now().millisecondsSinceEpoch;

    for (final (chapterId, node) in pending) {
      if (node.imageId.isNotEmpty && node.asset.isNotEmpty) {
        if (_unlockedGallery.add(node.imageId)) {
          galleryChanged = true;
        }
      }
      final postId = '${chapterId}_${node.id}';
      final index = _moments.indexWhere((m) => m.id == postId);
      final previous = index < 0 ? null : _moments[index];
      final duplicate = previous == null &&
          _moments.any(
            (m) => m.imageId == node.imageId && m.text == node.text,
          );
      if (!duplicate &&
          (previous == null ||
              previous.imageId != node.imageId ||
              previous.asset != node.asset ||
              previous.text != node.text)) {
        final post = MomentPost(
          id: postId,
          chapterId: chapterId,
          speaker: node.speaker,
          text: node.text,
          imageId: node.imageId,
          asset: node.asset,
          timestampMs: previous?.timestampMs ?? ts++,
          liked: previous?.liked ?? false,
          comments: previous?.comments ?? const [],
        );
        if (previous == null) {
          _moments.insert(0, post);
        } else {
          _moments[index] = post;
        }
        momentsChanged = true;
      }
    }

    if (galleryChanged) {
      await _storage.saveUnlockedGallery(_unlockedGallery);
      if (token != _runToken) return;
    }
    if (momentsChanged) {
      await _storage.saveMoments(_moments);
      if (token != _runToken) return;
    }
  }

  Future<void> jumpToDay(DayMarker day) async {
    final story = _story;
    if (story == null) return;
    final token = _interruptPlayback();

    await _unlockPrecedingMoments(story, day.nodeId, token);
    if (token != _runToken) return;

    _messages = [
      ChatMessage(
        id: 'jump_${day.nodeId}_${DateTime.now().millisecondsSinceEpoch}',
        kind: ChatMessageKind.system,
        speaker: 'system',
        text: '— 已跳转至 ${day.label} —',
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      ),
    ];
    _choiceHistory = [];
    _currentNodeId = day.nodeId;
    _waitResumeAtMs = null;
    _waitNextNodeId = null;
    _waitLabel = null;
    _reachedBe = false;
    _beTitle = null;
    _chapterCompleted = false;

    await _persistChapter();
    if (token != _runToken) return;
    notifyListeners();
    unawaited(_runLoop(token));
  }

  Future<void> jumpToNode(
    String nodeId, {
    String? label,
    String? chosenOptionText,
    List<ChatMessage> previewMessages = const [],
  }) async {
    final story = _story;
    if (story == null || !story.nodes.containsKey(nodeId)) return;

    final token = _interruptPlayback();

    await _unlockPrecedingMoments(story, nodeId, token);
    if (token != _runToken) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final builtMessages = <ChatMessage>[
      ChatMessage(
        id: 'jump_${nodeId}_$nowMs',
        kind: ChatMessageKind.system,
        speaker: 'system',
        text: '— 已跳转至 ${label ?? nodeId} —',
        timestampMs: nowMs,
      ),
    ];

    for (int i = 0; i < previewMessages.length; i++) {
      final p = previewMessages[i];
      builtMessages.add(
        ChatMessage(
          id: 'jump_ctx_${nodeId}_${i}_$nowMs',
          kind: p.kind,
          speaker: p.speaker,
          speakerDisplay: p.speakerDisplay,
          text: p.text,
          timestampMs: nowMs,
        ),
      );
      if (p.speakerDisplay.isNotEmpty && p.speakerDisplay != '未知用户') {
        _activeContactName = p.speakerDisplay;
      }
    }

    if (chosenOptionText != null && chosenOptionText.isNotEmpty) {
      builtMessages.add(
        ChatMessage(
          id: 'jump_opt_${nodeId}_$nowMs',
          kind: ChatMessageKind.right,
          speaker: 'player',
          text: chosenOptionText,
          timestampMs: nowMs,
        ),
      );
    }

    final targetNode = story.nodes[nodeId]!;
    if (targetNode.speakerDisplay.isNotEmpty) {
      _activeContactName = targetNode.speakerDisplay;
    }

    _messages = builtMessages;
    _choiceHistory = [];
    _currentNodeId = nodeId;
    _waitResumeAtMs = null;
    _waitNextNodeId = null;
    _waitLabel = null;
    _reachedBe = false;
    _beTitle = null;
    _chapterCompleted = false;

    await _persistChapter();
    if (token != _runToken) return;
    _emitBanner('已跳转至 ${label ?? nodeId}');
    notifyListeners();
    _resumeStoryOrChoice(token);
  }

  Future<void> skipCurrentWait() async {
    if (_waitResumeAtMs == null) return;
    final token = ++_runToken;
    _stopWaitTicker();
    unawaited(_reminders.cancel());
    final nextId = _waitNextNodeId;
    _waitResumeAtMs = null;
    _waitNextNodeId = null;
    _waitLabel = null;
    _currentNodeId = nextId;
    await _persistChapter();
    if (token != _runToken) return;
    notifyListeners();
    unawaited(_runLoop(token));
  }

  void warmUpKeySfx() {
    if (!_settings.sfxEnabled) return;
    try {
      unawaited(_audio.warmUpKeySfx(enabled: true));
    } catch (_) {}
  }

  Future<void> playKeyClick() async {
    await _audio.playKeyTap(
      enabled: _settings.sfxEnabled,
      volume: _settings.sfxVolume,
    );
  }

  Future<void> playKeyDelete() async {
    await _audio.playKeyDelete(
      enabled: _settings.sfxEnabled,
      volume: _settings.sfxVolume,
    );
  }

  Future<void> previewNotifySound() async {
    await _audio.playMessageNotify(
      enabled: _settings.notifyEnabled,
      volume: _settings.notifyVolume,
    );
  }

  Future<void> previewSfxSound() async {
    await _audio.playMessageSend(
      enabled: _settings.sfxEnabled,
      volume: _settings.sfxVolume,
    );
  }

  Future<void> playVoice(String assetPath) async {
    if (!_settings.voiceEnabled) {
      _emitBanner('角色语音已静音，可在设置中调大音量');
      return;
    }
    await _audio.playVoice(
      assetPath,
      enabled: true,
      volume: _settings.voiceVolume,
    );
  }

  Future<void> updateSettings(AppSettings next) async {
    final fastTurnedOn = !_settings.fastMode && next.fastMode;
    _settings = next;
    await _storage.saveSettings(next);
    await _audio.syncBgm(
      enabled: next.bgmEnabled,
      oldBgm: next.oldBgm,
      volume: next.bgmVolume,
    );
    notifyListeners();
    if (fastTurnedOn && isWaiting) {
      await skipCurrentWait();
    }
  }

  Future<void> unlockAllForPreview() async {
    for (final d in _dictionary) {
      _unlockedDict.add(d.term);
    }
    for (final g in _gallery) {
      _unlockedGallery.add(g.id);
    }
    await _storage.saveUnlockedDictionary(_unlockedDict);
    await _storage.saveUnlockedGallery(_unlockedGallery);
    _emitBanner('已解锁全部词典与图鉴');
    notifyListeners();
  }

  /// Complete factory reset for developer testing from a 100% clean slate.
  Future<void> factoryResetAllData() async {
    ++_runToken;
    _resetEffects();
    _stopWaitTicker();
    _stopChoiceTimer();
    _isTyping = false;
    await _reminders.cancel();
    await _chapterWrites.enqueue(_storage.clearAllData);

    _chapters = await _repo.loadManifest();
    _customDictionary = [];
    _rebuildDictionaryIndex();
    _settings = const AppSettings();
    _unlockedDict = {};
    _unlockedGallery = {};
    _completedChapters = {};
    _moments = [];
    _seenMoments = {};
    _signalBars = maxSignalBars;
    _globalVariables.clear();
    _storyVariables.clear();
    _signalTraces = [];
    _hasUnreadSignalTraces = false;
    _customCharacters = [];
    _customImages = [];
    _unreadChatCount = 0;

    if (_chapters.isNotEmpty) {
      await openChapter(_chapters.first.id, restart: true);
    }
    unawaited(_audio.setDeadBgmLocked(false));
    unawaited(
      _audio.syncBgm(
        enabled: _settings.bgmEnabled,
        oldBgm: _settings.oldBgm,
        volume: _settings.bgmVolume,
      ),
    );
    _emitBanner('已完全重置全部数据，从零开始第一章');
    notifyListeners();
  }

  void _resumeOrTickWait(int token) {
    if (_waitResumeAtMs == null) return;
    if (_settings.fastMode ||
        DateTime.now().millisecondsSinceEpoch >= _waitResumeAtMs!) {
      unawaited(skipCurrentWait());
      return;
    }
    _stopWaitTicker();
    _waitTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (token != _runToken) {
        _stopWaitTicker();
        return;
      }
      if (_waitResumeAtMs == null) {
        _stopWaitTicker();
        return;
      }
      if (DateTime.now().millisecondsSinceEpoch >= _waitResumeAtMs!) {
        unawaited(skipCurrentWait());
      } else {
        notifyListeners();
      }
    });
  }

  void _stopWaitTicker() {
    _waitTicker?.cancel();
    _waitTicker = null;
  }

  Future<void> _runLoop(int token) async {
    final story = _story;
    if (story == null) return;

    while (token == _runToken && _currentNodeId != null) {
      final node =
          story.nodes[_currentNodeId!] ??
          _legacyOnlineNode(story, _currentNodeId!);
      if (node == null) {
        _currentNodeId = null;
        break;
      }

      switch (node.type) {
        case 'day_marker':
          _messages.add(
            ChatMessage(
              id: '${node.id}_${_messages.length}',
              kind: ChatMessageKind.system,
              speaker: 'system',
              text: '— ${node.label} —',
              timestampMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
          _currentNodeId = node.next;
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          await _sleepMs(token, _settings.typingDelay ? 350 : 80);
          break;

        case 'message':
          if (node.side == 'left') {
            if (node.speakerDisplay.isNotEmpty) {
              _activeContactName = node.speakerDisplay;
            }
            // Natural pause between previous message and starting to type next
            if (_messages.isNotEmpty) {
              await _sleepMs(token, _computeInterMessagePauseMs(_lastSentText));
              if (token != _runToken) return;
            }
            // A queued copy makes the optional follow-up redundant.
            final optionalPrompt = node.id == 'ch2_b_pend_4';
            if (optionalPrompt && _inbox.isNotEmpty) {
              _currentNodeId = _lookup;
              continue;
            }
            _typingSpeaker = node.speaker.isNotEmpty ? node.speaker : 'miko';
            _isTyping = true;
            notifyListeners();
            final delayMs = _computeTypingDelayMs(node.text);
            await _sleepMs(token, delayMs);
            if (token != _runToken) return;
            _isTyping = false;
            if (optionalPrompt && _inbox.isNotEmpty) {
              _currentNodeId = _lookup;
              continue;
            }
            _lastSentText = node.text;
            _messages.add(
              ChatMessage(
                id: '${node.id}_${_messages.length}',
                kind: ChatMessageKind.left,
                speaker: node.speaker,
                speakerDisplay: node.speakerDisplay,
                text: node.text,
                timestampMs: DateTime.now().millisecondsSinceEpoch,
                effect: node.effect,
                fallbackText: node.fallbackText,
              ),
            );
            if (!_isChatPageOpen) _unreadChatCount++;
            final alertSender = node.speakerDisplay.isNotEmpty
                ? node.speakerDisplay
                : _activeContactName;
            final alertBody = node.effect == 'glitch_vanish'
                ? (node.fallbackText.isNotEmpty ? node.fallbackText : '消息未送达')
                : (node.effect == 'recall'
                      ? (node.fallbackText.isNotEmpty
                            ? node.fallbackText
                            : '$alertSender 撤回了一条消息')
                      : node.text);
            _triggerIncomingAlert(alertSender, alertBody);
            if (node.effect == 'glitch_vanish') {
              notifyListeners();
              await _sleepMs(token, _settings.typingDelay ? 1400 : 250);
              if (token != _runToken) return;
            } else if (node.effect == 'recall') {
              notifyListeners();
              await _sleepMs(token, _settings.typingDelay ? 1750 : 250);
              if (token != _runToken) return;
            }
          } else if (node.side == 'right') {
            await _sleepMs(token, _settings.typingDelay ? 550 : 80);
            if (token != _runToken) return;
            _lastSentText = node.text;
            _messages.add(
              ChatMessage(
                id: '${node.id}_${_messages.length}',
                kind: ChatMessageKind.right,
                speaker: 'player',
                text: node.text,
                timestampMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
          } else {
            await _sleepMs(token, _settings.typingDelay ? 500 : 80);
            if (token != _runToken) return;
            _messages.add(
              ChatMessage(
                id: '${node.id}_${_messages.length}',
                kind: ChatMessageKind.system,
                speaker: 'system',
                text: node.text,
                timestampMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
          }
          _currentNodeId = node.next;
          if (_appInBackground && node.side == 'left') {
            _scheduleOfflineBurstFrom(
              _currentNodeId,
              DateTime.now().millisecondsSinceEpoch + 6000,
            );
          }
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          break;

        case 'voice':
          if (node.speakerDisplay.isNotEmpty) {
            _activeContactName = node.speakerDisplay;
          }
          if (_messages.isNotEmpty) {
            await _sleepMs(token, _computeInterMessagePauseMs(_lastSentText));
            if (token != _runToken) return;
          }
          _typingSpeaker = node.speaker.isNotEmpty ? node.speaker : 'miko';
          _isTyping = true;
          notifyListeners();
          await _sleepMs(token, _computeTypingDelayMs(node.text));
          if (token != _runToken) return;
          _isTyping = false;
          _lastSentText = node.text;
          _messages.add(
            ChatMessage(
              id: '${node.id}_${_messages.length}',
              kind: ChatMessageKind.voice,
              speaker: node.speaker,
              speakerDisplay: node.speakerDisplay,
              text: node.text,
              asset: node.asset,
              timestampMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
          if (!_isChatPageOpen) _unreadChatCount++;
          _triggerIncomingAlert(
            node.speakerDisplay.isNotEmpty
                ? node.speakerDisplay
                : _activeContactName,
            '[语音] ${node.text}',
          );
          _currentNodeId = node.next;
          if (_appInBackground && node.side == 'left') {
            _scheduleOfflineBurstFrom(
              _currentNodeId,
              DateTime.now().millisecondsSinceEpoch + 6000,
            );
          }
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          break;

        case 'media':
          if (node.unlockGallery && node.imageId.isNotEmpty) {
            final newlyUnlocked = _unlockedGallery.add(node.imageId);
            if (newlyUnlocked) {
              await _storage.saveUnlockedGallery(_unlockedGallery);
              if (token != _runToken) return;
              _emitBanner('已保存影像至聊天相册');
            }
          }
          if (node.showInChat) {
            await _sleepMs(token, _settings.typingDelay ? 450 : 100);
            if (token != _runToken) return;
            final mediaSpeaker = node.speaker.isNotEmpty
                ? node.speaker
                : 'miko';
            final mediaDisplay = node.speakerDisplay.isNotEmpty
                ? node.speakerDisplay
                : _activeContactName;
            _messages.add(
              ChatMessage(
                id: '${node.id}_${_messages.length}',
                kind: ChatMessageKind.image,
                speaker: mediaSpeaker,
                speakerDisplay: mediaDisplay,
                asset: node.asset,
                imageId: node.imageId,
                mediaType: node.mediaType,
                timestampMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
            if (!_isChatPageOpen) _unreadChatCount++;
            _triggerIncomingAlert(
              mediaDisplay,
              node.mediaType == 'sticker' ? '[表情]' : '[图片]',
            );
          }
          _currentNodeId = node.next;
          if (_appInBackground && node.side == 'left') {
            _scheduleOfflineBurstFrom(
              _currentNodeId,
              DateTime.now().millisecondsSinceEpoch + 6000,
            );
          }
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          break;

        case 'moment':
          // A reserved image ID without an asset is a text placeholder.
          if (node.imageId.isNotEmpty && node.asset.isNotEmpty) {
            final newlyUnlocked = _unlockedGallery.add(node.imageId);
            if (newlyUnlocked) {
              await _storage.saveUnlockedGallery(_unlockedGallery);
              if (token != _runToken) return;
            }
          }
          final postId = '${story.id}_${node.id}';
          final index = _moments.indexWhere((m) => m.id == postId);
          final previous = index < 0 ? null : _moments[index];
          final duplicate = previous == null && _moments.any(
            (m) => m.imageId == node.imageId && m.text == node.text,
          );
          if (!duplicate &&
              (previous == null ||
                  previous.imageId != node.imageId ||
                  previous.asset != node.asset ||
                  previous.text != node.text)) {
            final post = MomentPost(
              id: postId,
              chapterId: story.id,
              speaker: node.speaker,
              text: node.text,
              imageId: node.imageId,
              asset: node.asset,
              timestampMs: previous?.timestampMs ??
                  DateTime.now().millisecondsSinceEpoch,
              liked: previous?.liked ?? false,
              comments: previous?.comments ?? const [],
            );
            if (previous == null) {
              _moments.insert(0, post);
            } else {
              _moments[index] = post;
            }
            await _storage.saveMoments(_moments);
            if (token != _runToken) return;
          }
          _messages.add(
            ChatMessage(
              id: '${node.id}_${_messages.length}',
              kind: ChatMessageKind.system,
              speaker: 'system',
              text: '对方发布了一条新动态',
              timestampMs: DateTime.now().millisecondsSinceEpoch,
            ),
          );
          _emitBanner('Miko 更新了一条动态');
          _triggerIncomingAlert('Miko', '发布了一条新动态：${node.text}');
          _currentNodeId = node.next;
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          await _sleepMs(token, _settings.typingDelay ? 400 : 80);
          break;

        case 'dictionary':
          if (node.term.isNotEmpty) {
            final newlyUnlocked = _unlockedDict.add(node.term);
            if (newlyUnlocked) {
              await _storage.saveUnlockedDictionary(_unlockedDict);
              if (token != _runToken) return;
              _emitBanner('已收入词典备忘：${node.term}');
            }
          }
          _currentNodeId = node.next;
          notifyListeners();
          break;

        case 'wait':
          if (_settings.fastMode || node.durationSec <= 0) {
            _messages.add(
              ChatMessage(
                id: '${node.id}_${_messages.length}',
                kind: ChatMessageKind.system,
                speaker: 'system',
                text: '${node.label}（速通模式已跳过）',
                timestampMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
            _currentNodeId = node.next;
            await _persistChapter();
            if (token != _runToken) return;
            notifyListeners();
            await _sleepMs(token, 400);
          } else {
            _waitResumeAtMs =
                DateTime.now().millisecondsSinceEpoch + node.durationSec * 1000;
            _waitNextNodeId = node.next;
            _waitLabel = node.label;
            if (_settings.developerMode && _settings.showWaitEta) {
              _messages.add(
                ChatMessage(
                  id: '${node.id}_${_messages.length}',
                  kind: ChatMessageKind.system,
                  speaker: 'system',
                  text: node.label,
                  timestampMs: DateTime.now().millisecondsSinceEpoch,
                ),
              );
            }
            await _persistChapter();
            if (token != _runToken) return;
            _scheduleOfflineBurstFrom(
              _waitNextNodeId,
              _waitResumeAtMs!,
              fallbackOnlineBanner: true,
            );
            notifyListeners();
            _resumeOrTickWait(token);
            return;
          }
          break;

        case 'choice':
          if (_inbox.isNotEmpty &&
              (node.id == 'ch2_b_white_q' || node.id == 'ch2_b_pend_q')) {
            _currentNodeId = node.id == 'ch2_b_white_q'
                ? 'ch2_b_white_end'
                : _lookup;
            continue;
          }
          unawaited(_reminders.cancel());
          if (node.timeoutSec > 0) {
            _startChoiceTimer(node, token);
          }
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          _waitForBook(token);
          return;

        case 'set_var':
        case 'condition':
        case 'system_action':
        case 'audio':
        case 'trace':
          bool isCurrent() => token == _runToken && _currentNodeId == node.id;
          final next = await StoryNodeExecutor.execute(
            node,
            this,
            isCurrent: isCurrent,
          );
          if (!isCurrent()) return;
          _currentNodeId = next;
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          break;

        case 'ending':
          _reachedBe = true;
          _beTitle = node.title;
          _lastBeNodeId = node.id;
          if (isMemoryReplayMode) {
            // Replaying an archived memory never degrades live signal bars
            _messages.add(
              ChatMessage(
                id: '${node.id}_${_messages.length}',
                kind: ChatMessageKind.system,
                speaker: 'system',
                text: '回忆分支中断 · 未影响当前信号',
                timestampMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
          } else {
            final prevBars = _signalBars;
            _signalBars = (_signalBars - 1).clamp(0, maxSignalBars);
            final chId = _activeChapter?.id;
            if (chId != null) {
              await _storage.saveChapterSignalBars(chId, _signalBars);
              if (token != _runToken) return;
            }
            _signalDropFrom = prevBars;
            _signalDropTo = _signalBars;
            _signalDropSeq++;
            if (_signalBars > 0) {
              unawaited(
                _audio.playSignalDrop(
                  enabled: _settings.notifyEnabled,
                  volume: _settings.notifyVolume,
                ),
              );
            } else {
              unawaited(_audio.setDeadBgmLocked(true));
              unawaited(
                _audio.playSignalZero(
                  enabled: _settings.notifyEnabled,
                  volume: _settings.notifyVolume,
                ),
              );
              final trackIdx = _selectDeadBgmTrack(story.id, node.id);
              Future<void>.delayed(const Duration(milliseconds: 1400), () {
                if (token == _runToken && isSignalLocked) {
                  unawaited(
                    _audio.playDeadSignalBgmOnce(
                      trackIdx,
                      volume: _settings.bgmVolume,
                    ),
                  );
                }
              });
            }
            _messages.add(
              ChatMessage(
                id: '${node.id}_${_messages.length}',
                kind: ChatMessageKind.system,
                speaker: 'system',
                text: _signalBars > 0 ? 'ERR 0x04 · 连接断开' : 'ERR 0x00 · 无信号',
                timestampMs: DateTime.now().millisecondsSinceEpoch,
              ),
            );
          }
          _currentNodeId = null;
          await _persistChapter();
          if (token != _runToken) return;
          notifyListeners();
          return;

        default:
          _currentNodeId = node.next;
          break;
      }

      if (token != _runToken) return;
      if (_currentNodeId == null && !_reachedBe) {
        await _onChapterCleared(story.id, token);
        return;
      }
    }
  }

  Future<void> _onChapterCleared(String chapterId, int token) async {
    _chapterCompleted = true;
    _completedChapters.add(chapterId);
    await _storage.saveCompletedChapters(_completedChapters);
    if (token != _runToken) return;
    // Clearing a chapter restores its signal to full so memory replay is clean
    _signalBars = maxSignalBars;
    await _storage.saveChapterSignalBars(chapterId, _signalBars);
    if (token != _runToken) return;
    if (_settings.autoUnlockOnClear) {
      for (final d in _dictionary) {
        if (d.chapterId == chapterId) _unlockedDict.add(d.term);
      }
      for (final g in _gallery) {
        if (g.chapterId == chapterId) _unlockedGallery.add(g.id);
      }
      await _storage.saveUnlockedDictionary(_unlockedDict);
      if (token != _runToken) return;
      await _storage.saveUnlockedGallery(_unlockedGallery);
      if (token != _runToken) return;
    }
    final hasNext = nextChapterAfterActive != null;
    _emitBanner(hasNext ? '本次通讯已告一段落 · 检测到新信号接入' : '本次通讯已收录至通讯回忆');
    if (chapterId == 'chapter_02') {
      _ch2ClearNoticeSeq++;
    }
    await _persistChapter();
    if (token != _runToken) return;
    notifyListeners();
  }

  /// Real-world date holiday easter eggs: on matching dates (April Fools,
  /// Miko's birthday, Mid-Autumn Festival, Christmas), Miko posts a special
  /// photo Moment and saves the holiday image to the album.
  Future<void> _checkHolidayEasterEgg() async {
    if (isSignalLocked) return;
    final now = DateTime.now();
    final m = now.month;
    final d = now.day;
    final y = now.year;

    const midAutumnDates = {
      '2025-10-6',
      '2026-9-25',
      '2027-9-15',
      '2028-10-3',
      '2029-9-22',
      '2030-9-12',
      '2031-10-1',
      '2032-9-19',
    };

    String? holidayKey;
    String? text;

    if (m == 4 && d == 1) {
      holidayKey = 'april';
      text = '愚人节快乐！放心，今天的消息可不是骗你的，猜猜我偷偷溜去哪儿了？';
    } else if (m == 10 && d == 17) {
      holidayKey = 'birthday';
      text = '今天是我生日哦！蛋糕超级好吃，如果有你在就好了。';
    } else if (midAutumnDates.contains('$y-$m-$d')) {
      holidayKey = 'mid_autumn';
      text = '今晚的月亮好圆啊，不知道你那边能不能看到同一轮月亮呢？中秋快乐！';
    } else if (m == 12 && (d == 24 || d == 25)) {
      holidayKey = 'christmas';
      text = '圣诞快乐！街上的灯都亮起来了，隔着屏幕也想把今晚的星光分给你看。';
    }

    if (holidayKey == null || text == null) return;

    final postId = 'holiday_${holidayKey}_$y';
    if (_moments.any((p) => p.id == postId)) return;

    // Holiday easter eggs currently post as text-only Moments (no placeholder AI art)
    _moments.insert(
      0,
      MomentPost(
        id: postId,
        chapterId: 'holiday',
        speaker: 'Miko',
        text: text,
        imageId: '',
        asset: '',
        timestampMs: now.millisecondsSinceEpoch,
      ),
    );
    await _storage.saveMoments(_moments);
    _emitBanner('Miko 发来了一条节日动态');
    _triggerIncomingAlert('Miko', text);
  }

  /// Natural read/think pause before Miko begins typing the next message.
  int _computeInterMessagePauseMs(String prevText) {
    if (!_settings.typingDelay) return 80;
    final base = 480 + math.min<int>(prevText.length * 18, 420);
    final jitter = _rng.nextInt(220) - 80; // -80..+139ms
    return (base + jitter).clamp(400, 1050);
  }

  /// Realistic character-based typing duration so short vs long sentences feel distinct.
  int _computeTypingDelayMs(String text) {
    if (!_settings.typingDelay) return 120;
    final len = text.trim().length;
    int ms;
    if (len <= 4) {
      ms = 650 + len * 110; // ~0.76s - 1.09s
    } else if (len <= 16) {
      ms = 850 + len * 120; // ~1.45s - 2.77s
    } else {
      ms = 1100 + len * 115; // scales up for long paragraphs
    }
    final jitter = _rng.nextInt(300) - 150; // ±150ms natural variance
    return (ms + jitter).clamp(650, 5600);
  }

  Future<void> _sleepMs(int token, int ms) async {
    if (ms <= 0) return;
    await Future<void>.delayed(Duration(milliseconds: ms));
    if (token != _runToken) return;
  }

  void _emitBanner(String text) {
    _lastBannerText = text;
    _bannerSeq++;
  }

  Future<void> _persistChapter() async {
    final chapter = _activeChapter;
    if (chapter == null) return;
    final snapshot = ChapterSaveState(
      chapterId: chapter.id,
      currentNodeId: _currentNodeId,
      activeContactName: _activeContactName,
      waitResumeAtMs: _waitResumeAtMs,
      waitNextNodeId: _waitNextNodeId,
      waitLabel: _waitLabel,
      reachedBe: _reachedBe,
      beTitle: _beTitle,
      completed: _chapterCompleted,
      messages: List.of(_messages),
      choiceHistory: List.of(_choiceHistory),
      storyVariables: Map.of(_storyVariables),
    );
    await _chapterWrites.enqueue(() => _storage.saveChapterState(snapshot));
  }

  @override
  void dispose() {
    _disposed = true;
    _runToken++;
    _resetEffects();
    _stopWaitTicker();
    _stopChoiceTimer();
    _audio.dispose();
    super.dispose();
  }
}
