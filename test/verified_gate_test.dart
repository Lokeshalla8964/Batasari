import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:batasari/screens/profile/get_verified_screen.dart';
import 'package:batasari/services/update_notifier.dart';
import 'package:batasari/services/verified_gate.dart';
import 'package:batasari/widgets/glass/glass.dart';
import 'package:batasari/widgets/verified_chat_gate.dart';
import 'package:batasari/widgets/verify_banner.dart';

const notVerified = VerifiedStatus(VerifiedStep.notVerified);
const waiting = VerifiedStatus(VerifiedStep.waiting);
const rejected = VerifiedStatus(
  VerifiedStep.rejected,
  note: "Your face isn't clear in the photo.",
);
const woman = VerifiedStatus(VerifiedStep.verified, gender: "woman");
const man = VerifiedStatus(VerifiedStep.verified, gender: "man");
const unstated = VerifiedStatus(VerifiedStep.verified);

/// A screen with one button that runs [action] with a real context.
Widget harness(Future<void> Function(BuildContext) action) {
  return MaterialApp(
    theme: GlassTheme.light,
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () => action(context),
            child: const Text("Act"),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VerifiedGate.debugUserId = () => "me";
    VerifiedGate.debugSet(null);
  });

  tearDown(() {
    VerifiedGate.debugSet(null);
    VerifiedGate.debugUserId = null;
  });

  group("ensureVerified", () {
    testWidgets("lets someone with the tick straight through", (t) async {
      VerifiedGate.debugSet(woman);
      bool? result;
      await t.pumpWidget(
        harness((c) async => result = await VerifiedGate.ensureVerified(c)),
      );
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();

      expect(result, isTrue);
      expect(find.text("Get the Verified tick to connect"), findsNothing);
    });

    testWidgets("not verified: the sheet, and the action stops", (t) async {
      VerifiedGate.debugSet(notVerified);
      bool? result;
      await t.pumpWidget(
        harness((c) async => result = await VerifiedGate.ensureVerified(c)),
      );
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();

      expect(find.text("Get the Verified tick to connect"), findsOneWidget);
      expect(
        find.textContaining("only verified travellers can join trips"),
        findsOneWidget,
      );
      expect(find.text("Get the Verified tick"), findsOneWidget);

      await t.tap(find.text("Not now"));
      await t.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets("selfie waiting: we're checking it", (t) async {
      VerifiedGate.debugSet(waiting);
      await t.pumpWidget(harness(VerifiedGate.ensureVerified));
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();

      expect(find.text("We're checking your selfie"), findsOneWidget);
      expect(find.textContaining("usually within a few hours"), findsOneWidget);
      await t.tap(find.text("OK"));
      await t.pumpAndSettle();
      expect(find.text("We're checking your selfie"), findsNothing);
    });

    testWidgets("selfie rejected: the team's note and Try again", (t) async {
      VerifiedGate.debugSet(rejected);
      await t.pumpWidget(harness(VerifiedGate.ensureVerified));
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();

      expect(find.text("Your selfie wasn't approved"), findsOneWidget);
      expect(find.text("Your face isn't clear in the photo."), findsOneWidget);
      expect(find.text("Try again"), findsOneWidget);
    });

    testWidgets("signed out: left to the action's own sign-in step", (t) async {
      VerifiedGate.debugUserId = () => null;
      bool? result;
      await t.pumpWidget(
        harness((c) async => result = await VerifiedGate.ensureVerified(c)),
      );
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();

      expect(result, isTrue);
    });
  });

  group("handleConnectError", () {
    Future<bool?> refuse(WidgetTester t, Object error) async {
      bool? handled;
      await t.pumpWidget(
        harness(
          (c) async =>
              handled = await VerifiedGate.handleConnectError(c, error),
        ),
      );
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();
      return handled;
    }

    testWidgets("verification_required opens the sheet", (t) async {
      VerifiedGate.debugSet(notVerified);
      bool? handled;
      await t.pumpWidget(
        harness(
          (c) async => handled = await VerifiedGate.handleConnectError(
            c,
            const PostgrestException(
              message: "Get the Verified tick first.",
              code: "42501",
              hint: "verification_required",
            ),
          ),
        ),
      );
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();
      expect(find.text("Get the Verified tick to connect"), findsOneWidget);

      // Handled once the sheet closes, so the screen shows no error.
      await t.tap(find.text("Not now"));
      await t.pumpAndSettle();
      expect(handled, isTrue);
    });

    testWidgets("other_not_verified explains it's the other person", (t) async {
      final handled = await refuse(
        t,
        const PostgrestException(
          message: "x",
          code: "42501",
          hint: "other_not_verified",
        ),
      );

      expect(handled, isTrue);
      expect(
        find.text(
          "This traveller hasn't got the Verified tick yet, so you can't "
          "connect with them.",
        ),
        findsOneWidget,
      );
    });

    testWidgets("women_only and men_only show the database's words", (t) async {
      final handled = await refuse(
        t,
        const PostgrestException(
          message: "This trip is for verified women only.",
          code: "42501",
          hint: "women_only",
        ),
      );

      expect(handled, isTrue);
      expect(
        find.text("This trip is for verified women only."),
        findsOneWidget,
      );
    });

    testWidgets("anything else is left to the screen", (t) async {
      expect(await refuse(t, Exception("offline")), isFalse);
      expect(
        await refuse(
          t,
          const PostgrestException(message: "Group is full", code: "P0001"),
        ),
        isFalse,
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });

  group("women-only and men-only trips", () {
    test("go by the gender staff confirmed", () {
      expect(VerifiedGate.onlyFor("women_only", woman), isNull);
      expect(
        VerifiedGate.onlyFor("men_only", woman),
        "This trip is for verified men only.",
      );
      expect(VerifiedGate.onlyFor("men_only", man), isNull);
      expect(
        VerifiedGate.onlyFor("women_only", man),
        "This trip is for verified women only.",
      );
      expect(VerifiedGate.onlyFor("anyone", unstated), isNull);
      expect(
        VerifiedGate.onlyFor("women_only", unstated),
        "This trip is for verified women only.",
      );
      expect(
        VerifiedGate.onlyFor("men_only", unstated),
        "This trip is for verified men only.",
      );
    });

    test("say nothing before the tick - Get verified comes first", () {
      expect(VerifiedGate.onlyFor("women_only", notVerified), isNull);
    });
  });

  group("banner", () {
    Widget page() => MaterialApp(
      theme: GlassTheme.light,
      home: Scaffold(body: VerifyBanner()),
    );

    testWidgets("asks people without the tick", (t) async {
      VerifiedGate.debugSet(notVerified);
      await t.pumpWidget(page());
      await t.pumpAndSettle();

      expect(
        find.text("Get the Verified tick to join trips and meet travellers"),
        findsOneWidget,
      );
      await t.tap(find.text("Get verified"));
      await t.pumpAndSettle();
      expect(find.text("Get the Verified tick to connect"), findsOneWidget);
    });

    testWidgets("says the selfie is being checked", (t) async {
      VerifiedGate.debugSet(waiting);
      await t.pumpWidget(page());
      await t.pumpAndSettle();

      expect(
        find.text("We're checking your selfie - you'll hear from us soon."),
        findsOneWidget,
      );
      expect(find.text("Get verified"), findsNothing);
    });

    testWidgets("is gone once the tick arrives", (t) async {
      VerifiedGate.debugSet(notVerified);
      await t.pumpWidget(page());
      await t.pumpAndSettle();
      expect(find.text("Get verified"), findsOneWidget);

      VerifiedGate.debugSet(woman);
      await t.pump();
      expect(find.byType(Container), findsNothing);
      expect(find.text("Get verified"), findsNothing);
    });

    testWidgets("✕ hides it for the rest of today only", (t) async {
      VerifiedGate.debugSet(notVerified);
      await t.pumpWidget(page());
      await t.pumpAndSettle();

      await t.tap(find.byTooltip("Hide for today"));
      await t.pumpAndSettle();
      expect(find.text("Get verified"), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString("batasari.verify_banner.hidden_on"),
        VerifyBanner.today(),
      );

      // Opening Home again the same day: still hidden.
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(page());
      await t.pumpAndSettle();
      expect(find.text("Get verified"), findsNothing);

      // The next day it is back.
      await prefs.setString(
        "batasari.verify_banner.hidden_on",
        VerifyBanner.today(DateTime.now().subtract(const Duration(days: 1))),
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(page());
      await t.pumpAndSettle();
      expect(find.text("Get verified"), findsOneWidget);
    });
  });

  group("squad chat", () {
    Widget chat() => MaterialApp(
      theme: GlassTheme.light,
      home: Scaffold(
        body: Column(
          children: [
            Expanded(child: Text("A message you can still read")),
            VerifiedChatGate(child: TextField(key: Key("composer"))),
          ],
        ),
      ),
    );

    testWidgets("without the tick: a bar instead of the composer", (t) async {
      VerifiedGate.debugSet(notVerified);
      await t.pumpWidget(chat());

      expect(find.text("A message you can still read"), findsOneWidget);
      expect(find.byKey(const Key("composer")), findsNothing);
      expect(
        find.text("Get the Verified tick to send messages"),
        findsOneWidget,
      );
      await t.tap(find.text("Get verified"));
      await t.pumpAndSettle();
      expect(find.text("Get the Verified tick to connect"), findsOneWidget);
    });

    testWidgets("with the tick: the composer as before", (t) async {
      VerifiedGate.debugSet(man);
      await t.pumpWidget(chat());

      expect(find.byKey(const Key("composer")), findsOneWidget);
      expect(find.text("Get the Verified tick to send messages"), findsNothing);
    });
  });

  group("gender step", () {
    testWidgets("is asked before the selfie, and is required", (t) async {
      await t.pumpWidget(
        MaterialApp(
          theme: GlassTheme.light,
          home: GetVerifiedScreen(alreadyVerified: false),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text("Your gender"), findsOneWidget);
      expect(find.text("Female"), findsOneWidget);
      expect(find.text("Male"), findsOneWidget);
      expect(find.text("Prefer not to say"), findsOneWidget);
      expect(
        find.text(
          "Only used for women-only and men-only trips. Our team checks it "
          "against your selfie. To change it later you'll need to verify "
          "again.",
        ),
        findsOneWidget,
      );

      await t.ensureVisible(find.text("Take selfie"));
      await t.tap(find.text("Take selfie"));
      await t.pump();
      expect(find.text("Choose your gender first."), findsOneWidget);

      await t.ensureVisible(find.text("Prefer not to say"));
      await t.tap(find.text("Prefer not to say"));
      await t.pump();
      expect(find.text("Choose your gender first."), findsNothing);
      final chip = t.widget<GlassChip>(
        find.widgetWithText(GlassChip, "Prefer not to say"),
      );
      expect(chip.selected, isTrue);
    });
  });

  group("reminder notification", () {
    final now = DateTime(2026, 10, 6, 21);

    test("24 hours after sign-up", () {
      expect(
        UpdateNotifier.verifyReminderDelay(
          now.subtract(const Duration(hours: 2)),
          now,
        ),
        const Duration(hours: 22),
      );
      expect(
        UpdateNotifier.verifyReminderDelay(now, now),
        const Duration(hours: 24),
      );
    });

    test("an older account gets its one reminder a day from now", () {
      expect(
        UpdateNotifier.verifyReminderDelay(
          now.subtract(const Duration(days: 9)),
          now,
        ),
        const Duration(hours: 24),
      );
    });
  });
}
