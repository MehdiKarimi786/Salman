class PersianWord {
  final String id;
  final String persian;
  final String vocalized;
  final String transliteration;
  final String spokenFallback;
  final String meaning;

  const PersianWord({
    required this.id,
    required this.persian,
    String? vocalized,
    required this.transliteration,
    String? spokenFallback,
    required this.meaning,
  })  : vocalized = vocalized ?? persian,
        spokenFallback = spokenFallback ?? transliteration;

  /// Asset path for the word's flat vector SVG illustration.
  String get imageAssetPath => 'assets/images/words/$id.svg';

  /// Asset path relative to `assets/` for [AssetSource] playback.
  String get audioAssetPath => 'audio/words/$id.mp3';
}
