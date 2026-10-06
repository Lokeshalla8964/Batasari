import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../theme/glass_theme.dart';
import 'glass_motion.dart';
import 'glass_perf.dart';

/// A PopupMenuButton whose menu is frosted glass and springs open.
///
/// It takes the same itemBuilder, onSelected and onCanceled as the
/// PopupMenuButton it replaces and shows the same PopupMenuItems, so
/// what the menu offers and what each choice does are unchanged.
class GlassMenu<T> extends StatelessWidget {
  const GlassMenu({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.onCanceled,
    this.icon,
    this.child,
    this.tooltip,
    this.enabled = true,
    this.iconColor,
    this.padding,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final PopupMenuCanceled? onCanceled;
  final Widget? icon;
  final Widget? child;
  final String? tooltip;
  final bool enabled;
  final Color? iconColor;
  final EdgeInsetsGeometry? padding;

  Future<void> _open(BuildContext context) async {
    final button = context.findRenderObject() as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject() as RenderBox;
    final rect = Rect.fromPoints(
      button.localToGlobal(Offset.zero, ancestor: overlay),
      button.localToGlobal(
        button.size.bottomRight(Offset.zero),
        ancestor: overlay,
      ),
    );

    final items = itemBuilder(context);
    if (items.isEmpty) return;

    final value = await Navigator.of(context).push<T>(
      _GlassMenuRoute<T>(
        anchor: rect,
        items: items,
        capturedThemes: InheritedTheme.capture(
          from: context,
          to: Navigator.of(context).context,
        ),
        barrierLabel: MaterialLocalizations.of(context).menuDismissLabel,
      ),
    );

    if (!context.mounted) return;

    if (value == null) {
      onCanceled?.call();
    } else {
      onSelected?.call(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trigger = child != null
        ? InkWell(
            onTap: enabled ? () => _open(context) : null,
            borderRadius: BorderRadius.circular(12),
            child: child,
          )
        : IconButton(
            icon: icon ?? Icon(Icons.adaptive.more, color: iconColor),
            tooltip:
                tooltip ?? MaterialLocalizations.of(context).showMenuTooltip,
            padding: padding ?? const EdgeInsets.all(8),
            onPressed: enabled ? () => _open(context) : null,
          );

    return Builder(builder: (_) => trigger);
  }
}

class _GlassMenuRoute<T> extends PopupRoute<T> {
  _GlassMenuRoute({
    required this.anchor,
    required this.items,
    required this.capturedThemes,
    required this.barrierLabel,
  });

  final Rect anchor;
  final List<PopupMenuEntry<T>> items;
  final CapturedThemes capturedThemes;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => GlassMotion.menu;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 160);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final g = context.glass;
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);

    // Below the button when there's room, otherwise above; lined up
    // with whichever edge of the button is nearer the screen's side.
    final below = anchor.bottom + 8 < screen.height * 0.62;
    final alignRight = anchor.center.dx > screen.width / 2;

    final menu = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: 180,
        maxWidth: 280,
        maxHeight: screen.height - pad.vertical - 32,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: BackdropFilter(
          enabled: !GlassPerf.lite,
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: GlassPerf.lite ? g.barFill : g.glassStrong,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: g.glassLine),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: IntrinsicWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: items,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final reduced = GlassMotion.reduced(context);

    final animated = AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final v = animation.value;
        final scale = reduced
            ? 1.0
            : 0.86 + 0.14 * GlassMotion.spring.transform(v.clamp(0.0, 1.0));

        return Opacity(
          opacity: Curves.easeOut.transform(v.clamp(0.0, 1.0)),
          child: Transform.scale(
            scale: scale,
            alignment: Alignment(alignRight ? 1 : -1, below ? -1 : 1),
            child: child,
          ),
        );
      },
      child: menu,
    );

    return capturedThemes.wrap(
      CustomSingleChildLayout(
        delegate: _MenuLayout(
          anchor: anchor,
          below: below,
          alignRight: alignRight,
          padding: pad,
        ),
        child: animated,
      ),
    );
  }
}

class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout({
    required this.anchor,
    required this.below,
    required this.alignRight,
    required this.padding,
  });

  final Rect anchor;
  final bool below;
  final bool alignRight;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        constraints.biggest,
      ).deflate(const EdgeInsets.all(8));

  @override
  Offset getPositionForChild(Size size, Size child) {
    var x = alignRight ? anchor.right - child.width : anchor.left;
    var y = below ? anchor.bottom + 4 : anchor.top - child.height - 4;

    x = x.clamp(8.0, size.width - child.width - 8);
    y = y.clamp(
      padding.top + 8,
      size.height - child.height - padding.bottom - 8,
    );

    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_MenuLayout old) =>
      old.anchor != anchor ||
      old.below != below ||
      old.alignRight != alignRight;
}
