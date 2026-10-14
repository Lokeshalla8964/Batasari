import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../models/squad_model.dart';
import '../../services/share_service.dart';
import '../../services/squad_service.dart';
import '../../theme/look.dart';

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
      appBar: AppBar(title: const Text("Trip recap")),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (!squad.isFinished)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.look.wash,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      "Your trip hasn't finished yet - the recap fills in "
                      "as your squad adds expenses. Share it now, or come "
                      "back after the trip.",
                      style: TextStyle(fontSize: 12.5, height: 1.4),
                    ),
                  ),

                Center(
                  child: RepaintBoundary(key: _cardKey, child: _card()),
                ),

                const SizedBox(height: 20),

                if (_hasInstagram) ...[
                  SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: _sharing
                          ? null
                          : () => _share(toInstagram: true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD62976),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text("Post to Instagram story"),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: _sharing ? null : () => _share(),
                    icon: _sharing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.ios_share),
                    label: const Text("Share recap"),
                  ),
                ),
              ],
            ),
    );
  }

  /// 9:16, an Instagram story's shape, so it posts without cropping.
  Widget _card() {
    final perHead = _members.isEmpty ? 0 : _total / _members.length;
    final destination = squad.destination ?? squad.name;

    return SizedBox(
      width: 300,
      height: 533,
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(24)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF02204D), Color(0xFF17458F)],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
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
                const Text(
                  "BATASARI",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    letterSpacing: 3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),

            const Spacer(),

            const Text(
              "TRIP RECAP",
              style: TextStyle(
                color: Colors.white60,
                fontSize: 11,
                letterSpacing: 2.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              destination,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                height: 1.05,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (squad.fromCity != null) ...[
              const SizedBox(height: 6),
              Text(
                "from ${squad.fromCity}",
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
            if (_dateLine != null) ...[
              const SizedBox(height: 4),
              Text(
                _dateLine!,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],

            const SizedBox(height: 28),

            Row(
              children: [
                _stat(
                  "${_members.length}",
                  _members.length == 1 ? "traveller" : "travellers",
                ),
                if (_days != null) _stat("$_days", _days == 1 ? "day" : "days"),
                if (_total > 0) _stat("₹${perHead.round()}", "each"),
              ],
            ),

            const SizedBox(height: 24),

            Wrap(
              spacing: -8,
              children: [
                for (final m in _members.take(8))
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF02204D),
                        width: 2,
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: context.look.surface,
                      child: Text(
                        m.initials,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF02204D),
                        ),
                      ),
                    ),
                  ),
              ],
            ),

            const Spacer(),

            const Text(
              "Plan the trip, split the cost,\nnever travel alone.",
              style: TextStyle(
                color: Colors.white60,
                fontSize: 12,
                height: 1.4,
              ),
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
    );
  }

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
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white60, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
