import 'package:flutter/material.dart';

import '../models/achievements.dart';
import '../models/game_config.dart';
import '../theme.dart';
import 'game_screen.dart';

class ResultsScreen extends StatelessWidget {
  const ResultsScreen({
    super.key,
    required this.score,
    required this.durationSeconds,
    required this.isRecord,
    required this.config,
    required this.store,
    this.prefs = const AppPrefs(),
    this.unlocked = const [],
  });

  final int score;
  final int durationSeconds;
  final bool isRecord;
  final GameConfig config;
  final SettingsStore store;
  final AppPrefs prefs;
  final List<Achievement> unlocked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final perMinute = durationSeconds > 0
        ? (score * 60 / durationSeconds).toStringAsFixed(1)
        : '0';
    final secondsEach =
        score > 0 ? (durationSeconds / score).toStringAsFixed(1) : '—';

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              if (isRecord) ...[
                _RecordBadge(scheme: scheme),
                const SizedBox(height: 24),
              ] else
                Text(
                  'Time!',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                '$score',
                style: kTabularFigures.copyWith(
                  fontSize: 96,
                  fontWeight: FontWeight.w800,
                  color: scheme.primary,
                  height: 1,
                ),
              ),
              Text(
                'correct',
                style: TextStyle(
                  fontSize: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Per minute',
                      value: perMinute,
                      scheme: scheme,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: 'Sec / answer',
                      value: secondsEach,
                      scheme: scheme,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: 'Round',
                      value: '${durationSeconds}s',
                      scheme: scheme,
                    ),
                  ),
                ],
              ),
              if (unlocked.isNotEmpty) ...[
                const SizedBox(height: 20),
                _AchievementsBanner(unlocked: unlocked, scheme: scheme),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (_) => GameScreen(
                          config: config,
                          store: store,
                          prefs: prefs,
                        ),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                  child: const Text('Play again'),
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
}

class _RecordBadge extends StatelessWidget {
  const _RecordBadge({required this.scheme});
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.emoji_events_rounded,
              color: scheme.onTertiaryContainer, size: 22),
          const SizedBox(width: 8),
          Text(
            'New personal best!',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: scheme.onTertiaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.scheme,
  });

  final String label;
  final String value;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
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
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementsBanner extends StatelessWidget {
  const _AchievementsBanner({required this.unlocked, required this.scheme});

  final List<Achievement> unlocked;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            unlocked.length == 1
                ? 'Achievement unlocked!'
                : '${unlocked.length} achievements unlocked!',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: scheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(height: 8),
          for (final a in unlocked)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(a.icon, size: 20, color: scheme.onSecondaryContainer),
                  const SizedBox(width: 10),
                  Text(
                    a.title,
                    style: TextStyle(color: scheme.onSecondaryContainer),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
