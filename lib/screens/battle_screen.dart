import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/battle.dart';
import '../game/problem.dart';
import '../models/achievements.dart';
import '../models/game_config.dart';
import '../theme.dart';
import '../widgets/keypad.dart';
import '../widgets/problem_display.dart';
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
  final _skips = ValueNotifier<int>(kSkipCharges);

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
    _skips.dispose();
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
    if (_current.acceptsInput(text)) _onCorrect();
  }

  void _onBackspace() {
    if (_input.value.isEmpty) return;
    _input.value = _input.value.substring(0, _input.value.length - 1);
  }

  void _onDecimal() {
    if (_over) return;
    var text = _input.value;
    if (text.contains('.')) return;
    if (text.isEmpty) text = '0';
    _input.value = '$text.';
  }

  void _onSubmit() {
    if (_over) return;
    if (_current.acceptsInput(_input.value)) {
      _onCorrect();
    } else {
      _reject();
    }
  }

  void _onInfinity() {
    if (_over) return;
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

  // ── Combat ─────────────────────────────────────────────────────────────
  void _onCorrect() {
    if (_over) return;
    _hits++;
    final fast = DateTime.now().difference(_shownAt) <= kFastAnswer;
    _combo.value++;
    if (_combo.value > _bestCombo) _bestCombo = _combo.value;

    final dmg = battleDamage(combo: _combo.value, fast: fast);
    _hitFoe(dmg, HapticFeedback.selectionClick);

    _advanceProblem();
    _restartComboTimer();
  }

  void _advanceProblem() {
    _current = _generator.next(_current);
    _problem.value = _current;
    _input.value = '';
    _shownAt = DateTime.now();
  }

  /// Deals [dmg] to the opponent with the hit feedback, and ends on a KO.
  void _hitFoe(int dmg, [void Function()? haptic]) {
    _opponent.takeDamage(dmg);
    _lastHit.value = dmg;
    _foeFlash.forward(from: 0);
    _pop.forward(from: 0);
    if (widget.prefs.hapticsOn) (haptic ?? HapticFeedback.selectionClick)();
    if (_opponent.hp.value <= 0) _end(won: true);
  }

  // ── Power-ups ──────────────────────────────────────────────────────────
  /// Skip the current problem (keeps your combo). Limited charges per match.
  void _useSkip() {
    if (_over || _skips.value <= 0) return;
    _skips.value = _skips.value - 1;
    if (widget.prefs.hapticsOn) HapticFeedback.selectionClick();
    _advanceProblem();
    _restartComboTimer();
  }

  /// Unleash a big hit once the combo is charged; consumes the combo.
  void _useSpecial() {
    if (_over || _combo.value < kSpecialComboThreshold) return;
    _combo.value = 0;
    _comboTimer?.cancel();
    _hitFoe(kSpecialDamage, HapticFeedback.heavyImpact);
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
    final unlocked = await const AchievementStore().registerOutcome(
      AchievementContext(
        combo: _bestCombo,
        hardWin: won && widget.difficulty == BattleDifficulty.hard,
      ),
    );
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
          unlocked: unlocked,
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
                      ProblemDisplay(problem: _problem, pop: _pop, fontSize: 52),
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
              // ── Power-ups ────────────────────────────────────────────
              if (widget.prefs.powerUpsOn)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: _PowerUpBar(
                    skips: _skips,
                    combo: _combo,
                    onSkip: _useSkip,
                    onSpecial: _useSpecial,
                    scheme: scheme,
                  ),
                ),
              // ── Keypad ───────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Keypad(
                  onDigit: _onDigit,
                  onBackspace: _onBackspace,
                  onSubmit: _submitMode ? _onSubmit : null,
                  onInfinity:
                      widget.config.infinityPossible ? _onInfinity : null,
                  onDecimal:
                      widget.config.decimalPossible ? _onDecimal : null,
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

class _PowerUpBar extends StatelessWidget {
  const _PowerUpBar({
    required this.skips,
    required this.combo,
    required this.onSkip,
    required this.onSpecial,
    required this.scheme,
  });

  final ValueListenable<int> skips;
  final ValueListenable<int> combo;
  final VoidCallback onSkip;
  final VoidCallback onSpecial;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ValueListenableBuilder<int>(
            valueListenable: skips,
            builder: (context, n, _) => FilledButton.tonalIcon(
              onPressed: n > 0 ? onSkip : null,
              icon: const Icon(Icons.skip_next_rounded, size: 20),
              label: Text('Skip ×$n'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ValueListenableBuilder<int>(
            valueListenable: combo,
            builder: (context, c, _) {
              final ready = c >= kSpecialComboThreshold;
              return FilledButton.icon(
                onPressed: ready ? onSpecial : null,
                icon: const Icon(Icons.bolt_rounded, size: 20),
                label: Text(ready ? 'Special!' : 'Special'),
                style: FilledButton.styleFrom(
                  backgroundColor: ready ? scheme.tertiary : null,
                  foregroundColor: ready ? scheme.onTertiary : null,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              );
            },
          ),
        ),
      ],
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
