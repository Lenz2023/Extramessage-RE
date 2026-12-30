import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yishijie_comm/state/game_controller.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/ui/widgets/player_avatar.dart';
import 'package:yishijie_comm/ui/profile_page.dart';

void main() {
  testWidgets('drag zoom crop bounds', (t) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
    final pic = recorder.endRecording();
    final image = pic.toImageSync(800, 400);
    Rect? crop;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async {
                crop = await Navigator.push<Rect>(
                  ctx,
                  MaterialPageRoute(builder: (_) => AvatarCrop(image)),
                );
              },
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Slider));
    await t.pumpAndSettle();
    await t.drag(find.byType(RawImage), const Offset(2000, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('保存头像'));
    await t.pumpAndSettle();
    expect(crop!.left, closeTo(0, .01));
    expect(crop!.width, lessThan(400));
    expect(crop!.width, crop!.height);
    image.dispose();
    pic.dispose();
  });
  testWidgets('nickname and diagnostic position', (t) async {
    final storage = StorageService(inMemory: true);
    await storage.init();
    final g = GameController(storage: storage);
    addTearDown(g.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider<GameController>.value(
        value: g,
        child: MaterialApp(
          home: ProfilePage(onReturnToChat: () {}, onDiagnostics: () {}),
        ),
      ),
    );
    await t.tap(find.text('设置昵称'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '小白');
    await t.pump();
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(storage.playerName, '小白');
    expect(find.text('小白'), findsOneWidget);
    await t.scrollUntilVisible(find.text('通用与聊天设置'), 150);
    expect(
      t.getTopLeft(find.text('诊断日志')).dy,
      lessThan(t.getTopLeft(find.text('通用与聊天设置')).dy),
    );
  });
}

