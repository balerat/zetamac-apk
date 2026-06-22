import 'dart:math';

import '../models/game_config.dart';

/// A single question and its answer.
///
/// Binary problems (`a + b`) keep [left]/[right]; unary ones (`n²`, `√k`) leave
/// [right] at zero and rely on the precomputed [prompt]. Approximate problems
/// (`√k` for non-perfect k) carry a real [target] and a [tolerance] so a range
/// of integer estimates can be accepted.
class Problem {
  const Problem({
    required this.prompt,
    required this.operation,
    required this.answer,
    this.left = 0,
    this.right = 0,
    this.approximate = false,
    this.target = 0,
    this.tolerance = 0,
    this.answerIsInfinity = false,
    this.decimal = false,
    this.answerValue = 0,
    this.precision = 0,
  });

  /// Rendered question, e.g. "12 × 7", "13²", or "√50".
  final String prompt;
  final Operation operation;

  /// The exact answer (for approximate problems, the nearest integer to root).
  final int answer;

  final int left;
  final int right;

  final bool approximate;

  /// The true (possibly irrational) value an approximate answer is judged
  /// against — e.g. sqrt(50) ≈ 7.07.
  final double target;
  final int tolerance;

  /// The answer is +∞ — confirmed with the ∞ key, never a typed number.
  final bool answerIsInfinity;

  /// The answer is a decimal (fraction mode); judged to [precision] places.
  final bool decimal;
  final double answerValue;
  final int precision;

  /// Whether a typed integer [input] should be accepted. Always false for an
  /// infinite limit (use the ∞ key instead).
  bool accepts(int input) {
    if (answerIsInfinity) return false;
    return approximate ? (input - target).abs() <= tolerance : input == answer;
  }

  /// Whether the raw keypad [text] should be accepted. Handles decimals
  /// (fraction mode) as well as the integer cases above.
  bool acceptsInput(String text) {
    if (answerIsInfinity) return false;
    if (decimal) {
      final v = double.tryParse(text);
      if (v == null) return false;
      // Accept when the input matches the true value rounded to `precision`
      // places — robust against floating-point boundary noise.
      final scale = pow(10, precision).toDouble();
      return (v * scale).roundToDouble() == (answerValue * scale).roundToDouble();
    }
    final v = int.tryParse(text);
    return v != null && accepts(v);
  }
}

/// Anything that can supply the next problem to a play screen. Lets the same
/// screens run either random rounds ([ProblemGenerator]) or targeted drills
/// (`WeakFactSource` in stats.dart).
abstract class ProblemSource {
  Problem next([Problem? previous]);
}

/// Generates random problems from a [GameConfig], mirroring zetamac's logic:
/// subtraction and division are produced by reversing an addition or
/// multiplication so answers stay whole and non-negative.
class ProblemGenerator implements ProblemSource {
  ProblemGenerator(this.config, {int? seed}) : _rng = Random(seed) {
    _active = Operation.values.where((op) {
      if (config.enabled[op] != true) return false;
      // Fractions need a `.` key; if the round is in submit mode that slot is
      // taken by `=`, so drop fractions to keep every problem answerable.
      if (op == Operation.fraction && !config.decimalPossible) return false;
      return true;
    }).toList();
    if (_active.isEmpty) _active = [Operation.addition];
  }

  final GameConfig config;
  final Random _rng;
  late final List<Operation> _active;

  int _inRange(IntRange r) => r.min + _rng.nextInt(max(1, r.max - r.min + 1));

  /// Produces a fresh problem, avoiding repeating [previous] back to back when
  /// more than one variety is possible.
  @override
  Problem next([Problem? previous]) {
    Problem problem;
    var attempts = 0;
    do {
      problem = _generate();
      attempts++;
    } while (previous != null &&
        attempts < 8 &&
        problem.prompt == previous.prompt);
    return problem;
  }

