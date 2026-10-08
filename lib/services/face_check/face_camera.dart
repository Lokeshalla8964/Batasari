import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'face_check_logic.dart';
import 'face_camera_mobile.dart'
    if (dart.library.js_interop) 'face_camera_web.dart'
    as platform;

/// The front camera, watching for a face, for the face check.
///
/// Faces are found on the device - ML Kit on Android, MediaPipe in the
/// browser - and nothing leaves it except the photo the traveller
/// chooses to upload.
abstract class FaceCamera {
  /// Opens the front camera. Throws [FaceCameraError] with a sentence
  /// to show when it can't.
  static Future<FaceCamera> open() => platform.openFaceCamera();

  /// What the camera sees, several times a second.
  Stream<FaceFrame> get frames;

  /// The live picture, filling its box, mirrored like a mirror.
  Widget preview();

  /// Takes the photo (as a JPEG) and stops looking for faces.
  Future<Uint8List> capture();

  /// Looks for faces again, for a retake.
  Future<void> resume();

  Future<void> close();
}

/// Why the camera couldn't open, in words for the traveller.
class FaceCameraError implements Exception {
  const FaceCameraError(this.message);

  final String message;

  @override
  String toString() => message;
}
