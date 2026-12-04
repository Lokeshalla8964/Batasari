import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/meme_model.dart';
import '../models/post_comment_model.dart';
import 'auth_service.dart';
import 'block_service.dart';
import 'support_service.dart';

/// Real user posts (photo + caption) shown mixed into the Travel
/// Humour feed. Who sees what is decided by Row Level Security on the
/// server, not here: every signed-in user can read every post, but a
/// user can only insert/delete rows attributed to themselves.
class PostService {
  PostService._();

  static SupabaseClient get _client => Supabase.instance.client;

  static const String _bucket = "travel-posts";
  static const String _table = "travel_posts";

  static String _contentTypeFor(String ext) {
    switch (ext.toLowerCase()) {
      case "png":
        return "image/png";
      case "webp":
        return "image/webp";
      case "heic":
        return "image/heic";
      default:
        return "image/jpeg";
    }
  }

  // ============================================================
  // LIKES
  // ============================================================

  /// How many likes each post has, and which of them are mine.
  static Future<({Map<String, int> counts, Set<String> mine})> likes(
    List<String> postIds,
  ) async {
    if (postIds.isEmpty) return (counts: <String, int>{}, mine: <String>{});

    try {
      final rows = await _client
          .from("travel_post_likes")
          .select("post_id, user_id")
          .inFilter("post_id", postIds);

      final uid = AuthService.user?.id;
      final counts = <String, int>{};
      final mine = <String>{};

      for (final r in rows as List) {
        final id = r["post_id"].toString();
        counts[id] = (counts[id] ?? 0) + 1;
        if (r["user_id"] == uid) mine.add(id);
      }

      return (counts: counts, mine: mine);
    } catch (_) {
      return (counts: <String, int>{}, mine: <String>{});
    }
  }

