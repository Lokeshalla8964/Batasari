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
import '../../widgets/glass/glass.dart';
import '../../services/verified_gate.dart';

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
      body: SafeArea(
        // The list runs on under the floating tab bar.
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Text(
              "Where to next, $name?",
              style: GlassTheme.heading(26, color: context.glass.ink),
            ),
            const SizedBox(height: 6),
            Text(
              "Start a trip on your own terms - with people you know, or "
              "people you're about to.",
              style: TextStyle(
                fontSize: 13.5,
                color: context.glass.ink2,
                height: 1.4,
              ),
            ),

            const SizedBox(height: 20),

            Rise(
              index: 1,
              child: _HeroCard(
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
            ),

            const SizedBox(height: 12),

            Rise(
              index: 2,
              child: _DayPlanCard(
                onTap: () => _pushVerified(
                  context,
                  const CreateCompanionTripScreen(
                    category: CompanionTrip.cityPlansCategory,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Rise(
              index: 3,
              child: IntrinsicHeight(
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
            ),

            const SizedBox(height: 12),

            Rise(
              index: 4,
              child: IntrinsicHeight(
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
            ),

            const SizedBox(height: 20),

            Rise(
              index: 5,
              child: GlassDashedButton(
                onPressed: () => _joinWithCode(context),
                icon: const Icon(Icons.vpn_key_outlined),
                label: const Text("Got an invite code? Join a squad"),
              ),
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
    final g = context.glass;
    final ink = g.goldInk;

    return PressScale(
      child: DecoratedBox(
        // The gold glow under the main action.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: g.goldGlow,
              blurRadius: 26,
              offset: const Offset(0, 10),
              blurStyle: BlurStyle.outer,
            ),
          ],
        ),
        child: GlassSurface(
          radius: 28,
          gradient: g.goldGlass,
          borderColor: g.goldBorder,
          shadow: false,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.32),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Icon(icon, color: ink, size: 26),
                    ),
                    const SizedBox(height: 14),
                    Text(title, style: GlassTheme.heading(21, color: ink)),
                    const SizedBox(height: 6),
                    Text(
                      body,
                      style: TextStyle(
                        color: ink.withValues(alpha: 0.82),
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          "Post a trip",
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(Icons.arrow_forward, color: ink, size: 18),
                      ],
                    ),
                  ],
                ),
              ),
            ),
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
    return PressScale(
      child: GlassSurface(
        radius: 24,
        soft: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.glass.goldWash,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: context.glass.gold.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      Icons.location_city_outlined,
                      color: context.glass.gold2,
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
                          style: GlassTheme.heading(
                            18,
                            color: context.glass.ink,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          "Roam the city, shop, catch a movie - with people "
                          "nearby. Split what you spend.",
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.glass.ink2,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward, color: context.glass.gold2),
                ],
              ),
            ),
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
    return PressScale(
      child: GlassSurface(
        radius: 22,
        soft: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: Container(
              constraints: const BoxConstraints(minHeight: 132),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: context.glass.skyWash,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: context.glass.sky.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Icon(icon, color: context.glass.sky, size: 22),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: GlassTheme.heading(17, color: context.glass.ink),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.glass.ink2,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
