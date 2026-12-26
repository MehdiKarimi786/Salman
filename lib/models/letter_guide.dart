import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Semantic role of a guide stroke within a segment.
enum GuideStrokeKind {
  /// Primary continuous body stroke (single letter or merged connected segment).
  body,

  /// Structural secondary mark drawn before dots (e.g. `آ` madda, `ط`/`ظ` vertical stem).
  mark,

  /// Diagonal bar (`سرکش`) of `ک` or `گ`, drawn after dots in Persian handwriting.
  sarkesh,
}

/// A single ordered stroke extracted from an SVG or composed at runtime.
class GuideStroke {
  final Path path;
  final double strokeWidth;
  final GuideStrokeKind kind;
  final double totalLength;
  final List<Offset> _points;
  final List<Offset> _tangents;
  final double _sampleStep;

  GuideStroke._({
    required this.path,
    required this.strokeWidth,
    required this.kind,
    required this.totalLength,
    required List<Offset> points,
    required List<Offset> tangents,
    required double sampleStep,
  })  : _points = points,
        _tangents = tangents,
        _sampleStep = sampleStep;

  factory GuideStroke.fromPath(
    Path path, {
    double strokeWidth = 18.0,
    GuideStrokeKind kind = GuideStrokeKind.body,
  }) {
    const double step = 2.0;
    final List<Offset> points = [];
    final List<Offset> tangents = [];
    double total = 0.0;

    for (final metric in path.computeMetrics()) {
      final double len = metric.length;
      if (len <= 0) continue;
      final int count = math.max(2, (len / step).ceil());
      for (int i = 0; i <= count; i++) {
        // Avoid duplicating the seam point between sub-contours.
        if (i == 0 && points.isNotEmpty) continue;
        final double d = (len * i / count).clamp(0.0, len);
        final Tangent? t = metric.getTangentForOffset(d);
        if (t != null) {
          points.add(t.position);
          final double vLen = t.vector.distance;
          tangents.add(vLen > 1e-6 ? t.vector / vLen : const Offset(1, 0));
        }
      }
      total += len;
    }

    if (points.isEmpty) {
      points.add(Offset.zero);
      tangents.add(const Offset(1, 0));
    }

    return GuideStroke._(
      path: path,
      strokeWidth: strokeWidth,
      kind: kind,
      totalLength: total,
      points: points,
      tangents: tangents,
      sampleStep: total > 0 && points.length > 1 ? total / (points.length - 1) : step,
    );
  }

  int _indexForDistance(double distance) {
    if (_points.length <= 1 || totalLength <= 0) return 0;
    final int idx = (distance / _sampleStep).round();
    return idx.clamp(0, _points.length - 1);
  }

  Offset pointAt(double distance) => _points[_indexForDistance(distance)];

  /// Returns a smoothed unit forward tangent starting at [distance].
  Offset tangentAt(double distance, {double window = 10.0}) {
    if (_points.length <= 1 || totalLength <= 0) return const Offset(1, 0);
    final double d0 = distance.clamp(0.0, totalLength);
    final double d1 = (d0 + window).clamp(0.0, totalLength);
    if ((d1 - d0) >= 2.0) {
      final Offset chord = pointAt(d1) - pointAt(d0);
      final double len = chord.distance;
      if (len > 1e-3) return chord / len;
    }
    return _tangents[_indexForDistance(d0)];
  }

  /// Finds the closest sample distance in `[minDist, maxDist]` to [svgPos].
  ({double distance, double error}) closestSampleInRange(
    Offset svgPos,
    double minDist,
    double maxDist,
  ) {
    final int startIdx = _indexForDistance(minDist.clamp(0.0, totalLength));
    final int endIdx = _indexForDistance(maxDist.clamp(0.0, totalLength));
    double bestErrSq = double.infinity;
    int bestIdx = startIdx;

    for (int i = startIdx; i <= endIdx; i++) {
      final double dx = _points[i].dx - svgPos.dx;
      final double dy = _points[i].dy - svgPos.dy;
      final double errSq = dx * dx + dy * dy;
      if (errSq < bestErrSq) {
        bestErrSq = errSq;
        bestIdx = i;
      }
    }

    final double bestDist =
        (_points.length > 1 ? bestIdx * _sampleStep : 0.0).clamp(0.0, totalLength);
    return (distance: bestDist, error: math.sqrt(bestErrSq));
  }

