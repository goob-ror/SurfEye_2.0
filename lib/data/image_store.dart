import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

import '../engine/image_ops.dart';
import 'gray_png.dart';

/// A photo copied into app storage.
class StoredImage {
  const StoredImage({required this.path, required this.bytes, this.thumbnail});

  final String path;
  final int bytes;
  final Uint8List? thumbnail;
}

/// Keeps analysis photos in the app's private storage.
abstract class ImageStore {
  /// Stores [sourcePath] for measurement [id] in greyscale (what the
  /// analysis sees) and builds a thumbnail.
  Future<StoredImage> save(String id, String sourcePath);

  Future<void> delete(String path);

  /// Removes files no record points to (e.g. after a crash mid-save).
  Future<int> purgeOrphans(Set<String> keep);
}

class FileImageStore implements ImageStore {
  FileImageStore(this.directory);

  /// `<app documents>/captures`
  final Directory directory;

  static const thumbnailWidth = 192;

  @override
  Future<StoredImage> save(String id, String sourcePath) async {
    await directory.create(recursive: true);
    final png = await _grayPng(sourcePath);
    final File file;
    if (png != null) {
      file = await File(p.join(directory.path, '$id.png')).writeAsBytes(png);
    } else {
      // undecodable here: keep the original rather than lose the photo
      final ext = p.extension(sourcePath).toLowerCase();
      file = await File(sourcePath)
          .copy(p.join(directory.path, '$id${ext.isEmpty ? '.jpg' : ext}'));
    }
    return StoredImage(
      path: file.path,
      bytes: await file.length(),
      thumbnail: await _thumbnail(file),
    );
  }

  /// The photo at full resolution as a greyscale PNG (Rec. 601 luma, the
  /// same conversion the analysis uses), or null if it can't be decoded.
  Future<Uint8List?> _grayPng(String path) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromFilePath(path);
      final codec = await ui.instantiateImageCodecFromBuffer(buffer);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final rgba = await image.toByteData();
      final w = image.width, h = image.height;
      image.dispose();
      codec.dispose();
      if (rgba == null) return null;
      final gray = GrayImage.fromRgba(w, h, rgba.buffer.asUint8List()).pixels;
      return await Isolate.run(() => encodeGrayPng(w, h, gray));
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _thumbnail(File file) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      final codec = await ui.instantiateImageCodecFromBuffer(
        buffer,
        targetWidth: thumbnailWidth,
      );
      final frame = await codec.getNextFrame();
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return png?.buffer.asUint8List();
    } catch (_) {
      return null; // unreadable image: list falls back to an icon
    }
  }

  @override
  Future<void> delete(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<int> purgeOrphans(Set<String> keep) async {
    if (!await directory.exists()) return 0;
    var n = 0;
    await for (final e in directory.list()) {
      if (e is File && !keep.contains(e.path)) {
        await e.delete();
        n++;
      }
    }
    return n;
  }
}
