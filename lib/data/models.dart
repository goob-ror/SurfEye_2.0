/// Domain model, ported from the v0 design (`lib/surfeye-data.ts`).
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../engine/analysis.dart';
import '../engine/sfe.dart';

/// Wettability class from the mean contact angle.
enum Classification {
  superhydrophilic('Superhidrofilik', '< 10°'),
  hydrophilic('Hidrofilik', '10–90°'),
  hydrophobic('Hidrofobik', '90–150°'),
  superhydrophobic('Superhidrofobik', '≥ 150°');

  const Classification(this.label, this.range);

  final String label;
  final String range;

  bool get isSuper => this == superhydrophilic || this == superhydrophobic;
  bool get isPhilic => this == superhydrophilic || this == hydrophilic;

  static Classification of(double angle) {
    if (angle < 10) return superhydrophilic;
    if (angle < 90) return hydrophilic;
    if (angle < 150) return hydrophobic;
    return superhydrophobic;
  }
}

/// How the angle was measured (stored with each record).
enum FitMethod { youngLaplace, ellipse }

/// Drop position in the 1024×1024 source image.
class DropGeometry {
  const DropGeometry({
    required this.cx,
    required this.baseY,
    required this.halfWidth,
  });

  /// Horizontal centre of the drop.
  final double cx;

  /// Y of the solid–liquid contact line.
  final double baseY;

  /// Half of the contact-line width.
  final double halfWidth;
}

/// A drop photo with its known geometry (placeholder images for now).
class DropImage {
  const DropImage({
    required this.asset,
    required this.alt,
    required this.geometry,
  });

  final String asset;
  final String alt;
  final DropGeometry geometry;

  /// Source images are square.
  static const double sourceSize = 1024;
}

/// Expected contact-angle range of a sample (e.g. from literature).
class ReferenceRange {
  const ReferenceRange(this.min, this.max);

  final double min;
  final double max;

  String get label {
    String f(double v) =>
        v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
    return '${f(min)}–${f(max)}°';
  }

  bool contains(double angle) => angle >= min && angle <= max;
}

/// A material the user tests (Kaca, Aluminium, Teflon, …). Created and
/// edited in the app, stored in SQLite.
class Sample {
  const Sample({
    required this.id,
    required this.name,
    this.notes = '',
    this.reference,
  });

  final String id;
  final String name;

  /// Free text: material, coating, preparation…
  final String notes;

  /// Optional expected range.
  final ReferenceRange? reference;

  Sample copyWith({
    String? name,
    String? notes,
    ReferenceRange? Function()? reference,
  }) => Sample(
    id: id,
    name: name ?? this.name,
    notes: notes ?? this.notes,
    reference: reference != null ? reference() : this.reference,
  );
}

/// Name shown for measurements whose sample was not set or was deleted.
const noSampleName = 'Tanpa sampel';

/// Sort order of measurement lists.
enum ResultOrder {
  /// Closest to the mean of its sample first (the most representative).
  nearestMean('Dekat rata-rata'),
  newest('Terbaru');

  const ResultOrder(this.label);
  final String label;
}

class Measurement {
  const Measurement({
    required this.id,
    required this.sampleId,
    required this.capturedAt,
    required this.angleL,
    required this.angleR,
    required this.uncertainty,
    required this.method,
    required this.fitRms,
    required this.bondNumber,
    required this.widthMm,
    required this.heightMm,
    required this.tiltDeg,
    required this.confidence,
    this.liquidId = Liquid.waterId,
    this.reviewReason,
    this.imagePath,
    this.thumbnail,
    this.imageBytes = 0,
    this.isDemo = false,
    this.analysis,
  });

  /// A measurement made by the engine. Sizes are in pixels of the analysed
  /// photo (the app has no length calibration), so [widthMm]/[heightMm]
  /// stay 0 and the screens show [DropAnalysis.widthPx]/[heightPx].
  factory Measurement.fromAnalysis(
    DropAnalysis a, {
    required String id,
    required String sampleId,
    required DateTime capturedAt,
    String liquidId = Liquid.waterId,
    String? imagePath,
  }) => Measurement(
    id: id,
    sampleId: sampleId,
    capturedAt: capturedAt,
    angleL: a.thetaL,
    angleR: a.thetaR,
    uncertainty: a.uncertainty,
    method: a.usedYoungLaplace ? FitMethod.youngLaplace : FitMethod.ellipse,
    fitRms: a.usedYoungLaplace ? a.ylRms! : a.ellipseRms,
    bondNumber: a.bond,
    widthMm: 0,
    heightMm: 0,
    tiltDeg: a.tiltDeg,
    confidence: a.confidence,
    liquidId: liquidId,
    reviewReason: a.reviewReason,
    imagePath: imagePath,
    analysis: a,
  );

  final String id;
  final String sampleId;
  final DateTime capturedAt;
  final double angleL;
  final double angleR;
  final double uncertainty;
  final FitMethod method;

