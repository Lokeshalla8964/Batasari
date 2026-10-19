import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../models/meme_model.dart';
import '../../models/post_comment_model.dart';
import '../../services/auth_service.dart';
import '../../services/post_service.dart';
import '../../services/share_service.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/post_comments_sheet.dart';
import 'create_post_screen.dart';
import '../../widgets/block_person.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// A scrollable feed of travel humour.
///
/// Real user posts only (from `travel_posts`, via PostService), newest
/// first. Likes are saved (travel_post_likes) and counted; comments,
/// with a heart on each, open in a sheet (supabase/v12_comments.sql).
class MemeFeedScreen extends StatefulWidget {
  const MemeFeedScreen({super.key, this.openCommentsFor});

  /// A post whose comments open once the feed is in - from a "commented
  /// on your post" notification.
  final String? openCommentsFor;

  @override
  State<MemeFeedScreen> createState() => _MemeFeedScreenState();
}

class _MemeFeedScreenState extends State<MemeFeedScreen> {
  /// Posts I've liked, and how many likes each post has - both from the
  /// server, so they're the same everywhere and the poster sees them.
  final Set<String> liked = {};
  final Map<String, int> likeCounts = {};

  /// How many comments each post has, and the newest one.
  final Map<String, PostCommentSummary> commentSummaries = {};

  /// [MemeFeedScreen.openCommentsFor] has been opened.
  bool _openedFromNotification = false;

  /// Hides the Instagram button when Instagram is not installed, so it
  /// is never a button that can only fail.
  bool hasInstagram = false;

  /// Guards against a second tap while an image is still downloading.
  String? sharingId;

  List<TravelMeme> userPosts = const [];

  bool loadingPosts = true;

  @override
  void initState() {
    super.initState();
    _checkInstagram();
    _loadPosts();
  }

  Future<void> _checkInstagram() async {
    final ok = await ShareService.hasInstagram();

    if (!mounted) {
      return;
    }

    setState(() => hasInstagram = ok);
  }

  Future<void> _loadPosts() async {
    final posts = await PostService.feed();

    if (!mounted) {
      return;
    }

    setState(() {
      userPosts = posts;
      loadingPosts = false;
    });

    final ids = [for (final p in posts) p.id];
    final results = await Future.wait([
      PostService.likes(ids),
      PostService.commentSummaries(ids),
    ]);

    if (!mounted) return;

    final likes = results[0] as ({Map<String, int> counts, Set<String> mine});
    final summaries = results[1] as Map<String, PostCommentSummary>;

    setState(() {
      liked
        ..clear()
        ..addAll(likes.mine);
      likeCounts
        ..clear()
        ..addAll(likes.counts);
      commentSummaries
        ..clear()
        ..addAll(summaries);
    });

    // Opened from a notification: that post's comments, once.
    final want = widget.openCommentsFor;

    if (want != null && !_openedFromNotification) {
      _openedFromNotification = true;

      for (final p in posts) {
        if (p.id == want) {
          _openComments(p);
          break;
        }
      }
    }
  }

  // ============================================================
  // COMMENTS
  // ============================================================

  void _openComments(TravelMeme meme, {bool focus = false}) {
    showPostComments(
      context,
      post: meme,
      focusInput: focus,
      onChanged: (summary) {
        if (mounted) setState(() => commentSummaries[meme.id] = summary);
      },
    );
  }

  Future<void> _setCommentsOff(TravelMeme meme, bool off) async {
    final ok = await PostService.setCommentsOff(meme.id, off);

    if (!mounted) return;

    if (!ok) {
      _say("Couldn't change that. Check your connection.");
      return;
    }

    _say(
      off
          ? "Comments are off for this post."
          : "Comments are on again for this post.",
    );

    await _loadPosts();
  }

