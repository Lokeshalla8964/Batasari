import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/auth_service.dart';
import '../../services/live_location_service.dart';
import '../../services/rider_help_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';
import '../../widgets/look_widgets.dart';
import 'find_help_screen.dart';
import 'help_rider_screen.dart';
import 'rider_help_parts.dart';

/// Ride mode and Find help, at the top of the Bikers tab (Lokesh's
/// notebook, 4 Dec 2026).
///
/// Not riding: Start ride (riders near you who get stuck can ask you for
/// help) and Find help (when you're the one stuck). Riding: Stop ride.
/// Above the buttons, what's going on: your own request, the rider you're
/// going to, or riders near you asking.
class RideCard extends StatefulWidget {
  const RideCard({super.key});

  @override
  State<RideCard> createState() => _RideCardState();
}

class _RideCardState extends State<RideCard> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (AuthService.isSignedIn) RiderHelpService.refresh();
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted && AuthService.isSignedIn) RiderHelpService.refresh();
  }

  Future<void> _startRide() async {
    if (!AuthService.isSignedIn) {
      _say("Sign in to start a ride and help riders near you.");
      return;
    }

    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    setState(() => _busy = true);

    try {
      var now = RiderHelpService.home.value ?? await RiderHelpService.refresh();

      if (now == null || !now.helpOthers) {
        if (!mounted) return;
        final yes = await HelpOthersSheet.show(context);
        if (yes != true || !mounted) return;
        now = await RiderHelpService.setHelpOthers(true);
      }

      final (at, problem) = await LiveLocationService.here();
      if (!mounted) return;

      if (at == null) {
        _say(problem ?? "Couldn't get your location. Try again in the open.");
        return;
      }

      await RiderHelpService.startRide(lat: at.latitude, lng: at.longitude);
      _say(
        "Ride started. If a rider near you gets stuck, you'll get an alert.",
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      if (!await VerifiedGate.handleConnectError(context, e)) _say(e.message);
    } catch (_) {
      _say("Couldn't start the ride. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopRide(RideHome now) async {
    final going = now.going;

    if (going != null) {
      final stop = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text("You're on your way to a rider"),
          content: const Text(
            "Stopping the ride doesn't tell them. If you can't come, say "
            "so first - riders near them are asked again.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text("Keep riding"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text("I can't come - stop"),
            ),
          ],
        ),
      );
      if (stop != true || !mounted) return;
    }

    setState(() => _busy = true);

    try {
      if (going != null) await RiderHelpService.release(going.id);
      await RiderHelpService.stopRide();
      _say("Ride stopped. Ride safe!");
    } catch (_) {
      _say("Couldn't stop the ride. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopHelping() async {
    setState(() => _busy = true);

    try {
      await RiderHelpService.setHelpOthers(false);
      _say(
        "You won't be asked to help riders. Turn it on any time with Start ride.",
      );
    } catch (_) {
      _say("Couldn't change it. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<RideHome?>(
      valueListenable: RiderHelpService.home,
      builder: (context, now, _) => _card(context, now ?? const RideHome()),
    );
  }

  Widget _card(BuildContext context, RideHome now) {
    final l = context.look;
    final riding = now.riding;
    final asking = now.asking;
    final going = now.going;

    return LookCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: riding
                      ? l.success.withValues(alpha: l.isDark ? 0.18 : 0.12)
                      : l.wash,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.two_wheeler_rounded,
                  size: 22,
                  color: riding ? l.success : l.navy,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      riding ? "On a ride" : "Riding today?",
                      style: LookText.heading(19, color: l.ink, height: 1.2),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      riding
                          ? "Riders within 10 km who get stuck can ask you "
                                "for help. Nobody sees where you are."
                          : "Start a ride, and riders near you who get "
                                "stuck can ask you for help - and you them.",
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: l.soft,
                      ),
                    ),
                  ],
                ),
              ),
              if (now.helpOthers)
                PopupMenuButton<String>(
                  tooltip: "More",
                  icon: Icon(Icons.more_vert, color: l.soft),
                  onSelected: (_) => _stopHelping(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: "off",
                      child: Text("Stop helping riders"),
                    ),
                  ],
                )
              else
                const SizedBox(width: 8),
            ],
          ),

          if (asking != null)
            _line(
              context,
              icon: Icons.support_rounded,
              colour: l.danger,
              text: asking.status == "open"
                  ? "You're asking riders near you for help"
                  : asking.status == "coming"
                  ? "A rider is coming to help you"
                  : "The rider who came is with you",
              onTap: () => _open(const FindHelpScreen()),
            ),

          if (going != null)
            _line(
              context,
              icon: Icons.near_me_rounded,
              colour: l.success,
              text: "You're going to help a rider",
              onTap: () => _open(HelpRiderScreen(requestId: going.id)),
            )
          else if (now.canHelp > 0)
            _line(
              context,
              icon: Icons.notifications_active_rounded,
              colour: l.gold,
              text: now.canHelp == 1
                  ? "A rider near you needs help"
                  : "${now.canHelp} riders near you need help",
              onTap: () => _open(const HelpRiderScreen()),
            ),

          const SizedBox(height: 14),

          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy
                        ? null
                        : riding
                        ? () => _stopRide(now)
                        : _startRide,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(riding ? "Stop ride" : "Start ride"),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _open(const FindHelpScreen()),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(Icons.support_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text("Find help"),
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

  Widget _line(
    BuildContext context, {
    required IconData icon,
    required Color colour,
    required String text,
    required VoidCallback onTap,
  }) {
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.only(top: 12, right: 8),
      child: Material(
        color: colour.withValues(alpha: l.isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                Icon(icon, size: 18, color: colour),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: l.ink,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: l.soft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Help other riders: what it means, asked once before the first ride.
class HelpOthersSheet {
  const HelpOthersSheet._();

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.look.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => const _HelpOthersBody(),
    );
  }
}

class _HelpOthersBody extends StatelessWidget {
  const _HelpOthersBody();

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: l.wash, shape: BoxShape.circle),
            child: Icon(icon, size: 18, color: l.navy),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                text,
                style: TextStyle(fontSize: 14, height: 1.45, color: l.ink),
              ),
            ),
          ),
        ],
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              "Help riders near you?",
              style: LookText.heading(24, color: l.ink),
            ),
            const SizedBox(height: 8),
            Text(
              "Out of petrol, a puncture, in trouble - when a Verified "
              "rider within 10 km gets stuck, you get an alert.",
              style: TextStyle(fontSize: 14, height: 1.45, color: l.soft),
            ),
            const SizedBox(height: 18),
            point(
              Icons.touch_app_outlined,
              "You choose each time. The first rider to say yes goes; the "
              "rest are told help is on the way.",
            ),
            point(
              Icons.visibility_off_outlined,
              "Nobody sees where you are - Batasari only works out who is "
              "near. They see your name and photo only if you go.",
            ),
            point(
              Icons.timer_outlined,
              "Only while you're on a ride: it stops when you tap Stop "
              "ride, or after 12 hours.",
            ),
            const SizedBox(height: 6),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Yes, start my ride"),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Not now"),
            ),
          ],
        ),
      ),
    );
  }
}

/// The problems, as three tiles - used on Find help.
class ProblemTiles extends StatelessWidget {
  const ProblemTiles({super.key, required this.chosen, required this.onChoose});

  final HelpProblem? chosen;
  final ValueChanged<HelpProblem> onChoose;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    // One height for all three, whatever their second line.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in HelpProblem.values) ...[
            if (p != HelpProblem.values.first) const SizedBox(width: 10),
            Expanded(
              child: Builder(
                builder: (context) {
                  final on = chosen == p;
                  final colour = p == HelpProblem.trouble ? l.danger : l.navy;

                  return Material(
                    color: on
                        ? colour.withValues(alpha: l.isDark ? 0.22 : 0.12)
                        : l.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: on ? colour : l.rule,
                        width: on ? 1.6 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onChoose(p),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
                        child: Column(
                          children: [
                            Icon(problemIcon(p), size: 28, color: colour),
                            const SizedBox(height: 8),
                            Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: l.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              p.what,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.3,
                                color: l.soft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
