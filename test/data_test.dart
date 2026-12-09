import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:surfeye2/data/app_data.dart';
import 'package:surfeye2/data/db/app_database.dart';
import 'package:surfeye2/data/image_store.dart';
import 'package:surfeye2/data/measurement_repository.dart';
import 'package:surfeye2/data/mock_data.dart';
import 'package:surfeye2/data/models.dart';
import 'package:surfeye2/data/sample_repository.dart';

/// Real SQLite (ffi) on a temp file + real photo files in a temp folder.
void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  late Directory tmp;
  late String dbPath;
  late FileImageStore images;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('surfeye_test_');
    dbPath = p.join(tmp.path, 'surfeye.db');
    images = FileImageStore(Directory(p.join(tmp.path, 'captures')));
  });

  tearDown(() async {
    await tmp.delete(recursive: true);
  });

  Future<(AppDatabase, MeasurementRepository)> open({
    DateTime Function()? clock,
    bool seed = true,
  }) async {
    final db = await AppDatabase.open(factory: factory, path: dbPath);
    final repo = MeasurementRepository(db, images, clock: clock);
    await repo.load(seedDemo: seed);
    return (db, repo);
  }

  Measurement sample(String id, DateTime at) => Measurement(
    id: id,
    sampleId: 'glass',
    capturedAt: at,
    angleL: 20,
    angleR: 22,
    uncertainty: 0.5,
    method: FitMethod.youngLaplace,
    fitRms: 0.3,
    bondNumber: 0.04,
    widthMm: 3,
    heightMm: 0.5,
    tiltDeg: 0.2,
    confidence: 0.9,
    reviewReason: 'cek',
  );

  test('classification bands and mean angle', () {
    expect(Classification.of(5), Classification.superhydrophilic);
    expect(Classification.of(10), Classification.hydrophilic);
    expect(Classification.of(90), Classification.hydrophobic);
    expect(Classification.of(150), Classification.superhydrophobic);
    expect(demoMeasurements.first.angle, 104.6);
  });

  test('first run seeds the demo data once; delete-all is permanent', () async {
    var (db, repo) = await open();
    expect(repo.items, hasLength(11));
    expect(repo.items.first.id, 'M-0142'); // newest first
    expect(repo.items.every((m) => m.isDemo), isTrue);
    expect(repo.statsFor('ptfe').n, 4);
    expect(repo.statsFor('ptfe').mean, closeTo(105.4, 0.05));
    expect(repo.nextId(), 'M-0143');

    expect(await repo.deleteAll(), 11);
    await db.close();

    (db, repo) = await open(); // reopen: not re-seeded
    expect(repo.items, isEmpty);
    await db.close();
  });

  test('saving stores the photo in greyscale, caches a thumbnail, survives '
      'restart', () async {
    var (db, repo) = await open(seed: false);
    final src = File('assets/images/droplet-glass.png').absolute.path;
    final saved = await repo.add(
      sample('M-0001', DateTime(2026, 12, 8)),
      imagePath: src,
    );
    expect(saved.imagePath, isNot(src));
    expect(File(saved.imagePath!).existsSync(), isTrue);
    expect(saved.imagePath, endsWith('M-0001.png'));
    expect(saved.imageBytes, File(saved.imagePath!).lengthSync());
    expect(saved.thumbnail, isNotNull);
    expect(saved.thumbnail!.length, lessThan(saved.imageBytes ~/ 4));
    await db.close();

    (db, repo) = await open(seed: false);
    final again = repo.byId('M-0001')!;
    expect(again.imagePath, saved.imagePath);
    expect(again.thumbnail, saved.thumbnail);
    expect(again.reviewReason, 'cek');
    await db.close();
  });

  test(
    'age buckets count, size and delete only their own rows + files',
    () async {
      final now = DateTime(2026, 12, 8, 12);
      final (db, repo) = await open(seed: false, clock: () => now);
      final src = File('assets/images/droplet-ptfe.png').absolute.path;
      final ages = {
        'M-0001': const Duration(days: 1), // week
        'M-0002': const Duration(days: 10), // few weeks
        'M-0003': const Duration(days: 45), // month
        'M-0004': const Duration(days: 90), // few months
        'M-0005': const Duration(days: 400), // older
        'M-0006': const Duration(days: 100), // few months
      };
      for (final MapEntry(:key, :value) in ages.entries) {
        await repo.add(sample(key, now.subtract(value)), imagePath: src);
      }

      final usage = repo.usageByAge();
      expect(usage[AgeBucket.week]!.count, 1);
      expect(usage[AgeBucket.fewWeeks]!.count, 1);
      expect(usage[AgeBucket.month]!.count, 1);
      expect(usage[AgeBucket.fewMonths]!.count, 2);
      expect(usage[AgeBucket.older]!.count, 1);
      expect(usage[AgeBucket.fewMonths]!.bytes, greaterThan(2 * 1000000));

      final doomed = [repo.byId('M-0004')!, repo.byId('M-0006')!];
      expect(await repo.deleteBucket(AgeBucket.fewMonths), 2);
      expect(repo.items.map((m) => m.id), isNot(contains('M-0004')));
      expect(repo.items, hasLength(4));
      for (final m in doomed) {
        expect(File(m.imagePath!).existsSync(), isFalse);
      }
      // images rows cascade with their measurement
      final imageRows = await db.db.query('images');
      expect(imageRows, hasLength(4));

      // orphan clean-up leaves referenced photos alone
      File(p.join(images.directory.path, 'stray.png')).writeAsStringSync('x');
      expect(await repo.purgeOrphanImages(), 1);
      expect(repo.items.every((m) => File(m.imagePath!).existsSync()), isTrue);
      await db.close();
    },
  );

  test('bucket boundaries', () {
    final now = DateTime(2026, 12, 8);
    AgeBucket at(int days) =>
        AgeBucket.of(now.subtract(Duration(days: days)), now);
    expect(at(0), AgeBucket.week);
    expect(at(6), AgeBucket.week);
    expect(at(7), AgeBucket.fewWeeks);
    expect(at(29), AgeBucket.fewWeeks);
    expect(at(30), AgeBucket.month);
    expect(at(60), AgeBucket.fewMonths);
    expect(at(181), AgeBucket.fewMonths);
    expect(at(182), AgeBucket.older);
    expect(AgeBucket.of(now.add(const Duration(days: 1)), now), AgeBucket.week);
  });

  test('theme preference is stored in SQLite', () async {
    final data = await AppData.open(
      factory: factory,
      dbPath: dbPath,
      images: images,
    );
    expect(await data.loadThemeMode(), ThemeMode.system);
    await data.saveThemeMode(ThemeMode.dark);
    await data.close();

    final again = await AppData.open(
      factory: factory,
      dbPath: dbPath,
      images: images,
    );
    expect(await again.loadThemeMode(), ThemeMode.dark);
    await again.close();
  });

  test('a version-1 database upgrades in place and gains samples', () async {
    // the schema as shipped in v1 (no analysis column, no samples table)
    final old = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE measurements (
              id TEXT PRIMARY KEY, sample_id TEXT NOT NULL,
              captured_at INTEGER NOT NULL, angle_l REAL NOT NULL,
              angle_r REAL NOT NULL, uncertainty REAL NOT NULL,
              method TEXT NOT NULL, fit_rms REAL NOT NULL,
              bond_number REAL NOT NULL, width_mm REAL NOT NULL,
              height_mm REAL NOT NULL, tilt_deg REAL NOT NULL,
              confidence REAL NOT NULL, review_reason TEXT,
              is_demo INTEGER NOT NULL DEFAULT 0)''');
          await db.execute('''
            CREATE TABLE images (measurement_id TEXT PRIMARY KEY
              REFERENCES measurements(id) ON DELETE CASCADE,
              path TEXT NOT NULL, bytes INTEGER NOT NULL, thumbnail BLOB)''');
          await db.execute(
            'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        },
      ),
    );
    await old.insert('measurements', {
      'id': 'M-0001',
      'sample_id': 'glass',
      'captured_at': 0,
      'angle_l': 20,
      'angle_r': 22,
      'uncertainty': 1,
      'method': 'ellipse',
      'fit_rms': 0.5,
      'bond_number': 0,
      'width_mm': 0,
      'height_mm': 0,
      'tilt_deg': 0,
      'confidence': 0.9,
    });
    await old.close();

    final data = await AppData.open(
      factory: factory,
      dbPath: dbPath,
      images: images,
    );
    expect(data.measurements.byId('M-0001')!.angle, 21);
    expect(data.samples.items.map((s) => s.name), [
      'Kaca',
      'Teflon',
      'PDMS',
      'TiO₂ UV-aktif',
    ]);
    expect(data.samples.nameOf('glass'), 'Kaca');
    expect(data.resultOrder.value, ResultOrder.nearestMean);
    await data.close();
  });

  test('samples persist; deleting one removes its measurements', () async {
    final (db, repo) = await open(seed: false);
    final samples = SampleRepository(db);
    await samples.load(seed: false);
    expect(samples.items, isEmpty);
    final alu = await samples.add(
      name: ' Aluminium ',
      reference: const ReferenceRange(70, 90.5),
    );
    final acr = await samples.add(name: 'Akrilik', notes: 'PMMA');
    expect(alu.name, 'Aluminium');
    expect(samples.nameTaken('aluminium'), isTrue);
    expect(samples.nameTaken('Aluminium', exceptId: alu.id), isFalse);
    await repo.add(
      sample('M-0001', DateTime(2026, 12, 1)).copyWith(sampleId: alu.id),
    );
    await repo.add(
      sample('M-0002', DateTime(2026, 12, 2)).copyWith(sampleId: acr.id),
    );

    await samples.update(acr.copyWith(name: 'Akrilik (PMMA)'));
    final again = SampleRepository(db);
    await again.load(seed: false);
    expect(again.items.map((s) => s.name), ['Aluminium', 'Akrilik (PMMA)']);
    expect(again.byId(alu.id)!.reference!.label, '70–90.5°');
    expect(again.byId(acr.id)!.reference, isNull);

    expect(await repo.deleteForSample(alu.id), 1);
    await again.delete(alu.id);
    expect(repo.items.map((m) => m.id), ['M-0002']);
    expect(again.nameOf(alu.id), noSampleName);
    await db.close();
  });

  test('nearest-to-mean order uses the mean of each sample', () async {
    final (db, repo) = await open(seed: false);
    Future<void> add(String id, String s, double a, int day) => repo.add(
      sample(
        id,
        DateTime(2026, 12, day),
      ).copyWith(sampleId: s, angleL: a, angleR: a),
    );
    await add('M-0001', 'a', 10, 1); // a: mean 20
    await add('M-0002', 'a', 21, 2);
    await add('M-0003', 'a', 29, 3);
    await add('M-0004', 'b', 100, 4); // b: mean 100 → exact
    final near = repo.sorted(repo.items, ResultOrder.nearestMean);
    expect(near.map((m) => m.id), ['M-0004', 'M-0002', 'M-0003', 'M-0001']);
    final newest = repo.sorted(repo.items, ResultOrder.newest);
    expect(newest.first.id, 'M-0004');
    expect(newest.last.id, 'M-0001');
    await db.close();
  });
}
