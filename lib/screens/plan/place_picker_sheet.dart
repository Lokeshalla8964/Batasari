import 'package:flutter/material.dart';

import '../../data/day_activities.dart';
import '../../models/day_plan_model.dart';
import '../../services/launch_service.dart';
import '../../services/nearby_service.dart';
import '../../theme/look.dart';

/// "Pick a place" for one stop of a day plan (Lokesh, 19 Oct 2026: "not
/// only one item... we will get multiple, based on that the user will
/// choose"): every real place nearby that fits the activity, each with
/// its own website or WhatsApp to book, from Near you's lists.
///
/// Websites show only for lists the server checks link by link (Fun and
/// Town); a place without a link just has none. The traveller can also
/// type a place, or keep the stop without one.
///
/// Answers the stop with its place, or null when closed.
Future<DayStop?> showPlacePicker(
  BuildContext context, {
  required DayStop stop,

  /// Where to look: the stop before this one, or the plan's city.
  required double lat,
  required double lng,
  required String near,
}) {
  return showModalBottomSheet<DayStop>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.look.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _PlacePicker(stop: stop, lat: lat, lng: lng, near: near),
  );
}

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({
    required this.stop,
    required this.lat,
    required this.lng,
    required this.near,
  });

  final DayStop stop;
  final double lat;
  final double lng;
  final String near;

  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  List<LivePlace>? _places;
  bool _failed = false;
  String? _chosen;
  final _typed = TextEditingController();

  /// Fun and Town come from the server with each website opened first.
  bool get _checked {
    final c = DayActivities.sources[widget.stop.activity]?.$1;
    return c == "fun" || c == "town";
  }

  @override
  void initState() {
    super.initState();
    _chosen = widget.stop.placeRef;
    _load();
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final source = DayActivities.sources[widget.stop.activity];

    if (source == null) {
      setState(() => _places = const []);
      return;
    }

    await NearbyService.restore();

    // Temples came on 24 Oct 2026; before, Sights carried a few of them.
    final fallback = source.$1 == "temples" ? "sights" : null;

    final kept =
        NearbyService.peek(
          lat: widget.lat,
          lng: widget.lng,
          category: source.$1,
        ) ??
        (fallback == null
            ? null
            : NearbyService.peek(
                lat: widget.lat,
                lng: widget.lng,
                category: fallback,
              ));
    if (kept != null && mounted) {
      setState(
        () => _places = DayActivities.placesFor(
          widget.stop.activity,
          kept.places,
        ),
      );
    }

    if (kept != null &&
        NearbyService.isFresh(
          lat: widget.lat,
          lng: widget.lng,
          category: source.$1,
        )) {
      return;
    }

    var result = await NearbyService.fetch(
      lat: widget.lat,
      lng: widget.lng,
      category: source.$1,
    );

    // A server without the Temples list yet says no: Sights' temples.
    if (result == null && fallback != null && mounted) {
      result = await NearbyService.fetch(
        lat: widget.lat,
        lng: widget.lng,
        category: fallback,
      );
    }

    if (!mounted) return;

    setState(() {
      if (result != null) {
        _places = DayActivities.placesFor(widget.stop.activity, result.places);
      } else if (_places == null) {
        _failed = true;
        _places = const [];
      }
    });
  }

  void _pick(LivePlace p) {
    Navigator.pop(
      context,
      widget.stop.copyWith(
        placeName: p.name,
        placeLat: p.lat,
        placeLng: p.lng,
        placeRef:
            RegExp(r"^((node|way|relation)/\d+|wikidata/Q\d+)$").hasMatch(p.id)
            ? p.id
            : null,
      ),
    );
  }

  void _pickTyped() {
    final name = _typed.text.trim();
    if (name.isEmpty) return;

    Navigator.pop(
      context,
      widget.stop.copyWith(clearPlace: true).copyWith(placeName: name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final media = MediaQuery.of(context);
    final places = _places;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: media.size.height * 0.86,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 42,
                height: 5,
                decoration: BoxDecoration(
                  color: l.rule,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Text(
                widget.stop.activity.toUpperCase(),
                style: TextStyle(
                  fontSize: 11.5,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w600,
                  color: l.accent,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text("Pick a place", style: LookText.heading(26)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                places == null
                    ? "Looking near ${widget.near}…"
                    : places.isEmpty
                    ? (_failed
                          ? "The map is busy right now. Type the place below, or try again in a bit."
                          : "None found near ${widget.near} on the map. Type the place below.")
                    : "${places.length} near ${widget.near}. "
                          "${_checked ? "Open their website or WhatsApp to check and book." : "Tap one for your day."}",
                style: LookText.hint(size: 14, color: l.soft),
              ),
            ),
            Expanded(
              // While the list is on its way the place can still be typed
              // (Lokesh, 24 Oct 2026: "pick a place was also slow").
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                children: [
                  if (places == null)
                    for (var i = 0; i < 4; i++) _placeholderRow()
                  else
                    for (final p in places.take(30)) _row(p),
                  const SizedBox(height: 14),
                  _typeRow(),
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton(
                      onPressed: () => Navigator.pop(
                        context,
                        widget.stop.copyWith(clearPlace: true),
                      ),
                      child: const Text("No place - just the activity"),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Links are each place's own - you book and pay them "
                    "directly. Batasari takes no money.",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: l.soft),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(LivePlace p) {
    final l = context.look;
    final chosen = _chosen != null && _chosen == p.id;
    final website = _checked ? p.website : null;
    final whatsapp = p.whatsappLink;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: l.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _pick(p),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: chosen ? l.navy : l.rule,
                width: chosen ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  chosen ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: chosen ? l.navy : l.faint,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: l.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          p.kind,
                          p.distanceLabel,
                          if (p.openingHours != null) p.openingHours!,
                        ].join(" · "),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: l.soft),
                      ),
                      if (website != null || whatsapp != null) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (website != null)
                              _pill(
                                Icons.public,
                                p.websiteLabel,
                                l.navy,
                                l.wash,
                                () => LaunchService.openBooking(website),
                              ),
                            if (whatsapp != null)
                              _pill(
                                Icons.chat_outlined,
                                "WhatsApp",
                                const Color(0xFF13804A),
                                const Color(
                                  0xFF13804A,
                                ).withValues(alpha: l.isDark ? 0.22 : 0.10),
                                () => LaunchService.openLink(whatsapp),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(
    IconData icon,
    String label,
    Color fg,
    Color bg,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The shape of a place to come, while the list loads.
  Widget _placeholderRow() {
    return Container(
      height: 64,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: context.look.raised,
        borderRadius: BorderRadius.circular(18),
      ),
    );
  }

  Widget _typeRow() {
    final l = context.look;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
      decoration: BoxDecoration(
        color: l.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: l.rule),
      ),
      child: Row(
        children: [
          Icon(Icons.edit_outlined, size: 18, color: l.soft),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _typed,
              maxLength: 120,
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _pickTyped(),
              decoration: const InputDecoration(
                hintText: "Or type the place",
                counterText: "",
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          TextButton(onPressed: _pickTyped, child: const Text("Use")),
        ],
      ),
    );
  }
}
