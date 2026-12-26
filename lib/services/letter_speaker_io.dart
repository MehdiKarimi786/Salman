import 'package:flutter_tts/flutter_tts.dart';

import '../models/persian_letter.dart';
import '../models/persian_word.dart';
import 'letter_speaker.dart';

class _IoLetterSpeaker extends LetterSpeaker {
  final FlutterTts _tts = FlutterTts();
  bool _hasPersianVoice = false;
  bool _initialized = false;

  @override
  bool get hasPersianVoice => _hasPersianVoice;

  @override
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    _tts.setStartHandler(() => onStart?.call());
    _tts.setCompletionHandler(() => onComplete?.call());
    _tts.setCancelHandler(() => onComplete?.call());
    _tts.setErrorHandler((msg) {
      onError?.call(msg.toString());
      onComplete?.call();
    });

    try {
      final dynamic faIr = await _tts.isLanguageAvailable('fa-IR');
      final dynamic fa = await _tts.isLanguageAvailable('fa');
      _hasPersianVoice = faIr == true || faIr == 1 || fa == true || fa == 1;

      if (_hasPersianVoice) {
        await _tts.setLanguage(faIr == true || faIr == 1 ? 'fa-IR' : 'fa');
      } else {
        await _tts.setLanguage('en-US');
      }
      await _tts.setSpeechRate(0.45);
      await _tts.setPitch(1.0);
    } catch (_) {
      // Ignore missing platform bindings during unit/widget tests.
    }
  }

  Future<void> _speakText(String persianText, String fallbackText) async {
    if (!_initialized) {
      await init();
    }
    try {
      onStart?.call();
      await _tts.stop();
      final text = _hasPersianVoice ? persianText : fallbackText;
      await _tts.speak(text);
    } catch (e) {
      onError?.call(e.toString());
      onComplete?.call();
    }
  }

  @override
  Future<void> speak(PersianLetter letter) =>
      _speakText(letter.name, letter.spokenFallback);

  @override
  Future<void> speakWord(PersianWord word) =>
      _speakText(word.vocalized, word.spokenFallback);

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    onComplete?.call();
  }

  @override
  void dispose() {
    try {
      _tts.stop();
    } catch (_) {}
  }
}

LetterSpeaker createPlatformLetterSpeaker() => _IoLetterSpeaker();
