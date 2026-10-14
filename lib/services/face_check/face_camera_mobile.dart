import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'face_camera.dart';
import 'face_check_logic.dart';

/// The phone's front camera, with ML Kit finding the face in each frame
/// on the phone itself.
Future<FaceCamera> openFaceCamera() async {
  final List<CameraDescription> cameras;

  try {
    cameras = await availableCameras();
  } on CameraException {
    throw const FaceCameraError("Couldn't open the camera. Please try again.");
  }

  if (cameras.isEmpty) {
    throw const FaceCameraError("This phone has no camera Batasari can use.");
  }

  final front = cameras.firstWhere(
    (c) => c.lensDirection == CameraLensDirection.front,
    orElse: () => cameras.first,
  );

  final controller = CameraController(
    front,
    ResolutionPreset.high,
    enableAudio: false,
    imageFormatGroup: ImageFormatGroup.nv21,
  );

  try {
    await controller.initialize();
  } on CameraException catch (e) {
    await controller.dispose();

    throw FaceCameraError(
      e.code.contains("AccessDenied") || e.code.contains("ermission")
          ? "Batasari needs your camera for this. Allow it in your phone's "
                "settings, then try again."
          : "Couldn't open the camera. Please try again.",
    );
  }

  final camera = _PhoneFaceCamera(controller, front);
  await camera.resume();

  return camera;
}

class _PhoneFaceCamera implements FaceCamera {
  _PhoneFaceCamera(this._controller, this._description);

  final CameraController _controller;
  final CameraDescription _description;

  final _frames = StreamController<FaceFrame>.broadcast();

  // Landmarks (eyes, nose) for the side photo's real-head check.
  final _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      enableLandmarks: true,
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.15,
    ),
  );

  bool _busy = false;
  bool _closed = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Stream<FaceFrame> get frames => _frames.stream;

  @override
  Widget preview() {
    final size = _controller.value.previewSize;

    if (size == null) return const SizedBox.shrink();

    // The preview size is landscape; the phone is held upright.
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: size.height,
        height: size.width,
        child: CameraPreview(_controller),
      ),
    );
  }

  @override
  Future<void> resume() async {
    if (_closed || _controller.value.isStreamingImages) return;
    await _controller.startImageStream(_look);
  }

  @override
  Future<Uint8List> capture() async {
    if (_controller.value.isStreamingImages) {
      await _controller.stopImageStream();
    }

    final file = await _controller.takePicture();
    return file.readAsBytes();
  }

  @override
  Future<void> close() async {
    _closed = true;

    try {
      if (_controller.value.isStreamingImages) {
        await _controller.stopImageStream();
      }
    } catch (_) {}

    await _controller.dispose();
    await _detector.close();
    await _frames.close();
  }

  /// Up to about eight frames a second; the rest are dropped.
  Future<void> _look(CameraImage image) async {
    final now = DateTime.now();

    if (_busy || _closed) return;
    if (now.difference(_last) < const Duration(milliseconds: 120)) return;

    _busy = true;
    _last = now;

    try {
      final rotation = _rotation();
      if (rotation == null) return;

      final input = InputImage.fromBytes(
        bytes: image.planes.length == 1
            ? image.planes.first.bytes
            : _nv21(image),
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      );

      final faces = await _detector.processImage(input);

      if (_closed) return;

      final sideways =
          rotation == InputImageRotation.rotation90deg ||
          rotation == InputImageRotation.rotation270deg;

      final upright = sideways
          ? Size(image.height.toDouble(), image.width.toDouble())
          : Size(image.width.toDouble(), image.height.toDouble());

      Face? biggest;
      for (final f in faces) {
        if (biggest == null ||
            f.boundingBox.width > biggest.boundingBox.width) {
          biggest = f;
        }
      }

      final left = biggest?.leftEyeOpenProbability;
      final right = biggest?.rightEyeOpenProbability;

      _frames.add(
        FaceFrame(
          image: upright,
          face: biggest?.boundingBox,
          faces: biggest == null
              ? 0
              : faces
                    .where(
                      (f) =>
                          f.boundingBox.width >= biggest!.boundingBox.width / 2,
                    )
                    .length,
          eyesOpen: left == null || right == null
              ? null
              : math.min(left, right),
          // ML Kit: positive when the face turns towards the right of the
          // (not mirrored) picture - the person's own left.
          turn: biggest?.headEulerAngleY,
          depth: biggest == null ? null : _depth(biggest),
        ),
      );
    } catch (e) {
      // One frame the detector couldn't read: the next will do.
      debugPrint("FaceCamera: $e");
    } finally {
      _busy = false;
    }
  }

  /// How far the nose sits from the middle of the eyes, against the
  /// distance between them - positive towards the person's left (the
  /// picture's right). Null when a landmark is missing.
  static double? _depth(Face face) {
    final l = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final r = face.landmarks[FaceLandmarkType.rightEye]?.position;
    final nose = face.landmarks[FaceLandmarkType.noseBase]?.position;
    if (l == null || r == null || nose == null) return null;

    final apart = (l.x - r.x).abs();
    if (apart < 4) return null;

    return (nose.x - (l.x + r.x) / 2) / apart;
  }

  static const _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  /// How far to turn the camera's picture to stand the face upright.
  InputImageRotation? _rotation() {
    final device = _orientations[_controller.value.deviceOrientation];
    if (device == null) return null;

    final sensor = _description.sensorOrientation;
    final degrees = _description.lensDirection == CameraLensDirection.front
        ? (sensor + device) % 360
        : (sensor - device + 360) % 360;

    return InputImageRotationValue.fromRawValue(degrees);
  }

  /// The frame as NV21 - every Y byte, then V and U taking turns - from
  /// three planes with whatever row and pixel strides the camera uses.
  static Uint8List _nv21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final y = image.planes[0];
    final u = image.planes[1];
    final v = image.planes[2];

    final out = Uint8List(width * height + 2 * (width ~/ 2) * (height ~/ 2));
    var o = 0;

    for (var row = 0; row < height; row++) {
      final start = row * y.bytesPerRow;
      out.setRange(o, o + width, y.bytes, start);
      o += width;
    }

    final rowStride = u.bytesPerRow;
    final pixelStride = u.bytesPerPixel ?? 1;

    for (var row = 0; row < height ~/ 2; row++) {
      for (var col = 0; col < width ~/ 2; col++) {
        final i = row * rowStride + col * pixelStride;
        out[o++] = i < v.bytes.length ? v.bytes[i] : 128;
        out[o++] = i < u.bytes.length ? u.bytes[i] : 128;
      }
    }

    return out;
  }
}
