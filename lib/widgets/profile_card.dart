import 'package:flutter/material.dart';

import '../models/profile_basics.dart';
import '../services/about_service.dart';
import '../services/connect_service.dart';
import '../theme/look.dart';
import '../theme/place_colours.dart';
import 'network_photo.dart';
import 'photo_viewer.dart';

/// What the profile card was closed with, for the list that opened it.
enum ProfileCardChoice { message, profile }

/// A connection's profile as a card that pops up from where they were
/// tapped (Lokesh, 22 Oct 2026: "show the profile card of theirs which
/// opens as pop up card with animation"): their photo - tap it to see it
/// big - their name, where they're from, a line about them and where
/// they're heading, with Message and their full profile.
///
/// [from] is where the person was tapped on screen: the card grows out
/// of it.
Future<ProfileCardChoice?> showProfileCard(
  BuildContext context, {
  required ConnectPerson person,
  Rect? from,
}) {
  final size = MediaQuery.sizeOf(context);
  final origin = from == null
      ? Alignment.center
      : Alignment(
          (from.center.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
          (from.center.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
        );

  return showGeneralDialog<ProfileCardChoice>(
    context: context,
    barrierDismissible: true,
    barrierLabel: "Close",
    barrierColor: const Color(0x9902122D),
    transitionDuration: const Duration(milliseconds: 340),
    pageBuilder: (_, _, _) => _ProfileCard(person: person),
    transitionBuilder: (_, animation, _, child) {
      // Grows out of the row that was tapped with a little spring, and
      // fades in; back the same way.
      final grow = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      final fade = CurvedAnimation(
        parent: animation,
        curve: const Interval(0, 0.6, curve: Curves.easeOut),
      );

      return FadeTransition(
        opacity: fade,
        child: ScaleTransition(
          alignment: origin,
          scale: Tween<double>(begin: 0.3, end: 1).animate(grow),
          child: child,
        ),
      );
    },
  );
}

class _ProfileCard extends StatefulWidget {
  const _ProfileCard({required this.person});

  final ConnectPerson person;

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  TravellerAbout? _about;

  ConnectPerson get p => widget.person;

  @override
  void initState() {
    super.initState();
    AboutService.fetch(p.id).then((about) {
      if (mounted) setState(() => _about = about);
    });
  }

  String get _initials {
    final parts = p.name.trim().split(RegExp(r"\s+"));
    if (parts.isEmpty || parts.first.isEmpty) return "?";
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : ""))
        .toUpperCase();
  }

  Widget _photo() {
    final l = context.look;
    const radius = 54.0;
    final url = p.photo;

    final Widget face = url != null
        ? NetworkPhoto(
            url: url,
            height: radius * 2,
            width: radius * 2,
            radius: radius,
            fallbackIcon: Icons.person,
          )
        : CircleAvatar(
            radius: radius,
            backgroundColor: placeColour(p.name),
            foregroundColor: Colors.white,
            child: Text(_initials, style: LookText.heading(38)),
          );

    final framed = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: l.surface,
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: face,
    );

    if (url == null) return framed;

    // No hover hint: on the website it covered their name.
    return Semantics(
      label: "See ${p.name}'s photo",
      button: true,
      child: GestureDetector(
        onTap: () => showPhotoViewer(context, url: url, title: p.name),
        child: MouseRegion(cursor: SystemMouseCursors.zoomIn, child: framed),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final about = _about;
    final age = p.age ?? about?.age;
    final city = p.homeCity ?? about?.homeCity;

    final line = [
      ?Gender.label(p.gender ?? about?.gender),
      ?city,
      if (age != null) "$age",
    ].join(" · ");

    final going = p.headingTo?.trim().isNotEmpty == true
        ? "Going to ${p.headingTo!.trim()}"
        : null;

    final facts = <(IconData, String)>[
      if (about?.occupation != null) (Icons.work_outline, about!.occupation!),
      if (about?.languages != null)
        (Icons.translate, "Speaks ${about!.languages!}"),
      if (about?.travelInterests != null)
        (Icons.favorite_border, about!.travelInterests!),
      if ((about?.wouldTravelAgain ?? 0) > 0)
        (
          Icons.thumb_up_alt_outlined,
          about!.wouldTravelAgain == 1
              ? "1 would travel with them again"
              : "${about.wouldTravelAgain} would travel with them again",
        ),
    ];

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Material(
              color: l.surface,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Their colour behind the photo, the photo on top.
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          height: 92,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                placeColour(p.name),
                                placeColour(p.name).withValues(alpha: 0.7),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: IconButton(
                            tooltip: "Close",
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close, color: Colors.white),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 34),
                          child: Center(child: _photo()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              p.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: LookText.heading(28, color: l.ink),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.verified, size: 20, color: l.success),
                        ],
                      ),
                    ),
                    if (line.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        line,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: l.soft),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: l.success.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle,
                              size: 14,
                              color: l.success,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              "Connected",
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: l.success,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (about?.bio != null) ...[
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        child: Text(
                          "“${about!.bio!}”",
                          textAlign: TextAlign.center,
                          style: LookText.hint(size: 15.5, color: l.ink),
                        ),
                      ),
                    ],
                    if (going != null || facts.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (going != null)
                              _fact(Icons.flight_takeoff, going, accent: true),
                            for (final (icon, text) in facts) _fact(icon, text),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            Navigator.pop(context, ProfileCardChoice.message),
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: Text("Message ${p.name.split(" ").first}"),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                      child: OutlinedButton(
                        onPressed: () =>
                            Navigator.pop(context, ProfileCardChoice.profile),
                        child: const Text("See full profile"),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fact(IconData icon, String text, {bool accent = false}) {
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: accent ? l.accent : l.navy),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                fontWeight: accent ? FontWeight.w600 : FontWeight.w400,
                color: accent ? l.accent : l.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
