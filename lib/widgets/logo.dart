import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The zetamac mark: a rounded "squircle" tile with a gradient fill and a
/// lightning bolt punched through it. Drawn with a [CustomPainter] so it stays
/// crisp at any size and needs no image assets.
class ZetamacMark extends StatelessWidget {
  const ZetamacMark({super.key, this.size = 44, this.onGradient = false});

  final double size;

  /// When placed on the app's gradient header, the default primary→tertiary
  /// tile would camouflage into the background — so flip to a bright tile with
  /// a coloured bolt instead.
  final bool onGradient;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MarkPainter(
          start: onGradient ? scheme.onPrimary : scheme.primary,
          end: onGradient ? scheme.onPrimary : scheme.tertiary,
          bolt: onGradient ? scheme.primary : scheme.onPrimary,
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.start, required this.end, required this.bolt});

  final Color start;
  final Color end;
  final Color bolt;

  // Bolt outline in normalised (0–1) coordinates, already inset from the edges.
  static const _bolt = [
    Offset(0.57, 0.13),
    Offset(0.30, 0.55),
    Offset(0.47, 0.55),
    Offset(0.43, 0.87),
    Offset(0.71, 0.45),
    Offset(0.54, 0.45),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = Radius.circular(size.width * 0.28);
    final tile = RRect.fromRectAndRadius(rect, radius);

    // Gradient tile.
    final fill = Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [start, end],
      );
    canvas.drawRRect(tile, fill);

    // Soft diagonal sheen for a bit of depth.
    final sheen = Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomLeft,
        [Colors.white.withValues(alpha: 0.18), Colors.transparent],
      );
    canvas.save();
    canvas.clipRRect(tile);
    canvas.drawRect(rect, sheen);
    canvas.restore();

    // Lightning bolt.
    final path = Path()
      ..moveTo(_bolt.first.dx * size.width, _bolt.first.dy * size.height);
    for (final p in _bolt.skip(1)) {
      path.lineTo(p.dx * size.width, p.dy * size.height);
    }
    path.close();

    // Subtle drop shadow under the bolt.
    canvas.drawPath(
      path.shift(Offset(0, size.height * 0.012)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    canvas.drawPath(path, Paint()..color = bolt);
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.start != start || old.end != end || old.bolt != bolt;
}
