import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

class TracingCanvas extends StatelessWidget {
  final String svgAssetPath;
  final String fallbackCharacter;
  final List<List<Offset>> strokes;
  final Color strokeColor;
  final double strokeWidth;
  final ValueChanged<Offset> onStrokeStart;
  final ValueChanged<Offset> onStrokeUpdate;

  const TracingCanvas({
    super.key,
    required this.svgAssetPath,
    required this.fallbackCharacter,
    required this.strokes,
    required this.strokeColor,
    required this.strokeWidth,
    required this.onStrokeStart,
    required this.onStrokeUpdate,
  });

  Future<bool> _assetExists(String path) async {
    try {
      await rootBundle.load(path);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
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
            final double svgTop = (constraints.maxHeight - svgSize) / 2;
            // All letter SVGs use viewBox 0 0 400 400 with the writing baseline at y = 270.
            final double baselineTop = svgTop + svgSize * (270.0 / 400.0);

            return Stack(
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
                FutureBuilder<bool>(
                  future: _assetExists(svgAssetPath),
                  builder: (context, snapshot) {
                    if (snapshot.data == true) {
                      return SvgPicture.asset(
                        svgAssetPath,
                        width: svgSize,
                        height: svgSize,
                        fit: BoxFit.contain,
                      );
                    }
                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Text(
                          fallbackCharacter,
                          textDirection: TextDirection.rtl,
                          style: TextStyle(
                            fontSize: 220,
                            height: 1.1,
                            color: Colors.grey.withValues(alpha: 0.22),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                GestureDetector(
                  onPanStart: (details) => onStrokeStart(details.localPosition),
                  onPanUpdate: (details) => onStrokeUpdate(details.localPosition),
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _TracingPainter(
                      strokes: strokes,
                      strokeColor: strokeColor,
                      strokeWidth: strokeWidth,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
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
