import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:salman/data/persian_words.dart';
import 'package:salman/models/letter_guide.dart';
import 'package:salman/services/word_guide_composer.dart';

void _traceStrokeToCompletion(GuidedTracingController controller, GuideStroke stroke) {
  final double len = stroke.totalLength;
  const double step = 10.0;
  controller.handlePointerDown(stroke.pointAt(0.0));
  for (double d = step; d <= len + step; d += step) {
    if (controller.activeStroke != stroke) break;
    controller.handlePointerMove(stroke.pointAt(d.clamp(0.0, len)));
  }
  controller.handlePointerUp();
}

void _completeGuideViaController(GuidedTracingController controller) {
  int safety = 0;
  while (!controller.isCompleted && safety < 200) {
    safety++;
    final step = controller.activeStep;
    expect(step, isNotNull, reason: 'Active step unexpectedly null before completion');
    if (step is GuideStrokeStep) {
      _traceStrokeToCompletion(controller, step.stroke);
    } else if (step is GuideDotsStep) {
      for (final dot in step.dots) {
        controller.handlePointerDown(dot.center);
        controller.handlePointerUp();
      }
    }
  }
}

void main() {
  late WordGuideComposer composer;

  setUp(() {
    composer = WordGuideComposer(loader: (path) => File(path).readAsString());
  });

  test('all 36 words compose into valid guides and complete through GuidedTracingController', () async {
    for (final word in persianWords) {
      final guide = await composer.composeWord(word.persian);
      expect(guide.isEmpty, isFalse, reason: 'Empty guide for ${word.id} (${word.persian})');
      expect(guide.viewBoxHeight, LetterGuide.viewBoxSize);
      expect(guide.viewBoxWidth, greaterThanOrEqualTo(LetterGuide.viewBoxSize));
      expect(guide.strokes.isNotEmpty, isTrue);

      for (final stroke in guide.strokes) {
        expect(stroke.totalLength, greaterThan(10.0), reason: 'Zero-length stroke in ${word.id}');
      }

      final controller = GuidedTracingController();
      bool completed = false;
      controller.onCompleted = () => completed = true;
      controller.setGuide(guide);

      _completeGuideViaController(controller);

      expect(controller.isCompleted, isTrue, reason: 'Failed to complete ${word.id}');
      expect(completed, isTrue, reason: 'onCompleted did not fire for ${word.id}');
      expect(controller.progressFraction, 1.0);
    }
  });

  test('کتاب orders dots BEFORE sarkesh of ک within the first connected segment', () async {
    final guide = await composer.composeWord('کتاب');
    expect(guide.segments.length, 2); // کتا | ب

    // Segment 0 (کتا): [merged body, 2 dots of ت, sarkesh of ک]
    final seg0Steps = guide.segments[0].steps;
    expect(seg0Steps.length, 3);
    expect(seg0Steps[0], isA<GuideStrokeStep>());
    expect((seg0Steps[0] as GuideStrokeStep).stroke.kind, GuideStrokeKind.body);
    expect(seg0Steps[1], isA<GuideDotsStep>());
    expect((seg0Steps[1] as GuideDotsStep).dots.length, 2);
    expect(seg0Steps[2], isA<GuideStrokeStep>());
    expect((seg0Steps[2] as GuideStrokeStep).stroke.kind, GuideStrokeKind.sarkesh);

    // Segment 1 (ب): [body, 1 dot]
    final seg1Steps = guide.segments[1].steps;
    expect(seg1Steps.length, 2);
    expect(seg1Steps[0], isA<GuideStrokeStep>());
    expect(seg1Steps[1], isA<GuideDotsStep>());
    expect((seg1Steps[1] as GuideDotsStep).dots.length, 1);

    // Verify controller transitions step-by-step in exact Persian order.
    final controller = GuidedTracingController()..setGuide(guide);
    expect(controller.activeSegmentIndex, 0);
    expect(controller.activeStepIndex, 0);

    // 1. Body of کتا -> enters dots phase (NOT sarkesh yet!).
    _traceStrokeToCompletion(controller, (seg0Steps[0] as GuideStrokeStep).stroke);
    expect(controller.activeSegmentIndex, 0);
    expect(controller.inDotsPhase, isTrue);

    // 2. Tap 2 dots of ت -> moves to ک sarkesh.
    for (final dot in (seg0Steps[1] as GuideDotsStep).dots) {
      controller.handlePointerDown(dot.center);
      controller.handlePointerUp();
    }
    expect(controller.activeSegmentIndex, 0);
    expect(controller.inDotsPhase, isFalse);
    expect(controller.activeStroke?.kind, GuideStrokeKind.sarkesh);

    // 3. Draw ک sarkesh -> advances to Segment 1 (ب).
    _traceStrokeToCompletion(controller, (seg0Steps[2] as GuideStrokeStep).stroke);
    expect(controller.activeSegmentIndex, 1);
    expect(controller.activeStroke?.kind, GuideStrokeKind.body);
  });

  test('عینک places ی and ن dots before final ک sarkesh in one connected segment', () async {
    final guide = await composer.composeWord('عینک');
    expect(guide.segments.length, 1);
    final steps = guide.segments.first.steps;
    expect(steps.length, 3);
    expect((steps[0] as GuideStrokeStep).stroke.kind, GuideStrokeKind.body);
    expect((steps[1] as GuideDotsStep).dots.length, 3); // 2 for ی + 1 for ن
    expect((steps[2] as GuideStrokeStep).stroke.kind, GuideStrokeKind.sarkesh);
  });

  test('کمک merges کـ + ـمـ + ـک into one continuous body path followed by two sarkesh strokes', () async {
    final guide = await composer.composeWord('کمک');
    expect(guide.segments.length, 1);
    final steps = guide.segments.first.steps;
    expect(steps.length, 3);

    final bodyStroke = (steps[0] as GuideStrokeStep).stroke;
    expect(bodyStroke.kind, GuideStrokeKind.body);
    // Single continuous sub-path with zero breaks between connected letters.
    expect(bodyStroke.path.computeMetrics().length, 1);

    expect((steps[1] as GuideStrokeStep).stroke.kind, GuideStrokeKind.sarkesh);
    expect((steps[2] as GuideStrokeStep).stroke.kind, GuideStrokeKind.sarkesh);

    // First sarkesh (initial ک) sits to the right of the second sarkesh (final ک).
    final firstStart = (steps[1] as GuideStrokeStep).stroke.pointAt(0);
    final secondStart = (steps[2] as GuideStrokeStep).stroke.pointAt(0);
    expect(firstStart.dx, greaterThan(secondStart.dx));
  });

  test('ظرف places ظ structural stem before dot, and گربه has two sarkesh strokes for گ', () async {
    final zarf = await composer.composeWord('ظرف');
    expect(zarf.segments.length, 2); // ظر | ف
    final zarSteps = zarf.segments[0].steps;
    expect(zarSteps.length, 3);
    expect((zarSteps[0] as GuideStrokeStep).stroke.kind, GuideStrokeKind.body);
    expect((zarSteps[1] as GuideStrokeStep).stroke.kind, GuideStrokeKind.mark);
    expect((zarSteps[2] as GuideDotsStep).dots.length, 1);

    final gorbeh = await composer.composeWord('گربه');
    expect(gorbeh.segments.length, 2); // گر | به
    final garSteps = gorbeh.segments[0].steps;
    expect(garSteps.length, 3);
    expect((garSteps[0] as GuideStrokeStep).stroke.kind, GuideStrokeKind.body);
    expect((garSteps[1] as GuideStrokeStep).stroke.kind, GuideStrokeKind.sarkesh);
    expect((garSteps[2] as GuideStrokeStep).stroke.kind, GuideStrokeKind.sarkesh);
  });

  test('undo reverses cleanly across segment boundaries, sarkesh, dots, and strokes', () async {
    final guide = await composer.composeWord('کتاب');
    final controller = GuidedTracingController()..setGuide(guide);
    _completeGuideViaController(controller);
    expect(controller.isCompleted, isTrue);

    // Undo ب dot -> back in Segment 1 dots phase.
    controller.undo();
    expect(controller.isCompleted, isFalse);
    expect(controller.activeSegmentIndex, 1);
    expect(controller.inDotsPhase, isTrue);

    // Undo ب body -> back on Segment 1 body stroke.
    controller.undo();
    expect(controller.activeSegmentIndex, 1);
    expect(controller.activeStroke?.kind, GuideStrokeKind.body);

    // Undo back into Segment 0 -> lands on ک sarkesh.
    controller.undo();
    expect(controller.activeSegmentIndex, 0);
    expect(controller.activeStroke?.kind, GuideStrokeKind.sarkesh);

    // Undo back into Segment 0 dots -> 1 of 2 ت dots remains filled.
    controller.undo();
    expect(controller.activeSegmentIndex, 0);
    expect(controller.inDotsPhase, isTrue);
    expect(controller.activeStepFilledDotIndices.length, 1);
  });

  test('right-joined Alef-Madda (مآ) attaches madda hat stroke', () async {
    final guide = await composer.composeWord('مآ');
    expect(guide.segments.length, 1);
    final steps = guide.segments.first.steps;
    expect(steps.length, 2);
    expect((steps[0] as GuideStrokeStep).stroke.kind, GuideStrokeKind.body);
    expect((steps[1] as GuideStrokeStep).stroke.kind, GuideStrokeKind.mark);
  });

  test('toleranceScale widens lock-on tolerance for compact screens without breaking direction checks', () async {
    final guide = await composer.composeWord('بابا');
    final controller = GuidedTracingController()
      ..setGuide(guide)
      ..setToleranceScale(2.0);

    final firstStroke = controller.activeStroke!;
    final start = firstStroke.pointAt(0);
    // Offset 100 SVG px away (within scaled lock-on tolerance 72 * 2 = 144).
    controller.handlePointerDown(start + const Offset(100, 0));
    controller.handlePointerMove(start + const Offset(100, 25));
    expect(controller.currentStrokeProgress, greaterThan(0.0));
  });
}
