import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The buddy's name: one place, so a new name is one change.
const String kBuddyName = "Laddu";

/// The buddy's face at this moment.
enum BuddyFace {
  /// A small, easy smile - the resting face.
  smile,

  /// A happy open mouth.
  grin,

  /// Talking: the mouth opens and closes with [BuddyPose.mouthOpen].
  talk,

  /// A poke or a tickle: eyes squeezed shut, mouth open.
  giggle,

  /// A big laugh.
  laugh,

  /// Poked too many times: brows down, cheeks puffed, a wobbly mouth.
  angry,

  /// Brows up, a small frown and a tear.
  sad,

  /// Eyes closed, asleep.
  sleepy,

  /// A big yawn.
  yawn,

  /// Big round eyes and a small "o" - picked up, or surprised.
  surprised,
}

/// Little things drawn around the buddy.
enum BuddyExtra { none, zzz, steam, confetti, hearts }

/// Everything about how the buddy looks at one moment. The painter draws
/// it; animations only change these numbers.
@immutable
class BuddyPose {
  const BuddyPose({
    this.face = BuddyFace.smile,
    this.blink = 0,
    this.squash = 0,
    this.lookX = 0,
    this.lookY = 0,
    this.leafTurn = 0,
    this.leafDroop = 0,
    this.leafCurl = 0,
    this.leftArm = 0,
    this.rightArm = 0,
    this.mouthOpen = 0,
    this.heat = 0,
    this.step = 0,
    this.walking = false,
    this.jump = 0,
    this.shadow = 1,
    this.extra = BuddyExtra.none,
    this.extraT = 0,
  });

  final BuddyFace face;

  /// 0 eyes open, 1 shut.
  final double blink;

  /// Squash and stretch about the feet: + wider and flatter, - taller.
  final double squash;

  /// Where the eyes look, -1 to 1 (left/up to right/down).
  final double lookX;
  final double lookY;

  /// Extra turn of the leaf, in radians - a full turn is a spin.
  final double leafTurn;

  /// 0 the leaf stands up, 1 it hangs down (sad).
  final double leafDroop;

  /// 0 open, 1 folded small (sleepy).
  final double leafCurl;

  /// How far each arm is raised, in radians from resting.
  final double leftArm;
  final double rightArm;

  /// 0 shut to 1 wide, while talking.
  final double mouthOpen;

  /// 0 calm to 1 angry: redder, puffier cheeks.
  final double heat;

  /// Walking: the feet take turns lifting as this goes round (radians).
  final double step;
  final bool walking;

  /// 0 on the ground to 1 at the top of a jump.
  final double jump;

  /// How dark its shadow is, 0 to 1: faint while it's carried or flying.
  final double shadow;

  final BuddyExtra extra;

  /// 0 to 1: how far along the extra is.
  final double extraT;
}

/// Draws the buddy (Lokesh's design doc, 5 Dec 2026): a soft, round
/// bun-shaped blob with big shiny eyes, a tiny smile, blush-pink cheeks,
/// two stubby feet, tiny arms, and one green leaf on its head that shows
/// its mood - up when happy, hanging when sad, spinning when excited,
/// folded when sleepy. Thick soft outlines, nothing sharp.
///
/// Drawn in a square; the bottom eighth is the ground and its shadow, the
/// top third room for the leaf and for jumps.
class BuddyPainter extends CustomPainter {
  BuddyPainter(this.pose);

  final BuddyPose pose;

  // The doc's colours.
  static const Color cream = Color(0xFFFFF1DC);
  static const Color blush = Color(0xFFFFB3C1);
  static const Color leafGreen = Color(0xFF7ED48B);
  static const Color ink = Color(0xFF3B2A2A);

  // Shades of them, for roundness.
  static const Color _creamTop = Color(0xFFFFF9EF);
  static const Color _creamShade = Color(0xFFF6DDBE);
  static const Color _angry = Color(0xFFFF6B7D);
  static const Color _vein = Color(0xFF4FAF63);
  static const Color _stem = Color(0xFF4E9A5C);
  static const Color _mouth = Color(0xFF6B2E35);
  static const Color _tongue = Color(0xFFFF8FA3);
  static const Color _tear = Color(0xFF8FD0FF);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final dx = (size.width - s) / 2;
    final dy = size.height - s;
    canvas.save();
    canvas.translate(dx, dy);

