import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:batasari/services/photo_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

/// A small JPEG-shaped file: JFIF, an EXIF block with Orientation 6
/// and a GPS block, a comment, then image data.
Uint8List jpegWithExif({int orientation = 6}) {
  final gps = ascii.encode('GPS 17.3850N 78.4867E home');
  final tiff = <int>[
    0x49, 0x49, 0x2A, 0x00, 0x08, 0x00, 0x00, 0x00, // little-endian, IFD at 8
    0x02, 0x00, // two entries
    0x12,
    0x01,
    0x03,
    0x00,
    0x01,
    0x00,
    0x00,
    0x00,
    orientation,
    0x00,
    0x00,
    0x00,
    0x25,
    0x88,
    0x04,
    0x00,
    0x01,
    0x00,
    0x00,
    0x00,
    0x26,
    0x00,
    0x00,
    0x00, // GPS IFD at 38
    0x00, 0x00, 0x00, 0x00, // no next IFD
    ...gps,
  ];
  final app1 = [...ascii.encode('Exif'), 0, 0, ...tiff];
  final comment = ascii.encode('taken at my house');

  return Uint8List.fromList([
    0xFF, 0xD8,
    0xFF,
    0xE0,
    0x00,
    0x10,
    ...ascii.encode('JFIF'),
    0,
    1,
    1,
    0,
    0,
    1,
    0,
    1,
    0,
    0,
    0xFF, 0xE1, (app1.length + 2) >> 8, (app1.length + 2) & 0xFF, ...app1,
    0xFF,
    0xFE,
    (comment.length + 2) >> 8,
    (comment.length + 2) & 0xFF,
    ...comment,
    0xFF, 0xDB, 0x00, 0x04, 0x01, 0x02, // a stand-in table
    0xFF, 0xDA, 0x00, 0x04, 0x01, 0x00, 0x11, 0x22, 0x33, 0xFF, 0x00, 0x44,
    0xFF, 0xD9,
  ]);
}

bool contains(Uint8List bytes, String text) =>
    latin1.decode(bytes, allowInvalid: true).contains(text);

void main() {
  test(
    "a JPEG loses its GPS, comment and EXIF, but keeps which way up it is",
    () {
      final input = jpegWithExif();
      expect(contains(input, 'GPS 17.3850N'), isTrue);

      final out = stripPhotoMetadata(input);

      expect(contains(out, 'GPS 17.3850N'), isFalse);
      expect(contains(out, 'taken at my house'), isFalse);
      expect(out.sublist(0, 2), [0xFF, 0xD8]);
      expect(out.sublist(out.length - 2), [0xFF, 0xD9]);
      // The new EXIF block holds only Orientation = 6.
      expect(out.sublist(2, 4), [0xFF, 0xE1]);
      expect(out[2 + 4 + 6 + 8 + 2 + 8 + 1], 6);
      // JFIF, the table and the image data are untouched.
      expect(contains(out, 'JFIF'), isTrue);
      final scan = [
        0xFF,
        0xDA,
        0x00,
        0x04,
        0x01,
        0x00,
        0x11,
        0x22,
        0x33,
        0xFF,
        0x00,
        0x44,
      ];
      expect(latin1.decode(out).contains(latin1.decode(scan)), isTrue);
    },
  );

  test("an upright photo gets no EXIF block at all", () {
    final out = stripPhotoMetadata(jpegWithExif(orientation: 1));
    expect(contains(out, 'Exif'), isFalse);
    expect(contains(out, 'GPS 17.3850N'), isFalse);
  });

  test("a JPEG with nothing hidden comes back the same", () {
    final plain = Uint8List.fromList([
      0xFF,
      0xD8,
      0xFF,
      0xDB,
      0x00,
      0x04,
      0x01,
      0x02,
      0xFF,
      0xDA,
      0x00,
      0x04,
      0x01,
      0x00,
      0x11,
      0x22,
      0xFF,
      0xD9,
    ]);
    expect(stripPhotoMetadata(plain), plain);
  });

  test("a PNG loses its eXIf and text chunks", () {
    List<int> chunk(String type, List<int> data) => [
      (data.length >> 24) & 0xFF,
      (data.length >> 16) & 0xFF,
      (data.length >> 8) & 0xFF,
      data.length & 0xFF,
      ...ascii.encode(type),
      ...data,
      0,
      0,
      0,
      0,
    ];
    final png = Uint8List.fromList([
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      ...chunk('IHDR', List.filled(13, 1)),
      ...chunk('eXIf', ascii.encode('GPS 17.3850N')),
      ...chunk('tEXt', ascii.encode('Comment\u0000my house')),
      ...chunk('IDAT', [1, 2, 3]),
      ...chunk('IEND', []),
    ]);

    final out = stripPhotoMetadata(png);

    expect(contains(out, 'GPS 17.3850N'), isFalse);
    expect(contains(out, 'my house'), isFalse);
    expect(contains(out, 'IHDR'), isTrue);
    expect(contains(out, 'IDAT'), isTrue);
    expect(contains(out, 'IEND'), isTrue);
  });

  testWidgets("real photos still open as the same picture after stripping", (
    t,
  ) async {
    await t.runAsync(() async {
      for (final name in [
        'ananthagiri',
        'araku',
        'gandikota',
        'srisailam',
        'bhongir',
      ]) {
        final input = File(
          'assets/images/destinations/$name.jpg',
        ).readAsBytesSync();
        final out = stripPhotoMetadata(input);

        final a = await (await ui.instantiateImageCodec(input)).getNextFrame();
        final b = await (await ui.instantiateImageCodec(out)).getNextFrame();
        expect(
          [b.image.width, b.image.height],
          [a.image.width, a.image.height],
          reason: name,
        );
        expect(out.length <= input.length, isTrue, reason: name);
      }
    });
  });

  test("a file it can't read is uploaded as it was", () {
    final junk = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE1, 0xFF, 0xFF, 1, 2]);
    expect(stripPhotoMetadata(junk), junk);
    final other = Uint8List.fromList(ascii.encode('RIFF....WEBP'));
    expect(stripPhotoMetadata(other), other);
  });
}
