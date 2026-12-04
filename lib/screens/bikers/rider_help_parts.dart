import 'package:flutter/material.dart';

import '../../services/launch_service.dart';
import '../../services/nearby_service.dart';
import '../../services/rider_help_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Pieces the rider help screens share (find_help_screen.dart,
/// help_rider_screen.dart, ride_card.dart).

IconData problemIcon(HelpProblem problem) => switch (problem) {
  HelpProblem.petrol => Icons.local_gas_station_rounded,
  HelpProblem.repair => Icons.build_rounded,
  HelpProblem.trouble => Icons.warning_amber_rounded,
};

/// "needs petrol", "has a puncture or breakdown", "is in trouble".
String problemNeeds(HelpProblem problem) => switch (problem) {
  HelpProblem.petrol => "needs petrol",
  HelpProblem.repair => "has a puncture or breakdown",
  HelpProblem.trouble => "is in trouble",
};

/// "just now", "4 min ago", "2 hours ago".
String helpAgo(DateTime at, {DateTime? now}) {
  final gone = (now ?? DateTime.now()).difference(at);

  if (gone.inSeconds < 60) return "just now";
  if (gone.inMinutes < 60) return "${gone.inMinutes} min ago";

  final hours = gone.inHours;
  return "$hours hour${hours == 1 ? "" : "s"} ago";
}

/// A note in a soft band: an icon and a line or two.
class HelpNote extends StatelessWidget {
  const HelpNote({
    super.key,
    required this.icon,
    required this.text,
    this.color,
    this.margin = EdgeInsets.zero,
  });

  final IconData icon;
  final String text;

  /// Danger for trouble, gold for a waiting alert; the page's wash if null.
  final Color? color;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final tint = color;

    return Container(
      margin: margin,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: tint == null
            ? l.wash
            : tint.withValues(alpha: l.isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: tint ?? l.navy),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, height: 1.45, color: l.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the rider wrote, as they wrote it.
class HelpQuote extends StatelessWidget {
  const HelpQuote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: BoxDecoration(
        color: l.raised,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        "“$text”",
        style: TextStyle(
          fontSize: 14,
          height: 1.4,
          fontStyle: FontStyle.italic,
          color: l.ink,
        ),
      ),
    );
  }
}

/// Call 112, or message your emergency contacts - for Trouble, at the
/// top, before anything else.
class HelpEmergencyBox extends StatelessWidget {
  const HelpEmergencyBox({super.key, required this.onMessageContacts});

  final VoidCallback onMessageContacts;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: l.danger.withValues(alpha: l.isDark ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: l.danger.withValues(alpha: l.isDark ? 0.35 : 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Hurt, or not safe? Call 112 first - police, fire and "
            "ambulance, anywhere in India.",
            style: TextStyle(fontSize: 13.5, height: 1.45, color: l.ink),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => LaunchService.call("112"),
            style: ElevatedButton.styleFrom(
              backgroundColor: l.danger,
              foregroundColor: l.isDark ? l.canvas : Colors.white,
              minimumSize: const Size(0, 48),
            ),
            icon: const Icon(Icons.call, size: 18),
            label: const Text("Call 112"),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: onMessageContacts,
            icon: const Icon(Icons.sms_outlined, size: 18),
            label: const Text("Message my emergency contacts"),
          ),
        ],
      ),
    );
  }
}

/// Petrol pumps, repair shops, or police and hospitals near a point:
/// nearest first, three shown and the rest a tap away, each with Call
/// (when the map has a number) and Directions.
class HelpPlaces extends StatefulWidget {
  const HelpPlaces({
    super.key,
    required this.problem,
    required this.lat,
    required this.lng,
    this.titled = true,
    this.everything = false,
  });

  final HelpProblem problem;
  final double lat;
  final double lng;

  /// "Petrol pumps near you" above the list. Off where the screen says
  /// it already (Bikers > Garages).
  final bool titled;

