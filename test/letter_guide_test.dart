import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salman/models/letter_guide.dart';

void main() {
  test('LetterGuide parses all 114 letter SVGs with valid strokes', () {
    final dir = Directory('assets/letters');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.svg'))
        .toList();

    expect(files.length, 114);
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
}
