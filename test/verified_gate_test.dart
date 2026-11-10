import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:batasari/screens/profile/get_verified_screen.dart';
import 'package:batasari/services/trust_service.dart';
import 'package:batasari/services/update_notifier.dart';
import 'package:batasari/services/verified_gate.dart';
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
    Widget page() => const MaterialApp(home: Scaffold(body: VerifyBanner()));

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

  // A tester's tick was paused on 6 Nov 2026 (a new profile photo that
  // wasn't her). Her old request still said "approved": the screen said
  // "You're verified", Post a trip said "Get the Verified tick", and
  // there was no way to take the new face check.
  group("a paused tick", () {
    final pausedAt = DateTime.utc(2026, 11, 6, 9, 32);
    final pausedProfile = <String, dynamic>{
      "is_verified": false,
      "verified_paused_at": pausedAt.toIso8601String(),
      "verified_pause_reason":
          "Your new profile photo isn't you take a new face check to get "
          "the tick back",
    };
    VerificationRequest request(String status, DateTime at, {String? note}) =>
        VerificationRequest(status: status, note: note, createdAt: at);

    test("an old approved request is not the tick", () {
      final s = VerifiedGate.decide(
        pausedProfile,
        request("approved", DateTime.utc(2026, 10, 9)),
      );
      expect(s.step, VerifiedStep.paused);
      expect(s.note, startsWith("Your new profile photo"));
    });

    test("a new face check after the pause is being checked", () {
      final s = VerifiedGate.decide(
        pausedProfile,
        request("pending", DateTime.utc(2026, 11, 10)),
      );
      expect(s.step, VerifiedStep.waiting);
    });

    test("a new face check that wasn't approved shows its own note", () {
      final s = VerifiedGate.decide(
        pausedProfile,
        request("rejected", DateTime.utc(2026, 11, 10), note: "Too dark."),
      );
      expect(s.step, VerifiedStep.rejected);
      expect(s.note, "Too dark.");
    });

    test("a rejection from before the pause doesn't hide the pause", () {
      final s = VerifiedGate.decide(
        pausedProfile,
        request("rejected", DateTime.utc(2026, 10, 1)),
      );
      expect(s.step, VerifiedStep.paused);
    });

    test("the tick, and no tick with nothing asked", () {
      final back = VerifiedGate.decide({
        "is_verified": true,
        "verified_gender": "woman",
      }, null);
      expect(back.isVerified, isTrue);
      expect(back.gender, "woman");

      expect(
        VerifiedGate.decide({"is_verified": false}, null).step,
        VerifiedStep.notVerified,
      );
    });

    test("the words say how to get it back, once", () {
      expect(
        VerifiedGate.pausedWords(pausedProfile["verified_pause_reason"]),
        "Your new profile photo isn't you take a new face check to get the "
        "tick back.",
      );
      expect(
        VerifiedGate.pausedWords("Reported as a fake profile"),
        "Reported as a fake profile. Take a new face check to get it back.",
      );
      expect(
        VerifiedGate.pausedWords(null),
        "Our team paused it. Take a new face check to get it back.",
      );
    });

    testWidgets("Post a trip shows the pause and the face check", (t) async {
      VerifiedGate.debugSet(
        const VerifiedStatus(
          VerifiedStep.paused,
          note: "Reported as a fake profile",
        ),
      );
      bool? result;
      await t.pumpWidget(
        harness((c) async => result = await VerifiedGate.ensureVerified(c)),
      );
      await t.tap(find.text("Act"));
      await t.pumpAndSettle();

      expect(find.text("Your Verified tick is paused"), findsOneWidget);
      expect(
        find.textContaining("Reported as a fake profile. Take a new face"),
        findsOneWidget,
      );
      expect(find.text("Take a new face check"), findsOneWidget);
      expect(find.text("Get the Verified tick to connect"), findsNothing);

      // The action itself doesn't go ahead.
      await t.tap(find.text("Not now"));
      await t.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets("the banner says it's paused", (t) async {
      VerifiedGate.debugSet(const VerifiedStatus(VerifiedStep.paused));
      await t.pumpWidget(
        const MaterialApp(home: Scaffold(body: VerifyBanner())),
      );
      await t.pumpAndSettle();

      expect(
        find.text(
          "Your Verified tick is paused - take a new face check to get it "
          "back.",
        ),
        findsOneWidget,
      );
      await t.tap(find.text("See why"));
      await t.pumpAndSettle();
      expect(find.text("Take a new face check"), findsOneWidget);
    });

    test("the screen says 'You're verified' only with the tick", () {
      expect(
        GetVerifiedScreen.showsVerified(
          profileVerified: false,
          alreadyVerified: false,
          latestStatus: "approved",
        ),
        isFalse,
      );
      expect(
        GetVerifiedScreen.showsVerified(
          profileVerified: true,
          alreadyVerified: false,
          latestStatus: "approved",
        ),
        isTrue,
      );
      // Offline - the profile couldn't be read: the old reading.
      expect(
        GetVerifiedScreen.showsVerified(
          profileVerified: null,
          alreadyVerified: false,
          latestStatus: "approved",
        ),
        isTrue,
      );
    });
  });

  group("squad chat", () {
    Widget chat() => const MaterialApp(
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
    testWidgets("comes from the profile now, and isn't asked here", (t) async {
      await t.pumpWidget(
        const MaterialApp(home: GetVerifiedScreen(alreadyVerified: false)),
      );
      await t.pumpAndSettle();

      // Sign-up asks for gender (1.0.7), so Get Verified no longer does.
      expect(find.text("Your gender"), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);

      // With no gender on the profile yet, it sends them to add it first.
      expect(
        find.text("Add your gender first - it's part of your profile."),
        findsOneWidget,
      );
      expect(find.text("Add your details"), findsOneWidget);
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
