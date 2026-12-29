import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salman/config/about_info.dart';
import 'package:salman/data/persian_alphabet.dart';
import 'package:salman/data/persian_words.dart';
import 'package:salman/main.dart';
import 'package:salman/models/persian_letter.dart';
import 'package:salman/screens/exercise_screen.dart';
import 'package:salman/services/word_guide_composer.dart';
import 'package:salman/widgets/highlighted_persian_text.dart';
import 'package:salman/widgets/tracing_canvas.dart';

void main() {
  testWidgets('Salman app renders initial letter screen', (WidgetTester tester) async {
    await tester.pumpWidget(const SalmanApp());
    expect(find.text('Salman'), findsOneWidget);
    expect(find.textContaining('Alef'), findsOneWidget);
    expect(find.text('Guided'), findsNothing);
    expect(find.text('Final آخر'), findsOneWidget);
    expect(find.text('Letters حروف'), findsOneWidget);
    expect(find.text('Words کلمات'), findsOneWidget);

    final alef = persianAlphabet.first;
    final highlightedWidgets = tester
        .widgetList<HighlightedPersianText>(find.byType(HighlightedPersianText))
        .toList();
    expect(
      highlightedWidgets.map((w) => w.text),
      containsAll([...alef.exampleWords, alef.exampleSentence]),
    );
  });

  test('All 32 Persian letters have bundled neural audio MP3s', () {
    for (final letter in persianAlphabet) {
      final file = File('assets/${letter.audioAssetPath}');
      expect(file.existsSync(), isTrue, reason: 'Missing audio asset for ${letter.id}');
      expect(file.lengthSync(), greaterThan(0), reason: 'Empty audio asset for ${letter.id}');
    }
  });

  test('All 36 Persian words have bundled neural audio MP3s', () {
    for (final word in persianWords) {
      final file = File('assets/${word.audioAssetPath}');
      expect(file.existsSync(), isTrue, reason: 'Missing word audio asset for ${word.id}');
      expect(file.lengthSync(), greaterThan(0), reason: 'Empty word audio asset for ${word.id}');
    }
  });

  testWidgets('About screen opens from app bar and shows author info', (WidgetTester tester) async {
    await tester.pumpWidget(const SalmanApp());
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.text('About'), findsOneWidget);
    expect(find.text(AboutInfo.appStoryFa), findsOneWidget);
    expect(find.text(AboutInfo.heyatInstagram), findsOneWidget);
    expect(find.text('Version ${AboutInfo.appVersion}'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(AboutInfo.linkedin),
      200.0,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(AboutInfo.authorName), findsOneWidget);
    expect(find.text(AboutInfo.email), findsOneWidget);
    expect(find.text(AboutInfo.github), findsOneWidget);
    expect(find.text(AboutInfo.linkedin), findsOneWidget);
    expect(find.byTooltip('Open Email'), findsOneWidget);
    expect(find.byTooltip('Open GitHub'), findsOneWidget);
    expect(find.byTooltip('Open LinkedIn'), findsOneWidget);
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

  testWidgets('Words mode switches cleanly, shows illustration and breakdown, and navigates flat word list', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ExerciseScreen(
          wordComposer: WordGuideComposer(loader: (p) async => File(p).readAsStringSync()),
        ),
      ),
    );

    // Switch to Words mode.
    await tester.tap(find.text('Words کلمات'));
    await tester.pumpAndSettle();

    expect(find.text('1 / ${persianWords.length}'), findsOneWidget);
    expect(find.text('Âb'), findsOneWidget);
    expect(find.text('Water'), findsOneWidget);
    expect(find.byType(SegmentedButton<LetterPosition>), findsNothing);
    expect(find.byType(SvgPicture), findsWidgets);
    // Letter breakdown chips for آب (آ Initial + ب Isolated).
    expect(find.text('Initial'), findsOneWidget);
    expect(find.text('Isolated'), findsOneWidget);

    // Next advances to بابا (2 / 36).
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('2 / ${persianWords.length}'), findsOneWidget);
    expect(find.text('Bâbâ'), findsOneWidget);
    expect(find.text('Dad'), findsOneWidget);

    // Prev returns to آب, and Prev again wraps to last word سلام (36 / 36).
    await tester.tap(find.text('Prev'));
    await tester.pumpAndSettle();
    expect(find.text('1 / ${persianWords.length}'), findsOneWidget);

    await tester.tap(find.text('Prev'));
    await tester.pumpAndSettle();
    expect(find.text('${persianWords.length} / ${persianWords.length}'), findsOneWidget);
    expect(find.text('Salâm'), findsOneWidget);

    // Switching back to Letters restores the 4-position selector.
    await tester.tap(find.text('Letters حروف'));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<LetterPosition>), findsOneWidget);
    expect(find.text('1 / 32'), findsOneWidget);
  });

  testWidgets('Browse bottom sheet in Words mode shows flat word grid and selects a word', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ExerciseScreen(
          wordComposer: WordGuideComposer(loader: (p) async => File(p).readAsStringSync()),
        ),
      ),
    );

    await tester.tap(find.text('Words کلمات'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.grid_view_rounded));
    await tester.pumpAndSettle();

    expect(find.text('All ${persianWords.length} Persian Words (کلمات فارسی)'), findsOneWidget);
    // Verify no category headings exist in the flat word list.
    expect(find.text('Basics'), findsNothing);
    expect(find.text('Family'), findsNothing);

    // Tap بابا in the grid sheet.
    await tester.tap(find.text('Bâbâ · Dad'));
    await tester.pumpAndSettle();

    expect(find.text('2 / ${persianWords.length}'), findsOneWidget);
    expect(find.text('Bâbâ'), findsOneWidget);
  });

  testWidgets('Wide screen shows flat word sidebar and allows selecting کمک', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: ExerciseScreen(
          wordComposer: WordGuideComposer(loader: (p) async => File(p).readAsStringSync()),
        ),
      ),
    );

    await tester.tap(find.text('Words کلمات'));
    await tester.pumpAndSettle();

    // Scroll sidebar until کمک is visible and select it.
    final sidebarList = find.byType(ListView);
    expect(sidebarList, findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Komak'),
      200.0,
      scrollable: find.descendant(of: sidebarList, matching: find.byType(Scrollable)),
    );
    await tester.tap(find.text('Komak'));
    await tester.pumpAndSettle();

    expect(find.text('Help'), findsWidgets);
    expect(find.text('21 / ${persianWords.length}'), findsOneWidget);
    // Breakdown for کمک: ک Initial + م Medial + ک Final.
    expect(find.text('Initial'), findsOneWidget);
    expect(find.text('Medial'), findsOneWidget);
    expect(find.text('Final'), findsOneWidget);
  });

  testWidgets('Words mode supports interactive tracing on canvas, breakdown chip taps, and Clear', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ExerciseScreen(
          wordComposer: WordGuideComposer(loader: (p) async => File(p).readAsStringSync()),
        ),
      ),
    );

    await tester.tap(find.text('Words کلمات'));
    await tester.pumpAndSettle();

    // Starts on آب (Part 1/2 · Trace body).
    expect(find.text('Part 1/2 · Trace body'), findsOneWidget);

    // Tap a breakdown chip to verify speaking a constituent letter works cleanly.
    await tester.tap(find.text('Initial'));
    await tester.pump();

    // Compute exact screen position of the first stroke (آ stem) inside the centered SVG box.
    final canvasWidget = tester.widget<TracingCanvas>(find.byType(TracingCanvas));
    final guide = canvasWidget.composedGuide!;
    final stroke = guide.strokes.first;
    final canvasBox = tester.getRect(find.byType(TracingCanvas));
    const double pad = 16.0;
    final double innerW = canvasBox.width - pad * 2;
    final double innerH = canvasBox.height - pad * 2;
    final double scaleX = innerW / guide.viewBoxWidth;
    final double scaleY = innerH / guide.viewBoxHeight;
    final double scale = scaleX < scaleY ? scaleX : scaleY;
    final double svgLeft = canvasBox.left + (canvasBox.width - guide.viewBoxWidth * scale) / 2;
    final double svgTop = canvasBox.top + (canvasBox.height - guide.viewBoxHeight * scale) / 2;
    Offset toScreen(Offset svgPt) => Offset(svgLeft + svgPt.dx * scale, svgTop + svgPt.dy * scale);

    final gesture = await tester.startGesture(toScreen(stroke.pointAt(0)));
    for (int i = 1; i <= 10; i++) {
      final double d = stroke.totalLength * (i / 10);
      await gesture.moveTo(toScreen(stroke.pointAt(d)));
      await tester.pump();
    }
    await gesture.up();
    await tester.pump();

    // After completing the Alef stem, progress advances and the badge moves to the madda mark.
    final progressBar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(progressBar.value, greaterThan(0.0));
    expect(find.text('Part 1/2 · Draw mark'), findsOneWidget);

    // Clear resets progress back to 0.
    await tester.tap(find.text('Clear'));
    await tester.pump();

    final clearedBar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(clearedBar.value, 0.0);
    expect(find.text('Part 1/2 · Trace body'), findsOneWidget);
  });
}
