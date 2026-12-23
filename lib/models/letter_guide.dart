import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// A single ordered stroke extracted from a letter SVG (`viewBox="0 0 400 400"`).
class GuideStroke {
  final Path path;
  final double strokeWidth;
  final double totalLength;
  final List<Offset> _points;
  final List<Offset> _tangents;
  final double _sampleStep;

  GuideStroke._({
    required this.path,
    required this.strokeWidth,
    required this.totalLength,
    required List<Offset> points,
    required List<Offset> tangents,
    required double sampleStep,
  })  : _points = points,
        _tangents = tangents,
        _sampleStep = sampleStep;

  factory GuideStroke.fromPath(Path path, {double strokeWidth = 18.0}) {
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

/// A dot (نقطه) extracted from a letter SVG.
class GuideDot {
  final Offset center;
  final double radius;

  const GuideDot({required this.center, required this.radius});
}

/// Complete ordered tracing guide parsed from a `400x400` letter SVG.
class LetterGuide {
  static const double viewBoxSize = 400.0;

  final List<GuideStroke> strokes;
  final List<GuideDot> dots;

  const LetterGuide({required this.strokes, required this.dots});

  bool get isEmpty => strokes.isEmpty && dots.isEmpty;

  /// Parses letter body strokes (`stroke="#CFD8DC"`) and dots (`fill="#CFD8DC"`)
  /// directly from an SVG asset string.
  static LetterGuide parseSvg(String svgContent) {
    final List<GuideStroke> strokes = [];
    final List<GuideDot> dots = [];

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
            final Path path = _parseSvgPathData(d);
            final GuideStroke guideStroke = GuideStroke.fromPath(path, strokeWidth: sw);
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

    return LetterGuide(strokes: strokes, dots: dots);
  }

  static String? _attr(String attrs, String name) {
    final RegExp re = RegExp(
      r'''\b''' + RegExp.escape(name) + r'''\s*=\s*"([^"]*)"''',
      caseSensitive: false,
    );
    return re.firstMatch(attrs)?.group(1);
  }

  static Path _parseSvgPathData(String d) {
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

/// Forgiving direction-aware guided stroke tracker.
///
/// Even when the learner's mouse or finger drifts away from the exact stroke,
/// moving in the right general direction within a generous corridor smoothly
/// fills the letter along its calligraphic path.
class GuidedTracingController extends ChangeNotifier {
  LetterGuide? _guide;
  int _activeStrokeIndex = 0;
  double _currentStrokeProgress = 0.0;
  final List<int> _filledDotOrder = [];

  bool _isTracking = false;
  bool _wrongDirection = false;
  Offset? _lastSvgPos;
  final List<Offset> _liveTrail = [];
  bool _notifiedCompletion = false;

  VoidCallback? onCompleted;

  LetterGuide? get guide => _guide;
  int get activeStrokeIndex => _activeStrokeIndex;
  double get currentStrokeProgress => _currentStrokeProgress;
  Set<int> get filledDotIndices => _filledDotOrder.toSet();
  List<Offset> get liveTrail => List.unmodifiable(_liveTrail);
  bool get isWrongDirection => _wrongDirection;

  bool get inDotsPhase =>
      _guide != null && _activeStrokeIndex >= _guide!.strokes.length && _guide!.dots.isNotEmpty;

  bool get isCompleted {
    final g = _guide;
    if (g == null || g.isEmpty) return false;
    return _activeStrokeIndex >= g.strokes.length && _filledDotOrder.length >= g.dots.length;
  }

  bool get hasProgress =>
      _activeStrokeIndex > 0 || _currentStrokeProgress > 0.0 || _filledDotOrder.isNotEmpty;

  /// Overall completion fraction in `[0.0, 1.0]`.
  double get progressFraction {
    final g = _guide;
    if (g == null || g.isEmpty) return 0.0;
    final int totalSteps = g.strokes.length + g.dots.length;
    if (totalSteps == 0) return 0.0;
    double done = _activeStrokeIndex.toDouble() + _filledDotOrder.length.toDouble();
    if (_activeStrokeIndex < g.strokes.length) {
      final double len = g.strokes[_activeStrokeIndex].totalLength;
      if (len > 0) {
        done += (_currentStrokeProgress / len).clamp(0.0, 1.0);
      }
    }
    return (done / totalSteps).clamp(0.0, 1.0);
  }

  /// Returns the current target frontier point in SVG coordinates, if still active.
  Offset? get activeFrontierPoint {
    final g = _guide;
    if (g == null || _activeStrokeIndex >= g.strokes.length) return null;
    return g.strokes[_activeStrokeIndex].pointAt(_currentStrokeProgress);
  }

  void setGuide(LetterGuide? newGuide) {
    _guide = newGuide;
    _resetInternal(notify: true);
  }

  void clear({bool notify = true}) {
    _resetInternal(notify: notify);
  }

  void _resetInternal({required bool notify}) {
    _activeStrokeIndex = 0;
    _currentStrokeProgress = 0.0;
    _filledDotOrder.clear();
    _isTracking = false;
    _wrongDirection = false;
    _lastSvgPos = null;
    _liveTrail.clear();
    _notifiedCompletion = false;
    if (notify) notifyListeners();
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
    } else if (_activeStrokeIndex < g.strokes.length && _currentStrokeProgress > 0.0) {
      _currentStrokeProgress = 0.0;
    } else if (_activeStrokeIndex > 0) {
      _activeStrokeIndex -= 1;
      _currentStrokeProgress = 0.0;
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

    if (_activeStrokeIndex >= g.strokes.length) {
      _tryFillNearbyDots(svgPos, tolerance: 52.0);
      notifyListeners();
      return;
    }

    final GuideStroke stroke = g.strokes[_activeStrokeIndex];
    final double searchMax = math.min(stroke.totalLength, _currentStrokeProgress + 48.0);
    final nearest = stroke.closestSampleInRange(svgPos, _currentStrokeProgress, searchMax);

    // Generous lock-on radius so shaky mouse clicks still engage smoothly.
    if (nearest.error <= 72.0) {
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

    // Dots phase: swiping near any unfilled dot fills it smoothly.
    if (_activeStrokeIndex >= g.strokes.length) {
      _tryFillNearbyDots(svgPos, tolerance: 46.0);
      notifyListeners();
      return;
    }

    final GuideStroke stroke = g.strokes[_activeStrokeIndex];
    final double len = stroke.totalLength;
    final Offset moveDir = delta / stepDist;

    // Search a local window around the current frontier so loops cannot be skipped.
    final double winMin = math.max(0.0, _currentStrokeProgress - 24.0);
    final double winMax = math.min(len, _currentStrokeProgress + 68.0);
    final nearest = stroke.closestSampleInRange(svgPos, winMin, winMax);

    final double corridorLimit = _isTracking ? 110.0 : 86.0;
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
      if (fwdNearest.distance > _currentStrokeProgress && fwdNearest.error <= 52.0) {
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

      // Auto-snap completion once the learner reaches the final ~10% of the stroke.
      if (_currentStrokeProgress >= len * 0.90 || (len - _currentStrokeProgress) <= 16.0) {
        _currentStrokeProgress = len;
        _advanceStroke();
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

  void _advanceStroke() {
    _activeStrokeIndex += 1;
    _currentStrokeProgress = 0.0;
    _isTracking = false;
    _wrongDirection = false;
    _liveTrail.clear();
    _checkCompletion();
  }

  void _tryFillNearbyDots(Offset svgPos, {required double tolerance}) {
    final g = _guide;
    if (g == null) return;
    bool changed = false;
    for (int i = 0; i < g.dots.length; i++) {
      if (_filledDotOrder.contains(i)) continue;
      final GuideDot dot = g.dots[i];
      if ((svgPos - dot.center).distance <= math.max(dot.radius + 36.0, tolerance)) {
        _filledDotOrder.add(i);
        changed = true;
      }
    }
    if (changed) {
      _checkCompletion();
    }
  }

  void _checkCompletion() {
    if (isCompleted && !_notifiedCompletion) {
      _notifiedCompletion = true;
      onCompleted?.call();
    }
  }
}
