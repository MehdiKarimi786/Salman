import '../data/persian_alphabet.dart';
import '../models/persian_letter.dart';

/// A single contextualized letter inside a shaped Persian word.
class ShapedLetter {
  final PersianLetter letter;
  final LetterPosition position;
  final String svgAssetPath;
  final String displayGlyph;
  final bool isMadda;
  final bool attachFinalMadda;
  final bool connectsRight;
  final bool connectsLeft;

  const ShapedLetter({
    required this.letter,
    required this.position,
    required this.svgAssetPath,
    required this.displayGlyph,
    this.isMadda = false,
    this.attachFinalMadda = false,
    this.connectsRight = false,
    this.connectsLeft = false,
  });

  bool get isKafOrGaf => letter.id == 'kaf' || letter.id == 'gaf';
}

/// One connected handwriting group (e.g. `کتا` or `ب` in `کتاب`).
class ShapedSegment {
  final List<ShapedLetter> letters;
  final double gapAfter;

  const ShapedSegment({
    required this.letters,
    this.gapAfter = 32.0,
  });
}

class _RawToken {
  final PersianLetter? letter;
  final bool isMadda;
  final bool isSpace;
  final bool isZwnj;

  const _RawToken.letter(this.letter, {this.isMadda = false})
      : isSpace = false,
        isZwnj = false;

  const _RawToken.space()
      : letter = null,
        isMadda = false,
        isSpace = true,
        isZwnj = false;

  const _RawToken.zwnj()
      : letter = null,
        isMadda = false,
        isSpace = false,
        isZwnj = true;

  bool get isLetter => letter != null;
}

/// Resolves Persian text into contextual letter forms and connected handwriting segments.
class PersianShaper {
  PersianShaper._();

  static const double defaultSegmentGap = 32.0;
  static const double wordSpaceGap = 88.0;

  static final RegExp _diacriticsRegex = RegExp(r'[\u064B-\u065F\u0670\u0640]');

  static final Map<String, PersianLetter> _charLookup = _buildLookup();

  static Map<String, PersianLetter> _buildLookup() {
    final Map<String, PersianLetter> map = {};
    for (final letter in persianAlphabet) {
      map[letter.isolated] = letter;
    }
    // Common Arabic keyboard variants mapped to standard Persian letters.
    final kaf = map['ک'];
    final ye = map['ی'];
    final he = map['ه'];
    if (kaf != null) map['ك'] = kaf;
    if (ye != null) {
      map['ي'] = ye;
      map['ى'] = ye;
    }
    if (he != null) map['ہ'] = he;
    return map;
  }

  /// Strips short vowel marks (حرکات) and tatweel from [text].
  static String stripDiacritics(String text) => text.replaceAll(_diacriticsRegex, '');

  /// Shapes [persianText] into connected [ShapedSegment]s in reading order (right-to-left).
  static List<ShapedSegment> shape(String persianText) {
    final String cleaned = stripDiacritics(persianText);
    final List<_RawToken> tokens = [];

    for (final int rune in cleaned.runes) {
      final String ch = String.fromCharCode(rune);
      if (ch == ' ') {
        tokens.add(const _RawToken.space());
      } else if (ch == '\u200C') {
        tokens.add(const _RawToken.zwnj());
      } else if (ch == 'آ') {
        final alef = _charLookup['ا'];
        if (alef != null) {
          tokens.add(_RawToken.letter(alef, isMadda: true));
        }
      } else {
        final letter = _charLookup[ch];
        if (letter != null) {
          tokens.add(_RawToken.letter(letter));
        }
      }
    }

    final List<ShapedSegment> segments = [];
    List<ShapedLetter> currentSeg = [];

    for (int i = 0; i < tokens.length; i++) {
      final _RawToken tok = tokens[i];
      if (tok.isSpace || tok.isZwnj) {
        if (currentSeg.isNotEmpty) {
          segments.add(
            ShapedSegment(
              letters: List.unmodifiable(currentSeg),
              gapAfter: tok.isSpace ? wordSpaceGap : defaultSegmentGap,
            ),
          );
          currentSeg = [];
        } else if (tok.isSpace && segments.isNotEmpty) {
          final last = segments.removeLast();
          segments.add(ShapedSegment(letters: last.letters, gapAfter: wordSpaceGap));
        }
        continue;
      }

      final PersianLetter letter = tok.letter!;
      final _RawToken? prev = i > 0 ? tokens[i - 1] : null;
      final _RawToken? next = i < tokens.length - 1 ? tokens[i + 1] : null;

      final bool joinsRight =
          prev != null && prev.isLetter && !prev.letter!.isNonConnector;
      final bool joinsLeft =
          !letter.isNonConnector && next != null && next.isLetter;

      final LetterPosition position;
      final String svgAssetPath;
      final String displayGlyph;
      bool attachFinalMadda = false;

      if (tok.isMadda) {
        if (joinsRight) {
          position = LetterPosition.finalPos;
          svgAssetPath = letter.getSvgAssetPath(LetterPosition.finalPos);
          displayGlyph = '\u200Dآ';
          attachFinalMadda = true;
        } else {
          position = LetterPosition.initial;
          svgAssetPath = letter.getSvgAssetPath(LetterPosition.initial);
          displayGlyph = 'آ';
        }
      } else if (joinsRight && joinsLeft) {
        position = LetterPosition.medial;
        svgAssetPath = letter.getSvgAssetPath(LetterPosition.medial);
        displayGlyph = letter.medial;
      } else if (joinsRight) {
        position = LetterPosition.finalPos;
        svgAssetPath = letter.getSvgAssetPath(LetterPosition.finalPos);
        displayGlyph = letter.finalForm;
      } else if (joinsLeft) {
        position = LetterPosition.initial;
        svgAssetPath = letter.getSvgAssetPath(LetterPosition.initial);
        displayGlyph = letter.initial;
      } else {
        position = LetterPosition.isolated;
        svgAssetPath = letter.getSvgAssetPath(LetterPosition.isolated);
        displayGlyph = letter.isolated;
      }

      currentSeg.add(
        ShapedLetter(
          letter: letter,
          position: position,
          svgAssetPath: svgAssetPath,
          displayGlyph: displayGlyph,
          isMadda: tok.isMadda,
          attachFinalMadda: attachFinalMadda,
          connectsRight: joinsRight,
          connectsLeft: joinsLeft,
        ),
      );

      if (!joinsLeft) {
        segments.add(
          ShapedSegment(
            letters: List.unmodifiable(currentSeg),
            gapAfter: defaultSegmentGap,
          ),
        );
        currentSeg = [];
      }
    }

    if (currentSeg.isNotEmpty) {
      segments.add(
        ShapedSegment(
          letters: List.unmodifiable(currentSeg),
          gapAfter: defaultSegmentGap,
        ),
      );
    }

    return segments;
  }

  /// Convenience helper returning all shaped letters in reading order.
  static List<ShapedLetter> flatten(String persianText) => [
        for (final seg in shape(persianText)) ...seg.letters,
      ];
}
