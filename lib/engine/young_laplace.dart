/// Axisymmetric sessile-drop (Bashforth–Adams) profile and its least-squares
/// fit to edge points in the baseline frame.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'geometry.dart';

/// Dimensionless profile: arc length S from the apex, X radius, Z depth below
/// the apex, φ tangent angle. Scaled by the apex radius of curvature b.
class YlProfile {
  YlProfile._(this.beta, this.x, this.z, this.phi);

  /// Integrates dφ/dS = 2 + βZ − sinφ/X, dX/dS = cosφ, dZ/dS = sinφ with RK4
  /// until φ reaches ~π or Z passes [zMax].
  factory YlProfile.compute(double beta, {double zMax = 10, double ds = 0.01}) {
    final xs = <double>[0], zs = <double>[0], ps = <double>[0];
    // series start away from the singular apex
    var s = ds;
    var x = s;
    var z = s * s / 2;
    var p = s;
    xs.add(x);
    zs.add(z);
    ps.add(p);

    (double, double, double) f(double x, double z, double p) {
      final sx = x.abs() < 1e-9 ? 1.0 : math.sin(p) / x;
      return (math.cos(p), math.sin(p), 2 + beta * z - sx);
    }

    var guard = 0;
    while (p < math.pi - 1e-3 && z < zMax && guard++ < 4000) {
      final (k1x, k1z, k1p) = f(x, z, p);
      final (k2x, k2z, k2p) = f(
        x + ds / 2 * k1x,
        z + ds / 2 * k1z,
        p + ds / 2 * k1p,
      );
      final (k3x, k3z, k3p) = f(
        x + ds / 2 * k2x,
        z + ds / 2 * k2z,
        p + ds / 2 * k2p,
      );
      final (k4x, k4z, k4p) = f(x + ds * k3x, z + ds * k3z, p + ds * k3p);
      x += ds / 6 * (k1x + 2 * k2x + 2 * k3x + k4x);
      z += ds / 6 * (k1z + 2 * k2z + 2 * k3z + k4z);
      p += ds / 6 * (k1p + 2 * k2p + 2 * k3p + k4p);
      s += ds;
      if (x <= 0) break;
      xs.add(x);
      zs.add(z);
      ps.add(p);
    }
    return YlProfile._(
      beta,
      Float64List.fromList(xs),
      Float64List.fromList(zs),
      Float64List.fromList(ps),
    );
  }

  final double beta;
  final Float64List x;
  final Float64List z;
  final Float64List phi;

  int get length => x.length;
  double get zEnd => z[z.length - 1];

  /// Index of the last sample with z ≤ [zz] (z is monotonic for φ < π).
  int _indexAtZ(double zz) {
    var lo = 0, hi = z.length - 1;
    if (zz <= z[0]) return 0;
    if (zz >= z[hi]) return hi;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (z[mid] <= zz) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Tangent angle (radians) at depth [zz], or null if the profile never
  /// gets that deep.
  double? phiAtZ(double zz) {
    if (zz > zEnd) return null;
    final i = _indexAtZ(zz);
    if (i >= z.length - 1) return phi[i];
    final t = (zz - z[i]) / math.max(1e-12, z[i + 1] - z[i]);
    return phi[i] + t * (phi[i + 1] - phi[i]);
  }

  double? xAtZ(double zz) {
    if (zz > zEnd) return null;
    final i = _indexAtZ(zz);
    if (i >= z.length - 1) return x[i];
    final t = (zz - z[i]) / math.max(1e-12, z[i + 1] - z[i]);
    return x[i] + t * (x[i + 1] - x[i]);
  }

  /// Signed distance from (r, zz) to the half profile (r ≥ 0). Positive
  /// outside the drop.
  double signedDistance(double r, double zz) {
    double segDist(int i, List<double> out) {
      final ax = x[i], az = z[i];
      final bx = x[i + 1], bz = z[i + 1];
      final vx = bx - ax, vz = bz - az;
      final l2 = vx * vx + vz * vz;
      var t = l2 < 1e-18 ? 0.0 : ((r - ax) * vx + (zz - az) * vz) / l2;
      t = t.clamp(0.0, 1.0);
      final px = ax + t * vx - r, pz = az + t * vz - zz;
      // outside if the point is to the right of the direction of travel
      // (travel goes outward-and-down; outside = larger r).
      out[0] = vz * (r - ax) - vx * (zz - az);
      return math.sqrt(px * px + pz * pz);
    }

    final tmp = [0.0];
    final i0 = math.min(_indexAtZ(zz), length - 2);
    var best = segDist(i0, tmp);
    var sign = tmp[0];
    // any closer segment must lie within |Δz| < best
    var i = i0 - 1;
    while (i >= 0 && zz - z[i + 1] < best) {
      final d = segDist(i, tmp);
      if (d < best) {
        best = d;
        sign = tmp[0];
      }
      i--;
    }
    i = i0 + 1;
    while (i < length - 1 && z[i] - zz < best) {
      final d = segDist(i, tmp);
      if (d < best) {
        best = d;
        sign = tmp[0];
      }
      i++;
    }
    return sign >= 0 ? best : -best;
  }
}

class YlFit {
  const YlFit({
    required this.apexX,
    required this.apexY,
    required this.b,
    required this.beta,
    required this.rms,
    required this.thetaDeg,
    required this.profile,
    required this.contactHalfWidth,
  });