  /// Extracts the smooth vector sub-path from `0` to [length].
  Path extractUpTo(double length) {
    final double clamped = length.clamp(0.0, totalLength);
    if (clamped <= 0) return Path();
    if (clamped >= totalLength - 0.5) return path;

    final Path result = Path();
    double remaining = clamped;
    for (final metric in path.computeMetrics()) {
      if (remaining <= 0) break;
      final double take = math.min(metric.length, remaining);
      result.addPath(metric.extractPath(0.0, take), Offset.zero);
      remaining -= take;
    }
    return result;
  }
}

/// A dot (نقطه) extracted from an SVG or composed into a word guide.
class GuideDot {
  final Offset center;
  final double radius;

  const GuideDot({required this.center, required this.radius});
}

/// One ordered phase inside a [GuideSegment] (either a single stroke or a set of dots).
sealed class GuideStep {
  const GuideStep();

  int get unitCount;
}

class GuideStrokeStep extends GuideStep {
  final GuideStroke stroke;

  const GuideStrokeStep(this.stroke);

  @override
  int get unitCount => 1;
}

class GuideDotsStep extends GuideStep {
  final List<GuideDot> dots;

  const GuideDotsStep(this.dots);

  @override
  int get unitCount => dots.length;
}

/// A connected handwriting segment (one letter or several joined letters).
///
/// Within a word segment, steps follow natural Persian handwriting order:
/// connected body stroke -> structural marks -> dots (نقطه) -> `ک`/`گ` sarkesh (سرکش).
class GuideSegment {
  final List<GuideStep> steps;

  const GuideSegment({required this.steps});

  bool get isEmpty => steps.isEmpty;

  int get unitCount => steps.fold(0, (sum, step) => sum + step.unitCount);
}

/// Complete ordered tracing guide for either a single `400x400` letter SVG
/// or a wider runtime-composed Persian word (`viewBoxWidth x 400`).
class LetterGuide {
  static const double viewBoxSize = 400.0;
  static const double baselineY = 270.0;

  final List<GuideSegment> segments;
  final double viewBoxWidth;
  final double viewBoxHeight;

  factory LetterGuide({
    required List<GuideStroke> strokes,
    required List<GuideDot> dots,
    double viewBoxWidth = viewBoxSize,
    double viewBoxHeight = viewBoxSize,
  }) {
    final List<GuideStep> steps = [
      for (final s in strokes) GuideStrokeStep(s),
      if (dots.isNotEmpty) GuideDotsStep(dots),
    ];
    return LetterGuide.fromSegments(
      segments: steps.isEmpty ? const [] : [GuideSegment(steps: steps)],
      viewBoxWidth: viewBoxWidth,
      viewBoxHeight: viewBoxHeight,
    );
  }

  const LetterGuide.fromSegments({
    required this.segments,
    this.viewBoxWidth = viewBoxSize,
    this.viewBoxHeight = viewBoxSize,
  });

  List<GuideStroke> get strokes => [
        for (final seg in segments)
          for (final step in seg.steps)
            if (step is GuideStrokeStep) step.stroke,
      ];

  List<GuideDot> get dots => [
        for (final seg in segments)
          for (final step in seg.steps)
            if (step is GuideDotsStep) ...step.dots,
      ];

  bool get isEmpty => segments.every((s) => s.isEmpty);

