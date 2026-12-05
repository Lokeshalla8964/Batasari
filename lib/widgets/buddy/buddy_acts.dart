import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'buddy_painter.dart';

/// The buddy's box on Home, in logical pixels. The drawing fills its
/// lower two thirds; the top is room for the leaf and for jumps.
const double kBuddyBox = 88;

/// The buddy at one moment on the screen.
@immutable
class BuddyFrame {
  const BuddyFrame({
    required this.pos,
    required this.pose,
    this.tilt = 0,
    this.hideBelow,
  });

  /// The top left of its box, in screen pixels.
  final Offset pos;
  final BuddyPose pose;

  /// A lean, in radians, about its feet.
  final double tilt;

  /// Peeking over a card: nothing of the buddy below this screen line
  /// shows, as if it stood behind the card.
  final double? hideBelow;
}

/// A short piece of motion: how long it lasts, and the frame at each
/// moment of it ([at] takes seconds from its start).
class BuddyAct {
  BuddyAct(this.name, this.seconds, this.at, {this.say, this.stillFine});

  final String name;
  final double seconds;
  final BuddyFrame Function(double t) at;

  /// What it says as the act starts.
  final String? say;

  /// Checked every frame: false stops the act (the card it hides
  /// behind scrolled away).
  final bool Function()? stillFine;
}

double _clamp01(double x) => x.clamp(0.0, 1.0);
double _seg(double t, double a, double b) => _clamp01((t - a) / (b - a));
double _ease(double x) => x < 0.5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;
double _breath(double t) => 0.022 * math.sin(2 * math.pi * t / 1.6);
double _wiggle(double t) => 0.10 * math.sin(2 * math.pi * t / 1.3);

/// Eyes shut for a moment at each of [at].
double _blink(double t, List<double> at) {
  for (final b in at) {
    final d = t - b;
    if (d >= 0 && d < 0.16) {
      return d < 0.08 ? d / 0.08 : 1 - (d - 0.08) / 0.08;
    }
  }
  return 0;
}

/// After a landing at [at]: a squash that settles.
double _landing(double t, double at) {
  final d = t - at;
  if (d < 0 || d > 0.35) return 0;
  return 0.13 * math.exp(-d * 9) * math.cos(d * 20);
}

/// A jump from [from] to [to], [height] pixels high at the top.
Offset _arc(double x, Offset from, Offset to, double height) =>
    Offset.lerp(from, to, x)! + Offset(0, -height * 4 * x * (1 - x));

/// Every move the buddy makes on Home. Positions are its box's top left.
abstract final class BuddyActs {
  // ------------------------------------------------------------------
  // STILL
  // ------------------------------------------------------------------

  static const _awake = BuddyPose();

  static const _asleep = BuddyPose(
    face: BuddyFace.sleepy,
    leafDroop: 0.55,
    leafCurl: 1,
    squash: 0.05,
    extra: BuddyExtra.zzz,
    extraT: 0.3,
  );

  /// Standing at [at] doing nothing - or asleep.
  static BuddyFrame rest(Offset at, {bool asleep = false}) =>
      BuddyFrame(pos: at, pose: asleep ? _asleep : _awake);

  static BuddyAct blink(Offset at) => BuddyAct(
    "blink",
    0.18,
    (t) => BuddyFrame(
      pos: at,
      pose: BuddyPose(blink: 1 - (2 * t / 0.18 - 1).abs()),
    ),
  );

  /// Eyes left, then right, then back.
  static BuddyAct lookAround(Offset at) => BuddyAct("look", 1.8, (t) {
    final double look;
    if (t < 0.25) {
      look = -0.9 * _ease(t / 0.25);
    } else if (t < 0.7) {
      look = -0.9;
    } else if (t < 0.95) {
      look = -0.9 + 1.8 * _ease((t - 0.7) / 0.25);
    } else if (t < 1.45) {
      look = 0.9;
    } else {
      look = 0.9 * (1 - _ease(_seg(t, 1.45, 1.7)));
    }
    return BuddyFrame(
      pos: at,
      pose: BuddyPose(
        lookX: look,
        blink: _blink(t, const [0.82]),
        leafTurn: 0.08 * math.sin(2 * math.pi * t / 0.9),
      ),
    );
  });

  // ------------------------------------------------------------------
  // HELLO
  // ------------------------------------------------------------------

