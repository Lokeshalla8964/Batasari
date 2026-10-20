import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_service.dart';
import '../../services/day_plan_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';
import '../../widgets/day_stops.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/trip_safety.dart';
import '../explore/companion_trip_detail_screen.dart';

/// A private day plan from its link - app.batasariapp.com/plan/<code>
/// (Lokesh, 19-20 Oct 2026): the day, and "Ask to join" - for the whole
/// day or some stops. Asking needs the Verified tick, as for any plan,
/// and the organiser accepts.
class PlanLinkScreen extends StatefulWidget {
  const PlanLinkScreen({super.key, required this.code});

  final String code;

  @override
  State<PlanLinkScreen> createState() => _PlanLinkScreenState();
}

class _PlanLinkScreenState extends State<PlanLinkScreen> {
  CompanionTrip? _plan;
  bool _loading = true;
  bool _asking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!AuthService.isSignedIn) {
      setState(() => _loading = false);
      return;
    }

    final data = await DayPlanService.byCode(widget.code);

    if (!mounted) return;

    setState(() {
      _loading = false;
      _plan = data == null
          ? null
          : CompanionTrip.fromJson(data).withCreatorProfile(
              name: data["creator_name"]?.toString(),
              avatarUrl: data["creator_avatar"]?.toString(),
              verified: data["creator_verified"] == true,
            );
    });
  }

  Future<void> _ask() async {
    final plan = _plan;
    if (plan == null) return;

    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;
    if (!await TripSafetyGate.ensureReady(context) || !mounted) return;

    final picked = await pickStopsToJoin(
      context,
      organiser: plan.creatorName ?? "the organiser",
      stops: plan.stops,
      action: "Ask to join",
    );
    if (picked == null || !mounted) return;

    setState(() {
      _asking = true;
      _error = null;
    });

    final why = await DayPlanService.requestByCode(
      widget.code,
      stopIds: picked.isEmpty ? null : picked,
    );

    if (!mounted) return;

    setState(() => _asking = false);

    if (why != null) {
      if (await VerifiedGate.handleConnectError(
            context,
            DayPlanService.lastError,
          ) ||
          !mounted) {
        return;
      }
      setState(() => _error = why);
      return;
    }

    // Asked: the plan is now theirs to see, like any other.
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => CompanionTripDetailScreen(tripId: plan.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final plan = _plan;

    Widget body;

    if (!AuthService.isSignedIn) {
      body = LookEmpty(
        icon: Icons.lock_outline,
        title: "Sign in to see this day out",
        hint:
            "Someone shared their day plan with you. Sign in to Batasari to "
            "see it and ask to join.",
        action: ElevatedButton(
          onPressed: () => Navigator.pushNamed(context, AppRoutes.login),
          child: const Text("Sign in"),
        ),
      );
    } else if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (plan == null) {
      body = const LookEmpty(
        icon: Icons.link_off,
        title: "This link doesn't work any more",
        hint:
            "The plan may have been deleted or made public. Ask the "
            "organiser for a new link.",
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
        children: [
          CapsLabel("Private day out · ${plan.city}", color: l.accent),
          const SizedBox(height: 6),
          Text(plan.headline, style: LookText.heading(30)),
          const SizedBox(height: 4),
          Text(
            "${plan.creatorName ?? "Someone"} invited you · "
            "${plan.tripDate.day}/${plan.tripDate.month}/${plan.tripDate.year}",
            style: LookText.hint(size: 14, color: l.soft),
          ),
          const SizedBox(height: 18),
          DayStopsTimeline(stops: plan.stops),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: l.danger)),
            ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _asking || plan.isFull ? null : _ask,
            child: Text(plan.isFull ? "This day is full" : "Ask to join"),
          ),
          const SizedBox(height: 8),
          Text(
            "You need the Verified tick, and ${plan.creatorName ?? "the organiser"} "
            "accepts you.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: l.soft),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: LookBar(
        actions: [
          TextButton(
            onPressed: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.home,
              (_) => false,
            ),
            child: const Text("Batasari"),
          ),
        ],
      ),
      body: body,
    );
  }
}