  /// Parses letter body strokes (`stroke="#CFD8DC"`) and dots (`fill="#CFD8DC"`)
  /// directly from an SVG asset string.
  static LetterGuide parseSvg(String svgContent) {
    final List<GuideStroke> strokes = [];
    final List<GuideDot> dots = [];

    double vbWidth = viewBoxSize;
    double vbHeight = viewBoxSize;
    final RegExp vbRegex = RegExp(r'viewBox\s*=\s*"([^"]*)"', caseSensitive: false);
    final String? vbRaw = vbRegex.firstMatch(svgContent)?.group(1);
    if (vbRaw != null) {
      final parts = RegExp(r'-?\d+(?:\.\d+)?')
          .allMatches(vbRaw)
          .map((m) => double.parse(m.group(0)!))
          .toList();
      if (parts.length == 4 && parts[2] > 0 && parts[3] > 0) {
        vbWidth = parts[2];
        vbHeight = parts[3];
      }
    }

    final RegExp tagRegex = RegExp(r'<(path|circle)\b([^>]*)/?>', caseSensitive: false);
    for (final match in tagRegex.allMatches(svgContent)) {
      final String tag = match.group(1)!.toLowerCase();
      final String attrs = match.group(2) ?? '';

      if (tag == 'path') {
        final String? strokeColor = _attr(attrs, 'stroke')?.toUpperCase();
        if (strokeColor == '#CFD8DC' || strokeColor == '#B0BEC5') {
          final String? d = _attr(attrs, 'd');
          if (d != null && d.trim().isNotEmpty) {
            final double sw = double.tryParse(_attr(attrs, 'stroke-width') ?? '') ?? 18.0;
            final Path path = parseSvgPathData(d);
            final GuideStroke guideStroke = GuideStroke.fromPath(
              path,
              strokeWidth: sw,
              kind: strokes.isEmpty ? GuideStrokeKind.body : GuideStrokeKind.mark,
            );
            if (guideStroke.totalLength > 0) {
              strokes.add(guideStroke);
            }
          }
        }
      } else if (tag == 'circle') {
        final String? fillColor = _attr(attrs, 'fill')?.toUpperCase();
        if (fillColor == '#CFD8DC' || fillColor == '#B0BEC5') {
          final double? cx = double.tryParse(_attr(attrs, 'cx') ?? '');
          final double? cy = double.tryParse(_attr(attrs, 'cy') ?? '');
          final double? r = double.tryParse(_attr(attrs, 'r') ?? '');
          if (cx != null && cy != null && r != null) {
            dots.add(GuideDot(center: Offset(cx, cy), radius: r));
          }
        }
      }
    }

    return LetterGuide(
      strokes: strokes,
      dots: dots,
      viewBoxWidth: vbWidth,
      viewBoxHeight: vbHeight,
    );
  }

  static String? _attr(String attrs, String name) {
    final RegExp re = RegExp(
      r'''\b''' + RegExp.escape(name) + r'''\s*=\s*"([^"]*)"''',
      caseSensitive: false,
    );
    return re.firstMatch(attrs)?.group(1);
  }

  static Path parseSvgPathData(String d) {
    final Path path = Path();
    final List<String> tokens = RegExp(r'[MLQCZmlqcz]|-?\d+(?:\.\d+)?')
        .allMatches(d)
        .map((m) => m.group(0)!)
        .toList();

    int i = 0;
    String? cmd;
    double cx = 0;
    double cy = 0;
    double startX = 0;
    double startY = 0;

    double nextNum() => double.parse(tokens[i++]);

    while (i < tokens.length) {
      final String t = tokens[i];
      if (RegExp(r'^[MLQCZmlqcz]$').hasMatch(t)) {
        cmd = t;
        i++;
      }
      if (cmd == null) break;

      switch (cmd) {
        case 'M':
          cx = nextNum();
          cy = nextNum();
          startX = cx;
          startY = cy;
          path.moveTo(cx, cy);
          cmd = 'L';
          break;
        case 'm':
          cx += nextNum();
          cy += nextNum();
          startX = cx;
          startY = cy;
          path.moveTo(cx, cy);
          cmd = 'l';
          break;
        case 'L':
          cx = nextNum();
          cy = nextNum();
          path.lineTo(cx, cy);
          break;
        case 'l':
          cx += nextNum();
          cy += nextNum();
          path.lineTo(cx, cy);
          break;
        case 'Q':
          final double x1 = nextNum();
          final double y1 = nextNum();
          cx = nextNum();
          cy = nextNum();
          path.quadraticBezierTo(x1, y1, cx, cy);
          break;
        case 'q':
          final double x1 = cx + nextNum();
          final double y1 = cy + nextNum();
          cx += nextNum();
          cy += nextNum();
          path.quadraticBezierTo(x1, y1, cx, cy);
          break;
        case 'C':
          final double x1 = nextNum();
          final double y1 = nextNum();
          final double x2 = nextNum();
          final double y2 = nextNum();
          cx = nextNum();
          cy = nextNum();
          path.cubicTo(x1, y1, x2, y2, cx, cy);
          break;
        case 'c':
          final double x1 = cx + nextNum();
          final double y1 = cy + nextNum();
          final double x2 = cx + nextNum();
          final double y2 = cy + nextNum();
          cx += nextNum();
          cy += nextNum();
          path.cubicTo(x1, y1, x2, y2, cx, cy);
          break;
        case 'Z':
        case 'z':
          path.close();
          cx = startX;
          cy = startY;
          cmd = null;
          break;
      }
    }

    return path;
  }
}

