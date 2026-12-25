import 'dart:async';

enum EffectResult { done, disabled, unsupported, failed, cancelled }

typedef EffectHandler = FutureOr<EffectResult> Function();

/// Only immediate, non-persistent effects. State changes stay in the runtime.
class StoryEffects {
  StoryEffects(Map<String, EffectHandler> handlers)
    : _handlers = Map.unmodifiable(handlers);

  static const pulse = 'device.pulse';
  static const interference = 'signal.interference';
  static const aliases = {'vibrate': pulse, 'signal_glitch': interference};
  final Map<String, EffectHandler> _handlers;
  final _pending = <Completer<EffectResult>>{};

  Future<EffectResult> invoke(String id) async {
    final handler = _handlers[id];
    if (handler == null) return EffectResult.unsupported;
    final stop = Completer<EffectResult>();
    _pending.add(stop);
    try {
      return await Future.any([
        Future<EffectResult>.sync(handler),
        stop.future,
      ]);
    } finally {
      _pending.remove(stop);
    }
  }

  // Release the story even if the OS cannot withdraw a pulse already sent.
  void cancelPending() {
    for (final stop in _pending) {
      if (!stop.isCompleted) stop.complete(EffectResult.cancelled);
    }
    _pending.clear();
  }
}
