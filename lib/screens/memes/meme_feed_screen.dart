import 'package:flutter/material.dart';

import '../../models/meme_model.dart';
import '../../services/post_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import 'create_post_screen.dart';
import 'post_actions.dart';

/// Everyone's posts, newest first - more coming as you scroll (Lokesh,
/// 22 Oct 2026: "while scrolling we can see more of them").
///
/// Each post as on Instagram (see [PostActions.postCard]): tap the photo
/// and it opens on its own with its comments; tap the name for everything
/// that person has posted. Hearts are saved (travel_post_likes), comments
/// have hearts of their own (supabase/v12_comments.sql).
class MemeFeedScreen extends StatefulWidget {
  const MemeFeedScreen({super.key, this.openCommentsFor});

  /// A post to open once the feed is in - from a "commented on your post"
  /// notification.
  final String? openCommentsFor;

  @override
  State<MemeFeedScreen> createState() => _MemeFeedScreenState();
}

class _MemeFeedScreenState extends State<MemeFeedScreen>
    with PostActions<MemeFeedScreen> {
  final ScrollController _scroll = ScrollController();

  List<TravelMeme> userPosts = const [];

  bool loadingPosts = true;
  bool _loadingMore = false;
  bool _more = false;
  bool _failed = false;

  /// [MemeFeedScreen.openCommentsFor] has been opened.
  bool _openedFromNotification = false;

  @override
  void initState() {
    super.initState();
    initPostActions();
    _scroll.addListener(_nearEnd);
    _loadPosts();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadPosts() async {
    final page = await PostService.page();

    if (!mounted) return;

    setState(() {
      loadingPosts = false;
      _failed = page == null;
      if (page != null) {
        userPosts = page.posts;
        _more = page.more;
      }
    });

    await loadPostExtras(userPosts);

    // Opened from a notification: that post, on its own, once.
    final want = widget.openCommentsFor;

    if (want != null && !_openedFromNotification && mounted) {
      _openedFromNotification = true;

      TravelMeme? post;
      for (final p in userPosts) {
        if (p.id == want) post = p;
      }
      post ??= await PostService.get(want);

      if (post != null && mounted) await openPost(post);
    }
  }

  /// More as the end comes near.
  void _nearEnd() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 900) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_more || loadingPosts) return;

    setState(() => _loadingMore = true);

    final page = await PostService.page(offset: userPosts.length);

    if (!mounted) return;

    // New posts since the first page push older ones down a place: never
    // the same post twice.
    final seen = {for (final p in userPosts) p.id};
    final fresh = [
      for (final p in page?.posts ?? const <TravelMeme>[])
        if (!seen.contains(p.id)) p,
    ];

    setState(() {
      _loadingMore = false;
      userPosts = [...userPosts, ...fresh];
      _more = page?.more ?? true;
    });

    await loadPostExtras(fresh);
  }

  @override
  void postUpdated(TravelMeme post) {
    setState(() {
      userPosts = [for (final p in userPosts) p.id == post.id ? post : p];
    });
  }

  @override
  void postRemoved(String id) {
    setState(() {
      userPosts = [
        for (final p in userPosts)
          if (p.id != id) p,
      ];
    });
  }

  @override
  Future<void> reloadPosts() async {
    setState(() => loadingPosts = true);
    await _loadPosts();
  }

  Future<void> _openCreatePost() async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreatePostScreen()),
    );

    if (posted == true && mounted) await reloadPosts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const LookBar(),

      // The look's main button: vermilion.
      floatingActionButton: FloatingActionButton(
        tooltip: "New post",
        onPressed: _openCreatePost,
        child: const Icon(Icons.add),
      ),

      body: RefreshIndicator(onRefresh: reloadPosts, child: _list()),
    );
  }

  Widget _title() {
    return const LookPageTitle(
      "Travel Humour",
      hint: "Funny moments from the road.",
      padding: EdgeInsets.only(bottom: 18),
    );
  }

  Widget _list() {
    final l = context.look;
    final posts = userPosts;

    if (!loadingPosts && posts.isEmpty) {
      return ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
        children: [
          _title(),
          if (_failed)
            LookEmpty(
              icon: Icons.cloud_off,
              title: "Couldn't load the posts",
              hint: "Check your connection and try again.",
              action: OutlinedButton(
                onPressed: reloadPosts,
                child: const Text("Try again"),
              ),
            )
          else
            LookEmpty(
              icon: Icons.photo_camera_outlined,
              title: "No posts yet",
              hint:
                  "Share a photo from your travels and it will show up "
                  "here for everyone.",
              action: ElevatedButton.icon(
                onPressed: _openCreatePost,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: const Text("Add the first post"),
              ),
            ),
        ],
      );
    }

    // The title, the posts, then a spinner while more come - or the end.
    final extra = loadingPosts || _loadingMore || !_more ? 1 : 0;

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 90),
      itemCount: 1 + posts.length + extra,
      itemBuilder: (context, index) {
        if (index == 0) return _title();
        index--;

        if (index < posts.length) return postCard(posts[index]);

        if (loadingPosts || _loadingMore) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
          child: Center(
            child: Text(
              "You're all caught up.",
              style: TextStyle(fontSize: 12.5, color: l.faint),
            ),
          ),
        );
      },
    );
  }
}
