import 'package:flutter/material.dart';

import '../models/companion_trip_model.dart';
import '../services/auth_service.dart';
import '../services/companion_trip_service.dart';
import 'verified_badge_chip.dart';
import 'glass/glass.dart';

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

    if (trip.isCityPlan) {
      final time = trip.startTime == null ? "" : " · ${trip.startTime}";
      final where = trip.destination?.trim().isNotEmpty == true
          ? " · meet at ${trip.destination}"
          : "";
      return "${_formatDate(trip.tripDate)}$time$where";
    }

    if (trip.returnDate == null) {
      return _formatDate(trip.tripDate);
    }

    return "${_formatDate(trip.tripDate)} → ${_formatDate(trip.returnDate!)}";
  }

  String get _placeLine => widget.trip.headline;

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PressScale(
        child: GestureDetector(
          onTap: widget.onTap,
          child: GlassSurface(
            radius: 24,
            soft: true,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ------------------------------------------------------
                // WHO POSTED IT
                // ------------------------------------------------------
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: context.glass.chip,
                      backgroundImage:
                          (trip.creatorAvatarUrl?.isNotEmpty ?? false)
                          ? NetworkImage(trip.creatorAvatarUrl!)
                          : null,
                      child: (trip.creatorAvatarUrl?.isNotEmpty ?? false)
                          ? null
                          : Icon(
                              Icons.person,
                              color: context.glass.brand,
                              size: 18,
                            ),
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              trip.creatorName?.trim().isNotEmpty == true
                                  ? trip.creatorName!
                                  : "A traveller",
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),

                          if (trip.creatorVerified) ...[
                            const SizedBox(width: 6),
                            const VerifiedBadgeChip(verified: true),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // ------------------------------------------------------
                // TRIP
                // ------------------------------------------------------
                Text(
                  _placeLine,
                  style: GlassTheme.heading(18, color: context.glass.ink),
                ),

                const SizedBox(height: 4),

                Row(
                  children: [
                    Icon(
                      Icons.calendar_today,
                      size: 13,
                      color: context.glass.ink2,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _dateLine,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.glass.ink2,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // ------------------------------------------------------
                // SPOTS + ACTION
                // ------------------------------------------------------
                Row(
                  children: [
                    Icon(
                      Icons.people_outline,
                      size: 16,
                      color: context.glass.ink2,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "${trip.spotsFilled + 1}/${trip.spotsTotal + 1} going",
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.glass.ink2,
                      ),
                    ),

                    const Spacer(),

                    _actionChip(),
                  ],
                ),
              ],
            ),
          ),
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

    final g = context.glass;

    if (isMine) {
      return _pill("Your trip", g.sky);
    }

    if (widget.trip.isFull) {
      return _pill("Full", g.ink2, quiet: true);
    }

    final request = myRequest;

    if (request == null) {
      return _pill("Request to Join", g.goldInk, gold: true);
    }

    if (request.isPending) {
      return _pill("Requested", g.orange);
    }

    if (request.isAccepted) {
      return _pill("Joined ✓", g.success);
    }

    return _pill("Not accepted", g.ink2, quiet: true);
  }

  /// Takes a plain Color, not a MaterialColor.
  ///
  /// It used to take a MaterialColor so it could reach for .shade50 and
  /// .shade700, which works for Colors.orange and Colors.green but not
  /// for the brand navy - that is a single colour lifted from the logo,
  /// with no Material swatch behind it. The tint is derived here
  /// instead, which is also why the unfilled pill now keeps the colour
  /// itself for its label rather than a darker step of it.
  Widget _pill(
    String label,
    Color color, {
    bool gold = false,
    bool quiet = false,
  }) {
    final g = context.glass;

    return GlassPill(
      gradient: gold ? g.goldGlass : null,
      fill: gold
          ? null
          : quiet
          ? g.chip
          : color.withValues(alpha: g.isDark ? 0.16 : 0.12),
      borderColor: gold
          ? g.goldBorder
          : quiet
          ? g.glassLine
          : color.withValues(alpha: 0.28),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: gold ? FontWeight.w800 : FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
