import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'press_scale.dart';

/// A round glass chip, 44 high. Selected is navy glass.
///
/// Takes the callbacks of the chip it replaces unchanged: [onSelected]
/// for a ChoiceChip or FilterChip, [onTap] for an ActionChip or an
/// InkWell-built chip.
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.onTap,
    this.icon,
    this.trailing,
    this.height = 44,
    this.padding,
    this.fill,
  });

  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final VoidCallback? onTap;
  final Widget? icon;
  final Widget? trailing;
  final double height;
  final EdgeInsetsGeometry? padding;

  /// A tinted fill for an unselected chip.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final r = BorderRadius.circular(999);
    final ink = selected ? g.navyInk : g.ink;

    final VoidCallback? tap = onSelected != null
        ? () => onSelected!(!selected)
        : onTap;

    return Semantics(
      button: true,
      selected: selected,
      child: PressScale(
        enabled: tap != null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: height,
          decoration: BoxDecoration(
            gradient: selected ? g.navyGlass : null,
            color: selected ? null : (fill ?? g.glass),
            borderRadius: r,
            border: Border.all(color: selected ? g.navyBorder : g.glassLine),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: tap,
              borderRadius: r,
              child: Padding(
                padding:
                    padding ?? const EdgeInsets.symmetric(horizontal: 16),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    fontFamily: GlassTheme.body,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: ink, size: 18),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[icon!, const SizedBox(width: 6)],
                        Flexible(child: label),
                        if (trailing != null) ...[
                          const SizedBox(width: 6),
                          trailing!,
                        ],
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
