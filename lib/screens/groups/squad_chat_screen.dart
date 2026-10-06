import 'dart:async';

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/squad_model.dart';
import '../../routing/route_names.dart';
import '../../services/squad_service.dart';
import '../../theme/app_theme.dart';
import 'squad_expenses_screen.dart';
import 'squad_info_screen.dart';
import 'trip_recap_screen.dart';
import '../../widgets/scam_alert.dart';
import '../../services/block_service.dart';
import '../../services/verified_gate.dart';
import '../../widgets/verified_chat_gate.dart';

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
  final ScrollController _scroll = ScrollController();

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

  String? get _me => SquadService.myUserId;

  Squad get squad => widget.squad;

  @override
  void initState() {
    super.initState();
    _messages = SquadService.messages(squad.id);
    _loadMembers();
    BlockService.hiddenIds();

    // Once per squad, the first time it is opened here - which covers
    // making one, joining with a code and being accepted onto a trip.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScamAlert.forSquad(context, squad);
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    final members = await SquadService.members(squad.id);

    if (!mounted) return;

    setState(() => _members = members);
  }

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

  /// Sends a pin of where you are right now - once, on request, never
  /// in the background. Asked for every time because a location is the
  /// most sensitive thing this app can send, and a squad of strangers
  /// met through Connect should not get it by accident.
  Future<void> _shareLocation() async {
    if (_locating) return;

    final confirmed = await showDialog<bool>(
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
    );

    if (confirmed != true || !mounted) return;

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
              leading: const Icon(
                Icons.photo_camera_outlined,
                color: AppTheme.primary,
              ),
              title: const Text("Take a photo"),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: AppTheme.primary,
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

      bytes = await file.readAsBytes();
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
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _openInfo,
          child: Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: AppTheme.primaryWash,
                child: Icon(
                  squad.isDirect ? Icons.person : Icons.groups,
                  color: AppTheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.muted,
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
            IconButton(
              tooltip: "Split costs",
              onPressed: _openExpenses,
              icon: const Icon(Icons.currency_rupee),
            ),
          PopupMenuButton<String>(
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
        ],
      ),
      body: Column(
        children: [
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
            color: AppTheme.primaryWash,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            "$name ${message.body}",
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.primary,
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

    final bubbleColour = mine ? AppTheme.primary : Colors.white;
    final textColour = mine ? Colors.white : AppTheme.ink;

    Widget content;

    if (message.kind == "location" &&
        message.lat != null &&
        message.lng != null) {
      content = InkWell(
        onTap: () => _openMap(message.lat!, message.lng!),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_on, color: mine ? Colors.white : Colors.red),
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
                      color: mine ? Colors.white70 : AppTheme.primary,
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
                        color: mine ? Colors.white24 : AppTheme.background,
                        child: Icon(
                          Icons.photo_outlined,
                          size: 40,
                          color: mine ? Colors.white70 : AppTheme.muted,
                        ),
                      )
                    : Image.network(
                        link,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, progress) =>
                            progress == null
                            ? child
                            : Container(
                                color: mine
                                    ? Colors.white24
                                    : AppTheme.background,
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
                          color: mine ? Colors.white24 : AppTheme.background,
                          alignment: Alignment.center,
                          child: Text(
                            "Photo unavailable",
                            style: TextStyle(
                              fontSize: 12,
                              color: mine ? Colors.white70 : AppTheme.muted,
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
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primarySoft,
                    ),
                  ),
                  if (author?.isPremium == true) ...[
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.workspace_premium,
                      size: 13,
                      color: AppTheme.gold,
                    ),
                  ],
                ],
              ),
            ),
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
            constraints: const BoxConstraints(maxWidth: 290),
            decoration: BoxDecoration(
              color: bubbleColour,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 4),
                bottomRight: Radius.circular(mine ? 4 : 16),
              ),
              border: mine ? null : Border.all(color: AppTheme.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                content,
                const SizedBox(height: 3),
                Text(
                  _time(message.createdAt),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: mine ? Colors.white60 : AppTheme.muted,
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
        padding: const EdgeInsets.fromLTRB(6, 8, 10, 8),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppTheme.line)),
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
                  : const Icon(Icons.my_location, color: AppTheme.primary),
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
                  : const Icon(
                      Icons.photo_camera_outlined,
                      color: AppTheme.primary,
                    ),
            ),
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: "Message",
                  isDense: true,
                  filled: true,
                  fillColor: AppTheme.background,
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
            CircleAvatar(
              backgroundColor: AppTheme.primary,
              child: IconButton(
                tooltip: "Send",
                onPressed: _sending ? null : _send,
                icon: const Icon(Icons.send, color: Colors.white, size: 20),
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
            Icon(icon, size: 40, color: AppTheme.muted),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.muted, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}
