import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../data/app_data.dart';
import '../../data/models.dart';
import '../../engine/image_ops.dart';
import '../../engine/sfe.dart';
import '../../ui/surf_card.dart';
import 'analysis_service.dart';

/// Where the image being analysed came from.
enum CaptureSource { camera, gallery }

/// The photo of the measurement in progress (not saved yet), with what the
/// pipeline has produced for it so far.
class PendingCapture {
  PendingCapture(
    this.path,
    this.source, {
    DateTime? capturedAt,
    this.sampleId = '',
    this.liquidId = Liquid.waterId,
    this.image,
    this.outcome,
  }) : capturedAt = capturedAt ?? DateTime.now();

  final String path;
  final CaptureSource source;
  final DateTime capturedAt;
  final String sampleId;

  /// Probe liquid of the drop.
  final String liquidId;

  /// Decoded grayscale photo (analysis resolution).
  final GrayImage? image;

  /// Latest engine run.
  final AnalysisOutcome? outcome;

  PendingCapture copyWith({
    String? sampleId,
    String? liquidId,
    GrayImage? image,
    AnalysisOutcome? outcome,
  }) => PendingCapture(
    path,
    source,
    capturedAt: capturedAt,
    sampleId: sampleId ?? this.sampleId,
    liquidId: liquidId ?? this.liquidId,
    image: image ?? this.image,
    outcome: outcome ?? this.outcome,
  );

  /// Unsaved measurement for the results screen, or null before a
  /// successful run.
  Measurement? draft({String id = newMeasurementId}) {
    final r = outcome?.result;
    if (r == null) return null;
    return Measurement.fromAnalysis(
      r,
      id: id,
      sampleId: sampleId,
      capturedAt: capturedAt,
      liquidId: liquidId,
      imagePath: path,
    );
  }
}

final ValueNotifier<PendingCapture?> pendingCapture = ValueNotifier(null);

/// Measurement id used for a fresh, not yet saved analysis.
const newMeasurementId = 'baru';

/// Starts the analysis of a new photo.
void startAnalysis(
  BuildContext context,
  String path,
  CaptureSource source, {
  bool replace = false,
}) {
  pendingCapture.value = PendingCapture(
    path,
    source,
    sampleId: context.appData.defaultSampleId,
    liquidId: context.appData.defaultLiquidId,
  );
  final router = GoRouter.of(context);
  if (replace) {
    router.pushReplacement(Routes.processing);
  } else {
    router.push(Routes.processing);
  }
}

final ImagePicker _picker = ImagePicker();

/// Opens the gallery (or the system camera) and, if the user picked an image,
/// continues to the processing screen. Pass [replace] from the camera screen
/// so back from the result skips it.
Future<void> pickAndAnalyze(
  BuildContext context,
  CaptureSource source, {
  bool replace = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  XFile? file;
  try {
    file = await _picker.pickImage(
      source: source == CaptureSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // Full resolution: the edge fit needs every pixel.
      requestFullMetadata: false,
    );
  } catch (e) {
    showSurfSnack(
      messenger,
      source == CaptureSource.camera
          ? 'Kamera tidak dapat dibuka.'
          : 'Galeri tidak dapat dibuka.',
      success: false,
    );
    return;
  }
  if (file == null || !context.mounted) return; // cancelled
  startAnalysis(context, file.path, source, replace: replace);
}