  /// RMS distance of the fitted profile to the detected edge, in px.
  final double fitRms;
  final double bondNumber;
  final double widthMm;
  final double heightMm;
  final double tiltDeg;

  /// 0–1. Below the gate the measurement is flagged for review.
  final double confidence;

  /// Probe liquid of the drop ([Liquid.id]); water unless set.
  final String liquidId;

  Liquid get liquid => liquidById(liquidId);

  /// Wettability classes and reference ranges are defined for water.
  bool get isWater => liquidId == Liquid.waterId;

  /// Set when the automatic pipeline wants a human to check the contour.
  final String? reviewReason;

  /// Full-resolution photo stored on the device (null for demo rows, which
  /// use the sample's bundled photo).
  final String? imagePath;

  /// Small preview kept in SQLite for fast lists.
  final Uint8List? thumbnail;

  /// Disk size of the photo, for the storage overview.
  final int imageBytes;

  /// Seeded example data, not a real analysis.
  final bool isDemo;

  /// Full engine output (geometry for the overlay and the calibration page).
  /// Null for demo rows.
  final DropAnalysis? analysis;

  /// Storage used by this record: photo + thumbnail (+ ~1 KB of fields).
  int get storageBytes => imageBytes + (thumbnail?.length ?? 0) + 1024;

  Measurement copyWith({
    double? angleL,
    double? angleR,
    String? Function()? reviewReason,
    String? imagePath,
    Uint8List? thumbnail,
    int? imageBytes,
    String? sampleId,
    String? liquidId,
  }) => Measurement(
    id: id,
    sampleId: sampleId ?? this.sampleId,
    capturedAt: capturedAt,
    angleL: angleL ?? this.angleL,
    angleR: angleR ?? this.angleR,
    uncertainty: uncertainty,
    method: method,
    fitRms: fitRms,
    bondNumber: bondNumber,
    widthMm: widthMm,
    heightMm: heightMm,
    tiltDeg: tiltDeg,
    confidence: confidence,
    liquidId: liquidId ?? this.liquidId,
    reviewReason: reviewReason != null ? reviewReason() : this.reviewReason,
    imagePath: imagePath ?? this.imagePath,
    thumbnail: thumbnail ?? this.thumbnail,
    imageBytes: imageBytes ?? this.imageBytes,
    isDemo: isDemo,
    analysis: analysis,
  );

  /// Same record re-measured with [a] (after adjusting area/baseline).
  Measurement withAnalysis(DropAnalysis a) => Measurement.fromAnalysis(
    a,
    id: id,
    sampleId: sampleId,
    capturedAt: capturedAt,
    liquidId: liquidId,
    imagePath: imagePath,
  ).copyWith(thumbnail: thumbnail, imageBytes: imageBytes);

  bool get needsReview => reviewReason != null;

  /// Mean of left and right, rounded to 0.1°.
  double get angle => ((angleL + angleR) / 2 * 10).round() / 10;

  Classification get classification => Classification.of(angle);
}

/// Summary statistics of the repeated measurements of one sample.
class SampleStats {
  const SampleStats({
    required this.n,
    required this.mean,
    required this.sd,
    required this.min,
    required this.max,
  });

  factory SampleStats.of(Iterable<double> values) {
    final v = values.toList();
    final n = v.length;
    if (n == 0) return const SampleStats(n: 0, mean: 0, sd: 0, min: 0, max: 0);
    final mean = v.reduce((a, b) => a + b) / n;
    final sd = n > 1
        ? math.sqrt(
            v.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) /
                (n - 1),
          )
        : 0.0;
    return SampleStats(
      n: n,
      mean: mean,
      sd: sd,
      min: v.reduce(math.min),
      max: v.reduce(math.max),
    );
  }

  final int n;
  final double mean;
  final double sd;
  final double min;
  final double max;
}

/// Age groups for clearing old analysis data.
enum AgeBucket {
  week('Minggu ini', '0–7 hari', Duration.zero, Duration(days: 7)),
  fewWeeks(
    'Beberapa minggu',
    '1–4 minggu',
    Duration(days: 7),
    Duration(days: 30),
  ),
  month('Sebulan lalu', '1–2 bulan', Duration(days: 30), Duration(days: 60)),
  fewMonths(
    'Beberapa bulan',
    '2–6 bulan',
    Duration(days: 60),
    Duration(days: 182),
  ),
  older('Lebih lama', '> 6 bulan', Duration(days: 182), null);

  const AgeBucket(this.label, this.range, this.minAge, this.maxAge);

  final String label;
  final String range;
  final Duration minAge;

  /// Exclusive upper bound; null = no limit.
  final Duration? maxAge;

  static AgeBucket of(DateTime capturedAt, DateTime now) {
    final age = now.difference(capturedAt);
    for (final b in values) {
      if (b.maxAge == null || age < b.maxAge!) return b;
    }
    return older;
  }
}

class BucketUsage {
  const BucketUsage(this.count, this.bytes);

  final int count;
  final int bytes;
}
