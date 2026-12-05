import 'package:batasari/routing/app_routes.dart';
import 'package:batasari/routing/payment_route_observer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Route<void> _route(String? name) => MaterialPageRoute<void>(
  builder: (_) => const SizedBox(),
  settings: RouteSettings(name: name),
);

void main() {
  test("Laddu shows only on the main tabs", () {
    final observer = PaymentRouteObserver();

    final splash = _route(AppRoutes.root);
    observer.didPush(splash, null);
    expect(PaymentRouteObserver.hideBubble.value, isTrue);

    final home = _route(AppRoutes.home);
    observer.didReplace(newRoute: home, oldRoute: splash);
    expect(PaymentRouteObserver.hideBubble.value, isFalse);

    // Terms, trip details, forms... - any screen opened on top.
    final terms = _route(null);
    observer.didPush(terms, home);
    expect(PaymentRouteObserver.hideBubble.value, isTrue);

    observer.didPop(terms, home);
    expect(PaymentRouteObserver.hideBubble.value, isFalse);

    // Web: opened straight on a tab's address.
    final explore = _route(AppRoutes.explore);
    observer.didPush(explore, home);
    expect(PaymentRouteObserver.hideBubble.value, isFalse);
  });
}
