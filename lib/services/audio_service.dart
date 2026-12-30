import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'web_audio_stub.dart' if (dart.library.js_interop) 'web_audio_web.dart';

class AudioService {
  final AudioPlayer _bgmPlayer = AudioPlayer();
  final AudioPlayer _sfxPlayer = AudioPlayer();
  final AudioPlayer _notifyPlayer = AudioPlayer();
  final AudioPlayer _voicePlayer = AudioPlayer();
  AudioPlayer? _launchPlayer;
  bool _launching = false;
  int _launchOp = 0;
  int? _pendingDeadTrack;

  void beginLaunch() => _launching = true;

  Future<void> playLaunchEffect(String cue, {double volume = 1.0}) async {
    final v = volume.clamp(0.0, 1.0);
    if (!_launching || _inBackground || v <= 0.001) return;
    final op = ++_launchOp;
    try {
      final player = _launchPlayer ??= AudioPlayer();
      final bytes = await _loadBytes('assets/music/launch_$cue.bin');
      if (op != _launchOp) return;
      if (!kIsWeb) {
        await player.setAudioContext(AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
        ));
      }
      if (op != _launchOp) return;
      await player.stop();
      if (op != _launchOp) return;
      await player.play(
        BytesSource(bytes, mimeType: 'audio/wav'),
        volume: 0.72 * v,
      );
    } catch (e) {
      debugPrint('Launch sound skipped: $e');
    }
  }

  Future<void> finishLaunch() async {
    if (!_launching) return;
    ++_launchOp;
    final player = _launchPlayer;
    _launchPlayer = null;
    try {
      await player?.dispose().timeout(const Duration(seconds: 1));
    } catch (e) {
      debugPrint('Launch player cleanup: $e');
    }
    if (!_launching) return;
    _launching = false;
    _byteCache.removeWhere((key, _) => key.startsWith('assets/music/launch_'));
    final track = _pendingDeadTrack;
    _pendingDeadTrack = null;
    if (_deadBgmLocked) {
      if (track != null) {
        await playDeadSignalBgmOnce(track, volume: _bgmVolume);
      }
    } else if (_bgmWanted && _bgmVolume > 0.001 && !_inBackground) {
      await syncBgm(
        enabled: true,
        oldBgm: _currentOldBgm,
        volume: _bgmVolume,
      );
    }
  }
  final WebAudioBackend _webAudio = WebAudioBackend();

  final Map<String, Uint8List> _byteCache = {};
  Future<void>? _audioContextFuture;
  AudioContext? _cachedSfxContext;

  // Low-latency Android SoundPool players for rapid keyboard SFX (pre-loaded
  // once into RAM so keystrokes never reset/prepare MediaPlayer or copy bytes).
  List<AudioPlayer>? _keyTapPool;
  List<bool> _keyTapUsed = const [];
  List<bool> _keyTapBusy = const [];
  int _keyTapCursor = 0;
  Future<void>? _keyTapPoolFuture;

  List<AudioPlayer>? _keyDelPool;
  List<bool> _keyDelUsed = const [];
  List<bool> _keyDelBusy = const [];
  int _keyDelCursor = 0;
  Future<void>? _keyDelPoolFuture;

  bool _keyPoolDisabled = false;
  bool _sfxFallbackBusy = false;
  int _lastKeySfxMs = 0;

  bool _bgmWanted = false;
  bool _bgmPlaying = false;
  bool _currentOldBgm = false;
  double _bgmVolume = 1.0;
  double _keyTapPoolVol = -1.0;
  double _keyDelPoolVol = -1.0;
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
      _cachedSfxContext = sfxContext;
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
        ++_launchOp;
        await _launchPlayer?.stop();
        _bgmOpSeq++;
        if (_bgmPlaying || (!kIsWeb && _bgmPlayer.state == PlayerState.playing)) {
          if (kIsWeb) {
            _webAudio.stopLoop('bgm');
          } else {
            await _bgmPlayer.pause();
          }
          _bgmPlaying = false;
        }
      } else if (!_deadBgmLocked && _bgmWanted && _bgmVolume > 0.001) {
        final actuallyPlaying =
            kIsWeb ? _bgmPlaying : (_bgmPlayer.state == PlayerState.playing);
        if (!actuallyPlaying) {
          await syncBgm(
            enabled: true,
            oldBgm: _currentOldBgm,
            volume: _bgmVolume,
          );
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

  Future<void> playDeadSignalBgmOnce(
    int trackIndex, {
    double volume = 1.0,
  }) async {
    await setDeadBgmLocked(true);
    final v = volume.clamp(0.0, 1.0);
    if (v <= 0.001) return;
    if (_launching) {
      _pendingDeadTrack = trackIndex;
      return;
    }
    if (_inBackground) return;
    await _ensureAudioContexts();
    try {
      final idx = trackIndex.clamp(1, 4);
      final path = 'assets/music/dead_bgm_$idx.bin';
      final bytes = await _loadBytes(path);
      final gain = 0.50 * v;
      if (kIsWeb) {
        await _webAudio.playBuffer(
          'dead_bgm_$idx',
          bytes,
          volume: gain,
          loop: false,
        );
      } else {
        await _bgmPlayer.stop();
        await _bgmPlayer.setReleaseMode(ReleaseMode.stop);
        await _bgmPlayer.setVolume(gain);
        await _bgmPlayer.play(BytesSource(bytes, mimeType: 'audio/ogg'));
      }
    } catch (e) {
      debugPrint('AudioService.playDeadSignalBgmOnce skipped: $e');
    }
  }

  Future<void> syncBgm({
    required bool enabled,
    required bool oldBgm,
    double volume = 1.0,
    bool allowRetry = true,
  }) async {
    final opSeq = ++_bgmOpSeq;
    final clampedVol = volume.clamp(0.0, 1.0);
    final effectiveEnabled = enabled && clampedVol > 0.001;
    _bgmWanted = effectiveEnabled;
    _currentOldBgm = oldBgm;
    _bgmVolume = clampedVol;
    if (_launching) return;
    await _ensureAudioContexts();
    if (opSeq != _bgmOpSeq) return;
    try {
      if (_deadBgmLocked || !effectiveEnabled || _inBackground) {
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
      final gain = (0.35 * clampedVol).clamp(0.0, 1.0);
      if (_activeBgmPath == path &&
          (kIsWeb ? _bgmPlaying : _bgmPlayer.state == PlayerState.playing)) {
        if (kIsWeb) {
          _webAudio.setLoopVolume('bgm', gain);
        } else {
          await _bgmPlayer.setVolume(gain);
        }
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
          volume: gain,
          loop: true,
          loopChannel: 'bgm',
        );
      } else {
        await _bgmPlayer.stop();
        if (opSeq != _bgmOpSeq || _deadBgmLocked || !_bgmWanted || _inBackground) {
          return;
        }
        await _bgmPlayer.setReleaseMode(ReleaseMode.loop);
        await _bgmPlayer.setVolume(gain);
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
              volume: _bgmVolume,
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
              volume: _bgmVolume,
              allowRetry: false,
            );
          }
        });
      }
    }
  }

  bool get _useLowLatencyKeySfx =>
      !kIsWeb &&
      !_keyPoolDisabled &&
      defaultTargetPlatform == TargetPlatform.android;

  Future<void> _initKeyPool({required bool isDelete}) async {
    if (!_useLowLatencyKeySfx) return;
    try {
      await _ensureAudioContexts();
      final sfxContext = _cachedSfxContext;
      final assetPath = isDelete ? 'music/key_del.bin' : 'music/key_tap.bin';
      final volume = isDelete ? 0.60 : 0.65;
      final players = <AudioPlayer>[];
      for (int i = 0; i < 2; i++) {
        final p = AudioPlayer();
        await p.setPlayerMode(PlayerMode.lowLatency);
        if (sfxContext != null) {
          await p.setAudioContext(sfxContext);
        }
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setVolume(volume);
        await p.setSource(AssetSource(assetPath, mimeType: 'audio/wav'));
        players.add(p);
      }
      if (isDelete) {
        _keyDelPool = players;
        _keyDelUsed = List<bool>.filled(players.length, false);
        _keyDelBusy = List<bool>.filled(players.length, false);
      } else {
        _keyTapPool = players;
        _keyTapUsed = List<bool>.filled(players.length, false);
        _keyTapBusy = List<bool>.filled(players.length, false);
      }
    } catch (e) {
      _keyPoolDisabled = true;
      debugPrint('AudioService._initKeyPool fallback to mediaPlayer: $e');
    }
  }

  /// Pre-warms native SoundPool buffers before the player starts rapid typing.
  Future<void> warmUpKeySfx({required bool enabled}) async {
    if (!enabled) return;
    if (kIsWeb) {
      unawaited(_loadBytes('assets/music/key_tap.bin').catchError((_) => Uint8List(0)));
      unawaited(_loadBytes('assets/music/key_del.bin').catchError((_) => Uint8List(0)));
      return;
    }
    if (!_useLowLatencyKeySfx) return;
    _keyTapPoolFuture ??= _initKeyPool(isDelete: false);
    _keyDelPoolFuture ??= _initKeyPool(isDelete: true);
    await Future.wait([_keyTapPoolFuture!, _keyDelPoolFuture!]);
  }

  Future<void> _playKeySfx({
    required bool enabled,
    required bool isDelete,
    double volume = 1.0,
  }) async {
    final v = volume.clamp(0.0, 1.0);
    if (!enabled || v <= 0.001) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastKeySfxMs < 35) return;
    _lastKeySfxMs = nowMs;

    final path = isDelete ? 'assets/music/key_del.bin' : 'assets/music/key_tap.bin';
    final webVol = (isDelete ? 0.65 : 0.70) * v;
    final fallbackVol = (isDelete ? 0.60 : 0.65) * v;

    if (kIsWeb) {
      try {
        final bytes = await _loadBytes(path);
        await _webAudio.playBuffer(path, bytes, volume: webVol);
      } catch (e) {
        debugPrint('AudioService.playKey web skipped: $e');
      }
      return;
    }

    if (_useLowLatencyKeySfx) {
      final pool = isDelete ? _keyDelPool : _keyTapPool;
      if (pool != null && pool.isNotEmpty) {
        final used = isDelete ? _keyDelUsed : _keyTapUsed;
        final busy = isDelete ? _keyDelBusy : _keyTapBusy;
        final idx = (isDelete ? _keyDelCursor++ : _keyTapCursor++) % pool.length;
        if (busy[idx]) return;
        busy[idx] = true;
        try {
          final p = pool[idx];
          final lastVol = isDelete ? _keyDelPoolVol : _keyTapPoolVol;
          if ((lastVol - fallbackVol).abs() > 0.01) {
            for (final slot in pool) {
              await slot.setVolume(fallbackVol);
            }
            if (isDelete) {
              _keyDelPoolVol = fallbackVol;
            } else {
              _keyTapPoolVol = fallbackVol;
            }
          }
          if (used[idx]) {
            await p.stop();
          }
          used[idx] = true;
          await p.resume();
        } catch (e) {
          debugPrint('AudioService.playKey lowLatency skipped: $e');
        } finally {
          busy[idx] = false;
        }
        return;
      }
      // Kick off one-time SoundPool warm-up in the background; avoid piling up
      // heavy MediaPlayer calls while loading.
      if (isDelete) {
        _keyDelPoolFuture ??= _initKeyPool(isDelete: true);
      } else {
        _keyTapPoolFuture ??= _initKeyPool(isDelete: false);
      }
      return;
    }

    // Desktop / fallback single-flight playback (never stack concurrent stop+play).
    if (_sfxFallbackBusy) return;
    _sfxFallbackBusy = true;
    try {
      await _ensureAudioContexts();
      final bytes = await _loadBytes(path);
      await _sfxPlayer.stop();
      await _sfxPlayer.setVolume(fallbackVol);
      await _sfxPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (e) {
      debugPrint('AudioService.playKey fallback skipped: $e');
    } finally {
      _sfxFallbackBusy = false;
    }
  }

  Future<void> playKeyTap({required bool enabled, double volume = 1.0}) =>
      _playKeySfx(enabled: enabled, isDelete: false, volume: volume);

  Future<void> playKeyDelete({required bool enabled, double volume = 1.0}) =>
      _playKeySfx(enabled: enabled, isDelete: true, volume: volume);

  Future<void> playMessageSend({
    required bool enabled,
    double volume = 1.0,
  }) async {
    final v = volume.clamp(0.0, 1.0);
    if (!enabled || v <= 0.001) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/msg_send.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.60 * v);
      } else {
        await _sfxPlayer.stop();
        await _sfxPlayer.setVolume(0.55 * v);
        await _sfxPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playMessageSend skipped: $e');
    }
  }

  Future<void> playMessageNotify({
    required bool enabled,
    double volume = 1.0,
  }) async {
    final v = volume.clamp(0.0, 1.0);
    if (!enabled || v <= 0.001) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/msg_notify.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.78 * v);
      } else {
        await _notifyPlayer.stop();
        await _notifyPlayer.setVolume(0.75 * v);
        await _notifyPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playMessageNotify skipped: $e');
    }
  }

  Future<void> playSignalDrop({
    required bool enabled,
    double volume = 1.0,
  }) async {
    final v = volume.clamp(0.0, 1.0);
    if (!enabled || v <= 0.001) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/signal_drop.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.85 * v);
      } else {
        await _notifyPlayer.stop();
        await _notifyPlayer.setVolume(0.85 * v);
        await _notifyPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playSignalDrop skipped: $e');
    }
  }

  Future<void> playSignalZero({
    required bool enabled,
    double volume = 1.0,
  }) async {
    final v = volume.clamp(0.0, 1.0);
    if (!enabled || v <= 0.001) return;
    await _ensureAudioContexts();
    try {
      const path = 'assets/music/signal_zero.bin';
      final bytes = await _loadBytes(path);
      if (kIsWeb) {
        await _webAudio.playBuffer(path, bytes, volume: 0.90 * v);
      } else {
        await _notifyPlayer.stop();
        await _notifyPlayer.setVolume(0.90 * v);
        await _notifyPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      }
    } catch (e) {
      debugPrint('AudioService.playSignalZero skipped: $e');
    }
  }

  Future<void> playVoice(
    String assetPath, {
    required bool enabled,
    double volume = 1.0,
  }) async {
    final v = volume.clamp(0.0, 1.0);
    if (!enabled || v <= 0.001) return;
    await _ensureAudioContexts();
    try {
      final binPath = _toBinAssetPath(assetPath);
      final bytes = await _loadBytes(binPath);
      if (kIsWeb) {
        await _webAudio.playBuffer(binPath, bytes, volume: 0.90 * v);
      } else {
        await _voicePlayer.stop();
        await _voicePlayer.setVolume(0.85 * v);
        await _voicePlayer.play(BytesSource(bytes, mimeType: 'audio/ogg'));
      }
    } catch (e) {
      debugPrint('AudioService.playVoice skipped: $e');
    }
  }

  void dispose() {
    _launching = false;
    ++_launchOp;
    _launchPlayer?.dispose();
    _webAudio.dispose();
    for (final p in _keyTapPool ?? const <AudioPlayer>[]) {
      p.dispose();
    }
    for (final p in _keyDelPool ?? const <AudioPlayer>[]) {
      p.dispose();
    }
    _bgmPlayer.dispose();
    _sfxPlayer.dispose();
    _notifyPlayer.dispose();
    _voicePlayer.dispose();
  }
}
