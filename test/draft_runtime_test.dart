import 'package:yishijie_comm/models/library_catalog.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, SizedBox;
import 'package:provider/provider.dart';
import 'package:yishijie_comm/ui/home_shell.dart';
import 'package:yishijie_comm/ui/chat_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/draft_main.dart' show loadReviewDrafts;
import 'package:yishijie_comm/effects/device_feedback.dart';
import 'package:yishijie_comm/story/capabilities/story_effects.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/models/signal_trace_models.dart';
import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/asset_repository.dart';
import 'package:yishijie_comm/services/audio_service.dart';
import 'package:yishijie_comm/services/notification_service.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/services/story_node_executor.dart';
import 'package:yishijie_comm/state/game_controller.dart';

const first = 'chapter_01';
const second = 'chapter_02';

class _Drafts extends AssetRepository {
  @override
  Future<List<ChapterMeta>> loadManifest() async => [
    for (final id in [first, second])
      ChapterMeta.fromJson({'id': id, 'title': id, 'storyFile': id}),
  ];
  @override
  Future<List<DictionaryEntry>> loadDictionary() async => [];
  @override
  Future<List<GalleryItem>> loadGallery() async => [];
  @override
  Future<StoryGraph> loadStory(ChapterMeta chapter) async {
    final file = File('../剧情重构/drafts/${chapter.id}_draft.json');
    final graph = StoryGraph.fromJson(jsonDecode(file.readAsStringSync()));
    expect(graph.id, chapter.id);
    return graph;
  }
}

class _SlowSave extends StorageService {
  final started = Completer<void>();
  final release = Completer<void>();
  @override
  Future<void> saveChapterState(ChapterSaveState state) async {
    if (state.currentNodeId == 'n_0015' && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    await super.saveChapterState(state);
  }
}

class _Audio implements AudioService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<void> syncBgm({
    required bool enabled,
    required bool oldBgm,
    double volume = 1.0,
    bool allowRetry = true,
  }) async {}
  @override
  Future<void> playMessageSend({
    required bool enabled,
    double volume = 1.0,
  }) async {}
  @override
  Future<void> playMessageNotify({
    required bool enabled,
    double volume = 1.0,
  }) async {}
  @override
  Future<void> playSignalDrop({
    required bool enabled,
    double volume = 1.0,
  }) async {}
  @override
  Future<void> setDeadBgmLocked(bool locked) async {}
  @override
  void dispose() {}
}

class _Notifications extends NotificationService {
  bool scheduled = false;
  Completer<void>? delay;
  final calls = <String>[];
  @override
  Future<void> init() async {}
  @override
  Future<void> cancelScheduledOnlineNotification() async {
    calls.add('cancel');
    scheduled = false;
  }

  @override
  Future<void> scheduleOfflineBurstNotifications({
    required int startAtMs,
    required List<ScheduledNotificationItem> items,
    required bool playSound,
  }) async {
    calls.add('begin');
    await delay?.future;
    calls.add('scheduled');
    scheduled = true;
  }
}

