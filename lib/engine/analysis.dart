/// Contact-angle analysis of one drop: edge extraction around the drop area,
/// outline selection, ellipse and Young–Laplace fits.
library;

import 'dart:math' as math;

import 'geometry.dart';
import 'image_ops.dart';
import 'region.dart';
import 'young_laplace.dart';

/// Axis-aligned rectangle in image pixels.
class Box {
  const Box(this.left, this.top, this.width, this.height);

  factory Box.fromJson(List<dynamic> j) => Box(
    (j[0] as num).toDouble(),
    (j[1] as num).toDouble(),
    (j[2] as num).toDouble(),
    (j[3] as num).toDouble(),
  );

  final double left, top, width, height;

  double get right => left + width;
  double get bottom => top + height;

  bool contains(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;

  Box scale(double f) => Box(left * f, top * f, width * f, height * f);

  List<double> toJson() => [left, top, width, height];

  @override
  String toString() =>
      'Box(${left.toStringAsFixed(1)}, ${top.toStringAsFixed(1)}, '
      '${width.toStringAsFixed(1)}×${height.toStringAsFixed(1)})';
}

/// Where to look: the drop area and the baseline (both in image pixels).
class DropSetup {
  const DropSetup({required this.roi, required this.p1, required this.p2});

  factory DropSetup.fromJson(Map<String, dynamic> j) => DropSetup(
    roi: Box.fromJson(j['roi'] as List),
    p1: _pt(j['p1']),
    p2: _pt(j['p2']),
  );

  final Box roi;
  final Pt p1;
  final Pt p2;

  DropSetup scale(double f) =>
      DropSetup(roi: roi.scale(f), p1: p1 * f, p2: p2 * f);

  Map<String, Object> toJson() => {
    'roi': roi.toJson(),
    'p1': [p1.x, p1.y],
    'p2': [p2.x, p2.y],
  };
}

Pt _pt(Object? j) {
  final l = j as List;
  return Pt((l[0] as num).toDouble(), (l[1] as num).toDouble());
}

List<List<double>> _ptsJson(List<Pt> pts) => [
  for (final p in pts) [_r(p.x), _r(p.y)],
];

List<Pt> _ptsFrom(Object? j) => [
  for (final p in (j as List? ?? const [])) _pt(p),
];

double _r(double v) => (v * 100).roundToDouble() / 100;
double _r6(double v) => (v * 1e6).roundToDouble() / 1e6;

/// Everything measured on one drop. Coordinates are image pixels of the
/// analysed image ([imageWidth] × [imageHeight]).
class DropAnalysis {
  const DropAnalysis({
    required this.imageWidth,
    required this.imageHeight,
    required this.setup,
    required this.thetaL,
    required this.thetaR,
    required this.ellipseL,
    required this.ellipseR,
    required this.thetaYL,
    required this.usedYoungLaplace,
    required this.bond,
    required this.ylRms,
    required this.ellipseRms,
    required this.widthPx,
    required this.heightPx,
    required this.tiltDeg,
    required this.confidence,
    required this.reviewReason,
    required this.contactL,
    required this.contactR,
    required this.outline,
    required this.ylOutline,
    required this.points,
    this.ellipse,
    this.manual = false,
  });

  factory DropAnalysis.fromJson(Map<String, dynamic> j) => DropAnalysis(
    imageWidth: j['w'] as int,
    imageHeight: j['h'] as int,
    setup: DropSetup.fromJson(j['setup'] as Map<String, dynamic>),
    thetaL: (j['tl'] as num).toDouble(),
    thetaR: (j['tr'] as num).toDouble(),
    ellipseL: (j['el'] as num).toDouble(),
    ellipseR: (j['er'] as num).toDouble(),
    thetaYL: (j['tyl'] as num?)?.toDouble(),
    usedYoungLaplace: j['yl'] as bool,
    bond: (j['bond'] as num).toDouble(),
    ylRms: (j['ylRms'] as num?)?.toDouble(),
    ellipseRms: (j['eRms'] as num).toDouble(),
    widthPx: (j['wPx'] as num).toDouble(),
    heightPx: (j['hPx'] as num).toDouble(),
    tiltDeg: (j['tilt'] as num).toDouble(),
    confidence: (j['conf'] as num).toDouble(),
    reviewReason: j['review'] as String?,
    contactL: _pt(j['cl']),
    contactR: _pt(j['cr']),
    outline: _ptsFrom(j['outline']),
    ylOutline: _ptsFrom(j['ylOutline']),
    points: _ptsFrom(j['points']),
    ellipse: j['ell'] == null
        ? null
        : EllipseParams.fromJson(j['ell'] as List<dynamic>),
    manual: j['man'] == true,
  );