/// Forgiving direction-aware guided stroke tracker supporting single-letter
/// guides and multi-segment word guides.
///
/// Even when the learner's mouse or finger drifts away from the exact stroke,
/// moving in the right general direction within a generous corridor smoothly
/// fills the path along its calligraphic geometry.
class GuidedTracingController extends ChangeNotifier {
  LetterGuide? _guide;
  int _activeSegmentIndex = 0;
  int _activeStepIndex = 0;
  double _currentStrokeProgress = 0.0;
  final List<int> _filledDotOrder = [];
  double _toleranceScale = 1.0;

  bool _isTracking = false;
  bool _wrongDirection = false;
  Offset? _lastSvgPos;
  final List<Offset> _liveTrail = [];
  bool _notifiedCompletion = false;

  VoidCallback? onCompleted;

  LetterGuide? get guide => _guide;
  int get activeSegmentIndex => _activeSegmentIndex;
  int get activeStepIndex => _activeStepIndex;
  double get currentStrokeProgress => _currentStrokeProgress;
  Set<int> get activeStepFilledDotIndices => _filledDotOrder.toSet();
  List<Offset> get liveTrail => List.unmodifiable(_liveTrail);
  bool get isWrongDirection => _wrongDirection;

  GuideStep? get activeStep {
    final g = _guide;
    if (g == null || _activeSegmentIndex >= g.segments.length) return null;
    final seg = g.segments[_activeSegmentIndex];
    if (_activeStepIndex >= seg.steps.length) return null;
    return seg.steps[_activeStepIndex];
  }

  GuideStroke? get activeStroke {
    final step = activeStep;
    return step is GuideStrokeStep ? step.stroke : null;
  }

  List<GuideDot> get activeDots {
    final step = activeStep;
    return step is GuideDotsStep ? step.dots : const [];
  }

  bool get inDotsPhase => activeStep is GuideDotsStep;

  bool get isCompleted {
    final g = _guide;
    if (g == null || g.isEmpty) return false;
    return _activeSegmentIndex >= g.segments.length;
  }

  /// Total number of completed stroke steps across the guide.
  int get activeStrokeIndex {
    final g = _guide;
    if (g == null) return 0;
    int count = 0;
    for (int si = 0; si < g.segments.length; si++) {
      final seg = g.segments[si];
      for (int sti = 0; sti < seg.steps.length; sti++) {
        final bool done =
            si < _activeSegmentIndex || (si == _activeSegmentIndex && sti < _activeStepIndex);
        if (done && seg.steps[sti] is GuideStrokeStep) {
          count++;
        }
      }
    }
    return count;
  }

