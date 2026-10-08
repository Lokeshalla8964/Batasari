import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

/// One look through the camera: how many faces, where the biggest one
/// is, and how open its eyes are.
class FaceFrame {
  const FaceFrame({
    required this.image,
    this.face,
    this.faces = 0,
    this.eyesOpen,
  });

  /// The picture's size, upright, in pixels.
  final Size image;

  /// The biggest face's box in that picture, or null when there's none.
  final Rect? face;

  /// Faces about as big as that one - a poster far behind doesn't count.
  final int faces;

  /// The less open of the two eyes, 0 (shut) to 1 (wide open), when the
  /// detector can tell.
  final double? eyesOpen;
}

/// Where the face check is - what the circle and the words say.
enum FaceCheckStep {
  /// No picture yet.
  starting,
  noFace,
  manyFaces,
  moveCloser,
  moveBack,
  centre,

  /// In the circle (green), staying there a moment.
  holdStill,

  /// In the circle (green): blink once.
  blink,

  /// Blinked: take the photo now.
  done,
}

/// The face check, frame by frame: the face must sit in the circle (the
/// central square of the picture, which is all the screen shows), then
/// blink once - eyes open, shut, open again. A blink is what a printed
/// photo held up to the camera can't do.
///
/// Kept apart from the camera so it can be tested with made-up frames.
class FaceCheck {
  FaceCheck({DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final DateTime Function() _now;

  /// The face's width against the circle's: smaller is too far away,
  /// bigger is too close.
  static const double minSize = 0.35;
  static const double maxSize = 0.85;

  /// How far the face's centre may be from the circle's, against the
  /// circle's width.
  static const double maxOffCentre = 0.15;

  /// In the circle this long before the blink is asked for.
  static const Duration holdFor = Duration(milliseconds: 600);

  /// Out of the circle for less than this - a blink nods the head - is
  /// let go.
  static const Duration grace = Duration(milliseconds: 500);

  /// Asked to blink for this long without one: offer to take the photo
  /// anyway, for the team to check without it.
  static const Duration blinkPatience = Duration(seconds: 12);

  /// Eyes count as shut this far below how open they were, and as open
  /// again within this much of it. Relative, because cameras and faces
  /// differ: one detector says 0.95 for open eyes, another 0.8.
  static const double shutDrop = 0.35;
  static const double openDrop = 0.15;

  FaceCheckStep step = FaceCheckStep.starting;

  DateTime? _placedSince;
  DateTime? _lostSince;
  DateTime? _blinkAskedAt;
  double _openest = 0;
  bool _shut = false;

  /// The ring is green.
  bool get placed =>
      step == FaceCheckStep.holdStill ||
      step == FaceCheckStep.blink ||
      step == FaceCheckStep.done;

  /// Asked to blink for a while and none seen.
  bool get blinkSlow =>
      step == FaceCheckStep.blink &&
      _blinkAskedAt != null &&
      _now().difference(_blinkAskedAt!) >= blinkPatience;

  /// Feeds one frame and returns the step it leads to. [FaceCheckStep.done]
  /// means: take the photo now.
  FaceCheckStep add(FaceFrame frame) {
    if (step == FaceCheckStep.done) return step;

    final now = _now();
    final problem = _placement(frame);

    if (problem != null) {
      // A moment out of the circle while already in it doesn't count.
      if (placed) {
        _lostSince ??= now;
        if (now.difference(_lostSince!) < grace) return step;
      }

      _reset();
      return step = problem;
    }

    _lostSince = null;
    _placedSince ??= now;

    if (now.difference(_placedSince!) < holdFor) {
      return step = FaceCheckStep.holdStill;
    }

    if (step != FaceCheckStep.blink) {
      step = FaceCheckStep.blink;
      _blinkAskedAt = now;
    }

    final open = frame.eyesOpen;
    if (open == null) return step;

    _openest = math.max(_openest, open);

    // Not sure yet what open looks like for this face.
    if (_openest < 0.5) return step;

    if (!_shut && open < _openest - shutDrop) {
      _shut = true;
    } else if (_shut && open > _openest - openDrop) {
      return step = FaceCheckStep.done;
    }

    return step;
  }

  /// Starts again, for a retake.
  void restart() {
    _reset();
    step = FaceCheckStep.starting;
  }

  FaceCheckStep? _placement(FaceFrame frame) {
    final face = frame.face;

    if (frame.faces == 0 || face == null) return FaceCheckStep.noFace;
    if (frame.faces > 1) return FaceCheckStep.manyFaces;

    final circle = math.min(frame.image.width, frame.image.height);
    if (circle <= 0) return FaceCheckStep.noFace;

    final size = face.width / circle;
    if (size < minSize) return FaceCheckStep.moveCloser;
    if (size > maxSize) return FaceCheckStep.moveBack;

    final dx = (face.center.dx - frame.image.width / 2) / circle;
    final dy = (face.center.dy - frame.image.height / 2) / circle;
    if (math.sqrt(dx * dx + dy * dy) > maxOffCentre) {
      return FaceCheckStep.centre;
    }

    return null;
  }

  void _reset() {
    _placedSince = null;
    _lostSince = null;
    _blinkAskedAt = null;
    _openest = 0;
    _shut = false;
  }
}