  final int imageWidth;
  final int imageHeight;
  final DropSetup setup;

  /// Reported left/right contact angles (°).
  final double thetaL;
  final double thetaR;

  /// Ellipse tangent angles (°).
  final double ellipseL;
  final double ellipseR;

  /// Young–Laplace angle (°) when the fit converged.
  final double? thetaYL;
  final bool usedYoungLaplace;
  final double bond;
  final double? ylRms;
  final double ellipseRms;
  final double widthPx;
  final double heightPx;
  final double tiltDeg;
  final double confidence;
  final String? reviewReason;

  /// Contact points, image px.
  final Pt contactL;
  final Pt contactR;

  /// Fitted ellipse above the baseline, image px.
  final List<Pt> outline;

  /// Young–Laplace profile (left contact → apex → right contact), image px.
  final List<Pt> ylOutline;

  /// Edge points used for the fit (thinned), image px.
  final List<Pt> points;

  /// The fitted ellipse, image px (editable on the calibration page).
  final EllipseParams? ellipse;

  /// The angles come from an ellipse the user adjusted by hand.
  final bool manual;

  double get angle => (thetaL + thetaR) / 2;

  double get uncertainty {
    var u = (thetaL - thetaR).abs() / 2;
    if (thetaYL != null) {
      u = math.max(u, ((ellipseL + ellipseR) / 2 - thetaYL!).abs() / 2);
    }
    return math.max(0.1, u);
  }

  Map<String, Object?> toJson() => {
    'w': imageWidth,
    'h': imageHeight,
    'setup': setup.toJson(),
    'tl': _r(thetaL),
    'tr': _r(thetaR),
    'el': _r(ellipseL),
    'er': _r(ellipseR),
    'tyl': thetaYL == null ? null : _r(thetaYL!),
    'yl': usedYoungLaplace,
    'bond': _r(bond * 100) / 100,
    'ylRms': ylRms == null ? null : _r(ylRms!),
    'eRms': _r(ellipseRms),
    'wPx': _r(widthPx),
    'hPx': _r(heightPx),
    'tilt': _r(tiltDeg),
    'conf': _r(confidence),
    'review': reviewReason,
    'cl': [_r(contactL.x), _r(contactL.y)],
    'cr': [_r(contactR.x), _r(contactR.y)],
    'outline': _ptsJson(outline),
    'ylOutline': _ptsJson(ylOutline),
    'points': _ptsJson(points),
    'ell': ellipse?.toJson().map(_r6).toList(),
    'man': manual,
  };
}

class AnalysisException implements Exception {
  const AnalysisException(this.message, {this.ellipse});

  /// User-facing (Indonesian) explanation.
  final String message;

  /// The ellipse that was fitted before the failure (image px), so the user
  /// can still adjust it by hand.
  final EllipseParams? ellipse;

