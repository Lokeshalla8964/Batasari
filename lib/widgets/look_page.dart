import 'package:flutter/material.dart';

import '../theme/look.dart';
import 'network_photo.dart';
import '../theme/place_colours.dart';
import 'look_widgets.dart';

/// The Colour Editorial look's building blocks for inner pages - the
/// screens opened from a tab (theme/look.dart, look_widgets.dart): round
/// buttons in place of a title band, facts in small capitals, rows in
/// grouped cards, figures in the serif, and an empty state.

/// A round button on the page or over a photo: a white circle on a soft
/// shadow (a hairline in dark). Back, share and menus on inner pages,
/// like the bell on Home.
class LookRoundButton extends StatelessWidget {
  const LookRoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 44,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      onTap: onPressed,
      child: Tooltip(
        message: tooltip,
        // The shadow is drawn outside the ripple's circle, so nothing
        // clips it to a square.
        child: DecoratedBox(
          decoration: lookRoundDecoration(l),
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox.square(
                dimension: size,
                child: Icon(icon, size: 21, color: l.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The paint of a [LookRoundButton]: a tighter shadow than a card's, so
/// it stays inside the bar it sits in.
BoxDecoration lookRoundDecoration(Look l) => BoxDecoration(
  color: l.surface,
  shape: BoxShape.circle,
  boxShadow: l.isDark
      ? null
      : const [
          BoxShadow(
            color: Color(0x1F0E1726),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
  border: l.isDark ? Border.all(color: l.rule) : null,
);

/// A [PopupMenuButton]'s style that makes it a [LookRoundButton].
ButtonStyle lookRoundMenuStyle(Look l) => IconButton.styleFrom(
  backgroundColor: l.surface,
  foregroundColor: l.ink,
  fixedSize: const Size.square(44),
  minimumSize: const Size.square(44),
  elevation: l.isDark ? 0 : 3,
  shadowColor: const Color(0x330E1726),
  shape: CircleBorder(
    side: l.isDark ? BorderSide(color: l.rule) : BorderSide.none,
  ),
);

/// Back, as a [LookRoundButton].
class LookBackButton extends StatelessWidget {
  const LookBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return LookRoundButton(
      icon: Icons.arrow_back_rounded,
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => Navigator.maybePop(context),
    );
  }
}

/// An inner page's bar: a round Back button and round actions on the
/// page itself - no white band. The page's own serif heading carries the
/// title; [title] is for pages without one. Over a photo, set
/// [transparent] (with the Scaffold's extendBodyBehindAppBar).
class LookBar extends StatelessWidget implements PreferredSizeWidget {
  const LookBar({
    super.key,
    this.title,
    this.actions = const [],
    this.transparent = false,
  });

  final String? title;
  final List<Widget> actions;
  final bool transparent;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;

    return AppBar(
      toolbarHeight: 64,
      automaticallyImplyLeading: false,
      leadingWidth: canPop ? 68 : 0,
      leading: canPop
          ? const Padding(
              padding: EdgeInsets.only(left: 16),
              child: Center(child: LookBackButton()),
            )
          : null,
      titleSpacing: canPop ? 4 : 20,
      title: title == null
          ? null
          : Text(title!, style: LookText.heading(21, color: l.ink)),
      backgroundColor: transparent ? Colors.transparent : l.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      actions: [
        for (final a in actions)
          Padding(padding: const EdgeInsets.only(left: 10), child: a),
        const SizedBox(width: 16),
      ],
    );
  }
}

/// A fact on a detail page: a small-capitals label over its value -
/// "WHEN" over "Sun 18 Oct to Mon 19 Oct" - with an optional icon in a
/// soft circle and a softer line under it.
class LookFact extends StatelessWidget {
  const LookFact({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.note,
  });

  final String label;
  final String value;
  final IconData? icon;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: l.wash, shape: BoxShape.circle),
            child: Icon(icon, size: 19, color: l.navy),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CapsLabel(label),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: l.ink,
                ),
              ),
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(
                  note!,
                  style: TextStyle(fontSize: 13, height: 1.35, color: l.soft),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One row of a [LookRowGroup]: an icon in a soft circle, a title, an
/// optional line under it, and a chevron when it opens something.
class LookRow extends StatelessWidget {
  const LookRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// The icon's own colour - gold for Premium. Navy when not set.
  final Color? iconColor;

  /// In place of the chevron: a switch, a value.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Log out, delete: the danger colour, no chevron.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final tint = danger ? l.danger : (iconColor ?? l.navy);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            if (icon != null) ...[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: l.isDark ? 0.16 : 0.09),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: tint),
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: danger ? l.danger : l.ink,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: l.soft,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              trailing!,
            ] else if (onTap != null && !danger) ...[
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 22, color: l.faint),
            ],
          ],
        ),
      ),
    );
  }
}

