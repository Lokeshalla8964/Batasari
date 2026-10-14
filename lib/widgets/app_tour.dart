import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import 'request_popup.dart';

/// One step of the tour: the tab it points at, and what to say.
typedef TourStep = ({IconData icon, String title, String text});

/// The first-time app tour (Lokesh's list, item 3): a welcome card -
/// "A 30-second tour of how to find people to travel with" - then one
/// step per bottom tab, each lit up with a pointing hand.
///
/// Every account sees it once - new ones after sign-up, older ones on
/// their first open of this version - and anyone can replay it from
/// Help & Support > App tour. Seen is kept on the account
/// (profiles.tour_seen_at), so a second phone doesn't show it again.
class AppTour {
  AppTour._();

  /// In the bottom bar's order. Chat's words never say "chat with
  /// strangers": chats open only after a request is accepted.
  static const List<TourStep> steps = [
    (
      icon: Icons.home_outlined,
      title: "Home",
      text:
          "Trips leaving this weekend, your squads and places near you, "
          "all in one place.",
    ),
    (
      icon: Icons.explore_outlined,
      title: "Explore",
      text:
          "Find places across India and see who's going. Ask to join a "
          "trip in one tap.",
    ),
    (
      icon: Icons.people_outline,
      title: "Connect",
      text:
          "Meet travellers going your way. Send a request; once they "
          "accept, you can chat.",
    ),
    (
      icon: Icons.add_circle_outline,
      title: "Create",
      text:
          "Post a trip, plan a day out in your city, or start a squad "
          "with friends.",
    ),
    (
      icon: Icons.chat_bubble_outline,
      title: "Chat",
      text:
          "Your squads and the people you've connected with. Plan the "
          "trip and split the cost here.",
    ),
  ];

  /// Help & Support > App tour asks Home to run it again.
  static final ValueNotifier<int> replays = ValueNotifier(0);

  /// Tests stand in for the signed-in account here.
  @visibleForTesting
  static String? Function()? debugUserId;

  /// Tests stand in for the profile row's tour_seen_at here.
  @visibleForTesting
  static Future<bool> Function()? debugSeenOnServer;

  static String? get _me {
    final fake = debugUserId;
    if (fake != null) return fake();
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static String _key(String me) => "app_tour_seen_$me";

  /// True the first time for this account: not seen on this phone, and
  /// not on the account either.
  static Future<bool> shouldShow() async {
    final me = _me;
    if (me == null) return false;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_key(me)) == true) return false;

      final seenOnServer =
          await (debugSeenOnServer?.call() ?? _seenOnServer(me));
      if (seenOnServer) {
        await prefs.setBool(_key(me), true);
        return false;
      }

      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _seenOnServer(String me) async {
    final row = await Supabase.instance.client
        .from("profiles")
        .select("tour_seen_at")
        .eq("id", me)
        .maybeSingle();
    return row?["tour_seen_at"] != null;
  }

  static Future<void> markSeen() async {
    final me = _me;
    if (me == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(me), true);
    } catch (_) {}

    if (debugUserId != null) return;

