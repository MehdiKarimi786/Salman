import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../models/letter_guide.dart';

class TracingCanvas extends StatefulWidget {
  final String? svgAssetPath;
  final LetterGuide? composedGuide;
  final String fallbackCharacter;
  final List<List<Offset>> strokes;
  final Color strokeColor;
  final double strokeWidth;
  final ValueChanged<Offset> onStrokeStart;
  final ValueChanged<Offset> onStrokeUpdate;
  final bool guidedMode;
  final GuidedTracingController? guidedController;

  const TracingCanvas({
    super.key,
    this.svgAssetPath,
    this.composedGuide,
    required this.fallbackCharacter,
    required this.strokes,
    required this.strokeColor,
    required this.strokeWidth,
    required this.onStrokeStart,
    required this.onStrokeUpdate,
    this.guidedMode = true,
    this.guidedController,
  });

  @override
  State<TracingCanvas> createState() => _TracingCanvasState();
}

class _TracingCanvasState extends State<TracingCanvas> {
  bool _hasSvgAsset = false;
  int _loadGeneration = 0;
  int? _activePointerId;

  bool get _isComposedMode => widget.composedGuide != null;

  @override
  void initState() {
    super.initState();
    _syncGuideSource();
  }

  @override
  void didUpdateWidget(covariant TracingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.composedGuide != widget.composedGuide ||
        oldWidget.svgAssetPath != widget.svgAssetPath) {
      _activePointerId = null;
      _syncGuideSource();
    }
  }

  void _syncGuideSource() {
    if (widget.composedGuide != null) {
      ++_loadGeneration;
      _hasSvgAsset = false;
      final guide = widget.composedGuide!;
      final LetterGuide? target = guide.isEmpty ? null : guide;
      if (!identical(widget.guidedController?.guide, target)) {
        widget.guidedController?.setGuide(target, notify: false);
      }
      return;
    }
    final path = widget.svgAssetPath;
    if (path != null && path.isNotEmpty) {
      _loadSvgAsset(path);
    } else {
      ++_loadGeneration;
      _hasSvgAsset = false;
      if (widget.guidedController?.guide != null) {
        widget.guidedController?.setGuide(null, notify: false);
      }
    }
  }

  Future<void> _loadSvgAsset(String path) async {
    final int gen = ++_loadGeneration;
    try {
      final String svgContent = await rootBundle.loadString(path);
      if (!mounted || gen != _loadGeneration) return;
      final LetterGuide guide = LetterGuide.parseSvg(svgContent);
      widget.guidedController?.setGuide(guide.isEmpty ? null : guide);
      setState(() => _hasSvgAsset = true);
    } catch (_) {
      if (!mounted || gen != _loadGeneration) return;
      widget.guidedController?.setGuide(null);
      setState(() => _hasSvgAsset = false);
    }
  }

  Offset _toSvgCoords(Offset localPos, double svgLeft, double svgTop, double scale) {
    if (scale <= 0) return Offset.zero;
    return Offset(
      (localPos.dx - svgLeft) / scale,
      (localPos.dy - svgTop) / scale,
    );
  }

  @override
  Widget build(BuildContext context) {
    final GuidedTracingController? controller = widget.guidedController;
    final bool hasGuideSource =
        _isComposedMode ? (widget.composedGuide != null && !widget.composedGuide!.isEmpty) : _hasSvgAsset;
    final bool useGuided = widget.guidedMode && hasGuideSource && controller != null;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade300, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const double canvasPadding = 16.0;
            final double rawWidth = constraints.maxWidth - canvasPadding * 2;
            final double rawHeight = constraints.maxHeight - canvasPadding * 2;
            final double innerWidth = rawWidth > 0 ? rawWidth : 0.0;
            final double innerHeight = rawHeight > 0 ? rawHeight : 0.0;

            final LetterGuide? activeGuide = widget.composedGuide ?? controller?.guide;
            final double vbWidth = activeGuide?.viewBoxWidth ?? LetterGuide.viewBoxSize;
            final double vbHeight = activeGuide?.viewBoxHeight ?? LetterGuide.viewBoxSize;

            final double scaleX = vbWidth > 0 ? innerWidth / vbWidth : 0.0;
            final double scaleY = vbHeight > 0 ? innerHeight / vbHeight : 0.0;
            final double scale = math.min(scaleX, scaleY);
            final double svgWidth = vbWidth * scale;
            final double svgHeight = vbHeight * scale;
            final double svgLeft = (constraints.maxWidth - svgWidth) / 2;
            final double svgTop = (constraints.maxHeight - svgHeight) / 2;
            // All letter SVGs and composed words share the writing baseline at y = 270.
            final double baselineTop = svgTop + LetterGuide.baselineY * scale;

            if (useGuided && scale > 0) {
              controller.setToleranceScale(scale < 0.7 ? (0.7 / scale) : 1.0);
            }

            return MouseRegion(
              cursor: SystemMouseCursors.precise,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (event) {
                  if (_activePointerId != null) return;
                  _activePointerId = event.pointer;
                  if (useGuided) {
                    controller.handlePointerDown(
                      _toSvgCoords(event.localPosition, svgLeft, svgTop, scale),
                    );
                  } else {
                    widget.onStrokeStart(event.localPosition);
                  }
                },
                onPointerMove: (event) {
                  if (event.pointer != _activePointerId) return;
                  if (useGuided) {
                    controller.handlePointerMove(
                      _toSvgCoords(event.localPosition, svgLeft, svgTop, scale),
                    );
                  } else {
                    widget.onStrokeUpdate(event.localPosition);
                  }
                },
                onPointerUp: (event) {
                  if (event.pointer != _activePointerId) return;
                  _activePointerId = null;
                  if (useGuided) {
                    controller.handlePointerUp();
                  }
                },
                onPointerCancel: (event) {
                  if (event.pointer != _activePointerId) return;
                  _activePointerId = null;
                  if (useGuided) {
                    controller.handlePointerUp();
                  }
                },
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 24,
                      right: 24,
                      top: baselineTop - 1,
                      child: Container(
                        height: 2,
                        color: Colors.teal.withValues(alpha: 0.25),
                      ),
                    ),
                    if (!_isComposedMode && _hasSvgAsset && widget.svgAssetPath != null)
                      SvgPicture.asset(
                        widget.svgAssetPath!,
                        width: svgWidth,
                        height: svgHeight,
                        fit: BoxFit.contain,
                      )
                    else if (!hasGuideSource)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Text(
                            widget.fallbackCharacter,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontSize: 220,
                              height: 1.1,
                              color: Colors.grey.withValues(alpha: 0.22),
                            ),
                          ),
                        ),
                      ),
                    if (useGuided)
                      ListenableBuilder(
                        listenable: controller,
                        builder: (context, _) {
                          return CustomPaint(
                            size: Size.infinite,
                            painter: _GuidedTracingPainter(
                              controller: controller,
                              strokeColor: widget.strokeColor,
                              svgLeft: svgLeft,
                              svgTop: svgTop,
                              scale: scale,
                              drawBaseGuide: _isComposedMode,
                              drawDirectionalArrow: _isComposedMode,
                            ),
                          );
                        },
                      )
                    else
                      CustomPaint(
                        size: Size.infinite,
                        painter: _TracingPainter(
                          strokes: widget.strokes,
                          strokeColor: widget.strokeColor,
                          strokeWidth: widget.strokeWidth,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _GuidedTracingPainter extends CustomPainter {
  static const Color _guideGray = Color(0xFFCFD8DC);

  final GuidedTracingController controller;
  final Color strokeColor;
  final double svgLeft;
  final double svgTop;
  final double scale;
  final bool drawBaseGuide;
  final bool drawDirectionalArrow;

  _GuidedTracingPainter({
    required this.controller,
    required this.strokeColor,
    required this.svgLeft,
    required this.svgTop,
    required this.scale,
    required this.drawBaseGuide,
    required this.drawDirectionalArrow,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final LetterGuide? guide = controller.guide;
    if (guide == null || scale <= 0) return;

    canvas.save();
    canvas.translate(svgLeft, svgTop);
    canvas.scale(scale, scale);

    final int activeSegIdx = controller.activeSegmentIndex;
    final int activeStepIdx = controller.activeStepIndex;

    // 0. For runtime-composed guides (words), paint the light-gray base outline & dots.
    if (drawBaseGuide) {
      final Paint baseStrokePaint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..isAntiAlias = true;
      final Paint baseDotPaint = Paint()
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;

      for (int si = 0; si < guide.segments.length; si++) {
        final double opacity =
            (guide.segments.length > 1 && si > activeSegIdx) ? 0.55 : 1.0;
        baseStrokePaint.color = _guideGray.withValues(alpha: opacity);
        baseDotPaint.color = _guideGray.withValues(alpha: opacity);

        for (final step in guide.segments[si].steps) {
          if (step is GuideStrokeStep) {
            baseStrokePaint.strokeWidth = step.stroke.strokeWidth;
            canvas.drawPath(step.stroke.path, baseStrokePaint);
          } else if (step is GuideDotsStep) {
            for (final dot in step.dots) {
              canvas.drawCircle(dot.center, dot.radius, baseDotPaint);
            }
          }
        }
      }
    }

    final Paint fillStrokePaint = Paint()
      ..color = strokeColor
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    final Paint dotFillPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final Set<int> activeFilledDots = controller.activeStepFilledDotIndices;

    // 1. Draw completed steps & partially filled active step across all segments.
    for (int si = 0; si < guide.segments.length; si++) {
      final GuideSegment seg = guide.segments[si];
      for (int sti = 0; sti < seg.steps.length; sti++) {
        final GuideStep step = seg.steps[sti];
        final bool isDone =
            si < activeSegIdx || (si == activeSegIdx && sti < activeStepIdx);
        final bool isActive = si == activeSegIdx && sti == activeStepIdx;

        if (isDone) {
          if (step is GuideStrokeStep) {
            fillStrokePaint.strokeWidth = step.stroke.strokeWidth;
            canvas.drawPath(step.stroke.path, fillStrokePaint);
          } else if (step is GuideDotsStep) {
            for (final dot in step.dots) {
              canvas.drawCircle(dot.center, dot.radius + 0.5, dotFillPaint);
            }
          }
        } else if (isActive) {
          if (step is GuideStrokeStep && controller.currentStrokeProgress > 0) {
            fillStrokePaint.strokeWidth = step.stroke.strokeWidth;
            final Path partial = step.stroke.extractUpTo(controller.currentStrokeProgress);
            canvas.drawPath(partial, fillStrokePaint);
          } else if (step is GuideDotsStep) {
            for (final int di in activeFilledDots) {
              if (di < step.dots.length) {
                final GuideDot dot = step.dots[di];
                canvas.drawCircle(dot.center, dot.radius + 0.5, dotFillPaint);
              }
            }
          }
        }
      }
    }

    // 2. Draw subtle target indicator on the active start/frontier point or unfilled dots.
    if (!controller.isCompleted) {
      final Offset? frontier = controller.activeFrontierPoint;
      if (frontier != null) {
        final Paint haloPaint = Paint()
          ..color = strokeColor.withValues(alpha: 0.18)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;
        final Paint ringPaint = Paint()
          ..color = strokeColor.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..isAntiAlias = true;
        canvas.drawCircle(frontier, 16.0, haloPaint);
        canvas.drawCircle(frontier, 10.5, ringPaint);

        if (drawDirectionalArrow) {
          final Offset? tangent = controller.activeFrontierTangent;
          if (tangent != null && tangent.distance > 1e-3) {
            _drawDirectionArrow(canvas, frontier, tangent, strokeColor);
          }
        }
      } else if (controller.inDotsPhase) {
        final Paint dotHaloPaint = Paint()
          ..color = Colors.deepOrange.withValues(alpha: 0.20)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;
        final Paint dotRingPaint = Paint()
          ..color = Colors.deepOrange.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..isAntiAlias = true;
        final List<GuideDot> dots = controller.activeDots;
        for (int i = 0; i < dots.length; i++) {
          if (activeFilledDots.contains(i)) continue;
          final GuideDot dot = dots[i];
          canvas.drawCircle(dot.center, dot.radius + 8.0, dotHaloPaint);
          canvas.drawCircle(dot.center, dot.radius + 3.0, dotRingPaint);
        }
      }
    }

    // 3. Draw subtle faint live trail under the pointer so mouse movement feels tactile,
    //    without cluttering the filled path once the pointer is released.
    final List<Offset> trail = controller.liveTrail;
    if (trail.length > 1) {
      final Color trailColor = controller.isWrongDirection
          ? Colors.amber.shade800.withValues(alpha: 0.30)
          : strokeColor.withValues(alpha: 0.18);
      final Paint trailPaint = Paint()
        ..color = trailColor
        ..strokeWidth = 8.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..isAntiAlias = true;

      final Path trailPath = Path()..moveTo(trail.first.dx, trail.first.dy);
      for (int i = 1; i < trail.length - 1; i++) {
        final double midX = (trail[i].dx + trail[i + 1].dx) / 2;
        final double midY = (trail[i].dy + trail[i + 1].dy) / 2;
        trailPath.quadraticBezierTo(trail[i].dx, trail[i].dy, midX, midY);
      }
      trailPath.lineTo(trail.last.dx, trail.last.dy);
      canvas.drawPath(trailPath, trailPaint);
    }

    canvas.restore();
  }

  void _drawDirectionArrow(Canvas canvas, Offset origin, Offset tangent, Color color) {
    final double angle = math.atan2(tangent.dy, tangent.dx);
    final Paint arrowPaint = Paint()
      ..color = color.withValues(alpha: 0.90)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(angle);
    final Path arrow = Path()
      ..moveTo(16.0, 0.0)
      ..lineTo(34.0, 0.0)
      ..moveTo(27.5, -6.0)
      ..lineTo(35.0, 0.0)
      ..lineTo(27.5, 6.0);
    canvas.drawPath(arrow, arrowPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GuidedTracingPainter oldDelegate) => true;
}

class _TracingPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Color strokeColor;
  final double strokeWidth;

  _TracingPainter({
    required this.strokes,
    required this.strokeColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = strokeColor
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(
          stroke.first,
          strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
        paint.style = PaintingStyle.stroke;
      } else if (stroke.length == 2) {
        canvas.drawLine(stroke.first, stroke.last, paint);
      } else if (stroke.length > 2) {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (int i = 1; i < stroke.length - 1; i++) {
          final midX = (stroke[i].dx + stroke[i + 1].dx) / 2;
          final midY = (stroke[i].dy + stroke[i + 1].dy) / 2;
          path.quadraticBezierTo(stroke[i].dx, stroke[i].dy, midX, midY);
        }
        path.lineTo(stroke.last.dx, stroke.last.dy);
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TracingPainter oldDelegate) => true;
}
