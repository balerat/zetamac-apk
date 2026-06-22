import 'package:flutter/material.dart';

import '../models/game_config.dart';
import '../models/stats.dart';
import '../theme.dart';
import 'achievements_screen.dart';

/// Per-operation timing/accuracy plus the current weakest facts, with a button
/// to drill them. The drill itself is launched by [onDrill] (wired by home).
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.stats, this.onDrill});

  final StatsStore stats;
  final Future<void> Function()? onDrill;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<Operation, OperationStat>? _ops;
  List<FactStat>? _weak;
  int _streak = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ops = await widget.stats.operationStats();
    final weak = await widget.stats.weakestFacts(8);
    final streak = await widget.stats.currentStreak();
    if (!mounted) return;
    setState(() {
      _ops = ops;
      _weak = weak;
      _streak = streak;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ops = _ops;
    final weak = _weak;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your stats'),
        actions: [
          IconButton(
            tooltip: 'Achievements',
            icon: const Icon(Icons.emoji_events_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const AchievementsScreen(),
              ),
            ),
          ),
        ],
      ),
      body: ops == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Row(
                  children: [
                    Icon(Icons.local_fire_department_rounded,
                        color: scheme.tertiary),
                    const SizedBox(width: 8),
                    Text(
                      _streak > 0
                          ? '$_streak-day streak'
                          : 'No active streak — play today!',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _label('Per operation', scheme),
                const SizedBox(height: 8),
                if (ops.isEmpty)
                  _empty('Play a round to see your timings.', scheme)
                else
                  ..._operationRows(ops, scheme),
                const SizedBox(height: 28),
                _label('Weakest facts', scheme),
                const SizedBox(height: 8),
                if (weak == null || weak.isEmpty)
                  _empty('Not enough data yet.', scheme)
                else
                  ...weak.map((f) => _factRow(f, scheme)),
                if (weak != null &&
                    weak.where((f) => isDrillable(f.op)).isNotEmpty &&
                    widget.onDrill != null) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        await widget.onDrill!();
                        _load();
                      },
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      label: const Text('Drill weak spots'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  List<Widget> _operationRows(
      Map<Operation, OperationStat> ops, ColorScheme scheme) {
    final entries = ops.entries.where((e) => e.value.count > 0).toList()
      ..sort((a, b) => b.value.avgMs.compareTo(a.value.avgMs));
    final slowest = entries.isEmpty ? 0.0 : entries.first.value.avgMs;
    return [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Text(
                  e.key.symbol,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: slowest == 0 ? 0 : e.value.avgMs / slowest,
                    minHeight: 10,
                    backgroundColor: scheme.surfaceContainerHighest,
                    // Slower facts trend toward the error colour.
                    color: Color.lerp(scheme.primary, scheme.error,
                        slowest == 0 ? 0 : e.value.avgMs / slowest),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 92,
                child: Text(
                  '${e.value.avgSeconds.toStringAsFixed(1)}s · ${(e.value.accuracy * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: kTabularFigures.copyWith(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _factRow(FactStat f, ColorScheme scheme) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                f.prompt,
                style: kTabularFigures.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            Text(
              '${f.avgMs >= 1000 ? (f.avgMs / 1000).toStringAsFixed(1) : (f.avgMs / 1000).toStringAsFixed(2)}s',
              style: kTabularFigures.copyWith(
                fontSize: 14,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );

  Widget _label(String text, ColorScheme scheme) => Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: scheme.onSurfaceVariant,
        ),
      );

  Widget _empty(String text, ColorScheme scheme) => Text(
        text,
        style: TextStyle(color: scheme.onSurfaceVariant),
      );
}
