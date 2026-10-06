import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'glass_surface.dart';

/// An empty state: a glass card with the icon in a quiet rounded square,
/// the title and the explanation - the screen's own words, unchanged -
/// and whatever action the screen already offered under them.
class GlassEmpty extends StatelessWidget {
  const GlassEmpty({
    super.key,
    required this.icon,
    this.title,
    this.body,
    this.action,
    this.iconColor,
    this.margin = const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
  });

  final IconData icon;
  final String? title;
  final String? body;
  final Widget? action;

  /// The icon's own colour where it carries meaning (red for an error).
  final Color? iconColor;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;

    return GlassSurface(
      radius: 28,
      soft: true,
      margin: margin,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: g.chip,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: g.glassLine),
            ),
            child: Icon(icon, size: 30, color: iconColor ?? g.ink3),
          ),
          if (title != null) ...[
            const SizedBox(height: 16),
            Text(
              title!,
              textAlign: TextAlign.center,
              style: GlassTheme.heading(19, color: g.ink),
            ),
          ],
          if (body != null) ...[
            SizedBox(height: title != null ? 8 : 14),
            Text(
              body!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.5, color: g.ink2),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
