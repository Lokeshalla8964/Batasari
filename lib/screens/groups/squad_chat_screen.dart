import 'dart:async';

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/photo_metadata.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/squad_model.dart';
import '../../routing/route_names.dart';
import '../../services/squad_service.dart';
import 'squad_expenses_screen.dart';
import 'squad_info_screen.dart';
import 'trip_recap_screen.dart';
import '../../widgets/scam_alert.dart';
import '../../widgets/squad_day_plan.dart';
import '../../services/block_service.dart';
import '../../services/verified_gate.dart';
import '../../services/live_location_service.dart';
import '../../services/safe_mode_service.dart';
import '../../widgets/trip_safety.dart';
import '../../widgets/verified_chat_gate.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_page.dart';
import '../../widgets/network_photo.dart';

/// A squad's conversation - or, for a direct squad, a one-to-one chat.
///
/// Messages are live: the stream comes from Supabase realtime, so a
/// message sent on one phone appears on every other member's without a
/// refresh. The group chat this replaces kept messages in a local list
/// seeded with "You created this group" - nobody else could ever see
/// what you typed.
class SquadChatScreen extends StatefulWidget {
  const SquadChatScreen({super.key, required this.squad});

  final Squad squad;

  static Future<void> open(BuildContext context, Squad squad) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: kSquadChatRouteName),
        builder: (_) => SquadChatScreen(squad: squad),
      ),
    );
  }

  @override
  State<SquadChatScreen> createState() => _SquadChatScreenState();
}

