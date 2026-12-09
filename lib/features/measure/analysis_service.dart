import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../engine/analysis.dart';
import '../../engine/detect.dart';
import '../../engine/geometry.dart';
import '../../engine/image_ops.dart';
import '../../engine/region.dart';

/// What one analysis run produced. [setup] is always set when a drop area is
/// known (detected or given), even if the measurement itself failed, so the
/// calibration page can start from it.
class AnalysisOutcome {
  const AnalysisOutcome({
    this.result,
    this.setup,
    this.error,
    this.fittedEllipse,
  });

  final DropAnalysis? result;
  final DropSetup? setup;

  /// Ellipse fitted before a failed measurement (image px).
  final EllipseParams? fittedEllipse;

  /// The fitted ellipse (image px), also when the measurement itself failed.
  EllipseParams? get ellipse => result?.ellipse ?? fittedEllipse;

  /// User-facing reason when [result] is null.
  final String? error;

  bool get needsCalibration =>
      result == null || result!.confidence < autoAcceptConfidence;
}

/// Photo decoding + the engine. Swapped for a fake in widget tests.
abstract class AnalysisService {
  /// Grayscale copy of the photo at the analysis resolution.
  Future<GrayImage> decode(String path);

  /// Automatic detection when [setup] is null, else measures inside it.
  Future<AnalysisOutcome> analyze(GrayImage image, {DropSetup? setup});

  /// The substrate line under a drop area the user drew, or null.
  Future<BaselineGuess?> findBaseline(GrayImage image, Box roi);
}

class EngineAnalysisService implements AnalysisService {
  const EngineAnalysisService();

  /// Longest side analysed. Enough for sub-pixel edges on a phone photo
  /// while keeping one run around a second.
  static const maxDim = 2000;

  @override
  Future<GrayImage> decode(String path) async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        final f = math.max(w, h) / maxDim;
        if (f <= 1) return ui.TargetImageSize(width: w, height: h);
        return ui.TargetImageSize(
          width: (w / f).round(),
          height: (h / f).round(),
        );
      },
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final data = await image.toByteData();
    codec.dispose();
    final gray = GrayImage.fromRgba(
      image.width,
      image.height,
      data!.buffer.asUint8List(),
    );
    image.dispose();
    return gray;
  }

  @override
  Future<AnalysisOutcome> analyze(GrayImage image, {DropSetup? setup}) =>
      Isolate.run(() => runAnalysis(image, setup));

  @override
  Future<BaselineGuess?> findBaseline(GrayImage image, Box roi) =>
      Isolate.run(() => detectBaseline(image, roi));
}

/// The engine call itself (runs inside the background isolate).
AnalysisOutcome runAnalysis(GrayImage image, DropSetup? setup) {
  var s = setup;
  try {
    if (s == null) {
      final det = detectDrop(image);
      if (det == null) {
        return const AnalysisOutcome(
          error:
              'Tetesan tidak terdeteksi otomatis. Tandai area tetesan dan '
              'garis dasar secara manual.',
        );
      }
      s = det.setup;
    }
    return AnalysisOutcome(result: analyzeDrop(image, s), setup: s);
  } on AnalysisException catch (e) {
    return AnalysisOutcome(
      setup: s,
      error: e.message,
      fittedEllipse: e.ellipse,
    );
  }
}
