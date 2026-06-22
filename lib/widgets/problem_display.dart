import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../game/problem.dart';
import '../theme.dart';

/// The animated problem prompt, shared by solo and both battle modes.
///
/// It pops (via [pop]) when an answer lands, fades/slides between problems, and
/// shrinks to fit so wide prompts — like `lim x→3 (x²−9)/(x−3)` — never
/// overflow narrow or split-screen layouts.
class ProblemDisplay extends StatelessWidget {
  const ProblemDisplay({
    super.key,
    required this.problem,
    required this.pop,
    this.fontSize = 52,
    this.color,
  });

  final ValueListenable<Problem?> problem;
  final Animation<double> pop;
  final double fontSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: 1.08).animate(
        CurvedAnimation(
          parent: pop,
          curve: Curves.easeOut,
          reverseCurve: Curves.easeIn,
        ),
      ),
      child: ValueListenableBuilder<Problem?>(
        valueListenable: problem,
        builder: (context, p, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.12),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          ),
          child: Padding(
            key: ValueKey(p?.prompt),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                p?.prompt ?? '',
                maxLines: 1,
                style: kTabularFigures.copyWith(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  color: color ?? scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