  Future<void> _openCreatePost() async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreatePostScreen()),
    );

    if (posted == true) {
      setState(() => loadingPosts = true);
      _loadPosts();
    }
  }

  void _say(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ============================================================
  // SHARING
  // ============================================================

  Future<void> _shareToStory(TravelMeme meme) async {
    setState(() => sharingId = meme.id);

    final ok = await ShareService.shareToInstagramStory(
      imageUrl: meme.imageUrl,
    );

    if (!mounted) {
      return;
    }

    setState(() => sharingId = null);

    if (!ok) {
      // Falls back rather than dead-ending: Instagram may be missing,
      // or the image may not have downloaded.
      final shared = await ShareService.shareImage(
        imageUrl: meme.imageUrl,
        caption: meme.caption,
      );

      if (!shared) {
        _say("Could not load the image to share. Check your connection.");
      }
    }
  }

  // ============================================================
  // EDITING
  // ============================================================

  /// Whether the signed-in user wrote this post. Curated memes have no
  /// author at all, so they are never editable.
  bool _isMine(TravelMeme meme) {
    final uid = AuthService.user?.id;

    return uid != null && meme.authorId == uid;
  }

  Future<void> _editCaption(TravelMeme meme) async {
    final controller = TextEditingController(text: meme.caption);

    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Edit caption"),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: "Say something about this photo",
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Cancel"),
          ),

          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text("Save"),
          ),
        ],
      ),
    );

    // Deferred one frame, not disposed immediately: the field was
    // focused (autofocus: true), and closing the dialog sends it a
    // focus-change notification that the framework processes on the
    // next frame. Disposing right here beat that notification to it -
    // "TextEditingController used after being disposed" - which is
    // real, not cosmetic: it cascades into a second, unrelated-looking
    // assertion ('_dependents.isEmpty') that took a live phone crash to
    // trace back to this one line.
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());

    // Cancelled, or saved without actually changing anything.
    if (saved == null || saved == meme.caption.trim()) {
      return;
    }

    final ok = await PostService.updateCaption(id: meme.id, caption: saved);

    if (!mounted) {
      return;
    }

    if (!ok) {
      _say("Could not save the caption. Check your connection.");
      return;
    }

    setState(() => loadingPosts = true);
    await _loadPosts();
  }

  Future<void> _deletePost(TravelMeme meme) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Delete this post?"),
        content: const Text(
          "It will be removed from the feed for everyone. This can't be "
          "undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.look.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) {
      return;
    }

    final ok = await PostService.delete(id: meme.id, imageUrl: meme.imageUrl);

    if (!mounted) {
      return;
    }

    if (!ok) {
      _say("Could not delete the post. Check your connection.");
      return;
    }

    _say("Post deleted.");

    setState(() => loadingPosts = true);
    await _loadPosts();
  }

  Future<void> toggleLike(TravelMeme meme) async {
    if (!AuthService.isSignedIn) {
      _say("Sign in to like posts.");
      return;
    }

    final nowLiked = !liked.contains(meme.id);

    // Straight away on screen; put back if it couldn't be saved.
    void apply(bool on) {
      setState(() {
        if (on) {
          liked.add(meme.id);
          likeCounts[meme.id] = (likeCounts[meme.id] ?? 0) + 1;
        } else {
          liked.remove(meme.id);
          likeCounts[meme.id] = ((likeCounts[meme.id] ?? 1) - 1)
              .clamp(0, 1 << 30)
              .toInt();
        }
      });
    }

    apply(nowLiked);

    final ok = await PostService.setLiked(meme.id, nowLiked);

    if (!ok && mounted) {
      apply(!nowLiked);
      _say("Couldn't save that. Check your connection.");
    }
  }

  // ============================================================
  // SHARE, REPORT, BLOCK
  // ============================================================

  /// Share through the phone's share sheet - WhatsApp, Instagram,
  /// anything. On the website the browser's own share sheet opens.
  Future<void> _share(TravelMeme meme) async {
    final text =
        "${meme.caption.trim().isEmpty ? "A travel moment" : "\u201c${meme.caption.trim()}\u201d"}"
        "${meme.authorName != null ? " - ${meme.authorName}" : ""}"
        " on Batasari\nhttps://app.batasariapp.com";

    if (kIsWeb) {
      await ShareService.shareText(text);
      return;
    }

    setState(() => sharingId = meme.id);

    final ok = await ShareService.shareImage(
      imageUrl: meme.imageUrl,
      caption: text,
    );

    if (!mounted) return;

    setState(() => sharingId = null);

    if (!ok) await ShareService.shareText(text);
  }

  Future<void> _report(TravelMeme meme) async {
    if (!AuthService.isSignedIn) {
      _say("Sign in to report a post.");
      return;
    }

    final reason = TextEditingController();

    final send = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Report this post?"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "It goes to the Batasari team as an urgent safety report. "
              "They'll check it and remove it if it breaks the rules.",
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              maxLength: 300,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: "What's wrong with it? (optional)",
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Report"),
          ),
        ],
      ),
    );

    final text = reason.text;
    reason.dispose();

    if (send != true || !mounted) return;

    final ok = await PostService.report(meme, text);

    _say(
      ok
          ? "Thanks - our team will look at it."
          : "Couldn't send the report. Check your connection.",
    );
  }

  Future<void> _block(TravelMeme meme) async {
    final authorId = meme.authorId;
    if (authorId == null) return;

    final blocked = await confirmAndBlock(
      context,
      userId: authorId,
      name: meme.authorName?.trim().isNotEmpty == true
          ? meme.authorName!.trim()
          : "this traveller",
    );

    if (blocked && mounted) {
      setState(() => loadingPosts = true);
      _loadPosts();
    }
  }

  static String _ago(DateTime? at) {
    if (at == null) return "";
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return "just now";
    if (m < 60) return "${m}m ago";
    if (m < 60 * 24) return "${m ~/ 60}h ago";
    if (m < 60 * 24 * 7) return "${m ~/ (60 * 24)}d ago";
    return "${at.day}/${at.month}/${at.year}";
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

      body: _buildFeedList(),
    );
  }

  Widget _title() {
    return const LookPageTitle(
      "Travel Humour",
      hint: "Funny moments from the road.",
      padding: EdgeInsets.only(bottom: 18),
    );
  }

  Widget _buildFeedList() {
    // Real user posts only. This used to append a hardcoded
    // `travelMemes` list of stock photos, so a brand-new user with an
    // empty feed still saw a wall of posts that nobody had made.
    final feedItems = userPosts;

    if (!loadingPosts && feedItems.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
        children: [_title(), _emptyState()],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 90),
      itemCount: feedItems.length + (loadingPosts ? 1 : 0) + 1,
      itemBuilder: (context, index) {
        // The page's name first.
        if (index == 0) return _title();
        index--;

        if (loadingPosts && index == 0) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 18),
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        final item = feedItems[index - (loadingPosts ? 1 : 0)];

        return _memeCard(item);
      },
    );
  }

  Widget _emptyState() {
    return LookEmpty(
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
    );
  }

  Widget _memeCard(TravelMeme meme) {
    final isLiked = liked.contains(meme.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      decoration: context.look.card(radius: 24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              NetworkPhoto(
                url: meme.imageUrl,
                height: 240,
                width: double.infinity,
                radius: 0,
                fallbackIcon: Icons.sentiment_very_satisfied,
              ),

              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    meme.category,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meme.caption,
                  style: TextStyle(
                    fontSize: 15.5,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                    color: context.look.ink,
                  ),
                ),

                if (meme.authorName != null) ...[
                  const SizedBox(height: 4),

                  Text(
                    "Posted by ${meme.authorName}"
                    "${meme.createdAt != null ? " · ${_ago(meme.createdAt)}" : ""}",
                    style: TextStyle(fontSize: 12.5, color: context.look.soft),
                  ),
                ],
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => toggleLike(meme),
                  icon: Icon(
                    isLiked ? Icons.favorite : Icons.favorite_border,
                    color: isLiked ? context.look.danger : context.look.soft,
                    size: 22,
                  ),
                ),

                Text(
                  (likeCounts[meme.id] ?? 0) > 0
                      ? "${likeCounts[meme.id]}"
                      : (isLiked ? "Liked" : "Like"),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isLiked ? context.look.danger : context.look.soft,
                  ),
                ),

                if (PostService.commentsAvailable) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: "Comments",
                    onPressed: () => _openComments(meme),
                    icon: Icon(
                      Icons.chat_bubble_outline,
                      color: context.look.soft,
                      size: 21,
                    ),
                  ),
                  if ((commentSummaries[meme.id]?.count ?? 0) > 0)
                    GestureDetector(
                      onTap: () => _openComments(meme),
                      child: Text(
                        "${commentSummaries[meme.id]!.count}",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.look.soft,
                        ),
                      ),
                    ),
                ],

                const Spacer(),

                if (sharingId == meme.id)
                  const Padding(
                    padding: EdgeInsets.only(right: 14),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else ...[
                  IconButton(
                    tooltip: "Share",
                    onPressed: () => _share(meme),
                    icon: Icon(
                      Icons.share_outlined,
                      color: context.look.soft,
                      size: 21,
                    ),
                  ),

                  if (hasInstagram)
                    IconButton(
                      tooltip: "Share to Instagram story",
                      onPressed: () => _shareToStory(meme),
                      icon: const _InstagramIcon(size: 21),
                    ),

                  if (_isMine(meme))
                    PopupMenuButton<String>(
                      tooltip: "Your post",
                      icon: Icon(Icons.more_horiz, color: context.look.soft),
                      onSelected: (value) {
                        if (value == "edit") _editCaption(meme);
                        if (value == "delete") _deletePost(meme);
                        if (value == "comments") {
                          _setCommentsOff(meme, !meme.commentsOff);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: "edit",
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.edit_outlined),
                            title: Text("Edit caption"),
                          ),
                        ),
                        if (PostService.commentsAvailable)
                          PopupMenuItem(
                            value: "comments",
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                meme.commentsOff
                                    ? Icons.chat_bubble_outline
                                    : Icons.comments_disabled_outlined,
                              ),
                              title: Text(
                                meme.commentsOff
                                    ? "Turn on comments"
                                    : "Turn off comments",
                              ),
                            ),
                          ),
                        PopupMenuItem(
                          value: "delete",
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.delete_outline,
                              color: context.look.danger,
                            ),
                            title: Text(
                              "Delete post",
                              style: TextStyle(color: context.look.danger),
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (meme.authorId != null)
                    // Someone else's post: report it, or block them.
                    PopupMenuButton<String>(
                      tooltip: "More",
                      icon: Icon(Icons.more_horiz, color: context.look.soft),
                      onSelected: (value) {
                        if (value == "report") _report(meme);
                        if (value == "block") _block(meme);
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: "report",
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.flag_outlined),
                            title: Text("Report post"),
                          ),
                        ),
                        PopupMenuItem(
                          value: "block",
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.block,
                              color: context.look.danger,
                            ),
                            title: Text(
                              "Block this person",
                              style: TextStyle(color: context.look.danger),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),

          if (PostService.commentsAvailable) _commentLines(meme),
        ],
      ),
    );
  }

  /// Under a post, as on Instagram: "View all 12 comments", the newest
  /// one, and "Add a comment…".
  Widget _commentLines(TravelMeme meme) {
    final l = context.look;
    final s = commentSummaries[meme.id] ?? PostCommentSummary.none;
    final open = meme.commentsOff == false || _isMine(meme);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.count > 1)
            GestureDetector(
              onTap: () => _openComments(meme),
              child: Text(
                "View all ${s.count} comments",
                style: TextStyle(fontSize: 13, color: l.soft),
              ),
            ),
          if (s.count > 0 && (s.lastBody ?? "").isNotEmpty)
            GestureDetector(
              onTap: () => _openComments(meme),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 13.5, height: 1.4, color: l.ink),
                    children: [
                      TextSpan(
                        text: "${s.lastName ?? "Traveller"}  ",
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: s.lastBody),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          if (open)
            GestureDetector(
              onTap: () => _openComments(meme, focus: true),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    ValueListenableBuilder<String?>(
                      valueListenable: AuthService.avatarUrl,
                      builder: (_, url, _) => LookAvatar(
                        name: AuthService.displayName,
                        photo: url,
                        radius: 13,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      "Add a comment…",
                      style: TextStyle(fontSize: 13.5, color: l.faint),
                    ),
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                "Comments are off for this post.",
                style: TextStyle(fontSize: 12.5, color: l.faint),
              ),
            ),
        ],
      ),
    );
  }
}

