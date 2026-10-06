import 'package:flutter/material.dart';

import '../../models/trip_estimate.dart';
import '../../theme/glass_theme.dart';

/// The pieces Plan a trip is built from. Kept apart from the screen so
/// the screen reads as the plan itself: inputs, then each section.

/// Colours for each kind of cost - bright enough to read on the navy
/// summary card, distinct enough to tell apart in the bar.
Color costColor(CostKind kind) => switch (kind) {
  CostKind.travel => const Color(0xFF60A5FA),
  CostKind.stay => const Color(0xFFA78BFA),
  CostKind.food => const Color(0xFFFBBF24),
  CostKind.local => const Color(0xFF34D399),
  CostKind.tickets => const Color(0xFFF472B6),
  CostKind.extras => const Color(0xFF94A3B8),
};

String costKindLabel(CostKind kind) => switch (kind) {
  CostKind.travel => "Travel",
  CostKind.stay => "Stay",
  CostKind.food => "Food",
  CostKind.local => "Local",
  CostKind.tickets => "Tickets",
  CostKind.extras => "Extras",
};

IconData wayIcon(TravelWay way) => switch (way) {
  TravelWay.train => Icons.train_outlined,
  TravelWay.bus => Icons.directions_bus_outlined,
  TravelWay.car => Icons.directions_car_outlined,
  TravelWay.flight => Icons.flight_outlined,
};

IconData styleIcon(TripStyle style) => switch (style) {
  TripStyle.budget => Icons.savings_outlined,
  TripStyle.comfort => Icons.weekend_outlined,
  TripStyle.premium => Icons.diamond_outlined,
};

/// A rupee amount that counts to its new value instead of jumping, so a
/// change of pick is something you see happen.
class AnimatedRupees extends StatelessWidget {
  const AnimatedRupees(this.value, {super.key, required this.style});

  final double value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(formatRupees(v), style: style),
    );
  }
}

