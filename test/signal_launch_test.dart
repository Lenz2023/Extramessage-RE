import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yishijie_comm/services/storage_service.dart';
import 'package:yishijie_comm/ui/widgets/signal_launch.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('startup sounds are PCM and leave a quiet tail before BGM', () async {
    for (final (cue, limit) in [
      ('sweep', 2.54),
      ('full', 10.06),
      ('full_lost', 10.06),
      ('short', 3.76),
      ('short_lost', 3.76),
    ]) {
      final wav = await rootBundle.load('assets/music/launch_$cue.bin');
      expect(wav.getUint32(0), 0x52494646);
      expect(wav.getUint32(8), 0x57415645);
      expect(wav.getUint16(20, Endian.little), 1);
      final seconds =
          wav.getUint32(40, Endian.little) / wav.getUint32(28, Endian.little);
      expect(seconds, inInclusiveRange(limit - .5, limit - .05));
    }
  });
  test('launch completion belongs to the device, not a save', () async {
    SharedPreferences.setMockInitialValues({});
    final first = StorageService();
    await first.init();
    final before = first.exportSaveCode();
    expect(first.hasSeenLaunch, isFalse);
    await first.markLaunchSeen();
    final next = StorageService();
    await next.init();
    expect(next.hasSeenLaunch, isTrue);
    await next.importSaveCode(before);
    expect(next.hasSeenLaunch, isTrue);
  });

  for (final quick in [false, true]) {
    for (final locked in [false, true]) {
      testWidgets('startup returning=$quick locked=$locked', (tester) async {
        var count = 0;
        var scans = 0;
        Widget screen(bool ready) => Directionality(
          textDirection: TextDirection.ltr,
          child: SignalLaunch(
            ready: ready,
            returning: ready && quick,
            locked: ready && locked,
            onScan: () => scans++,
            onDone: () => count++,
          ),
        );
        await tester.pumpWidget(screen(false));
        await tester.pump(const Duration(milliseconds: 920));
        expect(scans, 0);
        await tester.pumpWidget(screen(true));
        await tester.pump(const Duration(milliseconds: 1636));
        expect(scans, 1);
        await tester.pump();
        expect(
          find.bySemanticsLabel(locked ? '无信号，连接失败' : '正在初始化通讯'),
          findsOneWidget,
        );
        final ms = quick ? 3760 : 10060;
        for (int i = 0; i < 19; i++) {
          await tester.pump(Duration(milliseconds: ms ~/ 20));
          if (i == (quick ? 15 : 16)) {
            final canvas = find.descendant(
              of: find.byType(SignalLaunch),
              matching: find.byType(CustomPaint),
            );
            final errorMark = paints..line(color: const Color(0xffff686b));
            expect(canvas, locked ? errorMark : isNot(errorMark));
          }
        }
        expect(count, 0);
        await tester.pump(Duration(milliseconds: ms ~/ 20 + 16));
        expect(count, 1);
        await tester.pump(const Duration(seconds: 1));
        expect(count, 1);
        expect(tester.takeException(), isNull);
        expect(scans, 1);
      });
    }
  }

  testWidgets('a slow load holds the prompt until the chapter is ready', (
    tester,
  ) async {
    var count = 0;
    Widget screen(bool ready) => Directionality(
      textDirection: TextDirection.ltr,
      child: SignalLaunch(
        ready: ready,
        locked: true,
        returning: true,
        onDone: () => count++,
      ),
    );
    await tester.pumpWidget(screen(false));
    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(seconds: 5));
    expect(count, 0);
    await tester.pumpWidget(screen(true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3760));
    // Flutter completes an interpolation on the first tick past its duration.
    await tester.pump(const Duration(milliseconds: 16));
    expect(count, 1);
  });
}
