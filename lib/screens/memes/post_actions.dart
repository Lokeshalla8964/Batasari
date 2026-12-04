import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../models/meme_model.dart';
import '../../models/post_comment_model.dart';
import '../../services/auth_service.dart';
import '../../services/post_service.dart';
import '../../services/public_profiles.dart';
import '../../services/share_service.dart';
import '../../theme/look.dart';
import '../../widgets/block_person.dart';
import '../../widgets/look_page.dart';
import '../../widgets/network_photo.dart';
import 'person_posts_screen.dart';
import 'post_screen.dart';

/// What every list of posts can do - the feed, one person's posts, and a
/// post opened on its own (Lokesh, 22 Oct 2026: posts open like
/// Instagram). Each screen keeps its own hearts, comment counts and
/// posters' photos, and says what happens to its list when a post is
/// changed, deleted, or its poster blocked.
mixin PostActions<T extends StatefulWidget> on State<T> {
  /// Posts I've hearted, and each post's hearts - from the server, so the
  /// poster sees them too.
  final Set<String> liked = {};
  final Map<String, int> likeCounts = {};

  /// How many comments each post has, and the newest one.
  final Map<String, PostCommentSummary> commentSummaries = {};

  /// Posters' names, photos and Verified ticks.
  final Map<String, PublicProfile> authors = {};

  /// The Instagram story button shows only with Instagram installed.
  bool hasInstagram = false;

  /// A post whose photo is downloading to share.
  String? sharingId;

  /// A post on this screen changed: a new caption, comments off or on.
  void postUpdated(TravelMeme post);

  /// A post on this screen is gone: deleted.
  void postRemoved(String id);

  /// Someone was blocked: this screen's posts again, without theirs.
  Future<void> reloadPosts();

  /// Whether tapping a poster's name opens their posts - not on their
  /// own page.
  bool get canOpenPerson => true;

  void initPostActions() {
    ShareService.hasInstagram().then((ok) {
      if (mounted) setState(() => hasInstagram = ok);
    });
  }

  /// Hearts, comment counts and posters for [posts], all at once.
  Future<void> loadPostExtras(List<TravelMeme> posts) async {
    final ids = [for (final p in posts) p.id];
    if (ids.isEmpty) return;

    final people = {
      for (final p in posts)
        if (p.authorId != null && !authors.containsKey(p.authorId)) p.authorId!,
    };

    final results = await Future.wait([
      PostService.likes(ids),
      PostService.commentPreviews(ids),
      PublicProfiles.of(people),
    ]);

    if (!mounted) return;

    final likes = results[0] as ({Map<String, int> counts, Set<String> mine});
    final summaries = results[1] as Map<String, PostCommentSummary>;
    final found = results[2] as Map<String, PublicProfile>;

    setState(() {
      for (final id in ids) {
        liked.remove(id);
        likeCounts.remove(id);
        commentSummaries.remove(id);
      }
      liked.addAll(likes.mine);
      likeCounts.addAll(likes.counts);
      commentSummaries.addAll(summaries);
      authors.addAll(found);
    });
  }

  // ============================================================
  // OPENING
  // ============================================================

  /// The post on its own page, its comments under it. Back here: its
  /// hearts, comments and caption as they are now.
  Future<void> openPost(TravelMeme post, {bool focus = false}) async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => PostScreen(post: post, focusComment: focus),
      ),
    );

    if (!mounted) return;

    if (result == PostScreen.deleted) {
      postRemoved(post.id);
      return;
    }
    if (result == PostScreen.blocked) {
      await reloadPosts();
      return;
    }

    final fresh = await PostService.get(post.id);
    if (!mounted) return;

    if (fresh != null) postUpdated(fresh);
    await loadPostExtras([fresh ?? post]);
  }

  /// Everything one person has posted.
  Future<void> openPerson(TravelMeme post) async {
    final id = post.authorId;
    if (id == null || !canOpenPerson) return;

    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => PersonPostsScreen(userId: id, name: nameOf(post)),
      ),
    );

    if (result == PostScreen.blocked && mounted) await reloadPosts();
  }

  String nameOf(TravelMeme post) {
    final known = authors[post.authorId]?.name?.trim();
    if (known != null && known.isNotEmpty) return known;

    final given = post.authorName?.trim();
    return given != null && given.isNotEmpty ? given : "Traveller";
  }

  bool isMine(TravelMeme post) {
    final uid = AuthService.user?.id;
    return uid != null && post.authorId == uid;
  }

  void say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ============================================================
  // HEARTS
  // ============================================================

  Future<void> toggleLike(TravelMeme post) async {
    if (!AuthService.isSignedIn) {
      say("Sign in to like posts.");
      return;
    }

    final on = !liked.contains(post.id);

    // Straight away on screen; put back if it couldn't be saved.
    void apply(bool like) {
      setState(() {
        if (like) {
          liked.add(post.id);
          likeCounts[post.id] = (likeCounts[post.id] ?? 0) + 1;
        } else {
          liked.remove(post.id);
          likeCounts[post.id] = ((likeCounts[post.id] ?? 1) - 1)
              .clamp(0, 1 << 30)
              .toInt();
        }
      });
    }

    apply(on);

    final ok = await PostService.setLiked(post.id, on);

    if (!ok && mounted) {
      apply(!on);
      say("Couldn't save that. Check your connection.");
    }
  }

  // ============================================================
  // SHARING
  // ============================================================

  /// Through the phone's share sheet - WhatsApp, Instagram, anything. On
  /// the website the browser's own share sheet opens.
  Future<void> sharePost(TravelMeme post) async {
    final text =
        "${post.caption.trim().isEmpty ? "A travel moment" : "“${post.caption.trim()}”"}"
        " - ${nameOf(post)} on Batasari\nhttps://app.batasariapp.com";

    if (kIsWeb) {
      await ShareService.shareText(text);
      return;
    }

    setState(() => sharingId = post.id);

    final ok = await ShareService.shareImage(
      imageUrl: post.imageUrl,
      caption: text,
    );

    if (!mounted) return;

    setState(() => sharingId = null);

    if (!ok) await ShareService.shareText(text);
  }

  Future<void> shareToStory(TravelMeme post) async {
    setState(() => sharingId = post.id);

    final ok = await ShareService.shareToInstagramStory(
      imageUrl: post.imageUrl,
    );

    if (!mounted) return;

    setState(() => sharingId = null);

    if (!ok) {
      // Falls back rather than dead-ending: Instagram may be missing, or
      // the image may not have downloaded.
      final shared = await ShareService.shareImage(
        imageUrl: post.imageUrl,
        caption: post.caption,
      );

      if (!shared) {
        say("Could not load the image to share. Check your connection.");
      }
    }
  }

  // ============================================================
  // YOUR OWN POST
  // ============================================================

  Future<void> editCaption(TravelMeme post) async {
    final controller = TextEditingController(text: post.caption);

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

    // Deferred one frame: the focused field still hears the dialog
    // closing on the next frame, and disposing it first crashed a phone
    // ("TextEditingController used after being disposed").
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());

    if (saved == null || saved == post.caption.trim()) return;

    final ok = await PostService.updateCaption(id: post.id, caption: saved);

    if (!mounted) return;

    if (!ok) {
      say("Could not save the caption. Check your connection.");
      return;
    }

    postUpdated(post.copyWith(caption: saved));
  }

  Future<void> deletePost(TravelMeme post) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Delete this post?"),
        content: const Text(
          "It will be removed for everyone. This can't be undone.",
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

    if (confirm != true || !mounted) return;

    final ok = await PostService.delete(id: post.id, imageUrl: post.imageUrl);

    if (!mounted) return;

    if (!ok) {
      say("Could not delete the post. Check your connection.");
      return;
    }

    say("Post deleted.");
    postRemoved(post.id);
  }

  Future<void> setCommentsOff(TravelMeme post, bool off) async {
    final ok = await PostService.setCommentsOff(post.id, off);

    if (!mounted) return;

    if (!ok) {
      say("Couldn't change that. Check your connection.");
      return;
    }

    say(
      off
          ? "Comments are off for this post."
          : "Comments are on again for this post.",
    );
    postUpdated(post.copyWith(commentsOff: off));
  }

  // ============================================================
  // SOMEONE ELSE'S POST
  // ============================================================

  Future<void> reportPost(TravelMeme post) async {
    if (!AuthService.isSignedIn) {
      say("Sign in to report a post.");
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
    WidgetsBinding.instance.addPostFrameCallback((_) => reason.dispose());

    if (send != true || !mounted) return;

    final ok = await PostService.report(post, text);

    say(
      ok
          ? "Thanks - our team will look at it."
          : "Couldn't send the report. Check your connection.",
    );
  }

  Future<void> blockAuthor(TravelMeme post) async {
    final id = post.authorId;
    if (id == null) return;

    final blocked = await confirmAndBlock(
      context,
      userId: id,
      name: nameOf(post),
    );

    if (blocked && mounted) await reloadPosts();
  }

  // ============================================================
  // THE CARD
  // ============================================================

  static String ago(DateTime? at, {bool long = false}) {
    if (at == null) return "";
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return "just now";
    if (m < 60) return long ? "$m minutes ago" : "${m}m ago";
    if (m < 60 * 24) {
      final h = m ~/ 60;
      return long ? "$h ${h == 1 ? "hour" : "hours"} ago" : "${h}h ago";
    }
    if (m < 60 * 24 * 7) {
      final d = m ~/ (60 * 24);
      return long ? "$d ${d == 1 ? "day" : "days"} ago" : "${d}d ago";
    }
    return "${at.day}/${at.month}/${at.year}";
  }

  /// One post, like Instagram: who posted it (tap for all their posts),
  /// the photo (tap to open it on its own), hearts, comments and share,
  /// the caption, and the newest comment. [big] is the post's own page:
  /// a taller photo, and its comments follow underneath instead.
  Widget postCard(
    TravelMeme post, {
    bool big = false,
    VoidCallback? onComment,
  }) {
    final l = context.look;
    final who = authors[post.authorId];
    final name = nameOf(post);
    final hearted = liked.contains(post.id);
    final hearts = likeCounts[post.id] ?? 0;
    final comments = commentSummaries[post.id]?.count ?? 0;
    final openPerson = canOpenPerson && post.authorId != null;

    return Container(
      margin: EdgeInsets.only(bottom: big ? 0 : 18),
      decoration: big ? BoxDecoration(color: l.surface) : l.card(radius: 24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: openPerson ? () => this.openPerson(post) : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 2, 10),
              child: Row(
                children: [
                  LookAvatar(name: name, photo: who?.avatarUrl, radius: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: l.ink,
                                ),
                              ),
                            ),
                            if (who?.verified == true) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.verified, size: 15, color: l.success),
                            ],
                          ],
                        ),
                        if (post.createdAt != null)
                          Text(
                            ago(post.createdAt),
                            style: TextStyle(fontSize: 12, color: l.soft),
                          ),
                      ],
                    ),
                  ),
                  _menu(post),
                ],
              ),
            ),
          ),
          GestureDetector(
            onTap: big ? null : () => openPost(post),
            child: NetworkPhoto(
              url: post.imageUrl,
              height: big ? 380 : 300,
              width: double.infinity,
              radius: 0,
              fallbackIcon: Icons.photo_outlined,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: hearted ? "Unlike" : "Like",
                  onPressed: () => toggleLike(post),
                  icon: Icon(
                    hearted ? Icons.favorite : Icons.favorite_border,
                    color: hearted ? l.danger : l.ink,
                    size: 24,
                  ),
                ),
                if (hearts > 0)
                  Text(
                    "$hearts",
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: hearted ? l.danger : l.ink,
                    ),
                  ),
                if (PostService.commentsAvailable) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: "Comments",
                    onPressed: onComment ?? () => openPost(post, focus: true),
                    icon: Icon(
                      Icons.chat_bubble_outline,
                      color: l.ink,
                      size: 22,
                    ),
                  ),
                  if (comments > 0)
                    Text(
                      "$comments",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: l.ink,
                      ),
                    ),
                ],
                const Spacer(),
                if (sharingId == post.id)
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
                    onPressed: () => sharePost(post),
                    icon: Icon(Icons.share_outlined, color: l.ink, size: 21),
                  ),
                  if (hasInstagram)
                    IconButton(
                      tooltip: "Share to Instagram story",
                      onPressed: () => shareToStory(post),
                      icon: const InstagramIcon(size: 21),
                    ),
                ],
              ],
            ),
          ),
          if (post.caption.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Text.rich(
                TextSpan(
                  style: TextStyle(fontSize: 14.5, height: 1.45, color: l.ink),
                  children: [
                    TextSpan(
                      text: "$name  ",
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: post.caption.trim()),
                  ],
                ),
              ),
            ),
          if (big && post.createdAt != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Text(
                ago(post.createdAt, long: true),
                style: TextStyle(fontSize: 12, color: l.faint),
              ),
            ),
          if (!big && PostService.commentsAvailable)
            _commentLines(post)
          else
            SizedBox(height: big ? 4 : 14),
        ],
      ),
    );
  }

  /// Under a post in a list, as on Instagram: "View all 12 comments", the
  /// newest one, and "Add a comment…" - each opening the post.
  Widget _commentLines(TravelMeme post) {
    final l = context.look;
    final s = commentSummaries[post.id] ?? PostCommentSummary.none;
    final open = !post.commentsOff || isMine(post);
    final shown = s.shown;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.count > shown.length)
            GestureDetector(
              onTap: () => openPost(post),
              child: Text(
                "View all ${s.count} comments",
                style: TextStyle(fontSize: 13, color: l.soft),
              ),
            ),
          // The newest few, not only the last (his notebook, 4 Dec 2026).
          for (final c in shown)
            GestureDetector(
              onTap: () => openPost(post),
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 13.5, height: 1.4, color: l.ink),
                    children: [
                      TextSpan(
                        text: "${c.name}  ",
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: c.body),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          if (open && AuthService.isSignedIn)
            FeedCommentBox(
              key: ValueKey("comment-box-${post.id}"),
              onSend: (text) => _commentFromFeed(post, text),
            )
          else if (open)
            // Signed out: the post opens, and asks them to sign in there.
            GestureDetector(
              onTap: () => openPost(post, focus: true),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  "Add a comment…",
                  style: TextStyle(fontSize: 13.5, color: l.faint),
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

  /// A comment written under a post in the feed: sent, then shown under
  /// it at once. Null when it went; otherwise why not, in words.
  Future<String?> _commentFromFeed(TravelMeme post, String text) async {
    final problem = await PostService.addComment(post.id, text);
    if (problem != null || !mounted) return problem;

    final first = AuthService.displayName.trim().split(" ").first;

    setState(() {
      final s = commentSummaries[post.id] ?? PostCommentSummary.none;
      commentSummaries[post.id] = s.withNew(
        PostCommentPreview(
          id: "",
          name: first.isEmpty ? "You" : first,
          body: text,
          mine: true,
        ),
      );
    });

    return null;
  }

  /// ••• on a post: your own - edit, comments on or off, delete; someone
  /// else's - report, or block them.
  Widget _menu(TravelMeme post) {
    final l = context.look;

    if (isMine(post)) {
      return PopupMenuButton<String>(
        tooltip: "Your post",
        icon: Icon(Icons.more_horiz, color: l.soft),
        onSelected: (value) {
          if (value == "edit") editCaption(post);
          if (value == "delete") deletePost(post);
          if (value == "comments") setCommentsOff(post, !post.commentsOff);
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
                  post.commentsOff
                      ? Icons.chat_bubble_outline
                      : Icons.comments_disabled_outlined,
                ),
                title: Text(
                  post.commentsOff ? "Turn on comments" : "Turn off comments",
                ),
              ),
            ),
          PopupMenuItem(
            value: "delete",
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.delete_outline, color: l.danger),
              title: Text("Delete post", style: TextStyle(color: l.danger)),
            ),
          ),
        ],
      );
    }

    if (post.authorId == null) return const SizedBox(width: 12);

    return PopupMenuButton<String>(
      tooltip: "More",
      icon: Icon(Icons.more_horiz, color: l.soft),
      onSelected: (value) {
        if (value == "report") reportPost(post);
        if (value == "block") blockAuthor(post);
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
            leading: Icon(Icons.block, color: l.danger),
            title: Text("Block this person", style: TextStyle(color: l.danger)),
          ),
        ),
      ],
    );
  }
}

