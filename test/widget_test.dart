import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:surfeye2/app/app.dart';
import 'package:surfeye2/app/router.dart';
import 'package:surfeye2/app/screen_rotation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:surfeye2/data/app_data.dart';
import 'package:surfeye2/data/image_store.dart';
import 'package:surfeye2/engine/analysis.dart';
import 'package:surfeye2/engine/image_ops.dart';
import 'package:surfeye2/engine/region.dart';
import 'package:surfeye2/features/measure/analysis_service.dart';
import 'package:surfeye2/features/measure/capture.dart';
import 'package:surfeye2/ui/bottom_nav.dart';
import 'package:surfeye2/ui/measurement_row.dart';
import 'package:surfeye2/data/models.dart';

import 'engine/synth.dart';

late AppData data;
late _FakeAnalysis analysis; // ignore: library_private_types_in_public_api

/// Any photo decodes to one synthetic 100° drop; the real engine runs on the
/// test isolate (synchronously, inside the fake clock). [autoFailures]
/// automatic detections fail first, to exercise the calibration page.
class _FakeAnalysis implements AnalysisService {
  _FakeAnalysis(this.image);

  final GrayImage image;
  int autoFailures = 0;
  final List<DropSetup?> calls = [];

  @override
  Future<GrayImage> decode(String path) async => image;

  @override
  Future<AnalysisOutcome> analyze(GrayImage img, {DropSetup? setup}) async {
    calls.add(setup);
    if (setup == null && autoFailures > 0) {
      autoFailures--;
      return const AnalysisOutcome(error: 'Tetesan tidak terdeteksi otomatis.');
    }
    return runAnalysis(img, setup);
  }

  @override
  Future<BaselineGuess?> findBaseline(GrayImage img, Box roi) async =>
      detectBaseline(img, roi);
}

/// Photo store without disk IO (real file handling is covered in
/// data_test.dart).
class _FakeImageStore implements ImageStore {
  @override
  Future<StoredImage> save(String id, String sourcePath) async =>
      StoredImage(path: '/store/$id.png', bytes: 2000000);

  @override
  Future<void> delete(String path) async {}

  @override
  Future<int> purgeOrphans(Set<String> keep) async => 0;
}

/// Phone-sized viewport (390×844 logical px).
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Scrolls the page's vertical list until [finder] is clear of the bottom nav.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final list = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  await tester.scrollUntilVisible(finder, 200, scrollable: list.last);
  await tester.drag(list.last, const Offset(0, -150));
  await tester.pumpAndSettle();
}

/// Fakes the image_picker platform channel; returns [path] for any pick.
List<MethodCall> _mockPicker(WidgetTester tester, String? path) {
  final calls = <MethodCall>[];
  const channel = MethodChannel('plugins.flutter.io/image_picker');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
    call,
  ) async {
    calls.add(call);
    return path;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    ),
  );
  return calls;
}

/// Runs the processing page into the confirmation page and, when
/// [confirm], accepts the detected drop on to the results page.
Future<void> _runProcessing(WidgetTester tester, {bool confirm = true}) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  // decode + engine + page transition
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
  expect(find.text('Deteksi & konfirmasi'), findsOneWidget);
  if (!confirm) return;
  expect(find.text('Rata-rata'), findsOneWidget); // live angles shown
  await _scrollTo(tester, find.text('Konfirmasi'));
  await tester.tap(find.text('Konfirmasi'));
  await tester.pumpAndSettle();
  expect(find.text('Hasil pengukuran'), findsOneWidget);
}

