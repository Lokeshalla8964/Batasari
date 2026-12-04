import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/trip_estimate.dart';
import '../../theme/look.dart';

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
};

String costKindLabel(CostKind kind) => switch (kind) {
  CostKind.travel => "Travel",
  CostKind.stay => "Stay",
  CostKind.food => "Food",
  CostKind.local => "Local",
  CostKind.tickets => "Tickets",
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

/// A section of the plan: a title in the serif, a line saying how to use
/// it. The icon is kept with the section for its meaning.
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
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: Container(
        padding: const EdgeInsets.only(top: 14),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: l.rule)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: LookText.heading(22, color: l.ink),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: LookText.hint(color: l.soft, size: 14),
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
      bg = context.look.navy;
      fg = context.look.onNavy;
      border = context.look.navy;
    } else {
      bg = context.look.surface;
      fg = context.look.ink;
      border = context.look.rule;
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
        color: context.look.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.look.rule),
      ),
      child: Row(
        children: [
          for (final (value, label, icon) in options)
            Expanded(
              child: Material(
                color: value == selected
                    ? context.look.navy
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: () => onSelect(value),
                  borderRadius: BorderRadius.circular(10),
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
                                  ? context.look.onNavy
                                  : context.look.ink,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: value == selected
                                  ? context.look.onNavy
                                  : context.look.ink,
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
      color: selected ? context.look.navy : context.look.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? context.look.navy : context.look.rule,
            ),
          ),
          child: Column(
            children: [
              Icon(
                styleIcon(style),
                size: 22,
                color: selected ? context.look.onNavy : context.look.navy,
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  style.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: selected ? context.look.onNavy : context.look.ink,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                style.blurb,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.25,
                  color: selected
                      ? context.look.onNavy.withValues(alpha: 0.72)
                      : context.look.soft,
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
    this.place,
  });

  final TravelWay way;
  final String? value;
  final String note;

  /// Which station or airport, when it's out of town ("Nearest airport
  /// to Munnar: Kochi, 110 km away").
  final String? place;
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
        color: selected ? context.look.wash : context.look.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? context.look.navy : context.look.rule,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: selected
                      ? context.look.navy
                      : context.look.wash,
                  child: Icon(
                    wayIcon(way),
                    size: 20,
                    color: selected ? context.look.onNavy : context.look.navy,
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
                              color: context.look.ink,
                            ),
                          ),
                          // No badge on an empty card: there's no fare
                          // to call live or an estimate.
                          if (value != null)
                            _Badge(
                              live ? "LIVE" : "ESTIMATE",
                              fg: live
                                  ? context.look.success
                                  : context.look.soft,
                              bg: live
                                  ? context.look.success.withValues(alpha: 0.12)
                                  : context.look.raised,
                            ),
                          if (cheapest)
                            _Badge(
                              "CHEAPEST",
                              fg: context.look.isDark
                                  ? context.look.gold
                                  : const Color(0xFFB45309),
                              bg: context.look.isDark
                                  ? context.look.gold.withValues(alpha: 0.14)
                                  : const Color(0xFFFFF7ED),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        value ?? "—",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: value == null
                              ? context.look.soft
                              : context.look.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        note,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.look.soft,
                          height: 1.35,
                        ),
                      ),
                      if (place != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.place_outlined,
                                size: 15,
                                color: context.look.navy,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                place!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: context.look.ink,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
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
                              ? context.look.navy
                              : context.look.soft,
                        )
                      : Icon(Icons.chevron_right, color: context.look.soft),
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
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}

/// Stay or food: leave it out (staying with friends, eating at a
/// relative's), or count the traveller's own budget. There are no
/// ready-made prices - what a stay or a meal costs differs too much from
/// one place, and one traveller, to the next.
class BudgetChoice extends StatelessWidget {
  const BudgetChoice({
    super.key,
    required this.noneLabel,
    required this.budget,
    required this.unit,
    required this.perPerson,
    required this.onNone,
    required this.onBudget,
  });

  final String noneLabel;

  /// What they typed, or null when it's left out.
  final int? budget;

  /// What the budget is for: "a night, one room".
  final String unit;

  /// The budget worked out per person for the whole trip, when set.
  final double? perPerson;
  final VoidCallback onNone;
  final VoidCallback onBudget;

  @override
  Widget build(BuildContext context) {
    final set = budget != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _ChoiceTile(
            title: noneLabel,
            detail: "₹0",
            selected: !set,
            onTap: onNone,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: _ChoiceTile(
            title: set ? "${formatRupees(budget!)} $unit" : "Enter your budget",
            detail: set
                ? "${formatRupees(perPerson ?? 0)} per person · tap to change"
                : unit,
            icon: set ? Icons.edit_outlined : Icons.add,
            selected: set,
            onTap: onBudget,
          ),
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.look.wash : context.look.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? context.look.navy : context.look.rule,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: context.look.navy),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: selected ? context.look.navy : context.look.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        color: selected ? context.look.navy : context.look.soft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for a budget in rupees. Returns it, or null when cancelled or
/// left empty.
class BudgetDialog extends StatefulWidget {
  const BudgetDialog({
    super.key,
    required this.title,
    required this.hint,
    this.current,
  });

  final String title;
  final String hint;
  final int? current;

  static Future<int?> show(
    BuildContext context, {
    required String title,
    required String hint,
    int? current,
  }) {
    return showDialog<int>(
      context: context,
      builder: (_) => BudgetDialog(title: title, hint: hint, current: current),
    );
  }

  @override
  State<BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<BudgetDialog> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.current == null ? "" : "${widget.current}",
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _done() {
    final value = int.tryParse(_amount.text.trim());
    Navigator.pop(context, value != null && value > 0 ? value : null);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key("budget-amount"),
        controller: _amount,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        decoration: InputDecoration(
          prefixText: "₹ ",
          helperText: widget.hint,
          helperMaxLines: 2,
        ),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Cancel"),
        ),
        TextButton(onPressed: _done, child: const Text("Save")),
      ],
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
        color: selected ? context.look.wash : context.look.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => onChanged(!selected),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 8, 14, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? context.look.navy : context.look.rule,
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (v) => onChanged(v ?? false),
                ),
                Icon(icon, size: 20, color: context.look.navy),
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
                          color: context.look.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.look.soft,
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
                        ? context.look.success
                        : context.look.ink,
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
    this.open = false,
  });

  final double perPerson;
  final int travellers;

  /// Open to all: [perPerson] is what each pays if all [travellers] go.
  final bool open;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [context.look.brand, context.look.brandSoft],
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
                        fontSize: 11,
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
                              style: const TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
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
              if (open)
                Text(
                  "if all $travellers go",
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                )
              else if (travellers > 1)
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
