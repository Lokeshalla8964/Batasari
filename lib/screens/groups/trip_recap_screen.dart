import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../models/squad_model.dart';
import '../../services/share_service.dart';
import '../../services/squad_service.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';

/// A card of the trip, made to be shared.
///
/// Destination, dates, who went, and what it cost each person - the
/// four things people actually post about a trip - on one image sized
/// for an Instagram story. Every one of these that gets shared is
/// Batasari in front of someone who plans trips with friends, which is
/// the only marketing the app can currently afford.
///
/// Built from the squad's real data: members from the squad, the cost
/// from its recorded expenses. Nothing on the card is invented, so a
/// squad that recorded no expenses gets a card without a cost line
/// rather than a made-up one.
class TripRecapScreen extends StatefulWidget {
  const TripRecapScreen({super.key, required this.squad});

  final Squad squad;

  @override
  State<TripRecapScreen> createState() => _TripRecapScreenState();
}

class _TripRecapScreenState extends State<TripRecapScreen> {
  final GlobalKey _cardKey = GlobalKey();

  List<SquadMember> _members = const [];
  double _total = 0;
  bool _loading = true;
  bool _sharing = false;

  /// Only shown when Instagram is installed - on the web, or a phone
  /// without it, the button could only fail.
  bool _hasInstagram = false;

  Squad get squad => widget.squad;

  @override
  void initState() {
    super.initState();
    _load();

    ShareService.hasInstagram().then((ok) {
      if (mounted) setState(() => _hasInstagram = ok);
    });
  }

  Future<void> _load() async {
    final results = await Future.wait([
      SquadService.members(squad.id),
      SquadService.expenses(squad.id),
    ]);

    if (!mounted) return;

    final expenses = results[1] as List<SquadExpense>;

    setState(() {
      _members = results[0] as List<SquadMember>;
      _total = expenses.fold<double>(0, (sum, e) => sum + e.amount);
      _loading = false;
    });
  }

  int? get _days {
    final start = squad.startDate;

    if (start == null) return null;

    final end = squad.endDate ?? start;

    return end.difference(start).inDays + 1;
  }

  String? get _dateLine {
    const months = [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ];

    final start = squad.startDate;

    if (start == null) return null;

    final end = squad.endDate;

    if (end == null || end == start) {
      return "${start.day} ${months[start.month - 1]} ${start.year}";
    }

    return "${start.day} ${months[start.month - 1]} – "
        "${end.day} ${months[end.month - 1]} ${end.year}";
  }

  Future<Uint8List?> _render() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;