class _SquadChatScreenState extends State<SquadChatScreen> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scroll = ScrollController();

  /// How many "reached" lines the chat has: a day plan's card reloads its
  /// ticks when one comes in.
  final ValueNotifier<int> _reachedLines = ValueNotifier(0);

  late final Stream<List<SquadMessage>> _messages;

  List<SquadMember> _members = const [];
  bool _sending = false;
  bool _locating = false;
  bool _sendingPhoto = false;

  /// Signed links for chat photos, by storage path. The bucket is
  /// private, so each photo needs one; fetched once per path.
  final Map<String, String> _photoLinks = {};
  final Set<String> _linksAsked = {};
  int _lastCount = 0;

  /// Everyone sharing live with this squad, kept current as they move.
  Map<String, LivePosition> _live = const {};
  StreamSubscription<Map<String, LivePosition>>? _liveRows;

  /// Keeps "updated 2 min ago" true.
  Timer? _tick;

  /// The newest live-location message of each person here; older ones
  /// read as ended.
  Map<String, String> _latestLive = const {};

  bool _sendingFamily = false;

  String? get _me => SquadService.myUserId;

  Squad get squad => widget.squad;

  @override
  void initState() {
    super.initState();
    _messages = SquadService.messages(squad.id);
    _loadMembers();
    BlockService.hiddenIds();

    if (!squad.isDirect) {
      _liveRows = LiveLocationService.positionsIn(squad.id).listen((rows) {
        if (mounted) setState(() => _live = rows);
      }, onError: (Object e) => debugPrint("SquadChatScreen live: $e"));
    }

    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    LiveLocationService.sharing.addListener(_sharingChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      // A friendly word on respect first, for men in a chat with women
      // travellers - once per chat. Leaving is a choice too.
      if (!await ConductNote.check(context, squad)) {
        if (mounted) Navigator.pop(context);
        return;
      }

      // Once per squad, the first time it is opened here - which covers
      // making one, joining with a code and being accepted onto a trip.
      if (mounted) await ScamAlert.forSquad(context, squad);
    });
  }

  @override
  void dispose() {
    _liveRows?.cancel();
    _tick?.cancel();
    LiveLocationService.sharing.removeListener(_sharingChanged);
    _input.dispose();
    _inputFocus.dispose();
    _reachedLines.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _sharingChanged() {
    if (mounted) setState(() {});
  }

  /// A line for the message box, to send as it is or change first.
  void _prefill(String text) {
    _input.text = text;
    _input.selection = TextSelection.collapsed(offset: text.length);
    _inputFocus.requestFocus();
  }

  /// The family link for this trip (with Safe Mode on), sent from the
  /// phone's messages app - only when they choose it.
  Future<void> _sendFamilyLink() async {
    if (_sendingFamily) return;
    setState(() => _sendingFamily = true);

    try {
      final problem = await SafeModeService.sendFamilyLink(squad);

      if (problem != null) _snack(problem);
    } catch (e) {
      if (!mounted || await VerifiedGate.handleConnectError(context, e)) {
        return;
      }
      _snack("Could not send your family link.");
    } finally {
      if (mounted) setState(() => _sendingFamily = false);
    }
  }

  Future<void> _stopFamilyLink() async {
    try {
      await LiveLocationService.shareWithFamily(squad.id, false);
      _snack("Your family link has stopped.");
    } catch (_) {
      _snack("Could not stop your family link. Try again.");
    }
  }

  /// Live location for the squad, on or off - only ever from here.
  Future<void> _setSquadSharing(bool on) async {
    if (_locating) return;
    setState(() => _locating = true);

    try {
      final problem = await LiveLocationService.shareWithSquad(squad.id, on);

      if (problem != null) {
        _snack(problem);
      } else {
        _snack(
          on
              ? "Your squad can see where you are until the trip ends."
              : "Stopped sharing your location with the squad.",
        );
      }
    } catch (e) {
      if (!mounted || await VerifiedGate.handleConnectError(context, e)) {
        return;
      }
      _snack("Could not change your live location. Try again.");
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _loadMembers() async {
    final members = await SquadService.members(squad.id);

    if (!mounted) return;

    setState(() => _members = members);
  }

  /// A day plan's "Ravi reached the zoo" line (supabase/v13).
  static bool _isReached(SquadMessage m) => m.body.startsWith("reached ");

  SquadMember? _member(String userId) {
    for (final m in _members) {
      if (m.userId == userId) return m;
    }

    return null;
  }

  /// In a direct squad the title is the other person, not "Direct
  /// message" - that is who you are talking to.
  String get _title {
    if (!squad.isDirect) return squad.name;

    for (final m in _members) {
      if (m.userId != _me) return m.displayName;
    }

    return "Conversation";
  }

  String get _subtitle {
    if (squad.isDirect) return "Direct message";

    final count = _members.length;

    if (count == 0) return squad.destination ?? "Squad";

    return "$count ${count == 1 ? "member" : "members"}"
        "${squad.destination != null ? " · ${squad.destination}" : ""}";
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;

      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();

    if (text.isEmpty || _sending) return;

    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    setState(() => _sending = true);

    try {
      await SquadService.send(squad.id, text);
      _input.clear();
    } catch (e) {
      if (!mounted || await VerifiedGate.handleConnectError(context, e)) {
        return;
      }
      _snack("Could not send. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// The location button. In a squad: live location for the squad and,
  /// with Safe Mode on, the family link - two separate choices, each
  /// only if wanted - or a pin once. In a direct chat: the pin once.
  Future<void> _shareLocation() async {
    if (_locating) return;

    if (squad.isDirect) return _shareOnce(confirm: true);

    final share = LiveLocationService.sharing.value[squad.id];

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.look.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        final toSquad = share?.toSquad ?? false;
        final toFamily = share?.toContacts ?? false;
        final until = share == null ? null : liveUntil(share.until);

        // A Safe Mode choice - and always there to stop a running link.
        final family = SafeModeService.on.value || toFamily;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Text(
                    "Your location",
                    style: LookText.heading(24, color: context.look.ink),
                  ),
                ),
                SwitchListTile(
                  value: toSquad,
                  onChanged: (on) => Navigator.pop(
                    sheetContext,
                    on ? "squad-on" : "squad-off",
                  ),
                  secondary: const Icon(Icons.groups_outlined),
                  title: const Text("Live location for the squad"),
                  subtitle: Text(
                    toSquad
                        ? "On until $until. Switch off any time."
                        : "Your squad sees where you are as you move, until "
                              "the trip ends. Switch off any time.",
                  ),
                ),
                if (family)
                  SwitchListTile(
                    value: toFamily,
                    onChanged: (on) => Navigator.pop(
                      sheetContext,
                      on ? "family-on" : "family-off",
                    ),
                    secondary: const Icon(Icons.family_restroom),
                    title: const Text("Family link"),
                    subtitle: Text(
                      toFamily
                          ? "Your emergency contacts can see where you are, "
                                "until $until."
                          : "A private link for your emergency contacts - only "
                                "they see where you are. Separate from the squad.",
                    ),
                  ),
                if (toFamily)
                  Padding(
                    padding: const EdgeInsets.only(left: 64),
                    child: TextButton(
                      onPressed: () => Navigator.pop(sheetContext, "family-on"),
                      child: const Text("Send the link again"),
                    ),
                  ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text("Send my location once"),
                  subtitle: const Text(
                    "A pin of where you are now. Not tracked after that.",
                  ),
                  onTap: () => Navigator.pop(sheetContext, "once"),
                ),
                if (kIsWeb)
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(
                      "On the website, live location updates while this "
                      "page is open.",
                      style: TextStyle(fontSize: 12, color: context.look.soft),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted) return;

    switch (choice) {
      case "squad-on":
        await _setSquadSharing(true);
      case "squad-off":
        await _setSquadSharing(false);
      case "family-on":
        await _sendFamilyLink();
      case "family-off":
        await _stopFamilyLink();
      case "once":
        await _shareOnce(confirm: false);
    }
  }

  /// Sends a pin of where you are right now - once, on request, never
  /// in the background. In a direct chat it asks first: a location is
  /// the most sensitive thing this app can send.
  Future<void> _shareOnce({required bool confirm}) async {
    if (_locating) return;

    final confirmed =
        !confirm ||
        await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text("Share your location?"),
                content: Text(
                  squad.isDirect
                      ? "Sends your current position to this conversation, once. "
                            "It is not tracked after that."
                      : "Sends your current position to everyone in this squad, "
                            "once. It is not tracked after that.",
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text("Cancel"),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text("Share"),
                  ),
                ],
              ),
            ) ==
            true;

    if (!confirmed || !mounted) return;

    setState(() => _locating = true);

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _snack("Turn on location in your phone settings first.");
        return;
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _snack("Location permission is needed to share where you are.");
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      await SquadService.shareLocation(
        squad.id,
        lat: position.latitude,
        lng: position.longitude,
      );
    } on TimeoutException {
      _snack("Could not get a location fix. Try again in the open.");
    } catch (e) {
      if (!mounted || await VerifiedGate.handleConnectError(context, e)) {
        return;
      }
      _snack("Could not share your location.");
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  /// Take a photo or pick one, preview it with an optional caption,
  /// then send it to the chat.
  Future<void> _sendPhoto() async {
    if (_sendingPhoto) return;

    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.photo_camera_outlined,
                color: context.look.navy,
              ),
              title: const Text("Take a photo"),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: Icon(
                Icons.photo_library_outlined,
                color: context.look.navy,
              ),
              title: const Text("Choose from gallery"),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (source == null || !mounted) return;

    Uint8List bytes;

    try {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (file == null) return;

      // No hidden location or phone details in the squad's copy.
      bytes = stripPhotoMetadata(await file.readAsBytes());
    } catch (_) {
      _snack(
        source == ImageSource.camera
            ? "Couldn't open the camera. Check Batasari's camera permission."
            : "Couldn't open your photos.",
      );
      return;
    }

    if (!mounted) return;

    final caption = TextEditingController();

    final send = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: caption,
                maxLength: 500,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: "Add a caption (optional)",
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.send, size: 18),
            label: const Text("Send"),
          ),
        ],
      ),
    );

    final text = caption.text;
    caption.dispose();

    if (send != true || !mounted) return;

    setState(() => _sendingPhoto = true);

    final problem = await SquadService.sendPhoto(
      squad.id,
      bytes,
      caption: text,
    );

    if (!mounted) return;

    setState(() => _sendingPhoto = false);

    if (problem != null) _snack(problem);
  }

  /// Fetches links for any photos on screen that don't have one yet.
  Future<void> _loadPhotoLinks(List<SquadMessage> messages) async {
    final wanted = [
      for (final m in messages)
        if (m.kind == "photo" &&
            m.photoPath != null &&
            !_linksAsked.contains(m.photoPath))
          m.photoPath!,
    ];

    if (wanted.isEmpty) return;

    _linksAsked.addAll(wanted);

    final links = await SquadService.photoLinks(wanted);

    if (mounted && links.isNotEmpty) {
      setState(() => _photoLinks.addAll(links));
    }
  }

  void _openPhoto(String link) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 5,
              child: Image.network(link, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openMap(double lat, double lng) async {
    final uri = Uri.parse(
      "https://www.google.com/maps/search/?api=1&query=$lat,$lng",
    );

    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!ok) _snack("Could not open maps.");
  }

  Future<void> _openInfo() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SquadInfoScreen(squad: squad, members: _members),
      ),
    );

    if (!mounted) return;

    // Leaving or deleting the squad from the info screen means there is
    // no chat to come back to.
    if (changed == true) {
      Navigator.pop(context, true);
    } else {
      _loadMembers();
    }
  }

  void _openExpenses() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SquadExpensesScreen(squad: squad)),
    );
  }

  void _openRecap() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TripRecapScreen(squad: squad)),
    );
  }

  /// Someone's live location: where they are now, until when, and how
  /// fresh - or "Ended". The sharer can stop it here.
  Widget _liveBubble(SquadMessage message, bool mine, Color textColour) {
    final pos = _live[message.userId];
    final current = _latestLive[message.userId] == message.id;
    final running = current && pos != null && pos.running;
    final lat = running ? pos.lat : message.lat;
    final lng = running ? pos.lng : message.lng;
    final faint = mine ? Colors.white70 : context.look.soft;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: lat == null || lng == null ? null : () => _openMap(lat, lng),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                running ? Icons.share_location : Icons.location_off_outlined,
                color: mine
                    ? Colors.white
                    : (running ? context.look.success : context.look.soft),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Live location",
                      style: TextStyle(
                        color: textColour,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      running
                          ? "Until ${liveUntil(pos.until)} · updated "
                                "${liveAgo(pos.updatedAt)}"
                          : "Ended",
                      style: TextStyle(color: faint, fontSize: 12),
                    ),
                    if (lat != null && lng != null)
                      Text(
                        running ? "Open in Maps" : "Last place, in Maps",
                        style: TextStyle(
                          color: mine ? Colors.white70 : context.look.navy,
                          fontSize: 12.5,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (mine && running)
          TextButton(
            onPressed: () => _setSquadSharing(false),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text("Stop sharing"),
          ),
      ],
    );
  }

  /// "Sharing your live location with your squad until …" - tap to
  /// change or stop.
  Widget _sharingBar(MyShare share) {
    final who = [
      if (share.toSquad) "your squad",
      if (share.toContacts) "your family",
    ].join(" and ");

    final l = context.look;

    return Material(
      color: l.success.withValues(alpha: l.isDark ? 0.16 : 0.1),
      child: InkWell(
        onTap: _shareLocation,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Icon(Icons.share_location, size: 18, color: context.look.success),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Sharing your live location with $who until "
                  "${liveUntil(share.until)}",
                  style: TextStyle(fontSize: 12.5, color: l.ink),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                "Manage",
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: context.look.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, "0");

    return "$h:$m ${t.hour < 12 ? "am" : "pm"}";
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Scaffold(
      backgroundColor: l.canvas,
      appBar: AppBar(
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        leadingWidth: 68,
        leading: const Padding(
          padding: EdgeInsets.only(left: 16),
          child: Center(child: LookBackButton()),
        ),
        titleSpacing: 4,
        backgroundColor: l.canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: InkWell(
          onTap: _openInfo,
          borderRadius: BorderRadius.circular(14),
          child: Row(
            children: [
              // A squad wears its place's colour; a person, their own.
              squad.isDirect
                  ? LookAvatar(name: _title, radius: 20)
                  : CircleAvatar(
                      radius: 20,
                      backgroundColor: placeColour(
                        squad.destination ?? squad.name,
                      ),
                      child: const Icon(
                        Icons.groups_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(19, color: l.ink),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // Its own weight, not the bar title's bold.
                      style: TextStyle(
                        fontFamily: LookText.text,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                        color: l.soft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (!squad.isDirect)
            LookRoundButton(
              icon: Icons.currency_rupee,
              tooltip: "Split costs",
              onPressed: _openExpenses,
            ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            tooltip: "Show menu",
            style: lookRoundMenuStyle(l),
            icon: const Icon(Icons.more_horiz_rounded, size: 21),
            onSelected: (value) {
              switch (value) {
                case "info":
                  _openInfo();
                case "location":
                  _shareLocation();
                case "photo":
                  _sendPhoto();
                case "recap":
                  _openRecap();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: "info",
                child: Text(
                  squad.isDirect ? "Conversation info" : "Squad info",
                ),
              ),
              const PopupMenuItem(
                value: "location",
                child: Text("Share my location"),
              ),
              const PopupMenuItem(value: "photo", child: Text("Send a photo")),
              if (!squad.isDirect)
                const PopupMenuItem(value: "recap", child: Text("Trip recap")),
            ],
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          if (LiveLocationService.sharing.value[squad.id] case final share?)
            _sharingBar(share),
          // A day plan's squad, on the day: who has reached each stop.
          if (!squad.isDirect && squad.companionTripId != null)
            SquadDayPlanCard(
              tripId: squad.companionTripId!,
              members: _members.length,
              reachedLines: _reachedLines,
              onRunningLate: _prefill,
            ),
          Expanded(
            child: StreamBuilder<List<SquadMessage>>(
              stream: _messages,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const _Centred(
                    icon: Icons.cloud_off,
                    text: "Could not load messages. Check your connection.",
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final messages = snapshot.data!;

                final reached = messages
                    .where((m) => m.kind == "system" && _isReached(m))
                    .length;
                if (reached != _reachedLines.value) {
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => _reachedLines.value = reached,
                  );
                }

                _latestLive = {
                  for (final m in messages)
                    if (m.kind == "location" && m.isLive) m.userId: m.id,
                };

                _loadPhotoLinks(messages);

                if (messages.length != _lastCount) {
                  _lastCount = messages.length;
                  _scrollToEnd();
                }

                if (messages.isEmpty) {
                  return _Centred(
                    icon: Icons.waving_hand_outlined,
                    text: squad.isDirect
                        ? "Say hello."
                        : "Nothing here yet. Say hello to your squad.",
                  );
                }

                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  itemCount: messages.length,
                  itemBuilder: (context, index) => _bubble(
                    messages[index],
                    index > 0 ? messages[index - 1] : null,
                  ),
                );
              },
            ),
          ),
          VerifiedChatGate(child: _composer()),
        ],
      ),
    );
  }

  Widget _bubble(SquadMessage message, SquadMessage? previous) {
    final author = _member(message.userId);
    final name = author?.displayName ?? "Traveller";

    if (message.kind == "system") {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: context.look.wash,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            // "You reached the zoo", as the day plan's card says it.
            "${message.userId == _me && _isReached(message) ? "You" : name} "
            "${message.body}",
            style: TextStyle(
              fontSize: 12,
              color: context.look.navy,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    final mine = message.userId == _me;

    // The author's name only on the first of a run, and never in a
    // direct chat - there it is always the same other person.
    final showName =
        !mine &&
        !squad.isDirect &&
        (previous == null ||
            previous.userId != message.userId ||
            previous.kind == "system");

    // Yours in the deep navy, which stays deep in dark; theirs on a card.
    final l = context.look;
    final bubbleColour = mine ? l.brand : (l.isDark ? l.raised : l.surface);
    final textColour = mine ? Colors.white : l.ink;

    Widget content;

    if (message.kind == "location" && message.isLive) {
      content = _liveBubble(message, mine, textColour);
    } else if (message.kind == "location" &&
        message.lat != null &&
        message.lng != null) {
      content = InkWell(
        onTap: () => _openMap(message.lat!, message.lng!),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_on, color: mine ? Colors.white : l.danger),
            const SizedBox(width: 6),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Shared location",
                    style: TextStyle(
                      color: textColour,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    "Open in Maps",
                    style: TextStyle(
                      color: mine ? Colors.white70 : context.look.navy,
                      fontSize: 12.5,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else if (message.kind == "photo") {
      final link = _photoLinks[message.photoPath];

      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: link == null ? null : () => _openPhoto(link),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 230,
                height: 260,
                child: link == null
                    ? Container(
                        color: mine ? Colors.white24 : context.look.canvas,
                        child: Icon(
                          Icons.photo_outlined,
                          size: 40,
                          color: mine ? Colors.white70 : context.look.soft,
                        ),
                      )
                    : Image.network(
                        link,
                        fit: BoxFit.cover,
                        // Decoded at the bubble's size, not full size.
                        cacheWidth: decodeWidth(context, 230),
                        loadingBuilder: (context, child, progress) =>
                            progress == null
                            ? child
                            : Container(
                                color: mine
                                    ? Colors.white24
                                    : context.look.canvas,
                                alignment: Alignment.center,
                                child: const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                        errorBuilder: (context, error, stack) => Container(
                          color: mine ? Colors.white24 : context.look.canvas,
                          alignment: Alignment.center,
                          child: Text(
                            "Photo unavailable",
                            style: TextStyle(
                              fontSize: 12,
                              color: mine ? Colors.white70 : context.look.soft,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          if (message.caption.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              message.caption,
              style: TextStyle(color: textColour, fontSize: 15, height: 1.35),
            ),
          ],
        ],
      );
    } else {
      content = Text(
        message.body,
        style: TextStyle(color: textColour, fontSize: 15, height: 1.35),
      );
    }

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (showName)
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 2, top: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: context.look.navy,
                    ),
                  ),
                  if (author?.isPremium == true) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.workspace_premium,
                      size: 13,
                      color: context.look.gold,
                    ),
                  ],
                ],
              ),
            ),
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            constraints: const BoxConstraints(maxWidth: 290),
            decoration: BoxDecoration(
              color: bubbleColour,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(mine ? 20 : 6),
                bottomRight: Radius.circular(mine ? 6 : 20),
              ),
              boxShadow: mine || l.isDark
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x0F0E1726),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
              border: !mine && l.isDark ? Border.all(color: l.rule) : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                content,
                const SizedBox(height: 3),
                Text(
                  _time(message.createdAt),
                  style: TextStyle(
                    fontSize: 11,
                    color: mine ? Colors.white60 : context.look.soft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _composer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
        decoration: BoxDecoration(
          color: context.look.surface,
          border: Border(top: BorderSide(color: context.look.rule)),
        ),
        child: Row(
          children: [
            IconButton(
              tooltip: "Share my location",
              onPressed: _locating ? null : _shareLocation,
              icon: _locating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.my_location, color: context.look.navy),
            ),
            IconButton(
              tooltip: "Send a photo",
              onPressed: _sendingPhoto ? null : _sendPhoto,
              icon: _sendingPhoto
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.photo_camera_outlined, color: context.look.navy),
            ),
            Expanded(
              child: TextField(
                controller: _input,
                focusNode: _inputFocus,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: "Message",
                  isDense: true,
                  filled: true,
                  fillColor: context.look.canvas,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // The screen's main button: vermilion.
            CircleAvatar(
              radius: 22,
              backgroundColor: context.look.accent,
              child: IconButton(
                tooltip: "Send",
                onPressed: _sending ? null : _send,
                icon: Icon(
                  Icons.send_rounded,
                  color: context.look.onAccent,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Centred extends StatelessWidget {
  const _Centred({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: context.look.wash,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32, color: context.look.navy),
            ),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: LookText.hint(color: context.look.soft, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}
