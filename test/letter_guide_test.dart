import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salman/data/persian_alphabet.dart';
import 'package:salman/models/letter_guide.dart';
import 'package:salman/models/persian_letter.dart';

void main() {
  test('LetterGuide parses all 115 letter SVGs with valid strokes', () {
    final dir = Directory('assets/letters');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.svg'))
        .toList();

    expect(files.length, 115);
    for (final file in files) {
      final guide = LetterGuide.parseSvg(file.readAsStringSync());
      expect(guide.strokes.isNotEmpty, isTrue, reason: 'No stroke parsed for ${file.path}');
      for (final stroke in guide.strokes) {
        expect(stroke.totalLength, greaterThan(10.0), reason: 'Zero-length stroke in ${file.path}');
      }
    }
  });

  test('GuidedTracingController fills Alef even with shaky off-center downward drag', () {
    final svg = File('assets/letters/alef_isolated.svg').readAsStringSync();
    final guide = LetterGuide.parseSvg(svg);
    final controller = GuidedTracingController();
    bool completed = false;
    controller.onCompleted = () => completed = true;
    controller.setGuide(guide);

    // Drag 40px to the right of Alef (x=240 instead of x=200) moving downward.
    controller.handlePointerDown(const Offset(240, 92));
    for (double y = 100; y <= 270; y += 12) {
      controller.handlePointerMove(Offset(240 + (y % 24 == 0 ? 8 : -8), y));
    }
    controller.handlePointerUp();

    expect(controller.isCompleted, isTrue);
    expect(completed, isTrue);
    expect(controller.progressFraction, 1.0);
  });

  test('GuidedTracingController rejects dragging in the wrong direction', () {
    final svg = File('assets/letters/alef_isolated.svg').readAsStringSync();
    final guide = LetterGuide.parseSvg(svg);
    final controller = GuidedTracingController();
    controller.setGuide(guide);

    // Drag upward instead of downward.
    controller.handlePointerDown(const Offset(200, 100));
    controller.handlePointerMove(const Offset(200, 80));
    controller.handlePointerMove(const Offset(200, 60));

    expect(controller.isCompleted, isFalse);
    expect(controller.currentStrokeProgress, lessThan(20.0));
    expect(controller.isWrongDirection, isTrue);
  });

  test('GuidedTracingController completes Be body and forgives imprecise dot click', () {
    final svg = File('assets/letters/be_isolated.svg').readAsStringSync();
    final guide = LetterGuide.parseSvg(svg);
    expect(guide.strokes.length, 1);
    expect(guide.dots.length, 1);

    final controller = GuidedTracingController();
    bool completed = false;
    controller.onCompleted = () => completed = true;
    controller.setGuide(guide);

    // Rough path roughly following Be (down from right, left along base, up on left).
    final pts = <Offset>[
      const Offset(330, 200),
      const Offset(325, 240),
      const Offset(295, 275),
      const Offset(245, 285),
      const Offset(190, 285),
      const Offset(135, 280),
      const Offset(90, 255),
      const Offset(75, 205),
    ];
    controller.handlePointerDown(pts.first);
    for (final p in pts.skip(1)) {
      controller.handlePointerMove(p);
    }
    controller.handlePointerUp();

    expect(controller.inDotsPhase, isTrue);
    expect(controller.isCompleted, isFalse);

    // Click 30px away from the dot center (200, 312).
    controller.handlePointerDown(const Offset(224, 330));
    controller.handlePointerUp();

    expect(controller.isCompleted, isTrue);
    expect(completed, isTrue);

    // Undo un-fills the dot cleanly.
    controller.undo();
    expect(controller.isCompleted, isFalse);
    expect(controller.filledDotIndices, isEmpty);
  });

  test('Alef supports Initial form (آ) and completes 2-stroke guided tracing', () {
    final alef = persianAlphabet.firstWhere((l) => l.id == 'alef');
    expect(alef.supportsPosition(LetterPosition.isolated), isTrue);
    expect(alef.supportsPosition(LetterPosition.initial), isTrue);
    expect(alef.supportsPosition(LetterPosition.medial), isFalse);
    expect(alef.supportsPosition(LetterPosition.finalPos), isTrue);
    expect(alef.getForm(LetterPosition.initial), 'آ');

    final svg = File(alef.getSvgAssetPath(LetterPosition.initial)).readAsStringSync();
    final guide = LetterGuide.parseSvg(svg);
    expect(guide.strokes.length, 2);
    expect(guide.dots, isEmpty);

    final controller = GuidedTracingController();
    bool completed = false;
    controller.onCompleted = () => completed = true;
    controller.setGuide(guide);

    // Stroke 1: vertical stem downward.
    controller.handlePointerDown(const Offset(205, 122));
    for (double y = 135; y <= 270; y += 15) {
      controller.handlePointerMove(Offset(205, y));
    }
    controller.handlePointerUp();
    expect(controller.activeStrokeIndex, 1);
    expect(controller.isCompleted, isFalse);

    // Stroke 2: madda hat right-to-left.
    controller.handlePointerDown(const Offset(256, 76));
    for (double x = 242; x >= 146; x -= 12) {
      controller.handlePointerMove(Offset(x, 82));
    }
    controller.handlePointerUp();
    expect(controller.isCompleted, isTrue);
    expect(completed, isTrue);
  });

  test('GuidedTracingController completes medial Be tooth with right connector', () {
    final svg = File('assets/letters/be_medial.svg').readAsStringSync();
    final guide = LetterGuide.parseSvg(svg);
    expect(guide.strokes.length, 1);
    expect(guide.dots.length, 1);

    final controller = GuidedTracingController();
    controller.setGuide(guide);

    // Drag right-to-left along connector, up the tooth, then down-left to tail.
    final pts = <Offset>[
      const Offset(326, 270),
      const Offset(280, 270),
      const Offset(234, 270),
      const Offset(214, 252),
      const Offset(212, 224),
      const Offset(212, 208),
      const Offset(210, 232),
      const Offset(194, 262),
      const Offset(155, 270),
      const Offset(115, 270),
      const Offset(82, 270),
    ];
    controller.handlePointerDown(pts.first);
    for (final p in pts.skip(1)) {
      controller.handlePointerMove(p);
    }
    controller.handlePointerUp();

    expect(controller.inDotsPhase, isTrue);

    controller.handlePointerDown(const Offset(200, 315));
    controller.handlePointerUp();
    expect(controller.isCompleted, isTrue);
  });

  test('GuidedTracingController completes final Be bowl with right connector', () {
    final svg = File('assets/letters/be_final.svg').readAsStringSync();
    final guide = LetterGuide.parseSvg(svg);
    expect(guide.strokes.length, 1);
    expect(guide.dots.length, 1);

    final controller = GuidedTracingController();
    controller.setGuide(guide);

    final pts = <Offset>[
      const Offset(338, 270),
      const Offset(306, 270),
      const Offset(288, 250),
      const Offset(286, 224),
      const Offset(286, 202),
      const Offset(284, 232),
      const Offset(260, 260),
      const Offset(215, 270),
      const Offset(165, 270),
      const Offset(115, 266),
      const Offset(78, 245),
      const Offset(64, 202),
    ];
    controller.handlePointerDown(pts.first);
    for (final p in pts.skip(1)) {
      controller.handlePointerMove(p);
    }
    controller.handlePointerUp();

    expect(controller.inDotsPhase, isTrue);

    controller.handlePointerDown(const Offset(175, 312));
    controller.handlePointerUp();
    expect(controller.isCompleted, isTrue);
  });
}
