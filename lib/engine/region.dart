/// Detection inside a drop area the user marked, ported from the SurfEye 1
/// server (`server_wca.py` `detect_droplet_bbox`, `auto_detect.py`
/// `find_substrate`):
///
///  * the substrate line is the row with the most horizontal-edge support in
///    the columns beside the drop, where nothing but the surface is visible;
///  * the drop is a RANSAC circle over the edges above that line, accepted
///    only when it crosses the line twice and its visible cap stays inside
///    the area. Background edges inside the area cannot win that vote.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'analysis.dart' show Box;
import 'geometry.dart';
import 'image_ops.dart';

/// A baseline found by [detectBaseline] (image px), p1 left of p2.
class BaselineGuess {
  const BaselineGuess(this.p1, this.p2, this.confidence);

  final Pt p1, p2;

  /// 0..1: how clearly the winning line stands out.
  final double confidence;
}

/// Finds the substrate surface under the drop marked by [roi].
///
/// Searches the lower part of the area (and a little below it) for the
/// straight, nearly horizontal line with the strongest vertical-gradient
/// support, weighting the columns beside the drop most. Small tilts (±3°)
/// are searched too. Null when nothing line-like is there.
///
/// On a mirror-like surface the drop's reflection hides the contact line, so
/// the fold between the drop and its reflection ([_fold]) is
/// used instead, unless a surface line meets the drop where its outline ends.
BaselineGuess? detectBaseline(GrayImage img, Box roi) {
  final sil = _Silhouette.of(img, roi);
  final line = _surfaceLine(img, roi);
  final fold = sil == null ? null : _fold(sil, roi);
  if (fold == null) return line;
  if (line == null || sil == null) return fold;
  final ly = (line.p1.y + line.p2.y) / 2, fy = (fold.p1.y + fold.p2.y) / 2;
  // the same line: the fitted one is finer
  if ((ly - fy).abs() <= 3) return line;
  // a surface line wins only where the outline really stops at it: on a
  // mirror the reflection carries the outline on below
  if (ly > fy &&
      line.confidence >= 0.6 &&
      sil.connects(fy, ly) &&
      !sil.continuesBelow(ly)) {
    return line;
  }
  return fold;
}

