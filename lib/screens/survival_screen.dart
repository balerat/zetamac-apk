import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/problem.dart';
import '../models/achievements.dart';
import '../models/game_config.dart';
import '../models/stats.dart';
import '../services/widget_sync.dart';
import '../theme.dart';
import '../widgets/keypad.dart';
import '../widgets/problem_display.dart';

/// Survival: 3 lives, a per-question timer that shrinks as you level up, and
/// numbers that grow harder. A wrong submit or a timeout costs a life.
class SurvivalScreen extends StatefulWidget {
  const SurvivalScreen({
    super.key,
    required this.config,
    required this.store,
    this.stats = const StatsStore(),
    this.prefs = const AppPrefs(),
  });

  final GameConfig config;
  final SettingsStore store;
  final StatsStore stats;
  final AppPrefs prefs;

  @override
  State<SurvivalScreen> createState() => _SurvivalScreenState();
}

class _SurvivalScreenState extends State<SurvivalScreen>
    with TickerProviderStateMixin {
  static const _maxLives = 3;
  static const _levelEvery = 5; // correct answers per difficulty step

  late ProblemGenerator _generator;
  final _problem = ValueNotifier<Problem?>(null);
  final _input = ValueNotifier<String>('');
  final _score = ValueNotifier<int>(0);
  final _lives = ValueNotifier<int>(_maxLives);
  final _questionMs = ValueNotifier<int>(0);

  Problem _current =
      const Problem(prompt: '', operation: Operation.addition, answer: 0);
  late final bool _submitMode;
  int _level = 0;
  int _correctSinceLevel = 0;
  Timer? _ticker;
  DateTime _shownAt = DateTime.now();
  final List<AnswerEvent> _events = [];
  bool _over = false;
  bool _newBest = false;
  int _best = 0;

  late final AnimationController _pop;
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _submitMode = widget.config.submitMode;
    _generator = ProblemGenerator(widget.config);
    _pop = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _shake = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 360));
    _nextProblem();
    const tick = Duration(milliseconds: 100);
    _ticker = Timer.periodic(tick, (_) {
      if (_over) return;
      final next = _questionMs.value - tick.inMilliseconds;
      if (next <= 0) {
        _questionMs.value = 0;
        _loseLife(timedOut: true);
      } else {
        _questionMs.value = next;
      }
    });
  }

  int get _budgetMs => max(3000, 8000 - _level * 500);

  void _nextProblem() {
    _current = _generator.next(_current);
    _problem.value = _current;
    _input.value = '';
    _questionMs.value = _budgetMs;
    _shownAt = DateTime.now();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pop.dispose();
    _shake.dispose();
    _problem.dispose();
    _input.dispose();
    _score.dispose();
    _lives.dispose();
    _questionMs.dispose();
    super.dispose();
  }

  void _log({required bool correct}) {
    _events.add(AnswerEvent(
      op: _current.operation,
      left: _current.left,
      right: _current.right,
      answer: _current.answer,
      ms: DateTime.now().difference(_shownAt).inMilliseconds,
      correct: correct,
    ));
  }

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
      _loseLife(timedOut: false);
    }
  }

  void _onInfinity() {
    if (_over) return;
    if (_current.answerIsInfinity) {
      _onCorrect();
    } else {
      _loseLife(timedOut: false);
    }
  }

  void _onCorrect() {
    _log(correct: true);
    if (widget.prefs.hapticsOn) HapticFeedback.selectionClick();
    _score.value++;
    _correctSinceLevel++;
    if (_correctSinceLevel >= _levelEvery) {
      _correctSinceLevel = 0;
      _level++;
      _generator = ProblemGenerator(widget.config.escalate(_level));
    }
    _pop.forward(from: 0);
    _nextProblem();
  }

  void _loseLife({required bool timedOut}) {
    if (_over) return;
    if (!timedOut) _log(correct: false);
    if (widget.prefs.hapticsOn) HapticFeedback.heavyImpact();
    _shake.forward(from: 0);
    _lives.value = _lives.value - 1;
    if (_lives.value <= 0) {
      _end();
    } else {
      _nextProblem();
    }
  }

  Future<void> _end() async {
    if (_over) return;
    _over = true;
    _ticker?.cancel();
    await widget.stats.recordRound(_events);
    await widget.stats.registerPlayedToday();
    await WidgetSync.updateStreak(await widget.stats.currentStreak());
    await const AchievementStore()
        .registerOutcome(AchievementContext(survivalScore: _score.value));
    final isBest = await widget.store.recordSurvival(_score.value);
    final best = await widget.store.survivalBest();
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
        title: const Text('End survival?'),
        content: const Text('Your run will end here.'),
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
                        _LivesRow(lives: _lives, scheme: scheme),
                        const Spacer(),
                        _ScoreChip(score: _score, scheme: scheme),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _QuestionBar(
                      questionMs: _questionMs,
                      budgetMs: _budgetMs,
                      scheme: scheme,
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ProblemDisplay(
                              problem: _problem, pop: _pop, fontSize: 52),
                          const SizedBox(height: 24),
                          _AnswerField(
                              input: _input, shake: _shake, scheme: scheme),
                        ],
                      ),
                    ),
                  ),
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
              Icon(Icons.shield_moon_rounded, size: 64, color: scheme.primary),
              const SizedBox(height: 12),
              Text('Game over',
                  style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface)),
              const SizedBox(height: 16),
              Text('${_score.value}',
                  style: kTabularFigures.copyWith(
                      fontSize: 80,
                      fontWeight: FontWeight.w800,
                      color: scheme.primary,
                      height: 1)),
              Text('answered', style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Text(_newBest ? 'New best!' : 'Best: $_best',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _newBest ? scheme.tertiary : scheme.onSurfaceVariant)),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => SurvivalScreen(
                        config: widget.config,
                        store: widget.store,
                        stats: widget.stats,
                        prefs: widget.prefs,
                      ),
                    ),
                  ),
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 18)),
                  child: const Text('Try again'),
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

class _LivesRow extends StatelessWidget {
  const _LivesRow({required this.lives, required this.scheme});
  final ValueListenable<int> lives;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: lives,
      builder: (context, n, _) => Row(
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Icon(
                i < n ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                size: 22,
                color: i < n ? scheme.error : scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _QuestionBar extends StatelessWidget {
  const _QuestionBar({
    required this.questionMs,
    required this.budgetMs,
    required this.scheme,
  });
  final ValueListenable<int> questionMs;
  final int budgetMs;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ValueListenableBuilder<int>(
        valueListenable: questionMs,
        builder: (context, ms, _) {
          final frac = (ms / budgetMs).clamp(0.0, 1.0);
          return LinearProgressIndicator(
            value: frac,
            minHeight: 6,
            backgroundColor: scheme.surfaceContainerHighest,
            color: frac < 0.3 ? scheme.error : scheme.primary,
          );
        },
      ),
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

class _AnswerField extends StatelessWidget {
  const _AnswerField(
      {required this.input, required this.shake, required this.scheme});
  final ValueListenable<String> input;
  final Animation<double> shake;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final field = Container(
      constraints: const BoxConstraints(minWidth: 140),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.primary, width: 3)),
      ),
      child: ValueListenableBuilder<String>(
        valueListenable: input,
        builder: (context, text, _) => Text(
          text.isEmpty ? '?' : text,
          textAlign: TextAlign.center,
          style: kTabularFigures.copyWith(
            fontSize: 44,
            fontWeight: FontWeight.w700,
            color: text.isEmpty
                ? scheme.onSurfaceVariant.withValues(alpha: 0.4)
                : scheme.primary,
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
