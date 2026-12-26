import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import '../models/persian_letter.dart';
import '../models/persian_word.dart';
import 'letter_speaker.dart';

class _VoiceInfo {
  final JSObject jsVoice;
  final String lang;
  final bool isDefault;

  const _VoiceInfo({
    required this.jsVoice,
    required this.lang,
    required this.isDefault,
  });
}

class _WebLetterSpeaker extends LetterSpeaker {
  List<_VoiceInfo> _voices = [];
  _VoiceInfo? _persianVoice;
  _VoiceInfo? _fallbackVoice;

  // Retained until onEnd/onError to avoid Chromium GC'ing active utterances.
  JSObject? _activeUtterance;
  Timer? _safetyTimer;

  @override
  bool get hasPersianVoice => _persianVoice != null;

  JSObject? get _synth {
    final JSAny? raw = globalContext.getProperty('speechSynthesis'.toJS);
    if (raw == null || raw.isUndefinedOrNull) return null;
    return raw as JSObject;
  }

  @override
  Future<void> init() async {
    final synth = _synth;
    if (synth == null) return;

    _refreshVoices(synth);
    synth.setProperty(
      'onvoiceschanged'.toJS,
      ((JSAny? _) {
        _refreshVoices(synth);
      }).toJS,
    );
  }

  void _refreshVoices(JSObject synth) {
    final List<_VoiceInfo> parsed = [];
    try {
      final JSAny? rawVoices = synth.callMethod('getVoices'.toJS);
      if (rawVoices != null && !rawVoices.isUndefinedOrNull) {
        final JSObject listObj = rawVoices as JSObject;
        final JSAny? lenAny = listObj.getProperty('length'.toJS);
        final int length =
            lenAny != null && !lenAny.isUndefinedOrNull ? (lenAny as JSNumber).toDartInt : 0;
        for (int i = 0; i < length; i++) {
          final JSAny? item = listObj.getProperty(i.toJS);
          if (item == null || item.isUndefinedOrNull) continue;
          final JSObject voiceObj = item as JSObject;
          final JSAny? langAny = voiceObj.getProperty('lang'.toJS);
          final JSAny? defAny = voiceObj.getProperty('default'.toJS);
          final String lang = langAny != null && !langAny.isUndefinedOrNull
              ? (langAny as JSString).toDart
              : '';
          final bool isDefault = defAny != null && !defAny.isUndefinedOrNull
              ? (defAny as JSBoolean).toDart
              : false;
          parsed.add(_VoiceInfo(jsVoice: voiceObj, lang: lang, isDefault: isDefault));
        }
      }
    } catch (_) {}

    _voices = parsed;
    _persianVoice = null;
    _fallbackVoice = null;

    for (final v in _voices) {
      final lang = v.lang.toLowerCase();
      if (lang == 'fa-ir' || lang.startsWith('fa-') || lang == 'fa') {
        _persianVoice = v;
        break;
      }
    }

    // Prefer a clear English voice for phonetic fallback when no Persian voice exists.
    for (final v in _voices) {
      final lang = v.lang.toLowerCase();
      if (lang.startsWith('en-us') || lang.startsWith('en-gb') || lang.startsWith('en')) {
        _fallbackVoice = v;
        if (lang.startsWith('en-us')) break;
      }
    }
    if (_fallbackVoice == null && _voices.isNotEmpty) {
      _fallbackVoice = _voices.firstWhere((v) => v.isDefault, orElse: () => _voices.first);
    }
  }

  Future<void> _speakText(String persianText, String fallbackText) async {
    final synth = _synth;
    final JSAny? ctorAny = globalContext.getProperty('SpeechSynthesisUtterance'.toJS);
    if (synth == null || ctorAny == null || ctorAny.isUndefinedOrNull) {
      onError?.call('Speech synthesis is not supported in this browser.');
      onComplete?.call();
      return;
    }

    // Re-check voices synchronously in case Chrome finished loading them after init().
    if (_voices.isEmpty || _persianVoice == null) {
      _refreshVoices(synth);
    }

    _safetyTimer?.cancel();
    try {
      synth.callMethod('cancel'.toJS);
      synth.callMethod('resume'.toJS);
    } catch (_) {}

    final bool usePersian = _persianVoice != null;
    final String textToSpeak = usePersian ? persianText : fallbackText;
    final JSFunction ctor = ctorAny as JSFunction;
    final JSObject utterance = ctor.callAsConstructor<JSObject>(textToSpeak.toJS);

    utterance.setProperty('volume'.toJS, 1.0.toJS);
    utterance.setProperty('pitch'.toJS, 1.0.toJS);
    utterance.setProperty('rate'.toJS, (usePersian ? 0.85 : 0.88).toJS);

    if (usePersian) {
      utterance.setProperty('voice'.toJS, _persianVoice!.jsVoice);
      utterance.setProperty('lang'.toJS, _persianVoice!.lang.toJS);
    } else if (_fallbackVoice != null) {
      utterance.setProperty('voice'.toJS, _fallbackVoice!.jsVoice);
      utterance.setProperty('lang'.toJS, _fallbackVoice!.lang.toJS);
    } else {
      utterance.setProperty('lang'.toJS, 'en-US'.toJS);
    }

    void finish() {
      _safetyTimer?.cancel();
      if (identical(_activeUtterance, utterance)) {
        _activeUtterance = null;
      }
      onComplete?.call();
    }

    utterance.setProperty(
      'onstart'.toJS,
      ((JSAny? _) {
        onStart?.call();
      }).toJS,
    );

    utterance.setProperty(
      'onend'.toJS,
      ((JSAny? _) {
        finish();
      }).toJS,
    );

    utterance.setProperty(
      'onerror'.toJS,
      ((JSAny? _) {
        finish();
      }).toJS,
    );

    _activeUtterance = utterance;
    onStart?.call();

    // Speak synchronously inside the user-gesture call stack so Chrome allows audio.
    try {
      synth.callMethod('speak'.toJS, utterance);
    } catch (e) {
      onError?.call(e.toString());
      finish();
      return;
    }

    // Safety fallback in case Chrome drops the onend event.
    _safetyTimer = Timer(const Duration(seconds: 4), finish);
  }

  @override
  Future<void> speak(PersianLetter letter) =>
      _speakText(letter.name, letter.spokenFallback);

  @override
  Future<void> speakWord(PersianWord word) =>
      _speakText(word.vocalized, word.spokenFallback);

  @override
  Future<void> stop() async {
    _safetyTimer?.cancel();
    _activeUtterance = null;
    try {
      _synth?.callMethod('cancel'.toJS);
    } catch (_) {}
    onComplete?.call();
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _activeUtterance = null;
    try {
      final synth = _synth;
      if (synth != null) {
        synth.setProperty('onvoiceschanged'.toJS, null);
        synth.callMethod('cancel'.toJS);
      }
    } catch (_) {}
  }
}

LetterSpeaker createPlatformLetterSpeaker() => _WebLetterSpeaker();
