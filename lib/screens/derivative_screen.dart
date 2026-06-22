import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/polynomial.dart';
import '../models/game_config.dart';
import '../theme.dart';
import '../widgets/expression_builder.dart';

/// Derivative practice: a polynomial f(x) is shown and you build f'(x) from
/// tiles. Correctness is a canonical comparison, so term order doesn't matter.
class DerivativeScreen extends StatefulWidget {
  const DerivativeScreen({
    super.key,
    required this.store,
    this.prefs = const AppPrefs(),
    this.durationSeconds = 120,
  });

  final SettingsStore store;
  final AppPrefs prefs;
  final int durationSeconds;

  @override
  State<DerivativeScreen> createState() => _DerivativeScreenState();
}

class _DerivativeScreenState extends State<DerivativeScreen>
    with TickerProviderStateMixin {
  final _rng = Random();
  final _expr = ValueNotifier<String>('');
  final _score = ValueNotifier<int>(0);
  late final ValueNotifier<int> _remainingMs;

  Polynomial _f = Polynomial({1: 1});
  Polynomial _df = Polynomial({0: 1});
  Timer? _ticker;
  bool _over = false;
  bool _newBest = false;
  int _best = 0;

  late final AnimationController _pop;
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _remainingMs = ValueNotifier<int>(widget.durationSeconds * 1000);
    _pop = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _shake = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 360));
    _newProblem();
    const tick = Duration(milliseconds: 100);
    _ticker = Timer.periodic(tick, (_) {
      final next = _remainingMs.value - tick.inMilliseconds;
      if (next <= 0) {
        _remainingMs.value = 0;
        _end();
      } else {
        _remainingMs.value = next;
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pop.dispose();
    _shake.dispose();
    _expr.dispose();
    _score.dispose();
    _remainingMs.dispose();
    super.dispose();
  }

  void _newProblem() {
    _f = Polynomial.random(_rng);
    _df = _f.derivative();
    _expr.value = '';
  }

  void _append(String t) {
    if (_over) return;
    if (_expr.value.length >= 20) return;
    _expr.value += t;
  }

  void _backspace() {
    if (_expr.value.isEmpty) return;
    _expr.value = _expr.value.substring(0, _expr.value.length - 1);
  }

  void _clear() => _expr.value = '';

  void _check() {
    if (_over) return;
    final poly = Polynomial.parse(_expr.value);
    if (poly != null && poly == _df) {
      if (widget.prefs.hapticsOn) HapticFeedback.selectionClick();
      _score.value++;
      _pop.forward(from: 0);
      _newProblem();
    } else {
      if (widget.prefs.hapticsOn) HapticFeedback.heavyImpact();
      _shake.forward(from: 0);
    }
  }

  Future<void> _end() async {
    if (_over) return;
    _over = true;
    _ticker?.cancel();
    final isBest = await widget.store.recordDerivative(_score.value);
    final best = await widget.store.derivativeBest();
    if (!mounted) return;
    setState(() {
      _newBest = isBest;
      _best = best;
    });
  }

  Future<void> _attemptQuit() async {
    if (_over) {
      Navigator.of(context).pop();
      return;
    }
    final navigator = Navigator.of(context);
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End practice?'),
        content: const Text('Your progress will be lost.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep going')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('End')),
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
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                    child: Row(
                      children: [
                        IconButton(
                            onPressed: _attemptQuit,
                            icon: const Icon(Icons.close)),
                        const Spacer(),
                        _Clock(remainingMs: _remainingMs, scheme: scheme),
                        const Spacer(),
                        _ScoreChip(score: _score, scheme: scheme),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // f(x)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ScaleTransition(
                      scale: Tween(begin: 1.0, end: 1.06).animate(
                        CurvedAnimation(parent: _pop, curve: Curves.easeOut),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          "f(x) = ${_f.format()}",
                          style: kTabularFigures.copyWith(
                            fontSize: 34,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  // f'(x) = built expression
                  _DerivField(expr: _expr, shake: _shake, scheme: scheme),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ExpressionBuilder(
                      onAppend: _append,
                      onBackspace: _backspace,
                      hapticsOn: widget.prefs.hapticsOn,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Row(
                      children: [
                        OutlinedButton(
                          onPressed: _clear,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 16),
                            shape: const StadiumBorder(),
                          ),
                          child: const Text('Clear'),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: _check,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            child: const Text('Check'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_over) _gameOver(scheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gameOver(ColorScheme scheme) {
    return Positioned.fill(
      child: Container(
        color: scheme.surface.withValues(alpha: 0.96),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.functions_rounded, size: 64, color: scheme.primary),
              const SizedBox(height: 12),
              Text('Time!',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface)),
              const SizedBox(height: 8),
              Text('${_score.value}',
                  style: kTabularFigures.copyWith(
                      fontSize: 80,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                      height: 1)),
              Text('derivatives', style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Text(_newBest ? 'New best!' : 'Best: $_best',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _newBest
                          ? scheme.tertiary
                          : scheme.onSurfaceVariant)),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => DerivativeScreen(
                        store: widget.store,
                        prefs: widget.prefs,
                        durationSeconds: widget.durationSeconds,
                      ),
                    ),
                  ),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 18)),
                  child: const Text('Again'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: const StadiumBorder()),
                  child: const Text('Home'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DerivField extends StatelessWidget {
  const _DerivField(
      {required this.expr, required this.shake, required this.scheme});

  final ValueListenable<String> expr;
  final Animation<double> shake;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final field = Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary, width: 2),
      ),
      child: ValueListenableBuilder<String>(
        valueListenable: expr,
        builder: (context, text, _) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            "f′(x) = ${text.isEmpty ? '?' : text}",
            style: kTabularFigures.copyWith(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: text.isEmpty
                  ? scheme.onSurfaceVariant.withValues(alpha: 0.5)
                  : scheme.primary,
            ),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: shake,
      builder: (context, child) {
        final t = shake.value;
        final dx = t == 0 ? 0.0 : sin(t * pi * 4) * 12 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: field,
    );
  }
}

class _Clock extends StatelessWidget {
  const _Clock({required this.remainingMs, required this.scheme});
  final ValueListenable<int> remainingMs;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: remainingMs,
      builder: (context, ms, _) {
        final s = (ms / 1000).ceil();
        final low = ms <= 10000;
        return Text(
          '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
          style: kTabularFigures.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: low ? scheme.error : scheme.primary,
          ),
        );
      },
    );
  }
}

class _ScoreChip extends StatelessWidget {
  const _ScoreChip({required this.score, required this.scheme});
  final ValueListenable<int> score;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: ValueListenableBuilder<int>(
        valueListenable: score,
        builder: (context, value, _) => Text('$value',
            style: kTabularFigures.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: scheme.onPrimaryContainer)),
      ),
    );
  }
}
