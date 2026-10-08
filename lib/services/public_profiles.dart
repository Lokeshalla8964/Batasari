import 'package:supabase_flutter/supabase_flutter.dart';

/// A traveller's name, photo and Verified tick, as anyone signed in may
/// see them.
typedef PublicProfile = ({String? name, String? avatarUrl, bool verified});

/// Names, photos and Verified ticks for the people on a list.
///
/// One call for the whole list (public_profiles, supabase/v9). Lists used
/// to ask for one person at a time, one after another: thirty trips on
/// Home meant thirty calls before anything showed.
class PublicProfiles {
  const PublicProfiles._();

  static SupabaseClient get _client => Supabase.instance.client;

  static const PublicProfile none = (
    name: null,
    avatarUrl: null,
    verified: false,
  );

  /// public_profiles isn't in the database yet (supabase/v9): asked one
  /// at a time - all at once - for the rest of this session.
  static bool _noBatch = false;

  /// Everyone in [ids], keyed by id. Someone who can't be found - or a
  /// failed lookup - is simply missing; callers show "A traveller".
  static Future<Map<String, PublicProfile>> of(Iterable<String> ids) async {
    final wanted = ids.where((id) => id.isNotEmpty).toSet().toList();

    if (wanted.isEmpty) return const {};

    if (!_noBatch) {
      try {
        final rows = await _client.rpc(
          "public_profiles",
          params: {"p_ids": wanted},
        );

        return {
          for (final r in (rows as List? ?? const []))
            if (r is Map && r["id"] != null)
              r["id"].toString(): (
                name: r["full_name"]?.toString(),
                avatarUrl: r["profile_image_url"]?.toString(),
                verified: r["is_verified"] == true,
              ),
        };
      } catch (e) {
        if (e is PostgrestException && e.code == "PGRST202") _noBatch = true;
      }
    }

    // Before supabase/v9 is in: the one-person lookup, all at once
    // rather than one after another.
    final found = await Future.wait(wanted.map(one));

    return {
      for (var i = 0; i < wanted.length; i++)
        if (found[i] != none) wanted[i]: found[i],
    };
  }

  /// One traveller; [none] when they can't be found.
  static Future<PublicProfile> one(String id) async {
    try {
      final rows = await _client.rpc(
        "public_profile",
        params: {"p_user_id": id},
      );

      final row = (rows as List).isNotEmpty ? rows.first as Map : null;

      if (row == null) return none;

      return (
        name: row["full_name"]?.toString(),
        avatarUrl: row["profile_image_url"]?.toString(),
        verified: row["is_verified"] == true,
      );
    } catch (_) {
      return none;
    }
  }
}