  /// Global dot indices filled so far across completed steps and the active dots step.
  Set<int> get filledDotIndices {
    final g = _guide;
    if (g == null) return const {};
    final Set<int> result = {};
    int globalIdx = 0;
    for (int si = 0; si < g.segments.length; si++) {
      final seg = g.segments[si];
      for (int sti = 0; sti < seg.steps.length; sti++) {
        final step = seg.steps[sti];
        if (step is! GuideDotsStep) continue;
        final bool done =
            si < _activeSegmentIndex || (si == _activeSegmentIndex && sti < _activeStepIndex);
        final bool isActive = si == _activeSegmentIndex && sti == _activeStepIndex;
        for (int di = 0; di < step.dots.length; di++) {
          if (done || (isActive && _filledDotOrder.contains(di))) {
            result.add(globalIdx);
          }
          globalIdx++;
        }
      }
    }
    return result;
  }

  bool get hasProgress =>
      _activeSegmentIndex > 0 ||
      _activeStepIndex > 0 ||
      _currentStrokeProgress > 0.0 ||
      _filledDotOrder.isNotEmpty;

  /// Overall completion fraction in `[0.0, 1.0]`.
  double get progressFraction {
    final g = _guide;
    if (g == null || g.isEmpty) return 0.0;
    int totalUnits = 0;
    double doneUnits = 0.0;

    for (int si = 0; si < g.segments.length; si++) {
      final seg = g.segments[si];
      for (int sti = 0; sti < seg.steps.length; sti++) {
        final step = seg.steps[sti];
        final int units = step.unitCount;
        totalUnits += units;

        if (si < _activeSegmentIndex || (si == _activeSegmentIndex && sti < _activeStepIndex)) {
          doneUnits += units;
        } else if (si == _activeSegmentIndex && sti == _activeStepIndex) {
          if (step is GuideStrokeStep) {
            final double len = step.stroke.totalLength;
            if (len > 0) {
              doneUnits += (_currentStrokeProgress / len).clamp(0.0, 1.0);
            }
          } else if (step is GuideDotsStep) {
            doneUnits += _filledDotOrder.length.toDouble();
          }
        }
      }
    }
    if (totalUnits == 0) return 0.0;
    return (doneUnits / totalUnits).clamp(0.0, 1.0);
  }

  /// Returns the current target frontier point in SVG coordinates, if on a stroke step.
  Offset? get activeFrontierPoint {
    final stroke = activeStroke;
    if (stroke == null) return null;
    return stroke.pointAt(_currentStrokeProgress);
  }

  /// Returns the unit forward tangent at the current frontier point, if on a stroke step.
  Offset? get activeFrontierTangent {
    final stroke = activeStroke;
    if (stroke == null) return null;
    return stroke.tangentAt(_currentStrokeProgress, window: 14.0);
  }

  /// Adjusts hit/corridor tolerance when wide words scale down on compact screens.
  void setToleranceScale(double scale) {
    _toleranceScale = scale.clamp(1.0, 2.4);
  }

  void setGuide(LetterGuide? newGuide, {bool notify = true}) {
    _guide = newGuide;
    _resetInternal(notify: notify);
  }

  void clear({bool notify = true}) {
    _resetInternal(notify: notify);
  }

  void _resetInternal({required bool notify}) {
    _activeSegmentIndex = 0;
    _activeStepIndex = 0;
    _currentStrokeProgress = 0.0;
    _filledDotOrder.clear();
    _isTracking = false;
    _wrongDirection = false;
    _lastSvgPos = null;
    _liveTrail.clear();
    _notifiedCompletion = false;
    _skipEmptySegments();
    if (notify) notifyListeners();
  }

  void _skipEmptySegments() {
    final g = _guide;
    if (g == null) return;
    while (_activeSegmentIndex < g.segments.length &&
        _activeStepIndex >= g.segments[_activeSegmentIndex].steps.length) {
      _activeSegmentIndex++;
      _activeStepIndex = 0;
    }
  }

