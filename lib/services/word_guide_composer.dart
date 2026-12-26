import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';

import '../models/letter_guide.dart';
import 'persian_shaper.dart';

typedef SvgAssetLoader = Future<String> Function(String assetPath);

class _PathCmd {
  final String op; // 'M', 'L', 'Q', 'C', 'Z'
  final List<double> pts;

  const _PathCmd(this.op, this.pts);

  _PathCmd copy() => _PathCmd(op, List<double>.of(pts));
}

class _RawStroke {
  final List<_PathCmd> cmds;
  final double strokeWidth;

  const _RawStroke({required this.cmds, required this.strokeWidth});
}

class _RawSvgSpec {
  final List<_RawStroke> strokes;
  final List<GuideDot> dots;

  const _RawSvgSpec({required this.strokes, required this.dots});
}

class _StagedStroke {
  final List<_PathCmd> cmds;
  final double strokeWidth;
  final GuideStrokeKind kind;

  const _StagedStroke({
    required this.cmds,
    required this.strokeWidth,
    required this.kind,
  });
}

class _StagedSegment {
  final List<_StagedStroke> preDotStrokes;
  final List<GuideDot> dots;
  final List<_StagedStroke> sarkeshStrokes;

  const _StagedSegment({
    required this.preDotStrokes,
    required this.dots,
    required this.sarkeshStrokes,
  });
}

/// Composes any Persian word into a runtime [LetterGuide] directly from
/// the 115 handcrafted letter SVGs in `assets/letters/`.
///
/// Features:
/// - Body-aware baseline connector trimming so looped letters (e.g. `ـمـ`, `ـطـ`, `ـجـ`)
///   preserve full clearance while joining cleanly on `y = 270`.
/// - Continuous merged primary body stroke per connected segment.
/// - Authentic Persian handwriting order within each segment:
///   body stroke (+ structural marks) -> dots (نقطه) -> `ک`/`گ` sarkesh (سرکش).
class WordGuideComposer {
  static const double _minConnectorTail = 24.0;
  static const double _sidePadding = 56.0;
  static const String _alefMaddaAsset = 'assets/letters/alef_initial.svg';

  final SvgAssetLoader _loader;
  final Map<String, _RawSvgSpec> _cache = {};

  WordGuideComposer({SvgAssetLoader? loader}) : _loader = loader ?? rootBundle.loadString;

  Future<_RawSvgSpec> _loadSpec(String assetPath) async {
    final cached = _cache[assetPath];
    if (cached != null) return cached;
    final String svgContent = await _loader(assetPath);
    final _RawSvgSpec parsed = _parseRawSvg(svgContent);
    _cache[assetPath] = parsed;
    return parsed;
  }

  /// Composes a Persian word (vocalized or plain) into a rectangular [LetterGuide].
  Future<LetterGuide> composeWord(String persianText) async {
    final List<ShapedSegment> shaped = PersianShaper.shape(persianText);
    return composeSegments(shaped);
  }

