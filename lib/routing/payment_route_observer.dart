import 'package:flutter/material.dart';

import 'route_names.dart';

/// Tracks which named routes are on the stack so the global support-chat
/// bubble (`SupportChatBubble`) knows to hide itself over payment screens
/// and its own chat screen.
///
/// Watches `didReplace` as well as push/pop: both `PaymentScreen`s reach
/// their next screen via `Navigator.pushReplacement`, and so does
/// `SplashScreen` on startup - relying on push/pop alone would leave the
/// bubble hidden after a successful payment.
class PaymentRouteObserver extends NavigatorObserver {
  static final ValueNotifier<bool> hideBubble = ValueNotifier(false);

  final List<String?> _stack = [];

  void _recompute() {
    final top = _stack.isEmpty ? null : _stack.last;

    hideBubble.value =
        top == kPaymentRouteName ||
        top == kSupportChatRouteName ||
        top == kSquadChatRouteName;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route.settings.name);
    _recompute();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_stack.isNotEmpty) {
      _stack.removeLast();
    }

    _recompute();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route.settings.name);
    _recompute();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (_stack.isNotEmpty) {
      _stack.removeLast();
    }

    _stack.add(newRoute?.settings.name);
    _recompute();
  }
}
