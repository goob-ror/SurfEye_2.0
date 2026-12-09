/// Surface free energy (SFE) of a solid from the contact angles of several
/// probe liquids with known surface tension components.
///
///  * OWRK (Owens–Wendt–Rabel–Kaelble): dispersive + polar parts from two or
///    more liquids, at least one of them purely dispersive.
///  * van Oss–Chaudhury–Good: Lifshitz–van der Waals + acid (γ⁺) / base (γ⁻)
///    parts from three or more liquids: one dispersive, two polar.
///
/// All energies in mN/m, angles in degrees.
library;

import 'dart:math' as math;

import 'geometry.dart' show solve;

/// A probe liquid and its surface tension components (mN/m).
class Liquid {
  const Liquid({
    required this.id,
    required this.name,
    required this.total,
    required this.dispersive,
    required this.polar,
    required this.acid,
    required this.base,
  });

  final String id;
  final String name;

  /// γL
  final double total;

  /// γL^d (OWRK), equal to γL^LW (van Oss).
  final double dispersive;

  /// γL^p (OWRK).
  final double polar;

  /// γL⁺ (van Oss, electron acceptor).
  final double acid;

  /// γL⁻ (van Oss, electron donor).
  final double base;

  /// Only dispersion forces: the anchor every SFE method needs.
  bool get isDispersiveOnly => polar < 0.5 && acid < 0.05 && base < 0.05;

  static const waterId = 'water';
}

/// Standard values: OWRK split after Ström et al. (1987), acid–base parts
/// after van Oss (1994). Sources differ by ~1 mN/m.
const List<Liquid> probeLiquids = [
  Liquid(
    id: Liquid.waterId,
    name: 'Air',
    total: 72.8,
    dispersive: 21.8,
    polar: 51.0,
    acid: 25.5,
    base: 25.5,
  ),
  Liquid(
    id: 'diiodomethane',
    name: 'Diiodometana',
    total: 50.8,
    dispersive: 50.8,
    polar: 0,
    acid: 0,
    base: 0,
  ),
  Liquid(
    id: 'ethylene_glycol',
    name: 'Etilen glikol',
    total: 48.0,
    dispersive: 29.0,
    polar: 19.0,
    acid: 1.92,
    base: 47.0,
  ),
  Liquid(
    id: 'formamide',
    name: 'Formamida',
    total: 58.0,
    dispersive: 39.0,
    polar: 19.0,
    acid: 2.28,
    base: 39.6,
  ),
  Liquid(
    id: 'glycerol',
    name: 'Gliserol',
    total: 64.0,
    dispersive: 34.0,
    polar: 30.0,
    acid: 3.92,
    base: 57.4,
  ),
];

/// [id]'s liquid; unknown ids read as water.
Liquid liquidById(String id) => probeLiquids.firstWhere(
  (l) => l.id == id,
  orElse: () => probeLiquids.first,
);

/// Mean contact angle of one liquid on the solid.
class LiquidAngle {
  const LiquidAngle(this.liquid, this.mean, this.sd, this.n);

  final Liquid liquid;
  final double mean;

  /// Spread used for the uncertainty (SD of the drops, or the fit's own
  /// uncertainty for a single drop).
  final double sd;
  final int n;
}

/// Why an SFE can't be computed from the given data.
class SfeException implements Exception {
  const SfeException(this.message);
  final String message;

  @override
  String toString() => 'SfeException: $message';
}

/// Value ± standard uncertainty.
class Est {
  const Est(this.value, this.sd);
  final double value;
  final double sd;
}

class OwrkResult {
  const OwrkResult({
    required this.total,
    required this.dispersive,
    required this.polar,
    required this.slope,
    required this.intercept,
    required this.points,
    this.r2,
    this.warning,
  });

  final Est total, dispersive, polar;

  /// The OWRK line y = slope·x + intercept and its points (x, y, liquid).
  final double slope, intercept;
  final List<(double, double, Liquid)> points;

  /// Fit quality, only with three or more liquids.
  final double? r2;
  final String? warning;
}

