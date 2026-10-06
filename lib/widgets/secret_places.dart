import 'package:flutter/material.dart';

import '../screens/nearby/live_nearby_screen.dart';
import '../screens/nearby/share_secret_place_screen.dart';
import '../services/launch_service.dart';
import '../services/secret_place_service.dart';
import 'network_photo.dart';
import '../theme/glass_theme.dart';

/// "Deep water · Slippery rocks" - shown wherever a risky place is.
class _RiskLine extends StatelessWidget {
  const _RiskLine(this.risks, {this.fontSize = 12});

  final List<SecretRisk> risks;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.warning_amber_rounded,
          size: fontSize + 3,
          color: context.glass.gold,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            risks.map((r) => r.label).join(" · "),
            style: TextStyle(
              fontSize: fontSize,
              height: 1.35,
              color: const Color(0xFF8A5A00),
            ),
          ),
        ),
      ],
    );
  }
}

/// One shared place in a list.
class SecretPlaceTile extends StatelessWidget {
  const SecretPlaceTile({super.key, required this.place, this.onChanged});

  final SecretPlace place;

  /// After the place was deleted or reported from its sheet.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.glass.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              showSecretPlaceSheet(context, place, onChanged: onChanged),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                NetworkPhoto(
                  url: place.photoUrl,
                  height: 76,
                  width: 76,
                  radius: 12,
                  fallbackIcon: Icons.landscape_outlined,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: context.glass.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (place.distanceM > 0) place.distanceLabel,
                          "by ${place.authorName}",
                        ].join(" · "),
                        style: TextStyle(
                          fontSize: 12,
                          color: context.glass.ink2,
                        ),
                      ),
                      if (place.hidden && place.isMine) ...[
                        const SizedBox(height: 4),
                        Text(
                          "Hidden after reports - our team will look",
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.glass.danger,
                          ),
                        ),
                      ] else if (place.risks.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _RiskLine(place.risks, fontSize: 11.5),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: context.glass.ink2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Secret places travellers shared around a point, nearest first, with
/// a way to share one. Near you's "Secret places" tab.
class SecretPlacesList extends StatefulWidget {
  const SecretPlacesList({super.key, required this.lat, required this.lng});

  final double lat;
  final double lng;

  @override
  State<SecretPlacesList> createState() => _SecretPlacesListState();
}

class _SecretPlacesListState extends State<SecretPlacesList> {
  List<SecretPlace>? _places;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SecretPlacesList old) {
    super.didUpdateWidget(old);

    if (old.lat != widget.lat || old.lng != widget.lng) _load();
  }

  Future<void> _load() async {
    try {
      final places = await SecretPlaceService.near(
        lat: widget.lat,
        lng: widget.lng,
      );

      if (!mounted) return;

      setState(() {
        _places = places;
        _failed = false;
      });
    } catch (e) {
      debugPrint("SecretPlacesList: $e");
      if (!mounted) return;

      setState(() => _failed = true);
    }
  }

  Future<void> _share() async {
    final shared = await Navigator.push<SecretPlace>(
      context,
      MaterialPageRoute(builder: (_) => const ShareSecretPlaceScreen()),
    );

    if (shared != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    final places = _places;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
        children: [
          _shareCard(),

          const SizedBox(height: 14),

          if (places == null && !_failed)
            for (var i = 0; i < 4; i++)
              Container(
                height: 96,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE9ECF2),
                  borderRadius: BorderRadius.circular(16),
                ),
              )
          else if (_failed && places == null)
            Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Column(
                children: [
                  Text(
                    "Couldn't load secret places.",
                    style: TextStyle(color: context.glass.ink2),
                  ),
                  TextButton(onPressed: _load, child: const Text("Try again")),
                ],
              ),
            )
          else if (places!.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(16, 30, 16, 0),
              child: Text(
                "No secret places shared around here yet. Know one? Share it "
                "from the spot - you'll be the first.",
                textAlign: TextAlign.center,
                style: TextStyle(color: context.glass.ink2, height: 1.45),
              ),
            )
          else ...[
            Text(
              places.length == 1
                  ? "1 place shared by travellers"
                  : "${places.length} places shared by travellers",
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.glass.ink2,
              ),
            ),
            const SizedBox(height: 8),
            for (final p in places) SecretPlaceTile(place: p, onChanged: _load),
          ],
        ],
      ),
    );
  }

  Widget _shareCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.glass.chip,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.glass.chip),
      ),
      child: Row(
        children: [
          Icon(Icons.diamond_outlined, color: context.glass.brand, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "Places locals know, shared by travellers. Know one? Share it "
              "while you're there.",
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: context.glass.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _share,
            style: FilledButton.styleFrom(
              backgroundColor: context.glass.brand,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text("Share"),
          ),
        ],
      ),
    );
  }
}