/// The Instagram glyph, drawn rather than bundled.
///
/// Material has no Instagram icon, and the camera icon that stood here
/// did not read as "Instagram" to anyone. Pulling in a brand-icon package
/// for a single glyph is not worth the dependency, so the mark is
/// composed from its three parts - a rounded square, a circle, and a dot
/// near the top right - and tinted with Instagram's gradient.
class InstagramIcon extends StatelessWidget {
  const InstagramIcon({super.key, this.size = 21});

  final double size;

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

/// The box under a post in the feed to write a comment there and then,
/// without opening the post (Lokesh's notebook, 4 Dec 2026).
class FeedCommentBox extends StatefulWidget {
  const FeedCommentBox({super.key, required this.onSend});

  /// Sends the comment: null when it went, otherwise why not.
  final Future<String?> Function(String text) onSend;

  @override
  State<FeedCommentBox> createState() => _FeedCommentBoxState();
}

class _FeedCommentBoxState extends State<FeedCommentBox> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    final problem = await widget.onSend(text);
    if (!mounted) return;
    setState(() => _sending = false);

    if (problem == null) {
      _text.clear();
      _focus.unfocus();
      return;
    }

    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final ready = _text.text.trim().isNotEmpty && !_sending;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              minLines: 1,
              maxLines: 4,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              style: TextStyle(fontSize: 13.5, color: l.ink),
              decoration: InputDecoration(
                hintText: "Add a comment…",
                hintStyle: TextStyle(fontSize: 13.5, color: l.faint),
                isDense: true,
                counterText: "",
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          if (_sending)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_text.text.trim().isNotEmpty)
            IconButton(
              tooltip: "Post comment",
              onPressed: ready ? _send : null,
              icon: Icon(Icons.send_rounded, size: 20, color: l.navy),
            ),
        ],
      ),
    );
  }
}