class VanOssResult {
  const VanOssResult({
    required this.total,
    required this.lw,
    required this.acid,
    required this.base,
    required this.acidBase,
    this.warning,
  });

  /// γS = γS^LW + γS^AB, with γS^AB = 2√(γS⁺γS⁻).
  final Est total, lw, acid, base, acidBase;
  final String? warning;
}

double _rad(double deg) => deg * math.pi / 180;

/// Usable angles, one per liquid, or a reason why not.
void _check(List<LiquidAngle> data) {
  final ids = <String>{};
  for (final d in data) {
    if (!ids.add(d.liquid.id)) {
      throw SfeException('${d.liquid.name} tercantum dua kali.');
    }
    if (d.mean <= 2) {
      throw SfeException(
        '${d.liquid.name} membasahi sempurna (θ ≈ 0°): sudutnya tidak dapat '
        'dipakai. Ganti dengan cairan bertegangan permukaan lebih tinggi.',
      );
    }
    if (d.mean >= 178) {
      throw SfeException('Sudut ${d.liquid.name} tidak wajar (≈ 180°).');
    }
  }
}

/// Partial derivatives by central differences: σ² = Σ (∂f/∂θᵢ · σᵢ)².
List<double> _propagate(
  List<LiquidAngle> data,
  List<double> Function(List<double> angles) f,
) {
  final base = [for (final d in data) d.mean];
  final n = f(base).length;
  final varSum = List<double>.filled(n, 0);
  const h = 0.05; // degrees
  for (var i = 0; i < data.length; i++) {
    if (data[i].sd <= 0) continue;
    final up = [...base]..[i] += h;
    final dn = [...base]..[i] -= h;
    final a = f(up), b = f(dn);
    for (var k = 0; k < n; k++) {
      final g = (a[k] - b[k]) / (2 * h);
      varSum[k] += g * g * data[i].sd * data[i].sd;
    }
  }
  return [for (final v in varSum) math.sqrt(v)];
}

/// OWRK from two or more liquids, at least one purely dispersive:
///
///   γL(1 + cosθ) / (2√γL^d) = √γS^p · √(γL^p/γL^d) + √γS^d
///
/// so a straight line through the liquids' points gives γS^p = slope² and
/// γS^d = intercept².
OwrkResult owrk(List<LiquidAngle> data) {
  if (data.length < 2) {
    throw const SfeException(
      'OWRK perlu minimal 2 cairan: diiodometana dan satu cairan polar '
      '(mis. air).',
    );
  }
  if (!data.any((d) => d.liquid.isDispersiveOnly)) {
    throw const SfeException(
      'OWRK perlu satu cairan non-polar (diiodometana) sebagai acuan '
      'komponen dispersif.',
    );
  }
  if (!data.any((d) => !d.liquid.isDispersiveOnly)) {
    throw const SfeException(
      'OWRK perlu satu cairan polar (mis. air) untuk komponen polar.',
    );
  }
  _check(data);

  (double, double, double?, List<(double, double, Liquid)>) line(
    List<double> angles,
  ) {
    final pts = [
      for (final (i, d) in data.indexed)
        (
          math.sqrt(d.liquid.polar / d.liquid.dispersive),
          d.liquid.total *
              (1 + math.cos(_rad(angles[i]))) /
              (2 * math.sqrt(d.liquid.dispersive)),
          d.liquid,
        ),
    ];
    final n = pts.length;
    final mx = pts.map((p) => p.$1).reduce((a, b) => a + b) / n;
    final my = pts.map((p) => p.$2).reduce((a, b) => a + b) / n;
    var sxx = 0.0, sxy = 0.0, syy = 0.0;
    for (final p in pts) {
      sxx += (p.$1 - mx) * (p.$1 - mx);
      sxy += (p.$1 - mx) * (p.$2 - my);
      syy += (p.$2 - my) * (p.$2 - my);
    }
    final slope = sxy / sxx;
    final intercept = my - slope * mx;
    final r2 = n >= 3 && syy > 0 ? (sxy * sxy) / (sxx * syy) : null;
    return (slope, intercept, r2, pts);
  }

  List<double> parts(List<double> angles) {
    final (m, b, _, _) = line(angles);
    final d = b * b, p = m * m;
    return [d + p, d, p];
  }

  final (m, b, r2, pts) = line([for (final d in data) d.mean]);
  final sd = _propagate(data, parts);
  final d = b * b, p = m * m;
  String? warning;
  if (m < 0 || b < 0) {
    warning =
        'Garis OWRK berkemiringan atau titik potong negatif: sudut antar '
        'cairan tidak konsisten. Periksa pengukuran.';
  } else if (r2 != null && r2 < 0.9) {
    warning =
        'Titik-titik cairan kurang segaris (R² ${r2.toStringAsFixed(2)}): '
        'hasil kurang andal.';
  }
  return OwrkResult(
    total: Est(d + p, sd[0]),
    dispersive: Est(d, sd[1]),
    polar: Est(p, sd[2]),
    slope: m,
    intercept: b,
    points: pts,
    r2: r2,
    warning: warning,
  );
}

