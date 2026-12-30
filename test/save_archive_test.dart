import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/models/signal_trace_models.dart';
import 'package:yishijie_comm/services/audio_service.dart';
import 'package:yishijie_comm/services/save_archive.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/state/game_controller.dart';
import 'package:yishijie_comm/ui/settings_page.dart';

class _SilentAudio implements AudioService {
  @override
  Future<void> syncBgm({
    required bool enabled,
    required bool oldBgm,
    double volume = 1.0,
    bool allowRetry = true,
  }) async {}

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'StorageService universal ZIP, JSON, and legacy YSJ1 backup round-trip & integrity checks',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.init();

      await storage.setActiveChapterId('chapter_02');
      await storage.saveSignalBars(3);
      await storage.saveCompletedChapters({'chapter_01'});
      await storage.saveUnlockedGallery({'S1-01', 'S2-NEW-02'});
      await storage.saveUnlockedDictionary({'平行世界'});
      await storage.saveGlobalVariables({'global.cake_promise': true});
      await storage.saveMoments([
        const MomentPost(
          id: 'chapter_02_n_0201',
          chapterId: 'chapter_02',
          speaker: 'miko',
          text: '新动态',
          imageId: 'S2-NEW-02',
          asset: 'assets/photo/S2-NEW-02.webp',
          timestampMs: 123456,
        ),
      ]);
      await storage.saveSignalTraces([
        const SignalTraceRecord(
          id: 'clue_1',
          title: '红丝绒蛋糕约定',
          category: 'memory',
          status: 'pending',
          entries: [],
          updatedAtMs: 1000,
        ),
      ]);
      await storage.markLaunchSeen();

      // 1. Standard ZIP archive export + inspect + restore
      final zipBytes = await storage.exportSaveZipBytes();
      expect(SaveArchive.looksLikeZip(zipBytes), isTrue);

      final zipFiles = await SaveArchive.decodeZip(zipBytes);
      expect(zipFiles.keys, containsAll(['save.json', 'README.txt']));
      expect(utf8.decode(zipFiles['README.txt']!), contains('异次元通讯'));

      final preview = await storage.inspectSaveBytes(zipBytes);
      expect(preview.formatLabel, 'ZIP 存档压缩包');
      expect(preview.schema, 2);
      expect(preview.completedChaptersCount, 1);
      expect(preview.unlockedGalleryCount, 2);
      expect(preview.momentsCount, 1);
      expect(preview.signalTracesCount, 1);

      // Corrupted ZIP byte must be rejected by CRC-32 check
      final tamperedZip = Uint8List.fromList(zipBytes);
      tamperedZip[42] ^= 0xFF;
      await expectLater(
        storage.importSaveBytes(tamperedZip),
        throwsA(isA<FormatException>()),
      );

      // Restore ZIP into fresh storage (preserving local launch flag)
      SharedPreferences.setMockInitialValues({});
      final restoredZip = StorageService();
      await restoredZip.init();
      await restoredZip.markLaunchSeen();
      await restoredZip.importSaveBytes(zipBytes);
      expect(restoredZip.getActiveChapterId(), 'chapter_02');
      expect(restoredZip.loadSignalBars(), 3);
      expect(restoredZip.loadUnlockedGallery(), contains('S2-NEW-02'));
      expect(restoredZip.loadMoments().single.id, 'chapter_02_n_0201');
      expect(restoredZip.hasSeenLaunch, isTrue);