  Problem _generate() {
    final op = _active[_rng.nextInt(_active.length)];
    switch (op) {
      case Operation.addition:
        final a = _inRange(config.addRangeA);
        final b = _inRange(config.addRangeB);
        return Problem(
          prompt: '$a ${op.symbol} $b',
          operation: op,
          answer: a + b,
          left: a,
          right: b,
        );
      case Operation.subtraction:
        // a + b = sum, then ask sum - b = a (never negative).
        final a = _inRange(config.addRangeA);
        final b = _inRange(config.addRangeB);
        return Problem(
          prompt: '${a + b} ${op.symbol} $b',
          operation: op,
          answer: a,
          left: a + b,
          right: b,
        );
      case Operation.multiplication:
        final a = _inRange(config.mulRangeA);
        final b = _inRange(config.mulRangeB);
        return Problem(
          prompt: '$a ${op.symbol} $b',
          operation: op,
          answer: a * b,
          left: a,
          right: b,
        );
      case Operation.division:
        // a * b = product, then ask product ÷ a = b. We divide by `a` (the
        // mulRangeA factor, ≤ 12 by default) so the divisor is always small —
        // never the large mulRangeB factor.
        var a = _inRange(config.mulRangeA);
        if (a == 0) a = 1; // guard against a zero divisor
        final b = _inRange(config.mulRangeB);
        return Problem(
          prompt: '${a * b} ${op.symbol} $a',
          operation: op,
          answer: b,
          left: a * b,
          right: a,
        );
      case Operation.square:
        final n = _inRange(config.rootRange);
        return Problem(
          prompt: '$n²',
          operation: op,
          answer: n * n,
          left: n,
        );
      case Operation.perfectRoot:
        final n = _inRange(config.rootRange);
        return Problem(
          prompt: '√${n * n}',
          operation: op,
          answer: n,
          left: n * n,
        );
      case Operation.approxRoot:
        final k = _nonSquare(config.radicandRange);
        final target = sqrt(k);
        return Problem(
          prompt: '√$k',
          operation: op,
          answer: target.round(),
          left: k,
          approximate: true,
          target: target,
          tolerance: config.approxTolerance,
        );
      case Operation.limit:
        return _limit();
      case Operation.fraction:
        // a / b with a non-terminating-or-not whole result, judged as a decimal.
        final b = max(2, _inRange(config.fractionRange));
        var a = _inRange(config.fractionRange);
        if (a % b == 0) a += 1; // ensure it isn't a whole number
        return Problem(
          prompt: '$a ∕ $b',
          operation: op,
          answer: 0,
          left: a,
          right: b,
          decimal: true,
          answerValue: a / b,
          precision: config.fractionPrecision,
        );
    }
  }

  /// Builds a limit. Most evaluate to a non-negative whole number (typed on the
  /// keypad); when infinity is allowed, some diverge to +∞ (answered with the
  /// ∞ key). Infinity problems are skipped in submit-mode rounds, which have no
  /// room on the keypad for an ∞ key.
  Problem _limit() {
    final r = config.limitRange;
    // ∞ shares the keypad slot with `=`/`.`, so only offer infinite limits when
    // that slot is free (matches GameConfig.infinityPossible).
    final allowInfinity = !config.submitMode && !config.fractionsEnabled;
    final kinds = allowInfinity ? 5 : 3;
    switch (_rng.nextInt(kinds)) {
      case 3:
        // Even-power blow-up: lim x→a c/(x−a)² = +∞.
        final a = _inRange(r);
        final c = max(1, _inRange(r));
        return Problem(
          prompt: 'lim x→$a  $c/(x − $a)²',
          operation: Operation.limit,
          answer: 0,
          left: a,
          answerIsInfinity: true,
        );
      case 4:
        // Growth at infinity: lim x→∞ (a·x² + c) = +∞.
        final a = max(2, _inRange(r));
        final c = _inRange(r);
        return Problem(
          prompt: 'lim x→∞  (${a}x² + $c)',
          operation: Operation.limit,
          answer: 0,
          answerIsInfinity: true,
        );
      case 0:
        // Continuous linear: lim x→a (m·x + c) = m·a + c.
        final a = _inRange(r);
        final m = max(1, _inRange(r));
        final c = _inRange(r);
        final coeff = m == 1 ? 'x' : '${m}x';
        return Problem(
          prompt: 'lim x→$a  ($coeff + $c)',
          operation: Operation.limit,
          answer: m * a + c,
          left: a,
        );
      case 1:
        // Difference of squares 0/0: lim x→a (x² − a²)/(x − a) = 2a.
        final a = _inRange(r);
        return Problem(
          prompt: 'lim x→$a  (x² − ${a * a})/(x − $a)',
          operation: Operation.limit,
          answer: 2 * a,
          left: a,
        );
      default:
        // Factorable 0/0: (x−a)(x−b)/(x−a) → x−b, evaluated at a gives a−b.
        // Order so a ≥ b, keeping the answer non-negative.
        var a = _inRange(r);
        var b = _inRange(r);
        if (a < b) {
          final t = a;
          a = b;
          b = t;
        }
        final s = a + b; // sum
        final p = a * b; // product
        return Problem(
          prompt: 'lim x→$a  (x² − ${s}x + $p)/(x − $a)',
          operation: Operation.limit,
          answer: a - b,
          left: a,
        );
    }
  }

  /// Picks a value in [r] that is not a perfect square, so the root is genuinely
  /// an estimate. Falls back after a few tries to avoid looping on tiny ranges.
  int _nonSquare(IntRange r) {
    for (var i = 0; i < 12; i++) {
      final k = _inRange(r);
      final root = sqrt(k).round();
      if (root * root != k) return k;
    }
    // Degenerate range (e.g. all perfect squares): nudge off the square.
    return _inRange(r) + 1;
  }
}
