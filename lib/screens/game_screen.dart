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
import 'results_screen.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.config,
    required this.store,
    this.stats = const StatsStore(),
    this.prefs = const AppPrefs(),
    this.source,
  });

  final GameConfig config;
  final SettingsStore store;
  final StatsStore stats;
  final AppPrefs prefs;

  /// Optional problem source. Defaults to a random [ProblemGenerator]; a drill
  /// passes a `WeakFactSource` instead.
  final ProblemSource? source;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with TickerProviderStateMixin {
  late final ProblemSource _generator;

  // Each piece of mutable state is its own notifier so a keystroke repaints
  // ONLY the answer field — not the keypad, the problem, or the timer. The
  // keypad is built exactly once and never rebuilds, which is what makes typing
  // feel instant.
  final _problem = ValueNotifier<Problem?>(null);
  final _input = ValueNotifier<String>('');
  final _score = ValueNotifier<int>(0);
  late final ValueNotifier<int> _remainingMs;

  Problem _current =
      const Problem(prompt: '', operation: Operation.addition, answer: 0);
  Timer? _ticker;
  bool _finished = false;

  // Per-answer stats, collected in memory and flushed once at round end.
  final List<AnswerEvent> _events = [];
  DateTime _shownAt = DateTime.now();

  /// When the round contains an approximate operation, answers are confirmed
  /// with the `=` key instead of auto-advancing on an exact match.
  late final bool _submitMode;

  // Drives the "correct!" pop on the problem card.
  late final AnimationController _popController;
  // Drives the shake on a rejected answer (submit mode only).
  late final AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    _submitMode = widget.config.submitMode;
    _generator = widget.source ?? ProblemGenerator(widget.config);
    _current = _generator.next();
    _problem.value = _current;
    _shownAt = DateTime.now();
    _remainingMs = ValueNotifier<int>(widget.config.durationSeconds * 1000);
    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _start();
  }

  void _start() {
    const tick = Duration(milliseconds: 100);
    _ticker = Timer.periodic(tick, (_) {
      final next = _remainingMs.value - tick.inMilliseconds;
      if (next <= 0) {
        _remainingMs.value = 0;
        _finish();
      } else {
        _remainingMs.value = next;
      }
    });
  }

  Future<void> _finish() async {
    if (_finished) return;
    _finished = true;
    _ticker?.cancel();
    if (widget.prefs.hapticsOn) HapticFeedback.mediumImpact();
    await widget.stats.recordRound(_events);
    await widget.stats.registerPlayedToday();
    final streak = await widget.stats.currentStreak();
    await WidgetSync.updateStreak(streak);
    final unlocked = await const AchievementStore().registerOutcome(
      AchievementContext(score: _score.value, streak: streak),
    );
    await widget.store.appendResult(GameResult(
      score: _score.value,
      durationSeconds: widget.config.durationSeconds,
      modeLabel: widget.config.modeLabel,
      timestamp: DateTime.now(),
    ));
    final isRecord =
        await widget.store.recordScore(widget.config.durationSeconds, _score.value);
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultsScreen(
          score: _score.value,
          durationSeconds: widget.config.durationSeconds,
          isRecord: isRecord,
          config: widget.config,
          store: widget.store,
          prefs: widget.prefs,
          unlocked: unlocked,
        ),
      ),
    );
  }

  void _onDigit(int n) {
    if (_finished) return;
    var text = _input.value;
    if (text.length >= 7) return; // runaway guard
    if (text == '0') text = ''; // no leading zeros
    text += '$n';
    _input.value = text;

    // In submit mode several estimates are valid, so we wait for the = key.
    if (_submitMode) return;
    if (_current.acceptsInput(text)) _onCorrect();
  }

  void _onBackspace() {
    if (_input.value.isEmpty) return;
    _input.value = _input.value.substring(0, _input.value.length - 1);
  }

  void _onDecimal() {
    if (_finished) return;
    var text = _input.value;
    if (text.contains('.')) return;
    if (text.isEmpty) text = '0';
    _input.value = '$text.';
  }

  void _onSubmit() {
    if (_finished) return;
    if (_current.acceptsInput(_input.value)) {
      _onCorrect();
    } else {
      _reject();
    }
  }

  void _onInfinity() {
    if (_finished) return;
    if (_current.answerIsInfinity) {
      _onCorrect();
    } else {
      _reject();
    }
  }

  void _reject() {
    _log(correct: false);
    if (widget.prefs.hapticsOn) HapticFeedback.heavyImpact();
    _shakeController.forward(from: 0);
    _input.value = '';
  }

  void _onCorrect() {
    _log(correct: true);
    if (widget.prefs.hapticsOn) HapticFeedback.selectionClick();
    _score.value++;
    _current = _generator.next(_current);
    _problem.value = _current;
    _input.value = '';
    _shownAt = DateTime.now();
    _popController.forward(from: 0);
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

  @override
  void dispose() {
    _ticker?.cancel();
    _popController.dispose();
    _shakeController.dispose();
    _problem.dispose();
    _input.dispose();
    _score.dispose();
    _remainingMs.dispose();
    super.dispose();
  }

  Future<bool> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End round?'),
        content: const Text('Your progress for this round will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End'),
          ),
        ],
      ),
    );
    return quit ?? false;
  }

  Future<void> _attemptQuit() async {
    final navigator = Navigator.of(context);
    if (await _confirmQuit() && mounted) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalMs = widget.config.durationSeconds * 1000;
    final zen = widget.prefs.zenMode;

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
              // ── Top bar: timer + score (hidden in zen mode) ──────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _attemptQuit,
                      icon: const Icon(Icons.close),
                    ),
                    const Spacer(),
                    if (!zen) ...[
                      _TimerClock(remainingMs: _remainingMs, scheme: scheme),
                      const Spacer(),
                      _ScoreChip(score: _score, scheme: scheme),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // ── Timer bar (hidden in zen mode) ───────────────────────
              if (!zen)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _TimerBar(
                    remainingMs: _remainingMs,
                    totalMs: totalMs,
                    scheme: scheme,
                  ),
                ),
              // ── Problem + answer ─────────────────────────────────────
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ProblemDisplay(
                        problem: _problem,
                        pop: _popController,
                        fontSize: 56,
                      ),
                      const SizedBox(height: 28),
                      _AnswerField(
                        input: _input,
                        shake: _shakeController,
                        scheme: scheme,
                      ),
                      if (_submitMode) ...[
                        const SizedBox(height: 12),
                        Text(
                          'within ±${widget.config.approxTolerance} · press = to submit',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // ── Keypad (built once, never rebuilds) ──────────────────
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

/// Monospaced m:ss clock, repaints ~10×/s independently of everything else.
class _TimerClock extends StatelessWidget {
  const _TimerClock({required this.remainingMs, required this.scheme});

  final ValueListenable<int> remainingMs;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: remainingMs,
      builder: (context, ms, _) {
        final seconds = (ms / 1000).ceil();
        final low = ms <= 10000;
        final m = seconds ~/ 60;
        final s = seconds % 60;
        return Text(
          '$m:${s.toString().padLeft(2, '0')}',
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

class _TimerBar extends StatelessWidget {
  const _TimerBar({
    required this.remainingMs,
    required this.totalMs,
    required this.scheme,
  });

  final ValueListenable<int> remainingMs;
  final int totalMs;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ValueListenableBuilder<int>(
        valueListenable: remainingMs,
        builder: (context, ms, _) {
          final low = ms <= 10000;
          return LinearProgressIndicator(
            value: (ms / totalMs).clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: scheme.surfaceContainerHighest,
            color: low ? scheme.error : scheme.primary,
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
        builder: (context, value, _) => Text(
          '$value',
          style: kTabularFigures.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: scheme.onPrimaryContainer,
          ),
        ),
      ),
    );
  }
}

class _AnswerField extends StatelessWidget {
  const _AnswerField({
    required this.input,
    required this.shake,
    required this.scheme,
  });

  final ValueListenable<String> input;
  final Animation<double> shake;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final field = Container(
      constraints: const BoxConstraints(minWidth: 140),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: scheme.primary, width: 3),
        ),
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

    // A damped horizontal wobble when an answer is rejected.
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
