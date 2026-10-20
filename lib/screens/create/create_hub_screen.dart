import 'package:flutter/material.dart';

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
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';
import '../plan/day_plan_builder_screen.dart';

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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          children: [
            LookPageTitle(
              "Where to next, $name?",
              hint:
                  "Start a trip on your own terms - with people you know, or "
                  "people you're about to.",
              padding: const EdgeInsets.only(top: 8),
            ),

            const SizedBox(height: 22),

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

            const SizedBox(height: 14),

            _DayPlanCard(
              onTap: () async {
                if (!await VerifiedGate.ensureVerified(context) ||
                    !context.mounted) {
                  return;
                }
                await openPlanADayOut(context);
              },
            ),

            const SizedBox(height: 14),

            // The same solid colours as Home's shortcuts.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Tile(
                      icon: Icons.groups_rounded,
                      tint: const Color(0xFFB03A6A),
                      title: "Start a squad",
                      body: "For friends you already travel with",
                      onTap: () =>
                          _pushVerified(context, const CreateGroupScreen()),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _Tile(
                      icon: Icons.two_wheeler_rounded,
                      tint: const Color(0xFF1D3F86),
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

            const SizedBox(height: 14),

            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Tile(
                      icon: Icons.calculate_rounded,
                      tint: const Color(0xFFC86A1E),
                      title: "Plan a trip",
                      body: "What it will cost, per person",
                      onTap: () => _push(context, const PlanTripScreen()),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _Tile(
                      icon: Icons.photo_camera_rounded,
                      tint: const Color(0xFFD99327),
                      title: "Share a moment",
                      body: "A photo or a travel meme",
                      onTap: () => _push(context, const CreatePostScreen()),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            OutlinedButton.icon(
              onPressed: () => _joinWithCode(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.vpn_key_outlined, size: 20),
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
    const ink = Color(0xFF0E1726);

    // Deep navy in light and dark, a valley fading in from the right.
    return Material(
      color: context.look.brand,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 170,
              child: ShaderMask(
                shaderCallback: (rect) => const LinearGradient(
                  colors: [Colors.transparent, Colors.black],
                  stops: [0, 0.75],
                ).createShader(rect),
                blendMode: BlendMode.dstIn,
                child: const PlaceImage(place: "Araku Valley"),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: Colors.white, size: 24),
                  ),
                  const SizedBox(height: 14),
                  Text(title, style: LookText.heading(27, color: Colors.white)),
                  const SizedBox(height: 7),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 250),
                    child: Text(
                      body,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          "Post a trip",
                          style: TextStyle(
                            color: ink,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.arrow_forward_rounded, color: ink, size: 18),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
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
    final l = context.look;

    return LookCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: l.gold,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.location_city_rounded,
              color: Colors.white,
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
                  style: LookText.heading(21, color: l.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  "Roam the city, shop, catch a movie - with people "
                  "nearby. Split what you spend.",
                  style: TextStyle(fontSize: 13.5, color: l.soft, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.arrow_forward_rounded, color: l.ink),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.tint,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final IconData icon;

  /// The icon's solid square.
  final Color tint;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return LookCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: Colors.white, size: 23),
            ),
            const SizedBox(height: 14),
            Text(title, style: LookText.heading(18.5, color: l.ink)),
            const SizedBox(height: 4),
            Text(
              body,
              style: TextStyle(fontSize: 13, color: l.soft, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }
}
