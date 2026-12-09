import 'dart:io';
import 'dart:ui' as ui;
import 'dart:ui' show Canvas, Color, FilterQuality, Paint, Rect, Size;

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/theme/surf_tokens.dart';
import '../../engine/analysis.dart';
import '../../ui/analysis_overlay.dart';
import '../../ui/captured_image.dart';

const _gallery = MethodChannel('surfeye/gallery');

/// The SurfEye logo stamped on exported photos.
const watermarkAsset = 'assets/branding/surfeye_watermark.png';

/// Watermark opacity on exported photos.
const watermarkOpacity = 0.7;

/// Width (logical px) the overlay's lines and labels are sized for; the
/// export scales them up to the output, so they read like on screen.
const _overlayWidth = 720.0;

/// Shape of the exported picture, the same as the results page.
const exportAspect = 4 / 3;

/// Exports narrower than this are scaled up, so a small drop still makes a
/// usable picture.
const _minExportWidth = 1080.0;

/// The photo at [path] in greyscale with the SurfEye logo in the
/// bottom-right corner at [watermarkOpacity], as PNG bytes.
///
/// With an [analysis] it is cropped to the drop exactly like the results
/// page and the measurement (baseline, fitted profile, θ markers) is drawn
/// on it; without one the whole photo is exported.
Future<Uint8List> watermarkedPng(String path, {DropAnalysis? analysis}) async {
  final photo = await _decode(await ui.ImmutableBuffer.fromFilePath(path));
  final logo = await _decode(
    await ui.ImmutableBuffer.fromAsset(watermarkAsset),
  );
  final pw = photo.width.toDouble(), ph = photo.height.toDouble();
  final a = analysis != null && analysis.imageWidth > 0 ? analysis : null;

  // what to show, in photo px (the analysis may run on a downscaled copy)
  final Rect view;
  if (a == null) {
    view = Rect.fromLTWH(0, 0, pw, ph);
  } else {
    final f = pw / a.imageWidth;
    final v = AnalysisOverlay.viewRect(a, exportAspect);
    view = Rect.fromLTWH(v.left * f, v.top * f, v.width * f, v.height * f);
  }
  final up = a == null || view.width >= _minExportWidth
      ? 1.0
      : _minExportWidth / view.width;
  final w = (view.width * up).roundToDouble();
  final h = (view.height * up).roundToDouble();

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  // the crop may reach past the photo edge, like on the results page
  canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = SurfTokens.paper);
  canvas.drawImageRect(
    photo,
    view,
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..colorFilter = grayscaleFilter
      ..filterQuality = FilterQuality.high,
  );

  if (a != null) {
    // analysis px → overlay px; the canvas then scales overlay px → output
    final k = w / _overlayWidth;
    canvas
      ..save()
      ..scale(k);
    final v = AnalysisOverlay.viewRect(a, exportAspect);
    AnalysisPainter(
      analysis: a,
      view: v,
      scale: _overlayWidth / v.width,
    ).paint(canvas, Size(_overlayWidth, h / k));
    canvas.restore();
  }

  // about a quarter of the short side wide, inset from the corner
  final side = w < h ? w : h;
  final lw = 0.25 * side;
  final lh = lw * logo.height / logo.width;
  final inset = 0.03 * side;
  canvas.drawImageRect(
    logo,
    Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
    Rect.fromLTWH(w - inset - lw, h - inset - lh, lw, lh),
    Paint()
      ..color = Color.fromRGBO(0, 0, 0, watermarkOpacity)
      ..filterQuality = FilterQuality.high,
  );

  final out = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  photo.dispose();
  logo.dispose();
  final png = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  return png!.buffer.asUint8List();
}

Future<ui.Image> _decode(ui.ImmutableBuffer buffer) async {
  final codec = await ui.instantiateImageCodecFromBuffer(buffer);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// Saves the watermarked photo of measurement [id], with its [analysis]
/// drawn on, to the device: the
/// Pictures/SurfEye album on Android, else the downloads (or documents)
/// folder. Returns where it went.
Future<String> saveToDevice(
  String path,
  String id, {
  DropAnalysis? analysis,
}) async {
  final bytes = await watermarkedPng(path, analysis: analysis);
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final name = 'SurfEye_${id}_$stamp.png';
  try {
    final where = await _gallery.invokeMethod<String>('saveImage', {
      'bytes': bytes,
      'name': name,
    });
    return where ?? name;
  } on MissingPluginException {
    final dir =
        await getDownloadsDirectory() ??
        await getApplicationDocumentsDirectory();
    final file = await File(p.join(dir.path, name)).writeAsBytes(bytes);
    return file.path;
  }
}
