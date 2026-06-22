import 'package:flutter/material.dart';

import '../game/battle.dart';
import '../models/achievements.dart';
import '../models/game_config.dart';
import '../theme.dart';
import 'battle_screen.dart';

class BattleResultScreen extends StatelessWidget {
  const BattleResultScreen({
    super.key,
    required this.won,
    required this.hits,
    required this.bestCombo,
    required this.config,
    required this.store,
    required this.prefs,
    required this.difficulty,
    this.unlocked = const [],
  });

  final bool won;
  final int hits;
  final int bestCombo;
  final GameConfig config;
  final SettingsStore store;
  final AppPrefs prefs;
  final BattleDifficulty difficulty;
  final List<Achievement> unlocked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = won ? scheme.primary : scheme.error;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Icon(
                won ? Icons.emoji_events_rounded : Icons.heart_broken_rounded,
                size: 72,
                color: accent,
              ),
              const SizedBox(height: 12),
              Text(
                won ? 'Victory!' : 'Defeated',
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                won
                    ? 'You knocked out the ${difficulty.label} bot.'
                    : 'The ${difficulty.label} bot got you this time.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  Expanded(
                    child: _stat('Hits landed', '$hits', scheme),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _stat('Best combo', '×$bestCombo', scheme),
                  ),
                ],
              ),
              if (unlocked.isNotEmpty) ...[
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Achievement unlocked!',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                      for (final a in unlocked)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Icon(a.icon,
                                  size: 20,
                                  color: scheme.onSecondaryContainer),
                              const SizedBox(width: 10),
                              Text(a.title,
                                  style: TextStyle(
                                      color: scheme.onSecondaryContainer)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => BattleScreen(
                        config: config,
                        store: store,
                        prefs: prefs,
                        difficulty: difficulty,
                      ),
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                  child: const Text('Rematch'),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Home'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value, ColorScheme scheme) => Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: kTabularFigures.copyWith(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
}
