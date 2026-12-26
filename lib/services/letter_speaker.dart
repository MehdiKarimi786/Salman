import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../models/persian_letter.dart';
import '../models/persian_word.dart';
import 'letter_speaker_io.dart' if (dart.library.js_interop) 'letter_speaker_web.dart' as impl;

/// Platform-aware pronunciation service for Persian letters and words.
abstract class LetterSpeaker {
  VoidCallback? onStart;
  VoidCallback? onComplete;
  ValueChanged<String>? onError;

  /// Whether a native Persian (`fa` / `fa-IR`) voice or audio recording is available.
  bool get hasPersianVoice;

  Future<void> init();
  Future<void> speak(PersianLetter letter);
  Future<void> speakWord(PersianWord word);
  Future<void> stop();
  void dispose();
}

/// Plays bundled Persian neural TTS recordings (`assets/audio/<id>.mp3` or
/// `assets/audio/words/<id>.mp3`) and falls back to the platform TTS speaker
/// if asset playback fails.
class _AssetLetterSpeaker extends LetterSpeaker {
  _AssetLetterSpeaker(this._fallback);

  final LetterSpeaker _fallback;
  AudioPlayer? _player;
  StreamSubscription<void>? _completeSub;
  bool _initialized = false;
  bool _audioAvailable = true;
  bool _disposed = false;
  int _playToken = 0;

  @override
  bool get hasPersianVoice => _audioAvailable || _fallback.hasPersianVoice;

  @override
  Future<void> init() async {
    if (_initialized || _disposed) return;
    _initialized = true;

    _fallback.onStart = () => onStart?.call();
    _fallback.onComplete = () => onComplete?.call();
    _fallback.onError = (msg) => onError?.call(msg);

    try {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.stop);
      _completeSub = player.onPlayerComplete.listen((_) {
        if (!_disposed) {
          onComplete?.call();
        }
      });
      _player = player;
    } catch (_) {
      _audioAvailable = false;
    }

    await _fallback.init();
  }

  Future<void> _playOrFallback(
    String audioAssetPath,
    Future<void> Function() fallbackAction,
  ) async {
    if (_disposed) return;
    if (!_initialized) {
      await init();
    }

    final token = ++_playToken;
    final player = _player;
    if (_audioAvailable && player != null) {
      try {
        onStart?.call();
        await player.stop();
        if (_disposed || token != _playToken) return;
        await player.play(AssetSource(audioAssetPath));
        return;
      } catch (_) {
        // Fall through to platform TTS if asset playback fails.
      }
    }

    if (_disposed || token != _playToken) return;
    await fallbackAction();
  }

  @override
  Future<void> speak(PersianLetter letter) =>
      _playOrFallback(letter.audioAssetPath, () => _fallback.speak(letter));

  @override
  Future<void> speakWord(PersianWord word) =>
      _playOrFallback(word.audioAssetPath, () => _fallback.speakWord(word));

  @override
  Future<void> stop() async {
    _playToken++;
    try {
      await _player?.stop();
    } catch (_) {}
    await _fallback.stop();
  }

  @override
  void dispose() {
    _disposed = true;
    _playToken++;
    _completeSub?.cancel();
    _completeSub = null;
    try {
      _player?.dispose();
    } catch (_) {}
    _player = null;
    _fallback.dispose();
  }
}

LetterSpeaker createLetterSpeaker() =>
    _AssetLetterSpeaker(impl.createPlatformLetterSpeaker());
