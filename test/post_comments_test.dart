import 'package:batasari/models/post_comment_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> row(
    String id, {
    String? parent,
    String name = "Ravi",
    int minute = 0,
  }) => {
    "id": id,
    "parent_id": parent,
    "user_id": "u-$id",
    "name": name,
    "avatar_url": null,
    "verified": id == "a",
    "body": "comment $id",
    "created_at": DateTime.utc(2026, 10, 19, 10, minute).toIso8601String(),
    "likes": id == "a" ? 3 : 0,
    "liked": id == "a",
    "mine": id == "c",
    "can_delete": id == "c",
  };

  test("replies sit under the comment they answer, in order", () {
    final page = PostCommentsPage.fromJson({
      "comments_off": false,
      "is_owner": true,
      "comments": [
        row("a", minute: 1),
        row("b", minute: 2),
        row("a1", parent: "a", minute: 3),
        row("c", minute: 4),
        row("a2", parent: "a", minute: 5),
      ],
    });

    expect([for (final c in page.threaded) c.id], ["a", "a1", "a2", "b", "c"]);
    expect(page.isOwner, isTrue);
    expect(page.threaded[1].isReply, isTrue);
  });

  test("a comment reads hearts, the tick and who may delete it", () {
    final c = PostComment.fromJson(row("a"));

    expect(c.likes, 3);
    expect(c.liked, isTrue);
    expect(c.verified, isTrue);
    expect(c.canDelete, isFalse);

    final unliked = c.withHeart(liked: false, likes: 2);
    expect(unliked.liked, isFalse);
    expect(unliked.likes, 2);
    expect(unliked.body, c.body);
  });

  test("no name becomes Traveller", () {
    expect(PostComment.fromJson(row("x", name: " ")).name, "Traveller");
  });

  test("the feed line: count and the newest comment", () {
    final s = PostCommentSummary.fromRow({
      "post_id": "p",
      "comments": 12,
      "last_name": "Meera",
      "last_body": "Going there next week",
    });

    expect(s.count, 12);
    expect(s.lastName, "Meera");
    expect(PostCommentSummary.none.count, 0);
  });
}