  /// Composes pre-shaped [segments] into a rectangular [LetterGuide].
  Future<LetterGuide> composeSegments(List<ShapedSegment> segments) async {
    if (segments.isEmpty) {
      return const LetterGuide.fromSegments(segments: []);
    }

    double cursorLeftX = 0.0;
    bool isFirstLetter = true;
    double pendingGap = PersianShaper.defaultSegmentGap;
    final List<_StagedSegment> stagedSegments = [];

    for (final seg in segments) {
      final List<_PathCmd> mergedPrimary = [];
      final List<_StagedStroke> preDotSecondary = [];
      final List<_StagedStroke> sarkeshStrokes = [];
      final List<GuideDot> segDots = [];
      double? prevJoinLeftX;
      double primaryStrokeWidth = 18.0;

      for (int li = 0; li < seg.letters.length; li++) {
        final ShapedLetter item = seg.letters[li];
        final _RawSvgSpec spec = await _loadSpec(item.svgAssetPath);
        if (spec.strokes.isEmpty) continue;

        final _RawStroke primarySpec = spec.strokes.first;
        primaryStrokeWidth = primarySpec.strokeWidth;
        final List<_PathCmd> trimmed = _trimFlatConnectors(
          primarySpec.cmds,
          connectsRight: item.connectsRight,
          connectsLeft: item.connectsLeft,
        );

        final ({double minX, double maxX}) primaryBounds = _xBounds(trimmed);
        double outerMinX = primaryBounds.minX - primarySpec.strokeWidth / 2;
        double outerMaxX = primaryBounds.maxX + primarySpec.strokeWidth / 2;

        for (int si = 1; si < spec.strokes.length; si++) {
          final s = spec.strokes[si];
          final b = _xBounds(s.cmds);
          outerMinX = math.min(outerMinX, b.minX - s.strokeWidth / 2);
          outerMaxX = math.max(outerMaxX, b.maxX + s.strokeWidth / 2);
        }
        for (final dot in spec.dots) {
          outerMinX = math.min(outerMinX, dot.center.dx - dot.radius);
          outerMaxX = math.max(outerMaxX, dot.center.dx + dot.radius);
        }

        final double dx;
        if (li == 0 || prevJoinLeftX == null) {
          if (isFirstLetter) {
            dx = -outerMaxX;
            isFirstLetter = false;
          } else {
            dx = (cursorLeftX - pendingGap) - outerMaxX;
          }
        } else {
          // Align this letter's right baseline connector directly onto previous letter's left end.
          final double rightConnX = trimmed.first.pts[0];
          dx = prevJoinLeftX - rightConnX;
        }

        final List<_PathCmd> shiftedPrimary = _shiftCmds(trimmed, dx);
        if (mergedPrimary.isEmpty) {
          mergedPrimary.addAll(shiftedPrimary);
        } else {
          // Continue the path seamlessly without lifting the pen.
          mergedPrimary.addAll(shiftedPrimary.skip(1));
        }

        final _PathCmd lastCmd = shiftedPrimary.last;
        if (lastCmd.pts.length >= 2) {
          prevJoinLeftX = lastCmd.pts[lastCmd.pts.length - 2];
        }
        cursorLeftX = math.min(cursorLeftX, outerMinX + dx);

        // Secondary strokes: `ک`/`گ` sarkesh comes AFTER dots; structural marks before dots.
        for (int si = 1; si < spec.strokes.length; si++) {
          final s = spec.strokes[si];
          final shifted = _shiftCmds(s.cmds, dx);
          if (item.isKafOrGaf) {
            sarkeshStrokes.add(
              _StagedStroke(
                cmds: shifted,
                strokeWidth: s.strokeWidth,
                kind: GuideStrokeKind.sarkesh,
              ),
            );
          } else {
            preDotSecondary.add(
              _StagedStroke(
                cmds: shifted,
                strokeWidth: s.strokeWidth,
                kind: GuideStrokeKind.mark,
              ),
            );
          }
        }

        if (item.attachFinalMadda) {
          final maddaSpec = await _loadSpec(_alefMaddaAsset);
          if (maddaSpec.strokes.length > 1) {
            final hat = maddaSpec.strokes[1];
            // Center madda hat above alef_final's vertical stem (x=198 vs x=200) and raise slightly.
            preDotSecondary.add(
              _StagedStroke(
                cmds: _shiftCmds(hat.cmds, dx - 2.0, dy: -26.0),
                strokeWidth: hat.strokeWidth,
                kind: GuideStrokeKind.mark,
              ),
            );
          }
        }

        for (final dot in spec.dots) {
          segDots.add(
            GuideDot(
              center: Offset(dot.center.dx + dx, dot.center.dy),
              radius: dot.radius,
            ),
          );
        }
      }

      pendingGap = seg.gapAfter;

      if (mergedPrimary.isNotEmpty) {
        stagedSegments.add(
          _StagedSegment(
            preDotStrokes: [
              _StagedStroke(
                cmds: mergedPrimary,
                strokeWidth: primaryStrokeWidth,
                kind: GuideStrokeKind.body,
              ),
              ...preDotSecondary,
            ],
            dots: segDots,
            sarkeshStrokes: sarkeshStrokes,
          ),
        );
      }
    }

    if (stagedSegments.isEmpty) {
      return const LetterGuide.fromSegments(segments: []);
    }

    // Measure global horizontal bounds to compute a balanced rectangular viewBox.
    double globalMinX = double.infinity;
    double globalMaxX = double.negativeInfinity;

    for (final seg in stagedSegments) {
      for (final s in [...seg.preDotStrokes, ...seg.sarkeshStrokes]) {
        final b = _xBounds(s.cmds);
        globalMinX = math.min(globalMinX, b.minX - s.strokeWidth / 2);
        globalMaxX = math.max(globalMaxX, b.maxX + s.strokeWidth / 2);
      }
      for (final dot in seg.dots) {
        globalMinX = math.min(globalMinX, dot.center.dx - dot.radius);
        globalMaxX = math.max(globalMaxX, dot.center.dx + dot.radius);
      }
    }

    final double contentWidth = math.max(80.0, globalMaxX - globalMinX);
    final double viewBoxWidth = math.max(
      LetterGuide.viewBoxSize,
      (contentWidth + _sidePadding * 2).ceilToDouble(),
    );
    final double shiftX = (viewBoxWidth - contentWidth) / 2 - globalMinX;

    final List<GuideSegment> finalSegments = [];
    for (final seg in stagedSegments) {
      final List<GuideStep> steps = [];

      for (final s in seg.preDotStrokes) {
        final Path path = _cmdsToPath(_shiftCmds(s.cmds, shiftX));
        final GuideStroke stroke = GuideStroke.fromPath(
          path,
          strokeWidth: s.strokeWidth,
          kind: s.kind,
        );
        if (stroke.totalLength > 0) {
          steps.add(GuideStrokeStep(stroke));
        }
      }

      if (seg.dots.isNotEmpty) {
        steps.add(
          GuideDotsStep([
            for (final dot in seg.dots)
              GuideDot(
                center: Offset(dot.center.dx + shiftX, dot.center.dy),
                radius: dot.radius,
              ),
          ]),
        );
      }

      for (final s in seg.sarkeshStrokes) {
        final Path path = _cmdsToPath(_shiftCmds(s.cmds, shiftX));
        final GuideStroke stroke = GuideStroke.fromPath(
          path,
          strokeWidth: s.strokeWidth,
          kind: s.kind,
        );
        if (stroke.totalLength > 0) {
          steps.add(GuideStrokeStep(stroke));
        }
      }

      if (steps.isNotEmpty) {
        finalSegments.add(GuideSegment(steps: steps));
      }
    }

    return LetterGuide.fromSegments(
      segments: finalSegments,
      viewBoxWidth: viewBoxWidth,
      viewBoxHeight: LetterGuide.viewBoxSize,
    );
  }