    try {
      await Supabase.instance.client
          .from("profiles")
          .update({"tour_seen_at": DateTime.now().toUtc().toIso8601String()})
          .eq("id", me);
    } catch (e) {
      debugPrint("AppTour.markSeen: $e");
    }
  }

  /// Runs the tour over [context]'s screen. [tabs] gives where each
  /// tab is on screen right now (null while it can't be found), in
  /// [steps] order. Requests don't float up while it runs.
  static Future<void> show(
    BuildContext context, {
    required List<Rect?> Function() tabs,
  }) async {
    RequestPopup.paused.value = true;
    try {
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierDismissible: false,
          transitionDuration: const Duration(milliseconds: 220),
          reverseTransitionDuration: const Duration(milliseconds: 160),
          pageBuilder: (_, _, _) => _TourOverlay(tabs: tabs),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    } finally {
      RequestPopup.paused.value = false;
    }

    await markSeen();
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({required this.tabs});

  final List<Rect?> Function() tabs;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay>
    with SingleTickerProviderStateMixin {
  /// -1 is the welcome card.
  int _step = -1;

  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  static const Color _dim = Color(0xB802122D);
  static const Color _accent = Color(0xFFF2A03D);

  @override
  void initState() {
    super.initState();
    // The pointing hand nods at the tab - unless the phone asks for less
    // motion.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
        _bounce.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  void _next() {
    if (_step >= AppTour.steps.length - 1) {
      Navigator.pop(context);
      return;
    }
    setState(() => _step++);
  }

  void _skip() => Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back skips the tour.
      child: Material(
        type: MaterialType.transparency,
        child: _step < 0 ? _welcome() : _coach(),
      ),
    );
  }

  Widget _welcome() {
    return Container(
      color: _dim,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: AppTheme.primaryWash,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.waving_hand_outlined,
                  size: 30,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                "Welcome to Batasari",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                "A 30-second tour of how to find people to travel with.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _next,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: const Text(
                    "Show me",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(onPressed: _skip, child: const Text("Skip")),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coach() {
    return LayoutBuilder(
      builder: (context, constraints) => _coachIn(constraints.biggest),
    );
  }

  Widget _coachIn(Size size) {
    final step = AppTour.steps[_step];
    final last = _step == AppTour.steps.length - 1;
    final tabs = widget.tabs();
    final target = _step < tabs.length ? tabs[_step] : null;
    final hole = target?.inflate(4);

    // The bubble sits above a tab at the bottom (the phone's bar), or
    // below one at the top (the website's header).
    final below = hole != null && hole.center.dy < size.height / 2;

    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 40,
            offset: Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF0DC),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              "${_step + 1} of ${AppTour.steps.length}",
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF8A4F00),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(step.icon, size: 22, color: AppTheme.primary),
              const SizedBox(width: 8),
              Text(
                step.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              step.text,
              style: const TextStyle(
                fontSize: 15,
                height: 1.45,
                color: AppTheme.ink,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // The dots on their own line, so the buttons always fit on a
          // narrow phone.
          Row(
            children: [
              for (var i = 0; i < AppTour.steps.length; i++)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  width: i == _step ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _step
                        ? AppTheme.primary
                        : const Color(0xFFCFD6E2),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Spacer(),
              if (!last)
                TextButton(onPressed: _skip, child: const Text("Skip")),
              const SizedBox(width: 4),
              ElevatedButton.icon(
                onPressed: _next,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: Icon(last ? Icons.check : Icons.arrow_forward, size: 18),
                label: Text(
                  last ? "Start exploring" : "Next",
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _SpotlightPainter(hole: hole, dim: _dim, ring: _accent),
          ),
        ),
        if (hole != null)
          AnimatedBuilder(
            animation: _bounce,
            builder: (_, child) => Positioned(
              left: (hole.right - 20).clamp(0, size.width - 44),
              top: below
                  ? hole.bottom - 6 - 6 * _bounce.value
                  : hole.top + 26 + 4 * _bounce.value,
              child: child!,
            ),
            child: Transform.rotate(
              angle: below ? 0.35 : -0.35,
              child: const Icon(
                Icons.touch_app,
                size: 40,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Color(0x80000000),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          top: below ? hole.bottom + 44 : null,
          bottom: below
              ? null
              : hole == null
              ? size.height / 2 - 120
              : size.height - hole.top + 18,
          child: Align(
            alignment: Alignment(
              hole == null
                  ? 0
                  : ((hole.center.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
              0,
            ),
            child: bubble,
          ),
        ),
      ],
    );
  }
}

/// Dims the whole screen except a rounded hole round the tab, with a
/// thin marigold ring.
class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({
    required this.hole,
    required this.dim,
    required this.ring,
  });

  final Rect? hole;
  final Color dim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Path()..addRect(Offset.zero & size);
    final h = hole;

    if (h == null) {
      canvas.drawPath(screen, Paint()..color = dim);
      return;
    }

    final rounded = RRect.fromRectAndRadius(h, const Radius.circular(18));
    canvas.drawPath(
      Path.combine(PathOperation.difference, screen, Path()..addRRect(rounded)),
      Paint()..color = dim,
    );
    canvas.drawRRect(
      rounded.inflate(2),
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.hole != hole;
}
