import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../models/letter_guide.dart';

class TracingCanvas extends StatefulWidget {
  final String svgAssetPath;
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
    required this.svgAssetPath,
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

  @override
  void initState() {
    super.initState();
    _loadSvgAsset(widget.svgAssetPath);
  }

  @override
  void didUpdateWidget(covariant TracingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.svgAssetPath != widget.svgAssetPath) {
      _activePointerId = null;
      _loadSvgAsset(widget.svgAssetPath);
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
    final bool useGuided = widget.guidedMode && _hasSvgAsset && controller != null;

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
            final double svgSize = innerWidth < innerHeight ? innerWidth : innerHeight;
            final double svgLeft = (constraints.maxWidth - svgSize) / 2;
            final double svgTop = (constraints.maxHeight - svgSize) / 2;
            final double scale = svgSize / LetterGuide.viewBoxSize;
            // All letter SVGs use viewBox 0 0 400 400 with the writing baseline at y = 270.
            final double baselineTop = svgTop + svgSize * (270.0 / LetterGuide.viewBoxSize);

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
                    if (_hasSvgAsset)
                      SvgPicture.asset(
                        widget.svgAssetPath,
                        width: svgSize,
                        height: svgSize,
                        fit: BoxFit.contain,
                      )
                    else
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
  final GuidedTracingController controller;
  final Color strokeColor;
  final double svgLeft;
  final double svgTop;
  final double scale;

  _GuidedTracingPainter({
    required this.controller,
    required this.strokeColor,
    required this.svgLeft,
    required this.svgTop,
    required this.scale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final LetterGuide? guide = controller.guide;
    if (guide == null || scale <= 0) return;

    canvas.save();
    canvas.translate(svgLeft, svgTop);
    canvas.scale(scale, scale);

    final Paint fillStrokePaint = Paint()
      ..color = strokeColor
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    // 1. Draw completed strokes in full smooth calligraphic shape.
    final int activeIdx = controller.activeStrokeIndex;
    for (int i = 0; i < activeIdx && i < guide.strokes.length; i++) {
      final GuideStroke stroke = guide.strokes[i];
      fillStrokePaint.strokeWidth = stroke.strokeWidth;
      canvas.drawPath(stroke.path, fillStrokePaint);
    }

    // 2. Draw partially filled active stroke smoothly up to current progress.
    if (activeIdx < guide.strokes.length && controller.currentStrokeProgress > 0) {
      final GuideStroke active = guide.strokes[activeIdx];
      fillStrokePaint.strokeWidth = active.strokeWidth;
      final Path partial = active.extractUpTo(controller.currentStrokeProgress);
      canvas.drawPath(partial, fillStrokePaint);
    }

    // 3. Draw filled dots.
    final Set<int> filledDots = controller.filledDotIndices;
    final Paint dotFillPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    for (final int idx in filledDots) {
      if (idx < guide.dots.length) {
        final GuideDot dot = guide.dots[idx];
        canvas.drawCircle(dot.center, dot.radius + 0.5, dotFillPaint);
      }
    }

    // 4. Draw subtle target indicator on the active start/frontier point or unfilled dots.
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
        for (int i = 0; i < guide.dots.length; i++) {
          if (filledDots.contains(i)) continue;
          final GuideDot dot = guide.dots[i];
          canvas.drawCircle(dot.center, dot.radius + 8.0, dotHaloPaint);
          canvas.drawCircle(dot.center, dot.radius + 3.0, dotRingPaint);
        }
      }
    }

    // 5. Draw subtle faint live trail under the pointer so mouse movement feels tactile,
    //    without cluttering the filled letter once the mouse button is released.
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
