import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/battle.dart';
import '../game/problem.dart';
import '../models/game_config.dart';
import '../theme.dart';
import '../widgets/keypad.dart';
import '../widgets/problem_display.dart';

/// Two players, one phone. The screen splits in half; the top panel is rotated
/// 180° so the player sitting across reads it right-side-up. Both play at the
/// same time and every correct answer drains the opponent's HP.
class SplitBattleScreen extends StatefulWidget {
  const SplitBattleScreen({
    super.key,
    required this.config,
    this.prefs = const AppPrefs(),
  });

  final GameConfig config;
  final AppPrefs prefs;

  @override
  State<SplitBattleScreen> createState() => _SplitBattleScreenState();
}

class _SplitBattleScreenState extends State<SplitBattleScreen> {
  final _hpA = ValueNotifier<int>(kBattleMaxHp); // bottom · Player 1
  final _hpB = ValueNotifier<int>(kBattleMaxHp); // top · Player 2
  final _active = ValueNotifier<bool>(true);
  int _winner = 0; // 0 = ongoing, 1 or 2 = winner
  int _round = 0; // bumping this rebuilds both panels fresh

  @override
  void dispose() {
    _hpA.dispose();
    _hpB.dispose();
    _active.dispose();
    super.dispose();
  }

  // Player 1 (bottom) landed a hit → damage Player 2.
  void _p1Deals(int dmg) {
    if (!_active.value) return;
    _hpB.value = max(0, _hpB.value - dmg);
    if (_hpB.value <= 0) _finish(1);
  }

  // Player 2 (top) landed a hit → damage Player 1.
  void _p2Deals(int dmg) {
    if (!_active.value) return;
    _hpA.value = max(0, _hpA.value - dmg);
    if (_hpA.value <= 0) _finish(2);
  }

  void _finish(int winner) {
    if (!_active.value) return;
    _active.value = false;
    if (widget.prefs.hapticsOn) HapticFeedback.heavyImpact();
    setState(() => _winner = winner);
  }

  void _rematch() {
    _hpA.value = kBattleMaxHp;
    _hpB.value = kBattleMaxHp;
    _active.value = true;
    setState(() {
      _winner = 0;
      _round++;
    });
  }

