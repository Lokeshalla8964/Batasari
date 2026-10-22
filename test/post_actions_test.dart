import 'package:batasari/models/meme_model.dart';
import 'package:batasari/screens/memes/post_actions.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A bare screen with the post actions, to call their plain helpers.
class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with PostActions<_Host> {
  @override
  void postUpdated(TravelMeme post) {}

  @override
  void postRemoved(String id) {}

  @override
  Future<void> reloadPosts() async {}

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  group("How long ago", () {
    final now = DateTime.now();

    test("short, for a post in a list", () {
      expect(PostActions.ago(now), "just now");
      expect(
        PostActions.ago(now.subtract(const Duration(minutes: 5))),
        "5m ago",
      );
      expect(PostActions.ago(now.subtract(const Duration(hours: 2))), "2h ago");
      expect(PostActions.ago(now.subtract(const Duration(days: 3))), "3d ago");
      expect(PostActions.ago(null), "");
    });

    test("in words, for a post on its own", () {
      expect(
        PostActions.ago(now.subtract(const Duration(hours: 1)), long: true),
        "1 hour ago",
      );
      expect(
        PostActions.ago(now.subtract(const Duration(hours: 2)), long: true),
        "2 hours ago",
      );
      expect(
        PostActions.ago(now.subtract(const Duration(days: 1)), long: true),
        "1 day ago",
      );
    });
  });

  testWidgets("a post's name: the profile's, the post's, or Traveller", (
    tester,
  ) async {
    await tester.pumpWidget(const _Host());
    final host = tester.state<_HostState>(find.byType(_Host));

    const post = TravelMeme(
      id: "p1",
      caption: "Sunrise",
      imageUrl: "",
      category: "From travellers",
      authorName: "Meera K",
      authorId: "u1",
    );

    expect(host.nameOf(post), "Meera K");

    host.authors["u1"] = (name: "Meera", avatarUrl: null, verified: true);
    expect(host.nameOf(post), "Meera");

    const nobody = TravelMeme(
      id: "p2",
      caption: "",
      imageUrl: "",
      category: "From travellers",
    );
    expect(host.nameOf(nobody), "Traveller");
  });

  test("a post with a new caption, or comments off", () {
    const post = TravelMeme(
      id: "p1",
      caption: "Old",
      imageUrl: "x",
      category: "From travellers",
      authorId: "u1",
    );

    final edited = post.copyWith(caption: "New");
    expect(edited.caption, "New");
    expect(edited.authorId, "u1");
    expect(edited.commentsOff, isFalse);

    expect(post.copyWith(commentsOff: true).commentsOff, isTrue);
  });
}
