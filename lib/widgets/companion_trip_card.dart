import 'package:flutter/material.dart';

import '../models/companion_trip_model.dart';
import '../services/auth_service.dart';
import '../services/companion_trip_service.dart';
import 'trending_tag.dart';
import '../theme/look.dart';
import '../theme/place_colours.dart';
import 'look_page.dart';
import 'look_widgets.dart';
import 'place_image.dart';

/// One posted trip in a "Find Companions" list.
///
/// Loads the signed-in user's own request status for this trip on its
/// own (myRequestFor is a per-card lookup, same "simplest correct
/// thing at this feature's scale" call as the profile lookups in
/// CompanionTripService.browse) - the parent list screen does not need
/// to know about join state, only about which trips exist.
class CompanionTripCard extends StatefulWidget {
  final CompanionTrip trip;
  final VoidCallback onTap;

  const CompanionTripCard({super.key, required this.trip, required this.onTap});

  @override
  State<CompanionTripCard> createState() => _CompanionTripCardState();
}

class _CompanionTripCardState extends State<CompanionTripCard> {
  CompanionTripRequest? myRequest;
  bool loadingRequest = true;

  bool get isMine => widget.trip.creatorId == AuthService.user?.id;

  @override
  void initState() {
    super.initState();
    _loadMyRequest();
  }

  Future<void> _loadMyRequest() async {
    if (isMine) {
      if (mounted) setState(() => loadingRequest = false);
      return;
    }

    final request = await CompanionTripService.myRequestFor(widget.trip.id);

    if (!mounted) return;

    setState(() {
      myRequest = request;
      loadingRequest = false;
    });
  }

  String _formatDate(DateTime date) {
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

    return "${date.day} ${months[date.month - 1]}";
  }

  String get _dateLine {
    final trip = widget.trip;

    if (trip.isHiddenGems) {
      return "Today · ${_formatDate(trip.tripDate)}";
    }

    if (trip.isCityPlan && trip.hasStops) {
      final time = trip.startTime == null ? "" : " · from ${trip.startTime}";
      return "${trip.city}$time · ${trip.stops.length} stops";
    }

    if (trip.isCityPlan) {
      final time = trip.startTime == null ? "" : " · ${trip.startTime}";
      final where = trip.destination?.trim().isNotEmpty == true
          ? " · meet at ${trip.destination}"
          : "";
      return "${_formatDate(trip.tripDate)}$time$where";
    }

    // Where from, now that the title is just the place.
    final from = _toPlace ? "from ${trip.city} · " : "";

    if (trip.returnDate == null) {
      return "$from${_formatDate(trip.tripDate)}";
    }

    return "$from${_formatDate(trip.tripDate)} → ${_formatDate(trip.returnDate!)}";
  }

  /// A trip to somewhere: its title is the place alone, set in the
  /// serif (whose arrow is a flourish, not a plain "→").
  bool get _toPlace =>
      !widget.trip.isCityPlan &&
      !widget.trip.isHiddenGems &&
      (widget.trip.destination?.trim().isNotEmpty ?? false);

  String get _placeLine =>
      _toPlace ? widget.trip.destination!.trim() : widget.trip.headline;

  static const _months = [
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

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final l = context.look;
    final place = trip.trendPlace;
    final colour = placeColour(PlaceImage.guideFor(place)?.name ?? place);
    // Your own trip says "You" - no profile is looked up for you, so it
    // said "A traveller" beside "Your trip" (found checking every screen,
    // 21 Oct 2026).
    final name = isMine
        ? "You"
        : trip.creatorName?.trim().isNotEmpty == true
        ? trip.creatorName!
        : "A traveller";

    return LookCard(
      onTap: widget.onTap,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(bottom: 14),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ------------------------------------------------------
            // WHEN: the day it leaves, on its place's colour, as on
            // Explore's trip tiles
            // ------------------------------------------------------
            Container(
              width: 72,
              color: colour,
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    "${trip.tripDate.day}",
                    style: LookText.heading(28, color: Colors.white, height: 1),
                  ),
                  const SizedBox(height: 5),
                  CapsLabel(
                    _months[trip.tripDate.month - 1],
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ],
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ------------------------------------------------
                    // TRIP
                    // ------------------------------------------------
                    // A member's boost (v19), said plainly.
                    if (trip.isBoosted(DateTime.now())) ...[
                      Row(
                        children: [
                          Icon(Icons.bolt, size: 15, color: l.gold),
                          const SizedBox(width: 3),
                          Text(
                            "Boosted",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: l.gold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      _placeLine,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(18.5, color: l.ink),
                    ),

                    TrendingTag(
                      place: trip.trendPlace,
                      padding: const EdgeInsets.only(top: 6),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      _dateLine,
                      style: TextStyle(fontSize: 12.5, color: l.soft),
                    ),

                    // A day plan's stops as a chain: Temple → Lunch → Zoo.
                    if (trip.hasStops) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (trip.isPrivate)
                            Icon(Icons.lock_outline, size: 14, color: l.soft),
                          for (
                            var i = 0;
                            i < trip.chain.length && i < 6;
                            i++
                          ) ...[
                            if (i > 0)
                              Text(
                                "→",
                                style: TextStyle(fontSize: 11, color: l.faint),
                              ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: l.wash,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                trip.chain[i],
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: l.navy,
                                ),
                              ),
                            ),
                          ],
                          if (trip.chain.length > 6)
                            Text(
                              "+${trip.chain.length - 6}",
                              style: TextStyle(fontSize: 11.5, color: l.soft),
                            ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 12),

                    // ------------------------------------------------
                    // WHO POSTED IT + WHERE YOU STAND
                    // ------------------------------------------------
                    Row(
                      children: [
                        LookAvatar(
                          name: name,
                          photo: trip.creatorAvatarUrl,
                          radius: 12,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: l.ink,
                                  ),
                                ),
                              ),
                              if (trip.creatorVerified) ...[
                                const SizedBox(width: 3),
                                Icon(
                                  Icons.verified,
                                  size: 14,
                                  color: l.success,
                                  semanticLabel: "Verified",
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _actionChip(),
                      ],
                    ),

                    const SizedBox(height: 6),

                    Text(
                      trip.goingLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: l.soft),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionChip() {
    if (loadingRequest) {
      return const SizedBox(
        height: 16,
        width: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (isMine) {
      return _pill("Your trip", context.look.navy);
    }

    if (widget.trip.isFull) {
      return _pill("Full", context.look.soft);
    }

    final request = myRequest;

    if (request == null) {
      return _pill(
        widget.trip.hasStops ? "Ask to join" : "Request to Join",
        context.look.navy,
        filled: true,
      );
    }

    if (request.isPending) {
      return _pill("Requested", context.look.navy);
    }

    if (request.isAccepted) {
      return _pill("Joined ✓", context.look.success);
    }

    return _pill("Not accepted", context.look.soft);
  }

  /// Takes a plain Color, not a MaterialColor.
  ///
  /// It used to take a MaterialColor so it could reach for .shade50 and
  /// .shade700, which works for Colors.orange and Colors.green but not
  /// for the brand navy - that is a single colour lifted from the logo,
  /// with no Material swatch behind it. The tint is derived here
  /// instead, which is also why the unfilled pill now keeps the colour
  /// itself for its label rather than a darker step of it.
  Widget _pill(String label, Color color, {bool filled = false}) {
    final l = context.look;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: l.isDark ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: filled ? (color == l.navy ? l.onNavy : Colors.white) : color,
        ),
      ),
    );
  }
}