Future<void> until(bool Function() ready, {int seconds = 5}) async {
  final timer = Stopwatch()..start();
  while (!ready()) {
    if (timer.elapsed.inSeconds >= seconds) {
      fail('Timed out waiting for story state');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  // A visible cursor can precede the final save and notification of this turn.
  await Future<void>.delayed(Duration.zero);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late StorageService storage;
  late _Notifications reminders;
  GameController? current;
  GameController game() => current!;
  Completer<void>? pause;
  late int pulses;
  late DeviceFeedback feedback;
  setUp(() async {
    feedback = const DeviceFeedback();
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    await storage.init();
    await storage.saveSettings(
      const AppSettings(
        fastMode: false,
        typingDelay: false,
        bgmEnabled: false,
        sfxEnabled: false,
        unlockAllChapters: true,
      ),
    );
    reminders = _Notifications();
    pulses = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method != 'HapticFeedback.vibrate') {
          throw StateError(call.method);
        }
        pulses++;
        await pause?.future;
        return null;
      },
    );
  });
  tearDown(() {
    current?.dispose();
    current = null;
    pause = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  Future<void> resume() async {
    current?.dispose();
    current = GameController(
      feedback: feedback,
      repo: _Drafts(),
      storage: storage,
      audio: _Audio(),
      notifications: reminders,
    );
    await game().init();
  }

  testWidgets('T10: two drafts, three routes and one persisted history', (
    tester,
  ) async {
    await storage.saveSettings(
      const AppSettings(
        fastMode: true,
        typingDelay: false,
        bgmEnabled: false,
        sfxEnabled: false,
      ),
    );
    await resume();
    bool hasLine(String id) =>
        game().messages.any((m) => m.id.startsWith('${id}_'));
    const tfCard = 'clue_ch2_rose_tf_card';
    List<String> evidence() => [
      for (final trace in game().signalTraces)
        if (trace.id == tfCard)
          for (final entry in trace.entries) entry.text,
    ];
    Future<void> settleTurn() async {
      for (var i = 0; i < 1200; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (game().pendingChoice != null ||
            game().chapterCompleted ||
            game().reachedBe) {
          return;
        }
      }
      fail('播放未停在选择或结尾，当前节点 ${game().currentNodeId}');
    }

    Future<void> choose(ChoiceOption option) async {
      if (option.externalAction.isEmpty) {
        await game().selectChoice(option);
      } else {
        expect(
          await game().applyWebsiteLink('yishijie://${option.externalAction}'),
          true,
        );
      }
      await settleTurn();
    }

    Future<void> playToward(String target, {bool Function()? stop}) async {
      final nodes = game().story!.nodes;
      final predecessors = <String, List<String>>{};
      for (final node in nodes.values) {
        final outgoing = switch (node.type) {
          'choice' => node.options.map((option) => option.next),
          'condition' => [node.trueNext, node.falseNext],
          'ending' => <String?>[],
          _ => [node.next],
        };
        for (final next in outgoing.whereType<String>()) {
          (predecessors[next] ??= []).add(node.id);
        }
      }
      final distance = {target: 0};
      final queue = [target];
      for (var i = 0; i < queue.length; i++) {
        final next = queue[i];
        for (final prior in predecessors[next] ?? const <String>[]) {
          if (distance.containsKey(prior)) continue;
          distance[prior] = distance[next]! + 1;
          queue.add(prior);
        }
      }
      await settleTurn();
      for (var i = 0; i < 180; i++) {
        if (stop?.call() == true || game().pendingChoice?.id == target) return;
        final node = game().pendingChoice;
        if (node == null) {
          fail('未到 $target，停在 ${game().currentNodeId}，BE=${game().reachedBe}');
        }
        ChoiceOption? best;
        for (final option in node.options) {
          if (!distance.containsKey(option.next)) continue;
          if (best == null || distance[option.next]! < distance[best.next]!) {
            best = option;
          }
        }
        if (best == null) fail('${node.id} 无法继续到 $target');
        await choose(best);
      }
      fail('播放至 $target 超过选择上限');
    }

    Future<void> rewindTo(String nodeId) async {
      for (var i = 0; i < 60; i++) {
        if (game().pendingChoice?.id == nodeId) return;
        expect(game().choiceHistory, isNotEmpty);
        await game().rewindToLastChoice();
      }
      fail('回溯未到 $nodeId');
    }

    void checkNight({required bool viaWebsite}) {
      expect(game().readVariable('global.ch2_tf_card_found'), true);
      expect(game().readVariable('global.ch2_b_library_evidence'), isNot(true));
      expect(game().readVariable('global.ch2_b_to_night') == true, viaWebsite);
      expect(evidence(), [contains('封套里藏着一张 TF 卡')]);
      expect(hasLine('ch2_d3_ch3_hook1'), true);
      expect(hasLine('ch2_d3_ch3_hook2'), true);
      expect(hasLine('ch2_d3_sprinkler_cg'), true);
      expect(hasLine('ch2_b_night'), viaWebsite);
      expect(hasLine('ch2_d3_known_closure'), viaWebsite);
      expect(
        game().choiceHistory.any(
          (turn) => turn.choiceNodeId == 'ch2_d3_web_search_q',
        ),
        viaWebsite,
      );
      expect(
        game().choiceHistory.any((turn) => turn.choiceNodeId == 'n_1903'),
        true,
      );
    }

    await playToward(
      'ch1_d1_trace_tattoo',
      stop: () => game().readVariable('global.ch1_tattoo_photo') == true,
    );
    await playToward(
      'ch1_d2_trace_ticket',
      stop: () => game().readVariable('global.ch1_study_ticket') == true,
    );
    await playToward(
      'ch1_d3_s05_remember_short',
      stop: () => game().readVariable('global.ch1_d3_escape') == 'short',
    );
    await playToward('n_1629', stop: () => game().chapterCompleted);
    final firstSave = jsonEncode(storage.loadChapterSave(first)!.toJson());
    await game().openChapter(second);
    await playToward('n_1625');
    expect(hasLine('ch2_d1_ch1_clue_echo1'), true);
    expect(hasLine('ch2_d2_ch1_tattoo_1'), true);
    SignalTraceRecord tattoo() =>
        game().signalTraces.singleWhere((t) => t.id == 'clue_mondrian_tattoo');
    expect(tattoo().entries.map((entry) => entry.chapterId), [first, second]);

    await choose(game().pendingChoice!.options[1]);
    await playToward('n_2075', stop: () => game().chapterCompleted);
    checkNight(viaWebsite: false);
    await resume();
    expect(game().chapterCompleted, true);
    checkNight(viaWebsite: false);
    await rewindTo('n_1625');
    expect(evidence(), isEmpty);
    expect(game().readVariable('global.ch2_tf_card_found'), isNull);
    await resume();
    expect(game().pendingChoice?.id, 'n_1625');
    expect(evidence(), isEmpty);

    await choose(game().pendingChoice!.options[2]);
    await playToward('ch2_b_title_choice');
    await playToward('ch2_b_apply_q');
    await choose(game().pendingChoice!.options[1]);
    await playToward('ch2_b_reconsider_q');
    expect(game().readVariable('global.ch2_b_to_night'), isNull);
    await choose(game().pendingChoice!.options[1]);
    await playToward('n_2075', stop: () => game().chapterCompleted);
    checkNight(viaWebsite: true);
    await resume();
    checkNight(viaWebsite: true);
    await rewindTo('ch2_b_reconsider_q');
    expect(evidence(), isEmpty);
    expect(game().readVariable('global.ch2_b_to_night'), isNull);
    await choose(game().pendingChoice!.options[0]);
    await playToward('n_2075', stop: () => game().chapterCompleted);
    expect(game().chapterCompleted, true);
    expect(game().readVariable('global.ch2_b_library_evidence'), true);
    expect(game().readVariable('global.ch2_b_to_night'), isNull);
    expect(hasLine('ch2_b_return_5'), true);
    expect(hasLine('ch2_b_proof_card'), true);
    await rewindTo('ch2_b_apply_q');
    expect(evidence(), isEmpty);
    expect(game().readVariable('global.ch2_b_to_night'), isNull);
    await resume();
    expect(game().pendingChoice?.id, 'ch2_b_apply_q');
    expect(evidence(), isEmpty);

    await choose(game().pendingChoice!.options[0]);
    await playToward('n_2075', stop: () => game().chapterCompleted);
    await resume();
    expect(game().chapterCompleted, true);
    expect(game().readVariable('global.ch2_b_library_evidence'), true);
    expect(game().readVariable('global.ch2_tf_card_found'), true);
    expect(evidence(), [contains('警方已收存')]);
    expect(hasLine('ch2_b_proof_card'), true);
    expect(hasLine('ch2_d3_ch3_hook1'), false);
    expect(hasLine('ch2_d3_ch3_hook2'), false);
    expect(hasLine('ch2_d3_sprinkler_cg'), false);
    expect(game().readVariable('global.ch2_b_to_night'), isNull);
    expect(tattoo().entries.map((entry) => entry.chapterId), [first, second]);

    await game().openChapter(second, restart: true);
    await settleTurn();
    expect(game().chapterCompleted, false);
    expect(game().choiceHistory, isEmpty);
    expect(evidence(), isEmpty);
    for (final name in [
      'tf_card_found',
      'b_library_evidence',
      'b_to_night',
      'b_cat',
      'completed',
    ]) {
      expect(game().readVariable('global.ch2_$name'), isNull);
    }
    expect(game().readVariable('global.ch1_d3_escape'), 'short');
    expect(game().readVariable('global.ch1_study_ticket'), true);
    expect(game().readVariable('global.ch1_tattoo_photo'), true);
    expect(tattoo().entries.map((entry) => entry.chapterId), [first]);
    expect(jsonEncode(storage.loadChapterSave(first)!.toJson()), firstSave);
    await resume();
    expect(game().activeChapter?.id, second);
    expect(game().readVariable('global.ch1_completed'), true);
    expect(evidence(), isEmpty);
    await settleTurn();
    final secondSave = jsonEncode(storage.loadChapterSave(second)!.toJson());
    await game().openChapter(first, restart: true);
    await settleTurn();
    expect(game().choiceHistory, isEmpty);
    expect(game().readVariable('global.ch1_completed'), isNull);
    expect(game().readVariable('global.ch1_d3_escape'), isNull);
    expect(
      game().signalTraces.any((trace) => trace.id == 'clue_mondrian_tattoo'),
      false,
    );
    expect(jsonEncode(storage.loadChapterSave(second)!.toJson()), secondSave);
    current?.dispose();
    current = null;
    await tester.pump(const Duration(seconds: 2));
  });

  test(
    'review drafts use isolated progress, memories and notifications',
    () async {
      const notificationChannel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final notificationCalls = <MethodCall>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        notificationChannel,
        (call) async {
          notificationCalls.add(call);
          return null;
        },
      );
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          notificationChannel,
          null,
        ),
      );
      await storage.setActiveChapterId(second);
      await storage.saveGlobalVariables({'global.formal': true});
      await storage.saveUnlockedGallery({'formal-photo'});
      await storage.saveChapterState(
        ChapterSaveState(chapterId: first, currentNodeId: 'n_0015'),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'custom_story_v1_$first',
        '{"invalidOverride":true}',
      );
      final original = {for (final key in prefs.getKeys()) key: prefs.get(key)};
      final repo = await loadReviewDrafts(Directory('../剧情重构/drafts'));
      expect(repo.drafts[first]!.version, matches(r'^[0-9a-f]{64}$'));
      expect((await repo.loadManifest()).map((chapter) => chapter.id), [
        first,
        second,
      ]);
      expect(await repo.hasCustomStory(first), isFalse);
      current = GameController(repo: repo, audio: _Audio());
      await game().init();
      expect(game().activeChapter?.id, first);
      expect(game().currentNodeId, isNot('n_0015'));
      expect(game().globalVariables, isNot(contains('global.formal')));
      expect(game().unlockedGallery, isNot(contains('formal-photo')));
      await game().jumpToNode('ch1_d3_end_global');
      await until(() => game().currentNodeId == null);
      expect(game().globalVariables['global.ch1_completed'], true);
      expect(game().unlockedGallery, contains('W1-01'));
      await game().openChapter(second);
      expect(game().globalVariables['global.ch1_completed'], true);
      await game().sendTestNotification();
      await game().triggerSystemNotification('试玩', '通知测试');
      game().setChatPageOpen(true);
      expect(notificationCalls, isEmpty);
      expect({
        for (final key in prefs.getKeys()) key: prefs.get(key),
      }, original);
    },
  );

  // Only seed the save cursor. All subsequent transitions use the unmodified draft.
  Future<void> start(
    String chapter,
    String node, {
    Map<String, dynamic> vars = const {},
  }) async {
    await storage.setActiveChapterId(chapter);
    await storage.saveChapterState(
      ChapterSaveState(
        chapterId: chapter,
        currentNodeId: node,
        storyVariables: vars,
      ),
    );
    await resume();
    expect(game().story!.nodes, contains(node));
  }

  for (final (branch, reply) in [(0, 0), (1, 1), (2, 0), (2, 1)]) {
    testWidgets('咖啡厅 $branch/$reply 仅私聊自拍有动态回应，头像固定', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('v2_auto_miko_avatar', 6);
      await storage.saveSettings(storage.loadSettings().copyWith(fastMode: true));
      await start(second, 'ch2_d1_photo_reset', vars: {
        'ch2_saw_cafe_selfie': true,
        'ch2_saw_cafe_photo': true,
      });
      expect(game().effectiveMikoAvatarIndex, 1);
      Future<void> advance() async {
        for (var i = 0; i < 600; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          if (game().pendingChoice != null || game().isWaiting) return;
        }
        fail('未到下一选项或等待，停在 ${game().currentNodeId}');
      }

      await advance();
      expect(game().pendingChoice?.id, 'n_0114');
      await game().selectChoice(game().pendingChoice!.options[branch]);
      await advance();
      if (branch == 2) {
        expect(game().pendingChoice?.id, 'ch2_d1_selfie_choice');
        await game().selectChoice(game().pendingChoice!.options[reply]);
        await advance();
      }
      expect(game().pendingChoice?.id, 'n_0131');
      await resume();
      expect(game().readVariable('ch2_saw_cafe_photo'), branch == 0);
      expect(game().readVariable('ch2_saw_cafe_selfie'), branch == 2);
      for (var i = 0; i < 20 && game().pendingChoice?.id != 'n_0196'; i++) {
        await game().selectChoice(game().pendingChoice!.options.first);
        await advance();
      }
      expect(game().pendingChoice?.id, 'n_0196');
      await game().updateSettings(game().settings.copyWith(fastMode: false));
      await game().selectChoice(game().pendingChoice!.options[reply]);
      await advance();
      expect(game().isWaiting, isTrue);
      final lines = game().messages.map((m) => m.text).toList();
      expect(
        game().messages.where(
          (m) =>
              m.kind == ChatMessageKind.image &&
              m.imageId == 'S2-NEW-01' &&
              m.asset == 'assets/photo/S2-NEW-01.webp',
        ),
        hasLength(branch == 0 ? 1 : 0),
      );
      expect(
        game().messages.where(
          (m) =>
              m.kind == ChatMessageKind.image &&
              m.imageId == 'S2-NEW-02' &&
              m.asset == 'assets/photo/S2-NEW-02.webp',
        ),
        hasLength(branch == 2 ? 1 : 0),
      );
      expect(
        lines.where((s) => s == '刚才那张我发动态了'),
        hasLength(branch == 2 ? 1 : 0),
      );
      expect(lines, containsAllInOrder([
        '对方发布了一条新动态',
        if (branch == 2) '刚才那张我发动态了',
        '记得给我点赞啊，我进去借书了',
        '对方已下线',
      ]));
      expect(game().moments.single.imageId, 'S2-NEW-02');
      expect(game().moments.single.asset, 'assets/photo/S2-NEW-02.webp');
      expect(game().unlockedGallery, isNot(contains('S2-01')));
      expect(game().unlockedGallery, contains('S2-NEW-02'));
      expect(game().effectiveMikoAvatarIndex, 1);
      expect(prefs.getInt('v2_auto_miko_avatar'), 6);
      for (var i = 0; i < 25 && game().pendingChoice?.id != 'n_0114'; i++) {
        await game().rewindToLastChoice();
      }
      expect(game().pendingChoice?.id, 'n_0114');
      expect(game().readVariable('ch2_saw_cafe_selfie'), false);
      expect(game().readVariable('ch2_saw_cafe_photo'), false);
      current?.dispose();
      current = null;
    });
  }

  test('解锁真实 CG 和发布动态都不再切换头像', () async {
    await start(first, 'n_1619');
    await until(() => game().pendingChoice != null);
    expect(game().unlockedGallery, contains('S1-05'));
    expect(game().moments.single.imageId, 'S1-05');
    expect(game().effectiveMikoAvatarIndex, 1);
    await resume();
    expect(game().effectiveMikoAvatarIndex, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('v2_auto_miko_avatar'), isFalse);
  });

  test('旧档无自拍记录时跳过专属台词，保留手动头像', () async {
    await storage.saveSettings(storage.loadSettings().copyWith(
      developerMode: true,
      mikoAvatarIndex: 4,
    ));
    await storage.saveMoments(const [
      MomentPost(
        id: 'chapter_02_n_0201',
        chapterId: second,
        speaker: 'miko',
        text: '美少女！美少女！美少女！o(≧ロ≦)o',
        imageId: 'S2-01',
        asset: 'assets/photo/S2-01.webp',
        timestampMs: 123,
        liked: true,
        comments: [MomentComment(author: '我', text: '点赞了', timestampMs: 124)],
      ),
    ]);
    await start(second, 'n_0201');
    await until(() => game().isWaiting);
    expect(game().moments.single.imageId, 'S2-NEW-02');
    expect(game().moments.single.liked, isTrue);
    expect(game().moments.single.timestampMs, 123);
    expect(storage.loadMoments().single.comments.single.text, '点赞了');
    expect(game().messages.any((m) => m.text == '刚才那张我发动态了'), isFalse);
    expect(game().effectiveMikoAvatarIndex, 4);
    await resume();
    expect(game().effectiveMikoAvatarIndex, 4);
    await game().updateSettings(game().settings.copyWith(developerMode: false));
    expect(game().effectiveMikoAvatarIndex, 1);
  });

  for (final branch in [0, 1]) {
    test(
      'opening reply $branch reaches shared request without crossing branches',
      () async {
        await start(first, 'n_0007');
        await game().selectChoice(game().pendingChoice!.options[branch]);
        await until(() => game().pendingChoice?.id == 'n_0015');
        expect(game().messages.map((m) => m.text), [
          if (branch == 0) ...[
            '我在',
            '诶？',
            '真的能收到啊！',
          ] else ...[
            '谁啊？',
            '啊……',
            '你先别关！',
          ],
          '我还以为发不出去了！',
          '快帮帮我！',
        ]);
        expect(
          storage.loadChapterSave(first)!.choiceHistory.single.checkpoint,
          isNotNull,
        );
      },
    );
  }

  test(
    'legacy history without checkpoint survives real load and rewind',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'v2_chapter_save_chapter_01',
        jsonEncode({
          'chapterId': first,
          'currentNodeId': 'n_0015',
          'choiceHistory': [
            {'choiceNodeId': 'n_0007', 'chosenText': '谁啊？'},
          ],
        }),
      );
      await resume();
      expect(game().choiceHistory.single.checkpoint, isNull);
      await game().rewindToLastChoice();
      expect(game().pendingChoice?.id, 'n_0007');
      expect(storage.loadChapterSave(first)!.choiceHistory, isEmpty);
    },
  );

  testWidgets('website channel opens chat on startup and receives linkReady', (
    tester,
  ) async {
    const channel = MethodChannel('yishijie/website');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    final messenger = binding.defaultBinaryMessenger;
    final repo = await tester.runAsync(
      () => loadReviewDrafts(Directory('../剧情重构/drafts')),
    );
    current = GameController(
      repo: repo!,
      initialChapterId: second,
      audio: _Audio(),
    );
    await game().init();
    await game().updateSettings(
      const AppSettings(
        fastMode: true,
        typingDelay: false,
        bgmEnabled: false,
        sfxEnabled: false,
      ),
    );
    await game().openChapter(second);
    await game().jumpToNode('ch2_b_title_choice');
    await tester.pump();
    expect(game().pendingChoice?.id, 'ch2_b_title_choice');
    const fromBrowser = bool.fromEnvironment('LIBRARY_BROWSER');
    final browserLinks = fromBrowser
        ? (jsonDecode(File('build/library-actions.json').readAsStringSync())
                  as List)
              .cast<String>()
        : [
            'yishijie://library/book-00175546',
            'yishijie://library/book-00091376',
          ];
    final queue = [browserLinks.singleWhere((s) => s.endsWith('00175546'))];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'takeLink');
      return queue.isEmpty ? null : queue.removeAt(0);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      ChangeNotifierProvider<GameController>.value(
        value: game(),
        child: const MaterialApp(home: HomeShell()),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await settle();
    expect(queue, isEmpty);
    expect(find.byType(ChatPage), findsOneWidget);
    expect(game().messages.last.text, contains('512'));
    queue.add(browserLinks.singleWhere((s) => s.endsWith('00091376')));
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('linkReady')),
      null,
    );
    await settle();
    expect(game().pendingChoice?.id, 'ch2_b_rose_memory');
    await game().selectChoice(game().pendingManualChoice!.options.first);
    await settle();
    expect(game().pendingChoice?.id, 'ch2_b_rose_q');
    expect(find.byType(ChatPage), findsOneWidget);
    expect(queue, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle();
  });

  test(
    'release chapter has exactly the website copies and revised dialogue',
    () async {
      final repo = AssetRepository();
      final chapter = (await repo.loadManifest()).singleWhere(
        (e) => e.id == second,
      );
      final story = await repo.loadStory(chapter);
      expect(
        story.nodes['ch2_b_title_choice']!.options
            .where((o) => o.externalAction.isNotEmpty)
            .map((o) => o.text),
        unorderedEquals(libraryCopies.keys),
      );
      expect(story.nodes['ch2_b_wrong_wait_2']!.durationSec, 30);
      expect(story.nodes['ch2_b_down_wait_2']!.durationSec, 90);
      expect(story.nodes['ch2_b_desk_wait_2']!.durationSec, 90);
      expect(story.nodes['ch2_b_peek_wait_2']!.durationSec, 120);
      expect(story.nodes['ch2_b_return_wait_2']!.durationSec, 90);
      expect(story.nodes['ch2_b_permit_2']!.durationSec, 60);
      expect(story.nodes['ch2_b_ask_wait_2']!.durationSec, 45);
      expect(story.nodes.containsKey('ch2_b_terminal'), true);
    },
  );

  testWidgets(
    'website cards survive offline wait and resume once without interrupting the story',
    (tester) async {
      const white = 'yishijie://library/book-00178342';
      const correct = 'yishijie://library/book-00091376';
      await start(second, 'ch2_b_title_choice');
      Future<void> advance(bool Function() ready) async {
        for (var i = 0; i < 250 && !ready(); i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(ready(), true, reason: game().currentNodeId);
      }

      expect(await game().receiveBook(white), true);
      await advance(() => game().pendingChoice?.id == 'ch2_b_rose_memory');
      await game().selectChoice(game().pendingManualChoice!.options.first);
      await advance(() => game().isWaiting);
      final deadline = storage.loadChapterSave(second)!.waitResumeAtMs;
      for (final link in [white, correct, correct]) {
        expect(await game().receiveBook(link), true);
      }
      expect(game().sharedBooks, {'00178342'});
      expect(game().pendingBooks, isEmpty);
      expect(game().messages.where((m) => m.text == '00091376'), hasLength(1));
      await resume();
      expect(storage.loadChapterSave(second)!.waitResumeAtMs, deadline);
      await game().skipCurrentWait();
      await advance(() => game().pendingChoice?.id == 'ch2_b_rose_q');
      expect(game().messages.where((m) => m.text == '00091376'), hasLength(1));
      expect(
        game().messages.where((m) => m.id.startsWith('ch2_b_copy_right_4_')),
        hasLength(1),
      );
      expect(game().messages.last.text, contains('558'));
      expect(await game().receiveBook(white), false);
    },
  );

  testWidgets(
    'field update arrives once and ordinary replies remain available',
    (tester) async {
      await start(second, 'ch2_b_title_choice');
      expect(game().pendingManualChoice!.options.length, 4);
      final findOpt = game().pendingManualChoice!.options.singleWhere(
        (o) => o.text == '我先在网站找找，查到直接分享给你',
      );
      await game().selectChoice(findOpt);
      for (var i = 0; i < 50 && !game().libraryReady; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(game().messages.last.text, '好');
      await tester.pump(const Duration(seconds: 23));
      expect(game().messages.last.text, contains('问到了'));
      await resume();
      await tester.pump(const Duration(seconds: 25));
      expect(
        game().messages.where((m) => m.id.startsWith('ch2_field_')),
        hasLength(1),
      );
      final checkInOpt = game().pendingManualChoice!.options.singleWhere(
        (o) => o.text == '你那边怎么样了？',
      );
      await game().selectChoice(checkInOpt);
      for (var i = 0; i < 50 && !game().libraryReady; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(game().messages.last.text, contains('借书'));
      expect(game().sharedBooks, isEmpty);
    },
  );

  testWidgets('early handoff queues copies and a direct hit needs no detour', (
    tester,
  ) async {
    await start(second, 'ch2_b_site');
    const correct = 'yishijie://library/book-00091376';
    const other = 'yishijie://library/book-00091428';
    for (final link in [correct, other, correct]) {
      expect(await game().receiveBook(link), true);
    }
    expect(game().pendingBooks, ['00091376', '00091428']);
    for (var i = 0; i < 150 && !game().libraryReady; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      if (game().pendingChoice?.id == 'ch2_b_query_q') {
        await game().selectChoice(game().pendingManualChoice!.options.first);
      }
    }
    expect(game().sharedBooks, isEmpty);
    await game().resolveBook('00091376', send: true);
    for (
      var i = 0;
      i < 150 && game().pendingChoice?.id != 'ch2_b_rose_q';
      i++
    ) {
      if (game().pendingChoice?.id == 'ch2_b_rose_memory') {
        await game().selectChoice(game().pendingManualChoice!.options.last);
      }
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(game().pendingChoice?.id, 'ch2_b_rose_q');
    expect(game().sharedBooks, {'00091376'});
    expect(game().pendingBooks, isEmpty);
    expect(game().readVariable('global.ch2_b_pendulum'), isNot(true));
  });

  for (final cafeFirst in [false, true]) {
    testWidgets('library repeat and alternate order cafe=$cafeFirst', (
      tester,
    ) async {
      await start(second, 'ch2_b_title_choice');
      Future<void> turn(String target) async {
        for (var i = 0; i < 200 && game().pendingChoice?.id != target; i++) {
          if (game().isWaiting) await game().skipCurrentWait();
          if (game().pendingManualChoice != null &&
              game().pendingChoice?.id != 'ch2_b_title_choice') {
            await game().selectChoice(
              game().pendingManualChoice!.options.first,
            );
          }
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(game().pendingChoice?.id, target);
      }

      const lookup = 'ch2_b_title_choice';
      if (cafeFirst) {
        await game().selectChoice(game().pendingManualChoice!.options.last);
        await turn(lookup);
      }
      for (final code
          in cafeFirst ? ['00178342', '00091428'] : ['00091428', '00178342']) {
        expect(await game().receiveBook('yishijie://library/book-$code'), true);
        await turn(lookup);
        expect(await game().receiveBook('yishijie://library/book-$code'), true);
        expect(game().pendingBooks, [code]);
        final before = game().messages.length;
        await game().resolveBook(code, send: true);
        await turn(lookup);
        expect(game().messages.length, before + 2);
      }
      expect(game().messages.any((m) => m.text.contains('六楼')), false);
      expect(game().messages.any((m) => m.text.contains('你刚才问餐厅名字')), cafeFirst);
      expect(game().messages.any((m) => m.text.contains('你怎么想到这本')), !cafeFirst);
      expect(
        await game().receiveBook('yishijie://library/book-00091376'),
        true,
      );
      await turn('ch2_b_rose_q');
      expect(
        game().messages.where((m) => m.id.startsWith('ch2_b_copy_right_4_')),
        hasLength(1),
      );
    });
  }

  testWidgets('website catalog links return to chat and allow retries', (
    tester,
  ) async {
    const choice = 'ch2_b_title_choice';
    const correct = 'yishijie://library/book-00091376';
    await storage.saveSettings(
      const AppSettings(
        unlockAllChapters: true,
        fastMode: true,
        typingDelay: false,
        bgmEnabled: false,
        sfxEnabled: false,
      ),
    );
    await start(second, choice);
    final expected = game().pendingChoice!.options
        .where((o) => o.externalAction.isNotEmpty)
        .map((o) => 'yishijie://${o.externalAction}')
        .toList();
    const browser = bool.fromEnvironment('LIBRARY_BROWSER');
    final links = browser
        ? (jsonDecode(File('build/library-actions.json').readAsStringSync())
                  as List)
              .cast<String>()
        : expected;
    expect(links.toSet(), hasLength(52));
    expect(links, unorderedEquals(expected));
    Future<void> send(String url, [String target = choice]) async {
      final before = game().messages.length;
      expect(await game().applyWebsiteLink(url), isTrue, reason: url);
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (game().pendingChoice?.id == target) break;
        if (game().pendingManualChoice != null) {
          await game().selectChoice(game().pendingManualChoice!.options.first);
        }
      }
      expect(game().pendingChoice?.id, target, reason: url);
      expect(game().messages.length, greaterThan(before + 1), reason: url);
      expect(game().messages[before].text, url.split('-').last);
      if (target == choice) {
        expect(
          game().pendingManualChoice!.options.every(
            (o) => o.externalAction.isEmpty,
          ),
          true,
        );
      }
    }

    for (final bad in [
      '$correct?x=1',
      '$correct#x',
      'yishijie://library/book-12345678',
      'yishijie://library/book-91376',
    ]) {
      expect(await game().applyWebsiteLink(bad), isFalse);
    }
    const anotherRose = 'yishijie://library/book-00175546';
    await send(anotherRose);
    expect(game().messages.last.text, contains('512'));
    await resume();
    await send(anotherRose);
    expect(game().messages.last.text, contains('还是那本'));
    expect(game().readVariable('global.ch2_b_pendulum'), isNot(true));
    for (final url in links.where((l) => ![correct, anotherRose].contains(l))) {
      await send(url);
    }
    expect(game().readVariable('global.ch2_b_pendulum'), true);
    await send(correct, 'ch2_b_rose_q');
    expect(await game().applyWebsiteLink(correct), isFalse);
    expect(await game().applyWebsiteLink(anotherRose), isFalse);
  });

  const dayThreeOfflineWaits = {
    'ch2_b_lunch_2': Duration(minutes: 20),
    'ch2_b_te_wait_2': Duration(hours: 5),
    'ch2_d3_dawn_wait': Duration(hours: 8),
  };
  for (final entry in dayThreeOfflineWaits.entries) {
    test('Day 3 real offline interval at ${entry.key}', () async {
      final earliestStartMs = DateTime.now().millisecondsSinceEpoch;
      await start(second, entry.key);
      await until(() => reminders.scheduled);
      expect(game().isWaiting, isTrue);
      final latestStartMs = DateTime.now().millisecondsSinceEpoch;
      final deadlineMs = storage.loadChapterSave(second)!.waitResumeAtMs;
      expect(
        deadlineMs,
        inInclusiveRange(
          earliestStartMs + entry.value.inMilliseconds,
          latestStartMs + entry.value.inMilliseconds,
        ),
      );
    });
  }

  test('previous library waits resume online at the saved deadline', () async {
    for (final id in ['0857', '1052', '1057', '1247', '1931']) {
      final deadline = DateTime.now().millisecondsSinceEpoch + 60000;
      await storage.setActiveChapterId(second);
      await storage.saveChapterState(
        ChapterSaveState(
          chapterId: second,
          currentNodeId: 'n_${(int.parse(id) - 1).toString().padLeft(4, '0')}',
          waitResumeAtMs: deadline,
          waitNextNodeId: 'n_$id',
        ),
      );
      await resume();
      expect(game().isWaiting, true);
      expect(storage.loadChapterSave(second)!.waitResumeAtMs, deadline);
      await game().skipCurrentWait();
      await until(() => game().messages.isNotEmpty);
      expect(game().messages.first.text, '对方已上线');
      expect(game().story!.nodes, contains(game().currentNodeId));
    }
  });

  test('wait keeps the saved deadline and resumes just once', () async {
    await start(second, 'ch2_b_relief_2');
    await until(() => reminders.scheduled);
    final deadline = storage.loadChapterSave(second)!.waitResumeAtMs;
    expect(deadline, isNotNull);
    expect(reminders.scheduled, true);
    await resume();
    expect(game().isWaiting, true);
    expect(storage.loadChapterSave(second)!.waitResumeAtMs, deadline);
    await until(() => game().pendingChoice?.id == 'ch2_b_relief_q');
    expect(
      DateTime.now().millisecondsSinceEpoch,
      greaterThanOrEqualTo(deadline!),
    );
    await game().skipCurrentWait();
    expect(storage.loadChapterSave(second)!.waitResumeAtMs, isNull);
    expect(game().pendingChoice?.id, 'ch2_b_relief_q');
  });

  test(
    'expired offline wait advances to its saved successor on cold load',
    () async {
      await storage.setActiveChapterId(second);
      await storage.saveChapterState(
        ChapterSaveState(
          chapterId: second,
          currentNodeId: 'ch2_b_relief_2',
          waitResumeAtMs: DateTime.now().millisecondsSinceEpoch - 1000,
          waitNextNodeId: 'ch2_b_relief_q',
        ),
      );
      await resume();
      await until(() => game().pendingChoice?.id == 'ch2_b_relief_q');
      expect(storage.loadChapterSave(second)!.waitResumeAtMs, isNull);
      expect(reminders.scheduled, false);
      expect(game().messages, isEmpty);
    },
  );

  test(
    'timed reply restarts on load, actually times out and rewinds',
    () async {
      await start(first, 'n_0076');
      expect(game().choiceTotalTimeoutSec, 15);
      await until(() => (game().choiceRemainingSec ?? 15) <= 13);
      await resume();
      expect(game().choiceRemainingSec, greaterThanOrEqualTo(14));
      await until(
        () => game().messages.any((m) => m.text == '算了不等你了，我先找地方躲'),
        seconds: 20,
      );
      final history = storage.loadChapterSave(first)!.choiceHistory.single;
      expect(history.chosenText, '未及时回复');
      expect(history.checkpoint, isNotNull);
      await game().rewindToLastChoice();
      expect(game().pendingChoice?.id, 'n_0076');
      expect(game().messages, isEmpty);
    },
  );

  for (final alert in [0, 1, 2, 3]) {
    test('library search at alert $alert keeps the phone and signal', () async {
      await start(second, 'ch2_d3_check_alert', vars: {'library_alert': alert});
      if (alert >= 2) {
        await until(() => game().isWaiting);
        expect(game().currentNodeId, 'ch2_d3_near_wait');
        await game().skipCurrentWait();
      }
      await until(() => game().pendingChoice?.id == 'n_1986');
      expect(game().signalDropSeq, 0);
      expect(game().messages.any((m) => m.text.contains('警觉')), false);
    });
  }

  for (final replay in [false, true]) {
    test(
      'TF card, alert and one remaining signal bar, replay=$replay',
      () async {
        await storage.saveChapterSignalBars(second, 1);
        if (replay) await storage.saveCompletedChapters({second});
        await start(second, 'n_1977', vars: {'library_alert': 4});
        await game().selectChoice(game().pendingChoice!.options.first);
        await until(() => game().signalInterference);
        await until(() => game().isWaiting);
        expect(game().currentNodeId, 'ch2_d3_imp_wait');
        expect(game().readVariable('global.ch2_tf_card_found'), true);
        expect(game().signalTraces.single.id, 'clue_ch2_rose_tf_card');
        expect(pulses, 1);
        expect(game().isSignalLocked, false);
        expect(game().signalBars, replay ? GameController.maxSignalBars : 1);
        expect(storage.loadChapterSignalBars(second), 1);
        await game().rewindToLastChoice();
        expect(game().pendingChoice?.id, 'n_1977');
        expect(game().readVariable('global.ch2_tf_card_found'), isNull);
        expect(game().signalTraces, isEmpty);
        expect(storage.loadChapterSignalBars(second), 1);
      },
    );
  }

  for (final answer in [0, 1, 2]) {
    test(
      'library impostor only costs a signal bar on BE, answer=$answer',
      () async {
        await storage.saveChapterSignalBars(second, 2);
        await start(second, 'ch2_d3_check_alert', vars: {'library_alert': 4});
        await until(() => game().isWaiting);
        await game().skipCurrentWait();
        await until(() => game().pendingChoice?.id == 'ch2_d3_impostor_choice');
        expect(game().signalBars, 2);
        await game().selectChoice(game().pendingChoice!.options[answer]);
        if (answer == 2) {
          await until(
            () => game().pendingChoice?.id == 'ch2_d3_imp_counter_choice',
          );
          await game().selectChoice(game().pendingChoice!.options.single);
          await until(() => game().pendingChoice != null);
          expect(game().readVariable('global.ch2_outsmarted_impostor'), true);
        } else {
          await until(() => game().reachedBe);
        }
        expect(game().signalBars, answer == 2 ? 2 : 1);
        expect(storage.loadChapterSignalBars(second), game().signalBars);
      },
    );
  }

  test('BE rewind cancels reminders and skips a doomed choice', () async {
    await storage.saveChapterState(
      const ChapterSaveState(
        chapterId: first,
        reachedBe: true,
        choiceHistory: [
          ChoiceHistoryEntry(
            choiceNodeId: 'n_0007',
            chosenText: '我在',
            messageCountBefore: 0,
          ),
          ChoiceHistoryEntry(
            choiceNodeId: 'n_0390',
            chosenText: '喂喂！',
            messageCountBefore: 0,
          ),
        ],
      ),
    );
    await resume();
    reminders.scheduled = true;
    await game().rewindFromBe();
    expect(game().pendingChoice?.id, 'n_0007');
    expect(reminders.scheduled, false);
  });

  for (final dispose in [false, true]) {
    test('late choice save during ${dispose ? "dispose" : "rewind"}', () async {
      final slow = _SlowSave();
      await slow.init();
      storage = slow;
      await start(first, 'n_0007');
      final choice = game().pendingChoice!;
      await Future.wait([
        game().selectChoice(choice.options.first),
        game().selectChoice(choice.options.last),
      ]);
      expect(game().choiceHistory, hasLength(1));
      await slow.started.future.timeout(const Duration(seconds: 4));
      if (dispose) {
        game().dispose();
        current = null;
        slow.release.complete();
        await until(
          () => storage.loadChapterSave(first)?.currentNodeId == 'n_0015',
        );
      } else {
        final rewound = game().rewindToLastChoice();
        slow.release.complete();
        await rewound;
        expect(storage.loadChapterSave(first)!.currentNodeId, 'n_0007');
        expect(storage.loadChapterSave(first)!.messages, isEmpty);
      }
    });
  }

  test(
    'haptics preference survives reload without suppressing legacy captions',
    () async {
      expect(AppSettings.fromJson({}).storyHaptics, isTrue);
      await start(first, 'n_1458');
      await game().updateSettings(
        game().settings.copyWith(storyHaptics: false),
      );
      await resume();
      expect(game().settings.storyHaptics, isFalse);
      expect(
        await game().invokeStoryEffect(StoryEffects.pulse),
        EffectResult.disabled,
      );
      game().signalFeedbackForCurrentRun()(true);
      final caption = StoryNode.fromJson('caption', {
        'type': 'system_action',
        'actionType': 'vibrate',
        'actionParam': '提示',
        'next': 'n_1464',
      });
      expect(await StoryNodeExecutor.execute(caption, game()), 'n_1464');
      expect(game().messages.single.text, '提示');
      expect(pulses, 0);
      await game().selectChoice(game().pendingChoice!.options.first);
      await until(() => game().messages.any((m) => m.id.startsWith('n_1464_')));
      expect(pulses, 0);
    },
  );

  test(
    'signal overlay keeps paired impacts and rejects old route feedback',
    () async {
      final kinds = <PulseKind>[];
      feedback = DeviceFeedback(
        driver: (kind) async {
          kinds.add(kind);
        },
      );
      await start(first, 'n_1458');
      final send = game().signalFeedbackForCurrentRun();
      send(true);
      send(false);
      await game().jumpToNode('n_0007');
      send(true);
      expect(kinds, [PulseKind.heavy, PulseKind.vibration, PulseKind.medium]);
    },
  );

  test(
    'platform errors preserve the draft successor and do not add a caption',
    () async {
      feedback = DeviceFeedback(
        driver: (_) async => throw PlatformException(code: 'unavailable'),
      );
      await start(first, 'ch1_d3_1464_vib');
      await until(() => game().messages.isNotEmpty);
      expect(game().messages.first.id, startsWith('n_1464_'));
      expect(
        await game().invokeStoryEffect(StoryEffects.pulse),
        EffectResult.failed,
      );
    },
  );

  test('visual interference expires and never spends the last bar', () async {
    await storage.saveChapterSignalBars(second, 1);
    await start(second, 'n_1977');
    final seq = game().signalDropSeq;
    final action = StoryNode.fromJson('visual', {
      'type': 'system_action',
      'actionType': 'signal_glitch',
      'next': 'n_1980',
    });
    expect(await StoryNodeExecutor.execute(action, game()), 'n_1980');
    expect(game().signalInterference, true);
    await until(() => !game().signalInterference);
    expect(game().signalDropSeq, seq);
    expect(game().signalBars, 1);
    expect(game().isSignalLocked, false);
    expect(storage.loadChapterSignalBars(second), 1);
    expect(game().messages, isEmpty);
    expect(pulses, 0);
    await game().invokeStoryEffect(StoryEffects.interference);
    await game().jumpToNode('ch2_b_title_choice');
    expect(game().signalInterference, false);
    expect(
      await game().invokeStoryEffect('signal.decrement'),
      EffectResult.unsupported,
    );
    expect(game().signalBars, 1);
  });

  test('wait notification after rewind [T04-R2]', () async {
    await start(second, 'n_1977', vars: {'library_alert': 2});
    await game().selectChoice(game().pendingChoice!.options.last);
    await until(() => game().isWaiting && reminders.scheduled);
    await game().rewindToLastChoice();
    expect(game().isWaiting, false);
    expect(game().pendingChoice?.id, 'n_1977');
    expect(reminders.scheduled, isFalse);
  });

  test('missing optional haptic channel still advances to n_1464', () async {
    await start(first, 'n_1458');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    final node = game().story!.nodes['ch1_d3_1464_vib']!;
    await expectLater(
      StoryNodeExecutor.execute(node, game()),
      completion('n_1464'),
    );
    expect(game().pendingChoice?.id, 'n_1458');
  });

  test('late device completion after rewind [T04-R1]', () async {
    pause = Completer<void>();
    await start(first, 'n_1458');
    await game().selectChoice(game().pendingChoice!.options.first);
    await until(() => pulses == 1);
    expect(game().currentNodeId, 'ch1_d3_1464_vib');
    await game().rewindToLastChoice();
    expect(storage.loadChapterSave(first)!.currentNodeId, 'n_1458');
    pause!.complete();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final cursor = game().currentNodeId;
    expect(storage.loadChapterSave(first)!.currentNodeId, cursor);
    expect(game().messages, isEmpty);
    expect(game().choiceHistory, isEmpty);
    expect(cursor, 'n_1458');
    expect(game().pendingChoice?.id, 'n_1458');
    await game().selectChoice(game().pendingChoice!.options.first);
    await until(
      () =>
          pulses == 2 && game().messages.any((m) => m.id.startsWith('n_1464_')),
    );
    expect(game().choiceHistory, hasLength(1));
  });

  test('late schedule is cancelled before next route is scheduled', () async {
    reminders.delay = Completer<void>();
    await start(second, 'n_1977', vars: {'library_alert': 2});
    await game().selectChoice(game().pendingChoice!.options.first);
    await until(() => reminders.calls.contains('begin'));
    await game().rewindToLastChoice();
    await game().jumpToNode('ch2_b_relief_2');
    await until(() => game().isWaiting);
    reminders.delay!.complete();
    await until(
      () => reminders.calls.where((s) => s == 'scheduled').length == 2,
    );
    expect(
      reminders.calls,
      containsAllInOrder([
        'begin',
        'scheduled',
        'cancel',
        'begin',
        'scheduled',
      ]),
    );
    expect(reminders.scheduled, isTrue);
  });

  for (final action in ['switch', 'restart', 'dispose']) {
    test('ignore late haptic after $action', () async {
      pause = Completer<void>();
      await start(first, 'n_1458');
      await game().selectChoice(game().pendingChoice!.options.first);
      await until(() => pulses == 1);
      if (action == 'switch') {
        await storage.saveChapterState(
          const ChapterSaveState(
            chapterId: second,
            currentNodeId: 'ch2_b_title_choice',
          ),
        );
        await game().openChapter(second);
      } else if (action == 'restart') {
        await game().openChapter(first, restart: true);
        await until(() => game().pendingChoice?.id == 'n_0007');
      } else {
        game().dispose();
        current = null;
      }
      final chapter = action == 'switch' ? second : first;
      final before = storage.loadChapterSave(chapter)!.currentNodeId;
      pause!.complete();
      await Future<void>.delayed(Duration.zero);
      expect(storage.loadChapterSave(chapter)!.currentNodeId, before);
      if (current != null) expect(game().pendingChoice?.id, before);
    });
  }

  test(
    'stale option from a different choice cannot redirect a fresh route',
    () async {
      await start(first, 'n_0007');
      final stale = game().pendingChoice!.options.first;
      await game().jumpToNode('n_1458');
      await game().selectChoice(stale);
      expect(game().pendingChoice?.id, 'n_1458');
      expect(game().choiceHistory, isEmpty);
    },
  );
}
