import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yishijie_comm/ui/gallery_page.dart';
import 'package:yishijie_comm/ui/widgets/smart_asset_image.dart';

Future<String> _makePngDataUri(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = Colors.teal,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return 'data:image/png;base64,${base64Encode(bytes!.buffer.asUint8List())}';
}

void main() {
  testWidgets('landscape photo auto-rotates 90 deg on portrait screen and can toggle', (
    tester,
  ) async {
    final landscapeUri = await tester.runAsync(() => _makePngDataUri(160, 90));
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoViewerPage(asset: landscapeUri!, title: 'S1-01'),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final rotated = tester.widget<RotatedBox>(find.byType(RotatedBox));
    expect(rotated.quarterTurns, 1);

    // Manual rotate button advances rotation by 90 degrees
    await tester.tap(find.byIcon(Icons.rotate_right_rounded));
    await tester.pump();
    expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 2);
  });

  testWidgets('portrait photo stays upright on portrait screen', (tester) async {
    final portraitUri = await tester.runAsync(() => _makePngDataUri(90, 120));
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoViewerPage(asset: portraitUri!, title: 'S2-06'),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final rotated = tester.widget<RotatedBox>(find.byType(RotatedBox));
    expect(rotated.quarterTurns, 0);
  });

  testWidgets('landscape photo stays upright on landscape screen', (tester) async {
    final landscapeUri = await tester.runAsync(() => _makePngDataUri(160, 90));
    tester.view.physicalSize = const Size(800, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoViewerPage(asset: landscapeUri!, title: 'S1-02'),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final rotated = tester.widget<RotatedBox>(find.byType(RotatedBox));
    expect(rotated.quarterTurns, 0);
  });

  testWidgets('AdaptiveChatPhoto renders landscape horizontally and portrait vertically', (
    tester,
  ) async {
    final landscapeUri = await tester.runAsync(() => _makePngDataUri(160, 90));
    final portraitUri = await tester.runAsync(() => _makePngDataUri(90, 120));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              AdaptiveChatPhoto(
                key: const ValueKey('land'),
                source: landscapeUri!,
                onTap: () {},
              ),
              AdaptiveChatPhoto(
                key: const ValueKey('port'),
                source: portraitUri!,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    final landSize = tester.getSize(find.byKey(const ValueKey('land')));
    final portSize = tester.getSize(find.byKey(const ValueKey('port')));
    expect(landSize.width, greaterThan(landSize.height));
    expect(portSize.height, greaterThan(portSize.width));
  });

  testWidgets('PhotoViewerPage.gallery supports smooth horizontal swipe between images', (
    tester,
  ) async {
    final landUri = await tester.runAsync(() => _makePngDataUri(160, 90));
    final portUri = await tester.runAsync(() => _makePngDataUri(90, 120));
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoViewerPage.gallery(
          items: [
            PhotoViewerItem(asset: landUri!, title: 'S2-NEW-01'),
            PhotoViewerItem(asset: portUri!, title: 'S2-06'),
          ],
          initialIndex: 0,
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();

    expect(find.text('S2-NEW-01'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-260, 0), 1200);
    await tester.pumpAndSettle();

    expect(find.text('S2-06'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
  });
}
