import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../services/photo_picker_service.dart';
import '../../services/secret_place_service.dart';
import '../../services/user_location.dart';
import '../../theme/look.dart';

/// Share a place locals know - a viewpoint, a lake, a quiet waterfall -
/// for travellers nearby to find. Shared from where it is: the place is
/// pinned where the phone is, so it has to be shared on the spot.
///
/// No one approves it first. The rules are said here plainly, ticked
/// before sharing, and checked again by the database
/// (supabase/v5_secret_places.sql).
class ShareSecretPlaceScreen extends StatefulWidget {
  const ShareSecretPlaceScreen({super.key});

  @override
  State<ShareSecretPlaceScreen> createState() => _ShareSecretPlaceScreenState();
}

/// Rougher than this, the pin could be in the next village.
const double _roughestM = 250;

class _ShareSecretPlaceScreenState extends State<ShareSecretPlaceScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _about = TextEditingController();
  final Set<SecretRisk> _risks = {};

  PickedPhoto? _photo;
  bool _agreed = false;

  Position? _fix;
  bool _locating = true;
  String? _locationProblem;

  bool _sharing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  /// A precise fix: a place pinned a kilometre off is no use to anyone.
  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _locationProblem = null;
    });

    // Permission, asked for here if need be.
    final allowed = await UserLocation.locate(ask: true);

    if (!mounted) return;

    if (allowed == null) {
      setState(() {
        _locating = false;
        _locationProblem =
            "Turn on location to pin the place - it's shared from where it is.";
      });
      return;
    }

    try {
      final fix = await Geolocator.getCurrentPosition(
        locationSettings: kIsWeb
            ? WebSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: const Duration(seconds: 25),
                maximumAge: Duration.zero,
              )
            : const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 25),
              ),
      );

      if (!mounted) return;

      setState(() {
        _fix = fix;
        _locating = false;
        _locationProblem = fix.accuracy > _roughestM
            ? "Your location is only known to within "
                  "${(fix.accuracy / 1000).toStringAsFixed(1)} km - too rough to "
                  "pin a place. Share from your phone, at the place, in the open."
            : null;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _locating = false;
        _locationProblem =
            "Couldn't get a precise location. Try again in the open.";
      });
    }
  }

  Future<void> _pickPhoto() async {
    final photo = await PhotoPickerService.pick(context);

    if (photo != null && mounted) setState(() => _photo = photo);
  }

  bool get _ready =>
      _photo != null &&
      _fix != null &&
      _locationProblem == null &&
      _agreed &&
      _name.text.trim().length >= 3 &&
      !_sharing;

  Future<void> _share() async {
    final photo = _photo;
    final fix = _fix;

    if (photo == null || fix == null) return;

    final problem = SecretPlaceService.problemWith(_name.text, _about.text);

    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _sharing = true;
      _error = null;
    });

    try {
      final place = await SecretPlaceService.share(
        name: _name.text,
        about: _about.text,
        risks: SecretRisk.values.where(_risks.contains).toList(),
        photo: photo.bytes,
        fileName: photo.fileName,
        lat: fix.latitude,
        lng: fix.longitude,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Shared. Travellers nearby will see it in two hours."),
        ),
      );

      Navigator.pop(context, place);
    } on SecretPlaceException catch (e) {
      if (!mounted) return;

      setState(() {
        _sharing = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.look.canvas,
      appBar: AppBar(title: const Text("Share a secret place")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            "A place locals know - a viewpoint, a lake, a quiet waterfall. "
            "Travellers nearby will see it two hours after you share it.",
            style: TextStyle(color: context.look.soft, height: 1.45),
          ),

          const SizedBox(height: 16),

          _photoBox(),

          const SizedBox(height: 16),

          TextField(
            controller: _name,
            maxLength: 60,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: "Name of the place",
              hintText: "e.g. Sunset rock above Kotha Cheruvu",
              filled: true,
              fillColor: context.look.surface,
            ),
          ),

          const SizedBox(height: 8),

          TextField(
            controller: _about,
            maxLength: 400,
            maxLines: 4,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: "A few words (optional)",
              hintText: "How to get there, the best time to go...",
              filled: true,
              fillColor: context.look.surface,
            ),
          ),

          const SizedBox(height: 16),

          Text(
            "Anything to watch out for?",
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: context.look.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Travellers will see these as a warning.",
            style: TextStyle(fontSize: 12.5, color: context.look.soft),
          ),
          const SizedBox(height: 8),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final risk in SecretRisk.values)
                FilterChip(
                  label: Text(risk.label),
                  selected: _risks.contains(risk),
                  onSelected: (on) => setState(
                    () => on ? _risks.add(risk) : _risks.remove(risk),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 18),

          _locationCard(),

          const SizedBox(height: 14),

          _rulesCard(),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: context.look.danger, height: 1.4),
            ),
          ],

          const SizedBox(height: 16),

          FilledButton(
            onPressed: _ready ? _share : null,
            style: FilledButton.styleFrom(
              backgroundColor: context.look.brand,
              minimumSize: const Size.fromHeight(50),
            ),
            child: _sharing
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text("Share place"),
          ),
        ],
      ),
    );
  }

  Widget _photoBox() {
    final photo = _photo;

    return Material(
      color: context.look.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.look.rule),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _sharing ? null : _pickPhoto,
        child: SizedBox(
          height: 190,
          width: double.infinity,
          child: photo == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_a_photo_outlined,
                      size: 34,
                      color: context.look.navy,
                    ),
                    SizedBox(height: 8),
                    Text(
                      "Add a photo you took here",
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.look.ink,
                      ),
                    ),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(photo.bytes, fit: BoxFit.cover),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: FilledButton.tonalIcon(
                        onPressed: _sharing ? null : _pickPhoto,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text("Change"),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _locationCard() {
    final fix = _fix;

    final (IconData icon, String text, Color color) = _locating
        ? (
            Icons.my_location,
            "Finding exactly where you are...",
            context.look.soft,
          )
        : _locationProblem != null
        ? (Icons.location_off_outlined, _locationProblem!, context.look.danger)
        : (
            Icons.location_on,
            "Pinned where you are now (within ${fix!.accuracy.round()} m). "
                "Share it while you're at the place.",
            context.look.success,
          );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: context.look.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.look.rule),
      ),
      child: Row(
        children: [
          _locating
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: color == context.look.soft ? context.look.ink : color,
              ),
            ),
          ),
          if (!_locating)
            TextButton(onPressed: _locate, child: const Text("Refresh")),
        ],
      ),
    );
  }

  Widget _rulesCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 12),
      decoration: BoxDecoration(
        color: context.look.wash,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            value: _agreed,
            onChanged: (v) => setState(() => _agreed = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              "This place is open to everyone - not someone's home or "
              "private land - and I took this photo.",
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: 12),
            child: Text(
              "Leave out phone numbers and links. A place several travellers "
              "report is hidden until our team looks. Only your first name is "
              "shown.",
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: context.look.soft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
