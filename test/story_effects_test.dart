import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yishijie_comm/effects/device_feedback.dart';
import 'package:yishijie_comm/story/capabilities/story_effects.dart';

void main() {
  test('registered aliases match the authoring catalog', () {
    final catalog = jsonDecode(
      File('../剧情重构/review_tool/protocol/catalog.json').readAsStringSync(),
    );
    for (final alias in StoryEffects.aliases.entries) {
      expect(catalog['legacy']['system_action/${alias.key}'], alias.value);
      expect(catalog['capabilities'][alias.value]['mode'], 'instant');
    }
    expect(StoryEffects.aliases.containsKey('signal_drop'), false);
  });

  test(
    'an absent driver or a stalled channel cannot block the route',
    () async {
      final absent = DeviceFeedback(
        driver: (_) async => throw MissingPluginException(),
      );
      expect(
        await absent.send(PulseKind.heavy, enabled: true),
        EffectResult.unsupported,
      );
      final pending = Completer<void>();
      final slow = DeviceFeedback(
        driver: (_) => pending.future,
        timeout: const Duration(milliseconds: 10),
      );
      expect(
        await slow.send(PulseKind.heavy, enabled: true),
        EffectResult.failed,
      );
      pending.complete();
    },
  );

  test(
    'cancellation releases a pending call, late result cannot complete its successor',
    () async {
      final old = Completer<EffectResult>();
      final fresh = Completer<EffectResult>();
      final queue = [old, fresh];
      final effects = StoryEffects({'demo': () => queue.removeAt(0).future});
      final first = effects.invoke('demo');
      effects.cancelPending();
      expect(await first, EffectResult.cancelled);
      final next = effects.invoke('demo');
      old.complete(EffectResult.failed);
      fresh.complete(EffectResult.done);
      expect(await next, EffectResult.done);
      expect(await effects.invoke('unregistered'), EffectResult.unsupported);
    },
  );
}
