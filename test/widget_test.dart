import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:zetamac/game/polynomial.dart';
import 'package:zetamac/game/problem.dart';
import 'package:zetamac/models/achievements.dart';
import 'package:zetamac/models/game_config.dart';
import 'package:zetamac/models/stats.dart';
import 'package:zetamac/screens/home_screen.dart';

void main() {
  testWidgets('home screen shows the title', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(store: SettingsStore(), stats: const StatsStore()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('zetamac'), findsOneWidget);
  });

  group('ProblemGenerator — arithmetic', () {
    final config = GameConfig.defaults();

    test('every operation yields a self-consistent answer', () {
      final gen = ProblemGenerator(config, seed: 7);
      for (var i = 0; i < 2000; i++) {
        final p = gen.next();
        final expected = switch (p.operation) {
          Operation.addition => p.left + p.right,
          Operation.subtraction => p.left - p.right,
          Operation.multiplication => p.left * p.right,
          Operation.division => p.left ~/ p.right,
          _ => p.answer,
        };
        expect(p.answer, expected, reason: p.prompt);
        expect(p.accepts(p.answer), isTrue, reason: p.prompt);
      }
    });

    test('subtraction is never negative and division is always whole', () {
      final gen = ProblemGenerator(config, seed: 42);
      for (var i = 0; i < 2000; i++) {
        final p = gen.next();
        if (p.operation == Operation.subtraction) {
          expect(p.answer >= 0, isTrue, reason: p.prompt);
        }
        if (p.operation == Operation.division) {
          expect(p.left % p.right, 0, reason: p.prompt);
          // The divisor must come from the small mulRangeA factor (≤ 12 by
          // default), never the large mulRangeB factor.
          expect(p.right >= config.mulRangeA.min, isTrue, reason: p.prompt);
          expect(p.right <= config.mulRangeA.max, isTrue, reason: p.prompt);
        }
      }
    });
  });

  group('ProblemGenerator — squares & roots', () {
    GameConfig only(Operation op, {int tolerance = 1}) {
      final defaults = GameConfig.defaults();
      return defaults.copyWith(
        enabled: {
          for (final o in Operation.values) o: o == op,
        },
        approxTolerance: tolerance,
      );
    }

    test('squares are exact n²', () {
      final gen = ProblemGenerator(only(Operation.square), seed: 1);
      for (var i = 0; i < 500; i++) {
        final p = gen.next();
        expect(p.answer, p.left * p.left, reason: p.prompt);
        expect(p.approximate, isFalse);
        expect(p.prompt.endsWith('²'), isTrue, reason: p.prompt);
      }
    });

    test('perfect roots are whole and exact', () {
      final gen = ProblemGenerator(only(Operation.perfectRoot), seed: 2);
      for (var i = 0; i < 500; i++) {
        final p = gen.next();
        expect(p.answer * p.answer, p.left, reason: p.prompt);
        expect(p.approximate, isFalse);
        expect(p.accepts(p.answer), isTrue);
        expect(p.accepts(p.answer + 1), isFalse);
      }
    });

    test('limits resolve to a non-negative whole number or infinity', () {
      final gen = ProblemGenerator(only(Operation.limit), seed: 5);
      var sawFinite = false;
      var sawInfinity = false;
      for (var i = 0; i < 1500; i++) {
        final p = gen.next();
        expect(p.operation, Operation.limit);
        expect(p.prompt.startsWith('lim'), isTrue, reason: p.prompt);
        if (p.answerIsInfinity) {
          sawInfinity = true;
          // No typed number is ever accepted for an infinite limit.
          expect(p.accepts(0), isFalse);
          expect(p.accepts(999), isFalse);
        } else {
          sawFinite = true;
          expect(p.answer >= 0, isTrue, reason: '${p.prompt} = ${p.answer}');
          expect(p.accepts(p.answer), isTrue);
          expect(p.accepts(p.answer + 1), isFalse);
        }
      }
      expect(sawFinite, isTrue);
      expect(sawInfinity, isTrue);
    });

    test('no infinite limits in submit-mode rounds (no ∞ key available)', () {
      final defaults = GameConfig.defaults();
      final config = defaults.copyWith(
        enabled: {
          for (final o in Operation.values)
            o: o == Operation.limit || o == Operation.approxRoot,
        },
      );
      expect(config.submitMode, isTrue);
      expect(config.infinityPossible, isFalse);
      final gen = ProblemGenerator(config, seed: 9);
      for (var i = 0; i < 1500; i++) {
        final p = gen.next();
        if (p.operation == Operation.limit) {
          expect(p.answerIsInfinity, isFalse, reason: p.prompt);
        }
      }
    });

    test('approx roots: radicand never a perfect square, tolerance honoured', () {
      final gen = ProblemGenerator(only(Operation.approxRoot, tolerance: 1),
          seed: 3);
      for (var i = 0; i < 500; i++) {
        final p = gen.next();
        expect(p.approximate, isTrue, reason: p.prompt);
        final r = sqrt(p.left).round();
        expect(r * r == p.left, isFalse,
            reason: 'radicand ${p.left} should not be a perfect square');
        // The true root rounds to the stored answer, and ±1 is accepted.
        expect(p.accepts(p.answer), isTrue);
        final low = p.answer - 1;
        final high = p.answer + 1;
        // Anything within 1.0 of the true root is accepted.
        expect(p.accepts(low) || (p.target - low).abs() > 1, isTrue);
        expect(p.accepts(high) || (high - p.target).abs() > 1, isTrue);
        // Something clearly far away is rejected.
        expect(p.accepts(p.answer + 5), isFalse);
      }
    });
  });

  group('SettingsStore', () {
    test('history append/read round-trips, newest first, per-duration filter',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = SettingsStore();
      await store.appendResult(GameResult(
        score: 10,
        durationSeconds: 60,
        modeLabel: '+−×÷',
        timestamp: DateTime(2026, 1, 1),
      ));
      await store.appendResult(GameResult(
        score: 20,
        durationSeconds: 120,
        modeLabel: 'squares',
        timestamp: DateTime(2026, 1, 2),
      ));
      await store.appendResult(GameResult(
        score: 30,
        durationSeconds: 60,
        modeLabel: '+−×÷',
        timestamp: DateTime(2026, 1, 3),
      ));

      final all = await store.history();
      expect(all.length, 3);
      expect(all.first.score, 30); // newest first

      final sixty = await store.history(durationSeconds: 60);
      expect(sixty.map((r) => r.score), [30, 10]);
    });

    test('prefs persist', () async {
      SharedPreferences.setMockInitialValues({});
      final store = SettingsStore();
      await store.savePrefs(const AppPrefs(
        themeMode: ThemeMode.dark,
        dynamicColor: true,
        soundOn: false,
        hapticsOn: false,
      ));
      final loaded = await store.loadPrefs();
      expect(loaded.themeMode, ThemeMode.dark);
      expect(loaded.dynamicColor, isTrue);
      expect(loaded.soundOn, isFalse);
      expect(loaded.hapticsOn, isFalse);
    });
  });

  group('StatsStore', () {
    test('records per-operation aggregates and weakest facts', () async {
      SharedPreferences.setMockInitialValues({});
      const stats = StatsStore();
      await stats.recordRound([
        AnswerEvent(
            op: Operation.multiplication,
            left: 12,
            right: 7,
            answer: 84,
            ms: 5000,
            correct: true),
        AnswerEvent(
            op: Operation.multiplication,
            left: 3,
            right: 4,
            answer: 12,
            ms: 1000,
            correct: true),
        AnswerEvent(
            op: Operation.addition,
            left: 2,
            right: 2,
            answer: 4,
            ms: 800,
            correct: true),
        AnswerEvent(
            op: Operation.addition,
            left: 5,
            right: 5,
            answer: 10,
            ms: 0,
            correct: false),
      ]);

      final ops = await stats.operationStats();
      expect(ops[Operation.multiplication]!.count, 2);
      expect(ops[Operation.multiplication]!.totalMs, 6000);
      expect(ops[Operation.addition]!.wrong, 1);
      // 1 correct, 1 wrong → 50% accuracy.
      expect(ops[Operation.addition]!.accuracy, 0.5);

      final weak = await stats.weakestFacts(5);
      // 12×7 (5s avg) is the slowest, so it comes first.
      expect(weak.first.left, 12);
      expect(weak.first.right, 7);
    });

    test('streak increments only once per day', () async {
      SharedPreferences.setMockInitialValues({});
      const stats = StatsStore();
      final first = await stats.registerPlayedToday();
      final again = await stats.registerPlayedToday();
      expect(first, 1);
      expect(again, 1); // same day, no double count
      expect(await stats.currentStreak(), 1);
      expect(await stats.bestStreak(), 1);
    });
  });

  group('WeakFactSource', () {
    test('only drillable ops, rebuilds a solvable problem', () {
      final facts = [
        FactStat(
            op: Operation.multiplication,
            left: 12,
            right: 7,
            answer: 84,
            count: 3,
            totalMs: 15000),
        FactStat(
            op: Operation.division,
            left: 56,
            right: 8,
            answer: 7,
            count: 2,
            totalMs: 6000),
        // Not drillable — must be filtered out.
        FactStat(
            op: Operation.approxRoot,
            left: 50,
            right: 0,
            answer: 7,
            count: 1,
            totalMs: 4000),
      ];
      final source = WeakFactSource(facts, seed: 1);
      expect(source.isEmpty, isFalse);
      for (var i = 0; i < 200; i++) {
        final p = source.next();
        expect(isDrillable(p.operation), isTrue);
        expect(p.accepts(p.answer), isTrue);
        expect(p.prompt.isNotEmpty, isTrue);
      }
    });

    test('is empty when no facts are drillable', () {
      final source = WeakFactSource([
        FactStat(
            op: Operation.limit, left: 3, right: 0, answer: 6, count: 1, totalMs: 9000),
      ]);
      expect(source.isEmpty, isTrue);
    });
  });

  group('Fractions', () {
    GameConfig fractionConfig(int precision) {
      final d = GameConfig.defaults();
      return d.copyWith(
        enabled: {for (final o in Operation.values) o: o == Operation.fraction},
        fractionPrecision: precision,
      );
    }

    test('generates decimal problems judged to the chosen precision', () {
      final config = fractionConfig(2);
      expect(config.decimalPossible, isTrue);
      final gen = ProblemGenerator(config, seed: 4);
      for (var i = 0; i < 500; i++) {
        final p = gen.next();
        expect(p.operation, Operation.fraction);
        expect(p.decimal, isTrue);
        expect(p.left % p.right == 0, isFalse); // never a whole number
        // The exact value rounded to 2 places is accepted.
        final exact = (p.answerValue * 100).round() / 100;
        expect(p.acceptsInput(exact.toStringAsFixed(2)), isTrue);
        // A clearly wrong value is rejected.
        expect(p.acceptsInput((exact + 0.1).toStringAsFixed(2)), isFalse);
      }
    });

    test('fraction and approx-root cannot share the decimal/= slot', () {
      final d = GameConfig.defaults();
      final both = d.copyWith(enabled: {
        for (final o in Operation.values)
          o: o == Operation.fraction || o == Operation.approxRoot,
      });
      // approxRoot forces submit mode, which takes the slot from decimals.
      expect(both.submitMode, isTrue);
      expect(both.decimalPossible, isFalse);
      // No fraction problems are generated when the . key isn't available.
      final gen = ProblemGenerator(both, seed: 2);
      for (var i = 0; i < 400; i++) {
        expect(gen.next().operation, isNot(Operation.fraction));
      }
    });
  });

  group('Polynomial', () {
    test('derivative of a x^n is a·n·x^(n-1); constants vanish', () {
      // 4x³ − 2x + 7  →  12x² − 2
      final f = Polynomial({3: 4, 1: -2, 0: 7});
      expect(f.derivative(), Polynomial({2: 12, 0: -2}));
    });

    test('parse is order-independent and matches canonically', () {
      final a = Polynomial.parse('12x²−2');
      final b = Polynomial.parse('−2+12x²');
      expect(a, isNotNull);
      expect(a, b); // same polynomial, different term order
      expect(a, Polynomial({2: 12, 0: -2}));
    });

    test('parse handles implicit and negative coefficients', () {
      expect(Polynomial.parse('x'), Polynomial({1: 1}));
      expect(Polynomial.parse('−x³'), Polynomial({3: -1}));
      expect(Polynomial.parse('x²+x'), Polynomial({2: 1, 1: 1}));
    });

    test('random derivatives round-trip through parse(format)', () {
      final rng = Random(11);
      for (var i = 0; i < 300; i++) {
        final f = Polynomial.random(rng);
        final df = f.derivative();
        // The formatted derivative must parse back to the same polynomial.
        expect(Polynomial.parse(df.format()), df, reason: df.format());
      }
    });
  });

  group('GameConfig.escalate', () {
    test('level 0 is unchanged, higher levels widen ranges', () {
      final base = GameConfig.defaults();
      expect(base.escalate(0).addRangeB.max, base.addRangeB.max);
      final hard = base.escalate(5);
      expect(hard.addRangeB.max, greaterThan(base.addRangeB.max));
      expect(hard.mulRangeB.max, greaterThan(base.mulRangeB.max));
      // mulRangeA is capped so times tables stay sane.
      expect(hard.mulRangeA.max, lessThanOrEqualTo(25));
    });
  });

  group('AchievementStore', () {
    test('unlocks once and only the satisfied ones', () async {
      SharedPreferences.setMockInitialValues({});
      const store = AchievementStore();

      final first = await store.registerOutcome(
        const AchievementContext(score: 55, streak: 1),
      );
      // score25 + score50 unlock; score100/streak3 do not.
      final ids = first.map((a) => a.id).toSet();
      expect(ids.contains('score25'), isTrue);
      expect(ids.contains('score50'), isTrue);
      expect(ids.contains('score100'), isFalse);

      // Replaying the same outcome unlocks nothing new.
      final again = await store.registerOutcome(
        const AchievementContext(score: 55, streak: 1),
      );
      expect(again, isEmpty);

      // A bigger score unlocks the next tier only.
      final third = await store.registerOutcome(
        const AchievementContext(score: 120),
      );
      expect(third.map((a) => a.id), ['score100']);

      expect((await store.unlocked()).contains('score50'), isTrue);
    });
  });
}
