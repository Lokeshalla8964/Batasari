import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

import 'face_camera.dart';
import 'face_check_logic.dart';

/// web/face/face_check.js: the browser's front camera with MediaPipe
/// finding the face, all on the device.
extension type _FaceModule(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> supported();
  external JSPromise<_Session> open(JSFunction onFrame);
}

extension type _Session(JSObject _) implements JSObject {
  external JSObject get video;
  external void pause();
  external void resume();
  external JSPromise<JSUint8Array> capture();
  external void stop();
}

int _views = 0;

Future<FaceCamera> openFaceCamera() async {
  final _FaceModule module;

  try {
    final url = "${Uri.base.origin}/face/face_check.js";
    module = _FaceModule(await importModule(url.toJS).toDart);
  } catch (_) {
    throw const FaceCameraError(
      "Couldn't start the face check. Check your connection and try again.",
    );
  }

  if (!(await module.supported().toDart).toDart) {
    throw const FaceCameraError(
      "This browser can't run the face check. Update it, or use the "
      "Batasari app on Android.",
    );
  }

  final camera = _BrowserFaceCamera();

  try {
    camera._attach(await module.open(camera._onFrame.toJS).toDart);
  } catch (e) {
    await camera._frames.close();
    throw FaceCameraError(_why(e.toString()));
  }

  return camera;
}

String _why(String error) {
  if (error.contains("NotAllowed") || error.contains("Security")) {
    return "Batasari needs your camera for this. Allow it for this site "
        "(the camera icon in the address bar), then try again.";
  }

  if (error.contains("NotFound") || error.contains("Overconstrained")) {
    return "No camera found. Use a phone or a computer with a camera.";
  }

  if (error.contains("NotReadable")) {
    return "Another app is using the camera. Close it, then try again.";
  }

  return "Couldn't start the camera. Please try again.";
}

class _BrowserFaceCamera implements FaceCamera {
  final _frames = StreamController<FaceFrame>.broadcast();

  late final _Session _session;
  late final String _viewType;

  void _attach(_Session session) {
    _session = session;
    _viewType = "face-check-video-${_views++}";
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => session.video,
    );
  }

  void _onFrame(
    double width,
    double height,
    double faces,
    double x,
    double y,
    double w,
    double h,
    double eyesOpen,
    double turn,
    double depth,
  ) {
    if (_frames.isClosed) return;

    _frames.add(
      FaceFrame(
        image: Size(width, height),
        face: faces > 0 ? Rect.fromLTWH(x, y, w, h) : null,
        faces: faces.round(),
        eyesOpen: eyesOpen < 0 ? null : eyesOpen,
        // -999: the browser couldn't tell.
        turn: turn <= -999 ? null : turn,
        depth: depth <= -999 ? null : depth,
      ),
    );
  }

  @override
  Stream<FaceFrame> get frames => _frames.stream;

  @override
  Widget preview() => HtmlElementView(viewType: _viewType);

  @override
  Future<Uint8List> capture() async {
    _session.pause();
    return (await _session.capture().toDart).toDart;
  }

  @override
  Future<void> resume() async => _session.resume();

  @override
  Future<void> close() async {
    _session.stop();
    await _frames.close();
  }
}
