import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../routing/app_navigator.dart';
import '../routing/app_routes.dart';
import '../routing/payment_route_observer.dart';
import '../routing/route_names.dart';
import '../screens/support/support_chat_screen.dart';
import '../services/auth_service.dart';
import '../theme/glass_theme.dart';

/// Mounted once in `main.dart`'s `MaterialApp.builder`, above the
/// Navigator - visible only on the five main tabs (see
/// `PaymentRouteObserver`), and never before sign-in (splash,
/// onboarding, login/OTP) - there is no account yet to escalate a
/// ticket under.
///
/// Draggable: it floats over every screen, so wherever it parks it will
/// eventually cover something (a Post button, a total, a form field).
/// Letting the user move it is cheaper than trying to pick one safe
/// corner for every screen in the app. The position is held in state
/// rather than persisted - it survives navigation (this widget is
/// mounted above the Navigator and never rebuilt by a route change) but
/// resets on app restart, which is the behaviour a user expects from a
/// nudge rather than a setting.
///
/// Tapping opens Dari. The assistant itself may be unreachable - the
/// model provider is not funded at the time of writing - and the chat
/// screen says so plainly when that happens rather than answering
/// every question with a shrug. The escalation path behind it works
/// either way, which is why this is open at all: a question asked here
/// reaches a person.
class SupportChatBubble extends StatefulWidget {
  const SupportChatBubble({super.key});

  @override
  State<SupportChatBubble> createState() => _SupportChatBubbleState();
}

class _SupportChatBubbleState extends State<SupportChatBubble> {
  static const double _size = 56;
  static const double _margin = 16;

  /// Null until first laid out, so the bubble can start at its default
  /// corner without needing the screen size at construction time.
  Offset? _position;

  /// Signing in changes neither the route nor the tab, so it needs its
  /// own nudge.
  late final StreamSubscription<AuthState> _authChanges;

  @override
  void initState() {
    super.initState();
    PaymentRouteObserver.hideBubble.addListener(_changed);
    AppRoutes.currentTabPath.addListener(_changed);
    _authChanges = Supabase.instance.client.auth.onAuthStateChange.listen(
      (_) => _changed(),
    );
  }

  @override
  void dispose() {
    PaymentRouteObserver.hideBubble.removeListener(_changed);
    AppRoutes.currentTabPath.removeListener(_changed);
    _authChanges.cancel();
    super.dispose();
  }

  /// Both notifiers can change in the middle of a frame - a new Home
  /// screen sets the tab in its initState, the Navigator reports a
  /// route while it builds. A setState then was lost, and after
  /// signing in the bubble stayed hidden until the page was reloaded
  /// (it had been built for the Create tab and never heard about
  /// Home). Rebuilding once the frame is done always lands.
  void _changed() {
    if (!mounted) return;

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  /// Keeps the bubble on screen after a rotation or a window resize
  /// (Flutter web is resizable, so this is not hypothetical).
  Offset _clamp(Offset raw, Size screen, EdgeInsets padding) {
    final minX = _margin;
    final maxX = screen.width - _size - _margin;
    final minY = padding.top + _margin;
    final maxY = screen.height - _size - padding.bottom - _margin;

    return Offset(
      raw.dx.clamp(minX, maxX < minX ? minX : maxX),
      raw.dy.clamp(minY, maxY < minY ? minY : maxY),
    );
  }

  void _openDari() {
    // Pushed through the app's navigator key, not this widget's
    // context: the bubble lives in MaterialApp.builder, above the
    // Navigator, so there is no route to push onto from here.
    //
    // The route name is what PaymentRouteObserver watches to hide the
    // bubble while the chat is open - without it, Dari's own screen
    // would have Dari floating on top of it.
    appNavigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => const SupportChatScreen(),
        settings: const RouteSettings(name: kSupportChatRouteName),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (context) {
        // Home tab only: on the other tabs it sat on top of cards, lists
        // and the bottom bar itself. Help & Support has "Ask Dari" too.
        if (PaymentRouteObserver.hideBubble.value ||
            AppRoutes.currentTabPath.value != AppRoutes.home ||
            AuthService.user == null) {
          return const SizedBox.shrink();
        }

        final media = MediaQuery.of(context);
        final screen = media.size;
        final padding = media.padding;

        // Default: bottom-right, above the bottom navigation bar - it
        // used to sit on top of the bar's Home button. Home has no
        // floating button of its own there.
        final current =
            _position ??
            Offset(
              screen.width - _size - _margin,
              // Clear of the floating glass tab bar (70 high, 18 up).
              screen.height - _size - padding.bottom - 104,
            );

        final clamped = _clamp(current, screen, padding);

        return Positioned(
          left: clamped.dx,
          top: clamped.dy,
          child: GestureDetector(
            // Drag anywhere on screen, not just along one axis.
            onPanUpdate: (details) {
              setState(() {
                _position = _clamp(clamped + details.delta, screen, padding);
              });
            },
            child: SizedBox(
              width: _size,
              height: _size,
              child: FloatingActionButton(
                heroTag: "support_chat_bubble",
                backgroundColor: context.glass.brand,
                onPressed: _openDari,

                // Dari's own mark rather than a generic robot icon.
                // The avatar is already navy-on-navy against the
                // button, so it is the road and arrow that read here,
                // not the tile behind them.
                child: ClipOval(
                  child: Image.asset(
                    "assets/brand/dari_avatar.png",
                    width: _size,
                    height: _size,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
