import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/meme_model.dart';
import 'auth_service.dart';
import 'block_service.dart';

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