  /// Every place at once, not three and Show all.
  final bool everything;

  /// Tests give the list themselves.
  @visibleForTesting
  static Future<NearbyResult?> Function(
    String category,
    double lat,
    double lng,
  )?
  debugLoad;

  @override
  State<HelpPlaces> createState() => _HelpPlacesState();
}

class _HelpPlacesState extends State<HelpPlaces> {
  NearbyResult? _result;
  bool _loading = true;
  bool _all = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(HelpPlaces old) {
    super.didUpdateWidget(old);

    if (old.problem != widget.problem ||
        metresBetween(old.lat, old.lng, widget.lat, widget.lng) > 500) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _all = widget.everything;
    });

    final category = widget.problem.nearby;
    final load = HelpPlaces.debugLoad;
    final result = load != null
        ? await load(category, widget.lat, widget.lng)
        : await NearbyService.fetch(
            lat: widget.lat,
            lng: widget.lng,
            category: category,
          );

    if (!mounted) return;

    setState(() {
      _result = result;
      _loading = false;
    });
  }

  String get _title => switch (widget.problem) {
    HelpProblem.petrol => "Petrol pumps near you",
    HelpProblem.repair => "Repair and puncture shops near you",
    HelpProblem.trouble => "Police and hospitals near you",
  };

  /// What to search Google Maps for when our own list can't help.
  String get _search => switch (widget.problem) {
    HelpProblem.petrol => "petrol pump",
    HelpProblem.repair => "bike repair puncture shop",
    HelpProblem.trouble => "hospital",
  };

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final places = _result?.places ?? const <LivePlace>[];
    final shown = _all ? places : places.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.titled)
          LookSection(
            title: _title,
            size: 20,
            padding: const EdgeInsets.only(top: 22, bottom: 12),
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (places.isEmpty)
          HelpNote(
            icon: Icons.map_outlined,
            text: _result == null
                ? "Couldn't load them just now. Google Maps can search "
                      "around you."
                : "None are on the map within 15 km. Google Maps may know "
                      "more.",
          )
        else
          for (final p in shown) _tile(context, p),
        if (!_loading && places.length > 3 && !_all)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              child: Text("Show all ${places.length}"),
            ),
          ),
        if (!_loading && (places.isEmpty || _all))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => LaunchService.searchNear(
                _search,
                lat: widget.lat,
                lng: widget.lng,
              ),
              icon: Icon(Icons.open_in_new, size: 16, color: l.navy),
              label: const Text("Search on Google Maps"),
            ),
          ),
        // The map's licence asks for its credit wherever its places show.
        if (!_loading && places.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              "Map data ${_result?.attribution ?? "© OpenStreetMap contributors"}",
              style: TextStyle(fontSize: 11.5, color: l.soft),
            ),
          ),
      ],
    );
  }

  Widget _tile(BuildContext context, LivePlace p) {
    final l = context.look;
    final emergency = widget.problem == HelpProblem.trouble;
    final colour = emergency ? l.danger : l.navy;

    return LookCard(
      margin: const EdgeInsets.only(bottom: 10),
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: emergency
                ? l.danger.withValues(alpha: l.isDark ? 0.18 : 0.10)
                : l.wash,
            child: Icon(_iconFor(p.kind), size: 21, color: colour),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: l.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    if (p.kind != p.name) p.kind,
                    p.distanceLabel,
                    if (p.openingHours != null) p.openingHours!,
                  ].join(" · "),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: l.soft),
                ),
              ],
            ),
          ),
          if (p.dialable != null)
            IconButton(
              tooltip: "Call",
              onPressed: () => LaunchService.call(p.dialable),
              icon: Icon(Icons.call_outlined, color: colour),
            ),
          IconButton(
            tooltip: "Directions",
            onPressed: () => LaunchService.directionsTo(lat: p.lat, lng: p.lng),
            icon: Icon(Icons.directions, color: l.navy),
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(String kind) {
    final k = kind.toLowerCase();
    if (k.contains("petrol") || k.contains("fuel")) {
      return Icons.local_gas_station_rounded;
    }
    if (k.contains("tyre") || k.contains("puncture")) return Icons.tire_repair;
    if (k.contains("repair") || k.contains("mechanic") || k.contains("bike")) {
      return Icons.build_rounded;
    }
    if (k.contains("police")) return Icons.local_police_outlined;
    if (k.contains("hospital") || k.contains("clinic")) {
      return Icons.local_hospital_outlined;
    }
    if (k.contains("pharmacy")) return Icons.local_pharmacy_outlined;
    if (k.contains("fire")) return Icons.fire_truck_outlined;
    return Icons.place_outlined;
  }
}