/// Up to three secret places near a place, for its page, with "See all"
/// opening Near you's Secret places tab around it. Nothing at all when
/// there are none, or before the database has them.
class SecretPlacesNear extends StatefulWidget {
  const SecretPlacesNear({
    super.key,
    required this.placeName,
    required this.lat,
    required this.lng,
  });

  final String placeName;
  final double lat;
  final double lng;

  @override
  State<SecretPlacesNear> createState() => _SecretPlacesNearState();
}

class _SecretPlacesNearState extends State<SecretPlacesNear> {
  List<SecretPlace> _places = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!await SecretPlaceService.available()) return;

    try {
      final places = await SecretPlaceService.near(
        lat: widget.lat,
        lng: widget.lng,
        radiusKm: 25,
      );

      if (mounted) setState(() => _places = places);
    } catch (_) {
      // A section that can't load simply stays out of the way.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_places.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                "Secret places near ${widget.placeName}",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: context.glass.ink,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => LiveNearbyScreen.around(
                    title: widget.placeName,
                    lat: widget.lat,
                    lng: widget.lng,
                    initialCategory: "secret",
                  ),
                ),
              ),
              child: Text(
                _places.length > 3 ? "See all ${_places.length}" : "See all",
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final p in _places.take(3))
          SecretPlaceTile(place: p, onChanged: _load),
      ],
    );
  }
}

/// A shared place up close: its photo, the warning if it's risky, the
/// sharer's words, and Directions - with Report, or Delete for your own.
Future<void> showSecretPlaceSheet(
  BuildContext context,
  SecretPlace place, {
  VoidCallback? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (sheetContext) =>
        _SecretPlaceSheet(place: place, onChanged: onChanged),
  );
}

class _SecretPlaceSheet extends StatelessWidget {
  const _SecretPlaceSheet({required this.place, this.onChanged});

  final SecretPlace place;
  final VoidCallback? onChanged;

  Future<void> _report(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final picked = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _ReportDialog(),
    );

    if (picked == null) return;

    final ok = await SecretPlaceService.report(place, picked.$1, picked.$2);

    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? "Thanks - our team will look. A place several people report is hidden."
              : "Couldn't send the report. Check your connection and try again.",
        ),
      ),
    );

    if (ok) onChanged?.call();
  }

  Future<void> _delete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Delete this place?"),
        content: const Text("It and its photo are removed for everyone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              "Delete",
              style: TextStyle(color: context.glass.danger),
            ),
          ),
        ],
      ),
    );

    if (sure != true) return;

    final ok = await SecretPlaceService.delete(place);

    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(ok ? "Place deleted." : "Couldn't delete it. Try again."),
      ),
    );

    if (ok) onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetworkPhoto(
            url: place.photoUrl,
            height: 230,
            width: double.infinity,
            radius: 16,
            fallbackIcon: Icons.landscape_outlined,
          ),
          const SizedBox(height: 14),
          Text(
            place.name,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.glass.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (place.distanceM > 0) "${place.distanceLabel} away",
              place.sharedLabel,
            ].join(" · "),
            style: TextStyle(fontSize: 12.5, color: context.glass.ink2),
          ),

          if (place.risks.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF6E5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RiskLine(place.risks, fontSize: 13),
                  const SizedBox(height: 6),
                  Text(
                    "Go with others, check the conditions before you set out, "
                    "and turn back if it looks unsafe.",
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: context.glass.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (place.about.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              place.about,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: context.glass.ink,
              ),
            ),
          ],

          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => LaunchService.directionsTo(
                    lat: place.lat,
                    lng: place.lng,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: context.glass.brand,
                  ),
                  icon: const Icon(Icons.directions, size: 18),
                  label: const Text("Directions"),
                ),
              ),
              const SizedBox(width: 10),
              if (place.isMine)
                OutlinedButton.icon(
                  onPressed: () => _delete(context),
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: context.glass.danger,
                  ),
                  label: Text(
                    "Delete",
                    style: TextStyle(color: context.glass.danger),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => _report(context),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text("Report"),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Why a place is being reported, and anything to add.
class _ReportDialog extends StatefulWidget {
  const _ReportDialog();

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  String? _reason;
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Report this place"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final e in SecretPlaceService.reportReasons.entries)
                    RadioListTile<String>(
                      value: e.key,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.value),
                    ),
                ],
              ),
            ),
            TextField(
              controller: _note,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: "Anything to add (optional)",
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Cancel"),
        ),
        TextButton(
          onPressed: _reason == null
              ? null
              : () => Navigator.pop(context, (_reason!, _note.text)),
          child: const Text("Report"),
        ),
      ],
    );
  }
}
