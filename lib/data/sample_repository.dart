import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'db/app_database.dart';
import 'mock_data.dart';
import 'models.dart';

/// The user's samples (SQLite `samples` table), in creation order.
class SampleRepository extends ChangeNotifier {
  SampleRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  List<Sample> _items = const [];
  List<Sample> get items => _items;

  static const _seededKey = 'samples_seeded';

  Future<void> load({bool seed = true}) async {
    if (seed && await _db.getSetting(_seededKey) == null) {
      final batch = _db.db.batch();
      final t = _clock().millisecondsSinceEpoch;
      for (final (i, s) in seedSamples.indexed) {
        batch.insert(
          'samples',
          _toRow(s, createdAt: t + i),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
      await _db.putSetting(_seededKey, '1');
    }
    final rows = await _db.db.query(
      'samples',
      orderBy: 'created_at ASC, id ASC',
    );
    _items = List.unmodifiable(rows.map(_fromRow));
    notifyListeners();
  }

  Sample? byId(String id) {
    for (final s in _items) {
      if (s.id == id) return s;
    }
    return null;
  }

  String nameOf(String id) => byId(id)?.name ?? noSampleName;

  /// Case-insensitive duplicate check.
  bool nameTaken(String name, {String? exceptId}) {
    final n = name.trim().toLowerCase();
    return _items.any((s) => s.id != exceptId && s.name.toLowerCase() == n);
  }

  Future<Sample> add({
    required String name,
    String notes = '',
    ReferenceRange? reference,
  }) async {
    final now = _clock().millisecondsSinceEpoch;
    final id =
        's-${now.toRadixString(36)}${math.Random().nextInt(1296).toRadixString(36)}';
    final s = Sample(
      id: id,
      name: name.trim(),
      notes: notes.trim(),
      reference: reference,
    );
    await _db.db.insert('samples', _toRow(s, createdAt: now));
    await load(seed: false);
    return s;
  }

  Future<void> update(Sample s) async {
    final row = _toRow(s, createdAt: 0)
      ..remove('id')
      ..remove('created_at');
    await _db.db.update('samples', row, where: 'id = ?', whereArgs: [s.id]);
    await load(seed: false);
  }

  /// Removes the sample only; the caller deletes its measurements.
  Future<void> delete(String id) async {
    await _db.db.delete('samples', where: 'id = ?', whereArgs: [id]);
    await load(seed: false);
  }

  static Map<String, Object?> _toRow(Sample s, {required int createdAt}) => {
    'id': s.id,
    'name': s.name,
    'notes': s.notes,
    'ref_min': s.reference?.min,
    'ref_max': s.reference?.max,
    'created_at': createdAt,
  };

  static Sample _fromRow(Map<String, Object?> r) {
    final min = (r['ref_min'] as num?)?.toDouble();
    final max = (r['ref_max'] as num?)?.toDouble();
    return Sample(
      id: r['id']! as String,
      name: r['name']! as String,
      notes: (r['notes'] as String?) ?? '',
      reference: min != null && max != null ? ReferenceRange(min, max) : null,
    );
  }
}