    if (boundary == null) return null;

    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);

    return data?.buffer.asUint8List();
  }

  Future<void> _share({bool toInstagram = false}) async {
    if (_sharing) return;

    setState(() => _sharing = true);

    try {
      final bytes = await _render();

      if (bytes == null) return;

      var ok = false;

      if (toInstagram) {
        ok = await ShareService.shareBytesToInstagramStory(bytes);
      }

      // Instagram refused or is not the target - the share sheet still
      // reaches WhatsApp and everything else.
      if (!ok) {
        ok = await ShareService.shareImageBytes(
          bytes: bytes,
          caption:
              "${squad.destination ?? squad.name} with the squad. "
              "Planned on Batasari - batasariapp.com",
        );
      }

      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not share the recap.")),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.look.canvas,
      appBar: const LookBar(),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                LookPageTitle(
                  "Trip recap",
                  hint: squad.name,
                  padding: EdgeInsets.zero,
                ),

                const SizedBox(height: 18),

                if (!squad.isFinished)
                  Container(
                    margin: const EdgeInsets.only(bottom: 18),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.look.wash,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      "Your trip hasn't finished yet - the recap fills in "
                      "as your squad adds expenses. Share it now, or come "
                      "back after the trip.",
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: context.look.ink,
                      ),
                    ),
                  ),

                Center(
                  child: RepaintBoundary(key: _cardKey, child: _card()),
                ),

                const SizedBox(height: 22),

                if (_hasInstagram) ...[
                  ElevatedButton.icon(
                    onPressed: _sharing
                        ? null
                        : () => _share(toInstagram: true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD62976),
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text("Post to Instagram story"),
                  ),
                  const SizedBox(height: 10),
                ],

                ElevatedButton.icon(
                  onPressed: _sharing ? null : () => _share(),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  icon: _sharing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.ios_share),
                  label: const Text("Share recap"),
                ),
              ],
            ),
    );
  }

  /// 9:16, an Instagram story's shape, so it posts without cropping. A
  /// magazine cover: the place's photo melting into its own colour, the
  /// name in the serif. Only a Batasari guide's own photo goes on it - a
  /// shared picture can't carry a Wikimedia photo's credit - otherwise
  /// the colour alone.
  Widget _card() {
    final perHead = _members.isEmpty ? 0 : _total / _members.length;
    final destination = squad.destination ?? squad.name;
    final guide = PlaceImage.guideFor(destination);
    final colour = placeColour(guide?.name ?? destination);
    final photo = guide != null && guide.image.trim().isNotEmpty;
    final soft = Colors.white.withValues(alpha: 0.78);

    return SizedBox(
      width: 300,
      height: 533,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: ColoredBox(
          color: colour,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (photo)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 250,
                  child: PlaceImage(place: guide.name, height: 250),
                ),

              // A shade under the name at the top; the photo melts into
              // the place's colour lower down.
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.16, 0.26, 0.45],
                      colors: [
                        Colors.black.withValues(alpha: photo ? 0.35 : 0),
                        Colors.transparent,
                        colour.withValues(alpha: photo ? 0 : 1),
                        colour,
                      ],
                    ),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.asset(
                            "assets/brand/logo_white.png",
                            width: 22,
                            height: 22,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        CapsLabel("Batasari", color: soft),
                      ],
                    ),

                    // The name starts where the photo has melted away -
                    // closer up when "from", the dates and a long name
                    // need the room (they overflowed the card by 23 px:
                    // found checking every screen, 21 Oct 2026).
                    const Flexible(flex: 5, child: SizedBox(height: 190)),

                    CapsLabel("Trip recap", color: soft),
                    const SizedBox(height: 6),
                    Text(
                      destination,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(
                        40,
                        color: Colors.white,
                        height: 1.02,
                      ),
                    ),
                    // A day out in its own city: not "Hyderabad, from
                    // Hyderabad".
                    if (squad.fromCity != null &&
                        squad.fromCity!.trim().toLowerCase() !=
                            destination.trim().toLowerCase()) ...[
                      const SizedBox(height: 6),
                      Text(
                        "from ${squad.fromCity}",
                        style: LookText.hint(color: soft, size: 16),
                      ),
                    ],
                    if (_dateLine != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _dateLine!,
                        style: TextStyle(color: soft, fontSize: 13),
                      ),
                    ],

                    const SizedBox(height: 22),

                    Row(
                      children: [
                        _stat(
                          "${_members.length}",
                          _members.length == 1 ? "traveller" : "travellers",
                        ),
                        if (_days != null)
                          _stat("$_days", _days == 1 ? "day" : "days"),
                        if (_total > 0) _stat("₹${perHead.round()}", "each"),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Each traveller's initial on their own colour.
                    Wrap(
                      spacing: -8,
                      children: [
                        for (final m in _members.take(8))
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: colour, width: 2),
                            ),
                            child: CircleAvatar(
                              radius: 16,
                              backgroundColor: placeColour(m.displayName),
                              child: Text(
                                m.initials,
                                style: LookText.heading(
                                  12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),

                    const Spacer(),

                    Text(
                      "Plan the trip, split the cost,\nnever travel alone.",
                      style: LookText.hint(color: soft, size: 13.5),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      "batasariapp.com",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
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

  /// A figure on the card - in the sans, which has the rupee sign.
  Widget _stat(String value, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          CapsLabel(label, color: Colors.white.withValues(alpha: 0.72)),
        ],
      ),
    );
  }
}