  void undo() {
    final g = _guide;
    if (g == null || !hasProgress) return;
    _notifiedCompletion = false;
    _isTracking = false;
    _wrongDirection = false;
    _liveTrail.clear();

    if (_filledDotOrder.isNotEmpty) {
      _filledDotOrder.removeLast();
      notifyListeners();
      return;
    }

    if (activeStep is GuideStrokeStep && _currentStrokeProgress > 0.0) {
      _currentStrokeProgress = 0.0;
      notifyListeners();
      return;
    }

    // Step backward to the previous non-empty step across segments.
    int segIdx = _activeSegmentIndex;
    int stepIdx = _activeStepIndex - 1;
    while (segIdx >= 0) {
      if (segIdx >= g.segments.length) {
        segIdx = g.segments.length - 1;
        stepIdx = segIdx >= 0 ? g.segments[segIdx].steps.length - 1 : -1;
        continue;
      }
      if (stepIdx >= 0) {
        _activeSegmentIndex = segIdx;
        _activeStepIndex = stepIdx;
        _currentStrokeProgress = 0.0;
        _filledDotOrder.clear();
        final prevStep = g.segments[segIdx].steps[stepIdx];
        if (prevStep is GuideDotsStep && prevStep.dots.length > 1) {
          for (int i = 0; i < prevStep.dots.length - 1; i++) {
            _filledDotOrder.add(i);
          }
        }
        notifyListeners();
        return;
      }
      segIdx--;
      stepIdx = segIdx >= 0 ? g.segments[segIdx].steps.length - 1 : -1;
    }
    notifyListeners();
  }

  void handlePointerDown(Offset svgPos) {
    final g = _guide;
    if (g == null || isCompleted) return;

    _lastSvgPos = svgPos;
    _wrongDirection = false;
    _liveTrail
      ..clear()
      ..add(svgPos);

    final step = activeStep;
    if (step is GuideDotsStep) {
      _tryFillNearbyDots(svgPos, step.dots, tolerance: 52.0 * _toleranceScale);
      notifyListeners();
      return;
    }

    if (step is! GuideStrokeStep) return;
    final GuideStroke stroke = step.stroke;
    final double searchMax = math.min(stroke.totalLength, _currentStrokeProgress + 48.0);
    final nearest = stroke.closestSampleInRange(svgPos, _currentStrokeProgress, searchMax);

    // Generous lock-on radius so shaky mouse clicks still engage smoothly.
    if (nearest.error <= 72.0 * _toleranceScale) {
      _isTracking = true;
      if (nearest.distance > _currentStrokeProgress &&
          nearest.distance - _currentStrokeProgress <= 28.0) {
        _currentStrokeProgress = nearest.distance;
      }
    }
    notifyListeners();
  }

