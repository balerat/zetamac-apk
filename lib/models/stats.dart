import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../game/problem.dart';
import 'game_config.dart';

/// A single answered problem, collected during a round and flushed to
/// [StatsStore] in one batch when the round ends.
class AnswerEvent {
  AnswerEvent({
    required this.op,
    required this.left,
    required this.right,
    required this.answer,
    required this.ms,
    required this.correct,
  });

  final Operation op;
  final int left;
  final int right;
  final int answer;
  final int ms; // time taken to answer
  final bool correct;

  /// Stable id for a specific fact, e.g. "multiplication:12:7".
  String get factKey => '${op.name}:$left:$right';
}

/// Aggregate timing/accuracy for one operation.
class OperationStat {
  OperationStat({this.count = 0, this.totalMs = 0, this.wrong = 0});

  int count; // correct answers
  int totalMs; // summed response time of correct answers
  int wrong; // rejected attempts

  double get avgMs => count == 0 ? 0 : totalMs / count;
  double get avgSeconds => avgMs / 1000;
  double get accuracy =>
      (count + wrong) == 0 ? 1 : count / (count + wrong);

  Map<String, dynamic> toJson() =>
      {'count': count, 'totalMs': totalMs, 'wrong': wrong};

  factory OperationStat.fromJson(Map<String, dynamic> j) => OperationStat(
        count: (j['count'] as num?)?.toInt() ?? 0,
        totalMs: (j['totalMs'] as num?)?.toInt() ?? 0,
        wrong: (j['wrong'] as num?)?.toInt() ?? 0,
      );
}

/// Per-fact history, used to surface and drill the slowest facts.
class FactStat {
  FactStat({
    required this.op,
    required this.left,
    required this.right,
    required this.answer,
    this.count = 0,
    this.totalMs = 0,
    this.lastSeen = 0,
  });

  final Operation op;
  final int left;
  final int right;
  final int answer;
  int count;
  int totalMs;
  int lastSeen; // ms since epoch

  double get avgMs => count == 0 ? 0 : totalMs / count;

  String get prompt => '$left ${op.symbol} $right';

  Map<String, dynamic> toJson() => {
        'op': op.name,
        'left': left,
        'right': right,
        'answer': answer,
        'count': count,
        'totalMs': totalMs,
        'lastSeen': lastSeen,
      };

  factory FactStat.fromJson(Map<String, dynamic> j) => FactStat(
        op: Operation.values.firstWhere((o) => o.name == j['op'],
            orElse: () => Operation.addition),
        left: (j['left'] as num).toInt(),
        right: (j['right'] as num).toInt(),
        answer: (j['answer'] as num).toInt(),
        count: (j['count'] as num?)?.toInt() ?? 0,
        totalMs: (j['totalMs'] as num?)?.toInt() ?? 0,
        lastSeen: (j['lastSeen'] as num?)?.toInt() ?? 0,
      );
}

/// Persists fine-grained answer statistics (per operation and per fact) plus the
/// daily play streak. Writes happen once per round via [recordRound] rather than
/// per keystroke.
class StatsStore {
  const StatsStore();

  static const _opsKey = 'zetamac.stats.ops';
  static const _factsKey = 'zetamac.stats.facts';
  static const _streakKey = 'zetamac.streak.count';
  static const _bestStreakKey = 'zetamac.streak.best';
  static const _lastPlayedKey = 'zetamac.streak.lastYmd';
  static const _factCap = 200;

  // ── Recording ──────────────────────────────────────────────────────────
  Future<void> recordRound(List<AnswerEvent> events) async {
    if (events.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final ops = _loadOps(prefs);
    final facts = _loadFacts(prefs);
    final now = DateTime.now().millisecondsSinceEpoch;

    for (final e in events) {
      final stat = ops.putIfAbsent(e.op, OperationStat.new);
      if (e.correct) {
        stat.count++;
        stat.totalMs += e.ms;
        final f = facts.putIfAbsent(
          e.factKey,
          () => FactStat(
              op: e.op, left: e.left, right: e.right, answer: e.answer),
        );
        f.count++;
        f.totalMs += e.ms;
        f.lastSeen = now;
      } else {
        stat.wrong++;
      }
    }

    // Cap the fact table by evicting the least-recently-seen entries.
    if (facts.length > _factCap) {
      final sorted = facts.entries.toList()
        ..sort((a, b) => a.value.lastSeen.compareTo(b.value.lastSeen));
      for (final entry in sorted.take(facts.length - _factCap)) {
        facts.remove(entry.key);
      }
    }

    await prefs.setString(
      _opsKey,
      jsonEncode({for (final e in ops.entries) e.key.name: e.value.toJson()}),
    );
    await prefs.setString(
      _factsKey,
      jsonEncode({for (final e in facts.entries) e.key: e.value.toJson()}),
    );
  }

  // ── Reading ────────────────────────────────────────────────────────────
  Future<Map<Operation, OperationStat>> operationStats() async {
    final prefs = await SharedPreferences.getInstance();
    return _loadOps(prefs);
  }

  /// The [n] slowest facts (by average response time), most painful first.
  Future<List<FactStat>> weakestFacts(int n) async {
    final prefs = await SharedPreferences.getInstance();
    final facts = _loadFacts(prefs).values.toList()
      ..sort((a, b) => b.avgMs.compareTo(a.avgMs));
    return facts.take(n).toList();
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_opsKey);
    await prefs.remove(_factsKey);
  }

