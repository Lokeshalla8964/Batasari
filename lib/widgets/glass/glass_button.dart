import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'press_scale.dart';

enum GlassTone {
  /// Main actions.
  gold,

  /// Small actions and selected states.
  navy,

  /// Call 112.
  danger,

  /// A quiet glass button.
  quiet,
}

/// A button made of tinted glass: a see-through gradient, a 1 px border,
/// a white light along its top edge and a soft glow.
///
/// It takes the same onPressed and child as the ElevatedButton it
/// replaces; null onPressed disables it, as before.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.tone = GlassTone.gold,
    this.small = false,
    this.expand = false,
    this.icon,
    this.padding,
    this.height,
    this.radius,
  });

  /// The Material button's .icon form: an icon before the label.
  const GlassButton.icon({
    super.key,
    required this.onPressed,
    required Widget this.icon,
    required Widget label,
    this.tone = GlassTone.gold,
    this.small = false,
    this.expand = false,
    this.padding,
    this.height,
    this.radius,
  }) : child = label;

  final VoidCallback? onPressed;
  final Widget child;
  final GlassTone tone;

  /// 44 high instead of 56.
  final bool small;

  /// Fill the width it's given.
  final bool expand;

  final Widget? icon;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final enabled = onPressed != null;
    final r = BorderRadius.circular(radius ?? (small ? 14 : 18));

    final (
      Gradient? gradient,
      Color? fill,
      Color border,
      Color ink,
      Color? glow,
    ) = switch (tone) {
      GlassTone.gold => (
        g.goldGlass,
        null,
        g.goldBorder,
        g.goldInk,
        g.goldGlow,
      ),
      GlassTone.navy => (g.navyGlass, null, g.navyBorder, g.navyInk, null),
      GlassTone.danger => (
        g.dangerGlass,
        null,
        const Color.fromRGBO(255, 190, 190, 0.6),
        Colors.white,
        const Color.fromRGBO(220, 38, 38, 0.30),
      ),
      GlassTone.quiet => (null, g.glass, g.glassLine, g.ink, null),
    };

    final label = DefaultTextStyle.merge(
      style: TextStyle(
        fontFamily: GlassTheme.body,
        fontSize: small ? 13.5 : 15,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: ink, size: small ? 18 : 20),
        child: icon == null
            ? child
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon!,
                  SizedBox(width: small ? 6 : 8),
                  Flexible(child: child),
                ],
              ),
      ),
    );

    Widget body = DecoratedBox(
      decoration: BoxDecoration(
        gradient: gradient,
        color: fill,
        borderRadius: r,
        border: Border.all(color: border),
      ),
      child: Stack(
        // A full-width button is full-width to the touch too, with its
        // label in the middle.
        fit: StackFit.passthrough,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onPressed,
              borderRadius: r,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: height ?? (small ? 44 : 56),
                  minWidth: 44,
                ),
                child: Padding(
                  padding:
                      padding ??
                      EdgeInsets.symmetric(horizontal: small ? 16 : 22),
                  child: Center(widthFactor: 1, heightFactor: 1, child: label),
                ),
              ),
            ),
          ),
          // The white light along the top inside edge.
          Positioned(
            top: 0,
            left: 10,
            right: 10,
            height: 1,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0),
                      Colors.white.withValues(alpha: g.isDark ? 0.5 : 0.85),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    body = ClipRRect(borderRadius: r, child: body);

    if (glow != null && enabled) {
      body = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: [
            BoxShadow(
              color: glow,
              blurRadius: 22,
              offset: const Offset(0, 8),
              blurStyle: BlurStyle.outer,
            ),
          ],
        ),
        child: body,
      );
    }

    if (expand) body = SizedBox(width: double.infinity, child: body);

    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: PressScale(enabled: enabled, child: body),
      ),
    );
  }
}
