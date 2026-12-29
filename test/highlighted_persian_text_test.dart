import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salman/data/persian_alphabet.dart';
import 'package:salman/widgets/highlighted_persian_text.dart';

void main() {
  const highlightStyle = TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w800);

  test('Every Persian letter has example words and a sentence containing that letter', () {
    for (final letter in persianAlphabet) {
      expect(
        letter.exampleWords,
        isNotEmpty,
        reason: '${letter.id} should have example words',
      );
      for (final word in letter.exampleWords) {
        final spans = HighlightedPersianText.buildSpans(
          text: word,
          targetLetter: letter,
          highlightStyle: highlightStyle,
        );
        final hasHighlight = spans.any((s) => s.style == highlightStyle);
        expect(
          hasHighlight,
          isTrue,
          reason: 'Example word "$word" for ${letter.id} should contain highlighted letter',
        );
      }

      expect(
        letter.exampleSentence,
        isNotEmpty,
        reason: '${letter.id} should have an example sentence',
      );
      final sentenceSpans = HighlightedPersianText.buildSpans(
        text: letter.exampleSentence,
        targetLetter: letter,
        highlightStyle: highlightStyle,
      );
      expect(
        sentenceSpans.any((s) => s.style == highlightStyle),
        isTrue,
        reason:
            'Example sentence "${letter.exampleSentence}" for ${letter.id} should contain highlighted letter',
      );
    }
  });

  test('Preserves cursive joining with ZWJ across highlighted boundaries', () {
    final te = persianAlphabet.firstWhere((l) => l.id == 'te');
    final spans = HighlightedPersianText.buildSpans(
      text: 'کتاب',
      targetLetter: te,
      highlightStyle: highlightStyle,
    );

    expect(spans.length, 3);
    expect(spans[0].text, 'ک\u200D');
    expect(spans[0].style, isNull);
    expect(spans[1].text, '\u200Dت\u200D');
    expect(spans[1].style, highlightStyle);
    expect(spans[2].text, '\u200Dاب');
    expect(spans[2].style, isNull);
  });

  test('Does not insert ZWJ after non-connectors or before ZWNJ', () {
    final alef = persianAlphabet.firstWhere((l) => l.id == 'alef');
    final abSpans = HighlightedPersianText.buildSpans(
      text: 'آب',
      targetLetter: alef,
      highlightStyle: highlightStyle,
    );
    expect(abSpans.map((s) => s.text).toList(), ['آ', 'ب']);
    expect(abSpans[0].style, highlightStyle);
    expect(abSpans[1].style, isNull);

    final ye = persianAlphabet.firstWhere((l) => l.id == 'ye');
    final zwnjSpans = HighlightedPersianText.buildSpans(
      text: 'می‌کند',
      targetLetter: ye,
      highlightStyle: highlightStyle,
    );
    expect(zwnjSpans.map((s) => s.text).toList(), ['م\u200D', '\u200Dی', '\u200Cکند']);
    expect(zwnjSpans[1].style, highlightStyle);
  });
}