/// The surface line beside the drop: see [detectBaseline].
BaselineGuess? _surfaceLine(GrayImage img, Box roi) {
  final bw = roi.width, bh = roi.height;
  if (bw < 8 || bh < 8) return null;
  // horizontally well past the drop, vertically around the area bottom
  final x0 = math.max(0, (roi.left - 0.6 * bw).floor());
  final x1 = math.min(img.width, (roi.right + 0.6 * bw).ceil());
  final y0 = math.max(0, (roi.top + 0.25 * bh).floor());
  final y1 = math.min(img.height, (roi.bottom + 0.4 * bh).ceil());
  final w = x1 - x0, h = y1 - y0;
  if (w < 16 || h < 8) return null;

  final plane = img.crop(x0, y0, w, h);
  final sigma = (math.min(bw, bh) / 120).clamp(1.0, 2.0);
  final g = sobel(gaussianBlur(plane, sigma));

  // "strong" = above the 92nd percentile of the gradient; adapts to exposure
  final mags = <double>[];
  for (var i = 0; i < w * h; i += 3) {
    final v = g.gy.d[i].abs();
    if (v > 1e-3) mags.add(v);
  }
  if (mags.length < 16) return null;
  final cut = percentile(mags, 0.92);
  // mostly-horizontal edges only: the drop flanks are steep
  final strong = Uint8List(w * h);
  for (var i = 0; i < w * h; i++) {
    final gy = g.gy.d[i].abs(), gx = g.gx.d[i].abs();
    if (gy > cut && gy > 1.5 * gx) strong[i] = 1;
  }

  // columns beside the drop: outside the area, plus its outer 12 %
  final inL = roi.left + 0.12 * bw - x0, inR = roi.right - 0.12 * bw - x0;
  final left = <int>[
    for (var x = 0; x < w; x++)
      if (x < inL) x,
  ];
  final right = <int>[
    for (var x = 0; x < w; x++)
      if (x > inR) x,
  ];
  final all = [for (var x = 0; x < w; x++) x];
  final colStep = math.max(1, w ~/ 500);
  final cx = w / 2;

  double support(List<int> cols, double y, double slope) {
    var n = 0, hit = 0;
    for (var k = 0; k < cols.length; k += colStep) {
      final x = cols[k];
      final yy = (y + (x - cx) * slope).round();
      if (yy < 0 || yy >= h) continue;
      n++;
      // a 3-row tolerance: a blurred surface edge is 2–3 px thick
      final i = yy * w + x;
      if (strong[i] == 1 ||
          (yy > 0 && strong[i - w] == 1) ||
          (yy < h - 1 && strong[i + w] == 1)) {
        hit++;
      }
    }
    return n == 0 ? 0 : hit / n;
  }

  // The surface shows on both sides of the drop; a line that only one side
  // supports is more likely the drop's own outline.
  final minSide = math.max(4, w ~/ 12);
  final hasL = left.length >= minSide, hasR = right.length >= minSide;
  double score(double y, double slope) {
    final a = support(all, y, slope);
    if (hasL && hasR) {
      final l = support(left, y, slope), r = support(right, y, slope);
      return 0.5 * math.min(l, r) + 0.2 * (l + r) / 2 + 0.3 * a;
    }
    if (hasL) return 0.68 * support(left, y, slope) + 0.32 * a;
    if (hasR) return 0.68 * support(right, y, slope) + 0.32 * a;
    return a;
  }

  var best = -1.0, bestY = 0.0, bestSlope = 0.0;
  final rows = <double>[];
  // level first, so a tie (a thick edge fits several tilts) stays level
  for (final deg in const [
    0.0,
    -0.5,
    0.5,
    -1.0,
    1.0,
    -1.5,
    1.5,
    -2.0,
    2.0,
    -2.5,
    2.5,
    -3.0,
    3.0,
  ]) {
    final slope = math.tan(deg * math.pi / 180);
    for (var y = 0; y < h; y++) {
      final s = score(y.toDouble(), slope);
      if (deg == 0) rows.add(s);
      if (s > best) {
        best = s;
        bestY = y.toDouble();
        bestSlope = slope;
      }
    }
  }
  if (best < 0.12) return null;

  // Sub-pixel line: per column, the parabola peak of |∂I/∂y| across the
  // edge, then a trimmed least-squares line through those peaks.
  final xs = <double>[], ys = <double>[];
  for (var k = 0; k < all.length; k += colStep) {
    final x = all[k];
    final yc = bestY + (x - cx) * bestSlope;
    var peak = -1;
    var peakM = cut;
    for (var dy = -3; dy <= 3; dy++) {
      final yy = yc.round() + dy;
      if (yy < 1 || yy >= h - 1) continue;
      final m = g.gy.d[yy * w + x].abs();
      if (m > peakM) {
        peakM = m;
        peak = yy;
      }
    }
    if (peak < 0) continue;
    final a = g.gy.d[(peak - 1) * w + x].abs();
    final c = g.gy.d[(peak + 1) * w + x].abs();
    final den = a - 2 * peakM + c;
    final d = den.abs() < 1e-9 ? 0.0 : (0.5 * (a - c) / den).clamp(-0.5, 0.5);
    xs.add(x - cx);
    ys.add(peak + d);
  }
  var keep = List<bool>.filled(xs.length, true);
  for (var pass = 0; pass < 3 && xs.length >= 8; pass++) {
    var n = 0, sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
    for (var i = 0; i < xs.length; i++) {
      if (!keep[i]) continue;
      n++;
      sx += xs[i];
      sy += ys[i];
      sxx += xs[i] * xs[i];
      sxy += xs[i] * ys[i];
    }
    final den = n * sxx - sx * sx;
    if (n < 8 || den.abs() < 1e-9) break;
    final slope = (n * sxy - sx * sy) / den;
    // never leave the tilt range the search allowed
    if (slope.abs() > math.tan(3.5 * math.pi / 180)) break;
    bestSlope = slope;
    bestY = (sy - slope * sx) / n;
    final tol = pass == 0 ? 1.5 : 0.8;
    keep = [
      for (var i = 0; i < xs.length; i++)
        (ys[i] - (bestY + bestSlope * xs[i])).abs() <= tol,
    ];
  }

  final sorted = [...rows]..sort();
  final med = sorted.isEmpty ? 0.0 : sorted[sorted.length ~/ 2];
  final conf = (0.6 * best + 0.4 * math.min(1.0, (best - med) * 6)).clamp(
    0.0,
    1.0,
  );

  // endpoints at the area's sides, back in image px
  Pt at(double ix) {
    final x = ix - x0;
    return Pt(ix, y0 + bestY + (x - cx) * bestSlope);
  }

  return BaselineGuess(at(roi.left), at(roi.right), conf);
}

