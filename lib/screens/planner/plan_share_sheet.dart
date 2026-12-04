import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../models/trip_estimate.dart';
import '../../services/share_service.dart';
import 'plan_widgets.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_widgets.dart';

/// Everything the share card shows.
class PlanShareData {
  const PlanShareData({
    required this.from,
    required this.to,
    required this.when,
    required this.travellers,
    this.open = false,
    this.alone,
    required this.lines,
    required this.perPerson,
    required this.dayPlan,
    this.coverAsset,
  });

  final String from;
  final String to;

  /// "Sat 4 Oct – Sun 5 Oct · 2 days".
  final String when;
  final int travellers;

  /// Open to all: [travellers] is how many can go at most, [perPerson]
  /// what each pays if they all do, and [alone] what one pays alone.
  final bool open;
  final double? alone;
  final List<CostLine> lines;
  final double perPerson;

  /// "Day 1 · Tirumala Temple, Srivari Museum" - at most a few lines.
  final List<String> dayPlan;

  /// The destination's bundled photo. Only a bundled asset: a picture
  /// fetched from another site can't be drawn into a shareable image on
  /// the web, and a card that fails to render is worse than no photo.
  final String? coverAsset;
}

/// The plan as a picture for WhatsApp or an Instagram story - a trip
/// people want to show off is the best invitation Batasari gets.
class PlanShareSheet extends StatefulWidget {
  const PlanShareSheet({super.key, required this.data, required this.text});

  final PlanShareData data;

  /// The same plan as plain text, for chats that prefer it.
  final String text;

  static Future<void> show(
    BuildContext context, {
    required PlanShareData data,
    required String text,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.look.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PlanShareSheet(data: data, text: text),
    );
  }

  @override
  State<PlanShareSheet> createState() => _PlanShareSheetState();
}

class _PlanShareSheetState extends State<PlanShareSheet> {
  final _cardKey = GlobalKey();
  bool _busy = false;

  bool get _canInstagram =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final cover = widget.data.coverAsset;
    if (cover != null) precacheImage(AssetImage(cover), context);
  }

  Future<Uint8List?> _render() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;

    if (boundary == null) return null;

    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);

    return data?.buffer.asUint8List();
  }

  Future<void> _sharePicture({bool instagram = false}) async {
    if (_busy) return;

    setState(() => _busy = true);

    try {
      final bytes = await _render();
      var ok = false;

      if (bytes != null && instagram) {
        ok = await ShareService.shareBytesToInstagramStory(bytes);
      }

      if (bytes != null && !ok) {
        ok = await ShareService.shareImageBytes(
          bytes: bytes,
          caption:
              "My ${widget.data.to} trip plan. Plan yours free on Batasari - "
              "https://batasariapp.com",
          fileName: "batasari-plan.png",
        );
      }

      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't share the picture.")),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: context.look.rule,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              "Share your plan",
              style: LookText.heading(26, color: context.look.ink),
            ),
            const SizedBox(height: 4),
            Text(
              "Send it to the group - or post it and see who wants in.",
              style: LookText.hint(color: context.look.soft),
            ),
            const SizedBox(height: 16),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: RepaintBoundary(
                  key: _cardKey,
                  child: PlanShareCard(data: widget.data),
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _busy ? null : () => _sharePicture(),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.image_outlined),
                label: const Text("Share picture"),
              ),
            ),
            if (_canInstagram) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _sharePicture(instagram: true),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text("Instagram story"),
                ),
              ),
            ],
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => ShareService.shareText(widget.text),
              icon: const Icon(Icons.notes_outlined, size: 18),
              label: const Text("Share as text instead"),
            ),
          ],
        ),
      ),
    );
  }
}

/// The card itself, drawn at a fixed size so the picture always looks
/// the same, whatever the phone.
class PlanShareCard extends StatelessWidget {
  const PlanShareCard({super.key, required this.data});

  final PlanShareData data;

  @override
  Widget build(BuildContext context) {
    const width = 320.0;
    final colour = placeColour(data.to);

    return Container(
      width: width,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        color: colour,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 150,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (data.coverAsset != null)
                  Image.asset(data.coverAsset!, fit: BoxFit.cover)
                else
                  ColoredBox(color: colour),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        const Color(0x55000000),
                        const Color(0x00000000),
                        colour,
                      ],
                      stops: const [0, 0.45, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 18,
                  top: 16,
                  child: Image.asset("assets/brand/logo_white.png", height: 22),
                ),
                const Positioned(
                  right: 16,
                  top: 18,
                  child: CapsLabel("Trip plan", color: Colors.white),
                ),
                // The place in the serif; where from in the sans (the
                // serif's arrow is a flourish).
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "from ${data.from}",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LookText.hint(
                          size: 14,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      Text(
                        data.to,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: LookText.heading(
                          28,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  data.open
                      ? "${data.when} · open to all, up to ${data.travellers}"
                      : "${data.when} · ${data.travellers} "
                            "${data.travellers == 1 ? "traveller" : "travellers"}",
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                ),
                if (data.dayPlan.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final day in data.dayPlan.take(3))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        day,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 12),
                for (final line in data.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: costColor(line.kind),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            line.label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Text(
                          formatRupees(line.perPerson),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Divider(height: 1, color: Colors.white24),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      formatRupees(data.perPerson),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFBBF24),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      "per person",
                      style: TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                  ],
                ),
                if (data.open)
                  Text(
                    "if all ${data.travellers} go"
                    "${data.alone != null && (data.alone! - data.perPerson).abs() >= 1 ? " · ${formatRupees(data.alone!)} if it's just one" : ""}",
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.white70,
                    ),
                  )
                else if (data.travellers > 1)
                  Text(
                    "${formatRupees(data.perPerson * data.travellers)} for all "
                    "${data.travellers}",
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.white70,
                    ),
                  ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    "Plan yours free · batasariapp.com",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
