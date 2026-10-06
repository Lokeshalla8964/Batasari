import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../theme/glass_theme.dart';
import 'glass_perf.dart';
import 'glass_motion.dart';

/// One destination of the [GlassTabBar].
class GlassTabItem {
  const GlassTabItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The floating glass tab bar: 14 px in from the sides, 18 px above the
/// bottom edge and the safe area, 70 high, frosted, with a navy glass
/// pill that slides between the items with a little overshoot.
///
/// The same destinations, icons and [onDestinationSelected] as the
/// NavigationBar it replaces.
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final List<GlassTabItem> items;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: GlassMotion.slide,
  )..addListener(() => setState(() {}));

  late double _from = widget.selectedIndex.toDouble();
  late double _to = widget.selectedIndex.toDouble();

  double get _pos =>
      _from + (_to - _from) * GlassMotion.spring.transform(_c.value);

  @override
  void didUpdateWidget(GlassTabBar old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex == widget.selectedIndex) return;

    if (GlassMotion.reduced(context)) {
      _from = _to = widget.selectedIndex.toDouble();
      _c.value = 1;
      return;
    }

    _from = _pos;
    _to = widget.selectedIndex.toDouble();
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final n = widget.items.length;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              for (final s in g.shadow)
                BoxShadow(
                  color: s.color,
                  offset: s.offset,
                  blurRadius: s.blurRadius,
                  blurStyle: BlurStyle.outer,
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              // No live blur on the website; the bar is more solid there.
              enabled: !GlassPerf.lite,
              filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
              child: Container(
                height: 70,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: GlassPerf.lite ? g.barFill : g.glassStrong,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: g.glassLine),
                ),
                child: Semantics(
                  role: SemanticsRole.tabBar,
                  container: true,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final w = box.maxWidth / n;

                      return Stack(
                        children: [
                          Positioned(
                            left: _pos * w + 3,
                            width: w - 6,
                            top: 0,
                            bottom: 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: g.navyGlass,
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: g.navyBorder),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              for (var i = 0; i < n; i++)
                                Expanded(
                                  child: _Item(
                                    item: widget.items[i],
                                    index: i,
                                    count: n,
                                    // Lit as the pill arrives under it.
                                    selected: (_pos - i).abs() < 0.5,
                                    onTap: () =>
                                        widget.onDestinationSelected(i),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      );
                    },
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

class _Item extends StatelessWidget {
  const _Item({
    required this.item,
    required this.index,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final GlassTabItem item;
  final int index;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final ink = selected ? g.navyInk : g.ink2;

    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      label: item.label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        // Kept inside the pill, which is 3 px in from each side.
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? item.selectedIcon : item.icon,
                color: ink,
                size: 23,
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: GlassTheme.body,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A frosted bar behind an AppBar: glassStrong with a real blur and a
/// hairline along the bottom. For AppBar.flexibleSpace.
class GlassBarBackground extends StatelessWidget {
  const GlassBarBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final g = context.glass;

    return ClipRect(
      child: BackdropFilter(
        enabled: !GlassPerf.lite,
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: GlassPerf.lite ? g.barFill : g.glassStrong,
            border: Border(bottom: BorderSide(color: g.glassLine)),
          ),
        ),
      ),
    );
  }
}