/// Outer outline of the drop (and its reflection, if any) per row of the
/// area and below it, in crop px.
class _Silhouette {
  _Silhouette(this.x0, this.y0, this.l, this.r);

  final int x0, y0;
  final List<double?> l, r;
  int get h => l.length;

  static _Silhouette? of(GrayImage img, Box roi) {
    final bw = roi.width, bh = roi.height;
    if (bw < 16 || bh < 16) return null;
    final x0 = math.max(0, roi.left.floor());
    final x1 = math.min(img.width, roi.right.ceil());
    final y0 = math.max(0, roi.top.floor());
    // the reflection hangs below the contact, possibly below the area
    final y1 = math.min(img.height, (roi.bottom + 0.4 * bh).ceil());
    final w = x1 - x0, h = y1 - y0;
    if (w < 16 || h < 16) return null;

    final sigma = (math.min(bw, bh) / 120).clamp(1.0, 2.0);
    final edges = canny(
      img.crop(x0, y0, w, h),
      sigma: sigma,
      highScale: 0.6,
      lowRatio: 0.4,
    );
    // near-horizontal edges (the surface line, the apex) say nothing about
    // where the sides are
    final xl = List<double?>.filled(h, null);
    final xr = List<double?>.filled(h, null);
    // the drop's outline is the strongest boundary in the area; surface
    // texture and blurred background are much fainter
    final mags = [
      for (final e in edges)
        if (e.gx.abs() >= 0.25 * e.mag) e.mag,
    ];
    if (mags.length < 16) return null;
    final faint = 0.3 * percentile(mags, 0.95);
    for (final e in edges) {
      if (e.gx.abs() < 0.25 * e.mag || e.mag < faint) continue;
      final yi = e.y.round();
      if (yi < 0 || yi >= h) continue;
      if (xl[yi] == null || e.x < xl[yi]!) xl[yi] = e.x;
      if (xr[yi] == null || e.x > xr[yi]!) xr[yi] = e.x;
    }
    List<double?> clean(List<double?> v) {
      final out = List<double?>.filled(h, null);
      for (var y = 0; y < h; y++) {
        if (v[y] == null) continue;
        final win = <double>[
          for (var k = math.max(0, y - 2); k <= math.min(h - 1, y + 2); k++)
            if (v[k] != null) v[k]!,
        ]..sort();
        if (win.length >= 3 && (v[y]! - win[win.length ~/ 2]).abs() <= 2.5) {
          out[y] = v[y];
        }
      }
      return out;
    }

    return _Silhouette(x0, y0, clean(xl), clean(xr));
  }

  double? width(int y) {
    if (y < 0 || y >= h) return null;
    final a = l[y], b = r[y];
    return a == null || b == null ? null : b - a;
  }

  /// Widest outline within 12 rows above image row [iy].
  double _widthAbove(double iy) {
    final y = (iy - y0).round();
    var best = 0.0;
    for (var k = y - 12; k <= y - 1; k++) {
      best = math.max(best, width(k) ?? 0);
    }
    return best;
  }