  /// A hop, a wave, and [say].
  static BuddyAct hello(Offset at, {required String say, bool hop = true}) {
    const seconds = 2.4;
    return BuddyAct("hello", seconds, say: say, (t) {
      final up = hop && t < 0.4
          ? math.sin(math.pi * _seg(t, 0, 0.4)) * 0.35
          : 0.0;
      final talking = t > 0.45 && t < seconds - 0.4;
      return BuddyFrame(
        pos: at,
        pose: BuddyPose(
          face: talking ? BuddyFace.talk : BuddyFace.grin,
          mouthOpen: 0.5 + 0.5 * math.sin(2 * math.pi * t * 3.4),
          rightArm: t > 0.4
              ? 1.35 + 0.3 * math.sin(2 * math.pi * (t - 0.4) * 2.2)
              : 0.2,
          squash: _breath(t) + (hop ? _landing(t, 0.4) : 0),
          jump: up,
          leafTurn: _wiggle(t),
          blink: _blink(t, const [1.1]),
          lookX: -0.2,
        ),
      );
    });
  }

  /// A quick happy hop: it heard the tap, and opens the chat.
  static BuddyAct hop(Offset at) => BuddyAct("hop", 0.32, (t) {
    final x = _seg(t, 0, 0.32);
    return BuddyFrame(
      pos: at,
      pose: BuddyPose(
        face: BuddyFace.grin,
        jump: math.sin(math.pi * x) * 0.3,
        squash: x < 0.15 ? 0.08 : -0.05 * math.sin(math.pi * x),
        leftArm: 1.2 * math.sin(math.pi * x),
        rightArm: 1.2 * math.sin(math.pi * x),
      ),
    );
  });

  // ------------------------------------------------------------------
  // POKED
  // ------------------------------------------------------------------

  static BuddyAct giggle(Offset at, {String? say}) =>
      BuddyAct("giggle", 0.7, say: say, (t) {
        final x = _seg(t, 0, 0.3);
        return BuddyFrame(
          pos: at,
          pose: BuddyPose(
            face: t < 0.55 ? BuddyFace.giggle : BuddyFace.grin,
            squash: 0.1 * math.exp(-t * 7) + _breath(t),
            jump: 0.18 * math.sin(math.pi * x),
            leftArm: 0.6,
            rightArm: 0.6,
            leafTurn: 0.25 * math.sin(t * 30) * math.exp(-t * 3),
            lookX: 0.3,
            lookY: 0.5,
          ),
        );
      });

  /// Poked too many times: stamps its feet, red, steaming.
  static BuddyAct angry(Offset at) =>
      BuddyAct("angry", 1.6, say: "Hey! Stop poking me!", (t) {
        return BuddyFrame(
          pos: at + Offset(0, -2 * math.sin(t * 30).abs()),
          pose: BuddyPose(
            face: BuddyFace.angry,
            heat: _seg(t, 0, 0.2),
            walking: true,
            step: t * 22,
            squash: 0.05 + 0.03 * math.sin(t * 22),
            leftArm: 0.9,
            rightArm: 0.9,
            leafTurn: 0.08 * math.sin(t * 60),
            extra: BuddyExtra.steam,
            extraT: (t * 1.4) % 1.0,
          ),
        );
      });

  /// Calms down with a sigh, and makes up.
  static BuddyAct forgive(Offset at) =>
      BuddyAct("forgive", 1.6, say: "Okay, okay. Friends again?", (t) {
        final x = _seg(t, 0, 0.6);
        return BuddyFrame(
          pos: at,
          pose: BuddyPose(
            face: x < 0.5 ? BuddyFace.angry : BuddyFace.grin,
            heat: 1 - x,
            squash: 0.06 * math.sin(math.pi * x) + _breath(t),
            leafTurn: _wiggle(t),
            extra: t > 0.6 ? BuddyExtra.hearts : BuddyExtra.none,
            extraT: _seg(t, 0.6, 1.6),
          ),
        );
      });

  // ------------------------------------------------------------------
  // PLAY
  // ------------------------------------------------------------------

