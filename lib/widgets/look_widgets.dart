import 'package:flutter/material.dart';

import '../theme/look.dart';

/// The Colour Editorial look's building blocks (theme/look.dart): a
/// section's heading under a hairline, a card, small capitals, and the
/// floating tab bar.

/// A section's heading: a hairline above, the title in Batasari Display,
/// an optional underlined action on the right ("See all"), and an
/// optional italic line under it ("Leaving Friday to Sunday.").
class LookSection extends StatelessWidget {
  const LookSection({
    super.key,
    required this.title,
    this.hint,
    this.action,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 0),
    this.rule = true,
    this.size = 24,
  });

  final String title;
  final String? hint;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  /// The hairline above. Off for the first section under a page title.
  final bool rule;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Padding(
      padding: padding,
      child: Container(
        padding: EdgeInsets.only(top: rule ? 14 : 0),
        decoration: rule
            ? BoxDecoration(
                border: Border(top: BorderSide(color: l.rule)),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: LookText.heading(size, color: l.ink),
                    ),
                  ),
                ),
                if (action != null)
                  InkWell(
                    onTap: onAction,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Text(
                        action!,
                        style: TextStyle(
                          fontFamily: LookText.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: l.ink,
                          decoration: TextDecoration.underline,
                          decorationColor: l.ink,
                          decorationThickness: 1.4,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (hint != null) ...[
              const SizedBox(height: 3),
              Text(hint!, style: LookText.hint(color: l.soft)),
            ],
          ],
        ),
      ),
    );
  }
}

/// A card: white on a soft shadow in light, a hairline in dark; 24
/// rounded. Tappable when [onTap] is set.
class LookCard extends StatelessWidget {
  const LookCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.radius = 24,
    this.color,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final shape = BorderRadius.circular(radius);

    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: l.card(radius: radius, color: color),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Small capitals: "ORGANISED BY".
class CapsLabel extends StatelessWidget {
  const CapsLabel(this.text, {super.key, this.color, this.size = 11});

  final String text;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: LookText.caps(color: color ?? context.look.soft, size: size),
    );
  }
}

/// A pill on a photo or a place colour: "In 2 days", "4 more can join".
class GlassPill extends StatelessWidget {
  const GlassPill(this.text, {super.key, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: const TextStyle(
              fontFamily: LookText.text,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// The Batasari mark: navy on light, white on dark (Lokesh: "for the
/// dark, show black and white on the logo, not blue and black").
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.height = 30});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      context.look.isDark
          ? "assets/brand/logo_white.png"
          : "assets/brand/logo_trimmed.png",
      height: height,
      filterQuality: FilterQuality.high,
    );
  }
}

/// One tab of the floating tab bar.
class PillTab {
  const PillTab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The floating tab bar: a white pill over the page, the open tab a navy
/// pill with its name. Each tab has a key in [itemKeys], so the app tour
/// can point at it.
class PillTabBar extends StatelessWidget {
  const PillTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
    this.itemKeys,
  });

  final List<PillTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;
  final List<GlobalKey>? itemKeys;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return ColoredBox(
      color: l.canvas,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
          child: Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: l.surface,
              borderRadius: BorderRadius.circular(999),
              boxShadow: l.isDark
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x290E1726),
                        blurRadius: 34,
                        offset: Offset(0, 12),
                      ),
                    ],
              border: l.isDark ? Border.all(color: l.rule) : null,
            ),
            child: Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(
                    flex: i == index ? 17 : 10,
                    child: KeyedSubtree(
                      key: itemKeys != null && i < itemKeys!.length
                          ? itemKeys![i]
                          : null,
                      child: _PillTabItem(
                        tab: tabs[i],
                        selected: i == index,
                        onTap: () => onSelect(i),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PillTabItem extends StatelessWidget {
  const _PillTabItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final PillTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            height: 46,
            padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 0),
            decoration: BoxDecoration(
              color: selected ? l.navy : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: selected
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(tab.selectedIcon, size: 22, color: l.onNavy),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          tab.label,
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: TextStyle(
                            fontFamily: LookText.text,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: l.onNavy,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(tab.icon, size: 23, color: l.soft),
                      const SizedBox(height: 2),
                      Text(
                        tab.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: LookText.text,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: l.soft,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
