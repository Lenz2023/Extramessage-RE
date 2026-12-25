import 'dart:async';

import 'package:flutter/services.dart';

import '../story/capabilities/story_effects.dart';

enum PulseKind { medium, heavy, vibration }

typedef PulseDriver = Future<void> Function(PulseKind kind);

Future<void> _platformPulse(PulseKind kind) => switch (kind) {
  PulseKind.medium => HapticFeedback.mediumImpact(),
  PulseKind.heavy => HapticFeedback.heavyImpact(),
  PulseKind.vibration => HapticFeedback.vibrate(),
};

class DeviceFeedback {
  const DeviceFeedback({
    this.driver = _platformPulse,
    this.timeout = const Duration(seconds: 2),
  });
  final PulseDriver driver;
  final Duration timeout;

  Future<EffectResult> send(PulseKind kind, {required bool enabled}) async {
    if (!enabled) return EffectResult.disabled;
    try {
      await driver(kind).timeout(timeout);
      // The optional Flutter channel may accept a request without a motor.
      return EffectResult.done;
    } on MissingPluginException {
      return EffectResult.unsupported;
    } on UnsupportedError {
      return EffectResult.unsupported;
    } on PlatformException {
      return EffectResult.failed;
    } on TimeoutException {
      return EffectResult.failed;
    }
  }
}
