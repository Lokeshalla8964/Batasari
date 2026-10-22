import 'package:batasari/widgets/app_tour.dart';
import 'package:batasari/widgets/request_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  var seenOnServer = false;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    seenOnServer = false;
    AppTour.debugUserId = () => "me";
    AppTour.debugSeenOnServer = () async => seenOnServer;
    RequestPopup.paused.value = false;
  });

  tearDown(() {
    AppTour.debugUserId = null;
    AppTour.debugSeenOnServer = null;
  });

  /// A screen with a bottom bar of five tabs, and a button that starts
  /// the tour pointing at them.
  Future<void> open(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));

    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => AppTour.show(
                  context,
                  tabs: () => [
                    for (var i = 0; i < 5; i++)
                      Rect.fromLTWH(78.0 * i + 6, 780, 66, 58),
                  ],
                ),
                child: const Text("start"),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text("start"));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
  }

  test("each account sees it once", () async {
    expect(await AppTour.shouldShow(), isTrue);
    await AppTour.markSeen();
    expect(await AppTour.shouldShow(), isFalse);
  });

  test("seen on another phone counts", () async {
    seenOnServer = true;
    expect(await AppTour.shouldShow(), isFalse);
  });

  test("Chat's words never say strangers", () {
    for (final step in [...AppTour.steps, AppTour.safety]) {
      expect(step.text.toLowerCase(), isNot(contains("stranger")));
      for (final (_, line) in step.points) {
        expect(line.toLowerCase(), isNot(contains("stranger")));
      }
    }
    expect(AppTour.steps.map((s) => s.title), [
      "Home",
      "Explore",
      "Connect",
      "Create",
      "Chat",
    ]);
  });

  testWidgets("welcome, five tabs, staying safe, then Start exploring", (
    t,
  ) async {
    await open(t);

    expect(find.text("Welcome to Batasari"), findsOneWidget);
    expect(
      find.text(
        "Find people to travel with, plan your days out, and stay safe. "
        "Here's how it works, tab by tab.",
      ),
      findsOneWidget,
    );
    expect(RequestPopup.paused.value, isTrue);

    await t.tap(find.text("Show me"));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text("1 of 6"), findsOneWidget);
    expect(find.text("Home"), findsOneWidget);
    // Each tab's features, explained.
    expect(
      find.text("Today's plan - each stop ticks itself when you get there."),
      findsOneWidget,
    );

    for (final title in ["Explore", "Connect", "Create", "Chat"]) {
      await t.tap(find.text("Next"));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(title), findsOneWidget);
    }

    expect(find.text("5 of 6"), findsOneWidget);
    await t.tap(find.text("Next"));
    await t.pump(const Duration(milliseconds: 100));

    // Last: staying safe.
    expect(find.text("Stay safe, always"), findsOneWidget);
    expect(find.text("In an emergency, call 112 in one tap."), findsOneWidget);
    await t.tap(find.text("Start exploring"));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));

    expect(find.text("Stay safe, always"), findsNothing);
    expect(RequestPopup.paused.value, isFalse);
    expect(await AppTour.shouldShow(), isFalse);
  });

  testWidgets("Skip ends it, and it counts as seen", (t) async {
    await open(t);

    await t.tap(find.text("Skip"));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));

    expect(find.text("Welcome to Batasari"), findsNothing);
    expect(await AppTour.shouldShow(), isFalse);
  });
}
