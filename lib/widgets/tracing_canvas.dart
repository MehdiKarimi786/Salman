import 'package:flutter/material.dart';

class TracingCanvas extends StatelessWidget {
  final String character;
  final List<List<Offset>> strokes;
  final Color strokeColor;
  final double strokeWidth;
  final ValueChanged<Offset> onStrokeStart;
  final ValueChanged<Offset> onStrokeUpdate;

  const TracingCanvas({
    super.key,
    required this.character,
    required this.strokes,
    required this.strokeColor,
    required this.strokeWidth,
    required this.onStrokeStart,
    required this.onStrokeUpdate,
  });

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
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Writing baseline
            Positioned(
              left: 24,
              right: 24,
              bottom: 110,
              child: Container(
                height: 2,
                color: Colors.teal.withValues(alpha: 0.25),
              ),
            ),
            // RTL direction indicator
            Positioned(
              top: 14,
              right: 18,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.west, size: 14, color: Colors.teal),
                    SizedBox(width: 4),
                    Text(
                      'Write Right to Left',
                      style: TextStyle(fontSize: 11, color: Colors.teal, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
            // Guide character
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Text(
                  character,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 220,
                    height: 1.1,
                    color: Colors.grey.withValues(alpha: 0.22),
                  ),
                ),
              ),
            ),
            // Interactive drawing layer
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
      } else if (stroke.length > 1) {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TracingPainter oldDelegate) => true;
}