/// A section of the plan: an icon, a title, a line saying how to use it.
class PlanSection extends StatelessWidget {
  const PlanSection({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: context.glass.chip,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: context.glass.brand),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GlassTheme.heading(
                        17,
                        weight: FontWeight.w800,
                        color: context.glass.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.glass.ink2,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// A rounded, selectable pill - dates, travellers, popular places.
class PlanChip extends StatelessWidget {
  const PlanChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
    this.dark = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final IconData? icon;

  /// For use on the navy Home card.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final Color border;

    if (dark) {
      bg = Colors.white.withValues(alpha: 0.14);
      fg = Colors.white;
      border = Colors.white.withValues(alpha: 0.22);
    } else if (selected) {
      bg = context.glass.navyFill;
      fg = context.glass.navyInk;
      border = context.glass.navyBorder;
    } else {
      bg = context.glass.glass;
      fg = context.glass.ink;
      border = context.glass.glassLine;
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 6),
              ],
              // Never wider than the row it sits in - with very large
              // phone text a long place name shortens instead of
              // spilling over.
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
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

/// Two to four choices side by side, full width - when, who's going.
/// Labels shrink to fit rather than wrapping onto a second line.
class PlanSegments<T> extends StatelessWidget {
  const PlanSegments({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  final List<(T, String, IconData?)> options;

  /// Null when none of the options is the current value.
  final T? selected;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.glass.glass,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.glass.glassLine),
      ),
      child: Row(
        children: [
          for (final (value, label, icon) in options)
            Expanded(
              child: Material(
                color: value == selected
                    ? context.glass.navyFill
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => onSelect(value),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 11,
                      horizontal: 4,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            Icon(
                              icon,
                              size: 15,
                              color: value == selected
                                  ? context.glass.navyInk
                                  : context.glass.ink,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: value == selected
                                  ? context.glass.navyInk
                                  : context.glass.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Budget / Comfort / Premium - one tap sets travel, stay and food.
class StyleSelector extends StatelessWidget {
  const StyleSelector({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  /// Null when the picks are the traveller's own mix.
  final TripStyle? selected;
  final ValueChanged<TripStyle> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final style in TripStyle.values) ...[
          if (style != TripStyle.budget) const SizedBox(width: 8),
          Expanded(
            child: _StyleTile(
              style: style,
              selected: style == selected,
              onTap: () => onSelect(style),
            ),
          ),
        ],
      ],
    );
  }
}

class _StyleTile extends StatelessWidget {
  const _StyleTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final TripStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.glass.navyFill : context.glass.glass,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? context.glass.navyBorder
                  : context.glass.glassLine,
            ),
          ),
          child: Column(
            children: [
              Icon(
                styleIcon(style),
                size: 22,
                color: selected ? context.glass.navyInk : context.glass.sky,
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  style.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: selected ? context.glass.navyInk : context.glass.ink,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                style.blurb,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.25,
                  color: selected
                      ? context.glass.navyInk.withValues(alpha: 0.78)
                      : context.glass.ink2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One way to get there. Tapping a priced card picks it - tap again to
/// leave travel out; a card with no price opens where to look instead.
class WayOptionCard extends StatelessWidget {
  const WayOptionCard({
    super.key,
    required this.way,
    required this.value,
    required this.note,
    required this.live,
    required this.available,
    required this.selected,
    required this.onTap,
    this.detailsLabel,
    this.onDetails,
    this.cheapest = false,
  });

  final TravelWay way;
  final String? value;
  final String note;
  final bool live;
  final bool available;
  final bool selected;
  final VoidCallback? onTap;
  final String? detailsLabel;
  final VoidCallback? onDetails;
  final bool cheapest;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? context.glass.skyWash : context.glass.glass,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: selected ? context.glass.sky : context.glass.glassLine,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: selected
                      ? context.glass.navyFill
                      : context.glass.chip,
                  child: Icon(
                    wayIcon(way),
                    size: 20,
                    color: selected ? context.glass.navyInk : context.glass.sky,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            way.label,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: context.glass.ink,
                            ),
                          ),
                          // No badge on an empty card: there's no fare
                          // to call live or an estimate.
                          if (value != null)
                            _Badge(
                              live ? "LIVE" : "ESTIMATE",
                              fg: live
                                  ? context.glass.success
                                  : context.glass.ink2,
                              bg: live
                                  ? context.glass.successWash
                                  : context.glass.chip,
                            ),
                          if (cheapest)
                            _Badge(
                              "CHEAPEST",
                              fg: context.glass.orange,
                              bg: context.glass.orangeWash,
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        value ?? "—",
                        style: GlassTheme.heading(
                          17,
                          weight: FontWeight.w800,
                          color: value == null
                              ? context.glass.ink2
                              : context.glass.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        note,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.glass.ink2,
                          height: 1.35,
                        ),
                      ),
                      if (detailsLabel != null && onDetails != null)
                        TextButton(
                          onPressed: onDetails,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text("$detailsLabel ›"),
                        )
                      else
                        const SizedBox(height: 6),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: available
                      ? Icon(
                          selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: selected
                              ? context.glass.brand
                              : context.glass.ink2,
                        )
                      : Icon(Icons.chevron_right, color: context.glass.ink2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {required this.fg, required this.bg});

  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}

/// Budget / mid / comfort style choices, plus one that leaves it out
/// (staying with friends, eating at a relative's).
class TierTiles extends StatelessWidget {
  const TierTiles({
    super.key,
    required this.labels,
    required this.values,
    required this.selected,
    required this.noneLabel,
    required this.onPick,
  });

  final List<String> labels;
  final List<double> values;
  final int? selected;
  final String noneLabel;
  final ValueChanged<int?> onPick;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: _TierTile(
              label: labels[i],
              value: formatRupees(values[i]),
              selected: selected == i,
              onTap: () => onPick(i),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: _TierTile(
            label: noneLabel,
            value: "₹0",
            selected: selected == null,
            onTap: () => onPick(null),
          ),
        ),
      ],
    );
  }
}

class _TierTile extends StatelessWidget {
  const _TierTile({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.glass.skyWash : context.glass.glass,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? context.glass.sky : context.glass.glassLine,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? context.glass.sky : context.glass.ink,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: selected ? context.glass.sky : context.glass.ink2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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

/// A cost to count or not: local travel, a place's entry ticket.
class TickRow extends StatelessWidget {
  const TickRow({
    super.key,
    required this.icon,
    required this.title,
    required this.note,
    required this.amount,
    required this.selected,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String note;

  /// Shown on the right - "Free" for a place that costs nothing.
  final String amount;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? context.glass.skyWash : context.glass.glass,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: () => onChanged(!selected),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 8, 14, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? context.glass.sky : context.glass.glassLine,
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (v) => onChanged(v ?? false),
                ),
                Icon(icon, size: 20, color: context.glass.sky),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: context.glass.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.glass.ink2,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  amount,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: amount == "Free"
                        ? context.glass.success
                        : context.glass.ink,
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

/// Where the money goes: one bar, a segment per kind of cost, and a
/// legend - drawn for the navy summary card.
class CostBreakdownBar extends StatelessWidget {
  const CostBreakdownBar({super.key, required this.lines});

  final List<CostLine> lines;

  @override
  Widget build(BuildContext context) {
    final byKind = <CostKind, double>{};

    for (final line in lines) {
      byKind[line.kind] = (byKind[line.kind] ?? 0) + line.perPerson;
    }

    final total = byKind.values.fold<double>(0, (a, b) => a + b);

    if (total <= 0) {
      return const Text(
        "Pick how you'll travel, stay and eat to see where the money goes.",
        style: TextStyle(fontSize: 12.5, color: Colors.white70),
      );
    }

    final kinds = [
      for (final k in CostKind.values)
        if ((byKind[k] ?? 0) > 0) k,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                for (final k in kinds)
                  Expanded(
                    // At least a sliver, so a small cost still shows.
                    flex: ((byKind[k]! / total) * 1000).round().clamp(15, 1000),
                    child: Container(color: costColor(k)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            for (final k in kinds)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: costColor(k),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    "${costKindLabel(k)} ${formatRupees(byKind[k]!)}",
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// "Total cost" from the owner's sketch - always in view while choosing,
/// so every tap shows what it does to the total.
class PlanTotalBar extends StatelessWidget {
  const PlanTotalBar({
    super.key,
    required this.perPerson,
    required this.travellers,
  });

  final double perPerson;
  final int travellers;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF021F4D), Color(0xFF2563EB)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "TOTAL COST",
                      style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w800,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AnimatedRupees(
                              perPerson,
                              style: GlassTheme.heading(
                                21,
                                weight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          "per person",
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (travellers > 1)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AnimatedRupees(
                      perPerson * travellers,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      "for all $travellers",
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                )
              else
                const Text(
                  "just you",
                  style: TextStyle(fontSize: 13, color: Colors.white70),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// − ₹500 + : extra money per person, in steps of ₹100.
class AmountStepper extends StatelessWidget {
  const AmountStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.step = 100,
    this.max = 20000,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int step;
  final int max;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          onPressed: value > 0
              ? () => onChanged((value - step).clamp(0, max))
              : null,
          icon: const Icon(Icons.remove, size: 18),
        ),
        SizedBox(
          width: 72,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatRupees(value),
              textAlign: TextAlign.center,
              style: GlassTheme.heading(
                16,
                weight: FontWeight.w800,
                color: context.glass.ink,
              ),
            ),
          ),
        ),
        IconButton.outlined(
          visualDensity: VisualDensity.compact,
          onPressed: value < max
              ? () => onChanged((value + step).clamp(0, max))
              : null,
          icon: const Icon(Icons.add, size: 18),
        ),
      ],
    );
  }
}
