import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../engine/analysis.dart';
import '../engine/sfe.dart';
import 'db/app_database.dart';
import 'image_store.dart';
import 'mock_data.dart';
import 'models.dart';

/// Analysis records, backed by SQLite + [ImageStore]. Kept in memory as well
/// (newest first) so screens read synchronously; every change notifies.
class MeasurementRepository extends ChangeNotifier {
  MeasurementRepository(this._db, this._images, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final ImageStore _images;
  final DateTime Function() _clock;

  List<Measurement> _items = const [];

  List<Measurement> get items => _items;

  static const _demoSeededKey = 'demo_seeded';

  /// Loads all rows; on the very first run seeds the example data once.
  Future<void> load({bool seedDemo = true}) async {
    if (seedDemo && await _db.getSetting(_demoSeededKey) == null) {
      final batch = _db.db.batch();
      for (final m in demoMeasurements) {
        batch.insert(
          'measurements',
          _toRow(m),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
      await _db.putSetting(_demoSeededKey, '1');
    }
    final rows = await _db.db.rawQuery('''
      SELECT m.*, i.path AS image_path, i.bytes AS image_bytes,
             i.thumbnail AS thumbnail
      FROM measurements m LEFT JOIN images i ON i.measurement_id = m.id
      ORDER BY m.captured_at DESC, m.id DESC''');
    _items = List.unmodifiable(rows.map(_fromRow));
    notifyListeners();
  }

  Measurement? byId(String id) {
    for (final m in _items) {
      if (m.id == id) return m;
    }
    return null;
  }

  List<Measurement> forSample(String sampleId) =>
      _items.where((m) => m.sampleId == sampleId).toList();

  /// Angle statistics of [sampleId] measured with [liquidId] (water by
  /// default: averages, classes and reference ranges are water's).
  SampleStats statsFor(String sampleId, [String liquidId = Liquid.waterId]) =>
      SampleStats.of(
        forSample(sampleId)
            .where((m) => m.liquidId == liquidId)
            .map((m) => m.angle),
      );

  /// Mean angle per probe liquid of [sampleId], for the surface free energy.
  /// The spread is the SD of the drops, or the fit's own uncertainty when a
  /// liquid has a single drop.
  List<LiquidAngle> liquidAngles(String sampleId) {
    final byLiquid = <String, List<Measurement>>{};
    for (final m in forSample(sampleId)) {
      (byLiquid[m.liquidId] ??= []).add(m);
    }
    return [
      for (final l in probeLiquids)
        if (byLiquid[l.id] case final ms?)
          () {
            final s = SampleStats.of(ms.map((m) => m.angle));
            final fitSd =
                ms.map((m) => m.uncertainty).reduce((a, b) => a + b) /
                ms.length;
            return LiquidAngle(l, s.mean, s.n > 1 ? s.sd : fitSd, s.n);
          }(),
    ];
  }

  /// Next free id: `M-0143` after `M-0142`.
  String nextId() {
    var max = 0;
    for (final m in _items) {
      final n = int.tryParse(m.id.replaceFirst('M-', '')) ?? 0;
      if (n > max) max = n;
    }
    return 'M-${(max + 1).toString().padLeft(4, '0')}';
  }

  /// Saves a new analysis; [imagePath] is copied into app storage.
  Future<Measurement> add(Measurement m, {String? imagePath}) async {
    StoredImage? image;
    if (imagePath != null) image = await _images.save(m.id, imagePath);
    try {
      await _db.db.transaction((txn) async {
        await txn.insert('measurements', _toRow(m));
        if (image != null) {
          await txn.insert('images', {
            'measurement_id': m.id,
            'path': image.path,
            'bytes': image.bytes,
            'thumbnail': image.thumbnail,
          });
        }
      });
    } catch (_) {
      if (image != null) await _images.delete(image.path);
      rethrow;
    }
    await load(seedDemo: false);
    return byId(m.id)!;
  }

  /// Replaces the measured values of a saved record (new area/baseline, or
  /// another sample).
  Future<void> update(Measurement m) async {
    final row = _toRow(m)..remove('id');
    await _db.db.update(
      'measurements',
      row,
      where: 'id = ?',
      whereArgs: [m.id],
    );
    await load(seedDemo: false);
  }

  // ── Storage management ──────────────────────────────────────────────────

  Map<AgeBucket, BucketUsage> usageByAge() {
    final now = _clock();
    final count = {for (final b in AgeBucket.values) b: 0};
    final bytes = {for (final b in AgeBucket.values) b: 0};
    for (final m in _items) {
      final b = AgeBucket.of(m.capturedAt, now);
      count[b] = count[b]! + 1;
      bytes[b] = bytes[b]! + m.storageBytes;
    }
    return {
      for (final b in AgeBucket.values) b: BucketUsage(count[b]!, bytes[b]!),
    };
  }

  int get totalBytes => _items.fold(0, (sum, m) => sum + m.storageBytes);

  Future<int> deleteBucket(AgeBucket bucket) {
    final now = _clock();
    return _delete(
      _items.where((m) => AgeBucket.of(m.capturedAt, now) == bucket),
    );
  }

  Future<int> deleteAll() => _delete(_items);

  /// Removes every measurement of one sample (when the sample is deleted).
  Future<int> deleteForSample(String sampleId) =>
      _delete(_items.where((m) => m.sampleId == sampleId));

  /// [list] ordered by [order]. Nearest-to-mean compares each measurement
  /// with the mean of its own sample and liquid; ties fall back to newest first.
  List<Measurement> sorted(List<Measurement> list, ResultOrder order) {
    if (order == ResultOrder.newest) return list; // already newest first
    final means = <String, double>{};
    double mean(Measurement m) => means['${m.sampleId}|${m.liquidId}'] ??=
        statsFor(m.sampleId, m.liquidId).mean;
    final out = [...list];
    out.sort((a, b) {
      final c = (a.angle - mean(a)).abs().compareTo((b.angle - mean(b)).abs());
      return c != 0 ? c : b.capturedAt.compareTo(a.capturedAt);
    });
    return out;
  }

  Future<int> _delete(Iterable<Measurement> victims) async {
    final list = victims.toList();
    if (list.isEmpty) return 0;
    final batch = _db.db.batch();
    for (final m in list) {
      batch.delete('measurements', where: 'id = ?', whereArgs: [m.id]);
    }
    await batch.commit(noResult: true); // images rows cascade
    for (final m in list) {
      if (m.imagePath != null) await _images.delete(m.imagePath!);
    }
    await load(seedDemo: false);
    return list.length;
  }

  /// Deletes stray photo files left by an interrupted save.
  Future<int> purgeOrphanImages() => _images.purgeOrphans({
    for (final m in _items)
      if (m.imagePath != null) m.imagePath!,
  });

  // ── Row mapping ─────────────────────────────────────────────────────────

  static Map<String, Object?> _toRow(Measurement m) => {
    'id': m.id,
    'sample_id': m.sampleId,
    'captured_at': m.capturedAt.millisecondsSinceEpoch,
    'angle_l': m.angleL,
    'angle_r': m.angleR,
    'uncertainty': m.uncertainty,
    'method': m.method.name,
    'fit_rms': m.fitRms,
    'bond_number': m.bondNumber,
    'width_mm': m.widthMm,
    'height_mm': m.heightMm,
    'tilt_deg': m.tiltDeg,
    'confidence': m.confidence,
    'review_reason': m.reviewReason,
    'is_demo': m.isDemo ? 1 : 0,
    'analysis': m.analysis == null ? null : jsonEncode(m.analysis!.toJson()),
    'liquid': m.liquidId,
  };

  static Measurement _fromRow(Map<String, Object?> r) {
    double d(String k) => (r[k]! as num).toDouble();
    return Measurement(
      id: r['id']! as String,
      sampleId: r['sample_id']! as String,
      capturedAt: DateTime.fromMillisecondsSinceEpoch(r['captured_at']! as int),
      angleL: d('angle_l'),
      angleR: d('angle_r'),
      uncertainty: d('uncertainty'),
      method: FitMethod.values.byName(r['method']! as String),
      fitRms: d('fit_rms'),
      bondNumber: d('bond_number'),
      widthMm: d('width_mm'),
      heightMm: d('height_mm'),
      tiltDeg: d('tilt_deg'),
      confidence: d('confidence'),
      liquidId: (r['liquid'] as String?) ?? Liquid.waterId,
      reviewReason: r['review_reason'] as String?,
      isDemo: r['is_demo'] == 1,
      imagePath: r['image_path'] as String?,
      imageBytes: (r['image_bytes'] as int?) ?? 0,
      thumbnail: r['thumbnail'] as Uint8List?,
      analysis: _analysisFrom(r['analysis'] as String?),
    );
  }

  static DropAnalysis? _analysisFrom(String? json) {
    if (json == null) return null;
    try {
      return DropAnalysis.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } catch (_) {
      return null; // unreadable geometry: keep the numbers, drop the overlay
    }
  }
}