  @override
  String toString() => 'AnalysisException: $message';
}

/// Measures the drop inside [setup] on [img].
DropAnalysis analyzeDrop(GrayImage img, DropSetup setup) {
  final roi = setup.roi;
  final frame = BaselineFrame(setup.p1, setup.p2);
  if (frame.length < 4) {
    throw const AnalysisException('Garis dasar terlalu pendek.');
  }

  // --- edges in the drop area (with a small margin), plus some room beside
  // it to recognise background lines running through the area ---
  final margin = math.max(6.0, 0.06 * math.max(roi.width, roi.height));
  final sideW = math.max(margin, 0.5 * roi.width);
  final x0 = math.max(0, (roi.left - sideW).floor());
  final y0 = math.max(0, (roi.top - margin).floor());
  final x1 = math.min(img.width, (roi.right + sideW).ceil());
  final y1 = math.min(img.height, (roi.bottom + margin).ceil());
  if (x1 - x0 < 12 || y1 - y0 < 12) {
    throw const AnalysisException('Area tetesan terlalu kecil.');
  }
  final plane = img.crop(x0, y0, x1 - x0, y1 - y0);
  final size = math.max(roi.width, roi.height);
  final sigma = (size / 220).clamp(1.0, 2.2);

  // Frame coordinates; keep points inside the drop area and above the
  // baseline (reflections sit below it).
  final aboveMin = math.max(2.0, 0.01 * roi.height);
  // Hand-drawn boxes often end right on the contact points; keep a little
  // outside them so the outline near the surface is not cut off.
  final slack = math.max(4.0, 0.08 * math.min(roi.width, roi.height));
  final area = Box(
    roi.left - slack,
    roi.top - slack,
    roi.width + 2 * slack,
    roi.height + 2 * slack,
  );
  // the area in frame coordinates (x along the baseline, y up)
  var fl = double.infinity, fr = -double.infinity, ft = -double.infinity;
  for (final (cx, cy) in [
    (roi.left, roi.top),
    (roi.right, roi.top),
    (roi.left, roi.bottom),
    (roi.right, roi.bottom),
  ]) {
    final f = frame.toFrame(cx, cy);
    fl = math.min(fl, f.x);
    fr = math.max(fr, f.x);
    ft = math.max(ft, f.y);
  }
  if (ft < aboveMin + 4) {
    throw const AnalysisException(
      'Garis dasar berada di atas area tetesan. Geser garis dasar ke '
      'permukaan di bawah tetesan.',
    );
  }
  // Everything measured must lie inside the area the user drew: a baseline
  // below its bottom would let the fit run outside it.
  final bottomAbove =
      (frame.toFrame(roi.left, roi.bottom).y +
          frame.toFrame(roi.right, roi.bottom).y) /
      2;
  if (bottomAbove > math.max(8.0, 0.06 * roi.height)) {
    throw const AnalysisException(
      'Garis dasar berada di bawah area tetesan. Perbesar kotak sampai ke '
      'permukaan, atau geser garis dasar ke titik kontak.',
    );
  }
  final fbox = FrameBox(fl, fr, ft);

  // --- the drop: a cap-shaped RANSAC circle, over several edge thresholds ---
  // (SurfEye 1 server: detect_droplet_bbox)
  var pts = <Pt>[];
  var normals = <Pt>[];
  DropCircle? found;
  for (final hs in const [1.0, 0.6, 0.35]) {
    final edges = canny(plane, sigma: sigma, highScale: hs, lowRatio: 0.4);
    var p = <Pt>[], nrm = <Pt>[];
    // horizontal edges beside the area, per row (frame y)
    final sideRows = <int, int>{};
    for (final e in edges) {
      final ix = e.x + x0, iy = e.y + y0;
      final f = frame.toFrame(ix, iy);
      final g = frame.vecToFrame(e.gx, e.gy);
      final gl = g.length;
      final n = gl < 1e-9 ? const Pt(0, 0) : g * (1 / gl);
      if (!area.contains(ix, iy)) {
        final beside =
            f.x < fbox.left - fbox.margin || f.x > fbox.right + fbox.margin;
        if (beside && iy >= area.top && iy <= area.bottom && n.y.abs() > 0.9) {
          sideRows.update(f.y.round(), (c) => c + 1, ifAbsent: () => 1);
        }
        continue;
      }
      if (f.y < aboveMin) continue;
      p.add(f);
      nrm.add(n);
    }
    // A drop outline never runs out past the sides of its area: horizontal
    // edges on rows that continue beside it are the substrate, its far
    // edge or the background, not the drop.
    final besideCols =
        math.max(0.0, roi.left - slack - x0) +
        math.max(0.0, x1 - roi.right - slack);
    if (besideCols >= 10) {
      final lineRows = <int>{
        for (final MapEntry(:key, :value) in sideRows.entries)
          if (value >= 0.3 * besideCols) ...[key - 1, key, key + 1],
      };
      if (lineRows.isNotEmpty) {
        final kp = <Pt>[], kn = <Pt>[];
        for (var i = 0; i < p.length; i++) {
          if (nrm[i].y.abs() > 0.9 && lineRows.contains(p[i].y.round())) {
            continue;
          }
          kp.add(p[i]);
          kn.add(nrm[i]);
        }
        p = kp;
        nrm = kn;
      }
    }
    final dc = ransacDropCircle(
      p,
      fbox,
      tolerance: math.max(2.0, 0.01 * size),
      minRadius: math.max(4.0, 0.04 * math.min(roi.width, roi.height)),
    );
    if (dc == null) continue;
    if (found == null) {
      found = dc;
      pts = p;
      normals = nrm;
      continue;
    }
    // A faint outline only shows at the low thresholds, around the crisp
    // reflection the high ones find: a well-supported circle enclosing the
    // current one is the drop. Otherwise the more confident one wins.
    final a = found.circle, b = dc.circle;
    final tolE = math.max(2.0, 0.01 * size);
    final encloses =
        b.r > a.r + 2 * tolE &&
        (Pt(b.cx, b.cy) - Pt(a.cx, a.cy)).length + a.r <= b.r + tolE;
    final enclosed =
        a.r > b.r + 2 * tolE &&
        (Pt(a.cx, a.cy) - Pt(b.cx, b.cy)).length + b.r <= a.r + tolE;
    final better = encloses
        ? dc.confidence >= 0.5
        : !enclosed && dc.confidence > found.confidence;
    if (better) {
      found = dc;
      pts = p;
      normals = nrm;
    }
  }
  if (found == null) {
    throw const AnalysisException(
      'Tetesan tidak ditemukan di area ini. Pastikan kotak mencakup seluruh '
      'tetesan dan garis dasar berada di permukaan.',
    );
  }
  final circle = found.circle;

  // --- iterative band selection around the model ---
  // Per ~1 px of arc only the outermost aligned edge is kept, so glints and
  // reflections inside the drop never pull the fit inwards.
  final capH = circle.cy + circle.r;
  final halfW = circle.cy > 0
      ? circle.r
      : math.sqrt(math.max(1, circle.r * circle.r - circle.cy * circle.cy));
  final scale = math.max(6.0, math.sqrt(capH * halfW));
  double Function(Pt) dist = circle.distance;
  Pt Function(Pt) normalAt = (p) {
    final v = p - Pt(circle.cx, circle.cy);
    final l = v.length;
    return l < 1e-9 ? const Pt(0, 1) : v * (1 / l);
  };
  var center = Pt(circle.cx, circle.cy);
  var radius = circle.r;
  Conic? conic;
  var sel = <Pt>[];
  for (final band in const [0.1, 0.07, 0.05, 0.04]) {
    final tol = math.max(1.5, band * scale);
    final bins = <int, Pt>{};
    final binRad = <int, double>{};
    for (var i = 0; i < pts.length; i++) {
      final p = pts[i];
      if (dist(p) > tol) continue;
      final n = normalAt(p);
      if ((n.dot(normals[i])).abs() < 0.55) continue;
      final v = p - center;
      final key = (math.atan2(v.y, v.x) * radius).floor();
      final rad = v.length;
      if (rad > (binRad[key] ?? -1)) {
        binRad[key] = rad;
        bins[key] = p;
      }
    }
    final next = bins.values.toList();
    if (next.length < 10) break;
    sel = next;
    final c = fitEllipse(sel);
    final ep = c?.params();
    if (c == null || ep == null) break;
    conic = c;
    center = Pt(ep.cx, ep.cy);
    radius = math.max(ep.rx, ep.ry).clamp(1.0, 1e5);
    dist = c.sampson;
    normalAt = (p) {
      final g = c.gradient(p);
      final l = g.length;
      return l < 1e-12 ? const Pt(0, 1) : g * (1 / l);
    };
  }
  if (sel.length < 10) sel = found.inliers;

  // The ellipse is kept only when it is a sane cap that clearly fits better
  // than a circle (server_wca: ratio ≤ 1.6, inside the area, RMS < 0.85×);
  // a free ellipse on a short arc can bend anywhere.
  final circFit = fitCircle(sel);
  final circ = circFit != null && circFit.cy.abs() < circFit.r
      ? circFit
      : circle;
  double rmsOf(double Function(Pt) d) {
    var sum = 0.0;
    for (final p in sel) {
      final v = d(p);
      sum += v * v;
    }
    return math.sqrt(sum / sel.length);
  }

  final circRms = rmsOf(circ.distance);
  final ep = conic?.params();
  var useEllipse = false;
  if (conic != null && ep != null) {
    final xsE = conic.intersectHorizontal(0);
    final ratio =
        math.max(ep.rx, ep.ry) / math.max(1e-6, math.min(ep.rx, ep.ry));
    final m = fbox.margin;
    useEllipse =
        xsE.length == 2 &&
        ratio <= 1.6 &&
        math.min(ep.rx, ep.ry) >= 3 &&
        xsE[0] >= fbox.left - m &&
        xsE[1] <= fbox.right + m &&
        rmsOf(conic.sampson) < 0.85 * circRms;
  }
  final Conic fit = useEllipse
      ? conic!
      : EllipseParams(circ.cx, circ.cy, circ.r, circ.r, 0).toConic();

  // --- ellipse angles ---
  final xs = fit.intersectHorizontal(0);
  final params = fit.params()!;
  if (xs.length != 2) {
    throw AnalysisException(
      'Elips tidak memotong garis dasar. Geser garis dasar ke titik kontak '
      'atau sesuaikan elips.',
      ellipse: frame.ellipseToImage(params),
    );
  }
  var cl = Pt(xs[0], 0), cr = Pt(xs[1], 0);
  final tl = fit.upTangent(cl), tr = fit.upTangent(cr);
  final ellL = math.atan2(tl.y, tl.x) * 180 / math.pi;
  final ellR = math.atan2(tr.y, -tr.x) * 180 / math.pi;
  var eSum = 0.0;
  for (final p in sel) {
    final d = fit.sampson(p);
    eSum += d * d;
  }
  final eRms = math.sqrt(eSum / sel.length);

  // --- Young–Laplace ---
  final initC = fitCircle(sel) ?? circle;
  final fitPts = _thin(sel, 700);
  final yl = fitYoungLaplace(fitPts, initC);
  var apexY = 0.0;
  for (var t = 0.0; t < 2 * math.pi; t += 0.01) {
    apexY = math.max(apexY, params.pointAt(t).y);
  }
  final heightPx = yl?.apexY ?? apexY;
  final ylOk =
      yl != null &&
      yl.rms < math.max(1.5, 0.03 * heightPx) &&
      yl.thetaDeg > 1 &&
      yl.thetaDeg < 179.5 &&
      (yl.thetaDeg - (ellL + ellR) / 2).abs() < 20;
  if (ylOk && yl.contactHalfWidth > 0) {
    // the Young–Laplace contact points are more accurate than the ellipse's
    cl = Pt(yl.apexX - yl.contactHalfWidth, 0);
    cr = Pt(yl.apexX + yl.contactHalfWidth, 0);
  }
  final widthPx = cr.x - cl.x;

  final double angL, angR;
  if (ylOk) {
    final asym = (ellL - ellR) / 2;
    angL = yl.thetaDeg + asym;
    angR = yl.thetaDeg - asym;
  } else {
    angL = ellL;
    angR = ellR;
  }

  // --- confidence ---
  var leftN = 0, rightN = 0, lowN = 0;
  final mid = (cl.x + cr.x) / 2;
  for (final p in sel) {
    if (p.x < mid) {
      leftN++;
    } else {
      rightN++;
    }
    if (p.y < 0.35 * heightPx) lowN++;
  }
  final reasons = <String>[];
  var conf = 1.0;
  if (found.confidence < 0.6) {
    conf *= 0.5 + 0.8 * found.confidence;
    reasons.add('Kontur tetesan kurang lengkap');
  }
  final balance =
      math.min(leftN, rightN) / math.max(1, math.max(leftN, rightN));
  if (balance < 0.5) {
    conf *= 0.5 + balance;
    reasons.add('Satu sisi kontur kurang jelas');
  }
  final fitRel = (ylOk ? yl.rms : eRms) / math.max(4, heightPx);
  if (fitRel > 0.02) {
    conf *= math.max(0.3, 1 - (fitRel - 0.02) * 12);
    reasons.add('Kontur tidak mulus');
  }
  if (lowN < 6) {
    conf *= 0.7;
    reasons.add('Tepi dekat garis dasar sedikit');
  }
  final asym = (angL - angR).abs();
  if (asym > 6) {
    conf *= math.max(0.4, 1 - (asym - 6) / 20);
    reasons.add('Sudut kiri dan kanan berbeda ${asym.toStringAsFixed(1)}°');
  }
  if (yl != null && !ylOk) {
    conf *= 0.8;
    reasons.add('Model Young–Laplace tidak konvergen, memakai elips');
  }
  if (heightPx < 8) {
    conf *= 0.75;
    reasons.add('Tetesan terlalu kecil di foto');
  }
  conf = conf.clamp(0.0, 1.0);

  // --- outlines back to image coordinates ---
  final outline = _arcAbove(params, xs, frame);
  final ylOutline = <Pt>[];
  if (yl != null) {
    final half = yl.halfOutline();
    ylOutline.addAll(
      half.reversed.map((p) => frame.toImage(Pt(2 * yl.apexX - p.x, p.y))),
    );
    ylOutline.addAll(half.skip(1).map(frame.toImage));
  }

  return DropAnalysis(
    imageWidth: img.width,
    imageHeight: img.height,
    setup: setup,
    thetaL: angL,
    thetaR: angR,
    ellipseL: ellL,
    ellipseR: ellR,
    thetaYL: ylOk ? yl.thetaDeg : null,
    usedYoungLaplace: ylOk,
    bond: ylOk ? yl.beta : 0,
    ylRms: yl?.rms,
    ellipseRms: eRms,
    widthPx: widthPx,
    heightPx: heightPx,
    tiltDeg: frame.tiltDeg,
    confidence: conf,
    reviewReason: conf < autoAcceptConfidence && reasons.isNotEmpty
        ? reasons.join('. ')
        : null,
    contactL: frame.toImage(cl),
    contactR: frame.toImage(cr),
    outline: outline,
    ylOutline: ylOutline,
    points: _thin(sel, 160).map(frame.toImage).toList(),
    ellipse: frame.ellipseToImage(params),
  );
}

/// The ellipse arc above the baseline (frame coordinates in, image px out),
/// from the left contact over the top to the right one.
List<Pt> _arcAbove(EllipseParams params, List<double> xs, BaselineFrame frame) {
  const steps = 240;
  final ring = [
    for (var i = 0; i < steps; i++) params.pointAt(2 * math.pi * i / steps),
  ];
  var start = 0;
  for (var i = 0; i < steps; i++) {
    if (ring[i].y < 0 && ring[(i + 1) % steps].y >= 0) start = i + 1;
  }
  final outline = <Pt>[Pt(xs[0], 0)];
  for (var k = 0; k < steps; k++) {
    final p = ring[(start + k) % steps];
    if (p.y < 0) break;
    outline.add(p);
  }
  outline.add(Pt(xs[1], 0));
  if (outline.length > 3 && outline[1].x > outline[outline.length - 2].x) {
    // walked right→left: flip the inner points
    final inner = outline.sublist(1, outline.length - 1).reversed.toList();
    outline
      ..removeRange(1, outline.length - 1)
      ..insertAll(1, inner);
  }
  return [for (final p in outline) frame.toImage(p)];
}

/// Where an ellipse meets a baseline, with its tangents there.
class EllipseContact {
  const EllipseContact({
    required this.contactL,
    required this.contactR,
    required this.thetaL,
    required this.thetaR,
    required this.tangentL,
    required this.tangentR,
  });

