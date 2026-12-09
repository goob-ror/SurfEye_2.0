/// Small linear-algebra and conic helpers for the analysis engine.
library;

import 'dart:math' as math;

class Pt {
  const Pt(this.x, this.y);

  final double x;
  final double y;

  Pt operator +(Pt o) => Pt(x + o.x, y + o.y);
  Pt operator -(Pt o) => Pt(x - o.x, y - o.y);
  Pt operator *(double f) => Pt(x * f, y * f);
  double dot(Pt o) => x * o.x + y * o.y;
  double get length => math.sqrt(x * x + y * y);

  @override
  String toString() => '(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)})';
}

/// The baseline frame: origin at [p1], X along the baseline towards [p2], Y
/// perpendicular and pointing *up* in the image (into the drop). Image
/// coordinates have y pointing down.
class BaselineFrame {
  BaselineFrame(this.p1, this.p2)
    : _c = (p2 - p1).x / (p2 - p1).length,
      _s = (p2 - p1).y / (p2 - p1).length;

  final Pt p1;
  final Pt p2;
  final double _c;
  final double _s;

  /// Baseline tilt in degrees (positive = right end lower in the image).
  double get tiltDeg => math.atan2(_s, _c) * 180 / math.pi;

  double get length => (p2 - p1).length;

  Pt toFrame(double x, double y) {
    final dx = x - p1.x, dy = y - p1.y;
    return Pt(dx * _c + dy * _s, dx * _s - dy * _c);
  }

  Pt toImage(Pt f) =>
      Pt(p1.x + f.x * _c + f.y * _s, p1.y + f.x * _s - f.y * _c);

  /// Rotates an image-space vector into the frame.
  Pt vecToFrame(double vx, double vy) =>
      Pt(vx * _c + vy * _s, vx * _s - vy * _c);

  /// Frame vector back to image space (the inverse of [vecToFrame]).
  Pt vecToImage(Pt v) => Pt(v.x * _c + v.y * _s, v.x * _s - v.y * _c);

  /// [e] (image px) expressed in this frame, and back.
  EllipseParams ellipseToFrame(EllipseParams e) {
    final c = toFrame(e.cx, e.cy);
    final a = vecToFrame(math.cos(e.angle), math.sin(e.angle));
    return EllipseParams(c.x, c.y, e.rx, e.ry, math.atan2(a.y, a.x));
  }

  EllipseParams ellipseToImage(EllipseParams e) {
    final c = toImage(Pt(e.cx, e.cy));
    final a = vecToImage(Pt(math.cos(e.angle), math.sin(e.angle)));
    return EllipseParams(c.x, c.y, e.rx, e.ry, math.atan2(a.y, a.x));
  }
}

/// Solves the n×n system A·x = b in place (Gaussian elimination with partial
/// pivoting). Returns null when singular.
List<double>? solve(List<List<double>> a, List<double> b) {
  final n = b.length;
  final m = [
    for (var i = 0; i < n; i++) [...a[i], b[i]],
  ];
  for (var c = 0; c < n; c++) {
    var piv = c;
    for (var r = c + 1; r < n; r++) {
      if (m[r][c].abs() > m[piv][c].abs()) piv = r;
    }
    if (m[piv][c].abs() < 1e-14) return null;
    final t = m[c];
    m[c] = m[piv];
    m[piv] = t;
    for (var r = c + 1; r < n; r++) {
      final f = m[r][c] / m[c][c];
      if (f == 0) continue;
      for (var k = c; k <= n; k++) {
        m[r][k] -= f * m[c][k];
      }
    }
  }
  final x = List<double>.filled(n, 0);
  for (var r = n - 1; r >= 0; r--) {
    var s = m[r][n];
    for (var k = r + 1; k < n; k++) {
      s -= m[r][k] * x[k];
    }
    x[r] = s / m[r][r];
  }
  return x;
}

class Circle {
  const Circle(this.cx, this.cy, this.r);

  final double cx;
  final double cy;
  final double r;

  double distance(Pt p) => ((p - Pt(cx, cy)).length - r).abs();
}

