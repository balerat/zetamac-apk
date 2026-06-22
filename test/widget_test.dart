import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:zetamac/game/problem.dart';
import 'package:zetamac/models/game_config.dart';
import 'package:zetamac/screens/home_screen.dart';

void main() {
  testWidgets('home screen shows the title', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(store: SettingsStore())),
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
}