  /// Contact points, image px.
  final Pt contactL, contactR;

  /// Contact angles (°), measured inside the drop.
  final double thetaL, thetaR;

  /// Unit tangents (image space) leaving each contact point into the drop's
  /// side of the baseline.
  final Pt tangentL, tangentR;

  double get mean => (thetaL + thetaR) / 2;
}

/// Contact angles of the ellipse [e] (image px) on the baseline [p1]–[p2].
/// Null when they don't meet. Cheap enough to run on every drag frame.
EllipseContact? measureEllipse(EllipseParams e, Pt p1, Pt p2) {
  if ((p2 - p1).length < 1 || e.rx < 0.5 || e.ry < 0.5) return null;
  final frame = BaselineFrame(p1, p2);
  final conic = frame.ellipseToFrame(e).toConic();
  final xs = conic.intersectHorizontal(0);
  if (xs.length != 2 || xs[1] - xs[0] < 0.5) return null;
  final cl = Pt(xs[0], 0), cr = Pt(xs[1], 0);
  final tl = conic.upTangent(cl), tr = conic.upTangent(cr);
  return EllipseContact(
    contactL: frame.toImage(cl),
    contactR: frame.toImage(cr),
    thetaL: math.atan2(tl.y, tl.x) * 180 / math.pi,
    thetaR: math.atan2(tr.y, -tr.x) * 180 / math.pi,
    tangentL: frame.vecToImage(tl),
    tangentR: frame.vecToImage(tr),
  );
}

/// A result made from an ellipse the user placed or adjusted by hand.
/// Throws when the ellipse does not meet the baseline.
DropAnalysis manualAnalysis({
  required int imageWidth,
  required int imageHeight,
  required DropSetup setup,
  required EllipseParams ellipse,
}) {
  final m = measureEllipse(ellipse, setup.p1, setup.p2);
  if (m == null) {
    throw AnalysisException(
      'Elips tidak memotong garis dasar.',
      ellipse: ellipse,
    );
  }
  final frame = BaselineFrame(setup.p1, setup.p2);
  final fe = frame.ellipseToFrame(ellipse);
  final cl = frame.toFrame(m.contactL.x, m.contactL.y);
  final cr = frame.toFrame(m.contactR.x, m.contactR.y);
  var top = 0.0;
  for (var t = 0.0; t < 2 * math.pi; t += 0.01) {
    top = math.max(top, fe.pointAt(t).y);
  }
  return DropAnalysis(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    setup: setup,
    thetaL: m.thetaL,
    thetaR: m.thetaR,
    ellipseL: m.thetaL,
    ellipseR: m.thetaR,
    thetaYL: null,
    usedYoungLaplace: false,
    bond: 0,
    ylRms: null,
    ellipseRms: 0,
    widthPx: cr.x - cl.x,
    heightPx: top,
    tiltDeg: frame.tiltDeg,
    confidence: 1,
    reviewReason: null,
    contactL: m.contactL,
    contactR: m.contactR,
    outline: _arcAbove(fe, [cl.x, cr.x], frame),
    ylOutline: const [],
    points: const [],
    ellipse: ellipse,
    manual: true,
  );
}

/// Results at or above this confidence are accepted without asking the user
/// to check the drop area and baseline.
const autoAcceptConfidence = 0.75;

List<Pt> _thin(List<Pt> pts, int max) {
  if (pts.length <= max) return pts;
  final step = pts.length / max;
  return [for (var i = 0; i < max; i++) pts[(i * step).floor()]];
}
