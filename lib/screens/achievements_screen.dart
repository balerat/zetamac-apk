import 'package:flutter/material.dart';

import '../models/achievements.dart';

class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key, this.store = const AchievementStore()});

  final AchievementStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Achievements')),
      body: FutureBuilder<Set<String>>(
        future: store.unlocked(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final unlocked = snapshot.data!;
          final done = unlocked.length;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '$done / ${kAchievements.length} unlocked',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.05,
                children: [
                  for (final a in kAchievements)
                    _Badge(achievement: a, unlocked: unlocked.contains(a.id)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.achievement, required this.unlocked});

  final Achievement achievement;
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = unlocked ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: unlocked
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            unlocked ? achievement.icon : Icons.lock_outline_rounded,
            size: 34,
            color: unlocked ? scheme.primary : scheme.outline,
          ),
          const SizedBox(height: 10),
          Text(
            achievement.title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontWeight: FontWeight.w700, color: fg, fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            achievement.description,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: fg.withValues(alpha: 0.85)),
          ),
        ],
      ),
    );
  }
}