/// The Instagram glyph, drawn rather than bundled.
///
/// Material has no Instagram icon, and the camera icon that stood here
/// did not read as "Instagram" to anyone. Pulling in a brand-icon
/// package for a single glyph is not worth the dependency, so the mark
/// is composed from its three parts - a rounded square, a circle, and
/// a dot near the top right - and tinted with Instagram's gradient.
class _InstagramIcon extends StatelessWidget {
  final double size;

  const _InstagramIcon({this.size = 21});

  @override
  Widget build(BuildContext context) {
    const gradient = LinearGradient(
      begin: Alignment.bottomLeft,
      end: Alignment.topRight,
      colors: [
        Color(0xFFF58529),
        Color(0xFFDD2A7B),
        Color(0xFF8134AF),
        Color(0xFF515BD4),
      ],
    );

    // The parts are drawn in white so the shader paints all of them.
    final stroke = size * 0.09;

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => gradient.createShader(bounds),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: stroke),
                borderRadius: BorderRadius.circular(size * 0.3),
              ),
            ),

            Container(
              width: size * 0.45,
              height: size * 0.45,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: stroke),
              ),
            ),

            Positioned(
              top: size * 0.16,
              right: size * 0.16,
              child: Container(
                width: size * 0.13,
                height: size * 0.13,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.look.surface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
