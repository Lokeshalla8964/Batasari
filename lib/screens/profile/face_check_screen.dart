import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/face_check/face_camera.dart';
import '../../services/face_check/face_check_logic.dart';
import '../../services/trust_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';

/// The photos from a face check, and what the phone saw.
class FaceCheckResult {
  const FaceCheckResult({
    required this.front,
    this.side,
    required this.blinked,
    this.turnAsked,
    this.turned = false,
    this.depthOk,
  });

  /// Taken after the blink.
  final Uint8List front;

  /// Taken after the head turned the way asked; null if they took the
  /// photos without it.
  final Uint8List? side;

  /// False when the photo was taken without a blink being seen - the team
  /// then checks it more carefully.
  final bool blinked;

  /// "left" or "right": the way they were asked to turn.
  final String? turnAsked;

  /// The turn was seen, the way asked.
  final bool turned;

  /// The face moved like a real head when it turned (true), or the phone
  /// couldn't tell (null).
  final bool? depthOk;

  /// What the phone saw, for the team (verification_requests.checks).
  Map<String, Object?> get checks => {
    "blink": blinked,
    "asked": turnAsked,
    "turn": turned ? turnAsked : null,
    "depth": depthOk,
  };
}

/// Where the face check is.
enum _Stage { front, side, review, notReal, waiting }

/// The face check for the Verified tick (Lokesh's sketch, then item 15):
/// the front camera in a circle that's red until the face sits right in
/// it and green when it does; a blink, and the front photo takes itself;
/// then a turn of the head to the left or right - chosen at random each
/// time - and the side photo takes itself. Retake or Upload.
///
/// The turn is also the fake-face check: a real head moves its nose out
/// from between the eyes as it turns; a photo or a screen stays flat.
/// Then it says it can't see a real face, and the third time in a day
/// means waiting 24 hours (supabase face_check_failed). It can be fooled
/// - staff still look at both photos.
///
/// Faces are found on the device; nothing is sent from here but that
/// count. Returns the photos when they tap Upload, or null when they
/// leave.
class FaceCheckScreen extends StatefulWidget {
  const FaceCheckScreen({
    super.key,
    this.reportNotReal,
    this.random,
    this.openCamera,
    this.clock,
  });

  /// Records a check that saw no real face; returns when the next try is
  /// allowed, or null for now. TrustService.faceCheckFailed by default.
  final Future<DateTime?> Function(String reason)? reportNotReal;

  /// For tests: picks the way to turn.
  final math.Random? random;

  /// For tests: a camera that isn't the phone's. FaceCamera.open by
  /// default.
  final Future<FaceCamera> Function()? openCamera;

  /// For tests: the time, for the checks' short holds.
  final DateTime Function()? clock;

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

  late final _check = FaceCheck(clock: widget.clock);
  TurnCheck? _turn;

  FaceCamera? _camera;
  StreamSubscription<FaceFrame>? _frames;
  String? _error;

  _Stage _stage = _Stage.front;
  Uint8List? _front;
  Uint8List? _side;
  bool _blinked = false;
  bool _taking = false;
  bool _slow = false;
  DateTime? _waitUntil;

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
      final camera = await (widget.openCamera ?? FaceCamera.open)();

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
    if (!mounted || _taking) return;

