import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Pure Web Audio API backend (AudioContext + AudioBufferSourceNode).
/// Never creates HTML <audio> tags or media blob URLs, so download managers
/// like IDM can NEVER intercept playback, and repeated key taps have ~0ms latency.
class WebAudioBackend {
  web.AudioContext? _ctx;
  final Map<String, web.AudioBuffer> _decodedCache = {};
  final Map<String, web.AudioBufferSourceNode> _loopNodes = {};
  final Map<String, web.GainNode> _loopGains = {};

  web.AudioContext _ensureContext() {
    final ctx = _ctx ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    return ctx;
  }

  Future<web.AudioBuffer> _decode(String key, Uint8List bytes) async {
    final cached = _decodedCache[key];
    if (cached != null) return cached;
    final ctx = _ensureContext();
    // Copy into a fresh ArrayBuffer so decodeAudioData can safely detach/consume it
    final copy = Uint8List.fromList(bytes);
    final buffer = await ctx.decodeAudioData(copy.buffer.toJS).toDart;
    _decodedCache[key] = buffer;
    return buffer;
  }

  Future<void> playBuffer(
    String key,
    Uint8List bytes, {
    double volume = 0.7,
    bool loop = false,
    String? loopChannel,
  }) async {
    final ctx = _ensureContext();
    final audioBuffer = await _decode(key, bytes);
    final channel = loopChannel ?? key;

    if (loop) {
      stopLoop(channel);
    }

    final source = ctx.createBufferSource();
    source.buffer = audioBuffer;
    source.loop = loop;

    final gain = ctx.createGain();
    gain.gain.value = volume;

    source.connect(gain);
    gain.connect(ctx.destination);
    source.start();

    if (loop) {
      _loopNodes[channel] = source;
      _loopGains[channel] = gain;
    }
  }

  void setLoopVolume(String key, double volume) {
    final gain = _loopGains[key];
    if (gain != null) {
      gain.gain.value = volume.clamp(0.0, 1.0);
    }
  }

  void stopLoop(String key) {
    _loopGains.remove(key);
    final existing = _loopNodes.remove(key);
    if (existing != null) {
      try {
        existing.stop();
      } catch (_) {}
    }
  }

  void dispose() {
    for (final node in _loopNodes.values) {
      try {
        node.stop();
      } catch (_) {}
    }
    _loopNodes.clear();
    _loopGains.clear();
    _ctx?.close();
    _ctx = null;
  }
}
