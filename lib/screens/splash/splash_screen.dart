import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../widgets/glass/glass.dart';
import 'dart:async';
import 'dart:math' as math;
import '../../routing/app_routes.dart';
import '../../services/auth_service.dart';
import '../home/home_screen.dart';
import '../onboarding/onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    // A website doesn't hold visitors on a splash screen.
    Timer(Duration(milliseconds: kIsWeb ? 150 : 2000), () {
      if (!mounted) {
        return;
      }

      // Supabase restores a stored session during initialize(), so by
      // now this is the real answer.
      final signedIn = AuthService.isSignedIn;

      // On the web there are no intro slides: a visitor lands on Home
      // like on any website, and signs in when they want to do
      // something. The Android and iOS apps keep the introduction.
      final home = signedIn || kIsWeb;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          settings: RouteSettings(
            name: home ? AppRoutes.home : AppRoutes.welcome,
          ),
          builder: (_) => home ? const HomeScreen() : const OnboardingScreen(),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: _SplashArt()));
  }
}

/// The opening: the road from the mark draws itself with its arrowhead
/// at the tip and a small gold dot travelling along it, then the mark
/// scales in (white in dark mode, navy in light), then "Batasari", then
/// the line under it.
///
/// The brief's timeline is about 3 s; it is fitted into the 2 s the
/// splash has always stayed up for, which this screen still decides.
class _SplashArt extends StatefulWidget {
  const _SplashArt();

  @override
  State<_SplashArt> createState() => _SplashArtState();
}

class _SplashArtState extends State<_SplashArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;

    if (GlassMotion.reduced(context)) {
      // Everything at once, with a short fade.
      _c.duration = GlassMotion.reducedFade;
    }
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Part of the timeline, eased.
  double _part(double from, double to, [Curve curve = Curves.easeInOut]) {
    if (GlassMotion.reduced(context)) return _c.value;
    return curve.transform(((_c.value - from) / (to - from)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final ink = g.isDark ? Colors.white : g.brand;

    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        // Road 0 - 0.62, the dot 0.12 - 0.68, the mark 0.55 - 0.78,
        // "Batasari" 0.68 - 0.86, the line under it 0.8 - 1.
        final road = _part(0, 0.62);
        final dot = _part(0.12, 0.68, Curves.easeInOutCubic);
        final mark = _part(0.55, 0.78, GlassMotion.spring);
        final markFade = _part(0.55, 0.7, Curves.easeOut);
        final name = _part(0.68, 0.86, GlassMotion.rise);
        final line = _part(0.8, 1, GlassMotion.rise);

        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 110,
              height: 127,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // The road fades as the mark it belongs to arrives.
                  Opacity(
                    opacity: 1 - markFade,
                    child: CustomPaint(
                      painter: _RoadPainter(
                        progress: road,
                        dot: dot,
                        road: ink,
                        dotColour: g.gold,
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: markFade,
                    child: Transform.scale(
                      scale: 0.6 + 0.4 * mark,
                      child: Image(
                        image: AssetImage(
                          g.isDark
                              ? "assets/brand/logo_white.png"
                              : "assets/brand/logo_trimmed.png",
                        ),
                        width: 110,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Opacity(
              opacity: name,
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - name)),
                child: Text(
                  "Batasari",
                  style: GlassTheme.heading(
                    34,
                    weight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Opacity(
              opacity: line,
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - line)),
                child: Text(
                  "Travel Together. Travel Better.",
                  style: TextStyle(color: g.ink2, fontSize: 18),
                ),
              ),
            ),
            const SizedBox(height: 40),
            CircularProgressIndicator(color: ink),
          ],
        );
      },
    );
  }
}

/// The white road through the mark, as a line: up from the bottom,
/// round the bend, out to the arrow on the right.
class _RoadPainter extends CustomPainter {
  _RoadPainter({
    required this.progress,
    required this.dot,
    required this.road,
    required this.dotColour,
  });

  final double progress;
  final double dot;
  final Color road;
  final Color dotColour;

  static Path _path(Size s) {
    Offset p(double x, double y) => Offset(x * s.width, y * s.height);

    final a = p(0.59, 1.0);
    final path = Path()..moveTo(a.dx, a.dy);
    void curve(List<double> v) {
      final c1 = p(v[0], v[1]);
      final c2 = p(v[2], v[3]);
      final e = p(v[4], v[5]);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
    }

    curve([0.60, 0.92, 0.64, 0.85, 0.62, 0.80]);
    curve([0.60, 0.72, 0.50, 0.69, 0.36, 0.69]);
    curve([0.28, 0.69, 0.23, 0.64, 0.24, 0.585]);
    curve([0.25, 0.52, 0.30, 0.475, 0.37, 0.475]);
    curve([0.47, 0.475, 0.56, 0.45, 0.58, 0.40]);
    curve([0.61, 0.35, 0.62, 0.29, 0.64, 0.24]);
    curve([0.65, 0.18, 0.68, 0.15, 0.72, 0.145]);
    final end = p(0.90, 0.137);
    path.lineTo(end.dx, end.dy);
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final metric = _path(size).computeMetrics().first;
    final length = metric.length * progress;
    final width = size.width * 0.075;

    canvas.drawPath(
      metric.extractPath(0, length),
      Paint()
        ..color = road
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // The arrowhead rides the tip.
    final tip = metric.getTangentForOffset(length);
    if (tip != null) {
      final arm = width * 2.1;
      final back = tip.vector * -1;
      Offset turn(double a) => Offset(
        back.dx * _cos(a) - back.dy * _sin(a),
        back.dx * _sin(a) + back.dy * _cos(a),
      );
      canvas.drawPath(
        Path()
          ..moveTo(
            tip.position.dx + turn(0.75).dx * arm,
            tip.position.dy + turn(0.75).dy * arm,
          )
          ..lineTo(tip.position.dx, tip.position.dy)
          ..lineTo(
            tip.position.dx + turn(-0.75).dx * arm,
            tip.position.dy + turn(-0.75).dy * arm,
          ),
        Paint()
          ..color = road
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * 0.8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // A small dot travelling along the road behind it.
    if (dot > 0 && dot < 1) {
      final at = metric.getTangentForOffset(
        (metric.length * dot).clamp(0, length),
      );
      if (at != null) {
        canvas.drawCircle(
          at.position,
          width * 0.62,
          Paint()..color = dotColour,
        );
      }
    }
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(_RoadPainter old) =>
      old.progress != progress ||
      old.dot != dot ||
      old.road != road ||
      old.dotColour != dotColour;
}