  static _RawSvgSpec _parseRawSvg(String svgContent) {
    final List<_RawStroke> strokes = [];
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
            final cmds = _parsePathCommands(d);
            if (cmds.isNotEmpty) {
              strokes.add(_RawStroke(cmds: cmds, strokeWidth: sw));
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

    return _RawSvgSpec(strokes: strokes, dots: dots);
  }

  static String? _attr(String attrs, String name) {
    final RegExp re = RegExp(
      r'''\b''' + RegExp.escape(name) + r'''\s*=\s*"([^"]*)"''',
      caseSensitive: false,
    );
    return re.firstMatch(attrs)?.group(1);
  }

  static List<_PathCmd> _parsePathCommands(String d) {
    final List<String> tokens = RegExp(r'[MLQCZmlqcz]|-?\d+(?:\.\d+)?')
        .allMatches(d)
        .map((m) => m.group(0)!)
        .toList();

    final List<_PathCmd> cmds = [];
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
          cmds.add(_PathCmd('M', [cx, cy]));
          cmd = 'L';
          break;
        case 'm':
          cx += nextNum();
          cy += nextNum();
          startX = cx;
          startY = cy;
          cmds.add(_PathCmd('M', [cx, cy]));
          cmd = 'l';
          break;
        case 'L':
          cx = nextNum();
          cy = nextNum();
          cmds.add(_PathCmd('L', [cx, cy]));
          break;
        case 'l':
          cx += nextNum();
          cy += nextNum();
          cmds.add(_PathCmd('L', [cx, cy]));
          break;
        case 'Q':
          final x1 = nextNum();
          final y1 = nextNum();
          cx = nextNum();
          cy = nextNum();
          cmds.add(_PathCmd('Q', [x1, y1, cx, cy]));
          break;
        case 'q':
          final x1 = cx + nextNum();
          final y1 = cy + nextNum();
          cx += nextNum();
          cy += nextNum();
          cmds.add(_PathCmd('Q', [x1, y1, cx, cy]));
          break;
        case 'C':
          final x1 = nextNum();
          final y1 = nextNum();
          final x2 = nextNum();
          final y2 = nextNum();
          cx = nextNum();
          cy = nextNum();
          cmds.add(_PathCmd('C', [x1, y1, x2, y2, cx, cy]));
          break;
        case 'c':
          final x1 = cx + nextNum();
          final y1 = cy + nextNum();
          final x2 = cx + nextNum();
          final y2 = cy + nextNum();
          cx += nextNum();
          cy += nextNum();
          cmds.add(_PathCmd('C', [x1, y1, x2, y2, cx, cy]));
          break;
        case 'Z':
        case 'z':
          cmds.add(const _PathCmd('Z', []));
          cx = startX;
          cy = startY;
          cmd = null;
          break;
      }
    }