      // 2. Universal JSON document export + UTF-8 BOM + checksum tamper check
      final jsonBytes = storage.exportSaveJsonBytes();
      final bomJson = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...jsonBytes]);
      final jsonPreview = await storage.inspectSaveBytes(bomJson);
      expect(jsonPreview.formatLabel, 'JSON 存档文档');

      final tamperedJsonText = utf8
          .decode(jsonBytes)
          .replaceFirst('S2-NEW-02', 'S2-TAMPER');
      await expectLater(
        storage.importSaveBytes(Uint8List.fromList(utf8.encode(tamperedJsonText))),
        throwsA(isA<FormatException>()),
      );

      SharedPreferences.setMockInitialValues({});
      final restoredJson = StorageService();
      await restoredJson.init();
      await restoredJson.importSaveBytes(bomJson);
      expect(restoredJson.loadGlobalVariables()['global.cake_promise'], isTrue);

      // 3. Legacy YSJ1. text saved as .txt bytes still imports seamlessly
      final legacyTxtBytes = Uint8List.fromList(
        utf8.encode(storage.exportSaveCode()),
      );
      final legacyPreview = await storage.inspectSaveBytes(legacyTxtBytes);
      expect(legacyPreview.formatLabel, 'YSJ1 备份密钥');
      SharedPreferences.setMockInitialValues({});
      final restoredLegacy = StorageService();
      await restoredLegacy.init();
      await restoredLegacy.importSaveBytes(legacyTxtBytes);
      expect(restoredLegacy.getActiveChapterId(), 'chapter_02');
    },
  );

  testWidgets(
    'Redesigned SettingsPage renders clean grouped layout, live search, sub-pages, and ZIP/JSON sheets',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.init();
      final game = GameController(storage: storage, audio: _SilentAudio());
      addTearDown(game.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<GameController>.value(
          value: game,
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Main screen matches clean dark grouped structure
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('账号与资料'), findsOneWidget);
      expect(find.text('功能'), findsOneWidget);
      expect(find.text('消息通知'), findsOneWidget);
      expect(find.text('声音与播放'), findsOneWidget);
      expect(find.text('通用'), findsOneWidget);
      expect(find.text('存档与数据'), findsOneWidget);
      expect(find.text('导出存档'), findsOneWidget);
      expect(find.text('导入存档'), findsOneWidget);
      expect(find.text('关于异次元通讯与帮助'), findsOneWidget);

      // Live search filters settings cleanly
      await tester.enterText(find.byType(TextField), 'BGM');
      await tester.pump();
      expect(find.text('声音与播放'), findsOneWidget);
      expect(find.text('导出存档'), findsNothing);

      // Clear search
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();

      // Open Export Save sheet and verify ZIP + JSON + YSJ1 entries
      await tester.tap(find.text('导出存档'));
      await tester.pumpAndSettle();
      expect(find.text('下载存档压缩包 (.zip)'), findsOneWidget);
      expect(find.text('下载通用文档 (.json)'), findsOneWidget);
      expect(find.textContaining('YSJ1'), findsOneWidget);
      Navigator.of(tester.element(find.text('导出存档备份'))).pop();
      await tester.pumpAndSettle();

      // Open Import Save sheet and verify file picker + paste fallback
      await tester.tap(find.text('导入存档'));
      await tester.pumpAndSettle();
      expect(find.text('选择存档文件 (.zip / .json / .txt)'), findsOneWidget);
      expect(find.text('粘贴旧版密钥或 JSON 文本'), findsOneWidget);
      Navigator.of(tester.element(find.text('导入存档恢复'))).pop();
      await tester.pumpAndSettle();

      // Navigate into Audio sub-page and verify volume sliders (no on/off switches)
      await tester.tap(find.text('声音与播放'));
      await tester.pumpAndSettle();
      expect(find.text('背景音乐 (BGM)'), findsOneWidget);
      expect(find.text('背景音乐版本'), findsOneWidget);
      expect(find.text('消息提示音'), findsOneWidget);
      expect(find.text('按键与发送音效'), findsOneWidget);
      expect(find.text('角色语音'), findsOneWidget);
      expect(find.byType(Slider), findsNWidgets(4));
      expect(find.byType(Switch), findsNothing);

      // Legacy bool-only settings JSON should migrate cleanly to 0.0 / 1.0 volumes
      final migrated = AppSettings.fromJson({
        'bgmEnabled': false,
        'sfxEnabled': false,
        'voiceEnabled': true,
      });
      expect(migrated.bgmVolume, 0.0);
      expect(migrated.notifyVolume, 0.0);
      expect(migrated.sfxVolume, 0.0);
      expect(migrated.voiceVolume, 1.0);
      expect(migrated.bgmEnabled, isFalse);
      expect(migrated.notifyEnabled, isFalse);
      expect(migrated.voiceEnabled, isTrue);

      // Go back and verify About -> Credits page and Demo 3 version
      Navigator.of(tester.element(find.text('声音与播放'))).pop();
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('关于异次元通讯与帮助'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Demo 3'), findsAtLeastNWidgets(1));
      await tester.tap(find.text('感谢名单'));
      await tester.pumpAndSettle();
      expect(find.text('《异次元通讯》全体制作人员'), findsOneWidget);
      expect(find.text('《次元复苏》全体维护人员'), findsOneWidget);
      expect(find.text('排名不分先后'), findsOneWidget);
      for (final name in [
        'Lenz',
        '程陌尘',
        '梦游人',
        '被吃掉的EX',
        '塔菲',
        '莫逍遥',
        '双面人',
      ]) {
        expect(find.text(name), findsOneWidget);
      }
    },
  );
}
