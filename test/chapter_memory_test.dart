import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/models/signal_trace_models.dart';
import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/asset_repository.dart';
import 'package:yishijie_comm/services/audio_service.dart';
import 'package:yishijie_comm/services/notification_service.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/state/game_controller.dart';

class _SilentAudio implements AudioService {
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
  Future<void> setDeadBgmLocked(bool locked) async {}

  @override
  void dispose() {}
}

class _SilentNotifications extends NotificationService {
  @override
  Future<void> init() async {}
}

Map<String, dynamic> _choice(Map<String, String> options) => {
  'type': 'choice',
  'options': [
    for (final entry in options.entries)
      {'text': entry.key, 'next': entry.value},
  ],
};

Map<String, dynamic> _set(String key, Object value, String next) => {
  'type': 'set_var',
  'varName': key,
  'varValue': value,
  'next': next,
};

class _MemoryRepository extends AssetRepository {
  @override
  Future<List<ChapterMeta>> loadManifest() async => [
    for (final id in ['chapter_01', 'chapter_02'])
      ChapterMeta.fromJson({'id': id, 'title': id, 'storyFile': id}),
  ];

  @override
  Future<List<DictionaryEntry>> loadDictionary() async => [];

  @override
  Future<List<GalleryItem>> loadGallery() async => [];

  @override
  Future<StoryGraph> loadStory(ChapterMeta chapter) async =>
      StoryGraph.fromJson({
        'id': chapter.id,
        'title': chapter.title,
        'entryNode': 'opening',
        'nodes': chapter.id == 'chapter_01'
            ? {
                'opening': _choice({'旧门票': 'ticket', '搜书': 'short'}),
                'ticket': {
                  'type': 'trace',
                  'traceId': 'clue_ch1_study_ticket',
                  'traceTitle': '旧门票',
                  'varName': 'global.ch1_study_ticket',
                  'varValue': true,
                  'next': 'short',
                },
                'short': _set('global.ch1_d3_escape', 'short', 'hold'),
                'hold': _choice({'停留': 'hold'}),
              }
            : {
                'opening': _choice({'熟悉的陌生人': 'familiar', '跳过': 'route'}),
                'familiar': _set('ch2_called_stranger', true, 'route'),
                'route': _choice({'夜潜': 'night', '白天取证': 'day'}),
                'night': _set('global.ch2_dropped_book', true, 'nightTrace'),
                'nightTrace': {
                  'type': 'trace',
                  'traceId': 'clue_ch2_rose_tf_card',
                  'traceTitle': 'Miko 带回原卡',
                  'text': 'Miko 带回原卡',
                  'varName': 'global.ch2_b_library_evidence',
                  'varValue': false,
                  'next': 'handoff',
                },
                'day': {
                  'type': 'trace',
                  'traceId': 'clue_ch2_rose_tf_card',
                  'traceTitle': '警方收存原卡',
                  'text': '警方收存原卡',
                  'varName': 'global.ch2_b_library_evidence',
                  'varValue': true,
                  'next': 'handoff',
                },
                'handoff': _choice({'停留': 'handoff'}),
              },
      });
}

Future<void> _waitForChoice(GameController controller, String id) async {
  for (var attempt = 0; attempt < 100; attempt++) {
    if (controller.pendingChoice?.id == id) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Expected $id, got ${controller.pendingChoice?.id}');
}

Future<void> _choose(GameController controller, String text) async {
  await controller.selectChoice(
    controller.pendingChoice!.options.singleWhere(
      (option) => option.text == text,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'one save can resume, rewind evidence, and restart each chapter',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      GameController createController() => GameController(
        repo: _MemoryRepository(),
        storage: storage,
        audio: _SilentAudio(),
        notifications: _SilentNotifications(),
      );
      await storage.init();
      await storage.saveSettings(
        const AppSettings(
          fastMode: true,
          typingDelay: false,
          bgmEnabled: false,
          sfxEnabled: false,
          unlockAllChapters: true,
        ),
      );

      var controller = createController();
      SignalTraceRecord? evidence() => controller.signalTraces
          .where((trace) => trace.id == 'clue_ch2_rose_tf_card')
          .firstOrNull;
      await controller.init();
      await _waitForChoice(controller, 'opening');
      await _choose(controller, '旧门票');
      await _waitForChoice(controller, 'hold');
      expect(controller.readVariable('global.ch1_study_ticket'), true);

      await controller.openChapter('chapter_02');
      await _choose(controller, '熟悉的陌生人');
      await _waitForChoice(controller, 'route');
      await _choose(controller, '夜潜');
      await _waitForChoice(controller, 'handoff');
      expect(controller.readVariable('global.ch2_b_library_evidence'), false);
      expect(controller.readVariable('global.ch2_dropped_book'), true);
      expect(evidence()?.entries.single.text, 'Miko 带回原卡');
      controller.dispose();

      controller = createController();
      addTearDown(controller.dispose);
      await controller.init();
      await _waitForChoice(controller, 'handoff');
      expect(controller.readVariable('ch2_called_stranger'), true);
      expect(controller.readVariable('global.ch1_d3_escape'), 'short');
      await controller.rewindToLastChoice();
      await _waitForChoice(controller, 'route');
      expect(controller.readVariable('ch2_called_stranger'), true);
      expect(controller.readVariable('global.ch2_b_library_evidence'), isNull);
      expect(controller.readVariable('global.ch2_dropped_book'), isNull);
      expect(evidence(), isNull);
      expect(controller.signalTraces.single.id, 'clue_ch1_study_ticket');
      await _choose(controller, '白天取证');
      await _waitForChoice(controller, 'handoff');
      expect(controller.readVariable('global.ch2_b_library_evidence'), true);
      expect(evidence()?.entries.single.text, '警方收存原卡');

      await controller.openChapter('chapter_02', restart: true);
      expect(controller.readVariable('ch2_called_stranger'), isNull);
      expect(controller.readVariable('global.ch2_b_library_evidence'), isNull);
      expect(evidence(), isNull);
      expect(controller.signalTraces.single.id, 'clue_ch1_study_ticket');
      expect(controller.readVariable('global.ch1_study_ticket'), true);
      expect(controller.readVariable('global.ch1_d3_escape'), 'short');
      await controller.openChapter('chapter_01', restart: true);
      await _choose(controller, '搜书');
      await _waitForChoice(controller, 'hold');
      expect(controller.readVariable('global.ch1_study_ticket'), isNull);
      expect(controller.signalTraces, isEmpty);
    },
  );

  test('legacy save loads without inventing an old choice checkpoint', () {
    final save = ChapterSaveState.fromJson({
      'chapterId': 'chapter_02',
      'choiceHistory': [
        {'choiceNodeId': 'opening', 'chosenText': '熟悉的陌生人'},
      ],
    });
    expect(save.storyVariables, isEmpty);
    expect(save.choiceHistory.single.checkpoint, isNull);
  });
}
