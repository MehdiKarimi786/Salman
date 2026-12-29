class PersianLetter {
  final String id;
  final String name;
  final String transliteration;
  final String spokenFallback;
  final String soundHint;
  final String isolated;
  final String initial;
  final String medial;
  final String finalForm;
  final bool isNonConnector;
  final bool supportsInitial;
  final List<String> exampleWords;
  final String exampleSentence;

  const PersianLetter({
    required this.id,
    required this.name,
    required this.transliteration,
    String? spokenFallback,
    required this.soundHint,
    required this.isolated,
    required this.initial,
    required this.medial,
    required this.finalForm,
    this.isNonConnector = false,
    this.supportsInitial = false,
    this.exampleWords = const [],
    this.exampleSentence = '',
  }) : spokenFallback = spokenFallback ?? transliteration;

  String getForm(LetterPosition position) {
    switch (position) {
      case LetterPosition.isolated:
        return isolated;
      case LetterPosition.initial:
        return initial;
      case LetterPosition.medial:
        return medial;
      case LetterPosition.finalPos:
        return finalForm;
    }
  }

  String getSvgAssetPath(LetterPosition position) {
    return 'assets/letters/${id}_${position.fileSuffix}.svg';
  }

  /// Asset path relative to `assets/` for [AssetSource] playback.
  String get audioAssetPath => 'audio/$id.mp3';

  bool supportsPosition(LetterPosition position) {
    if (!isNonConnector) return true;
    return position == LetterPosition.isolated ||
        position == LetterPosition.finalPos ||
        (supportsInitial && position == LetterPosition.initial);
  }
}

enum LetterPosition {
  isolated('Isolated', 'تنها', 'isolated'),
  initial('Initial', 'اول', 'initial'),
  medial('Medial', 'وسط', 'medial'),
  finalPos('Final', 'آخر', 'final');

  final String englishLabel;
  final String persianLabel;
  final String fileSuffix;
  const LetterPosition(this.englishLabel, this.persianLabel, this.fileSuffix);
}