  Future<void> _attemptQuit() async {
    final navigator = Navigator.of(context);
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the duel?'),
        content: const Text('The current match will be abandoned.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _attemptQuit();
      },
      child: Scaffold(
        // SafeArea keeps each player's keypad clear of the status bar and the
        // gesture/navigation bar — without it the rotated top panel's keys end
        // up under the notch.
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  // Player 2 — top, rotated to face the opposite player.
                  Expanded(
                    child: RotatedBox(
                      quarterTurns: 2,
                      child: _FighterPanel(
                        key: ValueKey('p2-$_round'),
                        label: 'Player 2',
                        config: widget.config,
                        prefs: widget.prefs,
                        accent: scheme.error,
                        myHp: _hpB,
                        active: _active,
                        onDeal: _p2Deals,
                      ),
                    ),
                  ),
                  // Thin seam between the two halves.
                  Container(height: 2, color: scheme.outlineVariant),
                  // Player 1 — bottom, normal orientation. The phone-holder
                  // gets the inline quit button; either player can also quit
                  // with the system back gesture (handled by PopScope above).
                  Expanded(
                    child: _FighterPanel(
                      key: ValueKey('p1-$_round'),
                      label: 'Player 1',
                      config: widget.config,
                      prefs: widget.prefs,
                      accent: scheme.primary,
                      myHp: _hpA,
                      active: _active,
                      onDeal: _p1Deals,
                      onQuit: _attemptQuit,
                    ),
                  ),
                ],
              ),
              if (_winner != 0) _winnerOverlay(scheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _winnerOverlay(ColorScheme scheme) {
    return Positioned.fill(
      child: Column(
        children: [
          Expanded(
            child: RotatedBox(
              quarterTurns: 2,
              child: _ResultHalf(
                won: _winner == 2,
                accent: scheme.error,
                scheme: scheme,
              ),
            ),
          ),
          Expanded(
            child: _ResultHalf(
              won: _winner == 1,
              accent: scheme.primary,
              scheme: scheme,
              onRematch: _rematch,
              onHome: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

/// One player's half: their own + the enemy HP, a combo badge, the current
/// problem and a keypad. Self-contained so the two halves run independently.
class _FighterPanel extends StatefulWidget {
  const _FighterPanel({
    super.key,
    required this.label,
    required this.config,
    required this.prefs,
    required this.accent,
    required this.myHp,
    required this.active,
    required this.onDeal,
    this.onQuit,
  });

  final String label;
  final GameConfig config;
  final AppPrefs prefs;
  final Color accent;
  final ValueListenable<int> myHp;
  final ValueListenable<bool> active;
  final ValueChanged<int> onDeal;
  final VoidCallback? onQuit;

  @override
  State<_FighterPanel> createState() => _FighterPanelState();
}

class _FighterPanelState extends State<_FighterPanel>
    with TickerProviderStateMixin {
  late final ProblemGenerator _generator;
  final _problem = ValueNotifier<Problem?>(null);
  final _input = ValueNotifier<String>('');
  final _combo = ValueNotifier<int>(0);
  final _lastHit = ValueNotifier<int?>(null);

  Problem _current =
      const Problem(prompt: '', operation: Operation.addition, answer: 0);
  late final bool _submitMode;
  DateTime _shownAt = DateTime.now();
  Timer? _comboTimer;
  int _prevHp = kBattleMaxHp;

  late final AnimationController _pop;
  late final AnimationController _hurtFlash;

  @override
  void initState() {
    super.initState();
    _submitMode = widget.config.submitMode;
    _generator = ProblemGenerator(widget.config);
    _current = _generator.next();
    _problem.value = _current;
    _prevHp = widget.myHp.value;
    widget.myHp.addListener(_onMyHp);
    _pop = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _hurtFlash = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
  }

  @override
  void dispose() {
    widget.myHp.removeListener(_onMyHp);
    _comboTimer?.cancel();
    _pop.dispose();
    _hurtFlash.dispose();
    _problem.dispose();
    _input.dispose();
    _combo.dispose();
    _lastHit.dispose();
    super.dispose();
  }

  void _onMyHp() {
    final delta = _prevHp - widget.myHp.value;
    if (delta > 0) {
      _lastHit.value = delta; // damage just taken
      _hurtFlash.forward(from: 0);
      if (widget.prefs.hapticsOn) HapticFeedback.mediumImpact();
    }
    _prevHp = widget.myHp.value;
  }

  bool get _live => widget.active.value;

  void _onDigit(int n) {
    if (!_live) return;
    var text = _input.value;
    if (text.length >= 7) return;
    if (text == '0') text = '';
    text += '$n';
    _input.value = text;
    if (_submitMode) return;
    if (_current.acceptsInput(text)) _onCorrect();
  }

  void _onBackspace() {
    if (_input.value.isEmpty) return;
    _input.value = _input.value.substring(0, _input.value.length - 1);
  }

  void _onDecimal() {
    if (!_live) return;
    var text = _input.value;
    if (text.contains('.')) return;
    if (text.isEmpty) text = '0';
    _input.value = '$text.';
  }

  void _onSubmit() {
    if (!_live) return;
    if (_current.acceptsInput(_input.value)) {
      _onCorrect();
    } else {
      _reject();
    }
  }

  void _onInfinity() {
    if (!_live) return;
    if (_current.answerIsInfinity) {
      _onCorrect();
    } else {
      _reject();
    }
  }

  void _reject() {
    if (widget.prefs.hapticsOn) HapticFeedback.heavyImpact();
    _input.value = '';
  }

  void _onCorrect() {
    final fast = DateTime.now().difference(_shownAt) <= kFastAnswer;
    _combo.value++;
    final dmg = battleDamage(combo: _combo.value, fast: fast);
    widget.onDeal(dmg);
    _pop.forward(from: 0);
    if (widget.prefs.hapticsOn) HapticFeedback.selectionClick();

    _current = _generator.next(_current);
    _problem.value = _current;
    _input.value = '';
    _shownAt = DateTime.now();
    _comboTimer?.cancel();
    _comboTimer = Timer(kComboTimeout, () {
      if (mounted) _combo.value = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Column(
        children: [
          // Just this player's own HP, next to the centre seam.
          _HpBar(
            label: widget.label,
            hp: widget.myHp,
            color: widget.accent,
            flash: _hurtFlash,
            lastHit: _lastHit,
            scheme: scheme,
            onQuit: widget.onQuit,
          ),
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ComboBadge(combo: _combo, scheme: scheme),
                  const SizedBox(height: 4),
                  ProblemDisplay(problem: _problem, pop: _pop, fontSize: 38),
                  const SizedBox(height: 6),
                  _AnswerField(input: _input, accent: widget.accent),
                ],
              ),
            ),
          ),
          Keypad(
            onDigit: _onDigit,
            onBackspace: _onBackspace,
            onSubmit: _submitMode ? _onSubmit : null,
            onInfinity: widget.config.infinityPossible ? _onInfinity : null,
            onDecimal: widget.config.decimalPossible ? _onDecimal : null,
            soundOn: widget.prefs.soundOn,
            hapticsOn: widget.prefs.hapticsOn,
            keyAspectRatio: 2.9,
            gap: 7,
          ),
        ],
      ),
    );
  }
}

class _HpBar extends StatelessWidget {
  const _HpBar({
    required this.label,
    required this.hp,
    required this.color,
    required this.flash,
    required this.lastHit,
    required this.scheme,
    this.onQuit,
  });

  final String label;
  final ValueListenable<int> hp;
  final Color color;
  final Animation<double> flash;
  final ValueListenable<int?>? lastHit;
  final ColorScheme scheme;
  final VoidCallback? onQuit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.favorite_rounded, size: 16, color: color),
        const SizedBox(width: 6),
        SizedBox(
          width: 58,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
        ),
        Expanded(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: ValueListenableBuilder<int>(
                  valueListenable: hp,
                  builder: (context, value, _) => Stack(
                    children: [
                      Container(
                          height: 16, color: scheme.surfaceContainerHighest),
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: value / kBattleMaxHp),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                        builder: (context, frac, _) => FractionallySizedBox(
                          widthFactor: frac.clamp(0.0, 1.0),
                          child: Container(height: 16, color: color),
                        ),
                      ),
                      AnimatedBuilder(
                        animation: flash,
                        builder: (context, _) => Container(
                          height: 16,
                          color: Colors.white
                              .withValues(alpha: 0.5 * (1 - flash.value)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (lastHit != null)
                Positioned(
                  right: 0,
                  top: -18,
                  child: _FloatingDamage(
                      value: lastHit!, flash: flash, color: color),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 30,
          child: ValueListenableBuilder<int>(
            valueListenable: hp,
            builder: (context, value, _) => Text(
              '$value',
              textAlign: TextAlign.right,
              style: kTabularFigures.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
        if (onQuit != null)
          SizedBox(
            height: 32,
            width: 32,
            child: IconButton(
              onPressed: onQuit,
              padding: EdgeInsets.zero,
              iconSize: 18,
              tooltip: 'Leave',
              icon: Icon(Icons.close, color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

class _FloatingDamage extends StatelessWidget {
  const _FloatingDamage({
    required this.value,
    required this.flash,
    required this.color,
  });

  final ValueListenable<int?> value;
  final Animation<double> flash;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: value,
      builder: (context, v, _) {
        if (v == null) return const SizedBox.shrink();
        return AnimatedBuilder(
          animation: flash,
          builder: (context, _) {
            final t = flash.value;
            return Opacity(
              opacity: (1 - t).clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, -22 * t),
                child: Text(
                  '-$v',
                  style: kTabularFigures.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ComboBadge extends StatelessWidget {
  const _ComboBadge({required this.combo, required this.scheme});

  final ValueListenable<int> combo;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: combo,
      builder: (context, value, _) {
        final show = value >= 2;
        return AnimatedScale(
          scale: show ? 1 : 0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutBack,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              '⚡ ×$value',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: scheme.onTertiaryContainer,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AnswerField extends StatelessWidget {
  const _AnswerField({required this.input, required this.accent});

  final ValueListenable<String> input;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 110),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: accent, width: 3)),
      ),
      child: ValueListenableBuilder<String>(
        valueListenable: input,
        builder: (context, text, _) => Text(
          text.isEmpty ? '?' : text,
          textAlign: TextAlign.center,
          style: kTabularFigures.copyWith(
            fontSize: 34,
            fontWeight: FontWeight.w700,
            color: text.isEmpty
                ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                : accent,
          ),
        ),
      ),
    );
  }
}

class _ResultHalf extends StatelessWidget {
  const _ResultHalf({
    required this.won,
    required this.accent,
    required this.scheme,
    this.onRematch,
    this.onHome,
  });

  final bool won;
  final Color accent;
  final ColorScheme scheme;
  final VoidCallback? onRematch;
  final VoidCallback? onHome;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: scheme.surface.withValues(alpha: 0.96),
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              won ? Icons.emoji_events_rounded : Icons.heart_broken_rounded,
              size: 48,
              color: won ? accent : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              won ? 'Victory!' : 'Defeated',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: won ? accent : scheme.onSurfaceVariant,
              ),
            ),
            if (onRematch != null || onHome != null) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: onHome,
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('Home'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: onRematch,
                    child: const Text('Rematch'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
