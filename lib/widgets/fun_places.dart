import 'package:flutter/material.dart';

import '../screens/plan/day_plan_builder_screen.dart';
import '../services/launch_service.dart';
import '../services/nearby_service.dart';
import '../services/verified_gate.dart';
import '../theme/look.dart';
import 'place_link_pills.dart';

/// Near you > Fun (Lokesh, 19 Oct 2026): everything fun around, in one
/// tab - amusement and water parks, zoos, go-karting, bowling and games,
/// snow and ice, boating - grouped by kind, nearest first. Each place
/// shows its own website or WhatsApp to book with them directly; the
/// server keeps a website only if it opens (backend/nearby.js).
/// Batasari takes no money for any of it.
class FunGroup {
  const FunGroup(this.title, this.kinds, this.icon, this.colours);

  final String title;

  /// The server's kinds in this group (backend/nearby.js, kindOf).
  final List<String> kinds;
  final IconData icon;

  /// The group's picture where a place has no photo: a gradient of its
  /// own, so the kinds tell apart at a glance.
  final List<Color> colours;
}

const List<FunGroup> funGroups = [
  FunGroup(
    "Amusement & water parks",
    ["Amusement park", "Water park"],
    Icons.attractions_outlined,
    [Color(0xFFD9412B), Color(0xFFF08A3C)],
  ),
  FunGroup(
    "Zoos & wildlife",
    ["Zoo", "Aquarium"],
    Icons.pets_outlined,
    [Color(0xFF1F7A55), Color(0xFF6CBF7A)],
  ),
  FunGroup(
    "Go-karting",
    ["Go-karting"],
    Icons.sports_motorsports_outlined,
    [Color(0xFFC07F17), Color(0xFFE8B44A)],
  ),
  FunGroup(
    "Bowling & games",
    [
      "Bowling",
      "Gaming zone",
      "Escape room",
      "Mini golf",
      "Trampoline park",
      "Paintball",
    ],
    Icons.sports_esports_outlined,
    [Color(0xFF02204D), Color(0xFF3C6BB0)],
  ),
  FunGroup(
    "Snow & ice",
    ["Snow & ice"],
    Icons.ac_unit,
    [Color(0xFF0F7A8A), Color(0xFF4FC0C9)],
  ),
  FunGroup(
    "Boating",
    ["Boating"],
    Icons.rowing,
    [Color(0xFF6B3FA0), Color(0xFFB07AD9)],
  ),
];

/// The group a place's kind belongs to - games for anything unexpected.
FunGroup funGroupOf(String kind) => funGroups.firstWhere(
  (g) => g.kinds.contains(kind),
  orElse: () => funGroups[3],
);

/// What a day out planned from this place is about, as Plan a day out
/// words it (CompanionTrip.activities).
String funActivityOf(String kind) => switch (kind) {
  "Amusement park" || "Water park" => "Amusement or water park",
  "Go-karting" => "Go-karting",
  "Bowling" ||
  "Gaming zone" ||
  "Escape room" ||
  "Mini golf" ||
  "Trampoline park" ||
  "Paintball" => "Bowling or gaming",
  "Boating" => "Park or lake",
  "Zoo" || "Aquarium" => "Local sightseeing",
  _ => "Something else",
};

/// The Fun tab's list: kinds as chips; "All" shows each kind as a row of
/// cards, a kind on its own shows its places one under another.
class FunPlacesView extends StatefulWidget {
  const FunPlacesView({
    super.key,
    required this.places,
    required this.attribution,
  });

  final List<LivePlace> places;
  final String attribution;

  @override
  State<FunPlacesView> createState() => _FunPlacesViewState();
}

class _FunPlacesViewState extends State<FunPlacesView> {
  /// The kind picked from the chips; null for All.
  FunGroup? _group;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final byGroup = <FunGroup, List<LivePlace>>{};

    for (final p in widget.places) {
      (byGroup[funGroupOf(p.kind)] ??= []).add(p);
    }

    for (final list in byGroup.values) {
      list.sort((a, b) => a.distanceM.compareTo(b.distanceM));
    }

