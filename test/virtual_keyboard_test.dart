import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:yishijie_comm/models/chat_models.dart';
import 'package:yishijie_comm/models/story_models.dart';
import 'package:yishijie_comm/services/audio_service.dart';
import 'package:yishijie_comm/state/game_controller.dart';
import 'package:yishijie_comm/ui/chat_page.dart';

class _RecordingAudio implements AudioService {
  int tapCalls = 0;
  int deleteCalls = 0;

  @override
  Future<void> warmUpKeySfx({required bool enabled}) async {}

  @override
  Future<void> playKeyTap({required bool enabled, double volume = 1.0}) async {
    if (enabled && volume > 0) tapCalls++;
  }

  @override
  Future<void> playKeyDelete({
    required bool enabled,
    double volume = 1.0,
  }) async {
    if (enabled && volume > 0) deleteCalls++;
  }

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ChoiceChatController extends GameController {
  _ChoiceChatController(this.choiceNode, _RecordingAudio audio)
    : super(audio: audio);

  StoryNode? choiceNode;
  ChoiceOption? selected;

  @override
  StoryNode? get pendingManualChoice => choiceNode;

  @override
  Future<void> selectChoice(ChoiceOption option) async {
    selected = option;
    choiceNode = null;
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'ImVirtualKeyboard registers rapid overlapping multi-touch taps with drift without dropping characters',
    (tester) async {
      final audio = _RecordingAudio();
      final choice = StoryNode.fromJson('c_rapid', {
        'type': 'choice',
        'options': [
          {'text': '我现在立刻过去！', 'next': 'n1'}, // 8 chars -> step 1
          {'text': '收到😊马上到', 'next': 'n2'}, // 6 graphemes incl. emoji
        ],
      });
      final game = _ChoiceChatController(choice, audio);
      for (int i = 0; i < 40; i++) {
        game.messages.add(
          ChatMessage(
            id: 'm_$i',
            kind: ChatMessageKind.left,
            speaker: 'miko',
            text: '测试消息 $i',
            timestampMs: i * 1000,
          ),
        );
      }
      addTearDown(game.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<GameController>.value(
          value: game,
          child: MaterialApp(home: ChatPage(onOpenMoments: () {})),
        ),
      );
      await tester.pumpAndSettle();

      // Simulate rapid two-thumb rolling with slight finger drift (which used to
      // cancel InkWell taps): press key B BEFORE releasing key A, and move 28px.
      final keys = ['Q', 'P', 'A', 'L', 'W', 'O', 'S', 'K'];
      TestGesture? prevGesture;
      for (int i = 0; i < keys.length; i++) {
        final center = tester.getCenter(find.text(keys[i]));
        final g = await tester.startGesture(center, pointer: 100 + i);
        // Drift 28px (> kTouchSlop = 18px) while previous thumb is still down!
        await g.moveBy(const Offset(28, 10));
        if (prevGesture != null) {
          await prevGesture.up();
        }
        prevGesture = g;
        await tester.pump(const Duration(milliseconds: 16));
      }
      await prevGesture?.up();
      await tester.pump();

      // All 8 rapid overlapping taps must match 1-to-1 -> full 8-char text & "发送" ready!
      expect(find.textContaining('我现在立刻过去！'), findsOneWidget);
      expect(find.text('发送'), findsAtLeastNWidgets(1));
      expect(audio.tapCalls, 8);

      // Switch to option 2 (with emoji) via "换句" and verify grapheme-safe slicing
      await tester.tap(find.text('换句'));
      await tester.pump();
      for (final k in ['D', 'F', 'G']) {
        await tester.tap(find.text(k));
        await tester.pump(const Duration(milliseconds: 16));
      }
      // 3 taps -> exactly 3 graphemes ('收到😊'), never splitting surrogate pair!
      expect(find.textContaining('收到😊'), findsOneWidget);

      // Cursor blink timer ticks without breaking typed text
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('收到😊'), findsOneWidget);

      // Backspace 1 step removes the entire emoji grapheme cleanly -> '收到'
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await tester.pump();
      expect(find.textContaining('收到😊'), findsNothing);
      expect(find.textContaining('收到'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
