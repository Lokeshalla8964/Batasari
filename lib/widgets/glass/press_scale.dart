import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'glass_motion.dart';

/// Shrinks what it wraps to 0.95 while pressed and springs it back.
///
/// It only listens to the finger - it never takes part in deciding
/// what was tapped - so the wrapped widget's own onTap, and any scroll
/// the finger turns into, work exactly as before. Moving the finger
/// more than a few pixels lets go, so a card doesn't stay small while
/// the list scrolls.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = 0.95,
    this.haptic = true,
  });

  final Widget child;
  final bool enabled;
  final double scale;

  /// A light tap of the vibration motor when a press ends as a tap.
  final bool haptic;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    value: 1,
  );

  // The scale animates from _from to _to along _curve as _c runs 0 -> 1.
  // Driving the curve here, not in the controller, keeps the spring's
  // overshoot (a controller would clamp it away).
  double _from = 1;
  double _to = 1;
  Curve _curve = Curves.linear;

  Offset? _down;
  bool _pressed = false;

  double get _scale => _from + (_to - _from) * _curve.transform(_c.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _animate(double to, Duration duration, Curve curve) {
    _from = _scale;
    _to = to;
    _curve = curve;
    _c.duration = duration;
    _c.forward(from: 0);
  }

  void _press(PointerDownEvent e) {
    if (!widget.enabled || GlassMotion.reduced(context)) return;
    _down = e.position;
    _pressed = true;
    _animate(widget.scale, const Duration(milliseconds: 110), Curves.easeOut);
  }

  void _release({bool tapped = false}) {
    if (!_pressed) return;
    _pressed = false;
    _down = null;
    if (tapped && widget.haptic) HapticFeedback.lightImpact();
    _animate(1, GlassMotion.press, GlassMotion.spring);
  }

  void _move(PointerMoveEvent e) {
    final d = _down;
    if (d != null && (e.position - d).distance > 8) _release();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _press,
      onPointerMove: _move,
      onPointerUp: (_) => _release(tapped: true),
      onPointerCancel: (_) => _release(),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) =>
            Transform.scale(scale: _scale, child: child),
        child: widget.child,
      ),
    );
  }
}
