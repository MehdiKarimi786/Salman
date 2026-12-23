import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salman/config/about_info.dart';
import 'package:salman/data/persian_alphabet.dart';
import 'package:salman/main.dart';
import 'package:salman/models/persian_letter.dart';

void main() {
  testWidgets('Salman app renders initial letter screen', (WidgetTester tester) async {
    await tester.pumpWidget(const SalmanApp());
    expect(find.text('Salman'), findsOneWidget);
    expect(find.textContaining('Alef'), findsOneWidget);
    expect(find.text('Guided'), findsNothing);
    expect(find.text('Final آخر'), findsOneWidget);
  });

  test('All 32 Persian letters have bundled neural audio MP3s', () {
    for (final letter in persianAlphabet) {
      final file = File('assets/${letter.audioAssetPath}');
      expect(file.existsSync(), isTrue, reason: 'Missing audio asset for ${letter.id}');
      expect(file.lengthSync(), greaterThan(0), reason: 'Empty audio asset for ${letter.id}');
    }
  });

  testWidgets('About screen opens from app bar and shows author info', (WidgetTester tester) async {
    await tester.pumpWidget(const SalmanApp());
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.text('About'), findsOneWidget);
    expect(find.text(AboutInfo.authorName), findsOneWidget);
    expect(find.text('Version ${AboutInfo.appVersion}'), findsOneWidget);
  });

  testWidgets('Next and Prev step through supported positions before switching letters', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SalmanApp());

    LetterPosition selectedPos() =>
        tester.widget<SegmentedButton<LetterPosition>>(find.byType(SegmentedButton<LetterPosition>)).selected.first;

    // Starts on Alef (Isolated -> Initial -> Final -> Be Isolated).
    expect(find.text('1 / 32'), findsOneWidget);
    expect(selectedPos(), LetterPosition.isolated);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('1 / 32'), findsOneWidget);
    expect(selectedPos(), LetterPosition.initial);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('1 / 32'), findsOneWidget);
    expect(selectedPos(), LetterPosition.finalPos);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('2 / 32'), findsOneWidget);
    expect(selectedPos(), LetterPosition.isolated);

    // Be supports all 4 forms: Isolated -> Initial -> Medial -> Final -> Pe Isolated.
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(selectedPos(), LetterPosition.initial);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(selectedPos(), LetterPosition.medial);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(selectedPos(), LetterPosition.finalPos);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('3 / 32'), findsOneWidget);
    expect(selectedPos(), LetterPosition.isolated);

    // Prev reverses: Pe Isolated -> Be Final -> Be Medial -> Be Initial -> Be Isolated -> Alef Final.
    await tester.tap(find.text('Prev'));
    await tester.pump();
    expect(find.text('2 / 32'), findsOneWidget);
    expect(selectedPos(), LetterPosition.finalPos);

    await tester.tap(find.text('Prev'));
    await tester.pump();
    expect(selectedPos(), LetterPosition.medial);

    await tester.tap(find.text('Prev'));
    await tester.pump();
    expect(selectedPos(), LetterPosition.initial);

    await tester.tap(find.text('Prev'));
    await tester.pump();
    expect(selectedPos(), LetterPosition.isolated);

    await tester.tap(find.text('Prev'));
    await tester.pump();
    expect(find.text('1 / 32'), findsOneWidget);
    expect(selectedPos(), LetterPosition.finalPos);
  });
}
