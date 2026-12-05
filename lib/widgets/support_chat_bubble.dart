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
import '../theme/look.dart';
import 'buddy/buddy_avatar.dart';
import 'buddy/buddy_painter.dart';
import 'buddy/buddy_prefs.dart';
import 'buddy/buddy_stage.dart';
import 'look_page.dart';

/// Laddu on Home - the support assistant's way in (it replaced Dari's
/// round button on 5 Dec 2026). The character itself is [BuddyStage];
/// this decides when it shows and what its taps open.
///
/// Mounted once in `main.dart`'s `MaterialApp.builder`, above the
/// Navigator. It shows on the Home tab only (see
/// `PaymentRouteObserver`) - never over a screen with its own job,
/// so never on Find help, SOS or a report - and never before sign-in:
/// there is no account yet to raise a ticket under. Hidden from its
/// menu or in Settings, it stays away ([BuddyPrefs.onHome]); Help &
/// Support still has "Ask Laddu".
///
/// The assistant behind it may be unreachable - the model provider is
/// not always funded - and the chat screen says so plainly when that
/// happens. The escalation path works either way: a question asked
/// here reaches a person.
class SupportChatBubble extends StatefulWidget {
  const SupportChatBubble({super.key});

  @override
  State<SupportChatBubble> createState() => _SupportChatBubbleState();
}

class _SupportChatBubbleState extends State<SupportChatBubble> {
  /// Signing in changes neither the route nor the tab, so it needs its
  /// own nudge.
  late final StreamSubscription<AuthState> _authChanges;

  @override
  void initState() {
    super.initState();
    BuddyPrefs.load();
    PaymentRouteObserver.hideBubble.addListener(_changed);
    AppRoutes.currentTabPath.addListener(_changed);
    BuddyPrefs.onHome.addListener(_changed);
    AuthService.profileName.addListener(_changed);
    _authChanges = Supabase.instance.client.auth.onAuthStateChange.listen(
      (_) => _changed(),
    );
  }

  @override
  void dispose() {
    PaymentRouteObserver.hideBubble.removeListener(_changed);
    AppRoutes.currentTabPath.removeListener(_changed);
    BuddyPrefs.onHome.removeListener(_changed);
    AuthService.profileName.removeListener(_changed);
    _authChanges.cancel();
    super.dispose();
  }

  /// The notifiers can change in the middle of a frame - a new Home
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

  /// "Asha" from "Asha Reddy" - only from a real name, never from the
  /// email address the app falls back to.
  static String? _firstName() {
    if (!AuthService.hasRealName) return null;
    for (final word in AuthService.displayName.trim().split(RegExp(r"\s+"))) {
      final letters = word.replaceAll(RegExp(r"[^\p{L}]", unicode: true), "");
      if (letters.length <= 1) continue;
      if (word.contains(".") && letters.length <= 3) continue;
      final name = letters.length > 20 ? letters.substring(0, 20) : letters;
      final shouting = name == name.toUpperCase() && name != name.toLowerCase();
      final cased = shouting ? name.toLowerCase() : name;
      return cased[0].toUpperCase() + cased.substring(1);
    }
    return null;
  }

  void _openChat() {
    // Pushed through the app's navigator key, not this widget's
    // context: the buddy lives in MaterialApp.builder, above the
    // Navigator, so there is no route to push onto from here.
    //
    // The route name is what PaymentRouteObserver watches to hide the
    // buddy while the chat is open - without it, the chat would have
    // Laddu walking about on top of it.
    appNavigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => const SupportChatScreen(),
        settings: const RouteSettings(name: kSupportChatRouteName),
      ),
    );
  }

  /// Long press: chat, or hide it for a quiet Home.
  void _menu() {
    final navContext = appNavigatorKey.currentContext;
    if (navContext == null) return;

    showModalBottomSheet<void>(
      context: navContext,
      showDragHandle: true,
      builder: (sheet) {
        final l = sheet.look;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BuddyAvatar(
                      size: 48,
                      pose: BuddyPose(face: BuddyFace.grin, rightArm: 1.3),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            kBuddyName,
                            style: LookText.heading(21, color: l.ink),
                          ),
                          Text(
                            "Your Batasari buddy",
                            style: TextStyle(fontSize: 13, color: l.soft),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LookRowGroup(
                  children: [
                    LookRow(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: "Chat with $kBuddyName",
                      subtitle: "Ask anything about Batasari",
                      onTap: () {
                        Navigator.pop(sheet);
                        _openChat();
                      },
                    ),
                    LookRow(
                      icon: Icons.visibility_off_outlined,
                      title: "Hide $kBuddyName",
                      subtitle: "Bring it back any time in Settings",
                      onTap: () {
                        Navigator.pop(sheet);
                        BuddyPrefs.setOnHome(false);
                        ScaffoldMessenger.maybeOf(navContext)?.showSnackBar(
                          const SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text(
                              "$kBuddyName is hidden. Settings brings it "
                              "back; Help & Support still has Ask "
                              "$kBuddyName.",
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Home tab only: on the other tabs it sat on top of cards, lists
    // and the bottom bar itself. Help & Support has "Ask Laddu" too.
    if (PaymentRouteObserver.hideBubble.value ||
        AppRoutes.currentTabPath.value != AppRoutes.home ||
        AuthService.user == null ||
        !BuddyPrefs.onHome.value) {
      return const SizedBox.shrink();
    }

    return Positioned.fill(
      child: BuddyStage(
        onOpenChat: _openChat,
        onMenu: _menu,
        firstName: _firstName(),
      ),
    );
  }
}
