import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'glass_motion.dart';

/// A glass track with a navy glass pill that slides under the selected
/// label - for the screens' existing TabBars.
///
/// It drives the screen's own [controller], so swiping the pages and
/// tapping a label behave exactly as the TabBar did. A tap slides the
/// pill with a little overshoot; a swipe moves it with the finger.
class SlidingSegment extends StatefulWidget {
  const SlidingSegment({
    super.key,
    required this.controller,
    required this.labels,
    this.icons,
    this.height = 50,
  });

  final TabController controller;
  final List<String> labels;
  final List<IconData>? icons;
  final double height;

  @override
  State<SlidingSegment> createState() => _SlidingSegmentState();
}

class _SlidingSegmentState extends State<SlidingSegment>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: GlassMotion.slide,
  );

  /// Where the pill is, in tab units (0 = first tab).
  late double _pos = widget.controller.index.toDouble();
  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.animation?.addListener(_follow);
    widget.controller.addListener(_changed);
    _slide.addListener(() {
      setState(() {
        _pos =
            _from + (_to - _from) * GlassMotion.spring.transform(_slide.value);
      });
    });
  }

  @override
  void didUpdateWidget(SlidingSegment old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.animation?.removeListener(_follow);
      old.controller.removeListener(_changed);
      widget.controller.animation?.addListener(_follow);
      widget.controller.addListener(_changed);
      _pos = widget.controller.index.toDouble();
    }
  }

  @override
  void dispose() {
    widget.controller.animation?.removeListener(_follow);
    widget.controller.removeListener(_changed);
    _slide.dispose();
    super.dispose();
  }

  /// A swipe between pages: the pill follows the finger.
  void _follow() {
    if (widget.controller.indexIsChanging || _slide.isAnimating) return;
    final v = widget.controller.animation?.value;
    if (v != null && v != _pos) setState(() => _pos = v);
  }

  /// A tap on a label: the pill springs across.
  void _changed() {
    if (!widget.controller.indexIsChanging) return;

    if (GlassMotion.reduced(context)) {
      setState(() => _pos = widget.controller.index.toDouble());
      return;
    }

    _from = _pos;
    _to = widget.controller.index.toDouble();
    _slide.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final n = widget.labels.length;

    return Container(
      height: widget.height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: g.glass,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: g.glassLine),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / n;

          return Stack(
            children: [
              Positioned(
                left: (_pos.clamp(-0.2, n - 0.8)) * w,
                top: 0,
                bottom: 0,
                width: w,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: g.navyGlass,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: g.navyBorder),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < n; i++)
                    Expanded(
                      child: _Label(
                        text: widget.labels[i],
                        icon: widget.icons?[i],
                        // Lit while the pill is mostly under it.
                        selected: (_pos - i).abs() < 0.5,
                        onTap: () => widget.controller.animateTo(i),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({
    required this.text,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String text;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final ink = selected ? g.navyInk : g.ink2;

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: ink),
                    const SizedBox(width: 6),
                  ],
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                      fontFamily: GlassTheme.body,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: ink,
                    ),
                    child: Text(text),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
