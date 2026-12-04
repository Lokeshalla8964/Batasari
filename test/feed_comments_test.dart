// flutter test test/feed_comments_test.dart
//
// The feed shows the newest few comments under each post, with a box to
// write one right there (Lokesh's notebook, 4 Dec 2026).

import 'package:batasari/models/post_comment_model.dart';
import 'package:batasari/screens/memes/post_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group("the newest few", () {
    final row = {
      "post_id": "p1",
      "comments": 7,
      "latest": [
        {"id": "a", "name": "Meera", "body": "Lovely view!"},
        {"id": "b", "name": "", "body": "Which month is best?"},
        {"id": "c", "name": "Ravi", "body": "October.", "mine": true},
      ],
    };

    test("reads up to three, the oldest of them first", () {
      final s = PostCommentSummary.fromPreviewRow(row);

      expect(s.count, 7);
      expect([for (final c in s.shown) c.name], ["Meera", "Traveller", "Ravi"]);
      expect(s.shown.last.mine, isTrue);
      expect(s.lastName, "Ravi");
      expect(s.lastBody, "October.");
    });

    test("an older server's one comment still shows", () {
      final s = PostCommentSummary.fromRow({
        "post_id": "p1",
        "comments": 4,
        "last_name": "Meera",
        "last_body": "Lovely view!",
      });

      expect([for (final c in s.shown) c.body], ["Lovely view!"]);
      expect(PostCommentSummary.none.shown, isEmpty);
    });

    test("a comment just written joins the end, still three shown", () {
      final s = PostCommentSummary.fromPreviewRow(row).withNew(
        const PostCommentPreview(id: "", name: "Lokesh", body: "Going in Dec!"),
      );

      expect(s.count, 8);
      expect([for (final c in s.shown) c.name], ["Traveller", "Ravi", "Lokesh"]);

      final first = PostCommentSummary.none.withNew(
        const PostCommentPreview(id: "", name: "Lokesh", body: "First!"),
      );
      expect(first.count, 1);
      expect([for (final c in first.shown) c.body], ["First!"]);
    });
  });

  group("the box under a post", () {
    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      await Supabase.initialize(
        url: "https://test.invalid",
        publishableKey: "test-publishable-key",
      );
    });

    Future<List<String>> pump(
      WidgetTester tester,
      Future<String?> Function(String) send,
    ) async {
      final sent = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: FeedCommentBox(
                onSend: (text) {
                  sent.add(text);
                  return send(text);
                },
              ),
            ),
          ),
        ),
      );

      return sent;
    }

    testWidgets("send shows once something is typed, and clears after", (
      tester,
    ) async {
      final sent = await pump(tester, (_) async => null);

      expect(find.text("Add a comment…"), findsOneWidget);
      expect(find.byTooltip("Post comment"), findsNothing);

      await tester.enterText(find.byType(TextField), "  See you there!  ");
      await tester.pump();
      expect(find.byTooltip("Post comment"), findsOneWidget);

      await tester.tap(find.byTooltip("Post comment"));
      await tester.pumpAndSettle();

      expect(sent, ["See you there!"]);
      expect(find.text("See you there!"), findsNothing);
      expect(find.byTooltip("Post comment"), findsNothing);
    });

    testWidgets("a refusal is said in words, and the text stays", (
      tester,
    ) async {
      await pump(
        tester,
        (_) async => "Please leave out phone numbers and links.",
      );

      await tester.enterText(find.byType(TextField), "Call 98480 22338");
      await tester.pump();
      await tester.tap(find.byTooltip("Post comment"));
      await tester.pumpAndSettle();

      expect(
        find.text("Please leave out phone numbers and links."),
        findsOneWidget,
      );
      expect(find.text("Call 98480 22338"), findsOneWidget);
    });
  });
}
