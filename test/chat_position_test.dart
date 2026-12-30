import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/services/audio_service.dart';
import 'package:yishijie_comm/state/game_controller.dart';
import 'package:yishijie_comm/ui/chat_page.dart';

class _SilentAudio implements AudioService {
  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Chat extends GameController {
  _Chat() : super(audio: _SilentAudio());

  bool _typing = false;
  @override
  bool get isTyping => _typing;

  void startTyping() {
    _typing = true;
    notifyListeners();
  }

  void append(String text) {
    _typing = false;
    messages.add(
      ChatMessage(
        id: 'line_${messages.length}',
        kind: ChatMessageKind.system,
        text: text,
        timestampMs: 0,
      ),
    );
    notifyListeners();
  }
}

void main() {
  testWidgets('late history, typing replacement and viewport resize', (
    tester,
  ) async {
    final chat = _Chat();
    addTearDown(chat.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<GameController>.value(
        value: chat,
        child: MaterialApp(home: ChatPage(onOpenMoments: () {})),
      ),
    );
    await tester.pump();
    chat.append('first');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('first')).dy, lessThan(200));
    for (var i = 0; i < 100; i++) {
      chat.append('history $i');
    }
    await tester.pumpAndSettle();
    expect(find.text('history 99').hitTestable(), findsOneWidget);
    chat.startTyping();
    await tester.pump(const Duration(milliseconds: 300));
    chat.append('taller\nfinal\nreply');
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(390, 480));
    await tester.pumpAndSettle();
    expect(find.text('taller\nfinal\nreply').hitTestable(), findsOneWidget);
    expect(find.text('history 99').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'reopening long variable-height chat starts at the latest reply',
    (tester) async {
      final chat = _Chat();
      addTearDown(chat.dispose);
      for (var i = 0; i < 349; i++) {
        chat.append(i < 35 ? 'short $i' : 'line $i\nsecond\nthird\nfourth');
      }
      chat.messages.add(
        const ChatMessage(
          id: 'photo',
          kind: ChatMessageKind.image,
          asset: 'assets/photo/S1-01.webp',
          timestampMs: 0,
        ),
      );
      chat.append('latest');
      Future<void> open() async {
        await tester.pumpWidget(
          ChangeNotifierProvider<GameController>.value(
            value: chat,
            child: MaterialApp(home: ChatPage(onOpenMoments: () {})),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('latest').hitTestable(), findsOneWidget);
        expect(find.text('short 0'), findsNothing);
      }

      await open();
      await tester.drag(find.byType(ListView), const Offset(0, 900));
      await tester.pumpAndSettle();
      expect(find.text('latest').hitTestable(), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await open();
      chat.append('new reply');
      await tester.pumpAndSettle();
      expect(find.text('new reply').hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('latest')).dy,
        lessThan(tester.getTopLeft(find.text('new reply')).dy),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
