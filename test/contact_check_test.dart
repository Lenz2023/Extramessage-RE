import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yishijie_comm/state/game_controller.dart';
import 'package:yishijie_comm/ui/character_page.dart';

void main() {
  testWidgets('profile and story flags', (t) async {
    final g = GameController();
    addTearDown(g.dispose);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 600);
    addTearDown(t.view.reset);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ChangeNotifierProvider<GameController>.value(
        value: g,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openCharacter(ctx, 'Miko', 'assets/icon/头像1.webp', null),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('甜品控'), findsOneWidget);
    await t.ensureVisible(find.text('动态'));
    await t.pumpAndSettle();
    await t.tap(find.text('动态'));
    await t.pumpAndSettle();
    expect(find.text('Miko 的动态'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('返回聊天'));
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    final flags = {'ch2_rose_known': true, 'ch2_move_known': true};
    expect(characterTags('miko', 'chapter_02', flags), hasLength(6));
    flags.clear();
    expect(characterTags('miko', 'chapter_02', flags), hasLength(4));
  });
}
