import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What happened in a round, fed to the achievement predicates. All fields are
/// optional so solo / battle / survival can each supply only what's relevant.
class AchievementContext {
  const AchievementContext({
    this.score,
    this.combo,
    this.streak,
    this.hardWin = false,
    this.survivalScore,
  });

  final int? score; // solo or battle score
  final int? combo; // best combo in a battle
  final int? streak; // current daily streak
  final bool hardWin; // won a Hard bot battle
  final int? survivalScore; // survival run length
}

/// A single unlockable badge.
class Achievement {
  const Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.unlocked,
  });

  final String id;
  final String title;
  final String description;
  final IconData icon;
  final bool Function(AchievementContext) unlocked;
}

/// The full catalogue. Not `const` because each carries a predicate closure.
final List<Achievement> kAchievements = [
  Achievement(
    id: 'score25',
    title: 'Warming up',
    description: 'Score 25 in a solo round',
    icon: Icons.flash_on_rounded,
    unlocked: (c) => (c.score ?? 0) >= 25,
  ),
  Achievement(
    id: 'score50',
    title: 'Quick draw',
    description: 'Score 50 in a solo round',
    icon: Icons.bolt_rounded,
    unlocked: (c) => (c.score ?? 0) >= 50,
  ),
  Achievement(
    id: 'score100',
    title: 'Calculator hands',
    description: 'Score 100 in a solo round',
    icon: Icons.auto_awesome_rounded,
    unlocked: (c) => (c.score ?? 0) >= 100,
  ),
  Achievement(
    id: 'combo10',
    title: 'On a roll',
    description: 'Reach a ×10 combo in a battle',
    icon: Icons.whatshot_rounded,
    unlocked: (c) => (c.combo ?? 0) >= 10,
  ),
  Achievement(
    id: 'combo20',
    title: 'Unstoppable',
    description: 'Reach a ×20 combo in a battle',
    icon: Icons.local_fire_department_rounded,
    unlocked: (c) => (c.combo ?? 0) >= 20,
  ),
  Achievement(
    id: 'hardWin',
    title: 'Giant slayer',
    description: 'Beat the Hard bot',
    icon: Icons.military_tech_rounded,
    unlocked: (c) => c.hardWin,
  ),
  Achievement(
    id: 'streak3',
    title: 'Habit forming',
    description: 'Play 3 days in a row',
    icon: Icons.calendar_today_rounded,
    unlocked: (c) => (c.streak ?? 0) >= 3,
  ),
  Achievement(
    id: 'streak7',
    title: 'Week streak',
    description: 'Play 7 days in a row',
    icon: Icons.event_available_rounded,
    unlocked: (c) => (c.streak ?? 0) >= 7,
  ),
  Achievement(
    id: 'survivor20',
    title: 'Survivor',
    description: 'Answer 20 in a single survival run',
    icon: Icons.favorite_rounded,
    unlocked: (c) => (c.survivalScore ?? 0) >= 20,
  ),
];

/// Persists the set of unlocked achievement ids and evaluates new unlocks.
class AchievementStore {
  const AchievementStore();

  static const _key = 'zetamac.achievements';

  Future<Set<String>> unlocked() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_key) ?? const []).toSet();
  }

  /// Evaluates [context] against the catalogue, persists any newly satisfied
  /// achievements, and returns just the new ones (for a toast).
  Future<List<Achievement>> registerOutcome(AchievementContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final have = (prefs.getStringList(_key) ?? const []).toSet();
    final fresh = <Achievement>[];
    for (final a in kAchievements) {
      if (!have.contains(a.id) && a.unlocked(context)) {
        have.add(a.id);
        fresh.add(a);
      }
    }
    if (fresh.isNotEmpty) {
      await prefs.setStringList(_key, have.toList());
    }
    return fresh;
  }
}
