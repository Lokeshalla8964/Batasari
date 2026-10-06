import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/glass_theme.dart';
import 'glass_motion.dart';
import 'glass_perf.dart';

/// The ground of the whole app: three big soft lights drifting slowly
/// behind every screen.
///
/// The lights are radial gradients rather than blurred circles - they
/// look the same and cost nothing to paint. They move a few times a
/// second, not every frame: a 46 px drift over 20 seconds doesn't need
/// 60 frames a second, and cheap phones keep their battery.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> {
  Timer? _timer;
  final _clock = Stopwatch();
  final _t = ValueNotifier<double>(0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Still on the web, as under reduced motion: every moving frame
    // re-renders the whole page there.
    if (GlassMotion.reduced(context) || GlassPerf.lite) {
      _timer?.cancel();
      _timer = null;
      _clock.stop();
    } else if (_timer == null) {
      _clock.start();
      _timer = Timer.periodic(
        const Duration(milliseconds: 66),
        (_) => _t.value = _clock.elapsedMilliseconds / 1000,
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: ValueListenableBuilder<double>(
            valueListenable: _t,
            builder: (context, t, _) => CustomPaint(
              painter: _AuroraPainter(
                t: t,
                ground: g.ground,
                a: g.auroraA,
                b: g.auroraB,
                c: g.auroraC,
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.t,
    required this.ground,
    required this.a,
    required this.b,
    required this.c,
  });

  final double t;
  final Color ground;
  final Color a;
  final Color b;
  final Color c;

  /// 0 to 1 and back, eased in and out, over [period] seconds.
  static double _wave(double t, double period) =>
      (1 - math.cos(2 * math.pi * t / period)) / 2;

  void _light(
    Canvas canvas,
    Offset centre,
    double diameter,
    Color colour,
    double phase,
    Offset drift,
  ) {
    final scale = 0.92 + 0.26 * phase;
    final radius = diameter / 2 * scale;
    final at = centre + drift * phase;

    // A solid circle blurred by ~64 px fades over about 2 x 64 px; the
    // gradient's stops give the same soft edge without a blur.
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          colour,
          colour.withValues(alpha: colour.a * 0.55),
          colour.withValues(alpha: 0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: at, radius: radius + 64));

    canvas.drawCircle(at, radius + 64, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);

    _light(
      canvas,
      Offset(size.width * 0.12, size.height * 0.08),
      360,
      a,
      _wave(t, 20),
      const Offset(46, 30),
    );
    _light(
      canvas,
      Offset(size.width * 0.95, size.height * 0.46),
      300,
      b,
      _wave(t + 6, 24),
      const Offset(-40, 36),
    );
    _light(
      canvas,
      Offset(size.width * 0.05, size.height * 0.92),
      380,
      c,
      _wave(t + 11, 28),
      const Offset(38, -42),
    );
  }

  @override
  bool shouldRepaint(_AuroraPainter old) =>
      old.t != t ||
      old.ground != ground ||
      old.a != a ||
      old.b != b ||
      old.c != c;
}