  /// Likes or unlikes a post. False if it couldn't be saved.
  static Future<bool> setLiked(String postId, bool liked) async {
    final uid = AuthService.user?.id;
    if (uid == null) return false;

    try {
      if (liked) {
        await _client.from("travel_post_likes").upsert({
          "post_id": postId,
          "user_id": uid,
        }, ignoreDuplicates: true);
      } else {
        await _client
            .from("travel_post_likes")
            .delete()
            .eq("post_id", postId)
            .eq("user_id", uid);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // COMMENTS (supabase/v12_comments.sql)
  // ============================================================
  //
  // Everything goes through the database's functions, which hold the
  // rules: no phone numbers or links, 20 comments in 10 minutes, blocked
  // people kept apart, comments off when the author says so.

  /// Whether the database has comments yet. Until v12 is run the feed
  /// shows no comment buttons at all, rather than ones that can only
  /// fail. Set by [commentSummaries].
  static bool commentsAvailable = false;

  /// How many comments each post has, and the newest one.
  static Future<Map<String, PostCommentSummary>> commentSummaries(
    List<String> postIds,
  ) async {
    if (postIds.isEmpty) return const {};

    try {
      final rows = await _client.rpc(
        "post_comment_counts",
        params: {"p_posts": postIds},
      );

      commentsAvailable = true;

      return {
        for (final r in rows as List)
          "${r["post_id"]}": PostCommentSummary.fromRow(
            Map<String, dynamic>.from(r as Map),
          ),
      };
    } on PostgrestException catch (e) {
      // PGRST202: no such function - v12 isn't in the database yet.
      if (e.code == "PGRST202") commentsAvailable = false;
      return const {};
    } catch (_) {
      return const {};
    }
  }

  /// How many comments each post has, and the newest few - the feed
  /// shows up to three under each post (Lokesh's notebook, 4 Dec 2026).
  /// A database without post_comment_previews() yet gets
  /// [commentSummaries]: the newest one.
  static Future<Map<String, PostCommentSummary>> commentPreviews(
    List<String> postIds,
  ) async {
    if (postIds.isEmpty) return const {};

    try {
      final rows = await _client.rpc(
        "post_comment_previews",
        params: {"p_posts": postIds, "p_each": PostCommentSummary.shownInFeed},
      );

      commentsAvailable = true;

      return {
        for (final r in rows as List)
          "${r["post_id"]}": PostCommentSummary.fromPreviewRow(
            Map<String, dynamic>.from(r as Map),
          ),
      };
    } on PostgrestException catch (e) {
      if (e.code == "PGRST202") return commentSummaries(postIds);
      return const {};
    } catch (_) {
      return const {};
    }
  }

  /// One post's comments, or null if they couldn't be loaded.
  static Future<PostCommentsPage?> comments(String postId) async {
    try {
      final data = await _client.rpc(
        "post_comments",
        params: {"p_post": postId},
      );

      return PostCommentsPage.fromJson(Map<String, dynamic>.from(data as Map));
    } catch (e) {
      debugPrint("PostService.comments: $e");
      return null;
    }
  }

  /// The database's own words for a refusal ("Please leave out phone
  /// numbers and links"), or a plain one for anything else.
  static String _why(Object e, String fallback) {
    if (e is PostgrestException &&
        const {"42501", "P0001", "P0002", "22023"}.contains(e.code) &&
        e.message.trim().isNotEmpty) {
      return e.message.trim();
    }

    return fallback;
  }

  /// Posts a comment, or a reply under [parentId]. Null when it was
  /// saved; otherwise why not, in words.
  static Future<String?> addComment(
    String postId,
    String body, {
    String? parentId,
  }) async {
    try {
      await _client.rpc(
        "add_post_comment",
        params: {"p_post": postId, "p_body": body, "p_parent": parentId},
      );
      return null;
    } catch (e) {
      return _why(e, "Couldn't post that. Check your connection.");
    }
  }

  /// Mine, or any comment on my own post. Null when deleted; otherwise
  /// why not.
  static Future<String?> deleteComment(String commentId) async {
    try {
      final ok = await _client.rpc(
        "delete_post_comment",
        params: {"p_comment": commentId},
      );
      return ok == true ? null : "That comment was already deleted.";
    } catch (e) {
      return _why(e, "Couldn't delete it. Check your connection.");
    }
  }

  /// Hearts a comment, or takes the heart back. The new count, or null
  /// if it couldn't be saved.
  static Future<int?> setCommentLiked(String commentId, bool liked) async {
    try {
      final n = await _client.rpc(
        "set_post_comment_like",
        params: {"p_comment": commentId, "p_liked": liked},
      );
      return n is num ? n.toInt() : int.tryParse("$n");
    } catch (_) {
      return null;
    }
  }

  /// Reports someone else's comment: counted in the database (three
  /// reports hide it until staff look), and sent to the team as an
  /// urgent Safety ticket naming it.
  static Future<bool> reportComment(
    PostComment comment, {
    required String postId,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        "report_post_comment",
        params: {"p_comment": comment.id, "p_reason": reason.trim()},
      );
    } catch (e) {
      debugPrint("PostService.reportComment: $e");
    }

    final ticket = await SupportService.raise(
      subject: "Comment report",
      body:
          "${reason.trim().isEmpty ? "No reason given." : reason.trim()}\n\n"
          "Comment id: ${comment.id}\n"
          "On post: $postId\n"
          "Written by: ${comment.name} (${comment.userId})\n"
          "Comment: ${comment.body}",
      category: "Safety",
    );

    return ticket != null;
  }

  /// The post's author turns comments off, or on again.
  static Future<bool> setCommentsOff(String postId, bool off) async {
    try {
      final ok = await _client.rpc(
        "set_post_comments_off",
        params: {"p_post": postId, "p_off": off},
      );
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  /// Reports someone else's post to the Batasari team as an urgent
  /// Safety ticket, naming the post so staff can find and remove it.
  static Future<bool> report(TravelMeme post, String reason) async {
    final ticket = await SupportService.raise(
      subject: "Post report",
      body:
          "${reason.trim().isEmpty ? "No reason given." : reason.trim()}\n\n"
          "Post id: ${post.id}\n"
          "Posted by: ${post.authorName ?? "unknown"} (${post.authorId ?? "-"})\n"
          "Caption: ${post.caption}\n"
          "Photo: ${post.imageUrl}",
      category: "Safety",
    );

    return ticket != null;
  }

  /// Uploads image bytes under the caller's own uid folder - required
  /// by the storage policy - and returns the public URL, or null if
  /// nobody is signed in or the upload failed.
  static Future<String?> _uploadImage(Uint8List bytes, String fileName) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return null;
    }

    try {
      final ext = fileName.contains(".") ? fileName.split(".").last : "jpg";
      final path = "$uid/${DateTime.now().millisecondsSinceEpoch}.$ext";

      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _contentTypeFor(ext)),
          );

      return _client.storage.from(_bucket).getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  /// Uploads the photo, then inserts the post row. Returns true only
  /// if both steps succeed.
  static Future<bool> create({
    required Uint8List imageBytes,
    required String fileName,
    required String caption,
  }) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return false;
    }

    final url = await _uploadImage(imageBytes, fileName);

    if (url == null) {
      return false;
    }

    try {
      await _client.from(_table).insert({
        "author_id": uid,
        "author_name": AuthService.displayName,
        "image_url": url,
        "caption": caption.trim(),
      });

      return true;
    } catch (_) {
      return false;
    }
  }

