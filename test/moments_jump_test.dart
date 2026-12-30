import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/asset_repository.dart';
import 'package:yishijie_comm/services/audio_service.dart';
import 'package:yishijie_comm/services/notification_service.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/state/game_controller.dart';

class _QuietAudio implements AudioService {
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

class _SilentNotifications extends NotificationService {
  @override
  Future<void> init() async {}

  @override
  Future<void> cancelScheduledOnlineNotification() async {}

  @override
  Future<void> scheduleOfflineBurstNotifications({
    required int startAtMs,
    required List<ScheduledNotificationItem> items,
    required bool playSound,
  }) async {}
}

class _FakeRepo extends AssetRepository {
  final List<ChapterMeta> metas;
  final Map<String, StoryGraph> stories;
  _FakeRepo(this.metas, this.stories);

  @override
  Future<List<ChapterMeta>> loadManifest() async => metas;

  @override
  Future<List<DictionaryEntry>> loadDictionary() async => const [];

  @override
  Future<List<GalleryItem>> loadGallery() async => const [];

  @override
  Future<StoryGraph> loadStory(ChapterMeta chapter) async =>
      stories[chapter.id]!;
}

ChapterMeta _meta(String id, int order) => ChapterMeta(
  id: id,
  title: id,
  subtitle: '',
  order: order,
  isExtra: false,
  cover: '',
  storyFile: '$id.json',
  daysCount: 3,
  nodeCount: 10,
  choiceCount: 1,
  waitCount: 0,
  beCount: 0,
);

StoryGraph _story(String id, String entry, Map<String, StoryNode> nodes) =>
    StoryGraph(
      id: id,
      title: id,
      subtitle: '',
      isExtra: false,
      entryNode: entry,
      days: const [],
      nodes: nodes,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('init migrates legacy S2-01 moment and gallery to S2-NEW-02', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    await storage.init();
    await storage.saveMoments(const [
      MomentPost(
        id: 'chapter_02_n_0201',
        chapterId: 'chapter_02',
        speaker: 'miko',
        text: '美少女！美少女！美少女！o(≧ロ≦)o',
        imageId: 'S2-01',
        asset: 'assets/photo/S2-01.webp',
        timestampMs: 1000,
        liked: true,
        comments: [MomentComment(author: '我', text: '旧评论', timestampMs: 1001)],
      ),
    ]);
    await storage.saveUnlockedGallery({'S1-01', 'S2-01'});

    final ch1 = _story('chapter_01', 'a', {
      'a': const StoryNode(
        id: 'a',
        type: 'choice',
        options: [ChoiceOption(text: 'hi', next: 'a')],
      ),
    });
    final game = GameController(
      repo: _FakeRepo([_meta('chapter_01', 1)], {'chapter_01': ch1}),
      storage: storage,
      audio: _QuietAudio(),
      notifications: _SilentNotifications(),
    );
    addTearDown(game.dispose);

    await game.init();

    expect(game.moments.single.imageId, 'S2-NEW-02');
    expect(game.moments.single.asset, 'assets/photo/S2-NEW-02.webp');
    expect(game.moments.single.liked, isTrue);
    expect(game.moments.single.comments.single.text, '旧评论');
    expect(game.unlockedGallery, contains('S2-NEW-02'));
    expect(game.unlockedGallery, isNot(contains('S2-01')));
    expect(storage.loadMoments().single.asset, 'assets/photo/S2-NEW-02.webp');
  });

  test(
    'jumpToNode unlocks all preceding moments across earlier chapters and current chapter only before target',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.init();
      await storage.saveSettings(
        const AppSettings(
          unlockAllChapters: true,
          typingDelay: false,
          bgmEnabled: false,
          sfxEnabled: false,
        ),
      );

      final ch1 = _story('chapter_01', 'c1_start', {
        'c1_start': const StoryNode(
          id: 'c1_start',
          type: 'moment',
          speaker: 'miko',
          text: 'ch1-m1',
          imageId: 'S1-01',
          asset: 'assets/photo/S1-01.webp',
          next: 'c1_m2',
        ),
        'c1_m2': const StoryNode(
          id: 'c1_m2',
          type: 'moment',
          speaker: 'miko',
          text: 'ch1-m2',
          imageId: 'S1-05',
          asset: 'assets/photo/S1-05.webp',
          next: 'c1_end',
        ),
        'c1_end': const StoryNode(
          id: 'c1_end',
          type: 'choice',
          options: [ChoiceOption(text: 'ok', next: 'c1_end')],
        ),
      });

      final ch2 = _story('chapter_02', 'c2_start', {
        'c2_start': const StoryNode(
          id: 'c2_start',
          type: 'moment',
          speaker: 'miko',
          text: 'ch2-m1',
          imageId: 'S2-NEW-02',
          asset: 'assets/photo/S2-NEW-02.webp',
          next: 'c2_branch',
        ),
        'c2_branch': const StoryNode(
          id: 'c2_branch',
          type: 'choice',
          options: [
            ChoiceOption(text: 'A', next: 'c2_mA'),
            ChoiceOption(text: 'B', next: 'c2_mB'),
          ],
        ),
        'c2_mA': const StoryNode(
          id: 'c2_mA',
          type: 'moment',
          speaker: 'miko',
          text: 'ch2-mA',
          imageId: 'S2-04',
          asset: 'assets/photo/S2-04.webp',
          next: 'c2_target',
        ),
        'c2_mB': const StoryNode(
          id: 'c2_mB',
          type: 'moment',
          speaker: 'miko',
          text: 'ch2-mB',
          imageId: 'S2-05',
          asset: 'assets/photo/S2-05.webp',
          next: 'c2_target',
        ),
        'c2_target': const StoryNode(
          id: 'c2_target',
          type: 'choice',
          options: [ChoiceOption(text: 'continue', next: 'c2_after')],
        ),
        'c2_after': const StoryNode(
          id: 'c2_after',
          type: 'moment',
          speaker: 'miko',
          text: 'ch2-after',
          imageId: 'S2-08',
          asset: 'assets/photo/S2-08.webp',
          next: 'c2_target',
        ),
      });

      final game = GameController(
        repo: _FakeRepo(
          [_meta('chapter_01', 1), _meta('chapter_02', 2)],
          {'chapter_01': ch1, 'chapter_02': ch2},
        ),
        storage: storage,
        audio: _QuietAudio(),
        notifications: _SilentNotifications(),
      );
      addTearDown(game.dispose);

      await game.init();
      await game.openChapter('chapter_02');
      await game.jumpToNode('c2_target');

      final ids = game.moments.map((m) => m.id).toList();
      expect(ids, containsAll([
        'chapter_01_c1_start',
        'chapter_01_c1_m2',
        'chapter_02_c2_start',
        'chapter_02_c2_mA',
        'chapter_02_c2_mB',
      ]));
      expect(ids, isNot(contains('chapter_02_c2_after')));
      expect(
        game.unlockedGallery,
        containsAll(['S1-01', 'S1-05', 'S2-NEW-02', 'S2-04', 'S2-05']),
      );
      expect(game.unlockedGallery, isNot(contains('S2-08')));

      // Jumping again does not create duplicate moments
      await game.jumpToNode('c2_target');
      expect(game.moments, hasLength(5));
    },
  );
}