    final groups = [
      for (final g in funGroups)
        if (byGroup[g]?.isNotEmpty ?? false) g,
    ];
    final chosen = groups.contains(_group) ? _group : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 28),
      children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              _chip("All", chosen == null, () => _pick(null)),
              for (final g in groups)
                _chip(g.title, chosen == g, () => _pick(g)),
            ],
          ),
        ),
        if (chosen == null)
          for (final g in groups) ..._section(g, byGroup[g]!)
        else
          for (final p in byGroup[chosen]!)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: _FunRow(place: p),
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Text(
            "Links are each place's own - you book and pay them directly. "
            "Batasari takes no money.",
            style: TextStyle(fontSize: 12, height: 1.4, color: l.soft),
          ),
        ),
        // ODbL: the credit wherever the map's data is shown.
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Text(
            "Map data ${widget.attribution}",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: l.soft),
          ),
        ),
      ],
    );
  }

  /// A key per chip, so a kind picked from "See all" scrolls its chip
  /// into view.
  final Map<String, GlobalKey> _chipKeys = {};

  void _pick(FunGroup? g) {
    setState(() => _group = g);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _chipKeys[g?.title ?? "All"]?.currentContext;

      if (chip != null && chip.mounted) {
        Scrollable.ensureVisible(
          chip,
          alignment: 0.4,
          duration: const Duration(milliseconds: 250),
        );
      }
    });
  }

  Widget _chip(String label, bool on, VoidCallback onTap) {
    final l = context.look;

    return Padding(
      key: _chipKeys.putIfAbsent(label, GlobalKey.new),
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        selectedColor: l.accent,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: on ? l.onAccent : l.ink,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }

  List<Widget> _section(FunGroup g, List<LivePlace> places) {
    final l = context.look;

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 6),
        child: Row(
          children: [
            Expanded(child: Text(g.title, style: LookText.heading(19))),
            if (places.length > 2)
              TextButton(
                onPressed: () => _pick(g),
                child: Text(
                  "See all ${places.length}",
                  style: TextStyle(
                    color: l.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
      SizedBox(
        height: 182,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: places.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _FunCard(place: places[i]),
        ),
      ),
    ];
  }
}

/// A gradient with the kind's icon, where a place has no photo.
class _FunPicture extends StatelessWidget {
  const _FunPicture({
    required this.group,
    this.height,
    this.width,
    this.radius = 0,
    this.iconSize = 30,
  });

  final FunGroup group;
  final double? height;
  final double? width;
  final double radius;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: group.colours,
        ),
      ),
      child: Icon(
        group.icon,
        size: iconSize,
        color: Colors.white.withValues(alpha: 0.9),
      ),
    );
  }
}

/// The place's ways to book, as small pills: its booking page, website
/// and WhatsApp - or, with none, Google Maps (Lokesh, 24 Oct 2026: a way
/// to book every place).
class _LinkPills extends StatelessWidget {
  const _LinkPills({required this.place, this.book = false, this.one = false});

  final LivePlace place;

  /// "Book on website" rather than just "Website".
  final bool book;

  /// Only the best of them, for a small card, where one row fits: the
  /// booking page, else the website, else WhatsApp, else Google Maps.
  final bool one;

  @override
  Widget build(BuildContext context) {
    final booking = place.booking;
    final website = one && booking != null ? null : place.website;
    final whatsapp = one && (booking != null || place.website != null)
        ? null
        : place.whatsappLink;

    return PlaceLinkPills(
      name: place.name,
      lat: place.lat,
      lng: place.lng,
      booking: booking,
      website: website,
      websiteLabel: book && place.websiteLabel == "Website"
          ? "Book on website"
          : place.websiteLabel,
      whatsapp: whatsapp,
    );
  }
}

class _FunCard extends StatelessWidget {
  const _FunCard({required this.place});

  final LivePlace place;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final group = funGroupOf(place.kind);

