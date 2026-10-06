import 'package:flutter/widgets.dart';

import 'glass_motion.dart';

/// Marks when a screen (or a tab) opened, so its sections rise in once
/// - and not again as they scroll back into view.
class RiseScope extends StatefulWidget {
  const RiseScope({super.key, required this.child});

  final Widget child;

  static DateTime? openedAt(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_RiseOpened>()
      ?.openedAt;

  @override
  State<RiseScope> createState() => _RiseScopeState();
}

class _RiseScopeState extends State<RiseScope> {
  final DateTime _opened = DateTime.now();

  @override
  Widget build(BuildContext context) =>
      _RiseOpened(openedAt: _opened, child: widget.child);
}

class _RiseOpened extends InheritedWidget {
  const _RiseOpened({required this.openedAt, required super.child});

  final DateTime openedAt;

  @override
  bool updateShouldNotify(_RiseOpened old) => old.openedAt != openedAt;
}

/// A section fading in, rising 22 px and settling from 0.97 to full size
/// over 750 ms; section [index] starts 60 ms after the one before.
///
/// It plays once, when the screen opens. A section built later - first
/// scrolled into view, or rebuilt - appears straight away.
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  /// Screens without a [RiseScope] fall back to when their route first
  /// built a Rise.
  static final Expando<DateTime> _routeOpened = Expando();

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  /// The section's own start, as a share of the whole run: the stagger
  /// is part of the animation, so no timer is left waiting.
  double _start = 0;

  /// Later than this after the screen opened, a section doesn't animate.
  static const _window = Duration(milliseconds: 900);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;

    var opened = RiseScope.openedAt(context);
    if (opened == null) {
      final route = ModalRoute.of(context);
      if (route != null) {
        opened = Rise._routeOpened[route] ??= DateTime.now();
      }
    }

    final late = opened != null &&
        DateTime.now().difference(opened) > _window;

    final reduced = GlassMotion.reduced(context);
    final delay = reduced ? Duration.zero : GlassMotion.riseStagger * widget.index;
    final run = reduced ? GlassMotion.reducedFade : GlassMotion.riseIn;
    final total = delay + run;

    _start = delay.inMicroseconds / total.inMicroseconds;

    _c = AnimationController(vsync: this, duration: total, value: late ? 1 : 0);

    if (!late) _c!.forward();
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
        final local = _start >= 1
            ? 1.0
            : ((c.value - _start) / (1 - _start)).clamp(0.0, 1.0);
        final t = GlassMotion.rise.transform(local);

        if (reduced) return Opacity(opacity: local, child: child);

        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 22 * (1 - t)),
            child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}
