import 'package:flutter/material.dart';

import '../../models/meme_model.dart';
import '../../services/post_service.dart';
import '../../widgets/look_page.dart';
import '../../widgets/post_comments_sheet.dart';
import 'post_actions.dart';

/// One post on its own page, like Instagram (Lokesh, 22 Oct 2026): the
/// photo big, its hearts and caption, and every comment under it, with
/// the box to write one at the bottom. Opened by tapping a post's photo,
/// "View all comments", or a notification about it.
///
/// Leaving says what happened, for the list that opened it: [deleted]
/// (its author deleted it here) or [blocked] (its author was blocked).
class PostScreen extends StatefulWidget {
  const PostScreen({
    super.key,
    this.post,
    this.postId,
    this.focusComment = false,
  }) : assert(post != null || postId != null);

  /// The post, when the opener has it; otherwise [postId] is looked up.
  final TravelMeme? post;
  final String? postId;

  /// Opens with the comment box ready to type in.
  final bool focusComment;

  static const String deleted = "deleted";
  static const String blocked = "blocked";

  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> with PostActions<PostScreen> {
  final FocusNode _commentFocus = FocusNode();

  TravelMeme? _post;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    initPostActions();

    final given = widget.post;
    if (given != null) {
      _post = given;
      _loading = false;
      loadPostExtras([given]);
    } else {
      _fetch();
    }
  }

  @override
  void dispose() {
    _commentFocus.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final found = await PostService.get(widget.postId!);

    if (!mounted) return;

    setState(() {
      _post = found;
      _loading = false;
    });

    if (found != null) await loadPostExtras([found]);
  }

  @override
  void postUpdated(TravelMeme post) => setState(() => _post = post);

  @override
  void postRemoved(String id) => Navigator.pop(context, PostScreen.deleted);

  @override
  Future<void> reloadPosts() async =>
      Navigator.pop(context, PostScreen.blocked);

  @override
  Widget build(BuildContext context) {
    final post = _post;

    final Widget body;

    if (_loading) {
      body = const Center(child: CircularProgressIndicator(strokeWidth: 2));
    } else if (post == null) {
      body = const LookEmpty(
        icon: Icons.hide_image_outlined,
        title: "This post is gone",
        hint: "Its author may have deleted it.",
      );
    } else {
      body = PostCommentsView(
        // A new view for a new post (one opened from another's page).
        key: ValueKey(post.id),
        post: post,
        asPage: true,
        focusInput: widget.focusComment,
        inputFocus: _commentFocus,
        header: postCard(
          post,
          big: true,
          onComment: () => _commentFocus.requestFocus(),
        ),
        onChanged: (summary) {
          if (mounted) setState(() => commentSummaries[post.id] = summary);
        },
      );
    }

    return Scaffold(
      appBar: const LookBar(title: "Post"),
      body: body,
    );
  }
}
