import 'package:flutter/material.dart';

import '../../models/meme_model.dart';
import '../../services/auth_service.dart';
import '../../services/post_service.dart';
import '../../services/share_service.dart';
import '../../widgets/network_photo.dart';
import 'create_post_screen.dart';

/// A scrollable feed of travel humour.
///
/// Real user posts only (from `travel_posts`, via PostService), newest
/// first. Likes are still local to this screen - not persisted yet.
class MemeFeedScreen extends StatefulWidget {
  const MemeFeedScreen({super.key});

  @override
  State<MemeFeedScreen> createState() => _MemeFeedScreenState();
}

class _MemeFeedScreenState extends State<MemeFeedScreen> {
  /// Liked ids. Local to this screen - cleared when it closes,
  /// because there is nowhere to persist them yet.
  final Set<String> liked = {};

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

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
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
            onPressed: () => Navigator.pop(
              dialogContext,
              controller.text.trim(),
            ),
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

    final ok = await PostService.updateCaption(
      id: meme.id,
      caption: saved,
    );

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
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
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

  void toggleLike(TravelMeme meme) {
    setState(() {
      if (liked.contains(meme.id)) {
        liked.remove(meme.id);
      } else {
        liked.add(meme.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Travel Humour",
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      floatingActionButton: FloatingActionButton(
        onPressed: _openCreatePost,
        backgroundColor: const Color(0xFFBE185D),
        child: const Icon(Icons.add, color: Colors.white),
      ),

      body: _buildFeedList(),
    );
  }

  Widget _buildFeedList() {
    // Real user posts only. This used to append a hardcoded
    // `travelMemes` list of stock photos, so a brand-new user with an
    // empty feed still saw a wall of posts that nobody had made.
    final feedItems = userPosts;

    if (!loadingPosts && feedItems.isEmpty) {
      return _emptyState();
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
      itemCount: feedItems.length + (loadingPosts ? 1 : 0),
      itemBuilder: (context, index) {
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.photo_camera_outlined,
              size: 52,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 14),

            const Text(
              "No posts yet",
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            Text(
              "Share a photo from your travels and it will show up "
              "here for everyone.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),

            const SizedBox(height: 18),

            ElevatedButton.icon(
              onPressed: _openCreatePost,
              icon: const Icon(Icons.add_a_photo_outlined, size: 18),
              label: const Text("Add the first post"),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFBE185D),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _memeCard(TravelMeme meme) {
    final isLiked = liked.contains(meme.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              NetworkPhoto(
                url: meme.imageUrl,
                height: 230,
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
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    meme.category,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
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
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF172033),
                  ),
                ),

                if (meme.authorName != null) ...[
                  const SizedBox(height: 4),

                  Text(
                    "Posted by ${meme.authorName}",
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade600,
                    ),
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
                    color: isLiked ? Colors.red : Colors.grey.shade600,
                    size: 22,
                  ),
                ),

                Text(
                  isLiked ? "Liked" : "Like",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isLiked ? Colors.red : Colors.grey.shade600,
                  ),
                ),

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
                  if (hasInstagram)
                    IconButton(
                      tooltip: "Share to Instagram story",
                      onPressed: () => _shareToStory(meme),
                      icon: const _InstagramIcon(size: 21),
                    ),

                  if (_isMine(meme))
                    PopupMenuButton<String>(
                      tooltip: "Your post",
                      icon: Icon(
                        Icons.more_horiz,
                        color: Colors.grey.shade700,
                      ),
                      onSelected: (value) {
                        if (value == "edit") _editCaption(meme);
                        if (value == "delete") _deletePost(meme);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: "edit",
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.edit_outlined),
                            title: Text("Edit caption"),
                          ),
                        ),
                        PopupMenuItem(
                          value: "delete",
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                            ),
                            title: Text(
                              "Delete post",
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ],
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
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