  /// Two jumps with a spin of the leaf, then a little dance.
  static BuddyAct play(Offset at) => BuddyAct("play", 2.6, (t) {
    if (t < 1.3) {
      final x = t < 0.65 ? _seg(t, 0, 0.65) : _seg(t, 0.65, 1.3);
      return BuddyFrame(
        pos: at,
        pose: BuddyPose(
          face: BuddyFace.laugh,
          jump: math.sin(math.pi * x),
          squash: x < 0.1 || x > 0.92 ? 0.1 : -0.08,
          leftArm: 1.75,
          rightArm: 1.75,
          leafTurn: 2 * math.pi * _ease(x),
          extra: BuddyExtra.confetti,
          extraT: x,
        ),
      );
    }
    final a = t - 1.3;
    final fade = 1 - _seg(t, 2.3, 2.6);
    return BuddyFrame(
      pos: at,
      tilt: 0.15 * math.sin(2 * math.pi * a / 0.55) * fade,
      pose: BuddyPose(
        face: BuddyFace.laugh,
        squash: 0.05 * math.sin(4 * math.pi * a / 0.55) * fade,
        leftArm: (1.0 + 0.7 * math.sin(2 * math.pi * a / 0.55)) * fade,
        rightArm: (1.0 - 0.7 * math.sin(2 * math.pi * a / 0.55)) * fade,
        leafTurn: 0.3 * math.sin(2 * math.pi * a / 0.55) * fade,
        walking: true,
        step: a * 23,
        extra: BuddyExtra.hearts,
        extraT: _seg(a, 0, 1.3),
      ),
    );
  });

  // ------------------------------------------------------------------
  // GETTING ABOUT
  // ------------------------------------------------------------------

  /// Walks from [from] to [to], about 140 pixels a second.
  static BuddyAct walk(Offset from, Offset to, {bool Function()? stillFine}) {
    final dir = to - from;
    final seconds = (dir.distance / 140).clamp(0.45, 3.2);
    final len = dir.distance == 0 ? 1.0 : dir.distance;
    return BuddyAct("walk", seconds, stillFine: stillFine, (t) {
      final x = _ease(_seg(t, 0, seconds));
      final phase = t / 0.3 * 2 * math.pi;
      return BuddyFrame(
        pos: Offset.lerp(from, to, x)! + Offset(0, -4 * math.sin(phase).abs()),
        pose: BuddyPose(
          walking: true,
          step: phase,
          lookX: dir.dx / len * 0.9,
          lookY: dir.dy / len * 0.5,
          squash: -0.03 * math.sin(phase).abs(),
          leftArm: 0.4 * math.sin(phase),
          rightArm: -0.4 * math.sin(phase),
          leafTurn: 0.14 * math.sin(phase),
          blink: _blink(t, [seconds * 0.5]),
        ),
      );
    });
  }

  /// Jumps up from [from] and comes down behind a card at [to]: from
  /// three quarters of the way, everything below [hideBelow] is hidden.
  static BuddyAct jumpBehind(
    Offset from,
    Offset to,
    double hideBelow, {
    bool Function()? stillFine,
  }) => BuddyAct("jump", 0.55, stillFine: stillFine, (t) {
    final x = _seg(t, 0, 0.55);
    return BuddyFrame(
      pos: _arc(x, from, to, 80),
      hideBelow: x > 0.75 ? hideBelow : null,
      pose: BuddyPose(
        face: BuddyFace.grin,
        squash: x < 0.12 ? 0.1 : -0.07,
        leftArm: 1.5,
        rightArm: 1.5,
        lookY: x < 0.5 ? -0.6 : 0.3,
        leafTurn: -0.35 * math.sin(math.pi * x),
        shadow: 0.25,
      ),
    );
  });

  /// Peeking over the card: eyes left, right, then at you.
  static BuddyAct peek(
    Offset at,
    double hideBelow, {
    bool Function()? stillFine,
  }) => BuddyAct("peek", 1.9, stillFine: stillFine, (t) {
    final p = _seg(t, 0, 1.9);
    final look = p < 0.3 ? -0.9 : (p < 0.62 ? 0.9 : 0.0);
    return BuddyFrame(
      pos: at + Offset(0, -3 * math.sin(2 * math.pi * t / 0.9).abs()),
      hideBelow: hideBelow,
      pose: BuddyPose(
        face: p > 0.7 ? BuddyFace.grin : BuddyFace.smile,
        lookX: look,
        lookY: 0.2,
        blink: _blink(t, const [0.45, 1.1]),
        squash: _breath(t) + _landing(t, 0),
        leafTurn: 0.18 * math.sin(2 * math.pi * t * 1.8),
      ),
    );
  });

