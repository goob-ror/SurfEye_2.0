import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app/theme/surf_tokens.dart';

/// Shows an image in greyscale with Rec. 601 weights, the same conversion
/// the analysis uses, so what you see is what is measured.
const ColorFilter grayscaleFilter = ColorFilter.matrix(<double>[
  0.299, 0.587, 0.114, 0, 0, //
  0.299, 0.587, 0.114, 0, 0,
  0.299, 0.587, 0.114, 0, 0,
  0, 0, 0, 1, 0,
]);

/// A photo the user took or uploaded, shown whole (contain) in greyscale on
/// the surface colour. Falls back to [placeholder] if the file can't be read.
class CapturedImage extends StatelessWidget {
  const CapturedImage({
    super.key,
    required this.path,
    this.fit = BoxFit.contain,
    this.placeholder,
  });

  final String path;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    return ColorFiltered(colorFilter: grayscaleFilter, child: _image(context));
  }

  Widget _image(BuildContext context) {
    return Image.file(
      File(path),
      fit: fit,
      semanticLabel: 'Foto tetesan yang dianalisis',
      errorBuilder: (context, _, _) =>
          placeholder ??
          ColoredBox(
            color: context.surf.surface,
            child: Icon(
              Icons.broken_image_outlined,
              color: context.surf.mutedForeground,
            ),
          ),
    );
  }
}