    return cmds;
  }

  /// Trims excess flat horizontal baseline tails on joining edges while keeping
  /// at least [_minConnectorTail] px clearance outside the non-baseline letter body.
  static List<_PathCmd> _trimFlatConnectors(
    List<_PathCmd> cmds, {
    required bool connectsRight,
    required bool connectsLeft,
  }) {
    final List<_PathCmd> out = [for (final c in cmds) c.copy()];
    if (out.length < 2) return out;

    double bodyMinX = double.infinity;
    double bodyMaxX = double.negativeInfinity;
    for (final c in out) {
      for (int i = 0; i + 1 < c.pts.length; i += 2) {
        final double x = c.pts[i];
        final double y = c.pts[i + 1];
        if ((y - LetterGuide.baselineY).abs() > 2.0) {
          bodyMinX = math.min(bodyMinX, x);
          bodyMaxX = math.max(bodyMaxX, x);
        }
      }
    }

    if (connectsRight && out[0].op == 'M' && out[1].op == 'L') {
      final double x0 = out[0].pts[0];
      final double y0 = out[0].pts[1];
      final double x1 = out[1].pts[0];
      final double y1 = out[1].pts[1];
      if ((y0 - LetterGuide.baselineY).abs() <= 2.0 &&
          (y1 - LetterGuide.baselineY).abs() <= 2.0 &&
          x0 > x1) {
        final double anchor = bodyMaxX.isFinite ? math.max(x1, bodyMaxX) : x1;
        out[0].pts[0] = math.min(x0, anchor + _minConnectorTail);
      }
    }

    if (connectsLeft && out.last.op == 'L' && out[out.length - 2].pts.length >= 2) {
      final _PathCmd last = out.last;
      final _PathCmd prev = out[out.length - 2];
      final double prevX = prev.pts[prev.pts.length - 2];
      final double prevY = prev.pts[prev.pts.length - 1];
      final double xEnd = last.pts[0];
      final double yEnd = last.pts[1];
      if ((yEnd - LetterGuide.baselineY).abs() <= 2.0 &&
          (prevY - LetterGuide.baselineY).abs() <= 2.0 &&
          xEnd < prevX) {
        final double anchor = bodyMinX.isFinite ? math.min(prevX, bodyMinX) : prevX;
        last.pts[0] = math.max(xEnd, anchor - _minConnectorTail);
      }
    }

    return out;
  }

  static List<_PathCmd> _shiftCmds(List<_PathCmd> cmds, double dx, {double dy = 0.0}) {
    return [
      for (final c in cmds)
        _PathCmd(c.op, [
          for (int i = 0; i < c.pts.length; i++) i.isEven ? c.pts[i] + dx : c.pts[i] + dy,
        ]),
    ];
  }

  static ({double minX, double maxX}) _xBounds(List<_PathCmd> cmds) {
    double minX = double.infinity;
    double maxX = double.negativeInfinity;
    for (final c in cmds) {
      for (int i = 0; i < c.pts.length; i += 2) {
        final double x = c.pts[i];
        minX = math.min(minX, x);
        maxX = math.max(maxX, x);
      }
    }
    if (!minX.isFinite || !maxX.isFinite) {
      return (minX: 0.0, maxX: 0.0);
    }
    return (minX: minX, maxX: maxX);
  }

  static Path _cmdsToPath(List<_PathCmd> cmds) {
    final Path path = Path();
    for (final c in cmds) {
      switch (c.op) {
        case 'M':
          path.moveTo(c.pts[0], c.pts[1]);
          break;
        case 'L':
          path.lineTo(c.pts[0], c.pts[1]);
          break;
        case 'Q':
          path.quadraticBezierTo(c.pts[0], c.pts[1], c.pts[2], c.pts[3]);
          break;
        case 'C':
          path.cubicTo(
            c.pts[0],
            c.pts[1],
            c.pts[2],
            c.pts[3],
            c.pts[4],
            c.pts[5],
          );
          break;
        case 'Z':
          path.close();
          break;
      }
    }
    return path;
  }
}