/// Algebraic (Kåsa) circle fit.
Circle? fitCircle(List<Pt> pts) {
  if (pts.length < 3) return null;
  var mx = 0.0, my = 0.0;
  for (final p in pts) {
    mx += p.x;
    my += p.y;
  }
  mx /= pts.length;
  my /= pts.length;
  final a = List.generate(3, (_) => List<double>.filled(3, 0));
  final b = List<double>.filled(3, 0);
  for (final p in pts) {
    final x = p.x - mx, y = p.y - my;
    final row = [x, y, 1.0];
    final rhs = -(x * x + y * y);
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        a[i][j] += row[i] * row[j];
      }
      b[i] += row[i] * rhs;
    }
  }
  final s = solve(a, b);
  if (s == null) return null;
  final cx = -s[0] / 2, cy = -s[1] / 2;
  final r2 = cx * cx + cy * cy - s[2];
  if (r2 <= 0) return null;
  return Circle(cx + mx, cy + my, math.sqrt(r2));
}

/// Circle through three points.
Circle? circleFrom3(Pt a, Pt b, Pt c) {
  final d = 2 * (a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y));
  if (d.abs() < 1e-9) return null;
  final a2 = a.x * a.x + a.y * a.y;
  final b2 = b.x * b.x + b.y * b.y;
  final c2 = c.x * c.x + c.y * c.y;
  final ux = (a2 * (b.y - c.y) + b2 * (c.y - a.y) + c2 * (a.y - b.y)) / d;
  final uy = (a2 * (c.x - b.x) + b2 * (a.x - c.x) + c2 * (b.x - a.x)) / d;
  return Circle(ux, uy, (a - Pt(ux, uy)).length);
}

/// RANSAC circle on [pts] followed by a Kåsa refit on the inliers.
Circle? ransacCircle(
  List<Pt> pts, {
  required double tolerance,
  int iterations = 300,
  int seed = 7,
}) {
  if (pts.length < 3) return null;
  final rnd = math.Random(seed);
  Circle? best;
  var bestCount = 0;
  for (var it = 0; it < iterations; it++) {
    final i = rnd.nextInt(pts.length);
    final j = rnd.nextInt(pts.length);
    final k = rnd.nextInt(pts.length);
    if (i == j || j == k || i == k) continue;
    final c = circleFrom3(pts[i], pts[j], pts[k]);
    if (c == null) continue;
    var n = 0;
    for (final p in pts) {
      if (c.distance(p) < tolerance) n++;
    }
    if (n > bestCount) {
      bestCount = n;
      best = c;
    }
  }
  if (best == null) return fitCircle(pts);
  final inl = [
    for (final p in pts)
      if (best.distance(p) < tolerance * 1.5) p,
  ];
  return fitCircle(inl) ?? best;
}

/// General conic A x² + B xy + C y² + D x + E y + F = 0.
class Conic {
  const Conic(this.a, this.b, this.c, this.d, this.e, this.f);

  final double a, b, c, d, e, f;

  bool get isEllipse => 4 * a * c - b * b > 0;

  double value(Pt p) =>
      a * p.x * p.x + b * p.x * p.y + c * p.y * p.y + d * p.x + e * p.y + f;

  Pt gradient(Pt p) => Pt(2 * a * p.x + b * p.y + d, b * p.x + 2 * c * p.y + e);

  /// First-order (Sampson) geometric distance.
  double sampson(Pt p) {
    final g = gradient(p);
    final n = g.length;
    return n < 1e-12 ? double.infinity : value(p).abs() / n;
  }

  /// Intersections with the line y = y0, sorted by x.
  List<double> intersectHorizontal(double y0) {
    final qa = a, qb = b * y0 + d, qc = c * y0 * y0 + e * y0 + f;
    if (qa.abs() < 1e-15) return qb.abs() < 1e-15 ? const [] : [-qc / qb];
    final disc = qb * qb - 4 * qa * qc;
    if (disc < 0) return const [];
    final sq = math.sqrt(disc);
    final r1 = (-qb - sq) / (2 * qa), r2 = (-qb + sq) / (2 * qa);
    return r1 < r2 ? [r1, r2] : [r2, r1];
  }

  /// Unit tangent at [p] pointing towards +y (up in the baseline frame).
  Pt upTangent(Pt p) {
    final g = gradient(p);
    var t = Pt(g.y, -g.x);
    if (t.y < 0) t = t * -1;
    return t * (1 / t.length);
  }

