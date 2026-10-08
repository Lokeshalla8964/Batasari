import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'public_profiles.dart';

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

  /// The lookup on its way, so lists opening together share it.
  static Future<Set<String>>? _loading;

  /// Ids to hide. Cached for a few minutes; [refresh] forces a reload.
  static Future<Set<String>> hiddenIds({bool refresh = false}) {
    final fresh =
        _loadedAt != null &&
        DateTime.now().difference(_loadedAt!) < const Duration(minutes: 5);

    if (fresh && !refresh) return Future.value(_hidden);

    if (_client.auth.currentUser == null) return Future.value(const {});

    if (!refresh && _loading != null) return _loading!;

    final loading = _load();
    _loading = loading;
    loading.whenComplete(() {
      if (identical(_loading, loading)) _loading = null;
    });

    return loading;
  }

  static Future<Set<String>> _load() async {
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

      final ids = [
        for (final r in List<Map<String, dynamic>>.from(rows as List))
          r["blocked_id"].toString(),
      ];

      final profiles = await PublicProfiles.of(ids);

      return [
        for (final id in ids)
          BlockedPerson(
            id: id,
            name: (profiles[id]?.name?.trim().isNotEmpty ?? false)
                ? profiles[id]!.name!.trim()
                : "A traveller",
            avatarUrl: profiles[id]?.avatarUrl,
          ),
      ];
    } catch (e) {
      debugPrint("BlockService.blockedPeople: $e");
      return const [];
    }
  }
}
