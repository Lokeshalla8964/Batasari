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
    this.turn,
    this.depth,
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

  /// How far the head is turned, in degrees: positive to the person's
  /// own left, negative to their right. Null when the detector can't tell.
  final double? turn;

  /// How far the nose sits from the middle of the eyes, against the
  /// distance between the eyes: positive to the person's left. A real
  /// head turning moves the nose that way (it stands out from the face);
  /// a photo or a screen turned the same way doesn't. Null when unknown.
  final double? depth;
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

/// Which way the side photo asks the head to turn - chosen at random each
/// time, so a video recorded beforehand can't know (Lokesh's list, item
/// 15). "Left" is the person's own left, which in the mirror-like
/// preview is also the left of the screen.
enum TurnDirection { left, right }

/// Where the side photo is - what the circle and the words say.
enum TurnStep {
  /// Asked to turn; not far enough yet.
  turn,

  /// Turned the other way.
  wrongWay,
  noFace,
  manyFaces,

  /// Turned far enough (green): staying there a moment.
  hold,

  /// Take the side photo now.
  done,

  /// Turned far enough, but the face stayed flat - a photo or a screen,
  /// not a real head. The check stops here.
  flat,
}

/// The side photo, after the front one: turn the head the way asked, a
/// little - as when looking over a shoulder - and the photo takes itself.
///
/// It's also the fake-face check (item 15, A2): a real head turning moves
/// the nose out from between the eyes ([FaceFrame.depth]); a printed
/// photo or a phone screen turned the same way stays flat. Staff still
/// look at both photos - this can be fooled, and is never the decision.
///
/// The thresholds need tuning on real phones; they're kept here so that
/// is one place.
class TurnCheck {
  TurnCheck(this.direction, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;

  final TurnDirection direction;
  final DateTime Function() _now;

  /// Turned at least this far, in degrees, counts.
  static const double turnFar = 18;

  /// The nose's move that shows a real head at that turn (about 0.1 for a
  /// real face), and below which it's flat (about 0 for a photo).
  static const double realDepth = 0.05;
  static const double flatDepth = 0.025;

  /// Turned far enough but flat in this many frames in a row: flat. One
  /// noisy frame isn't enough to tell someone their face isn't real.
  static const int flatFrames = 5;

  /// Turned far enough this long before the photo.
  static const Duration holdFor = Duration(milliseconds: 300);

  /// Asked this long without a turn: offer to take the photo anyway.
  static const Duration patience = Duration(seconds: 12);

  TurnStep step = TurnStep.turn;

  DateTime? _askedAt;
  DateTime? _heldSince;
  int _flatInARow = 0;
  bool _realSeen = false;
  bool _turnSeen = false;

  /// The turn was seen, the way asked.
  bool get turned => _turnSeen;

  /// The face moved like a real head: true, false (flat) or null (the
  /// detector couldn't tell).
  bool? get depthOk =>
      step == TurnStep.flat ? false : (_realSeen ? true : null);

  /// The ring is green.
  bool get placed => step == TurnStep.hold || step == TurnStep.done;

  /// Asked to turn for a while and nothing seen.
  bool get slow =>
      step != TurnStep.done &&
      step != TurnStep.flat &&
      _askedAt != null &&
      _now().difference(_askedAt!) >= patience;

  /// Feeds one frame and returns the step it leads to.
  TurnStep add(FaceFrame frame) {
    if (step == TurnStep.done || step == TurnStep.flat) return step;

    final now = _now();
    _askedAt ??= now;

    if (frame.faces == 0 || frame.face == null) {
      _heldSince = null;
      return step = TurnStep.noFace;
    }
    if (frame.faces > 1) {
      _heldSince = null;
      return step = TurnStep.manyFaces;
    }

    final turn = frame.turn;
    if (turn == null) {
      _heldSince = null;
      return step = TurnStep.turn;
    }

    // Positive is the way asked.
    final way = direction == TurnDirection.left ? turn : -turn;

    if (way <= -turnFar) {
      _heldSince = null;
      _flatInARow = 0;
      return step = TurnStep.wrongWay;
    }

    if (way < turnFar) {
      _heldSince = null;
      _flatInARow = 0;
      return step = TurnStep.turn;
    }

    final depth = frame.depth;
    if (depth != null) {
      final out = direction == TurnDirection.left ? depth : -depth;

      if (out < flatDepth) {
        _flatInARow++;
        if (_flatInARow >= flatFrames) return step = TurnStep.flat;
      } else {
        _flatInARow = 0;
        if (out >= realDepth) _realSeen = true;
      }
    }

    _turnSeen = true;
    _heldSince ??= now;

    if (now.difference(_heldSince!) >= holdFor && _flatInARow == 0) {
      return step = TurnStep.done;
    }

    return step = TurnStep.hold;
  }
}