  // ── Streak ─────────────────────────────────────────────────────────────
  /// Call when a round is played. Increments the streak on a consecutive day,
  /// resets after a gap, no-ops for a second play the same day. Returns the
  /// current streak.
  Future<int> registerPlayedToday() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _ymd(DateTime.now());
    final last = prefs.getInt(_lastPlayedKey);
    var streak = prefs.getInt(_streakKey) ?? 0;

    if (last == today) return streak; // already counted today
    if (last != null && _isYesterday(last, today)) {
      streak += 1;
    } else {
      streak = 1;
    }
    await prefs.setInt(_streakKey, streak);
    await prefs.setInt(_lastPlayedKey, today);
    final best = prefs.getInt(_bestStreakKey) ?? 0;
    if (streak > best) await prefs.setInt(_bestStreakKey, streak);
    return streak;
  }

  Future<int> currentStreak() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(_lastPlayedKey);
    final streak = prefs.getInt(_streakKey) ?? 0;
    if (last == null) return 0;
    final today = _ymd(DateTime.now());
    // The streak is only "live" if the last play was today or yesterday.
    if (last == today || _isYesterday(last, today)) return streak;
    return 0;
  }

  Future<int> bestStreak() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_bestStreakKey) ?? 0;
  }

  // ── Helpers ────────────────────────────────────────────────────────────
  Map<Operation, OperationStat> _loadOps(SharedPreferences prefs) {
    final raw = prefs.getString(_opsKey);
    final out = <Operation, OperationStat>{};
    if (raw == null) return out;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      for (final entry in map.entries) {
        final op = Operation.values
            .where((o) => o.name == entry.key)
            .cast<Operation?>()
            .firstWhere((o) => o != null, orElse: () => null);
        if (op != null) {
          out[op] = OperationStat.fromJson(entry.value as Map<String, dynamic>);
        }
      }
    } catch (_) {/* ignore corrupt */}
    return out;
  }

  Map<String, FactStat> _loadFacts(SharedPreferences prefs) {
    final raw = prefs.getString(_factsKey);
    final out = <String, FactStat>{};
    if (raw == null) return out;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      for (final entry in map.entries) {
        out[entry.key] =
            FactStat.fromJson(entry.value as Map<String, dynamic>);
      }
    } catch (_) {/* ignore corrupt */}
    return out;
  }

  static int _ymd(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  /// True if [last] (a yyyymmdd int) is the calendar day before [today].
  static bool _isYesterday(int last, int today) {
    final t = _fromYmd(today).subtract(const Duration(days: 1));
    return _ymd(t) == last;
  }

  static DateTime _fromYmd(int ymd) =>
      DateTime(ymd ~/ 10000, (ymd ~/ 100) % 100, ymd % 100);
}

/// Operations whose exact problem can be rebuilt from a stored [FactStat] — the
/// ones a weak-fact drill can re-pose. Approximate/limit/fraction facts can't be
/// reconstructed (their prompts are randomised), so they're excluded.
bool isDrillable(Operation op) => const {
      Operation.addition,
      Operation.subtraction,
      Operation.multiplication,
      Operation.division,
      Operation.square,
      Operation.perfectRoot,
    }.contains(op);

/// A [ProblemSource] that re-poses your slowest facts, weighted so the most
/// painful ones come up more often. Built from [StatsStore.weakestFacts].
class WeakFactSource implements ProblemSource {
  WeakFactSource(List<FactStat> facts, {int? seed})
      : _facts = facts.where((f) => isDrillable(f.op)).toList(),
        _rng = Random(seed);

  final List<FactStat> _facts;
  final Random _rng;

  bool get isEmpty => _facts.isEmpty;

  @override
  Problem next([Problem? previous]) {
    Problem p;
    var attempts = 0;
    do {
      p = _build(_weightedPick());
      attempts++;
    } while (previous != null &&
        attempts < 8 &&
        _facts.length > 1 &&
        p.prompt == previous.prompt);
    return p;
  }

  FactStat _weightedPick() {
    // Weight by average response time (slower = more likely), floor of 1.
    final weights = _facts.map((f) => f.avgMs.clamp(1, double.infinity)).toList();
    final total = weights.fold<double>(0, (a, b) => a + b);
    var r = _rng.nextDouble() * total;
    for (var i = 0; i < _facts.length; i++) {
      r -= weights[i];
      if (r <= 0) return _facts[i];
    }
    return _facts.last;
  }

  Problem _build(FactStat f) {
    switch (f.op) {
      case Operation.square:
        return Problem(
            prompt: '${f.left}²',
            operation: f.op,
            answer: f.answer,
            left: f.left);
      case Operation.perfectRoot:
        return Problem(
            prompt: '√${f.left}',
            operation: f.op,
            answer: f.answer,
            left: f.left);
      default: // the four binary arithmetic ops
        return Problem(
          prompt: '${f.left} ${f.op.symbol} ${f.right}',
          operation: f.op,
          answer: f.answer,
          left: f.left,
          right: f.right,
        );
    }
  }
}
