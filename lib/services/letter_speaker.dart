import 'package:flutter/foundation.dart';

import '../models/persian_letter.dart';
import 'letter_speaker_io.dart' if (dart.library.js_interop) 'letter_speaker_web.dart' as impl;

/// Platform-aware pronunciation service for Persian letters.
abstract class LetterSpeaker {
  VoidCallback? onStart;
  VoidCallback? onComplete;
  ValueChanged<String>? onError;

  /// Whether a native Persian (`fa` / `fa-IR`) TTS voice is available.
  bool get hasPersianVoice;

  Future<void> init();
  Future<void> speak(PersianLetter letter);
  Future<void> stop();
  void dispose();
}

LetterSpeaker createLetterSpeaker() => impl.createPlatformLetterSpeaker();