Future<void> _openHome(WidgetTester tester) async {
  _phone(tester);
  await tester.pumpWidget(SurfEyeApp(data: data));
  await tester.pump(const Duration(milliseconds: 4100));
  await tester.tap(find.text('Mulai'));
  await tester.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();
  late GrayImage drop;
  setUpAll(() => drop = renderDrop(thetaDeg: 100, b: 80, beta: 0.4).image);
  setUp(() async {
    analysis = _FakeAnalysis(drop);
    themeMode.value = ThemeMode.system;
    pendingCapture.value = null;
    // In-memory SQLite on the test isolate (no background isolate, so it runs
    // inside the widget tester's fake clock), seeded with the demo data.
    data = await AppData.open(
      factory: databaseFactoryFfiNoIsolate,
      dbPath: inMemoryDatabasePath,
      images: _FakeImageStore(),
      analysis: analysis,
    );
  });

  tearDown(() => data.close());

  testWidgets('splash → home with latest measurement and bottom nav', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(SurfEyeApp(data: data));
    await tester.pump(const Duration(milliseconds: 3500));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();

    expect(find.byType(SurfBottomNav), findsOneWidget);
    expect(find.text('Pengukuran terakhir'), findsOneWidget);
    expect(find.text('104.6°'), findsWidgets);
  });

  testWidgets('history filter narrows the list', (tester) async {
    await _openHome(tester);
    await tester.tap(find.text('Riwayat').last);
    await tester.pumpAndSettle();
    expect(find.text('11 pengukuran'), findsOneWidget);

    await tester.tap(find.text('Kaca').first); // the filter pill
    await tester.pumpAndSettle();
    expect(find.byType(MeasurementRow), findsNWidgets(3));
    expect(find.text('Teflon'), findsOneWidget); // only its filter pill
  });

  testWidgets('samples → compare and sample detail', (tester) async {
    await _openHome(tester);
    await tester.tap(find.text('Sampel').last);
    await tester.pumpAndSettle();
    expect(find.text('4 sampel'), findsOneWidget);

    await tester.tap(find.text('Bandingkan'));
    await tester.pumpAndSettle();
    expect(find.text('Perbandingan'), findsOneWidget);
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('PDMS'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Polydimethylsiloxane'), findsOneWidget);
    expect(find.text('Rata-rata sudut'), findsOneWidget);
  });

  testWidgets('camera → processing → results', (tester) async {
    await _openHome(tester);
    await tester.tap(find.bySemanticsLabel('Ukur sudut kontak').first);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3)); // camera lookup times out
    // no camera plugin in tests: the shutter falls back to the system camera
    expect(
      find.textContaining('Pratinjau kamera tidak tersedia'),
      findsOneWidget,
    );

    final calls = _mockPicker(tester, '/data/drop.jpg');
    await tester.tap(find.bySemanticsLabel('Ambil foto'));
    await _runProcessing(tester);
    expect(calls.single.arguments['source'], 0); // ImageSource.camera
    expect(pendingCapture.value?.source, CaptureSource.camera);
    expect(find.textContaining('Belum disimpan'), findsOneWidget);
    final r = pendingCapture.value!.outcome!.result!;
    expect(r.angle, closeTo(100, 0.5));
    expect(r.usedYoungLaplace, isTrue);
    expect(find.text('${r.angle.toStringAsFixed(1)}°'), findsWidgets);
    await _scrollTo(tester, find.text('Simpan ke riwayat'));
    expect(find.text('Simpan ke riwayat'), findsOneWidget);
  });

  testWidgets('flagged demo row shows the reason, no calibration', (
    tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Riwayat').last);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.textContaining('M-0137'));
    await tester.tap(find.textContaining('M-0137'));
    await tester.pumpAndSettle();
    expect(find.text('Hasil pengukuran'), findsOneWidget);
    await _scrollTo(tester, find.text('Perlu ditinjau'));
    expect(find.text('Perlu ditinjau'), findsOneWidget);
    await _scrollTo(tester, find.text('Ukur ulang'));
    expect(find.text('Atur area & garis dasar'), findsNothing);
  });

  testWidgets('failed detection opens calibration; auto + analyse → result', (
    tester,
  ) async {
    analysis.autoFailures = 2;
    _mockPicker(tester, '/data/upload.png');
    await _openHome(tester);
    await tester.tap(find.text('Unggah gambar'));
    await _runProcessing(tester, confirm: false);
    expect(
      find.textContaining('Tetesan tidak terdeteksi otomatis.'),
      findsOneWidget,
    );

    // still failing, then found
    await _scrollTo(tester, find.text('Deteksi otomatis'));
    await tester.tap(find.text('Deteksi otomatis'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Tetesan tidak terdeteksi otomatis.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Deteksi otomatis'));
    await tester.pumpAndSettle();
    expect(find.text('Rata-rata'), findsOneWidget); // live readout
    expect(find.text('Deteksi tetesan'), findsNothing);

    // nudging the area keeps the drop inside it; confirming measures again
    await tester.ensureVisible(find.text('Area'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Area'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Seluruh foto'));
    await tester.tap(find.text('Seluruh foto'));
    await tester.pumpAndSettle();
    final editor = find.byKey(const ValueKey('calibration-editor'));
    await tester.ensureVisible(editor);
    await tester.pumpAndSettle();
    final roi = runAnalysis(analysis.image, null).setup!.roi;
    final box = tester.getRect(editor);
    final s = box.width / 640;
    final top = (480 - 640 / 0.75) / 2;
    await tester.dragFrom(
      box.topLeft +
          Offset(
            (roi.left + roi.width / 2) * s,
            (roi.top + roi.height / 2 - top) * s,
          ),
      const Offset(60, 0),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Garis dasar berubah'), findsOneWidget);

    await _scrollTo(tester, find.text('Konfirmasi'));
    await tester.tap(find.text('Konfirmasi'));
    await tester.pumpAndSettle();
    expect(find.text('Hasil pengukuran'), findsOneWidget);
    expect(analysis.calls.last, isNotNull); // measured inside the user's area
    final r = pendingCapture.value!.outcome!.result!;
    expect(r.angle, closeTo(100, 0.5));

    // back from the result does not return to the calibration page
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Pengukuran terakhir'), findsOneWidget);
  });

  testWidgets('drawing the area and baseline by hand measures the drop', (
    tester,
  ) async {
    analysis.autoFailures = 99; // detection never helps here
    _mockPicker(tester, '/data/upload.png');
    await _openHome(tester);
    await tester.tap(find.text('Unggah gambar'));
    await _runProcessing(tester, confirm: false);
    expect(find.text('Area'), findsOneWidget);
    expect(find.text('Elips'), findsNothing); // nothing fitted yet
    expect(find.text('Konfirmasi'), findsNothing);
    expect(find.textContaining('Seret di foto'), findsOneWidget);

    await _scrollTo(tester, find.text('Seluruh foto'));
    await tester.tap(find.text('Seluruh foto'));
    await tester.pumpAndSettle();
    final editor = find.byKey(const ValueKey('calibration-editor'));
    await tester.ensureVisible(editor);
    await tester.pumpAndSettle();

    // whole 640×480 synthetic photo letterboxed into the 3:4 editor
    final box = tester.getRect(editor);
    final s = box.width / 640;
    final top = (480 - 640 / 0.75) / 2;
    Offset at(double x, double y) => box.topLeft + Offset(x * s, (y - top) * s);

    // start well away from the old box's corner handles
    await tester.dragFrom(at(120, 150), at(500, 345) - at(120, 150));
    await tester.pumpAndSettle();
    // the baseline is placed on the surface under the new area by itself
    expect(
      find.textContaining('ditempatkan otomatis', skipOffstage: false),
      findsOneWidget,
    );
    await tester.tap(find.text('Garis dasar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Seret dari titik kontak kiri'), findsOneWidget);
    await tester.ensureVisible(editor);
    await tester.pumpAndSettle();
    final box2 = tester.getRect(editor);
    Offset at2(double x, double y) =>
        box2.topLeft + Offset(x * s, (y - top) * s);
    await tester.dragFrom(at2(60, 330), at2(580, 330) - at2(60, 330));
    await tester.pumpAndSettle();

    // detect: the fitted ellipse and its tangents show up for confirmation
    await _scrollTo(tester, find.text('Deteksi tetesan'));
    await tester.tap(find.text('Deteksi tetesan'));
    await tester.pumpAndSettle();
    final used = analysis.calls.last!;
    expect(used.roi.left, closeTo(120, 3));
    expect(used.roi.top, closeTo(150, 3));
    expect(used.roi.bottom, closeTo(345, 3));
    expect(used.p1.y, closeTo(330, 3));
    expect(used.p2.y, closeTo(330, 3));
    expect(find.text('Konfirmasi'), findsOneWidget);
    expect(find.text('Rata-rata'), findsOneWidget);
    expect(find.textContaining('Young–Laplace'), findsOneWidget);
    expect(find.text('Hasil pengukuran'), findsNothing);

    // slide the ellipse along the baseline by hand: angles stay, the
    // result becomes a manual ellipse fit
    final e = runAnalysis(analysis.image, used).result!.ellipse!;
    await tester.tap(find.text('Elips'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(editor);
    await tester.pumpAndSettle();
    final box3 = tester.getRect(editor);
    Offset at3(double x, double y) =>
        box3.topLeft + Offset(x * s, (y - top) * s);
    await tester.timedDragFrom(
      at3(e.cx, e.cy),
      const Offset(40, 0),
      const Duration(milliseconds: 200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Elips disesuaikan manual'), findsOneWidget);

    await _scrollTo(tester, find.text('Konfirmasi'));
    await tester.tap(find.text('Konfirmasi'));
    await tester.pumpAndSettle();
    final r = pendingCapture.value!.outcome!.result!;
    expect(r.manual, isTrue);
    expect(r.angle, closeTo(100, 2));
    expect(r.ellipse!.cx, closeTo(e.cx + 40 / s, 2));
    expect(find.text('Hasil pengukuran'), findsOneWidget);
    await _scrollTo(tester, find.text('Referensi'));
    expect(find.text('Metode'), findsNothing);
    expect(find.text('Keyakinan'), findsNothing);
  });

  testWidgets('user adds, edits and deletes their own samples', (tester) async {
    await _openHome(tester);
    await tester.tap(find.text('Sampel').last);
    await tester.pumpAndSettle();

    // add Aluminium with a reference range
    await tester.tap(find.text('Tambah sampel'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama sampel'),
      'Kaca',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Nama sudah dipakai'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama sampel'),
      'Aluminium',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Min °'), '70');
    await tester.enterText(find.widgetWithText(TextFormField, 'Maks °'), '90');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Aluminium'), findsOneWidget); // its detail page
    expect(find.text('Belum ada pengukuran'), findsOneWidget);
    final alu = data.samples.items.last;
    expect(alu.name, 'Aluminium');
    expect(alu.reference!.label, '70–90°');

    // rename via the menu
    await tester.tap(find.byTooltip('Opsi sampel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah sampel'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama sampel'),
      'Aluminium 6061',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Aluminium 6061'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('5 sampel'), findsOneWidget);

    // deleting Teflon also deletes its 4 demo measurements
    await tester.tap(find.text('Teflon'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Opsi sampel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus sampel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('4 pengukuran sampel ini'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('4 sampel'), findsOneWidget);
    expect(data.measurements.items, hasLength(7));
    expect(data.samples.byId('ptfe'), isNull);

    // new photos default to the last sample used from its page
    await _scrollTo(tester, find.text('Aluminium 6061'));
    await tester.tap(find.text('Aluminium 6061'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Ukur sampel ini'));
    await tester.tap(find.text('Ukur sampel ini'));
    await tester.pumpAndSettle();
    expect(data.defaultSampleId, alu.id);
    await tester.pump(const Duration(seconds: 3)); // camera lookup timer
  });

  testWidgets('lists start nearest to the mean; Terbaru switches and sticks', (
    tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Sampel').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teflon'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Urutkan'));

    final repo = data.measurements;
    final mean = repo.statsFor('ptfe').mean;
    final rows = repo.forSample('ptfe');
    final nearest = rows.reduce(
      (a, b) => (a.angle - mean).abs() <= (b.angle - mean).abs() ? a : b,
    );
    String firstId() => tester
        .widgetList<MeasurementRow>(find.byType(MeasurementRow))
        .first
        .measurement
        .id;
    expect(data.resultOrder.value, ResultOrder.nearestMean);
    expect(firstId(), nearest.id);

    await tester.tap(find.text('Terbaru'));
    await tester.pumpAndSettle();
    expect(firstId(), rows.first.id); // newest
    expect(await data.database.getSetting('result_order'), 'newest');
  });

  testWidgets('theme follows the system by default; settings can override', (
    tester,
  ) async {
    await _openHome(tester);
    final ctx = tester.element(find.text('Pengukuran terakhir'));
    expect(Theme.of(ctx).brightness, Brightness.light); // test device: light

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Pengukuran terakhir'))).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('Pengaturan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terang'));
    await tester.pumpAndSettle();
    expect(themeMode.value, ThemeMode.light);
  });

  testWidgets('upload from home goes through processing to a new result', (
    tester,
  ) async {
    final calls = _mockPicker(tester, '/data/upload.png');
    await _openHome(tester);
    await tester.tap(find.text('Unggah gambar'));
    await _runProcessing(tester);
    expect(calls.single.arguments['source'], 1); // ImageSource.gallery
    expect(pendingCapture.value?.path, '/data/upload.png');
    expect(find.textContaining('Belum disimpan'), findsOneWidget);

    // Back returns to Beranda, not out of the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Pengukuran terakhir'), findsOneWidget);
  });

  testWidgets('cancelled pick stays put', (tester) async {
    _mockPicker(tester, null);
    await _openHome(tester);
    await tester.tap(find.text('Unggah gambar'));
    await tester.pumpAndSettle();
    expect(find.text('Pengukuran terakhir'), findsOneWidget);
    expect(pendingCapture.value, isNull);
  });

  testWidgets('system back walks pages, then visited tabs, never exits', (
    tester,
  ) async {
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await _openHome(tester);
    await tester.tap(find.text('Sampel').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PDMS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat').last);
    await tester.pumpAndSettle();
    expect(find.text('11 pengukuran'), findsOneWidget);

    await back(); // Riwayat → Sampel tab (still on PDMS detail)
    expect(find.textContaining('Polydimethylsiloxane'), findsOneWidget);
    await back(); // detail → samples list
    expect(find.text('4 sampel'), findsOneWidget);
    await back(); // Sampel → Beranda
    expect(find.text('Pengukuran terakhir'), findsOneWidget);

    await back(); // root: hint instead of exiting
    expect(find.text(AppShell.exitHint), findsOneWidget);
    expect(find.text('Pengukuran terakhir'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('back from a full-screen page returns to the tab', (
    tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Lihat detail'));
    await tester.pumpAndSettle();
    expect(find.text('Hasil pengukuran'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Pengukuran terakhir'), findsOneWidget);
  });

  testWidgets('a new photo is saved to the database and listed', (
    tester,
  ) async {
    _mockPicker(tester, '/data/upload.png');
    await _openHome(tester);
    await tester.tap(find.text('Unggah gambar'));
    await _runProcessing(tester);
    expect(find.textContaining('Belum disimpan'), findsOneWidget);

    await _scrollTo(tester, find.text('Simpan ke riwayat'));
    await tester.tap(find.text('Simpan ke riwayat'));
    await tester.pumpAndSettle();

    expect(find.text('12 pengukuran'), findsOneWidget);
    expect(find.text('M-0143 disimpan ke riwayat'), findsOneWidget);
    final saved = data.measurements.byId('M-0143')!;
    expect(saved.imagePath, '/store/M-0143.png');
    expect(saved.isDemo, isFalse);
    expect(saved.method.name, 'youngLaplace');
    expect(saved.angle, closeTo(100, 0.5));
    expect(pendingCapture.value, isNull);

    // geometry survives a reload from SQLite
    await data.measurements.load(seedDemo: false);
    final again = data.measurements.byId('M-0143')!;
    expect(again.analysis, isNotNull);
    expect(again.analysis!.thetaL, closeTo(saved.analysis!.thetaL, 0.01));

    // re-measure from the saved result through the calibration page
    await tester.pump(const Duration(seconds: 5)); // snackbar gone
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.textContaining('M-0143'));
    await tester.tap(find.textContaining('M-0143').first);
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Atur area & garis dasar'));
    await tester.tap(find.text('Atur area & garis dasar'));
    await tester.pumpAndSettle();
    expect(find.text('Deteksi & konfirmasi'), findsOneWidget);
    expect(find.text('Rata-rata'), findsOneWidget); // saved ellipse shown
    await _scrollTo(tester, find.text('Konfirmasi'));
    await tester.tap(find.text('Konfirmasi'));
    await tester.pumpAndSettle();
    // popped back to the (scrolled) results page
    expect(find.text('Deteksi & konfirmasi'), findsNothing);
    expect(find.text('Atur area & garis dasar'), findsOneWidget);
    expect(data.measurements.byId('M-0143')!.analysis, isNotNull);
  });

  testWidgets('settings: delete all analysis data after confirming', (
    tester,
  ) async {
    await _openHome(tester);
    await tester.tap(find.text('Pengaturan').last);
    await tester.pumpAndSettle();
    expect(find.text('Metode sudut'), findsNothing);
    expect(find.text('Kalibrasi'), findsNothing);
    expect(find.text('Minggu ini'), findsOneWidget);
    expect(find.text('Lebih lama'), findsOneWidget);

    await _scrollTo(tester, find.text('Hapus semua data analisis'));
    await tester.tap(find.text('Hapus semua data analisis'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus semua data analisis?'), findsOneWidget);

    await tester.tap(find.text('Batal')); // cancel keeps everything
    await tester.pumpAndSettle();
    expect(data.measurements.items, hasLength(11));

    await tester.tap(find.text('Hapus semua data analisis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(data.measurements.items, isEmpty);
    expect(find.text('11 pengukuran dihapus'), findsOneWidget);

    await tester.tap(find.text('Beranda').last);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada pengukuran'), findsOneWidget);
  });

  testWidgets('theme choice is written to the database', (tester) async {
    await _openHome(tester);
    await tester.tap(find.text('Pengaturan').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    expect(await data.loadThemeMode(), ThemeMode.dark);
  });

  testWidgets('home rotate button turns the app upside down and remembers', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('surfeye/orientation'),
      (call) async {
        calls.add(call);
        return null;
      },
    );
    addTearDown(() => screenRotation.value = ScreenRotation.auto);
    await _openHome(tester);
    await tester.tap(find.byTooltip('Rotasi layar: Otomatis'));
    await tester.pumpAndSettle();
    expect(find.text('Terbalik'), findsOneWidget);
    await tester.tap(find.text('Terbalik'));
    await tester.pumpAndSettle();

    expect(calls.single.method, 'setMode');
    expect(calls.single.arguments, 'upsideDown');
    expect(find.byTooltip('Rotasi layar: Terbalik'), findsOneWidget);
    expect(await data.loadScreenRotation(), ScreenRotation.upsideDown);
  });
}
