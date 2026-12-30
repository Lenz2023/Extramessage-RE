import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/ui/widgets/player_avatar.dart';
import 'package:yishijie_comm/ui/widgets/smart_asset_image.dart';
import 'package:yishijie_comm/ui/character_page.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/state/game_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  test('player avatar survives reopening and reset', () async {
    SharedPreferences.setMockInitialValues({});
    final a = StorageService();
    await a.init();
    await a.savePlayerAvatar('data:image/png;base64,abc');
    final b = StorageService();
    await b.init();
    expect(b.playerAvatar, a.playerAvatar);
    expect(b.playerAvatar, isNotNull);
    await b.savePlayerAvatar(null);
    expect(a.playerAvatar, isNull);
  });
  testWidgets('avatar menu and latest photo', (t) async {
    final g = GameController();
    addTearDown(g.dispose);
    for (final asset in ['', 'assets/icon/头像2.webp', 'assets/icon/头像3.webp']) {
      g.moments.add(
        MomentPost(
          id: asset,
          chapterId: 'chapter_01',
          speaker: 'miko',
          text: 'hi',
          imageId: '',
          asset: asset,
          timestampMs: 0,
        ),
      );
    }
    await t.pumpWidget(
      ChangeNotifierProvider<GameController>.value(
        value: g,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Column(
                children: [
                  const PlayerAvatar(56),
                  TextButton(
                    onPressed: () => openCharacter(
                      ctx,
                      'Miko',
                      'assets/icon/头像1.webp',
                      null,
                    ),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byType(PlayerAvatar));
    await t.pumpAndSettle();
    expect(find.text('从相册选择头像'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(
      t.widget<SmartAssetImage>(find.byType(SmartAssetImage).first).source,
      'assets/icon/头像2.webp',
    );
  });
}
