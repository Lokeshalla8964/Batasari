import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/squad_service.dart';
import '../../widgets/join_squad_sheet.dart';
import '../bikers/bikers_screen.dart' show kBikeRidesCategory;
import '../explore/create_companion_trip_screen.dart';
import '../groups/create_group_screen.dart';
import '../groups/squad_chat_screen.dart';
import '../memes/create_post_screen.dart';
import '../planner/plan_trip_screen.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';

/// The Create tab: every way to start something in Batasari.
///
/// It used to open the budget planner directly - a calculator, as the
/// one creative action in a travel app built around finding people.
/// The planner is still here, one tap in. But what the app is for comes
/// first: post a trip so strangers heading the same way can join, or
/// make a squad for the friends you already have.
class CreateHubScreen extends StatelessWidget {
  const CreateHubScreen({super.key});

  Future<void> _joinWithCode(BuildContext context) async {
    if (!await VerifiedGate.ensureVerified(context) || !context.mounted) {
      return;
    }

    final id = await JoinSquadSheet.show(context);

    if (id == null || !context.mounted) return;

    final squad = await SquadService.byId(id);

    if (squad != null && context.mounted) {
      await SquadChatScreen.open(context, squad);
    }
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  /// Posting a trip, ride or day plan and starting a squad need the
  /// Verified tick; planning and sharing a moment don't.
  Future<void> _pushVerified(BuildContext context, Widget screen) async {
    if (!await VerifiedGate.ensureVerified(context) || !context.mounted) {
      return;
    }

    _push(context, screen);
  }

  @override
  Widget build(BuildContext context) {
    final name = AuthService.displayName.split(" ").first;

    return Scaffold(
      backgroundColor: context.look.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            Text(
              "Where to next, $name?",
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: context.look.ink,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Start a trip on your own terms - with people you know, or "
              "people you're about to.",
              style: TextStyle(
                fontSize: 13.5,
                color: context.look.soft,
                height: 1.4,
              ),
            ),

            const SizedBox(height: 20),

            _HeroCard(
              icon: Icons.travel_explore,
              title: "Post a trip",
              body:
                  "Going somewhere? Post it and let travellers heading the "
                  "same way ask to join. Accept them and you're a squad.",
              onTap: () => _pushVerified(
                context,
                const CreateCompanionTripScreen(category: "Weekend Trips"),
              ),
            ),

            const SizedBox(height: 12),

            _DayPlanCard(
              onTap: () => _pushVerified(
                context,
                const CreateCompanionTripScreen(
                  category: CompanionTrip.cityPlansCategory,
                ),
              ),
            ),

            const SizedBox(height: 12),

            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Tile(
                      icon: Icons.groups,
                      title: "Start a squad",
                      body: "For friends you already travel with",
                      onTap: () =>
                          _pushVerified(context, const CreateGroupScreen()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Tile(
                      icon: Icons.two_wheeler,
                      title: "Post a ride",
                      body: "Find riders for a weekend run",
                      onTap: () => _pushVerified(
                        context,
                        const CreateCompanionTripScreen(
                          category: kBikeRidesCategory,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Tile(
                      icon: Icons.calculate_outlined,
                      title: "Plan a trip",
                      body: "What it will cost, per person",
                      onTap: () => _push(context, const PlanTripScreen()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Tile(
                      icon: Icons.photo_camera_outlined,
                      title: "Share a moment",
                      body: "A photo or a travel meme",
                      onTap: () => _push(context, const CreatePostScreen()),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            OutlinedButton.icon(
              onPressed: () => _joinWithCode(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                side: BorderSide(color: context.look.rule),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.vpn_key_outlined),
              label: const Text("Got an invite code? Join a squad"),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [context.look.brand, context.look.brandSoft],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 26),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                body,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              const Row(
                children: [
                  Text(
                    "Post a trip",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.arrow_forward, color: Colors.white, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Plan a day out" - roam the city, shop, a movie - with people
/// nearby. Second only to posting a trip, because it's the thing people
/// can do this weekend without taking leave.
class _DayPlanCard extends StatelessWidget {
  const _DayPlanCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.look.gold.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: context.look.gold.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.look.gold.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.location_city_outlined,
                  color: context.look.gold,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Plan a day out",
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: context.look.ink,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      "Roam the city, shop, catch a movie - with people "
                      "nearby. Split what you spend.",
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.look.soft,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, color: context.look.ink),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.look.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 132),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: context.look.rule),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.look.wash,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: context.look.navy, size: 22),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: context.look.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                body,
                style: TextStyle(
                  fontSize: 12,
                  color: context.look.soft,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
