import 'package:material_ui/material_ui.dart';

import '../models/persian_letter.dart';

/// Displays Persian [text] with every occurrence of [targetLetter] styled using
/// [highlightStyle], while inserting Zero-Width Joiners across color boundaries
/// so cursive Arabic/Persian letter connections stay visually intact.
class HighlightedPersianText extends StatelessWidget {
  final String text;
  final PersianLetter targetLetter;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final TextAlign textAlign;

  const HighlightedPersianText({
    super.key,
    required this.text,
    required this.targetLetter,
    this.style,
    this.highlightStyle,
    this.textAlign = TextAlign.start,
  });

  static const Set<String> _rightJoiningOnly = {
    'ا',
    'آ',
    'أ',
    'إ',
    'د',
    'ذ',
    'ر',
    'ز',
    'ژ',
    'و',
    'ؤ',
    'ة',
  };

  static const Set<String> _dualJoining = {
    'ب',
    'پ',
    'ت',
    'ث',
    'ج',
    'چ',
    'ح',
    'خ',
    'س',
    'ش',
    'ص',
    'ض',
    'ط',
    'ظ',
    'ع',
    'غ',
    'ف',
    'ق',
    'ک',
    'گ',
    'ل',
    'م',
    'ن',
    'ه',
    'ی',
    'ئ',
    'ك',
    'ي',
    'ى',
    'ہ',
    'ـ',
  };

  static bool _isCombiningDiacritic(int codeUnit) {
    return (codeUnit >= 0x064B && codeUnit <= 0x065F) || codeUnit == 0x0670;
  }

  static bool _joinsLeft(String baseChar) => _dualJoining.contains(baseChar);

  static bool _joinsRight(String baseChar) =>
      _dualJoining.contains(baseChar) || _rightJoiningOnly.contains(baseChar);

  /// Returns whether [baseChar] represents [target] (including `آ` for `alef`
  /// and common Arabic keyboard variants).
  static bool matchesLetter(String baseChar, PersianLetter target) {
    switch (target.id) {
      case 'alef':
        return baseChar == 'ا' || baseChar == 'آ' || baseChar == 'أ' || baseChar == 'إ';
      case 'kaf':
        return baseChar == 'ک' || baseChar == 'ك';
      case 'ye':
        return baseChar == 'ی' || baseChar == 'ي' || baseChar == 'ى';
      case 'he':
        return baseChar == 'ه' || baseChar == 'ہ' || baseChar == 'ة';
      default:
        return baseChar == target.isolated;
    }
  }

  /// Splits [text] into styled [TextSpan] runs where matching occurrences of
  /// [targetLetter] receive [highlightStyle] and cursive joins across span
  /// boundaries are preserved with `\u200D` (ZWJ).
  static List<TextSpan> buildSpans({
    required String text,
    required PersianLetter targetLetter,
    required TextStyle highlightStyle,
  }) {
    if (text.isEmpty) return const [];

    final List<({String base, String cluster, bool highlighted})> clusters = [];
    final List<int> units = text.codeUnits;
    int i = 0;
    while (i < units.length) {
      final int start = i;
      final String base = String.fromCharCode(units[i]);
      i++;
      while (i < units.length && _isCombiningDiacritic(units[i])) {
        i++;
      }
      clusters.add((
        base: base,
        cluster: text.substring(start, i),
        highlighted: matchesLetter(base, targetLetter),
      ));
    }

    final List<TextSpan> spans = [];
    int runStart = 0;
    while (runStart < clusters.length) {
      final bool isHighlighted = clusters[runStart].highlighted;
      int runEnd = runStart;
      while (runEnd + 1 < clusters.length &&
          clusters[runEnd + 1].highlighted == isHighlighted) {
        runEnd++;
      }

      final bool connectPrev = runStart > 0 &&
          _joinsLeft(clusters[runStart - 1].base) &&
          _joinsRight(clusters[runStart].base);
      final bool connectNext = runEnd + 1 < clusters.length &&
          _joinsLeft(clusters[runEnd].base) &&
          _joinsRight(clusters[runEnd + 1].base);

      final StringBuffer buf = StringBuffer();
      if (connectPrev) buf.write('\u200D');
      for (int k = runStart; k <= runEnd; k++) {
        buf.write(clusters[k].cluster);
      }
      if (connectNext) buf.write('\u200D');

      spans.add(
        TextSpan(
          text: buf.toString(),
          style: isHighlighted ? highlightStyle : null,
        ),
      );
      runStart = runEnd + 1;
    }

    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBaseStyle = style ?? DefaultTextStyle.of(context).style;
    final effectiveHighlightStyle = highlightStyle ??
        effectiveBaseStyle.copyWith(
          color: Colors.deepOrange.shade700,
          fontWeight: FontWeight.w800,
        );

    return Text.rich(
      TextSpan(
        style: effectiveBaseStyle,
        children: buildSpans(
          text: text,
          targetLetter: targetLetter,
          highlightStyle: effectiveHighlightStyle,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: textAlign,
    );
  }
}
