import 'dart:io';
import 'dart:typed_data';

/// Encodes 8-bit greyscale pixels (row-major, [width]×[height]) as a PNG
/// (colour type 0): a third the size of the same image stored as RGBA.
Uint8List encodeGrayPng(int width, int height, Uint8List gray) {
  assert(gray.length == width * height);
  // each row: filter byte 2 ("Up", difference to the row above), then data
  final raw = Uint8List((width + 1) * height);
  for (var y = 0, o = 0; y < height; y++) {
    raw[o++] = 2;
    final row = y * width, prev = row - width;
    for (var x = 0; x < width; x++) {
      final up = y == 0 ? 0 : gray[prev + x];
      raw[o++] = (gray[row + x] - up) & 0xFF;
    }
  }

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 0) // greyscale
    ..setUint8(10, 0) // deflate
    ..setUint8(11, 0) // adaptive filtering
    ..setUint8(12, 0); // no interlace

  final out = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  _chunk(out, 'IHDR', ihdr.buffer.asUint8List());
  _chunk(out, 'IDAT', ZLibEncoder(level: 6).convert(raw));
  _chunk(out, 'IEND', Uint8List(0));
  return out.takeBytes();
}

void _chunk(BytesBuilder out, String type, List<int> data) {
  final head = ByteData(8)..setUint32(0, data.length);
  for (var i = 0; i < 4; i++) {
    head.setUint8(4 + i, type.codeUnitAt(i));
  }
  final headBytes = head.buffer.asUint8List();
  var crc = _crc(0xFFFFFFFF, headBytes, 4);
  crc = _crc(crc, data, 0) ^ 0xFFFFFFFF;
  out
    ..add(headBytes)
    ..add(data)
    ..add((ByteData(4)..setUint32(0, crc)).buffer.asUint8List());
}

final Uint32List _crcTable = () {
  final t = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    t[n] = c;
  }
  return t;
}();

int _crc(int crc, List<int> bytes, int from) {
  var c = crc;
  for (var i = from; i < bytes.length; i++) {
    c = _crcTable[(c ^ bytes[i]) & 0xFF] ^ (c >> 8);
  }
  return c;
}
