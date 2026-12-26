import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salman/data/persian_alphabet.dart';
import 'package:salman/data/persian_words.dart';
import 'package:salman/models/persian_letter.dart';
import 'package:salman/services/persian_shaper.dart';

void main() {
  group('PersianShaper', () {
    test('shapes non-connecting word آب into two single-letter segments', () {
      final segments = PersianShaper.shape('آب');
      expect(segments.length, 2);
      expect(segments[0].letters.length, 1);
      expect(segments[0].letters[0].letter.id, 'alef');
      expect(segments[0].letters[0].isMadda, isTrue);
      expect(segments[0].letters[0].position, LetterPosition.initial);
      expect(segments[0].letters[0].svgAssetPath, 'assets/letters/alef_initial.svg');
      expect(segments[0].letters[0].connectsLeft, isFalse);

      expect(segments[1].letters.length, 1);
      expect(segments[1].letters[0].letter.id, 'be');
      expect(segments[1].letters[0].position, LetterPosition.isolated);
      expect(segments[1].letters[0].svgAssetPath, 'assets/letters/be_isolated.svg');
    });

    test('shapes بابا into two connected segments (با + با)', () {
      final segments = PersianShaper.shape('بابا');
      expect(segments.length, 2);
      for (final seg in segments) {
        expect(seg.letters.length, 2);
        expect(seg.letters[0].letter.id, 'be');
        expect(seg.letters[0].position, LetterPosition.initial);
        expect(seg.letters[0].connectsRight, isFalse);
        expect(seg.letters[0].connectsLeft, isTrue);

        expect(seg.letters[1].letter.id, 'alef');
        expect(seg.letters[1].position, LetterPosition.finalPos);
        expect(seg.letters[1].connectsRight, isTrue);
        expect(seg.letters[1].connectsLeft, isFalse);
      }
    });

    test('shapes fully connected words سیب and کمک into single segments', () {
      final sib = PersianShaper.shape('سیب');
      expect(sib.length, 1);
      expect(sib.first.letters.map((l) => l.letter.id).toList(), ['sin', 'ye', 'be']);
      expect(
        sib.first.letters.map((l) => l.position).toList(),
        [LetterPosition.initial, LetterPosition.medial, LetterPosition.finalPos],
      );

      final komak = PersianShaper.shape('کمک');
      expect(komak.length, 1);
      expect(komak.first.letters.map((l) => l.letter.id).toList(), ['kaf', 'mim', 'kaf']);
      expect(
        komak.first.letters.map((l) => l.position).toList(),
        [LetterPosition.initial, LetterPosition.medial, LetterPosition.finalPos],
      );
    });

    test('strips short vowel diacritics so vocalized and plain text shape identically', () {
      final plain = PersianShaper.flatten('کتاب');
      final vocalized = PersianShaper.flatten('کِتاب');
      expect(vocalized.length, plain.length);
      for (int i = 0; i < plain.length; i++) {
        expect(vocalized[i].svgAssetPath, plain[i].svgAssetPath);
        expect(vocalized[i].position, plain[i].position);
      }

      final mosallas = PersianShaper.flatten('مُثَلَّث');
      expect(mosallas.map((l) => l.letter.id).toList(), ['mim', 'se', 'lam', 'se']);
    });

    test('handles ZWNJ (نیم‌فاصله) and spaces cleanly', () {
      final zwnj = PersianShaper.shape('می\u200Cروم');
      expect(zwnj.length, 4); // می | ر | و | م
      expect(zwnj[0].letters.map((l) => l.letter.id).toList(), ['mim', 'ye']);
      expect(zwnj[0].letters[1].position, LetterPosition.finalPos);
      expect(zwnj[0].gapAfter, PersianShaper.defaultSegmentGap);

      final spaced = PersianShaper.shape('آب بابا');
      expect(spaced.length, 4); // آ | ب | با | با
      expect(spaced[1].gapAfter, PersianShaper.wordSpaceGap);
    });

    test('maps Arabic keyboard variants (ك ي ى ہ) to standard Persian letters', () {
      final letters = PersianShaper.flatten('كتاب سيب');
      expect(letters[0].letter.id, 'kaf');
      expect(letters[5].letter.id, 'ye');
    });

    test('marks right-joined Alef-Madda (e.g. قرآن) with attachFinalMadda', () {
      final segs = PersianShaper.shape('قرآن');
      // قر | آ | ن -> wait: ر is non-connector so آ is isolated there; test بِآ / مآ:
      expect(segs.length, 3);
      final joined = PersianShaper.shape('مآ');
      expect(joined.length, 1);
      expect(joined.first.letters.length, 2);
      expect(joined.first.letters[1].isMadda, isTrue);
      expect(joined.first.letters[1].attachFinalMadda, isTrue);
      expect(joined.first.letters[1].svgAssetPath, 'assets/letters/alef_final.svg');
    });
  });

  group('Persian words curriculum & assets', () {
    test('persianWords covers all 32 Persian letters plus Alef-Madda (آ)', () {
      final Set<String> coveredLetterIds = {};
      bool hasAlefMadda = false;

      for (final word in persianWords) {
        if (word.persian.contains('آ')) hasAlefMadda = true;
        for (final shaped in PersianShaper.flatten(word.persian)) {
          coveredLetterIds.add(shaped.letter.id);
        }
      }

      expect(hasAlefMadda, isTrue, reason: 'Expected at least one word with آ');
      for (final letter in persianAlphabet) {
        expect(
          coveredLetterIds.contains(letter.id),
          isTrue,
          reason: 'Letter "${letter.transliteration}" (${letter.isolated}) is not covered in persianWords',
        );
      }
      expect(coveredLetterIds.length, persianAlphabet.length);
    });

    test('all words have unique IDs, non-empty metadata, and valid SVG illustrations', () {
      final Set<String> ids = {};
      expect(persianWords.any((w) => w.id == 'komak' && w.persian == 'کمک'), isTrue);

      for (final word in persianWords) {
        expect(ids.add(word.id), isTrue, reason: 'Duplicate word id: ${word.id}');
        expect(word.persian.trim().isNotEmpty, isTrue);
        expect(word.vocalized.trim().isNotEmpty, isTrue);
        expect(word.transliteration.trim().isNotEmpty, isTrue);
        expect(word.meaning.trim().isNotEmpty, isTrue);

        final svgFile = File(word.imageAssetPath);
        expect(svgFile.existsSync(), isTrue, reason: 'Missing illustration: ${word.imageAssetPath}');
        final content = svgFile.readAsStringSync();
        expect(content.contains('<svg'), isTrue);
        expect(content.contains('viewBox="0 0 64 64"'), isTrue);
      }
    });
  });
}