    return SizedBox(
      width: 168,
      child: Material(
        color: l.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        child: InkWell(
          onTap: () => showFunPlaceSheet(context, place),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _FunPicture(group: group, height: 74, width: 168),
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 9, 11, 0),
                child: Text(
                  place.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: l.ink,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 3, 11, 0),
                child: Text(
                  "${place.kind} · ${place.distanceLabel}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: l.soft),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 0, 11, 11),
                child: _LinkPills(place: place, one: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FunRow extends StatelessWidget {
  const _FunRow({required this.place});

  final LivePlace place;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final group = funGroupOf(place.kind);

    return Material(
      color: l.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showFunPlaceSheet(context, place),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _FunPicture(
                group: group,
                height: 84,
                width: 84,
                radius: 14,
                iconSize: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: l.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "${place.kind} · ${place.distanceLabel} from you",
                      style: TextStyle(fontSize: 12, color: l.soft),
                    ),
                    const SizedBox(height: 8),
                    _LinkPills(place: place, book: true),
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

/// A Fun place up close: its own website and WhatsApp to book with them,
/// directions, and a day out planned there.
Future<void> showFunPlaceSheet(BuildContext context, LivePlace place) {
  final l = context.look;
  final group = funGroupOf(place.kind);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: l.surface,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheet) {
      final booking = place.booking;
      final website = place.website;
      final whatsapp = place.whatsappLink;

      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FunPicture(group: group, height: 130, iconSize: 54),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "${place.kind} · ${place.distanceLabel} from you"
                        .toUpperCase(),
                    style: TextStyle(
                      fontSize: 11.5,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w600,
                      color: l.accent,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(place.name, style: LookText.heading(26)),
                  if (place.openingHours != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      "Hours: ${place.openingHours}",
                      style: TextStyle(fontSize: 13, color: l.soft),
                    ),
                  ],
                  const SizedBox(height: 18),
                  // Its official booking page, from Batasari's checked
                  // list - HMDA's parks.
                  if (booking != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: l.accent,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => LaunchService.openBooking(booking),
                        icon: const Icon(
                          Icons.confirmation_number_outlined,
                          size: 18,
                        ),
                        label: Text(
                          place.bookingBy == null
                              ? "Book tickets"
                              : "Book tickets on ${place.bookingBy}'s site",
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (website != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => LaunchService.openBooking(website),
                        icon: const Icon(Icons.public, size: 18),
                        label: Text(
                          place.websiteLabel == "Website"
                              ? "Book on their website"
                              : "Their ${place.websiteLabel}",
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (whatsapp != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1F9D55),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => LaunchService.openLink(whatsapp),
                        icon: const Icon(Icons.chat_outlined, size: 18),
                        label: const Text("WhatsApp them"),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _planHere(sheet, place),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text("Plan a day out here"),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => LaunchService.directionsTo(
                        lat: place.lat,
                        lng: place.lng,
                      ),
                      icon: const Icon(Icons.directions, size: 18),
                      label: const Text("Directions"),
                    ),
                  ),
                  // No link of its own: Google Maps has its phone and
                  // timings, and often booking.
                  if (booking == null &&
                      website == null &&
                      whatsapp == null) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => LaunchService.placeOnMaps(
                          place.name,
                          lat: place.lat,
                          lng: place.lng,
                        ),
                        icon: const Icon(Icons.map_outlined, size: 18),
                        label: const Text("Call or book on Google Maps"),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    booking != null || website != null || whatsapp != null
                        ? "These links are the place's own. You book and pay "
                              "them directly - Batasari takes no money."
                        : "No booking page, website or WhatsApp for this "
                              "place on the map yet - Google Maps has its "
                              "phone and timings.",
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: l.soft,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Plan a day out at this place: meeting there, the activity picked.
Future<void> _planHere(BuildContext sheet, LivePlace place) async {
  final navigator = Navigator.of(sheet);
  navigator.pop();

  final context = navigator.context;

  if (!await VerifiedGate.ensureVerified(context) || !context.mounted) return;

  await openPlanADayOut(
    context,
    activity: funActivityOf(place.kind),
    place: place,
  );
}
