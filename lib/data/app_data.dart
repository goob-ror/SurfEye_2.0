import '../app/screen_rotation.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../engine/sfe.dart';
import '../features/measure/analysis_service.dart';
import 'db/app_database.dart';
import 'image_store.dart';
import 'measurement_repository.dart';
import 'models.dart';
import 'sample_repository.dart';

/// Opened once in `main()` (tests open their own).
class AppData {
  AppData(
    this.database,
    this.measurements,
    this.samples, {
    this.analysis = const EngineAnalysisService(),
    ResultOrder resultOrder = ResultOrder.nearestMean,
    String? lastSampleId,
    String? lastLiquidId,
  }) : resultOrder = ValueNotifier(resultOrder),
       // ignore: prefer_initializing_formals
       _lastSampleId = lastSampleId,
       // ignore: prefer_initializing_formals
       _lastLiquidId = lastLiquidId {
    this.resultOrder.addListener(
      () => database.putSetting(_orderKey, this.resultOrder.value.name),
    );
  }

  final AppDatabase database;
  final MeasurementRepository measurements;
  final SampleRepository samples;

  /// Order of the History and sample lists (saved in SQLite).
  final ValueNotifier<ResultOrder> resultOrder;

  String? _lastSampleId;

  /// Fires when measurements, samples or the list order change.
  late final Listenable changes = Listenable.merge([
    measurements,
    samples,
    resultOrder,
  ]);

  /// Sample preselected for a new measurement: the last one used, else the
  /// first sample, else none ('').
  String get defaultSampleId {
    final last = _lastSampleId;
    if (last != null && samples.byId(last) != null) return last;
    return samples.items.isEmpty ? '' : samples.items.first.id;
  }

  Future<void> rememberSample(String id) async {
    _lastSampleId = id;
    await database.putSetting(_lastSampleKey, id);
  }

  String? _lastLiquidId;

  /// Probe liquid preselected for a new measurement: the last one saved
  /// (a series of drops usually uses one liquid), else water.
  String get defaultLiquidId => liquidById(_lastLiquidId ?? '').id;

  Future<void> rememberLiquid(String id) async {
    _lastLiquidId = id;
    await database.putSetting(_lastLiquidKey, id);
  }

  static const _orderKey = 'result_order';
  static const _lastSampleKey = 'last_sample';
  static const _lastLiquidKey = 'last_liquid';

  /// Photo decoding + contact-angle engine.
  final AnalysisService analysis;

  static Future<AppData> open({
    DatabaseFactory? factory,
    String? dbPath,
    ImageStore? images,
    AnalysisService analysis = const EngineAnalysisService(),
  }) async {
    final db = await AppDatabase.open(factory: factory, path: dbPath);
    final store =
        images ??
        FileImageStore(
          Directory(
            p.join((await getApplicationDocumentsDirectory()).path, 'captures'),
          ),
        );
    final repo = MeasurementRepository(db, store);
    await repo.load();
    final samples = SampleRepository(db);
    await samples.load();
    return AppData(
      db,
      repo,
      samples,
      analysis: analysis,
      resultOrder:
          ResultOrder.values.asNameMap()[await db.getSetting(_orderKey)] ??
          ResultOrder.nearestMean,
      lastSampleId: await db.getSetting(_lastSampleKey),
      lastLiquidId: await db.getSetting(_lastLiquidKey),
    );
  }

  // ── Theme (stored in the settings table) ────────────────────────────────

  static const _themeKey = 'theme_mode';

  Future<ThemeMode> loadThemeMode() async {
    final v = await database.getSetting(_themeKey);
    return ThemeMode.values.asNameMap()[v] ?? ThemeMode.system;
  }

  Future<void> saveThemeMode(ThemeMode mode) =>
      database.putSetting(_themeKey, mode.name);

  // ── Screen rotation ─────────────────────────────────────────────────────

  static const _rotationKey = 'screen_rotation';

  Future<ScreenRotation> loadScreenRotation() async =>
      ScreenRotation.values.asNameMap()[await database.getSetting(
        _rotationKey,
      )] ??
      ScreenRotation.auto;

  /// Applies [mode] now and remembers it for the next launch.
  Future<void> setScreenRotation(ScreenRotation mode) async {
    await applyScreenRotation(mode);
    await database.putSetting(_rotationKey, mode.name);
  }

  Future<void> close() async {
    measurements.dispose();
    samples.dispose();
    resultOrder.dispose();
    await database.close();
  }
}

/// Puts the repository in the tree; widgets that read it through
/// `context.data` rebuild whenever the data changes.
class AppDataScope extends InheritedNotifier<Listenable> {
  AppDataScope({super.key, required this.data, required super.child})
    : super(notifier: data.changes);

  final AppData data;

  static AppData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppDataScope>()!.data;

  static AppData read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppDataScope>()!.data;
}

extension AppDataX on BuildContext {
  /// Listening access (rebuilds on change). Use in build methods.
  MeasurementRepository get repo => AppDataScope.of(this).measurements;

  /// Listening access to the samples.
  SampleRepository get samples => AppDataScope.of(this).samples;

  /// Non-listening access, for callbacks.
  AppData get appData => AppDataScope.read(this);
}
