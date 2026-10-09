import 'package:flutter/material.dart';

import '../models/companion_trip_model.dart';
import '../services/auth_service.dart';
import '../services/companion_trip_service.dart';
import 'verified_badge_chip.dart';
import '../theme/app_theme.dart';
import 'trending_tag.dart';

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

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
        ),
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
                  backgroundColor: AppTheme.primaryWash,
                  backgroundImage: (trip.creatorAvatarUrl?.isNotEmpty ?? false)
                      ? NetworkImage(trip.creatorAvatarUrl!)
                      : null,
                  child: (trip.creatorAvatarUrl?.isNotEmpty ?? false)
                      ? null
                      : const Icon(
                          Icons.person,
                          color: AppTheme.primary,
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
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
              ),
            ),

            TrendingTag(
              place: widget.trip.trendPlace,
              padding: const EdgeInsets.only(top: 6),
            ),

            const SizedBox(height: 4),

            Row(
              children: [
                Icon(
                  Icons.calendar_today,
                  size: 13,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 5),
                Text(
                  _dateLine,
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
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
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    trip.goingLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                _actionChip(),
              ],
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
      return _pill("Your trip", AppTheme.primary);
    }

    if (widget.trip.isFull) {
      return _pill("Full", Colors.grey);
    }

    final request = myRequest;

    if (request == null) {
      return _pill("Request to Join", AppTheme.primary, filled: true);
    }

    if (request.isPending) {
      return _pill("Requested", Colors.orange);
    }

    if (request.isAccepted) {
      return _pill("Joined ✓", Colors.green);
    }

    return _pill("Not accepted", Colors.grey);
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : color,
        ),
      ),
    );
  }
}
