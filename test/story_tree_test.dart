import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/asset_repository.dart';
import 'package:yishijie_comm/services/audio_service.dart';
import 'package:yishijie_comm/services/notification_service.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/state/game_controller.dart';
import 'package:yishijie_comm/ui/story_tree_page.dart';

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

class _RealCh2Repo extends AssetRepository {
  @override
  Future<List<ChapterMeta>> loadManifest() async => [
    ChapterMeta.fromJson({
      'id': 'chapter_01',
      'title': '第一章',
      'storyFile': 'stories/chapter_01.json',
      'order': 1,
    }),
    ChapterMeta.fromJson({
      'id': 'chapter_02',
      'title': '第二章',
      'storyFile': 'stories/chapter_02.json',
      'order': 2,
    }),
  ];

  @override
  Future<List<DictionaryEntry>> loadDictionary() async => const [];

  @override
  Future<List<GalleryItem>> loadGallery() async => const [];

  @override
  Future<StoryGraph> loadStory(ChapterMeta chapter) async {
    final raw = File('assets/data/${chapter.storyFile}').readAsStringSync();
    return StoryGraph.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}

void main() {
  testWidgets(
    'StoryTreePage renders review-tool style branching tree with Day/CG/BE filters and click-to-jump',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.init();
      await storage.saveSettings(
        const AppSettings(
          developerMode: true,
          unlockAllChapters: true,
          typingDelay: false,
          bgmEnabled: false,
          sfxEnabled: false,
        ),
      );

      final game = GameController(
        repo: _RealCh2Repo(),
        storage: storage,
        audio: _QuietAudio(),
        notifications: _SilentNotifications(),
      );
      addTearDown(game.dispose);

      await game.init();
      await game.openChapter('chapter_02');

      bool? popped;
      await tester.pumpWidget(
        ChangeNotifierProvider<GameController>.value(
          value: game,
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    popped = await Navigator.of(ctx).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => const StoryTreePage(),
                      ),
                    );
                  },
                  child: const Text('open-tree'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open-tree'));
      await tester.pumpAndSettle();

      // Tree canvas + Day / BE / CG classification pills exist
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.textContaining('仅 BE'), findsOneWidget);
      expect(find.textContaining('仅 CG'), findsOneWidget);
      expect(find.text('Day1'), findsAtLeastNWidgets(1));
      expect(find.text('Day2'), findsOneWidget);
      expect(find.text('Day3'), findsOneWidget);

      // Switch to "全部" (all 3 days, hundreds of blocks) and verify viewport
      // virtualization keeps mounted node cards strictly bounded instead of
      // building all blocks eagerly.
      await tester.tap(find.textContaining('全部 ('));
      await tester.pumpAndSettle();
      final mountedCards = find
          .descendant(
            of: find.byType(InteractiveViewer),
            matching: find.byType(GestureDetector),
          )
          .evaluate()
          .length;
      expect(mountedCards, greaterThan(0));
      expect(mountedCards, lessThan(120));

      // Zoom out toward ~45% and drag down: verify scale actually zooms out
      // and nodes fill the viewport without leaving the lower screen blank.
      final iv = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      final ctrl = iv.transformationController!;
      final zoomOutBtn = find.byIcon(Icons.remove_rounded);
      await tester.tap(zoomOutBtn);
      await tester.tap(zoomOutBtn);
      await tester.tap(zoomOutBtn);
      await tester.pumpAndSettle();
      expect(ctrl.value.storage[0].abs(), lessThan(0.55));
      await tester.drag(find.byType(InteractiveViewer), const Offset(0, -360));
      await tester.pumpAndSettle();
      final zoomedCards = find
          .descendant(
            of: find.byType(InteractiveViewer),
            matching: find.byType(GestureDetector),
          )
          .evaluate()
          .length;
      expect(zoomedCards, greaterThan(8));

      // Tap Day2 then filter CG -> should focus a CG block and show jump dock
      await tester.tap(find.text('Day2').first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('仅 CG'));
      await tester.pumpAndSettle();

      expect(find.textContaining('匹配 1/'), findsOneWidget);
      expect(find.textContaining('跳转到此处'), findsOneWidget);

      // Click jump button -> jumps to that Day2 CG node, unlocks preceding moments, and pops true
      await tester.tap(find.textContaining('跳转到此处'));
      await tester.pumpAndSettle();

      expect(popped, isTrue);
      // Preceding Ch1 moments + Ch2 Day 1 moment (n_0201) should now be unlocked!
      expect(
        game.moments.map((m) => m.id),
        containsAll(['chapter_01_n_0449', 'chapter_02_n_0201']),
      );
    },
  );
}
