class PersianLetter {
  final String name;
  final String transliteration;
  final String soundHint;
  final String isolated;
  final String initial;
  final String medial;
  final String finalForm;
  final bool isNonConnector;

  const PersianLetter({
    required this.name,
    required this.transliteration,
    required this.soundHint,
    required this.isolated,
    required this.initial,
    required this.medial,
    required this.finalForm,
    this.isNonConnector = false,
  });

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
}

enum LetterPosition {
  isolated('Isolated', 'تنها'),
  initial('Initial', 'اول'),
  medial('Medial', 'وسط'),
  finalPos('Final', 'آخر');

  final String englishLabel;
  final String persianLabel;
  const LetterPosition(this.englishLabel, this.persianLabel);
}
