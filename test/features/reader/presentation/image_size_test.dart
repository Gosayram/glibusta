import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:glibusta/features/reader/presentation/image_size.dart';
import 'package:image/image.dart' as img;

void main() {
  test('the size comes from the header of a picture', () {
    final picture = img.Image(width: 70, height: 130);
    final jpeg = img.encodeJpg(picture);
    expect(parseImageSize(jpeg), const Size(70, 130));
    expect(parseImageSize(img.encodePng(picture)), const Size(70, 130));
    expect(parseImageSize(img.encodeGif(picture)), const Size(70, 130));
    expect(parseImageSize(img.encodeWebP(picture)), const Size(70, 130));

    expect(imageSizeOf('data:image/jpeg;base64,${base64Encode(jpeg)}'), const Size(70, 130));
    final file = File('${Directory.systemTemp.path}/size_test.jpg')..writeAsBytesSync(jpeg);
    addTearDown(file.deleteSync);
    expect(imageSizeOf(file.path), const Size(70, 130));
  });

  test('damaged and missing pictures have no size', () {
    expect(imageSizeOf('data:image/png;base64,!!'), isNull);
    expect(imageSizeOf('/no/such/file.png'), isNull);
    expect(parseImageSize(utf8.encode('<svg/>')), isNull);
    final jpeg = img.encodeJpg(img.Image(width: 9, height: 9));
    for (var length = 0; length < 40; length++) {
      parseImageSize(jpeg.sublist(0, length));
    }
  });
}