    Offset u(double x, double y) => Offset(x * s, y * s);
    final line = s * 0.028;

    // The shadow stays on the ground and shrinks as the buddy jumps.
    final shrink = 1 - pose.jump.clamp(0.0, 1.0) * 0.45;
    canvas.drawOval(
      Rect.fromCenter(
        center: u(0.5, 0.93),
        width: s * 0.62 * shrink,
        height: s * 0.07 * shrink,
      ),
      Paint()
        ..color = Color.fromARGB(
          (0x24 * pose.shadow.clamp(0.0, 1.0)).round(),
          0,
          0,
          0,
        ),
    );

    canvas.save();
    canvas.translate(0, -pose.jump * s * 0.16);
    final ground = u(0.5, 0.905);
    canvas.translate(ground.dx, ground.dy);
    canvas.scale(1 + pose.squash, 1 - pose.squash);
    canvas.translate(-ground.dx, -ground.dy);

    _arms(canvas, s, line);
    _feet(canvas, s, line);
    _body(canvas, s, line);
    _face(canvas, s, line);
    _leaf(canvas, s, line);

    canvas.restore();

    canvas.save();
    canvas.translate(0, -pose.jump * s * 0.16);
    _extras(canvas, s, line);
    canvas.restore();

    canvas.restore();
  }

  // ------------------------------------------------------------------
  // BODY
  // ------------------------------------------------------------------

  static Path _bun(double s) {
    Offset u(double x, double y) => Offset(x * s, y * s);
    final p = Path()..moveTo(u(0.5, 0.90).dx, u(0.5, 0.90).dy);
    void cubic(Offset a, Offset b, Offset c) =>
        p.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
    cubic(u(0.79, 0.90), u(0.86, 0.84), u(0.86, 0.71));
    cubic(u(0.86, 0.50), u(0.70, 0.395), u(0.5, 0.395));
    cubic(u(0.30, 0.395), u(0.14, 0.50), u(0.14, 0.71));
    cubic(u(0.14, 0.84), u(0.21, 0.90), u(0.5, 0.90));
    return p..close();
  }

  void _body(Canvas canvas, double s, double line) {
    final bun = _bun(s);
    final box = bun.getBounds();

    canvas.drawPath(
      bun,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_creamTop, cream, _creamShade],
          stops: [0, 0.5, 1],
        ).createShader(box),
    );

    // A soft shine on the top left, so it looks round.
    canvas.save();
    canvas.translate(s * 0.35, s * 0.49);
    canvas.rotate(-0.45);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: s * 0.16, height: s * 0.065),
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
    canvas.restore();

    canvas.drawPath(
      bun,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line
        ..strokeJoin = StrokeJoin.round
        ..color = ink,
    );
  }

  void _feet(Canvas canvas, double s, double line) {
    for (final (x, phase) in [(0.37, 0.0), (0.63, math.pi)]) {
      final lift = pose.walking
          ? math.max(0.0, math.sin(pose.step + phase)) * s * 0.035
          : 0.0;
      final foot = Rect.fromCenter(
        center: Offset(x * s, 0.905 * s - lift),
        width: s * 0.15,
        height: s * 0.085,
      );
      canvas.drawOval(foot, Paint()..color = _creamShade);
      canvas.drawOval(
        foot,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = line * 0.9
          ..color = ink,
      );
    }
  }

  /// The most an arm turns up from hanging: past this it runs along the
  /// body's side, hidden, and looks like an ear.
  static const double maxRaise = 1.8;

  void _arms(Canvas canvas, double s, double line) {
    // Behind the body, so only a tiny paw shows. Hanging down by the
    // sides at rest; raised, they turn outward ("yay"), never straight up.
    for (final (anchor, rest, raise) in [
      (
        Offset(0.17 * s, 0.74 * s),
        math.pi - 0.95,
        -pose.leftArm.clamp(-0.6, maxRaise),
      ),
      (Offset(0.83 * s, 0.74 * s), 0.95, pose.rightArm.clamp(-0.6, maxRaise)),
    ]) {
      final angle = rest - raise;
      final tip = anchor + Offset(math.cos(angle), math.sin(angle)) * s * 0.085;
      canvas.drawLine(
        anchor,
        tip,
        Paint()
          ..color = ink
          ..strokeWidth = s * 0.08 + line * 1.8
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        anchor,
        tip,
        Paint()
          ..color = cream
          ..strokeWidth = s * 0.08
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  // ------------------------------------------------------------------
  // FACE
  // ------------------------------------------------------------------

  void _face(Canvas canvas, double s, double line) {
    final face = pose.face;
    final look = Offset(pose.lookX * s * 0.02, pose.lookY * s * 0.015);

    // Cheeks: pink, redder and puffier when angry.
    final puff = 1 + pose.heat * 0.35;
    final cheek = Paint()
      ..color = Color.lerp(blush, _angry, pose.heat)!.withValues(alpha: 0.9)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.006);
    for (final x in [0.285, 0.715]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x * s, 0.722 * s),
          width: s * 0.11 * puff,
          height: s * 0.065 * puff,
        ),
        cheek,
      );
    }

    final eyes = [Offset(0.395 * s, 0.64 * s), Offset(0.605 * s, 0.64 * s)];
    final big = face == BuddyFace.surprised ? 1.15 : 1.0;
    final rx = s * 0.048 * big;
    final ry = s * 0.062 * big;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line * 0.85
      ..strokeCap = StrokeCap.round
      ..color = ink;

    for (final c in eyes) {
      switch (face) {
        // Happy eyes, squeezed shut: ^ ^
        case BuddyFace.giggle || BuddyFace.laugh || BuddyFace.yawn:
          canvas.drawPath(
            Path()
              ..moveTo(c.dx - rx, c.dy + ry * 0.2)
              ..quadraticBezierTo(
                c.dx,
                c.dy - ry * 0.9,
                c.dx + rx,
                c.dy + ry * 0.2,
              ),
            stroke,
          );
        // Asleep: soft downward curves.
        case BuddyFace.sleepy:
          canvas.drawPath(
            Path()
              ..moveTo(c.dx - rx, c.dy)
              ..quadraticBezierTo(c.dx, c.dy + ry * 0.75, c.dx + rx, c.dy),
            stroke,
          );
        default:
          _openEye(canvas, c + look, rx, ry, s);
      }
    }

    // Brows: only when the feeling needs them.
    final brow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line * 0.8
      ..strokeCap = StrokeCap.round
      ..color = ink;
    if (face == BuddyFace.angry) {
      canvas.drawLine(
        Offset(0.345 * s, 0.548 * s),
        Offset(0.44 * s, 0.578 * s),
        brow,
      );
      canvas.drawLine(
        Offset(0.655 * s, 0.548 * s),
        Offset(0.56 * s, 0.578 * s),
        brow,
      );
    } else if (face == BuddyFace.sad) {
      canvas.drawLine(
        Offset(0.35 * s, 0.578 * s),
        Offset(0.44 * s, 0.552 * s),
        brow,
      );
      canvas.drawLine(
        Offset(0.65 * s, 0.578 * s),
        Offset(0.56 * s, 0.552 * s),
        brow,
      );
    } else if (face == BuddyFace.surprised) {
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(0.395 * s, 0.545 * s),
          width: s * 0.09,
          height: s * 0.04,
        ),
        math.pi * 1.15,
        math.pi * 0.7,
        false,
        brow,
      );
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(0.605 * s, 0.545 * s),
          width: s * 0.09,
          height: s * 0.04,
        ),
        math.pi * 1.15,
        math.pi * 0.7,
        false,
        brow,
      );
    }

    _mouthFor(canvas, s, line);

    // The cartoon anger mark on the head.
    if (face == BuddyFace.angry && pose.heat > 0.3) {
      final c = Offset(0.73 * s, 0.47 * s);
      final r = s * 0.04 * (0.7 + pose.heat * 0.3);
      final mark = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 0.7
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFE5484D);
      for (var k = 0; k < 4; k++) {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(k * math.pi / 2);
        canvas.drawPath(
          Path()
            ..moveTo(r * 0.28, -r)
            ..quadraticBezierTo(r * 0.28, -r * 0.28, r, -r * 0.28),
          mark,
        );
        canvas.restore();
      }
    }

    // A tear when sad.
    if (face == BuddyFace.sad) {
      final t = Offset(0.66 * s, 0.70 * s);
      canvas.drawPath(
        Path()
          ..moveTo(t.dx, t.dy - s * 0.035)
          ..quadraticBezierTo(
            t.dx + s * 0.028,
            t.dy + s * 0.005,
            t.dx,
            t.dy + s * 0.018,
          )
          ..quadraticBezierTo(
            t.dx - s * 0.028,
            t.dy + s * 0.005,
            t.dx,
            t.dy - s * 0.035,
          ),
        Paint()..color = _tear,
      );
    }
  }

  void _openEye(Canvas canvas, Offset c, double rx, double ry, double s) {
    final h = ry * (1 - pose.blink.clamp(0.0, 1.0) * 0.92);
    canvas.drawOval(
      Rect.fromCenter(center: c, width: rx * 2, height: h * 2),
      Paint()..color = ink,
    );
    if (pose.blink < 0.55) {
      final white = Paint()..color = Colors.white;
      canvas.drawCircle(c + Offset(rx * 0.32, -h * 0.4), rx * 0.4, white);
      canvas.drawCircle(c + Offset(-rx * 0.38, h * 0.42), rx * 0.17, white);
    }
  }

  void _mouthFor(Canvas canvas, double s, double line) {
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line * 0.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = BuddyPainter.ink;
    final inside = Paint()..color = _mouth;
    Offset u(double x, double y) => Offset(x * s, y * s);

    // An open mouth: a rounded "D", with a pink tongue.
    void open(double width, double depth) {
      final top = 0.712;
      final p = Path()
        ..moveTo(u(0.5 - width / 2, top).dx, u(0.5 - width / 2, top).dy)
        ..lineTo(u(0.5 + width / 2, top).dx, u(0.5 + width / 2, top).dy)
        ..cubicTo(
          u(0.5 + width / 2, top + depth * 0.9).dx,
          u(0.5 + width / 2, top + depth * 0.9).dy,
          u(0.5 - width / 2, top + depth * 0.9).dx,
          u(0.5 - width / 2, top + depth * 0.9).dy,
          u(0.5 - width / 2, top).dx,
          u(0.5 - width / 2, top).dy,
        )
        ..close();
      canvas.save();
      canvas.drawPath(p, inside);
      canvas.clipPath(p);
      canvas.drawOval(
        Rect.fromCenter(
          center: u(0.5, top + depth * 0.72),
          width: s * width * 0.62,
          height: s * depth * 0.55,
        ),
        Paint()..color = _tongue,
      );
      canvas.restore();
      canvas.drawPath(p, ink);
    }

    // An open oval: talking, yawning, surprised.
    void oval(double w, double h) {
      final r = Rect.fromCenter(
        center: u(0.5, 0.728),
        width: s * w,
        height: s * h,
      );
      canvas.drawOval(r, inside);
      if (h > 0.03) {
        canvas.save();
        canvas.clipPath(Path()..addOval(r));
        canvas.drawOval(
          Rect.fromCenter(
            center: u(0.5, 0.728 + h * 0.32),
            width: s * w * 0.7,
            height: s * h * 0.5,
          ),
          Paint()..color = _tongue,
        );
        canvas.restore();
      }
      canvas.drawOval(r, ink);
    }

    switch (pose.face) {
      case BuddyFace.smile || BuddyFace.sleepy:
        canvas.drawPath(
          Path()
            ..moveTo(u(0.465, 0.712).dx, u(0.465, 0.712).dy)
            ..quadraticBezierTo(
              u(0.5, 0.75).dx,
              u(0.5, 0.75).dy,
              u(0.535, 0.712).dx,
              u(0.535, 0.712).dy,
            ),
          ink,
        );
      case BuddyFace.grin || BuddyFace.giggle:
        open(0.085, 0.06);
      case BuddyFace.laugh:
        open(0.12, 0.085);
      case BuddyFace.talk:
        oval(0.06, 0.012 + 0.045 * pose.mouthOpen.clamp(0.0, 1.0));
      case BuddyFace.yawn:
        oval(0.075, 0.085);
      case BuddyFace.surprised:
        oval(0.04, 0.045);
      case BuddyFace.sad:
        canvas.drawPath(
          Path()
            ..moveTo(u(0.47, 0.738).dx, u(0.47, 0.738).dy)
            ..quadraticBezierTo(
              u(0.5, 0.712).dx,
              u(0.5, 0.712).dy,
              u(0.53, 0.738).dx,
              u(0.53, 0.738).dy,
            ),
          ink,
        );
      case BuddyFace.angry:
        // A cross, wobbly little mouth.
        final p = Path()..moveTo(u(0.462, 0.73).dx, u(0.462, 0.73).dy);
        const xs = [0.477, 0.492, 0.508, 0.523, 0.538];
        for (var i = 0; i < xs.length; i++) {
          final y = i.isEven ? 0.716 : 0.732;
          p.lineTo(u(xs[i], y).dx, u(xs[i], y).dy);
        }
        canvas.drawPath(p, ink);
    }
  }

  // ------------------------------------------------------------------
  // LEAF - the mood meter
  // ------------------------------------------------------------------

  void _leaf(Canvas canvas, double s, double line) {
    final base = Offset(0.5 * s, 0.405 * s);
    // Up and to the right when happy; flopped over the top of the head,
    // to the right, when sad - never down across the face.
    final angle = -1.1 + pose.leafDroop.clamp(0.0, 1.0) * 1.22 + pose.leafTurn;
    final curl = pose.leafCurl.clamp(0.0, 1.0);
    final stem = s * 0.055;
    final length = s * 0.2 * (1 - curl * 0.38);
    final width = s * 0.085 * (1 - curl * 0.2);

    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);

    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(stem * 0.5, -stem * 0.25, stem, 0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 0.75
        ..strokeCap = StrokeCap.round
        ..color = _stem,
    );

    final leaf = Path()
      ..moveTo(stem, 0)
      ..quadraticBezierTo(stem + length * 0.45, -width * 1.15, stem + length, 0)
      ..quadraticBezierTo(stem + length * 0.55, width * 1.05, stem, 0)
      ..close();
    canvas.drawPath(leaf, Paint()..color = leafGreen);
    canvas.drawPath(
      Path()
        ..moveTo(stem + length * 0.08, 0)
        ..quadraticBezierTo(
          stem + length * 0.5,
          -width * 0.12,
          stem + length * 0.84,
          0,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 0.45
        ..strokeCap = StrokeCap.round
        ..color = _vein,
    );
    canvas.drawPath(
      leaf,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = line * 0.75
        ..strokeJoin = StrokeJoin.round
        ..color = ink,
    );
    canvas.restore();
  }

  // ------------------------------------------------------------------
  // EXTRAS
  // ------------------------------------------------------------------

  void _extras(Canvas canvas, double s, double line) {
    final t = pose.extraT.clamp(0.0, 1.0);

    switch (pose.extra) {
      case BuddyExtra.none:
        return;

      case BuddyExtra.zzz:
        for (var i = 0; i < 3; i++) {
          final p = (t + i / 3) % 1.0;
          final size = s * (0.07 + 0.05 * p);
          final at = Offset(s * (0.70 + 0.16 * p), s * (0.34 - 0.30 * p));
          // A soft white edge first, so the z's show on light and dark.
          for (final fill in [false, true]) {
            final tp = TextPainter(
              text: TextSpan(
                text: "z",
                style: TextStyle(
                  fontFamily: "General Sans",
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  foreground: fill
                      ? (Paint()
                          ..color = const Color(
                            0xFF6E83B7,
                          ).withValues(alpha: 1 - p))
                      : (Paint()
                          ..style = PaintingStyle.stroke
                          ..strokeWidth = size * 0.22
                          ..strokeJoin = StrokeJoin.round
                          ..color = Colors.white.withValues(
                            alpha: (1 - p) * 0.9,
                          )),
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout();
            tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
          }
        }

      case BuddyExtra.steam:
        for (final (x, side) in [(0.2, -1.0), (0.8, 1.0)]) {
          for (var i = 0; i < 2; i++) {
            final p = (t + i * 0.5) % 1.0;
            final c = Offset(s * (x + side * 0.06 * p), s * (0.40 - 0.22 * p));
            final r = s * (0.03 + 0.03 * p);
            // One soft cloud: three circles joined, outlined only outside.
            var cloud = Path();
            for (final o in [
              Offset(-r * 0.6, 0),
              Offset(r * 0.6, 0),
              Offset(0, -r * 0.5),
            ]) {
              cloud = Path.combine(
                PathOperation.union,
                cloud,
                Path()
                  ..addOval(Rect.fromCircle(center: c + o, radius: r * 0.75)),
              );
            }
            canvas.drawPath(
              cloud,
              Paint()..color = Colors.white.withValues(alpha: 1 - p),
            );
            canvas.drawPath(
              cloud,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = line * 0.5
                ..color = const Color(0xFFB9B2AA).withValues(alpha: 1 - p),
            );
          }
        }

      case BuddyExtra.confetti:
        const colours = [
          Color(0xFFFF6B6B),
          Color(0xFFFFC93C),
          Color(0xFF6BCB77),
          Color(0xFF4D96FF),
          Color(0xFFC77DFF),
        ];
        final rnd = math.Random(7);
        for (var i = 0; i < 16; i++) {
          final a = -math.pi * (0.1 + 0.8 * rnd.nextDouble());
          final speed = 0.35 + 0.35 * rnd.nextDouble();
          final c = Offset(
            s * (0.5 + math.cos(a) * speed * t),
            s * (0.45 + math.sin(a) * speed * t + 0.5 * t * t),
          );
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(t * 8 + i);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: s * 0.035,
                height: s * 0.018,
              ),
              Radius.circular(s * 0.004),
            ),
            Paint()
              ..color = colours[i % colours.length].withValues(
                alpha: 1 - t * 0.85,
              ),
          );
          canvas.restore();
        }

      case BuddyExtra.hearts:
        for (var i = 0; i < 3; i++) {
          final p = (t + i / 3) % 1.0;
          final c = Offset(s * (0.32 + 0.18 * i), s * (0.36 - 0.25 * p));
          _heart(
            canvas,
            c,
            s * 0.05 * (0.7 + 0.5 * p),
            const Color(0xFFFF7A93).withValues(alpha: 1 - p),
          );
        }
    }
  }

  static void _heart(Canvas canvas, Offset c, double r, Color colour) {
    final p = Path()
      ..moveTo(c.dx, c.dy + r * 0.9)
      ..cubicTo(
        c.dx - r * 1.4,
        c.dy,
        c.dx - r * 0.8,
        c.dy - r,
        c.dx,
        c.dy - r * 0.35,
      )
      ..cubicTo(
        c.dx + r * 0.8,
        c.dy - r,
        c.dx + r * 1.4,
        c.dy,
        c.dx,
        c.dy + r * 0.9,
      )
      ..close();
    canvas.drawPath(p, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(BuddyPainter old) => old.pose != pose;
}

/// The buddy at one pose, in a square box.
class BuddyView extends StatelessWidget {
  const BuddyView({super.key, required this.pose, this.size = 96});

  final BuddyPose pose;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: BuddyPainter(pose)),
    );
  }
}
