import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A tap-to-build pad for entering a polynomial answer: digits (coefficients),
/// `x`, powers, `+`/`−`, and backspace. It only emits tokens; the screen owns
/// the assembled string and parses it.
class ExpressionBuilder extends StatelessWidget {
  const ExpressionBuilder({
    super.key,
    required this.onAppend,
    required this.onBackspace,
    this.hapticsOn = true,
  });

  final ValueChanged<String> onAppend;
  final VoidCallback onBackspace;
  final bool hapticsOn;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          ['7', '8', '9', 'x²'],
          ['4', '5', '6', 'x³'],
          ['1', '2', '3', 'x'],
          ['−', '0', '+', '⌫'],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                for (final t in row) ...[
                  _Tile(
                    label: t,
                    hapticsOn: hapticsOn,
                    onTap: () {
                      if (t == '⌫') {
                        onBackspace();
                      } else {
                        onAppend(t);
                      }
                    },
                  ),
                  if (t != row.last) const SizedBox(width: 10),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.onTap,
    required this.hapticsOn,
  });

  final String label;
  final VoidCallback onTap;
  final bool hapticsOn;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isOp = label == '+' || label == '−' || label == '⌫';
    final isX = label.startsWith('x');
    final bg = isOp
        ? scheme.secondaryContainer
        : isX
            ? scheme.tertiaryContainer
            : scheme.surfaceContainerHighest;
    final fg = isOp
        ? scheme.onSecondaryContainer
        : isX
            ? scheme.onTertiaryContainer
            : scheme.onSurface;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (hapticsOn) HapticFeedback.selectionClick();
          onTap();
        },
        child: AspectRatio(
          aspectRatio: 1.7,
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
