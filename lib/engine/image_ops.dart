/// Pure-Dart image primitives for the analysis engine. No Flutter imports, so
/// everything here runs inside a background isolate.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// 8-bit grayscale image (row-major).
class GrayImage {
  GrayImage(this.width, this.height, this.pixels)
    : assert(pixels.length == width * height);

  /// From RGBA bytes (Rec. 601 luma).
  factory GrayImage.fromRgba(int width, int height, Uint8List rgba) {
    final out = Uint8List(width * height);
    for (var i = 0, j = 0; i < out.length; i++, j += 4) {
      out[i] = (rgba[j] * 299 + rgba[j + 1] * 587 + rgba[j + 2] * 114) ~/ 1000;
    }
    return GrayImage(width, height, out);
  }

  final int width;
  final int height;
  final Uint8List pixels;

  /// Area-averaged downscale so the longer side is at most [maxDim].
  GrayImage downscale(int maxDim) {
    final longest = math.max(width, height);
    if (longest <= maxDim) return this;
    final f = longest / maxDim;
    final w = (width / f).round(), h = (height / f).round();
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final y0 = (y * f).floor(), y1 = math.min(height, ((y + 1) * f).ceil());
      for (var x = 0; x < w; x++) {
        final x0 = (x * f).floor(), x1 = math.min(width, ((x + 1) * f).ceil());
        var s = 0, n = 0;
        for (var yy = y0; yy < y1; yy++) {
          final row = yy * width;
          for (var xx = x0; xx < x1; xx++) {
            s += pixels[row + xx];
            n++;
          }
        }
        out[y * w + x] = n == 0 ? 0 : s ~/ n;
      }
    }
    return GrayImage(w, h, out);
  }

  /// Float plane of the rectangle [x0, x0+w) × [y0, y0+h) (clamped).
  Plane crop(int x0, int y0, int w, int h) {
    final p = Plane(w, h);
    for (var y = 0; y < h; y++) {
      final sy = (y0 + y).clamp(0, height - 1);
      for (var x = 0; x < w; x++) {
        final sx = (x0 + x).clamp(0, width - 1);
        p.d[y * w + x] = pixels[sy * width + sx].toDouble();
      }
    }
    return p;
  }

  Plane toPlane() => crop(0, 0, width, height);
}

/// Float32 image plane.
class Plane {
  Plane(this.w, this.h) : d = Float32List(w * h);
  Plane.of(this.w, this.h, this.d);

  final int w;
  final int h;
  final Float32List d;

  double at(int x, int y) => d[y.clamp(0, h - 1) * w + x.clamp(0, w - 1)];
}

/// Separable Gaussian blur.
Plane gaussianBlur(Plane src, double sigma) {
  if (sigma <= 0) return src;
  final r = math.max(1, (sigma * 3).ceil());
  final k = Float64List(2 * r + 1);
  var sum = 0.0;
  for (var i = -r; i <= r; i++) {
    k[i + r] = math.exp(-(i * i) / (2 * sigma * sigma));
    sum += k[i + r];
  }
  for (var i = 0; i < k.length; i++) {
    k[i] /= sum;
  }
  final w = src.w, h = src.h;
  final tmp = Plane(w, h), out = Plane(w, h);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      var s = 0.0;
      for (var i = -r; i <= r; i++) {
        s += k[i + r] * src.d[row + (x + i).clamp(0, w - 1)];
      }
      tmp.d[row + x] = s;
    }
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var s = 0.0;
      for (var i = -r; i <= r; i++) {
        s += k[i + r] * tmp.d[(y + i).clamp(0, h - 1) * w + x];
      }
      out.d[y * w + x] = s;
    }
  }
  return out;
}

class Gradients {
  Gradients(this.gx, this.gy, this.mag);

  final Plane gx;
  final Plane gy;
  final Plane mag;
}

/// 3×3 Sobel derivatives.
Gradients sobel(Plane p) {
  final w = p.w, h = p.h;
  final gx = Plane(w, h), gy = Plane(w, h), mag = Plane(w, h);
  for (var y = 0; y < h; y++) {
    final ym = (y - 1).clamp(0, h - 1) * w;
    final y0 = y * w;
    final yp = (y + 1).clamp(0, h - 1) * w;
    for (var x = 0; x < w; x++) {
      final xm = (x - 1).clamp(0, w - 1), xp = (x + 1).clamp(0, w - 1);
      final a = p.d[ym + xm], b = p.d[ym + x], c = p.d[ym + xp];
      final d = p.d[y0 + xm], f = p.d[y0 + xp];
      final g = p.d[yp + xm], hh = p.d[yp + x], i = p.d[yp + xp];
      final sx = (c + 2 * f + i) - (a + 2 * d + g);
      final sy = (g + 2 * hh + i) - (a + 2 * b + c);
      gx.d[y0 + x] = sx;
      gy.d[y0 + x] = sy;
      mag.d[y0 + x] = math.sqrt(sx * sx + sy * sy);
    }
  }
  return Gradients(gx, gy, mag);
}