/// The chat between a rider and the one coming: their messages, a few
/// one-tap lines, and a box to write.
class HelpChat extends StatefulWidget {
  const HelpChat({
    super.key,
    required this.messages,
    required this.otherName,
    required this.onSend,
    this.quickLines = const [],
  });

  final List<HelpMessage> messages;
  final String otherName;

  /// Sends; true when it went.
  final Future<bool> Function(String text) onSend;

  /// One-tap lines: "On my way", "Which side of the road?".
  final List<String> quickLines;

  @override
  State<HelpChat> createState() => _HelpChatState();
}

class _HelpChatState extends State<HelpChat> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final body = text.trim();
    if (body.isEmpty || _sending) return;

    setState(() => _sending = true);
    final sent = await widget.onSend(body);
    if (!mounted) return;

    setState(() => _sending = false);
    if (sent && body == _text.text.trim()) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final said = widget.messages.map((m) => m.body).toSet();
    final quick = widget.quickLines.where((q) => !said.contains(q)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CapsLabel("Chat with ${widget.otherName}"),
        const SizedBox(height: 8),
        if (widget.messages.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              "Only the two of you see this, while it's on.",
              style: TextStyle(fontSize: 12.5, color: l.soft),
            ),
          ),
        for (final m in widget.messages) _bubble(context, m),
        if (quick.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in quick)
                  ActionChip(
                    label: Text(q),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: l.navy,
                    ),
                    side: BorderSide(color: l.rule),
                    backgroundColor: l.wash,
                    onPressed: _sending ? null : () => _send(q),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                maxLength: 300,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: _send,
                decoration: InputDecoration(
                  hintText: "Write to ${widget.otherName}",
                  counterText: "",
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: "Send",
              // The app's icon colour is ink: on navy it was all but gone.
              style: IconButton.styleFrom(
                backgroundColor: l.navy,
                foregroundColor: l.onNavy,
                disabledBackgroundColor: l.raised,
                disabledForegroundColor: l.faint,
              ),
              onPressed: _sending ? null : () => _send(_text.text),
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded, size: 20),
            ),
          ],
        ),
      ],
    );
  }

  Widget _bubble(BuildContext context, HelpMessage m) {
    final l = context.look;

    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: m.mine ? l.navy : l.raised,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(m.mine ? 16 : 4),
            bottomRight: Radius.circular(m.mine ? 4 : 16),
          ),
        ),
        child: Text(
          m.body,
          style: TextStyle(
            fontSize: 14,
            height: 1.35,
            color: m.mine ? l.onNavy : l.ink,
          ),
        ),
      ),
    );
  }
}

/// The other rider, in a line: photo, name, Verified tick, and a line
/// under it ("About 3 km away · updated 1 min ago").
class HelpPersonRow extends StatelessWidget {
  const HelpPersonRow({
    super.key,
    required this.person,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final HelpPerson person;
  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Row(
      children: [
        LookAvatar(name: person.name, photo: person.photo, radius: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(19, color: l.ink, height: 1.2),
                    ),
                  ),
                  if (person.verified) ...[
                    const SizedBox(width: 5),
                    Icon(Icons.verified, size: 17, color: l.success),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(fontSize: 13, height: 1.35, color: l.soft),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
