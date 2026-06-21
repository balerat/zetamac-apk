import 'package:flutter/material.dart';

/// A tiny line+area chart of recent scores, drawn with a [CustomPainter] so it
/// needs no charting dependency and matches the app's hand-drawn aesthetic.
/// [values] are oldest→newest; the latest point is emphasised with a dot.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.height = 56,
  });

  final List<int> values;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparklinePainter(
          values: values,
          line: scheme.primary,
          fill: scheme.primary.withValues(alpha: 0.14),
          dot: scheme.primary,
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({
    required this.values,
    required this.line,
    required this.fill,
    required this.dot,
  });

  final List<int> values;
  final Color line;
  final Color fill;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    const pad = 4.0;
    final w = size.width;
    final h = size.height;
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final minV = values.reduce((a, b) => a < b ? a : b);
    final span = (maxV - minV).toDouble();

    // A single point (or a flat line) sits on the mid-line.
    double xFor(int i) => values.length == 1
        ? w / 2
        : pad + (w - 2 * pad) * (i / (values.length - 1));
    double yFor(int v) => span == 0
        ? h / 2
        : pad + (h - 2 * pad) * (1 - (v - minV) / span);

    final points = [
      for (var i = 0; i < values.length; i++) Offset(xFor(i), yFor(values[i])),
    ];

    // Filled area under the line.
    final area = Path()..moveTo(points.first.dx, h);
    for (final p in points) {
      area.lineTo(p.dx, p.dy);
    }
    area
      ..lineTo(points.last.dx, h)
      ..close();
    canvas.drawPath(area, Paint()..color = fill);

    // The line itself.
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // Emphasise the latest score.
    canvas.drawCircle(points.last, 4, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.values != values || old.line != line;
}
