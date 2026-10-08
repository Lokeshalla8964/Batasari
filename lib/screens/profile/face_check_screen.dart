import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/face_check/face_camera.dart';
import '../../services/face_check/face_check_logic.dart';
import '../../theme/app_theme.dart';

/// The photo from a face check, and whether the blink was seen.
class FaceCheckResult {
  const FaceCheckResult({required this.photo, required this.blinked});

  final Uint8List photo;

  /// False when the traveller took the photo without a blink being seen
  /// - the team then checks it more carefully.
  final bool blinked;
}

/// The face check for the Verified tick, from Lokesh's sketch: the front
/// camera in a circle that's red until the face sits right in it and
/// green when it does; then a blink, and the photo takes itself. Retake
/// or Upload.
///
/// Faces are found on the device; nothing is sent from here. Returns the
/// photo when they tap Upload, or null when they leave.
class FaceCheckScreen extends StatefulWidget {
  const FaceCheckScreen({super.key});

  static Future<FaceCheckResult?> open(BuildContext context) {
    return Navigator.push<FaceCheckResult>(
      context,
      MaterialPageRoute(builder: (_) => const FaceCheckScreen()),
    );
  }

  @override
  State<FaceCheckScreen> createState() => _FaceCheckScreenState();
}

class _FaceCheckScreenState extends State<FaceCheckScreen> {
  static const _night = Color(0xFF0B1220);

  final _check = FaceCheck();

  FaceCamera? _camera;
  StreamSubscription<FaceFrame>? _frames;
  String? _error;

  Uint8List? _photo;
  bool _blinked = false;
  bool _taking = false;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _frames?.cancel();
    _camera?.close();
    super.dispose();
  }

  Future<void> _open() async {
    setState(() => _error = null);

    try {
      final camera = await FaceCamera.open();

      if (!mounted) {
        await camera.close();
        return;
      }

      setState(() => _camera = camera);
      _frames = camera.frames.listen(_look);
    } on FaceCameraError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = "Couldn't start the camera. Please try again.");
      }
    }
  }

  void _look(FaceFrame frame) {
    if (!mounted || _photo != null || _taking) return;

    final before = _check.step;
    final step = _check.add(frame);

    if (step == FaceCheckStep.done) {
      _take(blinked: true);
      return;
    }

    if (step != before || _check.blinkSlow != _slow) {
      setState(() => _slow = _check.blinkSlow);
    }
  }

  Future<void> _take({required bool blinked}) async {
    final camera = _camera;
    if (camera == null || _taking) return;

    setState(() => _taking = true);

    try {
      final photo = await camera.capture();

      if (!mounted) return;

      setState(() {
        _photo = photo;
        _blinked = blinked;
        _taking = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _taking = false;
        _error = "Couldn't take the photo. Please try again.";
      });
    }
  }

  Future<void> _retake() async {
    setState(() {
      _photo = null;
      _error = null;
      _slow = false;
      _check.restart();
    });

    await _camera?.resume();
  }

  void _upload() {
    final photo = _photo;
    if (photo == null) return;

    Navigator.pop(context, FaceCheckResult(photo: photo, blinked: _blinked));
  }

  (String, String) get _words {
    if (_photo != null) {
      return (
        "Your photo",
        _blinked
            ? "Upload it to send it to our team, or take it again."
            : "We couldn't see a blink, so our team will check this photo "
                  "more carefully.",
      );
    }

    return switch (_check.step) {
      FaceCheckStep.starting => (
        "Getting the camera ready…",
        "The first time takes a few seconds.",
      ),
      FaceCheckStep.noFace => (
        "Put your face in the circle",
        "Hold the camera at eye level, in good light.",
      ),
      FaceCheckStep.manyFaces => (
        "Just you, please",
        "Only one face in the circle.",
      ),
      FaceCheckStep.moveCloser => (
        "Move a little closer",
        "Your face should fill most of the circle.",
      ),
      FaceCheckStep.moveBack => (
        "Move back a little",
        "Your whole face should fit inside the circle.",
      ),
      FaceCheckStep.centre => (
        "Centre your face",
        "Move until your face is in the middle of the circle.",
      ),
      FaceCheckStep.holdStill => ("Hold still…", "That's it - stay there."),
      FaceCheckStep.blink => ("Now blink once", "The photo takes itself."),
      FaceCheckStep.done => ("Got it!", ""),
    };
  }

  Color get _ring {
    if (_photo != null || _check.placed) return AppTheme.success;
    if (_check.step == FaceCheckStep.starting) return Colors.white38;
    return AppTheme.danger;
  }

  Widget _circle(double size) {
    final photo = _photo;
    final camera = _camera;

    Widget inside;

    if (photo != null) {
      inside = Image.memory(photo, fit: BoxFit.cover);
    } else if (camera != null) {
      inside = camera.preview();
    } else {
      inside = const Center(
        child: CircularProgressIndicator(color: Colors.white54),
      );
    }

    return SizedBox.square(
      dimension: size + 20,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ClipOval(
            child: SizedBox.square(
              dimension: size,
              child: ColoredBox(color: Colors.black, child: inside),
            ),
          ),
          IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: size + 16,
              height: size + 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _ring, width: 6),
              ),
            ),
          ),
          if (_taking) const CircularProgressIndicator(color: Colors.white),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (title, hint) = _words;

    return Scaffold(
      backgroundColor: _night,
      appBar: AppBar(
        backgroundColor: _night,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          "Face check",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final size = math.min(
              360.0,
              math.min(box.maxWidth * 0.78, box.maxHeight * 0.48),
            );

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  if (_error != null) ...[
                    const SizedBox(height: 40),
                    const Icon(
                      Icons.no_photography_outlined,
                      size: 56,
                      color: Colors.white70,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _camera == null ? _open : _retake,
                      child: const Text("Try again"),
                    ),
                  ] else ...[
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 22),
                    _circle(size),
                    const SizedBox(height: 22),
                    if (_photo != null)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _retake,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                                minimumSize: const Size.fromHeight(50),
                              ),
                              icon: const Icon(Icons.refresh),
                              label: const Text("Retake"),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _upload,
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size.fromHeight(50),
                              ),
                              icon: const Icon(Icons.upload),
                              label: const Text("Upload"),
                            ),
                          ),
                        ],
                      )
                    else if (_slow)
                      TextButton(
                        onPressed: _taking ? null : () => _take(blinked: false),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        child: const Text("Having trouble? Take the photo now"),
                      ),
                  ],
                  const SizedBox(height: 18),
                  const Text(
                    "The face check runs on your device. Only the photo you "
                    "upload is sent, and only our team sees it.",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
