import 'package:flutter/material.dart';

import '../routing/payment_route_observer.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Mounted once in `main.dart`'s `MaterialApp.builder`, above the
/// Navigator - visible on every screen the app reaches through it,
/// except payment screens, its own chat screen (see
/// `PaymentRouteObserver`), and anywhere before sign-in (splash,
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
/// Tapping shows "coming soon" instead of opening the chat: the support
/// bot is built and works, but is deliberately held back from this
/// release.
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

  void _showComingSoon() {
    final messenger = ScaffoldMessenger.maybeOf(context);

    messenger?.hideCurrentSnackBar();

    messenger?.showSnackBar(
      const SnackBar(
        content: Text("AI travel assistant - coming soon."),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PaymentRouteObserver.hideBubble,
      builder: (context, hide, _) {
        if (hide || AuthService.user == null) {
          return const SizedBox.shrink();
        }

        final media = MediaQuery.of(context);
        final screen = media.size;
        final padding = media.padding;

        // Default: bottom-left, where it used to be fixed - clear of a
        // screen's own bottom-right FAB (e.g. Travel Humour's "+").
        final current =
            _position ??
            Offset(
              _margin,
              screen.height - _size - padding.bottom - 24,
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
                backgroundColor: AppTheme.primary,
                onPressed: _showComingSoon,
                child: const Icon(
                  Icons.smart_toy_outlined,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