/// Rows in one card with a hairline between each: a settings group.
class LookRowGroup extends StatelessWidget {
  const LookRowGroup({super.key, required this.children, this.margin});

  final List<Widget> children;
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final rows = <Widget>[];

    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Divider(height: 1, indent: 70, endIndent: 16, color: l.rule));
      }
      rows.add(children[i]);
    }

    return LookCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      margin: margin ?? EdgeInsets.zero,
      child: Column(children: rows),
    );
  }
}

/// A figure set like a magazine's: "12" in the serif over its
/// small-capitals label.
class LookStat extends StatelessWidget {
  const LookStat({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Semantics(
      label: "$value $label",
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: LookText.heading(34, color: l.ink, height: 1)),
          const SizedBox(height: 6),
          CapsLabel(label),
        ],
      ),
    );
  }
}

/// Nothing here yet: an icon in a soft circle, a serif line, an italic
/// hint and an optional way forward.
class LookEmpty extends StatelessWidget {
  const LookEmpty({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(color: l.wash, shape: BoxShape.circle),
            child: Icon(icon, size: 34, color: l.navy),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: LookText.heading(24, color: l.ink),
          ),
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: LookText.hint(color: l.soft),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 22), action!],
        ],
      ),
    );
  }
}

/// Someone's photo, or their initial in the serif on their own deep
/// colour - the same colour wherever they appear.
class LookAvatar extends StatelessWidget {
  const LookAvatar({
    super.key,
    required this.name,
    this.photo,
    this.radius = 24,
  });

  final String name;
  final String? photo;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = photo?.trim();

    if (url != null && url.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: context.look.raised,
        backgroundImage: sizedNetworkImage(context, url, radius * 2),
      );
    }

    final initial = name.trim().isEmpty
        ? "?"
        : name.trim().characters.first.toUpperCase();

    return CircleAvatar(
      radius: radius,
      backgroundColor: placeColour(name),
      foregroundColor: Colors.white,
      child: Text(initial, style: LookText.heading(radius * 0.82)),
    );
  }
}

/// Tabs as a row of pills, the open one navy - as on Chats. Uses
/// [controller], or the DefaultTabController above it.
class LookPillTabs extends StatelessWidget {
  const LookPillTabs({super.key, required this.tabs, this.controller});

  final List<String> tabs;
  final TabController? controller;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    const text = TextStyle(
      fontFamily: LookText.text,
      fontSize: 14.5,
      fontWeight: FontWeight.w600,
    );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: l.isDark ? l.raised : l.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: l.isDark ? null : l.shadow,
        border: l.isDark ? Border.all(color: l.rule) : null,
      ),
      child: TabBar(
        controller: controller,
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        splashBorderRadius: BorderRadius.circular(999),
        indicator: BoxDecoration(
          color: l.navy,
          borderRadius: BorderRadius.circular(999),
        ),
        labelColor: l.onNavy,
        unselectedLabelColor: l.ink,
        labelStyle: text,
        unselectedLabelStyle: text,
        tabs: [for (final t in tabs) Tab(text: t)],
      ),
    );
  }
}
