import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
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
    bool allowRetry = true,
  }) async {}
  @override
  Future<void> playMessageSend({required bool enabled}) async {}
  @override
  Future<void> playMessageNotify({required bool enabled}) async {}
  @override
  Future<void> playSignalDrop({required bool enabled}) async {}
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
    expect(
      await game().applyWebsiteLink('yishijie://library/bookmark-2014'),
      true,
    );
    await settleTurn();
    await playToward('ch2_b_apply_q');
    await choose(game().pendingChoice!.options[1]);
    await playToward('n_2075', stop: () => game().chapterCompleted);
    checkNight(viaWebsite: true);
    await resume();
    checkNight(viaWebsite: true);
    await rewindTo('ch2_b_apply_q');
    expect(evidence(), isEmpty);
    expect(game().readVariable('global.ch2_b_to_night'), isNull);
    expect(game().readVariable('global.ch2_b_cat'), true);
    await resume();
    expect(game().pendingChoice?.id, 'ch2_b_apply_q');
    expect(game().readVariable('global.ch2_b_cat'), true);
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

  test(
    'website bookmark is once per history, including after reload',
    () async {
      const id = 'ch2_b_title_choice';
      const link = 'yishijie://library/bookmark-2014';
      await start(second, id);
      expect(game().pendingManualChoice, isNull);
      expect(
        await game().applyWebsiteLink('yishijie://library/unknown'),
        isFalse,
      );
      await game().selectChoice(game().pendingChoice!.options.last);
      expect(game().choiceHistory, isEmpty);
      expect(await game().applyWebsiteLink(link), isTrue);
      await until(() => game().pendingChoice?.id == id);
      expect(game().readVariable('global.ch2_b_cat'), true);
      expect(game().messages.last.text, '伞柄还是歪的……');
      await resume();
      expect(await game().applyWebsiteLink(link), isFalse);
      expect(game().choiceHistory, hasLength(1));
      await game().rewindToLastChoice();
      expect(game().readVariable('global.ch2_b_cat'), isNull);
      expect(await game().applyWebsiteLink(link), isTrue);
      await until(() => game().pendingChoice?.id == id);
      expect(game().choiceHistory, hasLength(1));
    },
  );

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

  for (final replay in [false, true]) {
    test(
      'TF card, alert and one remaining signal bar, replay=$replay',
      () async {
        await storage.saveChapterSignalBars(second, 1);
        if (replay) await storage.saveCompletedChapters({second});
        await start(second, 'n_1977', vars: {'library_alert': 2});
        await game().selectChoice(game().pendingChoice!.options.first);
        await until(() => game().isWaiting);
        expect(game().currentNodeId, 'ch2_d3_imp_wait');
        expect(game().readVariable('global.ch2_tf_card_found'), true);
        expect(game().signalTraces.single.id, 'clue_ch2_rose_tf_card');
        expect(pulses, 1);
        expect(game().isSignalLocked, !replay);
        expect(game().signalBars, replay ? GameController.maxSignalBars : 0);
        expect(storage.loadChapterSignalBars(second), replay ? 1 : 0);
        await game().rewindToLastChoice();
        expect(game().pendingChoice?.id, 'n_1977');
        expect(game().readVariable('global.ch2_tf_card_found'), isNull);
        expect(game().signalTraces, isEmpty);
        expect(storage.loadChapterSignalBars(second), replay ? 1 : 0);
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
