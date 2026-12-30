import 'dart:typed_data';

/// Stub for non-web platforms (Android/Windows use audioplayers directly).
class WebAudioBackend {
  Future<void> playBuffer(
    String key,
    Uint8List bytes, {
    double volume = 0.7,
    bool loop = false,
    String? loopChannel,
  }) async {}

  void setLoopVolume(String key, double volume) {}

  void stopLoop(String key) {}

  void dispose() {}
}