  /// Apex in the baseline frame (Y up, px).
  final double apexX;
  final double apexY;

  /// Apex radius of curvature, px.
  final double b;

  /// Bond number Δρ g b² / γ.
  final double beta;
  final double rms;
  final double thetaDeg;
  final YlProfile profile;
  final double contactHalfWidth;

  /// Profile points (one side) in the baseline frame down to the baseline.
  List<Pt> halfOutline({int side = 1}) {
    final zc = apexY / b;
    final out = <Pt>[];
    for (var i = 0; i < profile.length; i++) {
      if (profile.z[i] > zc) break;
      out.add(Pt(apexX + side * b * profile.x[i], apexY - b * profile.z[i]));
    }
    final xc = profile.xAtZ(zc);
    if (xc != null) out.add(Pt(apexX + side * b * xc, 0));
    return out;
  }
}

/// Least-squares Young–Laplace fit (Levenberg–Marquardt on apex x, apex y,
/// ln b, β) to points in the baseline frame. [init] is the starting circle.
YlFit? fitYoungLaplace(List<Pt> pts, Circle init) {
  if (pts.length < 8) return null;
  var maxY = 0.0;
  for (final p in pts) {
    maxY = math.max(maxY, p.y);
  }

  List<double>? residuals(List<double> q) {
    final b = math.exp(q[2]);
    final beta = q[3];
    if (!(b > 0) || !b.isFinite) return null;
    final prof = YlProfile.compute(beta, zMax: (q[1] + 2) / b + 0.2);
    final out = List<double>.filled(pts.length, 0);
    for (var i = 0; i < pts.length; i++) {
      final r = (pts[i].x - q[0]).abs() / b;
      final zz = (q[1] - pts[i].y) / b;
      out[i] = prof.signedDistance(r, zz) * b;
    }
    return out;
  }

  double cost(List<double> r) {
    var s = 0.0;
    for (final v in r) {
      s += v * v;
    }
    return s;
  }

  YlFit? best;
  final apexY0 = math.max(maxY, init.cy + init.r);
  for (final beta0 in const [0.05, 0.4, 1.5]) {
    var q = [init.cx, apexY0, math.log(math.max(2.0, init.r)), beta0];
    final r0 = residuals(q);
    if (r0 == null) continue;
    var r = r0;
    var c = cost(r);
    var lambda = 1e-3;
    for (var iter = 0; iter < 60; iter++) {
      final b = math.exp(q[2]);
      final steps = [1e-3 * b, 1e-3 * b, 1e-3, 1e-3];
      final jac = <List<double>>[];
      var ok = true;
      for (var k = 0; k < 4; k++) {
        final qk = [...q];
        qk[k] += steps[k];
        final rk = residuals(qk);
        if (rk == null) {
          ok = false;
          break;
        }
        jac.add([for (var i = 0; i < r.length; i++) (rk[i] - r[i]) / steps[k]]);
      }
      if (!ok) break;
      final jtj = List.generate(4, (_) => List<double>.filled(4, 0));
      final jtr = List<double>.filled(4, 0);
      for (var i = 0; i < r.length; i++) {
        for (var a = 0; a < 4; a++) {
          jtr[a] += jac[a][i] * r[i];
          for (var bb = a; bb < 4; bb++) {
            jtj[a][bb] += jac[a][i] * jac[bb][i];
          }
        }
      }
      for (var a = 0; a < 4; a++) {
        for (var bb = 0; bb < a; bb++) {
          jtj[a][bb] = jtj[bb][a];
        }
      }
      var improved = false;
      for (var tries = 0; tries < 8; tries++) {
        final m = [
          for (var a = 0; a < 4; a++)
            [
              for (var bb = 0; bb < 4; bb++)
                jtj[a][bb] + (a == bb ? lambda * (jtj[a][a] + 1e-9) : 0),
            ],
        ];
        final delta = solve(m, [for (final v in jtr) -v]);
        if (delta == null) {
          lambda *= 10;
          continue;
        }
        final qn = [for (var a = 0; a < 4; a++) q[a] + delta[a]];
        qn[3] = qn[3].clamp(0.0, 40.0);
        final rn = residuals(qn);
        if (rn != null) {
          final cn = cost(rn);
          if (cn < c) {
            final rel = (c - cn) / math.max(c, 1e-12);
            q = qn;
            r = rn;
            c = cn;
            lambda = math.max(1e-7, lambda / 3);
            improved = true;
            if (rel < 1e-7) iter = 1000;
            break;
          }
        }
        lambda *= 8;
      }
      if (!improved) break;
    }
    final b = math.exp(q[2]);
    final prof = YlProfile.compute(q[3], zMax: q[1] / b + 0.5);
    final phi = prof.phiAtZ(q[1] / b);
    final xc = prof.xAtZ(q[1] / b);
    final rms = math.sqrt(c / r.length);
    if (q[1] <= 0) continue;
    final fit = YlFit(
      apexX: q[0],
      apexY: q[1],
      b: b,
      beta: q[3],
      rms: rms,
      // never reached the baseline: the profile closed (≈180°)
      thetaDeg: phi == null ? 180 : phi * 180 / math.pi,
      profile: prof,
      contactHalfWidth: xc == null ? 0 : xc * b,
    );
    if (best == null || fit.rms < best.rms) best = fit;
  }
  return best;
}