  void handlePointerMove(Offset svgPos) {
    final g = _guide;
    if (g == null || isCompleted) return;

    final Offset prev = _lastSvgPos ?? svgPos;
    final Offset delta = svgPos - prev;
    final double stepDist = delta.distance;

    // Ignore micro-jitter so direction vectors remain clean and stable.
    if (stepDist < 2.2) return;

    _lastSvgPos = svgPos;
    _liveTrail.add(svgPos);
    if (_liveTrail.length > 40) {
      _liveTrail.removeAt(0);
    }

    final step = activeStep;
    if (step is GuideDotsStep) {
      _tryFillNearbyDots(svgPos, step.dots, tolerance: 46.0 * _toleranceScale);
      notifyListeners();
      return;
    }

    if (step is! GuideStrokeStep) return;
    final GuideStroke stroke = step.stroke;
    final double len = stroke.totalLength;
    final Offset moveDir = delta / stepDist;

    // Search a local window around the current frontier so loops cannot be skipped.
    final double winMin = math.max(0.0, _currentStrokeProgress - 24.0);
    final double winMax = math.min(len, _currentStrokeProgress + 68.0);
    final nearest = stroke.closestSampleInRange(svgPos, winMin, winMax);

    final double corridorLimit = (_isTracking ? 110.0 : 86.0) * _toleranceScale;
    if (nearest.error > corridorLimit) {
      _wrongDirection = false;
      notifyListeners();
      return;
    }

    // Compare user movement direction against both immediate and slightly-ahead tangents
    // so sharp bends and stem reversals (e.g. ل, ح, ک, ع) transition effortlessly.
    final Offset tNow = stroke.tangentAt(_currentStrokeProgress, window: 12.0);
    final double aheadDist = math.min(len, _currentStrokeProgress + 18.0);
    final Offset tAhead = stroke.tangentAt(aheadDist, window: 14.0);

    final double dotNow = moveDir.dx * tNow.dx + moveDir.dy * tNow.dy;
    final double dotAhead = moveDir.dx * tAhead.dx + moveDir.dy * tAhead.dy;

    final bool alignedNow = dotNow >= 0.22; // ~77 deg forgiving cone
    final bool alignedCorner =
        aheadDist > _currentStrokeProgress + 4.0 && dotAhead >= 0.45 && dotNow < 0.22;

    if (alignedNow || alignedCorner) {
      _isTracking = true;
      _wrongDirection = false;

      final double bestCos = math.max(dotNow, dotAhead).clamp(0.35, 1.0);
      double candidate = _currentStrokeProgress + stepDist * bestCos * 1.12;

      if (alignedCorner) {
        candidate = math.max(candidate, aheadDist);
      }

      // If pointer is also close to a forward sample, pull smoothly toward it
      // only if the chord also aligns with the movement direction.
      final double fwdMax = math.min(len, _currentStrokeProgress + stepDist * 2.0 + 26.0);
      final fwdNearest = stroke.closestSampleInRange(svgPos, _currentStrokeProgress, fwdMax);
      if (fwdNearest.distance > _currentStrokeProgress &&
          fwdNearest.error <= 52.0 * _toleranceScale) {
        final Offset chord =
            stroke.pointAt(fwdNearest.distance) - stroke.pointAt(_currentStrokeProgress);
        final double chordLen = chord.distance;
        if (chordLen > 1e-3) {
          final double chordAlign =
              (chord.dx * moveDir.dx + chord.dy * moveDir.dy) / chordLen;
          if (chordAlign >= 0.30) {
            candidate = math.max(candidate, fwdNearest.distance);
          }
        }
      }

      // Clamp per-event jump for smooth ink-filling feel.
      final double maxStep = math.max(stepDist * 1.85, 24.0);
      _currentStrokeProgress =
          math.min(len, math.min(candidate, _currentStrokeProgress + maxStep));

      // Auto-snap completion once the learner reaches the final portion of the stroke.
      final double snapThreshold = math.max(len * 0.90, len - 16.0);
      if (_currentStrokeProgress >= snapThreshold || (len - _currentStrokeProgress) <= 16.0) {
        _currentStrokeProgress = len;
        _advanceStep();
      }
    } else if (dotNow <= -0.35 && dotAhead <= -0.20) {
      _wrongDirection = true;
    }

    notifyListeners();
  }

  void handlePointerUp() {
    _isTracking = false;
    _wrongDirection = false;
    _lastSvgPos = null;
    _liveTrail.clear();
    notifyListeners();
  }

  void _advanceStep() {
    _activeStepIndex += 1;
    _currentStrokeProgress = 0.0;
    _filledDotOrder.clear();
    _isTracking = false;
    _wrongDirection = false;
    _liveTrail.clear();
    _skipEmptySegments();
    _checkCompletion();
  }

  void _tryFillNearbyDots(
    Offset svgPos,
    List<GuideDot> dots, {
    required double tolerance,
  }) {
    bool changed = false;
    for (int i = 0; i < dots.length; i++) {
      if (_filledDotOrder.contains(i)) continue;
      final GuideDot dot = dots[i];
      if ((svgPos - dot.center).distance <= math.max(dot.radius + 36.0 * _toleranceScale, tolerance)) {
        _filledDotOrder.add(i);
        changed = true;
      }
    }
    if (changed && _filledDotOrder.length >= dots.length) {
      _advanceStep();
    }
  }

  void _checkCompletion() {
    if (isCompleted && !_notifiedCompletion) {
      _notifiedCompletion = true;
      onCompleted?.call();
    }
  }
}
