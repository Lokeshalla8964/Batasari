import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'glass_perf.dart';

/// A pane of glass: a see-through fill, a 1 px border, a thin light
/// along the top inside edge, and a soft shadow outside it.
///
/// [blur] adds a real backdrop blur. Use it only for things that float
/// over moving content - top bars, the tab bar, the chat header and
/// composer, menus, sheets, dialogs and labels on photos. A card that
/// sits on the aurora looks the same without one (the aurora is already
/// blurred), and skipping it keeps scrolling smooth on cheap phones.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    this.child,
    this.strong = false,
    this.radius = 24,
    this.borderRadius,
    this.padding,
    this.margin,
    this.blur = false,
    this.sigma,
    this.shadow = true,
    this.soft = false,
    this.fill,
    this.gradient,
    this.borderColor,
    this.highlight = true,
    this.width,
    this.height,
  });

  final Widget? child;

  /// glassStrong instead of glass: bars, sheets, menus.
  final bool strong;

  final double radius;

  /// Overrides [radius], for surfaces rounded on some corners only.
  final BorderRadius? borderRadius;

  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// A real backdrop blur - see the class notes before turning it on.
  final bool blur;

  /// Blur strength; 22 for cards, 28-30 for bars and sheets, 16 for
  /// chips, 14-18 for labels on photos.
  final double? sigma;

  final bool shadow;

  /// The softer feed-card shadow (0 8 18) instead of the full one.
  final bool soft;

  /// A tinted fill instead of glass or glassStrong.
  final Color? fill;

  /// A tinted gradient instead of a fill - gold, navy, plan and so on.
  final Gradient? gradient;

  final Color? borderColor;

  /// The thin light along the top inside edge.
  final bool highlight;

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final r = borderRadius ?? BorderRadius.circular(radius);
    final liveBlur = blur && !GlassPerf.lite;

    // Without the blur (the website), a pane that floats over moving
    // content is a little more solid instead.
    final plain = blur && !liveBlur
        ? (strong ? g.barFill : g.glassStrong)
        : (strong ? g.glassStrong : g.glass);

    Widget pane = DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? (fill ?? plain) : null,
        gradient: gradient,
        borderRadius: r,
        border: Border.all(color: borderColor ?? g.glassLine),
      ),
      child: Stack(
        // The child gets the surface's own constraints, as it would
        // inside the Container this replaces.
        fit: StackFit.passthrough,
        children: [
          if (padding != null)
            Padding(padding: padding!, child: child)
          else
            child ?? const SizedBox.shrink(),
          if (highlight)
            Positioned(
              top: 0,
              left: (r.topLeft.x * 0.7).clamp(6, 40),
              right: (r.topRight.x * 0.7).clamp(6, 40),
              height: 1,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        g.glassHighlight.withValues(alpha: 0),
                        g.glassHighlight,
                        g.glassHighlight.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (liveBlur) {
      final s = sigma ?? (strong ? 28.0 : 22.0);

      pane = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: s, sigmaY: s),
        child: pane,
      );
    }

    pane = ClipRRect(borderRadius: r, child: pane);

    if (shadow) {
      // Only outside the glass: a shadow painted under a see-through
      // pane would grey it.
      pane = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: [
            for (final s in (soft ? g.softShadow : g.shadow))
              BoxShadow(
                color: s.color,
                offset: s.offset,
                blurRadius: s.blurRadius,
                spreadRadius: s.spreadRadius,
                blurStyle: BlurStyle.outer,
              ),
          ],
        ),
        child: pane,
      );
    }

    if (width != null || height != null) {
      pane = SizedBox(width: width, height: height, child: pane);
    }

    if (margin != null) pane = Padding(padding: margin!, child: pane);

    return pane;
  }
}

/// A glass card - [GlassSurface] with the card defaults, for swapping
/// in where a screen had a Card.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding,
    this.margin,
    this.onTap,
    this.fill,
    this.gradient,
    this.borderColor,
    this.shadow = true,
    this.soft = false,
    this.clip = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// The card's own onTap, unchanged; wrapped in an ink ripple.
  final VoidCallback? onTap;

  final Color? fill;
  final Gradient? gradient;
  final Color? borderColor;
  final bool shadow;
  final bool soft;
  final bool clip;

  @override
  Widget build(BuildContext context) {
    Widget content = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    if (onTap != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: content,
        ),
      );
    }

    return GlassSurface(
      radius: radius,
      margin: margin,
      fill: fill,
      gradient: gradient,
      borderColor: borderColor,
      shadow: shadow,
      soft: soft,
      child: content,
    );
  }
}

/// A small tinted pill: "About ₹1000 each", "Joined ✓", status labels.
class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.child,
    this.fill,
    this.gradient,
    this.borderColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    this.blur = false,
  });

  final Widget child;
  final Color? fill;
  final Gradient? gradient;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;

  /// For pills sitting on photos.
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final r = BorderRadius.circular(999);

    Widget pill = DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? (fill ?? g.glassStrong) : null,
        gradient: gradient,
        borderRadius: r,
        border: Border.all(color: borderColor ?? g.glassLine),
      ),
      child: Padding(padding: padding, child: child),
    );

    if (blur && !GlassPerf.lite) {
      pill = ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: pill,
        ),
      );
    }

    return pill;
  }
}
