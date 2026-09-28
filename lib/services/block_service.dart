import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Someone you've blocked, for the Blocked people list.
class BlockedPerson {
  final String id;
  final String name;
  final String? avatarUrl;

  const BlockedPerson({required this.id, required this.name, this.avatarUrl});
}

/// Blocking - hide someone and stop them contacting you.
///
/// The database enforces the contact side (user_blocks, migration
/// user_blocks): a blocked person can't ask to join your trips or open a
/// direct chat with you. Hiding content is done here: trips, posts and
/// chat messages from anyone in [hiddenIds] - people you blocked, and
/// people who blocked you - are filtered out of what the app shows.
class BlockService {
  const BlockService._();

  static SupabaseClient get _client => Supabase.instance.client;

  static Set<String> _hidden = const {};
  static DateTime? _loadedAt;

  /// Ids to hide. Cached for a few minutes; [refresh] forces a reload.
  static Future<Set<String>> hiddenIds({bool refresh = false}) async {
    final fresh =
        _loadedAt != null &&
        DateTime.now().difference(_loadedAt!) < const Duration(minutes: 5);

    if (fresh && !refresh) return _hidden;

    if (_client.auth.currentUser == null) return const {};

    try {
      final rows = await _client.rpc("my_hidden_user_ids");

      _hidden = {
        for (final r in (rows as List))
          r is Map ? r.values.first.toString() : r.toString(),
      };
      _loadedAt = DateTime.now();
    } catch (e) {
      debugPrint("BlockService.hiddenIds: $e");
    }

    return _hidden;
  }

  /// The ids as they are right now, without waiting - for filtering a
  /// live stream. Load once with [hiddenIds] first.
  static Set<String> get hiddenNow => _hidden;

  static Future<bool> block(String userId) async {
    final me = _client.auth.currentUser?.id;

    if (me == null || me == userId) return false;

    try {
      await _client.from("user_blocks").upsert({
        "blocker_id": me,
        "blocked_id": userId,
      });
      await hiddenIds(refresh: true);
      return true;
    } catch (e) {
      debugPrint("BlockService.block: $e");
      return false;
    }
  }

  static Future<bool> unblock(String userId) async {
    final me = _client.auth.currentUser?.id;

    if (me == null) return false;

    try {
      await _client
          .from("user_blocks")
          .delete()
          .eq("blocker_id", me)
          .eq("blocked_id", userId);
      await hiddenIds(refresh: true);
      return true;
    } catch (e) {
      debugPrint("BlockService.unblock: $e");
      return false;
    }
  }

  /// The people you've blocked, newest first, with name and photo.
  static Future<List<BlockedPerson>> blockedPeople() async {
    final me = _client.auth.currentUser?.id;

    if (me == null) return const [];

    try {
      final rows = await _client
          .from("user_blocks")
          .select("blocked_id")
          .eq("blocker_id", me)
          .order("created_at", ascending: false);

      final people = <BlockedPerson>[];

      for (final r in List<Map<String, dynamic>>.from(rows as List)) {
        final id = r["blocked_id"].toString();
        String name = "A traveller";
        String? avatar;

        try {
          final p = await _client.rpc(
            "public_profile",
            params: {"p_user_id": id},
          );
          final row = (p as List).isNotEmpty ? p.first as Map : null;
          final n = row?["full_name"]?.toString();
          if (n != null && n.trim().isNotEmpty) name = n.trim();
          avatar = row?["profile_image_url"]?.toString();
        } catch (_) {}

        people.add(BlockedPerson(id: id, name: name, avatarUrl: avatar));
      }

      return people;
    } catch (e) {
      debugPrint("BlockService.blockedPeople: $e");
      return const [];
    }
  }
}
