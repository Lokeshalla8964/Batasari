import 'dart:typed_data';

/// Takes the hidden details out of a photo before it is uploaded.
///
/// A phone camera writes where and when a photo was taken (GPS, time,
/// phone model) into the file, and image_picker's resize on Android
/// copies those details into the smaller copy it returns. Profile
/// photos, travel posts and secret-place photos are public by link, so
/// a photo taken at home could show where someone lives (security
/// review, 17 Oct 2026, M2).
///
/// JPEG: every EXIF/XMP block (APP1), IPTC block (APP13) and comment is
/// dropped. The one useful EXIF value, which way up the photo is, is
/// written back on its own, so portrait photos don't turn sideways.
/// PNG: the eXIf and text chunks are dropped. Anything else, or a file
/// that doesn't parse, comes back unchanged.
Uint8List stripPhotoMetadata(Uint8List bytes) {
  try {
    if (_isJpeg(bytes)) return _stripJpeg(bytes);
    if (_isPng(bytes)) return _stripPng(bytes);
  } catch (_) {
    // A file we can't read is uploaded as it was, never broken.
  }
  return bytes;
}

bool _isJpeg(Uint8List b) => b.length > 4 && b[0] == 0xFF && b[1] == 0xD8;

bool _isPng(Uint8List b) =>
    b.length > 8 &&
    b[0] == 0x89 &&
    b[1] == 0x50 &&
    b[2] == 0x4E &&
    b[3] == 0x47 &&
    b[4] == 0x0D &&
    b[5] == 0x0A &&
    b[6] == 0x1A &&
    b[7] == 0x0A;

Uint8List _stripJpeg(Uint8List b) {
  final kept = BytesBuilder(copy: false);
  int? orientation;
  var i = 2;

  while (i + 4 <= b.length) {
    if (b[i] != 0xFF) return b; // Not a marker where one must be.

    final marker = b[i + 1];

    // Fill bytes before a marker.
    if (marker == 0xFF) {
      i++;
      continue;
    }

    // Start of scan: the image data follows, untouched to the end.
    if (marker == 0xDA) {
      kept.add(Uint8List.sublistView(b, i));
      final head = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
      if (orientation != null && orientation != 1) {
        head.add(_orientationOnly(orientation));
      }
      head.add(kept.takeBytes());
      return head.takeBytes();
    }

    // Markers without a length.
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      kept.add(Uint8List.sublistView(b, i, i + 2));
      i += 2;
      continue;
    }

    final length = (b[i + 2] << 8) | b[i + 3];
    if (length < 2 || i + 2 + length > b.length) return b;

    final end = i + 2 + length;
    final isExif = marker == 0xE1;
    final drop = isExif || marker == 0xED || marker == 0xFE;

    if (isExif) {
      orientation ??= _readOrientation(Uint8List.sublistView(b, i + 4, end));
    }

    if (!drop) kept.add(Uint8List.sublistView(b, i, end));
    i = end;
  }

  return b; // No image data found: leave the file as it was.
}

/// The Orientation value (1-8) from an APP1 "Exif" block, or null.
int? _readOrientation(Uint8List app1) {
  // "Exif\0\0", then a TIFF header.
  if (app1.length < 14 ||
      app1[0] != 0x45 ||
      app1[1] != 0x78 ||
      app1[2] != 0x69 ||
      app1[3] != 0x66 ||
      app1[4] != 0 ||
      app1[5] != 0) {
    return null;
  }

  final tiff = Uint8List.sublistView(app1, 6);
  final little = tiff[0] == 0x49 && tiff[1] == 0x49;
  final big = tiff[0] == 0x4D && tiff[1] == 0x4D;
  if (!little && !big) return null;

  int u16(int at) =>
      little ? tiff[at] | (tiff[at + 1] << 8) : (tiff[at] << 8) | tiff[at + 1];
  int u32(int at) => little
      ? tiff[at] |
            (tiff[at + 1] << 8) |
            (tiff[at + 2] << 16) |
            (tiff[at + 3] << 24)
      : (tiff[at] << 24) |
            (tiff[at + 1] << 16) |
            (tiff[at + 2] << 8) |
            tiff[at + 3];

  final ifd = u32(4);
  if (ifd + 2 > tiff.length) return null;

  final count = u16(ifd);
  for (var n = 0; n < count; n++) {
    final entry = ifd + 2 + n * 12;
    if (entry + 12 > tiff.length) return null;
    if (u16(entry) == 0x0112) {
      final value = u16(entry + 8);
      return value >= 1 && value <= 8 ? value : null;
    }
  }
  return null;
}

/// An APP1 "Exif" block holding nothing but the Orientation value.
Uint8List _orientationOnly(int orientation) {
  return Uint8List.fromList([
    0xFF, 0xE1, 0x00, 0x22, // APP1, length 34
    0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // "Exif\0\0"
    0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // big-endian TIFF, IFD at 8
    0x00, 0x01, // one entry
    0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // Orientation, SHORT, 1
    0x00, orientation, 0x00, 0x00, // its value
    0x00, 0x00, 0x00, 0x00, // no next IFD
  ]);
}

Uint8List _stripPng(Uint8List b) {
  final out = BytesBuilder(copy: false)..add(Uint8List.sublistView(b, 0, 8));
  var i = 8;

  while (i + 12 <= b.length) {
    final length = (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
    final end = i + 12 + length;
    if (length < 0 || end > b.length) return b;

    final type = String.fromCharCodes(b.sublist(i + 4, i + 8));
    const drop = {'eXIf', 'tEXt', 'zTXt', 'iTXt'};
    if (!drop.contains(type)) out.add(Uint8List.sublistView(b, i, end));

    i = end;
    if (type == 'IEND') return out.takeBytes();
  }

  return b;
}