  /// Whether one unbroken outline runs from image row [fromY] down to
  /// [toY]: a surface line under the drop has the drop standing on it.
  bool connects(double fromY, double toY) {
    final a = (fromY - y0).round(), b = (toY - y0).round() - 2;
    final ref = width(a) ?? _widthAbove(fromY);
    if (ref <= 8) return false;
    var n = 0, on = 0;
    for (var k = a + 1; k <= b; k++) {
      n++;
      if ((width(k) ?? 0) >= 0.3 * ref) on++;
    }
    return n == 0 || on >= 0.85 * n;
  }

  /// Whether an outline as wide as the drop's foot carries on below [iy].
  bool continuesBelow(double iy) {
    final foot = _widthAbove(iy);
    if (foot <= 8) return false;
    final y = (iy - y0).round();
    var n = 0, on = 0;
    for (var k = y + 3; k <= y + 14; k++) {
      if (k >= h) break;
      n++;
      if ((width(k) ?? 0) >= 0.5 * foot) on++;
    }
    return n > 0 && on > 0.5 * n;
  }
}

/// The contact line of a drop standing on a mirror-like surface (polished
/// metal, acrylic, glass), where the drop's reflection continues its outline
/// below the surface and nothing beside the drop marks the surface.
///
/// On such a surface each side of the silhouette folds back at the contact
/// point: above it the outline runs one way, below it the mirror image runs
/// back, so the outline has a sharp corner on both sides at the same height.
/// A drop's own equator also turns, but smoothly (slope ≈ 0 near it), so a
/// minimum slope on both sides of the corner keeps it from counting.
///
/// Returns the line through the two corners, or null when there is no
/// reflection to read.
BaselineGuess? _fold(_Silhouette sil, Box roi) {
  final bw = roi.width, bh = roi.height;
  final h = sil.h, x0 = sil.x0, y0 = sil.y0;
  final l = sil.l, r = sil.r;

  // x = a + s·(y − yc) over rows [from, to]; null when too few rows or the
  // outline is not straight enough there
  (double, double)? fit(List<double?> v, int from, int to, int yc) {
    var n = 0;
    var st = 0.0, sx = 0.0, stt = 0.0, stx = 0.0;
    for (var y = math.max(0, from); y <= math.min(h - 1, to); y++) {
      final x = v[y];
      if (x == null) continue;
      final t = (y - yc).toDouble();
      n++;
      st += t;
      sx += x;
      stt += t * t;
      stx += t * x;
    }
    if (n < (0.7 * (to - from + 1)).ceil()) return null;
    final den = n * stt - st * st;
    if (den.abs() < 1e-9) return null;
    final s = (n * stx - st * sx) / den;
    final a = (sx - s * st) / n;
    var ss = 0.0;
    for (var y = math.max(0, from); y <= math.min(h - 1, to); y++) {
      final x = v[y];
      if (x == null) continue;
      final e = x - (a + s * (y - yc));
      ss += e * e;
    }
    if (math.sqrt(ss / n) > 1.2) return null;
    return (a, s);
  }

  // one side's corner at yc: (corner x, corner y, sharpness), outward = the
  // direction away from the drop axis (−1 left, +1 right)
  (double, double, double)? corner(
    List<double?> v,
    int yc,
    double outward,
    int d,
    double minSlope,
    bool widest,
  ) {
    final up = fit(v, yc - d, yc - 1, yc), dn = fit(v, yc + 1, yc + d, yc);
    if (up == null || dn == null) return null;
    // going down: widest = outline moves out then back in, neck the reverse
    final su = up.$2 * outward, sd = dn.$2 * outward;
    if (widest ? !(su > 0 && sd < 0) : !(su < 0 && sd > 0)) return null;
    if (su.abs() < minSlope || sd.abs() < minSlope) return null;
    final t = (dn.$1 - up.$1) / (up.$2 - dn.$2);
    if (t.abs() > d / 2) return null;
    return (up.$1 + up.$2 * t, yc + t, math.min(su.abs(), sd.abs()));
  }

  var bestScore = 0.0;
  (double, double, double)? bestL, bestR;
  final from = math.max(15, (0.3 * bh).round());
  final to = math.min(h - 16, (bh + 0.15 * bh).round());
  for (var yc = from; yc <= to; yc++) {
    final a = l[yc], b = r[yc];
    if (a == null || b == null || b - a < 0.2 * bw) continue;
    // a round drop's own equator turns with slope ≈ (d/2 + 1)/radius
    // fit windows scale with the drop, not the area around it
    final d = (0.06 * (b - a)).round().clamp(5, 14);
    final minSlope = math.max(0.15, 2.5 * (d / 2 + 1) / ((b - a) / 2));
    for (final widest in const [true, false]) {
      final cl = corner(l, yc, -1, d, minSlope, widest);
      final cr = corner(r, yc, 1, d, minSlope, widest);
      if (cl == null || cr == null) continue;
      // both sides fold at the same height (±3°)
      if ((cl.$2 - cr.$2).abs() > 2 + 0.05 * (cr.$1 - cl.$1)) continue;
      final score = math.min(cl.$3, cr.$3);
      if (score > bestScore) {
        bestScore = score;
        bestL = cl;
        bestR = cr;
      }
    }
  }
  if (bestL == null || bestR == null) return null;
  final lx = x0 + bestL.$1, ly = y0 + bestL.$2;
  final rx = x0 + bestR.$1, ry = y0 + bestR.$2;
  // each fold is good to a px or two; closer than that reads as level
  var slope = (ry - ly) / (rx - lx);
  var ly0 = ly;
  if ((ry - ly).abs() <= math.max(2.0, 0.012 * (rx - lx))) {
    slope = 0;
    ly0 = (ly + ry) / 2;
  }
  Pt at(double ix) => Pt(ix, ly0 + (ix - lx) * slope);
  final conf = (0.6 + bestScore).clamp(0.0, 1.0);
  return BaselineGuess(at(roi.left), at(roi.right), conf);
}