  /// Pops out from behind the card, to stand in front of it at [to].
  static BuddyAct popOut(
    Offset from,
    Offset to,
    double hideBelow, {
    bool Function()? stillFine,
  }) => BuddyAct("pop", 0.6, stillFine: stillFine, (t) {
    final x = _seg(t, 0, 0.6);
    return BuddyFrame(
      pos: _arc(x, from, to, 70),
      hideBelow: x < 0.45 ? hideBelow : null,
      pose: BuddyPose(
        face: BuddyFace.grin,
        squash: -0.08,
        leftArm: 1.75,
        rightArm: 1.75,
        leafTurn: 2 * math.pi * _ease(x),
        shadow: 0.25,
        extra: BuddyExtra.confetti,
        extraT: x * 0.6,
      ),
    );
  });

  /// Stands at [at], pointing, and says [say].
  static BuddyAct stand(Offset at, {String? say, bool Function()? stillFine}) =>
      BuddyAct("stand", 1.7, say: say, stillFine: stillFine, (t) {
        final talking = say != null && t > 0.1 && t < 1.0;
        return BuddyFrame(
          pos: at,
          pose: BuddyPose(
            face: talking ? BuddyFace.talk : BuddyFace.grin,
            mouthOpen: 0.5 + 0.5 * math.sin(2 * math.pi * t * 3.4),
            leftArm: 1.2 + 0.15 * math.sin(2 * math.pi * t * 2),
            lookX: -0.7,
            squash: _landing(t, 0) + _breath(t),
            leafTurn: _wiggle(t),
            extra: t < 0.5 ? BuddyExtra.confetti : BuddyExtra.none,
            extraT: 0.36 + t * 1.4,
          ),
        );
      });

  // ------------------------------------------------------------------
  // PICKED UP
  // ------------------------------------------------------------------

  /// Held up by a finger at [at]: surprised, feet kicking, swinging.
  static BuddyFrame carried(Offset at, double t, double swing) => BuddyFrame(
    pos: at,
    tilt: swing + 0.12 * math.sin(2 * math.pi * t * 2.2),
    pose: BuddyPose(
      face: BuddyFace.surprised,
      walking: true,
      step: t * 28,
      leftArm: 1.5,
      rightArm: 1.5,
      squash: -0.07,
      shadow: 0.2,
      leafTurn: 0.3 * math.sin(t * 14),
    ),
  );

  /// Put down at [at]: lands, and looks about to see where it is.
  static BuddyAct land(Offset at) => BuddyAct("land", 0.7, (t) {
    final looking = _seg(t, 0.15, 0.6);
    return BuddyFrame(
      pos: at,
      pose: BuddyPose(
        squash: _landing(t, 0) + _breath(t),
        lookX: -0.9 + 1.8 * looking,
        lookY: 0.3,
        blink: _blink(t, const [0.5]),
      ),
    );
  });

  // ------------------------------------------------------------------
  // NIGHT
  // ------------------------------------------------------------------

  /// Asleep: the z's drift up once, and end where they started.
  static BuddyAct snore(Offset at) => BuddyAct("snore", 3, (t) {
    return BuddyFrame(
      pos: at,
      pose: BuddyPose(
        face: BuddyFace.sleepy,
        leafDroop: 0.55,
        leafCurl: 1,
        squash: 0.05 + 0.025 * math.sin(2 * math.pi * t / 1.5),
        extra: BuddyExtra.zzz,
        extraT: (0.3 + t / 3) % 1.0,
      ),
    );
  });

  /// Woken up: a big yawn and a stretch, and the leaf opens.
  static BuddyAct yawn(Offset at) =>
      BuddyAct("yawn", 1.0, say: "Mmm... hi!", (t) {
        final x = _seg(t, 0, 1.0);
        return BuddyFrame(
          pos: at,
          pose: BuddyPose(
            face: x < 0.8 ? BuddyFace.yawn : BuddyFace.smile,
            leftArm: 1.75 * math.sin(math.pi * x),
            rightArm: 1.75 * math.sin(math.pi * x),
            squash: -0.06 * math.sin(math.pi * x),
            leafCurl: 1 - x,
            leafDroop: 0.55 * (1 - x),
          ),
        );
      });
}
