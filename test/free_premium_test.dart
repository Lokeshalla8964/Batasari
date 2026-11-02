import 'package:batasari/screens/profile/have_a_code_dialog.dart';
import 'package:batasari/screens/profile/invite_friends_screen.dart';
import 'package:batasari/services/free_premium_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Free Premium for new travellers (Lokesh, 2 Nov 2026): a free month
/// for tagging @batasariapp, friend codes (5 days for the new friend, 15
/// once for the one who shared), new accounts only, each gift once. The database decides; the
/// app says what happened in plain words.

void main() {
  group("what a code did", () {
    test("the free month: 30 days and the new end date", () {
      final r = CodeResult.fromJson({
        "ok": true,
        "kind": "tag",
        "days": 30,
        "premium_until": "2026-12-02T10:00:00Z",
      });

      expect(r.ok, isTrue);
      expect(r.title, "1 month of Premium is yours");
      expect(r.message, "Premium is on until 2 Dec. Enjoy your trips!");
    });

    test("a friend's code: 5 days", () {
      final r = CodeResult.fromJson({
        "ok": true,
        "kind": "friend",
        "days": 5,
        "premium_until": "2026-11-07T10:00:00Z",
      });

      expect(r.title, "5 days of Premium are yours");
      expect(r.message, contains("7 Nov"));
    });

    test("every refusal says why, in plain words", () {
      String why(String reason) => CodeResult.fromJson({"ok": false, "reason": reason}).message;

      expect(why("not_new"), "Codes are for new accounts - made in the last 30 days.");
      expect(why("already_tag"), contains("once for each person"));
      expect(why("already_friend"), contains("once for each person"));
      expect(why("used"), contains("already been used"));
      expect(why("not_yours"), contains("another Batasari account"));
      expect(why("expired"), contains("14 days"));
      expect(why("own_code"), contains("your own code"));
      expect(why("swap"), contains("each other's codes"));
      expect(why("too_many_tries"), contains("tomorrow"));
      expect(why("offer_off"), contains("ended"));
      expect(CodeResult.failed.message, contains("connection"));
    });
  });

  group("invite friends", () {
    test("counts, and the sharer's 15 days once", () {
      final waiting = Invites.fromJson({
        "code": "E0000000",
        "friends_on": true,
        "friends_joined": 2,
        "friends_verified": 0,
        "bonus_days": 0,
        "bonus_max": 15,
        "friend_days": 5,
        "bonus_each": 15,
      });
      final got = Invites.fromJson({"code": "E0000000", "friends_joined": 2, "friends_verified": 1, "bonus_days": 15});

      expect(waiting.earnedLine, "2 friends joined · 0 verified");
      expect(waiting.bonusDone, isFalse);
      expect(got.bonusDone, isTrue);
      expect(got.earnedLine, "2 friends joined · 1 verified · you got your 15 days");
      expect(const Invites(code: "E0000000").earnedLine, "No friends have joined with your code yet.");
    });

    test("the shared message carries the code, and the offer only while it's on", () {
      const on = Invites(code: "E0000000");
      const off = Invites(code: "E0000000", friendsOn: false);

      expect(on.shareText, contains("type my code E0000000 - you get 5 days of Premium free"));
      for (final text in [on.shareText, off.shareText]) {
        expect(text, contains("Android: https://play.google.com/store/apps/details?id=com.batasari.app"));
        expect(text, contains("iPhone or computer: https://app.batasariapp.com"));
      }
      expect(off.shareText, isNot(contains("Premium")));
      expect(off.shareText, contains("My Batasari ID is E0000000"));
    });
  });

  testWidgets("Have a code?: a wrong code says why; a right one turns Premium on", (t) async {
    final tried = <String>[];
    bool? closedWith;

    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  closedWith = await showDialog<bool>(
                    context: context,
                    builder: (_) => HaveACodeDialog(
                      invites: () async => Invites.fromJson({
                        "code": "A5A00000",
                        "tag_on": true,
                        "had_tag": false,
                        "new_until": DateTime.now().add(const Duration(days: 20)).toIso8601String(),
                      }),
                      redeem: (code) async {
                        tried.add(code);
                        return code == "BT-K7Q2-M9XP"
                            ? CodeResult.fromJson({
                                "ok": true,
                                "kind": "tag",
                                "days": 30,
                                "premium_until": "2026-12-02T10:00:00Z",
                              })
                            : CodeResult.fromJson({"ok": false, "reason": "not_new"});
                      },
                    ),
                  );
                },
                child: const Text("open"),
              ),
            ),
          ),
        ),
      ),
    );

    await t.tap(find.text("open"));
    await t.pumpAndSettle();
    expect(find.text("Have a code?"), findsOneWidget);
    // A new account without its month yet: how to get a code, with its ID.
    expect(find.text("No code yet?"), findsOneWidget);
    expect(find.text("A5A00000"), findsOneWidget);
    expect(find.textContaining("Follow @batasariapp"), findsOneWidget);

    await t.enterText(find.byType(TextField), "A1B2C3D4");
    await t.tap(find.text("Use code"));
    await t.pumpAndSettle();
    expect(find.text("Codes are for new accounts - made in the last 30 days."), findsOneWidget);

    await t.enterText(find.byType(TextField), " BT-K7Q2-M9XP ");
    await t.tap(find.text("Use code"));
    await t.pumpAndSettle();
    expect(tried, ["A1B2C3D4", "BT-K7Q2-M9XP"]);
    expect(find.text("1 month of Premium is yours"), findsOneWidget);
    expect(find.text("Premium is on until 2 Dec. Enjoy your trips!"), findsOneWidget);

    await t.tap(find.text("Done"));
    await t.pumpAndSettle();
    expect(closedWith, isTrue);
  });

  testWidgets("Have a code?: no how-to once the month was had", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HaveACodeDialog(
            invites: () async => Invites.fromJson({
              "code": "A5A00000",
              "tag_on": true,
              "had_tag": true,
              "new_until": DateTime.now().add(const Duration(days: 20)).toIso8601String(),
            }),
            redeem: (_) async => CodeResult.failed,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text("Have a code?"), findsOneWidget);
    expect(find.text("No code yet?"), findsNothing);
  });

  testWidgets("Invite friends: the code, what friends get, the counts, and Share", (t) async {
    String? shared;

    await t.pumpWidget(
      MaterialApp(
        home: InviteFriendsScreen(
          load: () async => Invites.fromJson({
            "code": "E0000000",
            "friends_on": true,
            "friends_joined": 3,
            "friends_verified": 3,
            "bonus_days": 15,
            "bonus_max": 15,
            "friend_days": 5,
            "bonus_each": 15,
          }),
          share: (text) async {
            shared = text;
            return true;
          },
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text("YOUR CODE"), findsOneWidget);
    expect(find.text("E0000000"), findsOneWidget);
    expect(find.textContaining("gets 5 days of Premium free"), findsOneWidget);
    expect(find.textContaining("You've had your 15 days"), findsOneWidget);
    expect(find.text("3 friends joined · 3 verified · you got your 15 days"), findsOneWidget);

    await t.tap(find.text("Share with friends"));
    await t.pump();
    expect(shared, contains("type my code E0000000"));
  });

  testWidgets("Invite friends after the offer ends: just the ID, no Premium promise", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: InviteFriendsScreen(
          load: () async => Invites.fromJson({"code": "E0000000", "friends_on": false}),
          share: (_) async => true,
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text("YOUR BATASARI ID"), findsOneWidget);
    expect(find.textContaining("15 days"), findsNothing);
    expect(find.textContaining("earned"), findsNothing);
  });
}
