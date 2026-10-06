import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'glass_motion.dart';
import 'glass_perf.dart';

/// About 28 gold and orange petals falling for two to three and a half
/// seconds - played when a join request is sent. It sits in the
/// overlay, so it never moves or covers anything a finger can reach.
class PetalBurst {
  PetalBurst._();

  static void show(BuildContext context) {
    if (GlassMotion.reduced(context)) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) =>
          IgnorePointer(child: _Petals(onDone: () => entry.remove())),
    );
    overlay.insert(entry);
  }
}

class _Petals extends StatefulWidget {
  const _Petals({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_Petals> createState() => _PetalsState();
}

class _Petal {
  _Petal(math.Random r)
    : x = r.nextDouble(),
      drift = (r.nextDouble() - 0.5) * 0.25,
      size = 7 + r.nextDouble() * 7,
      spin = (r.nextDouble() - 0.5) * 10,
      start = r.nextDouble() * 0.25,
      fall = 2.0 + r.nextDouble() * 1.5,
      gold = r.nextBool();

  final double x;
  final double drift;
  final double size;
  final double spin;
  final double start;

  /// Seconds to reach the bottom.
  final double fall;
  final bool gold;
}

class _PetalsState extends State<_Petals> with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 3500);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _total,
  )..forward().whenComplete(widget.onDone);

  final _petals = List.generate(28, (_) => _Petal(math.Random()));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;

    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => CustomPaint(
        size: MediaQuery.sizeOf(context),
        painter: _PetalPainter(
          seconds: _c.value * _total.inMilliseconds / 1000,
          petals: _petals,
          gold: g.gold,
          orange: g.gold2,
        ),
      ),
    );
  }
}

class _PetalPainter extends CustomPainter {
  _PetalPainter({
    required this.seconds,
    required this.petals,
    required this.gold,
    required this.orange,
  });

  final double seconds;
  final List<_Petal> petals;
  final Color gold;
  final Color orange;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in petals) {
      final t = ((seconds - p.start) / p.fall);
      if (t <= 0 || t >= 1) continue;

      final y = -20 + (size.height + 40) * t;
      final x =
          size.width * (p.x + p.drift * t) +
          math.sin(t * math.pi * 3 + p.x * 10) * 14;
      final fade = t > 0.8 ? (1 - t) / 0.2 : 1.0;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * t);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * 0.6,
        ),
        Paint()..color = (p.gold ? gold : orange).withValues(alpha: 0.9 * fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PetalPainter old) => old.seconds != seconds;
}

/// A new chat message popping in: from 0.6 to full size in 400 ms.
class PopIn extends StatefulWidget {
  const PopIn({
    super.key,
    required this.child,
    this.play = true,
    this.alignment = Alignment.center,
  });

  final Widget child;

  /// False shows the child at once - messages that were already there
  /// when the chat opened don't pop.
  final bool play;
  final Alignment alignment;

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;

    final reduced = GlassMotion.reduced(context);
    _c = AnimationController(
      vsync: this,
      duration: reduced ? GlassMotion.reducedFade : GlassMotion.popIn,
      value: widget.play ? 0 : 1,
    );
    if (widget.play) _c!.forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c!;
    final reduced = GlassMotion.reduced(context);

    return AnimatedBuilder(
      animation: c,
      builder: (context, child) {
        if (reduced) return Opacity(opacity: c.value, child: child);

        final t = GlassMotion.spring.transform(c.value);
        return Opacity(
          opacity: c.value.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.6 + 0.4 * t,
            alignment: widget.alignment,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// A photo zooming slowly in and out - 1.06 to 1.2 over 16 seconds.
class SlowZoom extends StatefulWidget {
  const SlowZoom({super.key, required this.child});

  final Widget child;

  @override
  State<SlowZoom> createState() => _SlowZoomState();
}

class _SlowZoomState extends State<SlowZoom>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Still on the web: a drifting photo re-renders the page every frame.
    if (GlassMotion.reduced(context) || GlassPerf.lite) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.scale(
        scale: 1.06 + 0.14 * Curves.easeInOut.transform(_c.value),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// A soft glow breathing around what it wraps - the profile ring.
class GlowPulse extends StatefulWidget {
  const GlowPulse({
    super.key,
    required this.child,
    required this.color,
    this.shape = BoxShape.circle,
  });

  final Widget child;
  final Color color;
  final BoxShape shape;

  @override
  State<GlowPulse> createState() => _GlowPulseState();
}

class _GlowPulseState extends State<GlowPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GlassMotion.reduced(context) || GlassPerf.lite) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            shape: widget.shape,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.22 + 0.22 * t),
                blurRadius: 14 + 14 * t,
                spreadRadius: 1 + 2 * t,
                blurStyle: BlurStyle.outer,
              ),
            ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}
