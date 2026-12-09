import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite database (`surfeye.db`).
///
/// * `measurements` – one row per analysis (angles, fit details, flags) and,
///                    since v2, the engine's geometry as JSON (`analysis`).
/// * `images`       – the photo of each analysis: file path + size, plus a
///                    small thumbnail BLOB used as the list cache.
/// * `samples`      – the user's test materials (since v3).
///   `measurements.liquid` (since v4) is the probe liquid of each drop, for
///   the surface free energy.
/// * `settings`     – key/value app preferences (theme, first-run flags).
///
/// Full-resolution photos live as files in the app's private storage, not as
/// BLOBs: camera photos are several MB and Android's SQLite cursor window
/// (~2 MB per row) can't read rows that large back.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const fileName = 'surfeye.db';
  static const version = 4;

  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _create,
        onUpgrade: _upgrade,
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _create(Database db, int version) async {
    final batch = db.batch()
      ..execute('''
        CREATE TABLE measurements (
          id            TEXT PRIMARY KEY,
          sample_id     TEXT    NOT NULL,
          captured_at   INTEGER NOT NULL,
          angle_l       REAL    NOT NULL,
          angle_r       REAL    NOT NULL,
          uncertainty   REAL    NOT NULL,
          method        TEXT    NOT NULL,
          fit_rms       REAL    NOT NULL,
          bond_number   REAL    NOT NULL,
          width_mm      REAL    NOT NULL,
          height_mm     REAL    NOT NULL,
          tilt_deg      REAL    NOT NULL,
          confidence    REAL    NOT NULL,
          review_reason TEXT,
          is_demo       INTEGER NOT NULL DEFAULT 0,
          analysis      TEXT,
          liquid        TEXT    NOT NULL DEFAULT 'water'
        )''')
      ..execute(
        'CREATE INDEX idx_measurements_captured ON measurements(captured_at)',
      )
      ..execute('''
        CREATE TABLE images (
          measurement_id TEXT PRIMARY KEY
            REFERENCES measurements(id) ON DELETE CASCADE,
          path      TEXT    NOT NULL,
          bytes     INTEGER NOT NULL,
          thumbnail BLOB
        )''')
      ..execute(_samplesTable)
      ..execute('''
        CREATE TABLE settings (
          key   TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )''');
    await batch.commit(noResult: true);
  }

  static const _samplesTable = '''
    CREATE TABLE samples (
      id         TEXT PRIMARY KEY,
      name       TEXT    NOT NULL,
      notes      TEXT    NOT NULL DEFAULT '',
      ref_min    REAL,
      ref_max    REAL,
      created_at INTEGER NOT NULL
    )''';

  static Future<void> _upgrade(Database db, int from, int to) async {
    if (from < 2) {
      await db.execute('ALTER TABLE measurements ADD COLUMN analysis TEXT');
    }
    if (from < 3) await db.execute(_samplesTable);
    if (from < 4) {
      // every earlier measurement was made with water
      await db.execute(
        "ALTER TABLE measurements ADD COLUMN liquid TEXT NOT NULL "
        "DEFAULT 'water'",
      );
    }
  }

  Future<String?> getSetting(String key) async {
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> putSetting(String key, String value) => db.insert('settings', {
    'key': key,
    'value': value,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> close() => db.close();
}
