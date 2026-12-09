import 'dart:math' as math;
import 'dart:typed_data';

import 'package:surfeye2/engine/geometry.dart';
import 'package:surfeye2/engine/image_ops.dart';
import 'package:surfeye2/engine/young_laplace.dart';

/// A rendered sessile drop with a known Young–Laplace contact angle.
class SynthDrop {
  SynthDrop(this.image, this.thetaDeg, this.p1, this.p2, this.cl, this.cr);

  final GrayImage image;
  final double thetaDeg;

  /// Baseline end points (image px), far outside the drop.
  final Pt p1, p2;

  /// True contact points (image px).
  final Pt cl, cr;
}

/// Renders a backlit drop (dark) on a substrate (mid gray) under a bright
/// background, 4×4 supersampled. [b] apex radius in px, [beta] Bond number.
/// [highlight] adds the bright reflection a real backlit drop shows inside.
SynthDrop renderDrop({
  required double thetaDeg,
  double b = 90,
  double beta = 0.3,
  int width = 640,
  int height = 480,
  double baselineY = 330,
  double tiltDeg = 0,
  double noise = 4,
  int seed = 1,
  bool highlight = false,
  double dropGray = 35,
}) {
  final prof = YlProfile.compute(beta, zMax: 50, ds: 0.002);
  // depth where φ = θ
  final th = thetaDeg * math.pi / 180;
  var zc = prof.zEnd;
  for (var i = 1; i < prof.length; i++) {
    if (prof.phi[i] >= th) {
      final t = (th - prof.phi[i - 1]) / (prof.phi[i] - prof.phi[i - 1]);
      zc = prof.z[i - 1] + t * (prof.z[i] - prof.z[i - 1]);
      break;
    }
  }
  final xc = prof.xAtZ(zc)!;
  final cx = width / 2;
  final a = tiltDeg * math.pi / 180;
  final c = math.cos(a), s = math.sin(a);
  // baseline through (cx, baselineY) with direction (c, s)
  final p1 = Pt(cx - 280 * c, baselineY - 280 * s);
  final p2 = Pt(cx + 280 * c, baselineY + 280 * s);
  final frame = BaselineFrame(p1, p2);
  final apexX = 280.0; // frame X of the drop axis (= cx)
  final apexY = zc * b;

  double shade(double x, double y) {
    final f = frame.toFrame(x, y);
    if (f.y < 0) return 85; // substrate
    final z = (apexY - f.y) / b;
    if (z >= 0) {
      final r = prof.xAtZ(z);
      if (r != null && (f.x - apexX).abs() <= r * b) {
        // the backlight seen through the drop: a bright disc inside it
        if (highlight) {
          final dx = f.x - apexX, dy = f.y - apexY * 0.42;
          if (dx * dx + dy * dy < (0.5 * b) * (0.5 * b)) return 252;
        }
        return dropGray; // drop
      }
    }
    return 205;
  }

  final rnd = math.Random(seed);
  final px = Uint8List(width * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var sum = 0.0;
      for (var j = 0; j < 4; j++) {
        for (var i = 0; i < 4; i++) {
          sum += shade(x + (i + 0.5) / 4 - 0.5, y + (j + 0.5) / 4 - 0.5);
        }
      }
      var v = sum / 16;
      if (noise > 0) {
        // Box–Muller
        final u1 = rnd.nextDouble().clamp(1e-9, 1.0), u2 = rnd.nextDouble();
        v += noise * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
      }
      px[y * width + x] = v.round().clamp(0, 255);
    }
  }
  return SynthDrop(
    GrayImage(width, height, px),
    thetaDeg,
    p1,
    p2,
    frame.toImage(Pt(apexX - xc * b, 0)),
    frame.toImage(Pt(apexX + xc * b, 0)),
  );
}
