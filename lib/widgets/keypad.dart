import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A custom on-screen number pad. We roll our own instead of using the system
/// keyboard so the digits are huge, always visible, and fire instantly without
/// layout shifts — exactly what a speed-math drill needs.
///
/// When [onSubmit] is provided (approximate-root rounds), an `=` key fills the
/// otherwise-empty bottom-left slot so estimates can be confirmed.
class Keypad extends StatelessWidget {
  const Keypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.onSubmit,
    this.soundOn = true,
    this.hapticsOn = true,
  });

  final ValueChanged<int> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback? onSubmit;
  final bool soundOn;
  final bool hapticsOn;

  @override
  Widget build(BuildContext context) {
    const gap = 12.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          [1, 2, 3],
          [4, 5, 6],
          [7, 8, 9],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: gap),
            child: Row(
              children: [
                for (final n in row) ...[
                  _Key(
                    label: '$n',
                    onTap: () => onDigit(n),
                    soundOn: soundOn,
                    hapticsOn: hapticsOn,
                  ),
                  if (n != row.last) const SizedBox(width: gap),
                ],
              ],
            ),
          ),
        Row(
          children: [
            if (onSubmit != null)
              _Key(
                icon: Icons.keyboard_return_rounded,
                onTap: onSubmit!,
                style: _KeyStyle.primary,
                soundOn: soundOn,
                hapticsOn: hapticsOn,
              )
            else
              // Empty slot keeps the 0 centred under the 8.
              const Expanded(child: SizedBox()),
            const SizedBox(width: gap),
            _Key(
              label: '0',
              onTap: () => onDigit(0),
              soundOn: soundOn,
              hapticsOn: hapticsOn,
            ),
            const SizedBox(width: gap),
            _Key(
              icon: Icons.backspace_outlined,
              onTap: onBackspace,
              style: _KeyStyle.tonal,
              soundOn: soundOn,
              hapticsOn: hapticsOn,
            ),
          ],
        ),
      ],
    );
  }
}

enum _KeyStyle { plain, tonal, primary }

class _Key extends StatefulWidget {
  const _Key({
    this.label,
    this.icon,
    required this.onTap,
    this.style = _KeyStyle.plain,
    required this.soundOn,
    required this.hapticsOn,
  });

  final String? label;
  final IconData? icon;
  final VoidCallback onTap;
  final _KeyStyle style;
  final bool soundOn;
  final bool hapticsOn;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool _pressed = false;

  void _handleDown() {
    // Fire on touch-down, not release — this is what makes the pad feel
    // instant. selectionClick is the lightest, lowest-latency haptic; heavier
    // impacts can momentarily hitch on some Android devices when typing fast.
    setState(() => _pressed = true);
    if (widget.hapticsOn) HapticFeedback.selectionClick();
    if (widget.soundOn) SystemSound.play(SystemSoundType.click);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (widget.style) {
      _KeyStyle.primary => (scheme.primary, scheme.onPrimary),
      _KeyStyle.tonal => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      _KeyStyle.plain => (scheme.surfaceContainerHighest, scheme.onSurface),
    };

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _handleDown(),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.94 : 1.0,
          duration: const Duration(milliseconds: 70),
          curve: Curves.easeOut,
          child: AspectRatio(
            aspectRatio: 1.55,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  _pressed
                      ? scheme.primary.withValues(alpha: 0.16)
                      : Colors.transparent,
                  bg,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: widget.icon != null
                  ? Icon(widget.icon, size: 26, color: fg)
                  : Text(
                      widget.label!,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
