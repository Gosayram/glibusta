import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

/// Enough for the headers, a colour profile and a preview before the size of a photo.
const _headBytes = 256 * 1024;
const _maxKept = 500;
final _sizes = <String, Size?>{};

/// The size of a picture of the book in pixels, read from its first bytes. Null
/// when the format is unknown. A page has to know it before the picture is decoded.
Size? imageSizeOf(String url) {
  if (_sizes.containsKey(url)) return _sizes[url];
  Size? size;
  try {
    size = parseImageSize(_head(url));
  } on Object {
    size = null;
  }
  if (_sizes.length >= _maxKept) _sizes.remove(_sizes.keys.first);
  return _sizes[url] = size;
}

Uint8List _head(String url) {
  if (url.startsWith('data:')) {
    final start = url.indexOf(',') + 1;
    final length = (url.length - start).clamp(0, _headBytes ~/ 3 * 4);
    return base64Decode(url.substring(start, start + length ~/ 4 * 4));
  }
  final file = File(url.startsWith('file:') ? Uri.parse(url).toFilePath() : url).openSync();
  try {
    return file.readSync(_headBytes);
  } finally {
    file.closeSync();
  }
}

Size? parseImageSize(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  bool starts(List<int> magic, [int at = 0]) {
    for (var i = 0; i < magic.length; i++) {
      if (at + i >= bytes.length || bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  Size size(int width, int height) => Size(width.toDouble(), height.toDouble());

  if (starts(const [0x89, 0x50, 0x4E, 0x47]) && bytes.length >= 24) {
    return size(data.getUint32(16), data.getUint32(20));
  }
  if (starts(ascii.encode('GIF8')) && bytes.length >= 10) {
    return size(data.getUint16(6, Endian.little), data.getUint16(8, Endian.little));
  }
  if (starts(ascii.encode('RIFF')) && starts(ascii.encode('WEBP'), 8) && bytes.length >= 30) {
    if (starts(ascii.encode('VP8X'), 12)) {
      int uint24(int at) => bytes[at] | bytes[at + 1] << 8 | bytes[at + 2] << 16;
      return size(uint24(24) + 1, uint24(27) + 1);
    }
    if (starts(ascii.encode('VP8L'), 12)) {
      final bits = data.getUint32(21, Endian.little);
      return size((bits & 0x3FFF) + 1, (bits >> 14 & 0x3FFF) + 1);
    }
    return size(
      data.getUint16(26, Endian.little) & 0x3FFF,
      data.getUint16(28, Endian.little) & 0x3FFF,
    );
  }
  if (starts(const [0xFF, 0xD8])) {
    var at = 2;
    while (at + 9 < bytes.length && bytes[at] == 0xFF) {
      final marker = bytes[at + 1];
      // A frame header; the other markers of this range are tables.
      if (marker >= 0xC0 && marker <= 0xCF && !const {0xC4, 0xC8, 0xCC}.contains(marker)) {
        return size(data.getUint16(at + 7), data.getUint16(at + 5));
      }
      at += marker == 0xFF ? 1 : 2 + data.getUint16(at + 2);
    }
  }
  return null;
}