/// A sub-pixel edge point with its gradient.
class EdgePoint {
  const EdgePoint(this.x, this.y, this.gx, this.gy, this.mag);

  final double x;
  final double y;
  final double gx;
  final double gy;
  final double mag;
}

/// Otsu threshold of [values] (assumed ≥ 0).
double otsu(List<double> values, {int bins = 256}) {
  if (values.isEmpty) return 0;
  var maxV = 0.0;
  for (final v in values) {
    if (v > maxV) maxV = v;
  }
  if (maxV <= 0) return 0;
  final hist = List<int>.filled(bins, 0);
  for (final v in values) {
    hist[math.min(bins - 1, (v / maxV * (bins - 1)).round())]++;
  }
  final total = values.length;
  var sumAll = 0.0;
  for (var i = 0; i < bins; i++) {
    sumAll += i * hist[i];
  }
  var sumB = 0.0, wB = 0, best = 0.0, bestT = 0;
  for (var t = 0; t < bins; t++) {
    wB += hist[t];
    if (wB == 0) continue;
    final wF = total - wB;
    if (wF == 0) break;
    sumB += t * hist[t];
    final mB = sumB / wB, mF = (sumAll - sumB) / wF;
    final between = wB * wF * (mB - mF) * (mB - mF);
    if (between > best) {
      best = between;
      bestT = t;
    }
  }
  return bestT / (bins - 1) * maxV;
}

/// Canny edge detector with sub-pixel localisation (parabolic fit across the
/// edge). Thresholds default to Otsu on the non-maximum-suppressed
/// magnitudes; [lowRatio] × high for hysteresis.
List<EdgePoint> canny(
  Plane img, {
  double sigma = 1.2,
  double? high,
  double highScale = 1,
  double lowRatio = 0.45,
  int border = 2,
}) {
  final g = sobel(gaussianBlur(img, sigma));
  final w = img.w, h = img.h;
  final keep = Float32List(w * h); // NMS magnitude, 0 = suppressed
  final offX = Float32List(w * h), offY = Float32List(w * h);
  final kept = <double>[];

  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final m = g.mag.d[i];
      if (m < 1e-3) continue;
      final ax = g.gx.d[i], ay = g.gy.d[i];
      // quantise gradient direction to one of 4 neighbour pairs
      int dx, dy;
      final angle = math.atan2(ay, ax);
      var a = angle < 0 ? angle + math.pi : angle; // 0..π
      if (a < math.pi / 8 || a >= 7 * math.pi / 8) {
        dx = 1;
        dy = 0;
      } else if (a < 3 * math.pi / 8) {
        dx = 1;
        dy = 1;
      } else if (a < 5 * math.pi / 8) {
        dx = 0;
        dy = 1;
      } else {
        dx = -1;
        dy = 1;
      }
      final m1 = g.mag.d[(y + dy) * w + (x + dx)];
      final m2 = g.mag.d[(y - dy) * w + (x - dx)];
      if (m < m1 || m < m2) continue;
      if (m == m1 && m == m2) continue; // plateau
      keep[i] = m;
      kept.add(m);
      // parabolic peak offset along (dx, dy)
      final den = m2 - 2 * m + m1;
      var t = den.abs() < 1e-9 ? 0.0 : 0.5 * (m2 - m1) / den;
      t = t.clamp(-0.5, 0.5);
      offX[i] = t * dx;
      offY[i] = t * dy;
    }
  }
  if (kept.isEmpty) return const [];
  final hi = high ?? otsu(kept) * highScale;
  final lo = hi * lowRatio;

  final state = Uint8List(w * h); // 0 none, 1 weak, 2 edge
  final stack = <int>[];
  for (var i = 0; i < keep.length; i++) {
    final m = keep[i];
    if (m >= hi) {
      state[i] = 2;
      stack.add(i);
    } else if (m >= lo) {
      state[i] = 1;
    }
  }
  while (stack.isNotEmpty) {
    final i = stack.removeLast();
    final x = i % w, y = i ~/ w;
    for (var yy = y - 1; yy <= y + 1; yy++) {
      if (yy < 0 || yy >= h) continue;
      for (var xx = x - 1; xx <= x + 1; xx++) {
        if (xx < 0 || xx >= w) continue;
        final j = yy * w + xx;
        if (state[j] == 1) {
          state[j] = 2;
          stack.add(j);
        }
      }
    }
  }

  final out = <EdgePoint>[];
  for (var y = border; y < h - border; y++) {
    for (var x = border; x < w - border; x++) {
      final i = y * w + x;
      if (state[i] != 2) continue;
      out.add(
        EdgePoint(
          x + offX[i].toDouble(),
          y + offY[i].toDouble(),
          g.gx.d[i],
          g.gy.d[i],
          g.mag.d[i],
        ),
      );
    }
  }
  return out;
}

double median(List<double> v) {
  if (v.isEmpty) return 0;
  final s = [...v]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

double percentile(List<double> v, double p) {
  if (v.isEmpty) return 0;
  final s = [...v]..sort();
  return s[((s.length - 1) * p).round().clamp(0, s.length - 1)];
}