  /// Center, semi-axes and the direction of the first axis.
  EllipseParams? params() {
    if (!isEllipse) return null;
    final den = 4 * a * c - b * b;
    final cx = (b * e - 2 * c * d) / den;
    final cy = (b * d - 2 * a * e) / den;
    final f0 = value(Pt(cx, cy));
    // eigen-decomposition of [[a, b/2], [b/2, c]]
    final tr = a + c, det = a * c - b * b / 4;
    final disc = math.sqrt(math.max(0, tr * tr / 4 - det));
    final l1 = tr / 2 + disc, l2 = tr / 2 - disc;
    if (-f0 / l1 <= 0 || -f0 / l2 <= 0) return null;
    final angle = (b.abs() < 1e-15 && (a - c).abs() < 1e-15)
        ? 0.0
        : 0.5 * math.atan2(b, a - c);
    // axis along `angle` has eigenvalue a cos² + b sin cos + c sin²
    final ca = math.cos(angle), sa = math.sin(angle);
    final lAlong = a * ca * ca + b * sa * ca + c * sa * sa;
    final lOther = tr - lAlong;
    return EllipseParams(
      cx,
      cy,
      math.sqrt(-f0 / lAlong),
      math.sqrt(-f0 / lOther),
      angle,
    );
  }

  Map<String, Object> toJson() => {
    'conic': [a, b, c, d, e, f],
  };
}

class EllipseParams {
  const EllipseParams(this.cx, this.cy, this.rx, this.ry, this.angle);

  factory EllipseParams.fromJson(List<dynamic> j) => EllipseParams(
    (j[0] as num).toDouble(),
    (j[1] as num).toDouble(),
    (j[2] as num).toDouble(),
    (j[3] as num).toDouble(),
    (j[4] as num).toDouble(),
  );

  List<double> toJson() => [cx, cy, rx, ry, angle];

  EllipseParams copyWith({
    double? cx,
    double? cy,
    double? rx,
    double? ry,
    double? angle,
  }) => EllipseParams(
    cx ?? this.cx,
    cy ?? this.cy,
    rx ?? this.rx,
    ry ?? this.ry,
    angle ?? this.angle,
  );

  EllipseParams scale(double f) =>
      EllipseParams(cx * f, cy * f, rx * f, ry * f, angle);

  /// The implicit form of this ellipse.
  Conic toConic() {
    final ca = math.cos(angle), sa = math.sin(angle);
    final ia = 1 / (rx * rx), ib = 1 / (ry * ry);
    final a = ca * ca * ia + sa * sa * ib;
    final b = 2 * ca * sa * (ia - ib);
    final c = sa * sa * ia + ca * ca * ib;
    return Conic(
      a,
      b,
      c,
      -2 * a * cx - b * cy,
      -2 * c * cy - b * cx,
      a * cx * cx + b * cx * cy + c * cy * cy - 1,
    );
  }

  final double cx, cy;

  /// Semi-axis along [angle] and the perpendicular one.
  final double rx, ry;
  final double angle;

  Pt pointAt(double t) {
    final ca = math.cos(angle), sa = math.sin(angle);
    final u = rx * math.cos(t), v = ry * math.sin(t);
    return Pt(cx + u * ca - v * sa, cy + u * sa + v * ca);
  }
}

/// Real roots of x³ + p2 x² + p1 x + p0.
List<double> _cubicRoots(double p2, double p1, double p0) {
  final q = (3 * p1 - p2 * p2) / 9;
  final r = (9 * p2 * p1 - 27 * p0 - 2 * p2 * p2 * p2) / 54;
  final disc = q * q * q + r * r;
  final shift = -p2 / 3;
  if (disc > 0) {
    final s = math.sqrt(disc);
    double cbrt(double v) =>
        v < 0 ? -math.pow(-v, 1 / 3).toDouble() : math.pow(v, 1 / 3).toDouble();
    return [shift + cbrt(r + s) + cbrt(r - s)];
  }
  final th = math.acos((r / math.sqrt(-q * q * q)).clamp(-1.0, 1.0));
  final m = 2 * math.sqrt(-q);
  return [
    shift + m * math.cos(th / 3),
    shift + m * math.cos((th + 2 * math.pi) / 3),
    shift + m * math.cos((th + 4 * math.pi) / 3),
  ];
}

