import 'dart:math';

/// A polynomial in x, stored canonically as power → coefficient (zero
/// coefficients removed). Two polynomials are equal when their maps match,
/// regardless of how the terms were typed — which is how we check a built
/// derivative without a full algebra engine.
class Polynomial {
  Polynomial(Map<int, int> terms)
      : terms = Map.unmodifiable(
          Map.fromEntries(
            terms.entries.where((e) => e.value != 0),
          ),
        );

  final Map<int, int> terms;

  bool get isZero => terms.isEmpty;

  /// d/dx — each `c·xᵖ` becomes `c·p·xᵖ⁻¹`; constants vanish.
  Polynomial derivative() {
    final out = <int, int>{};
    for (final e in terms.entries) {
      if (e.key > 0) out[e.key - 1] = e.value * e.key;
    }
    return Polynomial(out);
  }

  /// e.g. "4x³ − 2x" (superscripts, real minus sign).
  String format() {
    if (terms.isEmpty) return '0';
    final powers = terms.keys.toList()..sort((a, b) => b.compareTo(a));
    final sb = StringBuffer();
    var first = true;
    for (final p in powers) {
      final c = terms[p]!;
      final mag = c.abs();
      if (first) {
        if (c < 0) sb.write('−');
        first = false;
      } else {
        sb.write(c < 0 ? ' − ' : ' + ');
      }
      if (p == 0) {
        sb.write('$mag');
      } else {
        if (mag != 1) sb.write('$mag');
        sb.write(_xPow(p));
      }
    }
    return sb.toString();
  }

  static String _xPow(int p) => switch (p) {
        1 => 'x',
        2 => 'x²',
        3 => 'x³',
        _ => 'x^$p',
      };

  /// A random polynomial of degree 1–3 with a positive leading coefficient and
  /// a sprinkling of lower-degree terms.
  static Polynomial random(Random rng) {
    final d = 1 + rng.nextInt(3); // 1..3
    final map = <int, int>{d: 1 + rng.nextInt(5)};
    for (var p = 0; p < d; p++) {
      if (rng.nextBool()) {
        var c = 1 + rng.nextInt(5);
        if (rng.nextBool()) c = -c;
        map[p] = c;
      }
    }
    return Polynomial(map);
  }

  /// Parses a built expression like "12x²−2" / "-x³+x" into a [Polynomial].
  /// Returns null if it can't be read as a polynomial.
  static Polynomial? parse(String s) {
    if (s.isEmpty) return null;
    final map = <int, int>{};
    var i = 0;
    var sign = 1;
    var sawTerm = false;
    while (i < s.length) {
      final ch = s[i];
      if (ch == ' ') {
        i++;
        continue;
      }
      if (ch == '+') {
        sign = 1;
        i++;
        continue;
      }
      if (ch == '−' || ch == '-') {
        sign = -1;
        i++;
        continue;
      }
      // coefficient digits
      var j = i;
      while (j < s.length && _isDigit(s[j])) {
        j++;
      }
      final hadDigits = j > i;
      final coeff = hadDigits ? int.parse(s.substring(i, j)) : 1;
      i = j;
      var power = 0;
      if (i < s.length && s[i] == 'x') {
        power = 1;
        i++;
        if (i < s.length && s[i] == '²') {
          power = 2;
          i++;
        } else if (i < s.length && s[i] == '³') {
          power = 3;
          i++;
        }
      } else if (!hadDigits) {
        return null; // a stray sign or unexpected character
      }
      map[power] = (map[power] ?? 0) + sign * coeff;
      sign = 1;
      sawTerm = true;
    }
    if (!sawTerm) return null;
    return Polynomial(map);
  }

  static bool _isDigit(String c) => c.codeUnitAt(0) ^ 0x30 <= 9;

  @override
  bool operator ==(Object other) {
    if (other is! Polynomial) return false;
    if (terms.length != other.terms.length) return false;
    for (final e in terms.entries) {
      if (other.terms[e.key] != e.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAllUnordered(
        terms.entries.map((e) => Object.hash(e.key, e.value)),
      );
}
