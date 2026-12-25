import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'web_audio_stub.dart' if (dart.library.js_interop) 'web_audio_web.dart';

class AudioService {
  final AudioPlayer _bgmPlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final AudioPlayer _notifyPlayer = AudioPlayer();
  final AudioPlayer _voicePlayer = AudioPlayer();
  final WebAudioBackend _webAudio = WebAudioBackend();

  final Map<String, Uint8List> _byteCache = {};
  Future<void>? _audioContextFuture;
  bool _bgmWanted = false;
  bool _bgmPlaying = false;
  bool _currentOldBgm = false;
  bool _inBackground = false;
  bool _deadBgmLocked = false;
  int _bgmOpSeq = 0;
  String? _activeBgmPath;

  AudioService() {
    if (!kIsWeb) {
      _bgmPlayer.onPlayerStateChanged.listen((state) {
        if (state == PlayerState.playing) {
          _bgmPlaying = true;
        } else if (state == PlayerState.paused ||
            state == PlayerState.stopped ||
            state == PlayerState.completed) {
          _bgmPlaying = false;
        }
      });
    }
  }

  Future<void> _ensureAudioContexts() {
    if (kIsWeb) return Future.value();
    return _audioContextFuture ??= _configureAudioContexts();
  }

  Future<void> _configureAudioContexts() async {
    try {
      // Configure SFX / notify / voice players with AndroidAudioFocus.none so
      // typing & message SFX NEVER steal audio focus from BGM on Android!
      final sfxContext = AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: false,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.assistanceSonification,
          audioFocus: AndroidAudioFocus.none,
        ),
      );
      final bgmContext = AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: false,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.none,
        ),
      );
      await _bgmPlayer.setAudioContext(bgmContext);
      await _sfxPlayer.setAudioContext(sfxContext);
      await _notifyPlayer.setAudioContext(sfxContext);
      await _voicePlayer.setAudioContext(sfxContext);
    } catch (e) {
      _audioContextFuture = null;
      debugPrint('AudioService._configureAudioContexts skipped: $e');
    }
  }

  String _toBinAssetPath(String assetPath) {
    final normalized =
        assetPath.startsWith('assets/') ? assetPath : 'assets/$assetPath';
    if (normalized.endsWith('.ogg') || normalized.endsWith('.wav')) {
      return '${normalized.substring(0, normalized.length - 4)}.bin';
    }
    return normalized;
  }

  Future<Uint8List> _loadBytes(String assetPath) async {
    final binPath = _toBinAssetPath(assetPath);
    final cached = _byteCache[binPath];
    if (cached != null) return cached;
    final data = await rootBundle.load(binPath);
    final bytes = data.buffer.asUint8List();
    _byteCache[binPath] = bytes;
    return bytes;
  }

  Future<void> setBackgroundPaused(bool inBackground) async {
    _inBackground = inBackground;
    try {
      if (inBackground) {
        _bgmOpSeq++;
        if (_bgmPlaying || (!kIsWeb && _bgmPlayer.state == PlayerState.playing)) {
          if (kIsWeb) {
            _webAudio.stopLoop('bgm');
          } else {
            await _bgmPlayer.pause();
          }
          _bgmPlaying = false;
        }
      } else if (!_deadBgmLocked && _bgmWanted) {
        final actuallyPlaying =
            kIsWeb ? _bgmPlaying : (_bgmPlayer.state == PlayerState.playing);
        if (!actuallyPlaying) {
          await syncBgm(enabled: true, oldBgm: _currentOldBgm);
        }
      }
    } catch (e) {
      debugPrint('AudioService.setBackgroundPaused skipped: $e');
    }
  }

  Future<void> setDeadBgmLocked(bool locked) async {
    _deadBgmLocked = locked;
    if (locked) {
      _bgmOpSeq++;
      try {
        if (kIsWeb) {
          _webAudio.stopLoop('bgm');
        } else {
          await _bgmPlayer.stop();
        }
        _bgmPlaying = false;
        _activeBgmPath = null;
      } catch (e) {
        debugPrint('AudioService.setDeadBgmLocked stop skipped: $e');
      }
    }
  }

  Future<void> playDeadSignalBgmOnce(int trackIndex) async {
    await setDeadBgmLocked(true);
    if (_inBackground) return;
    await _ensureAudioContexts();
    try {
      final idx = trackIndex.clamp(1, 4);
      final path = 'assets/music/dead_bgm_$idx.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(
          'dead_bgm_$idx',
          bytes,
          volume: 0.50,
          loop: false,
        );
      } else {
        await _bgmPlayer.stop();
        await _bgmPlayer.setReleaseMode(ReleaseMode.stop);
        await _bgmPlayer.setVolume(0.50);
        await _bgmPlayer.play(BytesSource(bytes, mimeType: 'audio/ogg'));
      }
    } catch (e) {
      debugPrint('AudioService.playDeadSignalBgmOnce skipped: $e');
    }
  }

  Future<void> syncBgm({
    required bool enabled,
    required bool oldBgm,
    bool allowRetry = true,
  }) async {
    final opSeq = ++_bgmOpSeq;
    _bgmWanted = enabled;
    _currentOldBgm = oldBgm;
    await _ensureAudioContexts();
    if (opSeq != _bgmOpSeq) return;
    try {
      if (_deadBgmLocked || !enabled || _inBackground) {
        if (_bgmPlaying || (!kIsWeb && _bgmPlayer.state == PlayerState.playing)) {
          if (kIsWeb) {
            _webAudio.stopLoop('bgm');
          } else {
            await _bgmPlayer.pause();
          }
          _bgmPlaying = false;
        }
        return;
      }
      final path = oldBgm ? 'assets/music/oldBgm.bin' : 'assets/music/bgm.bin';
      if (_activeBgmPath == path &&
          (kIsWeb ? _bgmPlaying : _bgmPlayer.state == PlayerState.playing)) {
        _bgmPlaying = true;
        return;
      }
      final bytes = await _loadBytes(path);
      if (opSeq != _bgmOpSeq || _deadBgmLocked || !_bgmWanted || _inBackground) {
        return;
      }
      if (kIsWeb) {
        await _webAudio.playBuffer(
          path,
          bytes,
          volume: 0.35,
          loop: true,
          loopChannel: 'bgm',
        );
      } else {
        await _bgmPlayer.stop();
        if (opSeq != _bgmOpSeq || _deadBgmLocked || !_bgmWanted || _inBackground) {
          return;
        }
        await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
        await _bgmPlayer.setVolume(0.35);
        await _bgmPlayer.play(BytesSource(bytes, mimeType: 'audio/ogg'));
      }
      _activeBgmPath = path;
      _bgmPlaying = true;
      if (allowRetry && !kIsWeb) {
        Future<void>.delayed(const Duration(milliseconds: 800), () {
          if (opSeq == _bgmOpSeq &&
              !_deadBgmLocked &&
              _bgmWanted &&
              !_inBackground &&
              _bgmPlayer.state != PlayerState.playing) {
            syncBgm(
              enabled: _bgmWanted,
              oldBgm: _currentOldBgm,
              allowRetry: false,
            );
          }
        });
      }
    } catch (e) {
      _bgmPlaying = false;
      debugPrint('AudioService.syncBgm skipped: $e');
      if (allowRetry &&
          !kIsWeb &&
          opSeq == _bgmOpSeq &&
          !_deadBgmLocked &&
          _bgmWanted &&
          !_inBackground) {
        Future<void>.delayed(const Duration(milliseconds: 650), () {
          if (opSeq == _bgmOpSeq &&
              !_deadBgmLocked &&
              _bgmWanted &&
              !_inBackground &&
              _bgmPlayer.state != PlayerState.playing) {
            syncBgm(
              enabled: _bgmWanted,
              oldBgm: _currentOldBgm,
              allowRetry: false,
            );
          }
        });
      }
    }
  }

  Future<void> playKeyTap({required bool enabled}) async {
    if (!enabled) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/key_tap.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.70);
      } else {
        await _sfxPlayer.stop();
        await _sfxPlayer.setVolume(0.65);
        await _sfxPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playKeyTap skipped: $e');
    }
  }

  Future<void> playKeyDelete({required bool enabled}) async {
    if (!enabled) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/key_del.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.65);
      } else {
        await _sfxPlayer.stop();
        await _sfxPlayer.setVolume(0.60);
        await _sfxPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playKeyDelete skipped: $e');
    }
  }

  Future<void> playMessageSend({required bool enabled}) async {
    if (!enabled) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/msg_send.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.60);
      } else {
        await _sfxPlayer.stop();
        await _sfxPlayer.setVolume(0.55);
        await _sfxPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playMessageSend skipped: $e');
    }
  }

  Future<void> playMessageNotify({required bool enabled}) async {
    if (!enabled) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/msg_notify.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.78);
      } else {
        await _notifyPlayer.stop();
        await _notifyPlayer.setVolume(0.75);
        await _notifyPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playMessageNotify skipped: $e');
    }
  }

  Future<void> playSignalDrop({required bool enabled}) async {
    if (!enabled) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/signal_drop.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.85);
      } else {
        await _notifyPlayer.stop();
        await _notifyPlayer.setVolume(0.85);
        await _notifyPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playSignalDrop skipped: $e');
    }
  }

  Future<void> playSignalZero({required bool enabled}) async {
    if (!enabled) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/signal_zero.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.90);
      } else {
        await _notifyPlayer.stop();
        await _notifyPlayer.setVolume(0.90);
        await _notifyPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playSignalZero skipped: $e');
    }
  }

  Future<void> playVoice(String assetPath, {required bool enabled}) async {
    if (!enabled) return;
    await _ensureAudioContexts();
    try {
      final binPath = _toBinAssetPath(assetPath);
      final bytes = await _loadBytes(binPath);
      if (kIsWeb) {
        await _webAudio.playBuffer(binPath, bytes, volume: 0.90);
      } else {
        await _voicePlayer.stop();
        await _voicePlayer.setVolume(0.85);
        await _voicePlayer.play(BytesSource(bytes, mimeType: 'audio/ogg'));
      }
    } catch (e) {
      debugPrint('AudioService.playVoice skipped: $e');
    }
  }

  void dispose() {
    _webAudio.dispose();
    _bgmPlayer.dispose();
    _sfxPlayer.dispose();
    _notifyPlayer.dispose();
    _voicePlayer.dispose();
  }
}
