import 'package:material_ui/material_ui.dart';

import '../app/theme/surf_tokens.dart';
import '../data/mock_data.dart';
import '../data/models.dart';
import 'analysis_overlay.dart';
import 'captured_image.dart';
import 'drop_overlay.dart';

/// The photo behind a measurement: the user's photo zoomed onto the drop
/// with the measured contour, or for demo rows the bundled sample photo.
class MeasurementImage extends StatelessWidget {
  const MeasurementImage({
    super.key,
    required this.measurement,
    this.angleL,
    this.angleR,
    this.aspectRatio = 1,
  });

  final Measurement measurement;
  final double? angleL;
  final double? angleR;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final m = measurement;
    final path = m.imagePath;
    if (path == null) {
      return DropOverlay(
        drop: demoDrop(m.sampleId),
        angleL: angleL ?? m.angleL,
        angleR: angleR ?? m.angleR,
        aspectRatio: aspectRatio,
      );
    }
    if (m.analysis case final a?) {
      return AnalysisOverlay(path: path, analysis: a, aspectRatio: aspectRatio);
    }
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(SurfTokens.radiusCard),
        child: ColoredBox(
          color: context.surf.surface,
          child: CapturedImage(path: path),
        ),
      ),
    );
  }
}
