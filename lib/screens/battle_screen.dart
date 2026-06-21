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
import 'battle_result_screen.dart';

/// "Bolt Battle" — answer problems to chip away the opponent's HP before they
/// drain yours. Damage scales with your combo streak and answer speed.
class BattleScreen extends StatefulWidget {
  const BattleScreen({
    super.key,
    required this.config,
    required this.store,
    required this.difficulty,
    this.prefs = const AppPrefs(),
  });

  final GameConfig config;
  final SettingsStore store;
  final BattleDifficulty difficulty;
  final AppPrefs prefs;

  @override
  State<BattleScreen> createState() => _BattleScreenState();
}

class _BattleScreenState extends State<BattleScreen>
    with TickerProviderStateMixin {
  late final ProblemGenerator _generator;
  late final Opponent _opponent;

  final _problem = ValueNotifier<Problem?>(null);
  final _input = ValueNotifier<String>('');
  final _playerHp = ValueNotifier<int>(kBattleMaxHp);
  final _combo = ValueNotifier<int>(0);
  final _lastHit = ValueNotifier<int?>(null);

  Problem _current =
      const Problem(prompt: '', operation: Operation.addition, answer: 0);
  late final bool _submitMode;
  DateTime _shownAt = DateTime.now();
  Timer? _comboTimer;
  bool _over = false;
  int _hits = 0;
  int _bestCombo = 0;

  late final AnimationController _pop; // problem pop on a hit
  late final AnimationController _foeFlash; // foe bar flash + floating damage
  late final AnimationController _playerFlash; // player bar flash when hurt

  @override
  void initState() {
    super.initState();
    _submitMode = widget.config.submitMode;
    _generator = ProblemGenerator(widget.config);
    _current = _generator.next();
    _problem.value = _current;
    _opponent = BotOpponent(difficulty: widget.difficulty)
      ..onAttack = _onPlayerHit
      ..start();
    _pop = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 240));
    _foeFlash = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _playerFlash = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
  }

  @override
  void dispose() {
    _comboTimer?.cancel();
    _opponent.dispose();
    _pop.dispose();
    _foeFlash.dispose();
    _playerFlash.dispose();
    _problem.dispose();
    _input.dispose();
    _playerHp.dispose();
    _combo.dispose();
    _lastHit.dispose();
    super.dispose();
  }

  // ── Input ──────────────────────────────────────────────────────────────
  void _onDigit(int n) {
    if (_over) return;
    var text = _input.value;
    if (text.length >= 7) return;
    if (text == '0') text = '';
    text += '$n';
    _input.value = text;
    if (_submitMode) return;
    final value = int.tryParse(text);
    if (value != null && _current.accepts(value)) _onCorrect();
  }

  void _onBackspace() {
    if (_input.value.isEmpty) return;
    _input.value = _input.value.substring(0, _input.value.length - 1);
  }

  void _onSubmit() {
    if (_over) return;
    final value = int.tryParse(_input.value);
    if (value != null && _current.accepts(value)) {
      _onCorrect();
    } else {
      if (widget.prefs.hapticsOn) HapticFeedback.heavyImpact();
      _input.value = '';
    }
  }

  // ── Combat ─────────────────────────────────────────────────────────────
  void _onCorrect() {
    if (_over) return;
    _hits++;
    final fast = DateTime.now().difference(_shownAt) <= kFastAnswer;
    _combo.value++;
    if (_combo.value > _bestCombo) _bestCombo = _combo.value;

    final dmg = battleDamage(combo: _combo.value, fast: fast);
    _opponent.takeDamage(dmg);
    _lastHit.value = dmg;
    _foeFlash.forward(from: 0);
    _pop.forward(from: 0);
    if (widget.prefs.hapticsOn) HapticFeedback.selectionClick();

    _current = _generator.next(_current);
    _problem.value = _current;
    _input.value = '';
    _shownAt = DateTime.now();
    _restartComboTimer();

    if (_opponent.hp.value <= 0) _end(won: true);
  }

  void _onPlayerHit(int damage) {
    if (_over) return;
    _playerHp.value = max(0, _playerHp.value - damage);
    _playerFlash.forward(from: 0);
    if (widget.prefs.hapticsOn) HapticFeedback.mediumImpact();
    if (_playerHp.value <= 0) _end(won: false);
  }

  void _restartComboTimer() {
    _comboTimer?.cancel();
    _comboTimer = Timer(kComboTimeout, () => _combo.value = 0);
  }

  Future<void> _end({required bool won}) async {
    if (_over) return;
    _over = true;
    _comboTimer?.cancel();
    if (widget.prefs.hapticsOn) {
      won ? HapticFeedback.heavyImpact() : HapticFeedback.vibrate();
    }
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => BattleResultScreen(
          won: won,
          hits: _hits,
          bestCombo: _bestCombo,
          config: widget.config,
          store: widget.store,
          prefs: widget.prefs,
          difficulty: widget.difficulty,
        ),
      ),
    );
  }

  Future<bool> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forfeit battle?'),
        content: const Text('The match will end and count as a loss.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep fighting'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Forfeit'),
          ),
        ],
      ),
    );
    return quit ?? false;
  }

  Future<void> _attemptQuit() async {
    final navigator = Navigator.of(context);
    if (await _confirmQuit() && mounted) navigator.pop();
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
        body: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: _attemptQuit,
                  icon: const Icon(Icons.close),
                ),
              ),
              // ── HP bars ──────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    _HpBar(
                      label: _opponent.name,
                      icon: Icons.smart_toy_rounded,
                      hp: _opponent.hp,
                      maxHp: _opponent.maxHp,
                      color: scheme.error,
                      flash: _foeFlash,
                      lastHit: _lastHit,
                      scheme: scheme,
                    ),
                    const SizedBox(height: 12),
                    _HpBar(
                      label: 'You',
                      icon: Icons.person_rounded,
                      hp: _playerHp,
                      maxHp: kBattleMaxHp,
                      color: scheme.primary,
                      flash: _playerFlash,
                      lastHit: null,
                      scheme: scheme,
                    ),
                  ],
                ),
              ),
              // ── Problem + combo + answer ─────────────────────────────
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ComboBadge(combo: _combo, scheme: scheme),
                      const SizedBox(height: 12),
                      _ProblemText(problem: _problem, pop: _pop, scheme: scheme),
                      const SizedBox(height: 24),
                      _AnswerField(input: _input, scheme: scheme),
                      if (_submitMode) ...[
                        const SizedBox(height: 10),
                        Text(
                          'within ±${widget.config.approxTolerance} · press = to strike',
                          style: TextStyle(
                              fontSize: 13, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // ── Keypad ───────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Keypad(
                  onDigit: _onDigit,
                  onBackspace: _onBackspace,
                  onSubmit: _submitMode ? _onSubmit : null,
                  soundOn: widget.prefs.soundOn,
                  hapticsOn: widget.prefs.hapticsOn,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HpBar extends StatelessWidget {
  const _HpBar({
    required this.label,
    required this.icon,
    required this.hp,
    required this.maxHp,
    required this.color,
    required this.flash,
    required this.lastHit,
    required this.scheme,
  });

  final String label;
  final IconData icon;
  final ValueListenable<int> hp;
  final int maxHp;
  final Color color;
  final Animation<double> flash;
  final ValueListenable<int?>? lastHit;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            ValueListenableBuilder<int>(
              valueListenable: hp,
              builder: (context, value, _) => Text(
                '$value',
                style: kTabularFigures.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Stack(
          clipBehavior: Clip.none,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ValueListenableBuilder<int>(
                valueListenable: hp,
                builder: (context, value, _) => Stack(
                  children: [
                    Container(
                      height: 16,
                      color: scheme.surfaceContainerHighest,
                    ),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: value / maxHp),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOut,
                      builder: (context, frac, _) => FractionallySizedBox(
                        widthFactor: frac.clamp(0.0, 1.0),
                        child: Container(height: 16, color: color),
                      ),
                    ),
                    // White flash on hit.
                    AnimatedBuilder(
                      animation: flash,
                      builder: (context, _) => Container(
                        height: 16,
                        color: Colors.white
                            .withValues(alpha: 0.55 * (1 - flash.value)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (lastHit != null)
              Positioned(
                right: 0,
                top: -4,
                child: _FloatingDamage(
                  value: lastHit!,
                  flash: flash,
                  color: color,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A "-N" that floats up and fades when the foe is hit.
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
                offset: Offset(0, -28 * t),
                child: Text(
                  '-$v',
                  style: kTabularFigures.copyWith(
                    fontSize: 20,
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
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '⚡ Combo ×$value',
              style: TextStyle(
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

class _ProblemText extends StatelessWidget {
  const _ProblemText({
    required this.problem,
    required this.pop,
    required this.scheme,
  });

  final ValueListenable<Problem?> problem;
  final Animation<double> pop;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: 1.08).animate(
        CurvedAnimation(
            parent: pop, curve: Curves.easeOut, reverseCurve: Curves.easeIn),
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
          child: Text(
            p?.prompt ?? '',
            key: ValueKey(p?.prompt),
            style: kTabularFigures.copyWith(
              fontSize: 52,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerField extends StatelessWidget {
  const _AnswerField({required this.input, required this.scheme});

  final ValueListenable<String> input;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 140),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.primary, width: 3)),
      ),
      child: ValueListenableBuilder<String>(
        valueListenable: input,
        builder: (context, text, _) => Text(
          text.isEmpty ? '?' : text,
          textAlign: TextAlign.center,
          style: kTabularFigures.copyWith(
            fontSize: 42,
            fontWeight: FontWeight.w700,
            color: text.isEmpty
                ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                : scheme.primary,
          ),
        ),
      ),
    );
  }
}
