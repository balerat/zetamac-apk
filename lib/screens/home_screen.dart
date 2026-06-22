import 'package:flutter/material.dart';

import '../game/battle.dart';
import '../models/game_config.dart';
import '../models/stats.dart';
import '../theme.dart';
import '../widgets/logo.dart';
import '../widgets/sparkline.dart';
import 'battle_screen.dart';
import 'derivative_screen.dart';
import 'game_screen.dart';
import 'history_screen.dart';
import 'split_battle_screen.dart';
import 'stats_screen.dart';
import 'survival_screen.dart';

/// The result of the battle picker sheet: either a local 2-player duel or a
/// bot match at a chosen difficulty.
class _BattleChoice {
  const _BattleChoice.local()
      : local = true,
        difficulty = null;
  const _BattleChoice.bot(this.difficulty) : local = false;

  final bool local;
  final BattleDifficulty? difficulty;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.stats,
    this.prefs = const AppPrefs(),
    this.onOpenSettings,
  });

  final SettingsStore store;
  final StatsStore stats;
  final AppPrefs prefs;
  final VoidCallback? onOpenSettings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  GameConfig? _config;
  int _best = 0;
  int _streak = 0;
  List<GameResult> _recent = const [];

  static const _durations = [30, 60, 120, 300];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final config = await widget.store.loadConfig();
    final streak = await widget.stats.currentStreak();
    await _refreshStats(config);
    if (mounted) {
      setState(() {
        _config = config;
        _streak = streak;
      });
    }
  }

  /// Pulls the best score and recent runs for [config]'s round length.
  Future<void> _refreshStats(GameConfig config) async {
    final best = await widget.store.bestScore(config.durationSeconds);
    final recent =
        await widget.store.history(durationSeconds: config.durationSeconds);
    if (!mounted) return;
    setState(() {
      _best = best;
      _recent = recent;
    });
  }

  Future<void> _update(GameConfig next) async {
    setState(() => _config = next);
    await widget.store.saveConfig(next);
    await _refreshStats(next);
  }

  Future<void> _play() async {
    final config = _config!;
    if (!config.anyEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enable at least one operation.')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameScreen(
          config: config,
          store: widget.store,
          stats: widget.stats,
          prefs: widget.prefs,
        ),
      ),
    );
    // Returning from a game may have set a new best score.
    _load();
  }

  Future<void> _battle() async {
    final config = _config!;
    if (!config.anyEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enable at least one operation.')),
      );
      return;
    }
    final choice = await _pickBattle();
    if (choice == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => choice.local
            ? SplitBattleScreen(config: config, prefs: widget.prefs)
            : BattleScreen(
                config: config,
                store: widget.store,
                prefs: widget.prefs,
                difficulty: choice.difficulty!,
              ),
      ),
    );
  }

  Future<void> _derivatives() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DerivativeScreen(
          store: widget.store,
          prefs: widget.prefs,
        ),
      ),
    );
  }

  Future<void> _survival() async {
    final config = _config!;
    if (!config.anyEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enable at least one operation.')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SurvivalScreen(
          config: config,
          store: widget.store,
          stats: widget.stats,
          prefs: widget.prefs,
        ),
      ),
    );
    _load();
  }

  Future<void> _openStats() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StatsScreen(stats: widget.stats, onDrill: _drill),
      ),
    );
    _load();
  }

  /// Launches a round drawn from the player's slowest facts.
  Future<void> _drill() async {
    final facts = await widget.stats.weakestFacts(40);
    final source = WeakFactSource(facts);
    if (!mounted) return;
    if (source.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Play a few rounds first to find your weak spots.'),
        ),
      );
      return;
    }
    final drillConfig = GameConfig.defaults()
        .copyWith(durationSeconds: _config!.durationSeconds);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GameScreen(
          config: drillConfig,
          store: widget.store,
          stats: widget.stats,
          prefs: widget.prefs,
          source: source,
        ),
      ),
    );
  }

  Future<_BattleChoice?> _pickBattle() {
    final scheme = Theme.of(context).colorScheme;
    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
          child: Text(
            text.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: scheme.onSurfaceVariant,
            ),
          ),
        );

    return showModalBottomSheet<_BattleChoice>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label('Two players'),
            ListTile(
              leading: Icon(Icons.people_alt_rounded, color: scheme.primary),
              title: const Text('Local 2-player'),
              subtitle: const Text('Split screen — fight on one phone'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  Navigator.pop(context, const _BattleChoice.local()),
            ),
            label('Versus bot'),
            for (final d in BattleDifficulty.values)
              ListTile(
                leading: Icon(
                  Icons.smart_toy_rounded,
                  color: switch (d) {
                    BattleDifficulty.easy => scheme.primary,
                    BattleDifficulty.medium => scheme.tertiary,
                    BattleDifficulty.hard => scheme.error,
                  },
                ),
                title: Text(d.label),
                subtitle: Text('Bot strikes every '
                    '${(d.attackIntervalMs / 1000).toStringAsFixed(1)}s'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(context, _BattleChoice.bot(d)),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final config = _config;

    return Scaffold(
      body: SafeArea(
        child: config == null
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _header(scheme)),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 190),
                    sliver: SliverList.list(
                      children: [
                        _progressCard(config, scheme),
                        const SizedBox(height: 28),
                        _sectionLabel('Round length', scheme),
                        const SizedBox(height: 12),
                        _durationChips(config, scheme),
                        const SizedBox(height: 28),
                        _sectionLabel('Arithmetic', scheme),
                        const SizedBox(height: 12),
                        _operationRow(kArithmeticOps, config, scheme),
                        const SizedBox(height: 24),
                        _sectionLabel('Squares & roots', scheme),
                        const SizedBox(height: 12),
                        _operationRow(kRootOps, config, scheme),
                        if (config.enabled[Operation.approxRoot] == true) ...[
                          const SizedBox(height: 16),
                          _toleranceSelector(config, scheme),
                        ],
                        const SizedBox(height: 24),
                        _sectionLabel('Calculus', scheme),
                        const SizedBox(height: 12),
                        _operationRow(kCalculusOps, config, scheme),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _derivatives,
                            icon: const Icon(Icons.functions_rounded, size: 20),
                            label: const Text('Practice derivatives'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        _sectionLabel('Fractions', scheme),
                        const SizedBox(height: 12),
                        _operationRow(kFractionOps, config, scheme),
                        if (config.enabled[Operation.fraction] == true) ...[
                          const SizedBox(height: 16),
                          _precisionSelector(config, scheme),
                        ],
                        const SizedBox(height: 28),
                        _RangesCard(config: config, onChanged: _update),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: config == null
          ? null
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _play,
                      icon: const Icon(Icons.play_arrow_rounded, size: 28),
                      label: const Text('Start'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _battle,
                          icon: const Icon(Icons.bolt_rounded, size: 22),
                          label: const Text('Battle'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _survival,
                          icon: const Icon(Icons.favorite_rounded, size: 20),
                          label: const Text('Survival'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _header(ColorScheme scheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, scheme.tertiary],
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(36),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ZetamacMark(size: 40, onGradient: true),
              const SizedBox(width: 12),
              Text(
                'zetamac',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: scheme.onPrimary,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: _openStats,
                icon: Icon(Icons.insights_rounded, color: scheme.onPrimary),
                tooltip: 'Stats',
              ),
              if (widget.onOpenSettings != null)
                IconButton(
                  onPressed: widget.onOpenSettings,
                  icon: Icon(Icons.settings_rounded, color: scheme.onPrimary),
                  tooltip: 'Settings',
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Mental math sprint',
            style: TextStyle(
              fontSize: 15,
              color: scheme.onPrimary.withValues(alpha: 0.8),
            ),
          ),
          if (_streak > 0) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.onPrimary.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.local_fire_department_rounded,
                      size: 18, color: scheme.onPrimary),
                  const SizedBox(width: 6),
                  Text(
                    '$_streak-day streak',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              Icon(Icons.emoji_events_rounded,
                  color: scheme.onPrimary.withValues(alpha: 0.9), size: 20),
              const SizedBox(width: 8),
              Text(
                'Best at ${_config!.durationSeconds}s',
                style: TextStyle(
                  fontSize: 14,
                  color: scheme.onPrimary.withValues(alpha: 0.85),
                ),
              ),
              const Spacer(),
              Text(
                '$_best',
                style: kTabularFigures.copyWith(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _progressCard(GameConfig config, ColorScheme scheme) {
    String dur(int s) => s % 60 == 0 ? '${s ~/ 60}m' : '${s}s';

    if (_recent.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Progress · ${dur(config.durationSeconds)}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Play a round to start tracking your scores.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    final last = _recent.first.score;
    final window = _recent.take(10).toList();
    final avg = window.map((r) => r.score).reduce((a, b) => a + b) / window.length;
    // Sparkline wants oldest→newest; cap to the most recent 15 runs.
    final spark = _recent.take(15).toList().reversed.map((r) => r.score).toList();

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => HistoryScreen(store: widget.store)),
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Progress · ${dur(config.durationSeconds)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const Spacer(),
                Text(
                  'View all',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
                Icon(Icons.chevron_right_rounded,
                    size: 18, color: scheme.primary),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _miniStat('Best', '$_best', scheme),
                _miniStat('Avg (10)', avg.toStringAsFixed(0), scheme),
                _miniStat('Last', '$last', scheme),
              ],
            ),
            const SizedBox(height: 16),
            Sparkline(values: spark),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value, ColorScheme scheme) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: kTabularFigures.copyWith(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );

  Widget _sectionLabel(String text, ColorScheme scheme) => Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: scheme.onSurfaceVariant,
        ),
      );

  Widget _durationChips(GameConfig config, ColorScheme scheme) {
    String label(int s) => s % 60 == 0 ? '${s ~/ 60}m' : '${s}s';
    return Wrap(
      spacing: 10,
      children: [
        for (final d in _durations)
          ChoiceChip(
            label: Text(label(d)),
            selected: config.durationSeconds == d,
            onSelected: (_) => _update(config.copyWith(durationSeconds: d)),
            showCheckmark: false,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: config.durationSeconds == d
                  ? scheme.onPrimary
                  : scheme.onSurfaceVariant,
            ),
            selectedColor: scheme.primary,
            shape: const StadiumBorder(),
          ),
      ],
    );
  }

  Widget _operationRow(
      List<Operation> ops, GameConfig config, ColorScheme scheme) {
    return Row(
      children: [
        for (final op in ops) ...[
          Expanded(child: _opTile(op, config, scheme)),
          if (op != ops.last) const SizedBox(width: 10),
        ],
      ],
    );
  }

  Widget _opTile(Operation op, GameConfig config, ColorScheme scheme) {
    final on = config.enabled[op] == true;
    return GestureDetector(
      onTap: () {
        final next = Map<Operation, bool>.from(config.enabled)..[op] = !on;
        _update(config.copyWith(enabled: next));
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: on ? scheme.primaryContainer : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: on ? scheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          child: Text(
            op.symbol,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: on ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _toleranceSelector(GameConfig config, ColorScheme scheme) {
    return Row(
      children: [
        Text(
          'Approx. tolerance',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
        ),
        const Spacer(),
        for (final t in const [1, 2, 3]) ...[
          ChoiceChip(
            label: Text('±$t'),
            selected: config.approxTolerance == t,
            onSelected: (_) => _update(config.copyWith(approxTolerance: t)),
            showCheckmark: false,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: config.approxTolerance == t
                  ? scheme.onPrimary
                  : scheme.onSurfaceVariant,
            ),
            selectedColor: scheme.primary,
            shape: const StadiumBorder(),
          ),
          if (t != 3) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _precisionSelector(GameConfig config, ColorScheme scheme) {
    return Row(
      children: [
        Text(
          'Decimal places',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
        ),
        const Spacer(),
        for (final p in const [2, 3, 4]) ...[
          ChoiceChip(
            label: Text('$p'),
            selected: config.fractionPrecision == p,
            onSelected: (_) => _update(config.copyWith(fractionPrecision: p)),
            showCheckmark: false,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: config.fractionPrecision == p
                  ? scheme.onPrimary
                  : scheme.onSurfaceVariant,
            ),
            selectedColor: scheme.primary,
            shape: const StadiumBorder(),
          ),
          if (p != 4) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

/// Collapsible advanced section for tuning operand ranges.
class _RangesCard extends StatelessWidget {
  const _RangesCard({required this.config, required this.onChanged});

  final GameConfig config;
  final ValueChanged<GameConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 20),
          childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          leading: Icon(Icons.tune_rounded, color: scheme.primary),
          title: const Text(
            'Number ranges',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Advanced',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          children: [
            _rangeRow(
              context,
              'Addition / subtraction',
              config.addRangeA,
              config.addRangeB,
              (a, b) => onChanged(config.copyWith(addRangeA: a, addRangeB: b)),
            ),
            const SizedBox(height: 8),
            _rangeRow(
              context,
              'Multiplication / division',
              config.mulRangeA,
              config.mulRangeB,
              (a, b) => onChanged(config.copyWith(mulRangeA: a, mulRangeB: b)),
            ),
            const SizedBox(height: 8),
            _singleRangeRow(
              context,
              'Squares / roots base (n)',
              config.rootRange,
              (r) => onChanged(config.copyWith(rootRange: r)),
            ),
            const SizedBox(height: 8),
            _singleRangeRow(
              context,
              'Approx. root radicand (√k)',
              config.radicandRange,
              (r) => onChanged(config.copyWith(radicandRange: r)),
            ),
            const SizedBox(height: 8),
            _singleRangeRow(
              context,
              'Limit numbers',
              config.limitRange,
              (r) => onChanged(config.copyWith(limitRange: r)),
            ),
            const SizedBox(height: 8),
            _singleRangeRow(
              context,
              'Fraction operands (a / b)',
              config.fractionRange,
              (r) => onChanged(config.copyWith(fractionRange: r)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _singleRangeRow(
    BuildContext context,
    String title,
    IntRange range,
    ValueChanged<IntRange> onChanged,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                fontWeight: FontWeight.w600, color: scheme.onSurface)),
        const SizedBox(height: 8),
        _RangeField(range: range, onChanged: onChanged),
      ],
    );
  }

  Widget _rangeRow(
    BuildContext context,
    String title,
    IntRange a,
    IntRange b,
    void Function(IntRange, IntRange) onChanged,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                fontWeight: FontWeight.w600, color: scheme.onSurface)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
                child:
                    _RangeField(range: a, onChanged: (r) => onChanged(r, b))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('and',
                  style: TextStyle(color: scheme.onSurfaceVariant)),
            ),
            Expanded(
                child:
                    _RangeField(range: b, onChanged: (r) => onChanged(a, r))),
          ],
        ),
      ],
    );
  }
}

class _RangeField extends StatelessWidget {
  const _RangeField({required this.range, required this.onChanged});

  final IntRange range;
  final ValueChanged<IntRange> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _NumBox(
            value: range.min,
            onChanged: (v) => onChanged(range.copyWith(min: v)),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text('–'),
        ),
        Expanded(
          child: _NumBox(
            value: range.max,
            onChanged: (v) => onChanged(range.copyWith(max: v)),
          ),
        ),
      ],
    );
  }
}

class _NumBox extends StatefulWidget {
  const _NumBox({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_NumBox> createState() => _NumBoxState();
}

class _NumBoxState extends State<_NumBox> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.value}');
  }

  @override
  void didUpdateWidget(_NumBox old) {
    super.didUpdateWidget(old);
    if (widget.value != int.tryParse(_controller.text)) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      style: kTabularFigures.copyWith(fontWeight: FontWeight.w600),
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(vertical: 10),
        border: OutlineInputBorder(),
      ),
      onChanged: (text) {
        final v = int.tryParse(text);
        if (v != null && v >= 0) widget.onChanged(v);
      },
    );
  }
}
