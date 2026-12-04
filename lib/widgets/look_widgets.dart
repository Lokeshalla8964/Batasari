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

/// A tab's own title, magazine style ("Connect"), with an optional italic
/// line under it and something on the right (a button). Takes the place
/// of a title bar, so the page has one heading, not two bands.
class LookPageTitle extends StatelessWidget {
  const LookPageTitle(
    this.title, {
    super.key,
    this.hint,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 0),
  });

  final String title;
  final String? hint;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: LookText.heading(36, color: l.ink, height: 1.05),
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(hint!, style: LookText.hint(color: l.soft)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        ],
      ),
    );
  }
}

/// The look's search box: a white pill on a soft shadow (a hairline in
/// dark), with a clear button while [showClear] is on.
class LookSearchField extends StatelessWidget {
  const LookSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.showClear = false,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final bool showClear;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final edge = l.isDark ? BorderSide(color: l.rule) : BorderSide.none;

    OutlineInputBorder pill(BorderSide side) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: side,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: l.isDark ? null : l.shadow,
      ),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: TextStyle(fontSize: 15.5, color: l.ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontSize: 15.5, color: l.soft),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Icon(Icons.search_rounded, size: 22, color: l.ink),
          ),
          suffixIcon: showClear && onClear != null
              ? IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  color: l.soft,
                  tooltip: "Clear",
                  onPressed: onClear,
                )
              : null,
          filled: true,
          fillColor: l.isDark ? l.raised : l.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 17),
          border: pill(edge),
          enabledBorder: pill(edge),
          focusedBorder: pill(BorderSide(color: l.navy, width: 1.5)),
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
                    // The open tab's pill has room for its name.
                    flex: i == index ? 22 : 9,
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

    // One node per tab for screen readers: its name, selected or not, and
    // a tap that switches to it.
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      onTap: onTap,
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
                      Icon(tab.selectedIcon, size: 21, color: l.onNavy),
                      const SizedBox(width: 6),
                      Flexible(
                        // Shrinks to fit instead of fading out at big
                        // font sizes (3 Dec 2026).
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tab.label,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontFamily: LookText.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: l.onNavy,
                            ),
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
                      // A name wider than its tab shrinks to fit: it was
                      // cut to "Connec" on a 360-wide phone with the font
                      // one step up (3 Dec 2026). The padding keeps two
                      // shrunk names from running into one word.
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tab.label,
                            maxLines: 1,
                            // The bar is 46 high: at the largest font
                            // setting the label ran 5 pixels out of it
                            // (14 Nov 2026). Tab labels grow up to 130%,
                            // like Android's own.
                            textScaler: MediaQuery.textScalerOf(
                              context,
                            ).clamp(maxScaleFactor: 1.3),
                            style: TextStyle(
                              fontFamily: LookText.text,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: l.soft,
                            ),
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