    switch (_stage) {
      case _Stage.front:
        final before = _check.step;
        final step = _check.add(frame);

        if (step == FaceCheckStep.done) {
          _takeFront(blinked: true);
          return;
        }

        if (step != before || _check.blinkSlow != _slow) {
          setState(() => _slow = _check.blinkSlow);
        }

      case _Stage.side:
        final turn = _turn;
        if (turn == null) return;

        final before = turn.step;
        final step = turn.add(frame);

        if (step == TurnStep.done) {
          _takeSide(turned: true);
          return;
        }

        if (step == TurnStep.flat) {
          _notReal();
          return;
        }

        if (step != before || turn.slow != _slow) {
          setState(() => _slow = turn.slow);
        }

      case _Stage.review:
      case _Stage.notReal:
      case _Stage.waiting:
        return;
    }
  }

  Future<Uint8List?> _capture() async {
    final camera = _camera;
    if (camera == null) return null;

    setState(() => _taking = true);

    try {
      return await camera.capture();
    } catch (_) {
      if (mounted) {
        setState(() => _error = "Couldn't take the photo. Please try again.");
      }
      return null;
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  /// The front photo, then on to the turn, the way picked at random.
  Future<void> _takeFront({required bool blinked}) async {
    if (_taking) return;

    final photo = await _capture();
    if (photo == null || !mounted) return;

    final random = widget.random ?? math.Random.secure();

    setState(() {
      _front = photo;
      _blinked = blinked;
      _slow = false;
      _turn = TurnCheck(
        random.nextBool() ? TurnDirection.left : TurnDirection.right,
        clock: widget.clock,
      );
      _stage = _Stage.side;
    });

    await _camera?.resume();
  }

  Future<void> _takeSide({required bool turned}) async {
    if (_taking) return;

    final photo = await _capture();
    if (photo == null || !mounted) return;

    setState(() {
      _side = photo;
      _slow = false;
      _stage = _Stage.review;
    });
  }

  /// A photo or a screen, not a real head: say so, and count it.
  Future<void> _notReal() async {
    setState(() => _stage = _Stage.notReal);

    final report = widget.reportNotReal ?? TrustService.faceCheckFailed;
    final until = await report("looked flat when turning");

    if (!mounted) return;

    if (until != null && until.isAfter(DateTime.now())) {
      setState(() {
        _waitUntil = until;
        _stage = _Stage.waiting;
      });
    }
  }

  Future<void> _retake() async {
    setState(() {
      _front = null;
      _side = null;
      _turn = null;
      _error = null;
      _slow = false;
      _stage = _Stage.front;
      _check.restart();
    });

    await _camera?.resume();
  }

  void _upload() {
    final front = _front;
    if (front == null) return;

    final turn = _turn;

    Navigator.pop(
      context,
      FaceCheckResult(
        front: front,
        side: _side,
        blinked: _blinked,
        turnAsked: turn?.direction.name,
        turned: turn?.turned ?? false,
        depthOk: turn?.depthOk,
      ),
    );
  }

  String get _way => _turn?.direction == TurnDirection.right ? "right" : "left";

  (String, String) get _words {
    switch (_stage) {
      case _Stage.review:
        final turned = _turn?.turned ?? false;
        return (
          "Your photos",
          _blinked && turned
              ? "Upload them to have them checked, or take them again."
              : "We couldn't see a ${_blinked ? "turn" : "blink"}, so a "
                    "person on our team will check these photos.",
        );

      case _Stage.notReal:
        return (
          "We can't see a real face",
          "Use your own face, in good light - not a photo or a screen. "
              "Then try again.",
        );

      case _Stage.waiting:
        final until = _waitUntil?.toLocal();
        final at = until == null
            ? "tomorrow"
            : "${until.day}/${until.month} at "
                  "${until.hour.toString().padLeft(2, "0")}:"
                  "${until.minute.toString().padLeft(2, "0")}";
        return (
          "Please try again later",
          "The face check didn't work three times today. You can try "
              "again after $at.",
        );

      case _Stage.side:
        return switch (_turn?.step ?? TurnStep.turn) {
          TurnStep.turn => (
            "Now turn your head to your $_way",
            "Slowly, just a little - like looking over your shoulder.",
          ),
          TurnStep.wrongWay => (
            "The other way",
            "Turn your head to your $_way.",
          ),
          TurnStep.noFace => (
            "Keep your face in the circle",
            "Turn only a little, to your $_way.",
          ),
          TurnStep.manyFaces => ("Just you, please", "Only one face."),
          TurnStep.hold => ("Hold it there…", "That's it."),
          TurnStep.done => ("Got it!", ""),
          TurnStep.flat => ("", ""),
        };

      case _Stage.front:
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
          FaceCheckStep.blink => (
            "Now blink once",
            "The front photo takes itself.",
          ),
          FaceCheckStep.done => ("Got it!", ""),
        };
    }
  }

  Color get _ring {
    switch (_stage) {
      case _Stage.review:
        return context.look.success;
      case _Stage.notReal:
      case _Stage.waiting:
        return context.look.danger;
      case _Stage.side:
        return (_turn?.placed ?? false)
            ? context.look.success
            : context.look.danger;
      case _Stage.front:
        if (_check.placed) return context.look.success;
        if (_check.step == FaceCheckStep.starting) return Colors.white38;
        return context.look.danger;
    }
  }

  Widget _circle(double size) {
    final camera = _camera;

    Widget inside;

    if (_stage == _Stage.review && _front != null) {
      inside = Image.memory(_front!, fit: BoxFit.cover);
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

  /// Both photos, small, under the title, to check before Upload.
  Widget _thumbs(double size) {
    Widget one(Uint8List? photo, String label) => Column(
      children: [
        ClipOval(
          child: SizedBox.square(
            dimension: size,
            child: photo == null
                ? const ColoredBox(
                    color: Colors.white10,
                    child: Icon(Icons.no_photography, color: Colors.white54),
                  )
                : Image.memory(photo, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        one(_front, "Front"),
        const SizedBox(width: 24),
        one(_side, "Side"),
      ],
    );
  }

  Widget _title(String title) {
    final arrow =
        _stage == _Stage.side &&
            (_turn?.step == TurnStep.turn || _turn?.step == TurnStep.wrongWay)
        ? Icon(
            // The preview is like a mirror: your left is the screen's left.
            _turn?.direction == TurnDirection.right
                ? Icons.arrow_forward
                : Icons.arrow_back,
            color: Colors.white,
            size: 28,
          )
        : null;

    final text = Text(
      title,
      textAlign: TextAlign.center,
      style: LookText.heading(26, color: Colors.white, height: 1.15),
    );

    if (arrow == null) return text;

    final left = _turn?.direction != TurnDirection.right;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (left) ...[arrow, const SizedBox(width: 8)],
        Flexible(child: text),
        if (!left) ...[const SizedBox(width: 8), arrow],
      ],
    );
  }

  Widget _buttons() {
    switch (_stage) {
      case _Stage.review:
        return Row(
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
        );

      case _Stage.notReal:
        return ElevatedButton(
          onPressed: _retake,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
          ),
          child: const Text("Try again"),
        );

      case _Stage.waiting:
        return OutlinedButton(
          onPressed: () => Navigator.pop(context),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: const BorderSide(color: Colors.white54),
            minimumSize: const Size.fromHeight(50),
          ),
          child: const Text("Close"),
        );

      case _Stage.front:
      case _Stage.side:
        if (!_slow) return const SizedBox.shrink();

        return TextButton(
          onPressed: _taking
              ? null
              : () => _stage == _Stage.front
                    ? _takeFront(blinked: false)
                    : _takeSide(turned: false),
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          child: Text(
            _stage == _Stage.front
                ? "Having trouble? Take the photo now"
                : "Having trouble? Take the side photo now",
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, hint) = _words;

    return Scaffold(
      backgroundColor: _night,
      appBar: AppBar(
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        leadingWidth: 68,
        leading: const Padding(
          padding: EdgeInsets.only(left: 16),
          child: Center(child: LookBackButton()),
        ),
        titleSpacing: 4,
        backgroundColor: _night,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          "Face check",
          style: LookText.heading(21, color: Colors.white),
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
                    _title(title),
                    const SizedBox(height: 8),
                    Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: LookText.hint(
                        size: 15.5,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (_stage == _Stage.review)
                      _thumbs(size * 0.46)
                    else if (_stage == _Stage.notReal ||
                        _stage == _Stage.waiting)
                      const Icon(
                        Icons.face_retouching_off,
                        size: 72,
                        color: Colors.white70,
                      )
                    else
                      _circle(size),
                    const SizedBox(height: 22),
                    _buttons(),
                  ],
                  const SizedBox(height: 18),
                  const Text(
                    "The face check runs on your device. Only the photos you "
                    "upload are sent, to be checked automatically or by our "
                    "verification team.",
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