  /// Rewrites the caption on one of the signed-in user's own posts.
  ///
  /// Matched on author_id as well as id, so a post can only ever be
  /// edited by the person who wrote it - the check does not rely on
  /// the caller having hidden the button.
  static Future<bool> updateCaption({
    required String id,
    required String caption,
  }) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return false;
    }

    try {
      // .select() so a refused edit is visible. Row-level security does
      // not raise on an update it filters out - it just changes zero
      // rows - and without reading the result back this reported
      // success for every edit while saving none of them.
      final rows = await _client
          .from(_table)
          .update({"caption": caption.trim()})
          .eq("id", id)
          .eq("author_id", uid)
          .select("id");

      return (rows as List).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Deletes the caller's own post, and then its photo.
  ///
  /// The row goes first: once it is gone the post has left every feed,
  /// which is what the author asked for. The photo is removed after,
  /// best effort - a leftover file costs a little storage, whereas
  /// deleting the photo first and then failing on the row would leave
  /// a post in the feed with a broken image.
  static Future<bool> delete({
    required String id,
    required String imageUrl,
  }) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return false;
    }

    try {
      final rows = await _client
          .from(_table)
          .delete()
          .eq("id", id)
          .eq("author_id", uid)
          .select("id");

      if ((rows as List).isEmpty) {
        return false;
      }
    } catch (_) {
      return false;
    }

    final marker = "/$_bucket/";
    final at = imageUrl.indexOf(marker);

    if (at != -1) {
      final path = Uri.decodeComponent(
        imageUrl.substring(at + marker.length).split("?").first,
      );

      try {
        await _client.storage.from(_bucket).remove([path]);
      } catch (_) {
        // Orphaned file; the post itself is already gone.
      }
    }

    return true;
  }

  // ============================================================
  // PAGES (Lokesh, 22 Oct 2026: "while scrolling we can see more")
  // ============================================================

  /// How many posts a page brings.
  static const int pageSize = 12;

  /// One page of posts, newest first, from [offset] on - everyone's, or
  /// one person's ([authorId]). [more] says whether another page may
  /// follow. Null when it couldn't be loaded. Posts of people on either
  /// side of a block are left out.
  static Future<({List<TravelMeme> posts, bool more})?> page({
    String? authorId,
    int offset = 0,
    int limit = pageSize,
  }) async {
    try {
      var query = _client.from(_table).select();
      if (authorId != null) query = query.eq("author_id", authorId);

      final rows = await query
          .order("created_at", ascending: false)
          .range(offset, offset + limit - 1);

      final list = List<Map<String, dynamic>>.from(rows as List);
      final hidden = await BlockService.hiddenIds();

      return (
        posts: list
            .map(TravelMeme.fromPostRow)
            .where((m) => m.authorId == null || !hidden.contains(m.authorId))
            .toList(),
        more: list.length == limit,
      );
    } catch (e) {
      debugPrint("PostService.page: $e");
      return null;
    }
  }

  /// One post - from a notification about it. Null when it's gone.
  static Future<TravelMeme?> get(String id) async {
    try {
      final row = await _client
          .from(_table)
          .select()
          .eq("id", id)
          .maybeSingle();
      return row == null ? null : TravelMeme.fromPostRow(row);
    } catch (e) {
      debugPrint("PostService.get: $e");
      return null;
    }
  }

  /// How many posts someone has; null when it couldn't be counted.
  static Future<int?> countBy(String authorId) async {
    try {
      final res = await _client
          .from(_table)
          .select("id")
          .eq("author_id", authorId)
          .count(CountOption.exact);
      return res.count;
    } catch (e) {
      debugPrint("PostService.countBy: $e");
      return null;
    }
  }

  /// Every user's posts, newest first, capped so the feed doesn't
  /// grow unbounded.
  static Future<List<TravelMeme>> feed({int limit = 50}) async {
    try {
      final rows = await _client
          .from(_table)
          .select()
          .order("created_at", ascending: false)
          .limit(limit);

      final hidden = await BlockService.hiddenIds();

      return List<Map<String, dynamic>>.from(rows as List)
          .map(TravelMeme.fromPostRow)
          .where((m) => m.authorId == null || !hidden.contains(m.authorId))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
