/// Automatic proposal of the drop area and baseline on a whole photo.
library;

import 'dart:math' as math;

import 'analysis.dart';
import 'geometry.dart';
import 'image_ops.dart';

class Detection {
  const Detection(this.setup, this.score);

  /// Drop area and baseline in pixels of the image passed to [detectDrop].
  final DropSetup setup;

  /// 0..1, how clearly one drop stands on one line.
  final double score;
}

class _Line {
  _Line(this.angle, this.rho, this.votes);

  /// y = rho / cos(a) + x · tan(a)  (a in radians, small).
  final double angle;
  final double rho;
  final double votes;

  double yAt(double x) => (rho + x * math.sin(angle)) / math.cos(angle);
}

/// Finds the most drop-like hump standing on a long near-horizontal line.
Detection? detectDrop(GrayImage full) {
  const maxDim = 900;
  final img = full.downscale(maxDim);
  final f = full.width / img.width; // back to full-res px
  final w = img.width, h = img.height;
  final edges = canny(img.toPlane(), sigma: 1.4, highScale: 0.8);
  if (edges.length < 30) return null;

  // --- near-horizontal Hough (±6°) on horizontal-ish edges ---
  const angStep = 0.25, angMax = 6.0;
  final nA = (2 * angMax / angStep).round() + 1;
  final acc = List.generate(nA, (_) => List<double>.filled(h + 2, 0));
  final sins = [
    for (var i = 0; i < nA; i++)
      math.sin((-angMax + i * angStep) * math.pi / 180),
  ];
  final coss = [
    for (var i = 0; i < nA; i++)
      math.cos((-angMax + i * angStep) * math.pi / 180),
  ];
  for (final e in edges) {
    if (e.gy.abs() < 2 * e.gx.abs()) continue;
    for (var a = 0; a < nA; a++) {
      // rho = y cos a − x sin a
      final rho = (e.y * coss[a] - e.x * sins[a]).round();
      if (rho >= 0 && rho < h + 2) acc[a][rho] += 1;
    }
  }
  final cands = <_Line>[];
  for (var a = 0; a < nA; a++) {
    for (var r = 1; r < h + 1; r++) {
      final v = acc[a][r] + 0.5 * (acc[a][r - 1] + acc[a][r + 1]);
      if (v < 0.12 * w) continue;
      cands.add(
        _Line((-angMax + a * angStep) * math.pi / 180, r.toDouble(), v),
      );
    }
  }
  cands.sort((x, y) => y.votes.compareTo(x.votes));
  final lines = <_Line>[];
  for (final c in cands) {
    if (lines.any((l) => (l.yAt(w / 2) - c.yAt(w / 2)).abs() < 8)) continue;
    lines.add(c);
    if (lines.length == 8) break;
  }
  if (lines.isEmpty) return null;
  final maxVotes = lines.first.votes;

  // --- hump on each candidate line ---
  Detection? best;
  var bestScore = 0.0;
  final hWin = 0.45 * w;
  for (final line in lines) {
    final top = List<double>.filled(w, 0);
    final below = List<double>.filled(w, 0);
    for (final e in edges) {
      final xi = e.x.round().clamp(0, w - 1);
      final d = line.yAt(e.x) - e.y; // height above the line
      if (d > 2 && d < hWin) {
        if (d > top[xi]) top[xi] = d;
      } else if (d < -4) {
        below[xi] = math.max(below[xi], -d);
      }
    }
    final m = median(top);
    var peak = 0;
    for (var x = 0; x < w; x++) {
      if (top[x] > top[peak]) peak = x;
    }
    final hMax = top[peak] - m;
    if (hMax < 6) continue;
    final thr = m + math.max(3.0, 0.25 * hMax);
    var lo = peak, hi = peak, gap = 0;
    for (var x = peak - 1; x >= 0; x--) {
      if (top[x] >= thr) {
        lo = x;
        gap = 0;
      } else if (++gap > 4) {
        break;
      }
    }
    gap = 0;
    for (var x = peak + 1; x < w; x++) {
      if (top[x] >= thr) {
        hi = x;
        gap = 0;
      } else if (++gap > 4) {
        break;
      }
    }
    final runW = hi - lo + 1;
    if (runW < 10 || runW > 0.9 * w) continue;

    // circle-likeness of the hump's top envelope
    final env = [
      for (var x = lo; x <= hi; x++)
        if (top[x] >= thr) Pt(x.toDouble(), top[x]),
    ];
    final c = ransacCircle(env, tolerance: math.max(1.5, 0.04 * hMax));
    var inl = 0;
    if (c != null) {
      for (final p in env) {
        if (c.distance(p) < math.max(2.0, 0.06 * hMax)) inl++;
      }
    }
    final circ = env.isEmpty ? 0.0 : inl / env.length;

    // a drop ends at its baseline: outline continuing below the line means
    // the line cuts through the drop
    var cont = 0;
    for (var x = lo; x <= hi; x++) {
      if (below[x] > math.max(6, 0.3 * hMax)) cont++;
    }
    final contFrac = cont / runW;

    var area = 0.0;
    for (var x = lo; x <= hi; x++) {
      area += math.max(0, top[x] - m);
    }
    final score =
        math.sqrt(line.votes / maxVotes) *
        math.sqrt(area) *
        (0.3 + circ) /
        (1 + 3 * contFrac);
    if (score <= bestScore) continue;
    bestScore = score;

    // refine the baseline on line edges away from the drop
    final margin = math.max(6, runW ~/ 6);
    final linePts = <Pt>[];
    for (final e in edges) {
      if (e.x > lo - margin && e.x < hi + margin) continue;
      if ((line.yAt(e.x) - e.y).abs() > 2) continue;
      if (e.gy.abs() < 2 * e.gx.abs()) continue;
      linePts.add(Pt(e.x, e.y));
    }
    var slope = math.tan(line.angle), icpt = line.yAt(0);
    if (linePts.length > 20) {
      // least squares y = icpt + slope x, one trimming round
      for (var round = 0; round < 2; round++) {
        var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0, n = 0;
        for (final p in linePts) {
          if (round == 1 && (p.y - (icpt + slope * p.x)).abs() > 1) continue;
          sx += p.x;
          sy += p.y;
          sxx += p.x * p.x;
          sxy += p.x * p.y;
          n++;
        }
        final den = n * sxx - sx * sx;
        if (n < 10 || den.abs() < 1e-9) break;
        slope = (n * sxy - sx * sy) / den;
        icpt = (sy - slope * sx) / n;
      }
    }
    double yAt(double x) => icpt + slope * x;
    final hump = top[peak];
    final padX = math.max(8.0, 0.18 * runW);
    final left = math.max(0.0, lo - padX);
    final right = math.min(w - 1.0, hi + padX);
    final baseMid = yAt((lo + hi) / 2);
    final roiTop = math.max(0.0, baseMid - hump * 1.2 - 6);
    final roiBottom = math.min(
      h - 1.0,
      math.max(yAt(left), yAt(right)) + math.max(4.0, 0.08 * hump),
    );
    final setup = DropSetup(
      roi: Box(left, roiTop, right - left, roiBottom - roiTop),
      p1: Pt(left, yAt(left)),
      p2: Pt(right, yAt(right)),
    );
    best = Detection(
      setup.scale(f),
      ((0.4 + 0.6 * circ) / (1 + 3 * contFrac)).clamp(0.0, 1.0),
    );
  }
  return best;
}

/// Detection followed by the measurement. Throws [AnalysisException] when no
/// drop is found.
(DropAnalysis, Detection) detectAndAnalyze(GrayImage img) {
  final det = detectDrop(img);
  if (det == null) {
    throw const AnalysisException(
      'Tetesan tidak terdeteksi otomatis. Tandai area tetesan dan garis '
      'dasar secara manual.',
    );
  }
  return (analyzeDrop(img, det.setup), det);
}