/// Direct least-squares ellipse fit (Halíř & Flusser 1998) with coordinate
/// normalisation. Returns null for degenerate input.
Conic? fitEllipse(List<Pt> pts) {
  if (pts.length < 6) return null;
  var mx = 0.0, my = 0.0;
  for (final p in pts) {
    mx += p.x;
    my += p.y;
  }
  mx /= pts.length;
  my /= pts.length;
  var sc = 0.0;
  for (final p in pts) {
    sc += (p - Pt(mx, my)).length;
  }
  sc = sc / pts.length;
  if (sc < 1e-9) return null;
  sc /= math.sqrt2;

  final s1 = List.generate(3, (_) => List<double>.filled(3, 0));
  final s2 = List.generate(3, (_) => List<double>.filled(3, 0));
  final s3 = List.generate(3, (_) => List<double>.filled(3, 0));
  for (final p in pts) {
    final x = (p.x - mx) / sc, y = (p.y - my) / sc;
    final d1 = [x * x, x * y, y * y];
    final d2 = [x, y, 1.0];
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        s1[i][j] += d1[i] * d1[j];
        s2[i][j] += d1[i] * d2[j];
        s3[i][j] += d2[i] * d2[j];
      }
    }
  }
  // T = -S3⁻¹ S2ᵀ  (column by column)
  final t = List.generate(3, (_) => List<double>.filled(3, 0));
  for (var col = 0; col < 3; col++) {
    final rhs = [for (var k = 0; k < 3; k++) -s2[col][k]];
    final x = solve(s3, rhs);
    if (x == null) return null;
    for (var r = 0; r < 3; r++) {
      t[r][col] = x[r];
    }
  }
  // M = S1 + S2 T
  final mm = List.generate(3, (i) => List<double>.filled(3, 0));
  for (var i = 0; i < 3; i++) {
    for (var j = 0; j < 3; j++) {
      var s = s1[i][j];
      for (var k = 0; k < 3; k++) {
        s += s2[i][k] * t[k][j];
      }
      mm[i][j] = s;
    }
  }
  // premultiply by C1⁻¹
  final m = [
    [for (final v in mm[2]) v / 2],
    [for (final v in mm[1]) -v],
    [for (final v in mm[0]) v / 2],
  ];
  // characteristic polynomial λ³ - tr λ² + c2 λ - det
  final tr = m[0][0] + m[1][1] + m[2][2];
  final c2 =
      m[0][0] * m[1][1] -
      m[0][1] * m[1][0] +
      m[0][0] * m[2][2] -
      m[0][2] * m[2][0] +
      m[1][1] * m[2][2] -
      m[1][2] * m[2][1];
  final det =
      m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) -
      m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) +
      m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
  List<double>? best;
  var bestCond = 0.0;
  for (final lam in _cubicRoots(-tr, c2, -det)) {
    final r = [
      for (var i = 0; i < 3; i++)
        [for (var j = 0; j < 3; j++) m[i][j] - (i == j ? lam : 0)],
    ];
    // eigenvector = largest cross product of two rows
    List<double> cross(List<double> u, List<double> v) => [
      u[1] * v[2] - u[2] * v[1],
      u[2] * v[0] - u[0] * v[2],
      u[0] * v[1] - u[1] * v[0],
    ];
    double norm(List<double> v) =>
        math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    final cands = [cross(r[0], r[1]), cross(r[0], r[2]), cross(r[1], r[2])];
    cands.sort((x, y) => norm(y).compareTo(norm(x)));
    final v = cands.first;
    final n = norm(v);
    if (n < 1e-15) continue;
    final a1 = [v[0] / n, v[1] / n, v[2] / n];
    final cond = 4 * a1[0] * a1[2] - a1[1] * a1[1];
    if (cond > bestCond) {
      bestCond = cond;
      best = a1;
    }
  }
  if (best == null) return null;
  final a2 = [
    for (var r = 0; r < 3; r++)
      t[r][0] * best[0] + t[r][1] * best[1] + t[r][2] * best[2],
  ];
  // undo normalisation: x̃ = (x - mx)/sc
  final (a, b, c) = (best[0], best[1], best[2]);
  final (d, e, f) = (a2[0], a2[1], a2[2]);
  final s = sc, s2_ = sc * sc;
  final na = a / s2_, nb = b / s2_, nc = c / s2_;
  final nd = d / s - 2 * a * mx / s2_ - b * my / s2_;
  final ne = e / s - 2 * c * my / s2_ - b * mx / s2_;
  final nf =
      (a * mx * mx + b * mx * my + c * my * my) / s2_ -
      (d * mx + e * my) / s +
      f;
  final norm = math.sqrt(
    na * na + nb * nb + nc * nc + nd * nd + ne * ne + nf * nf,
  );
  return Conic(
    na / norm,
    nb / norm,
    nc / norm,
    nd / norm,
    ne / norm,
    nf / norm,
  );
}
