import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// How aggressively the bot opponent attacks.
enum BattleDifficulty { easy, medium, hard }

extension BattleDifficultyInfo on BattleDifficulty {
  String get label => switch (this) {
        BattleDifficulty.easy => 'Easy',
        BattleDifficulty.medium => 'Medium',
        BattleDifficulty.hard => 'Hard',
      };

  /// Average milliseconds between the bot's attacks.
  int get attackIntervalMs => switch (this) {
        BattleDifficulty.easy => 3500,
        BattleDifficulty.medium => 2600,
        BattleDifficulty.hard => 1900,
      };

  /// Damage dealt to the player per bot attack.
  int get attackDamage => switch (this) {
        BattleDifficulty.easy => 7,
        BattleDifficulty.medium => 9,
        BattleDifficulty.hard => 11,
      };
}

/// An opponent in a battle. The bot implementation lives below; a future
/// network opponent could implement the same surface so the battle screen
/// never needs to know which it's fighting.
///
/// Damage flows in two directions:
///  - the player hits the opponent via [takeDamage];
///  - the opponent hits the player by invoking [onAttack].
abstract class Opponent {
  /// Called when the opponent lands a hit on the player.
  void Function(int damage)? onAttack;

  String get name;
  int get maxHp;
  ValueListenable<int> get hp;

  /// Begin attacking.
  void start();

  /// Apply [amount] damage dealt by the player.
  void takeDamage(int amount);

  void dispose();
}

/// A timer-driven bot. It attacks on a jittered interval set by [difficulty].
class BotOpponent extends Opponent {
  BotOpponent({
    required this.difficulty,
    this.maxHp = 100,
    this.name = 'Bot',
    int? seed,
  })  : _hp = ValueNotifier<int>(maxHp),
        _rng = Random(seed);

  final BattleDifficulty difficulty;

  @override
  final int maxHp;

  @override
  final String name;

  final ValueNotifier<int> _hp;
  final Random _rng;
  Timer? _timer;
  bool _stopped = false;

  @override
  ValueListenable<int> get hp => _hp;

  @override
  void start() => _schedule();

  void _schedule() {
    if (_stopped) return;
    // ±35% jitter so the bot doesn't feel metronomic.
    final base = difficulty.attackIntervalMs;
    final jitter = (base * 0.35).round();
    final ms = base - jitter + _rng.nextInt(2 * jitter + 1);
    _timer = Timer(Duration(milliseconds: ms), () {
      if (_stopped || _hp.value <= 0) return;
      onAttack?.call(difficulty.attackDamage);
      _schedule();
    });
  }

  @override
  void takeDamage(int amount) {
    _hp.value = max(0, _hp.value - amount);
  }

  @override
  void dispose() {
    _stopped = true;
    _timer?.cancel();
    _hp.dispose();
  }
}

/// Computes the damage a correct answer deals, rewarding combo streaks and
/// quick answers.
int battleDamage({required int combo, required bool fast}) {
  const base = 7;
  final comboBonus = combo.clamp(0, 8) * 2; // up to +16
  final speedBonus = fast ? 5 : 0;
  return base + comboBonus + speedBonus;
}

/// How long an answer counts as "fast" for the speed bonus.
const kFastAnswer = Duration(milliseconds: 2000);

/// Combo resets if the player goes this long without a correct answer.
const kComboTimeout = Duration(milliseconds: 3500);

/// Starting HP for both fighters.
const kBattleMaxHp = 100;

// ── Power-ups ──────────────────────────────────────────────────────────────
/// Skips available per match (skip a hard problem, keep your combo).
const kSkipCharges = 3;

/// Combo needed before the "special" big hit can be unleashed.
const kSpecialComboThreshold = 6;

/// Damage dealt by the special. Consumes the combo.
const kSpecialDamage = 30;