/// van Oss–Chaudhury–Good from three or more liquids (one dispersive, two
/// polar). Each liquid gives one linear equation in √γS^LW, √γS⁺, √γS⁻:
///
///   γL(1 + cosθ)/2 = √(γS^LW γL^LW) + √(γS⁺ γL⁻) + √(γS⁻ γL⁺)
///
/// solved exactly for three liquids, by least squares for more.
VanOssResult vanOss(List<LiquidAngle> data) {
  final polar = data.where((d) => !d.liquid.isDispersiveOnly).length;
  if (data.length < 3 ||
      !data.any((d) => d.liquid.isDispersiveOnly) ||
      polar < 2) {
    throw const SfeException(
      'van Oss perlu minimal 3 cairan: diiodometana dan dua cairan polar '
      '(mis. air dan etilen glikol, formamida, atau gliserol).',
    );
  }
  _check(data);

  /// √γS^LW, √γS⁺, √γS⁻
  List<double> roots(List<double> angles) {
    final a = [
      for (final d in data)
        [
          math.sqrt(d.liquid.dispersive),
          math.sqrt(d.liquid.base),
          math.sqrt(d.liquid.acid),
        ],
    ];
    final y = [
      for (final (i, d) in data.indexed)
        d.liquid.total * (1 + math.cos(_rad(angles[i]))) / 2,
    ];
    // normal equations (exact for three liquids)
    final ata = List.generate(
      3,
      (r) => List.generate(3, (c) {
        var s = 0.0;
        for (final row in a) {
          s += row[r] * row[c];
        }
        return s;
      }),
    );
    final aty = List.generate(3, (r) {
      var s = 0.0;
      for (final (i, row) in a.indexed) {
        s += row[r] * y[i];
      }
      return s;
    });
    final x = solve(ata, aty);
    if (x == null) {
      throw const SfeException(
        'Kombinasi cairan tidak dapat memisahkan komponen asam dan basa. '
        'Pakai dua cairan polar yang berbeda sifat asam–basanya (mis. air '
        'dan etilen glikol).',
      );
    }
    return x;
  }

  List<double> parts(List<double> angles) {
    final r = roots(angles);
    // a negative root has no physical meaning; count it as zero
    final lw = r[0] * r[0];
    final plus = r[1] < 0 ? 0.0 : r[1] * r[1];
    final minus = r[2] < 0 ? 0.0 : r[2] * r[2];
    final ab = 2 * math.sqrt(plus * minus);
    return [lw + ab, lw, plus, minus, ab];
  }

  final angles = [for (final d in data) d.mean];
  final r = roots(angles);
  final v = parts(angles);
  final sd = _propagate(data, parts);
  return VanOssResult(
    total: Est(v[0], sd[0]),
    lw: Est(v[1], sd[1]),
    acid: Est(v[2], sd[2]),
    base: Est(v[3], sd[3]),
    acidBase: Est(v[4], sd[4]),
    warning: r[1] < 0 || r[2] < 0
        ? 'Komponen asam/basa terhitung negatif dan dianggap 0: sudut antar '
              'cairan tidak konsisten. Periksa pengukuran.'
        : null,
  );
}