/// The drop circle found by [ransacDropCircle], frame coordinates.
class DropCircle {
  const DropCircle(this.circle, this.inliers, this.confidence);

  final Circle circle;
  final List<Pt> inliers;

  /// 0..1 from inlier share, arc coverage and how far it is from the area
  /// border (server_wca `_fit_confidence`).
  final double confidence;
}

/// Frame-space bounds of the drop area: x along the baseline, y up.
class FrameBox {
  const FrameBox(this.left, this.right, this.top);

  final double left, right, top;

  double get width => right - left;

  /// Slack allowed around the area (server_wca `_roi_margin`).
  double get margin => 0.04 * width + 4;
}

/// RANSAC circle constrained to be a drop cap on the baseline (y = 0) inside
/// [box] (server_wca `_ransac_circle` + `_geometry_ok`). [pts] must all lie
/// above the baseline.
DropCircle? ransacDropCircle(
  List<Pt> pts,
  FrameBox box, {
  required double tolerance,
  required double minRadius,
  int iterations = 1500,
  int seed = 0,
}) {
  final n = pts.length;
  if (n < 12) return null;
  final rnd = math.Random(seed);
  // vote on a subsample; inliers are counted on everything afterwards
  final sample = n <= 2000
      ? pts
      : [for (var i = 0; i < 2000; i++) pts[rnd.nextInt(n)]];
  final m = box.margin;
  final maxR = 4.0 * math.max(box.width, box.top);

  bool geometryOk(Circle c) {
    if (c.r < minRadius || c.r > maxR) return false;
    // centre height above the baseline; must cross it twice
    final yc = c.cy;
    if (yc.abs() >= c.r) return false;
    final halfChord = math.sqrt(c.r * c.r - yc * yc);
    // the widest visible part: the equator when the centre is above the
    // line, else the contact points
    final halfW = yc > 0 ? c.r : halfChord;
    if (c.cx - halfW < box.left - m || c.cx + halfW > box.right + m) {
      return false;
    }
    return yc + c.r <= box.top + m; // apex inside the area
  }

  Circle? best;
  var bestCount = 0;
  final s = sample.length;
  for (var it = 0; it < iterations; it++) {
    final i = rnd.nextInt(s), j = rnd.nextInt(s), k = rnd.nextInt(s);
    if (i == j || j == k || i == k) continue;
    final c = circleFrom3(sample[i], sample[j], sample[k]);
    if (c == null || !geometryOk(c)) continue;
    var cnt = 0;
    for (final p in sample) {
      if (c.distance(p) < tolerance) cnt++;
    }
    if (cnt > bestCount) {
      bestCount = cnt;
      best = c;
    }
  }
  if (best == null) return null;

  // A backlit drop shows the light source as a bright, crisp disc inside it,
  // whose edges can outvote the softer outline. The drop is the outermost
  // cap: look for one enclosing the current circle that is still well
  // supported, and take it.
  for (var round = 0; round < 2; round++) {
    final b = best!;
    final bc = Pt(b.cx, b.cy);
    final outside = [
      for (final p in sample)
        if ((p - bc).length > b.r + 2 * tolerance) p,
    ];
    if (outside.length < 25) break;
    Circle? outer;
    var outerCount = 0;
    final o = outside.length;
    for (var it = 0; it < iterations; it++) {
      final i = rnd.nextInt(o), j = rnd.nextInt(o), k = rnd.nextInt(o);
      if (i == j || j == k || i == k) continue;
      final c = circleFrom3(outside[i], outside[j], outside[k]);
      if (c == null || !geometryOk(c)) continue;
      if ((Pt(c.cx, c.cy) - bc).length + b.r > c.r + tolerance) continue;
      var cnt = 0;
      for (final p in outside) {
        if (c.distance(p) < tolerance) cnt++;
      }
      if (cnt > outerCount) {
        outerCount = cnt;
        outer = c;
      }
    }
    if (outer == null || outerCount < math.max(20, 0.3 * bestCount)) break;
    final outerInl = [
      for (final p in outside)
        if (outer.distance(p) < tolerance) p,
    ];
    if (_coverage(outer, outerInl) < 0.6) break;
    best = outer;
    bestCount = outerCount;
  }
  var chosen = best!;

  var inl = [
    for (final p in pts)
      if (chosen.distance(p) < tolerance) p,
  ];
  if (inl.length < 25) return null;
  // least-squares polish, kept only if it still is a valid cap
  final polished = fitCircle(inl);
  if (polished != null && geometryOk(polished)) {
    final again = [
      for (final p in pts)
        if (polished.distance(p) < tolerance) p,
    ];
    if (again.length >= inl.length * 0.9) {
      chosen = polished;
      inl = again;
    }
  }
  final c = chosen;

  // confidence: inlier share + angular coverage of the visible arc
  final frac = inl.length / n;
  final coverage = _coverage(c, inl);
  var conf = 0.5 * math.min(1.0, frac / 0.45) + 0.5 * coverage;
  final halfW = c.cy > 0
      ? c.r
      : math.sqrt(math.max(0, c.r * c.r - c.cy * c.cy));
  if (c.cx - halfW < box.left + 2 ||
      c.cx + halfW > box.right - 2 ||
      c.cy + c.r > box.top - 2) {
    conf *= 0.75; // pressed against the area border
  }
  return DropCircle(c, inl, conf.clamp(0.0, 1.0));
}

/// Share of the visible arc (above the baseline, y up) that [inl] cover, in
/// 15° bins (server_wca `_fit_confidence`).
double _coverage(Circle c, List<Pt> inl) {
  final binsSeen = <int>{};
  for (final p in inl) {
    final a = math.atan2(p.y - c.cy, p.x - c.cx);
    binsSeen.add(((a + math.pi) / (math.pi / 12)).floor());
  }
  // visible arc: π + 2·asin(yc / r)
  final sArc = (c.cy / c.r).clamp(-1.0, 1.0);
  final arc = math.pi + 2 * math.asin(sArc);
  final expected = math.max(arc / (math.pi / 12), 1.0);
  return math.min(1.0, binsSeen.length / (0.85 * expected));
}
