import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:surfeye2/engine/analysis.dart';
import 'package:surfeye2/engine/detect.dart';
import 'package:surfeye2/engine/geometry.dart';
import 'package:surfeye2/engine/image_ops.dart';
import 'package:surfeye2/engine/region.dart';
import 'package:surfeye2/engine/young_laplace.dart';

import 'engine/synth.dart';

Future<GrayImage> loadFixture(String name) async {
  final bytes = File('test/fixtures/$name').readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData();
  return GrayImage.fromRgba(
    frame.image.width,
    frame.image.height,
    data!.buffer.asUint8List(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('geometry', () {
    test('ellipse fit recovers a known ellipse and its tangent angles', () {
      const e = EllipseParams(10, -20, 60, 35, 0.3);
      final pts = [for (var t = 0.0; t < 6.28; t += 0.05) e.pointAt(t)];
      final c = fitEllipse(pts)!;
      final p = c.params()!;
      expect(p.cx, closeTo(10, 1e-6));
      expect(p.cy, closeTo(-20, 1e-6));
      expect(
        {p.rx.toStringAsFixed(4), p.ry.toStringAsFixed(4)},
        {'60.0000', '35.0000'},
      );
      for (final q in pts) {
        expect(c.sampson(q), lessThan(1e-6));
      }
    });

    test('circle cap angle from the conic tangent', () {
      // circle radius 50 centred 30 below the baseline → θ = acos(30/50)
      final pts = [
        for (var t = 0.2; t < 2.9; t += 0.02)
          Pt(50 * math.cos(t), -30 + 50 * math.sin(t)),
      ];
      final c = fitEllipse(pts)!;
      final xs = c.intersectHorizontal(0);
      final tl = c.upTangent(Pt(xs[0], 0));
      final deg = math.atan2(tl.y, tl.x) * 180 / math.pi;
      expect(deg, closeTo(math.acos(30 / 50) * 180 / math.pi, 1e-4));
    });

    test('Young–Laplace profile with β = 0 is a sphere', () {
      final p = YlProfile.compute(0, zMax: 1.5, ds: 0.002);
      // unit sphere: x² + (1 - z)² = 1, φ = acos(1 - z)
      final phi = p.phiAtZ(0.5)!;
      expect(phi, closeTo(math.acos(0.5), 1e-4));
      expect(p.xAtZ(1)!, closeTo(1, 1e-3));
    });
  });

  group('synthetic drops', () {
    for (final (th, b, beta, tilt) in [
      (20.0, 300.0, 0.3, 0.0),
      (60.0, 120.0, 0.3, 0.0),
      (90.0, 90.0, 0.3, 0.0),
      (110.0, 80.0, 0.5, 0.0),
      (150.0, 70.0, 0.2, 0.0),
      (100.0, 80.0, 0.5, 3.0),
      (75.0, 100.0, 0.4, -2.0),
    ]) {
      test('θ = $th°, tilt $tilt° within 0.5° (auto-detected)', () {
        final s = renderDrop(thetaDeg: th, b: b, beta: beta, tiltDeg: tilt);
        final (r, det) = detectAndAnalyze(s.image);
        expect(det.score, greaterThan(0.8));
        expect(r.thetaL, closeTo(th, 0.5));
        expect(r.thetaR, closeTo(th, 0.5));
        expect(r.usedYoungLaplace, isTrue);
        // a thin drop hardly sags, so β is only identifiable when it is tall
        if (th >= 60) expect(r.bond, closeTo(beta, 0.1));
        expect(r.tiltDeg, closeTo(tilt, 0.3));
        expect(r.contactL.x, closeTo(s.cl.x, 1.0));
        expect(r.contactR.x, closeTo(s.cr.x, 1.0));
        expect(r.confidence, greaterThanOrEqualTo(autoAcceptConfidence));
        expect(r.reviewReason, isNull);
      });
    }

    test('result survives a JSON round trip', () {
      final s = renderDrop(thetaDeg: 80, b: 90);
      final (r, _) = detectAndAnalyze(s.image);
      final back = DropAnalysis.fromJson(
        jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>,
      );
      expect(back.thetaL, closeTo(r.thetaL, 0.01));
      expect(back.setup.p2.y, closeTo(r.setup.p2.y, 1e-9));
      expect(back.outline.length, r.outline.length);
      expect(back.usedYoungLaplace, r.usedYoungLaplace);
    });

    test('the live ellipse measurement matches the analysis', () {
      final s = renderDrop(thetaDeg: 100, b: 80, tiltDeg: 3);
      final (r, _) = detectAndAnalyze(s.image);
      final e = r.ellipse!;
      final m = measureEllipse(e, r.setup.p1, r.setup.p2)!;
      expect(m.thetaL, closeTo(r.ellipseL, 1e-6));
      expect(m.thetaR, closeTo(r.ellipseR, 1e-6));
      // tangents leave the contact points upwards (image y decreases)
      expect(m.tangentL.y, lessThan(0));
      expect(m.tangentR.y, lessThan(0));

      // the ellipse survives JSON, and a manual run reproduces the angles
      final back = DropAnalysis.fromJson(
        jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>,
      );
      final man = manualAnalysis(
        imageWidth: r.imageWidth,
        imageHeight: r.imageHeight,
        setup: r.setup,
        ellipse: back.ellipse!,
      );
      expect(man.manual, isTrue);
      expect(man.thetaL, closeTo(r.ellipseL, 0.01));
      expect(man.thetaR, closeTo(r.ellipseR, 0.01));
      expect(man.contactL.x, closeTo(m.contactL.x, 0.01));

      // a baseline above the drop misses it
      final miss = DropSetup(
        roi: r.setup.roi,
        p1: Pt(r.setup.p1.x, e.cy - e.rx - e.ry - 20),
        p2: Pt(r.setup.p2.x, e.cy - e.rx - e.ry - 20),
      );
      expect(measureEllipse(e, miss.p1, miss.p2), isNull);
      expect(
        () => manualAnalysis(
          imageWidth: r.imageWidth,
          imageHeight: r.imageHeight,
          setup: miss,
          ellipse: e,
        ),
        throwsA(isA<AnalysisException>()),
      );
    });

    test('baseline under a hand-drawn area, also tilted', () {
      for (final tilt in [0.0, 2.5]) {
        final s = renderDrop(thetaDeg: 95, b: 80, tiltDeg: tilt);
        final (r, _) = detectAndAnalyze(s.image);
        final roi = r.setup.roi;
        final bl = detectBaseline(s.image, roi)!;
        // same line as the contact points
        final d = bl.p2 - bl.p1;
        double off(Pt c) =>
            ((c.x - bl.p1.x) * d.y - (c.y - bl.p1.y) * d.x) / d.length;
        expect(off(s.cl).abs(), lessThan(1.5), reason: 'tilt $tilt');
        expect(off(s.cr).abs(), lessThan(1.5), reason: 'tilt $tilt');
        final a = analyzeDrop(
          s.image,
          DropSetup(roi: roi, p1: bl.p1, p2: bl.p2),
        );
        expect(a.angle, closeTo(95, 1));
      }
    });

    test('the outline wins over the bright reflection inside the drop', () {
      // faint outline (185 on 205) around a crisp backlight disc (252): the
      // disc alone once measured 173° on a 120° drop
      for (final th in [150.0, 120.0, 90.0]) {
        final s = renderDrop(
          thetaDeg: th,
          b: 80,
          highlight: true,
          dropGray: 185,
        );
        final w = s.cr.x - s.cl.x;
        // drawn a little short of the surface, as people do
        final roi = Box(s.cl.x - w * 0.5, 130, w * 2, 195);
        final bl = detectBaseline(s.image, roi)!;
        expect(bl.p1.y, closeTo(330, 0.3), reason: 'θ $th');
        expect(bl.p2.y, closeTo(330, 0.3), reason: 'θ $th');
        final r = analyzeDrop(
          s.image,
          DropSetup(roi: roi, p1: bl.p1, p2: bl.p2),
        );
        expect(r.angle, closeTo(th, 2.5), reason: 'θ $th');
        expect(r.contactL.x, closeTo(s.cl.x, 2), reason: 'θ $th');
        expect(r.contactR.x, closeTo(s.cr.x, 2), reason: 'θ $th');
      }
    });

    test('a baseline below the drawn area is refused, not fitted outside', () {
      final s = renderDrop(thetaDeg: 100, b: 80);
      final w = s.cr.x - s.cl.x;
      final roi = Box(s.cl.x - w * 0.3, 150, w * 1.6, 140); // ends at y 290
      expect(
        () => analyzeDrop(
          s.image,
          DropSetup(roi: roi, p1: Pt(roi.left, 330), p2: Pt(roi.right, 330)),
        ),
        throwsA(
          isA<AnalysisException>().having(
            (e) => e.message,
            'message',
            contains('di bawah area'),
          ),
        ),
      );
    });

    test('a blank image is reported, not guessed', () {
      final s = renderDrop(thetaDeg: 90, b: 0.01, noise: 0);
      expect(
        () => detectAndAnalyze(s.image),
        throwsA(isA<AnalysisException>()),
      );
    });
  });

  group('real photos', () {
    test('teflon: baseline and an obtuse angle found automatically', () async {
      final img = await loadFixture('teflon.png');
      final (r, det) = detectAndAnalyze(img);
      expect(det.setup.p1.y, closeTo(1190, 3));
      expect(det.setup.roi.contains(376, 1150), isTrue);
      expect(r.angle, inInclusiveRange(110, 125));
      expect((r.thetaL - r.thetaR).abs(), lessThan(3));
      expect(r.widthPx, inInclusiveRange(85, 110));
    });

    test(
      'teflon: any hand-drawn area finds the baseline and the drop',
      () async {
        final img = await loadFixture('teflon.png');
        final angles = <double>[];
        for (final box in const [
          Box(300, 1080, 150, 130), // snug
          Box(250, 950, 260, 290), // generous: takes in the lit surface edge
          Box(320, 1100, 115, 85), // tight, ends at the contact points
          Box(150, 800, 450, 450), // very loose
        ]) {
          final bl = detectBaseline(img, box)!;
          expect((bl.p1.y + bl.p2.y) / 2, closeTo(1190.8, 1.5), reason: '$box');
          final r = analyzeDrop(img, DropSetup(roi: box, p1: bl.p1, p2: bl.p2));
          expect(r.angle, inInclusiveRange(116, 123), reason: '$box');
          expect(r.contactL.x, closeTo(329, 3), reason: '$box');
          expect(r.contactR.x, closeTo(423, 3), reason: '$box');
          expect(r.confidence, greaterThanOrEqualTo(autoAcceptConfidence));
          angles.add(r.angle);
        }
        angles.sort();
        expect(angles.last - angles.first, lessThan(3));
      },
    );

    // Mirror-like surfaces: the drop's reflection continues its outline below
    // the contact line, and nothing beside the drop marks the surface, so the
    // baseline comes from where the outline folds into its reflection.
    for (final (name, boxes, baseline, angle, cl, cr) in const [
      (
        'aluminium.jpg',
        [
          Box(480, 1790, 240, 120),
          Box(400, 1650, 400, 300),
          Box(510, 1815, 180, 85),
        ],
        1884.2, (68.0, 76.0), 513.7, 682.7, //
      ),
      (
        'acrylic.jpg',
        [
          Box(450, 1660, 230, 100),
          Box(380, 1550, 380, 230),
          Box(478, 1680, 176, 70),
        ],
        1744.0,
        (66.0, 74.0),
        482.9,
        648.3,
      ),
      (
        'teflon.jpg',
        [
          Box(480, 1710, 220, 160),
          Box(400, 1600, 360, 290),
          Box(500, 1732, 178, 128),
        ],
        1863.0,
        (116.0, 122.0),
        513.1,
        661.4,
      ),
    ]) {
      test(
        '$name: any hand-drawn area finds the contact line and the drop',
        () async {
          final img = await loadFixture(name);
          final angles = <double>[];
          for (final box in boxes) {
            final bl = detectBaseline(img, box)!;
            expect(
              (bl.p1.y + bl.p2.y) / 2,
              closeTo(baseline, 2.5),
              reason: '$box',
            );
            final r = analyzeDrop(
              img,
              DropSetup(roi: box, p1: bl.p1, p2: bl.p2),
            );
            expect(
              r.angle,
              inInclusiveRange(angle.$1, angle.$2),
              reason: '$box',
            );
            expect(r.contactL.x, closeTo(cl, 3), reason: '$box');
            expect(r.contactR.x, closeTo(cr, 3), reason: '$box');
            expect(r.confidence, greaterThanOrEqualTo(autoAcceptConfidence));
            angles.add(r.angle);
          }
          angles.sort();
          expect(angles.last - angles.first, lessThan(3));
        },
      );
    }

    test('glass (poorly captured) fails with an explanation', () async {
      final img = await loadFixture('glass.png');
      try {
        final (r, _) = detectAndAnalyze(img);
        // if anything comes back it must not be auto-accepted
        expect(r.confidence, lessThan(autoAcceptConfidence));
      } on AnalysisException catch (e) {
        expect(e.message, isNotEmpty);
      }
    });
  });
}
