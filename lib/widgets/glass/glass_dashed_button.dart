import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'press_scale.dart';

/// An outline button with a dashed edge - for a secondary way in, like
/// "Got an invite code? Join a squad". Takes the onPressed, icon and
/// label of the OutlinedButton it replaces.
class GlassDashedButton extends StatelessWidget {
  const GlassDashedButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.height = 52,
    this.radius = 18,
  });

  final VoidCallback? onPressed;
  final Widget label;
  final Widget? icon;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final r = BorderRadius.circular(radius);

    return PressScale(
      enabled: onPressed != null,
      child: CustomPaint(
        foregroundPainter: _DashedEdge(
          color: g.ink3.withValues(alpha: 0.7),
          radius: radius,
        ),
        child: Material(
          color: g.chip,
          borderRadius: r,
          child: InkWell(
            onTap: onPressed,
            borderRadius: r,
            child: SizedBox(
              height: height,
              width: double.infinity,
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontFamily: GlassTheme.body,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: g.ink,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(color: g.sky, size: 20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (icon != null) ...[icon!, const SizedBox(width: 8)],
                        Flexible(child: label),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedEdge extends CustomPainter {
  _DashedEdge({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.7),
      Radius.circular(radius),
    );

    const dash = 6.0;
    const gap = 4.0;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedEdge old) =>
      old.color != color || old.radius != radius;
}
