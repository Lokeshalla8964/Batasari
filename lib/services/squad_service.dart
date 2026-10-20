import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/squad_model.dart';
import 'block_service.dart';

/// Everything a squad does, in one place: create, join, talk, split the
/// cost, settle up.
///
/// All of it reads and writes Supabase directly. Row-level security on
/// trip_groups, trip_group_members, trip_group_messages and
/// trip_group_expenses decides who sees what - a private squad is
/// invisible to non-members at the database, not just hidden in the
/// UI - so nothing here has to re-check membership itself.
class SquadService {
  const SquadService._();

  static SupabaseClient get _client => Supabase.instance.client;

  static String? get myUserId => _client.auth.currentUser?.id;

  // ============================================================
  // LISTING
  // ============================================================

  /// Squads I am in, newest first.
  static Future<List<Squad>> mySquads() async {
    final uid = myUserId;

    if (uid == null) return const [];

    try {
      final rows = await _client
          .from("trip_group_members")
          .select("trip_groups(*)")
          .eq("user_id", uid)
          .order("joined_at", ascending: false);

      return (rows as List)
          .map((row) => (row as Map)["trip_groups"])
          .whereType<Map>()
          .map((g) => Squad.fromJson(g.cast<String, dynamic>()))
          .toList();
    } catch (e) {
      debugPrint("SquadService.mySquads: $e");
      return const [];
    }
  }

  /// Public squads anyone can see, newest first.
  static Future<List<Squad>> publicSquads({int limit = 50}) async {
    try {
      final rows = await _client
          .from("trip_groups")
          .select()
          .eq("is_public", true)
          .eq("kind", "squad")
          .order("created_at", ascending: false)
          .limit(limit);

      return (rows as List)
          .map((g) => Squad.fromJson((g as Map).cast<String, dynamic>()))
          .toList();
    } catch (e) {
      debugPrint("SquadService.publicSquads: $e");
      return const [];
    }
  }

  static Future<Squad?> byId(String id) async {
    try {
      final row = await _client
          .from("trip_groups")
          .select()
          .eq("id", id)
          .maybeSingle();

      return row == null ? null : Squad.fromJson(row);
    } catch (e) {
      debugPrint("SquadService.byId: $e");
      return null;
    }
  }

  /// The squad made for a companion trip, if the caller is in it.
  /// Null for someone not (yet) accepted - RLS hides the squad from
  /// them, which is exactly the answer they should get.
  static Future<Squad?> forCompanionTrip(String tripId) async {
    try {
      final row = await _client
          .from("trip_groups")
          .select()
          .eq("companion_trip_id", tripId)
          .maybeSingle();

      return row == null ? null : Squad.fromJson(row);
    } catch (e) {
      debugPrint("SquadService.forCompanionTrip: $e");
      return null;
    }
  }

  // ============================================================
  // CREATE / JOIN / LEAVE
  // ============================================================

  /// Creates a squad owned by the caller. The database adds the owner
  /// as the first member (a trigger), so the squad is usable the moment
  /// this returns.
  static Future<Squad> create({
    required String name,
    String? destination,
    String? description,
    String? fromCity,
    DateTime? startDate,
    DateTime? endDate,
    required bool isPublic,
    required bool openToAnyone,
    required int maxMembers,
  }) async {
    final uid = myUserId;

    if (uid == null) {
      throw StateError("Sign in to create a squad.");
    }

    String? day(DateTime? d) => d?.toIso8601String().substring(0, 10);

    final row = await _client
        .from("trip_groups")
        .insert({
          "name": name.trim(),
          "destination": _blankToNull(destination),
          "description": _blankToNull(description),
          "from_city": _blankToNull(fromCity),
          "start_date": day(startDate),
          "end_date": day(endDate),
          "is_public": isPublic,
          "join_method": (isPublic && openToAnyone) ? "open" : "request",
          "max_members": maxMembers.clamp(2, 500),
          "owner_id": uid,
        })
        .select()
        .single();

    return Squad.fromJson(row);
  }

  /// Joins with an invite code - the one way into a squad you cannot
  /// see yet. Returns the squad id.
  static Future<String> joinByCode(String code) async {
    final id = await _client.rpc(
      "join_group_by_code",
      params: {"p_code": code.trim()},
    );

    // A wrong code comes back empty rather than as an error, so the
    // database can count wrong guesses (10 an hour, then a pause).
    if (id == null) {
      throw const PostgrestException(
        message: "That invite code does not match a group.",
      );
    }

    return id as String;
  }

  /// Joins a public squad whose owner lets anyone in.
  static Future<void> joinOpen(String squadId) async {
    final uid = myUserId;

    if (uid == null) {
      throw StateError("Sign in to join a squad.");
    }

    await _client.from("trip_group_members").insert({
      "group_id": squadId,
      "user_id": uid,
      "role": "member",
    });
  }

  /// Opens the one direct conversation with another traveller,
  /// creating it the first time. Returns the squad id.
  static Future<String> openDirect(String otherUserId) async {
    final id = await _client.rpc(
      "open_direct_squad",
      params: {"p_other": otherUserId},
    );

    return id as String;
  }

  static Future<void> leave(String squadId) async {
    final uid = myUserId;

    if (uid == null) return;

    await _client
        .from("trip_group_members")
        .delete()
        .eq("group_id", squadId)
        .eq("user_id", uid);
  }

  /// Owner only - RLS refuses anyone else.
  static Future<void> delete(String squadId) async {
    await _client.from("trip_groups").delete().eq("id", squadId);
  }

  static Future<void> rename(String squadId, String name) async {
    await _client
        .from("trip_groups")
        .update({"name": name.trim()})
        .eq("id", squadId);
  }

  // ============================================================
  // MEMBERS
  // ============================================================

  static Future<List<SquadMember>> members(String squadId) async {
    try {
      final rows = await _client.rpc(
        "squad_members",
        params: {"p_group_id": squadId},
      );

      return (rows as List)
          .map((r) => SquadMember.fromJson((r as Map).cast<String, dynamic>()))
          .toList();
    } catch (e) {
      debugPrint("SquadService.members: $e");
      return const [];
    }
  }

  // ============================================================
  // MESSAGES
  // ============================================================

  /// The squad's chat, live. Supabase pushes each new row as it lands,
  /// so a message sent from one phone appears on the others without a
  /// refresh.
  /// A squad's messages, kept current as new ones come in.
  ///
  /// The live list only starts once its realtime channel is joined -
  /// a second or more on a phone network, with the chat a spinner till
  /// then (Lokesh, 21 Oct 2026: squads took time to open). So the
  /// messages so far are fetched straight away too and shown first,
  /// until the live list takes over.
  static Stream<List<SquadMessage>> messages(String squadId) {
    List<SquadMessage> shown(List<Map<String, dynamic>> rows) => rows
        .map(SquadMessage.fromJson)
        // Messages from anyone on either side of a block are hidden.
        .where((m) => !BlockService.hiddenNow.contains(m.userId))
        .toList();

    StreamSubscription<List<SquadMessage>>? live;
    var liveStarted = false;
    late final StreamController<List<SquadMessage>> out;

    out = StreamController<List<SquadMessage>>(
      onListen: () {
        live = _client
            .from("trip_group_messages")
            .stream(primaryKey: ["id"])
            .eq("group_id", squadId)
            .order("created_at", ascending: true)
            .limit(300)
            .map(shown)
            .listen(
              (list) {
                liveStarted = true;
                out.add(list);
              },
              onError: out.addError,
              onDone: out.close,
            );

        _client
            .from("trip_group_messages")
            .select()
            .eq("group_id", squadId)
            .order("created_at", ascending: true)
            .limit(300)
            .then((rows) {
              if (!liveStarted && !out.isClosed) out.add(shown(rows));
            })
            .catchError((Object e) {
              debugPrint("SquadService.messages first: $e");
            });
      },
      onCancel: () => live?.cancel(),
    );

    return out.stream;
  }

  static Future<void> send(String squadId, String body) async {
    final uid = myUserId;
    final text = body.trim();

    if (uid == null || text.isEmpty) return;

    await _client.from("trip_group_messages").insert({
      "group_id": squadId,
      "user_id": uid,
      "kind": "text",
      "body": text.length > 2000 ? text.substring(0, 2000) : text,
    });
  }

  static Future<void> shareLocation(
    String squadId, {
    required double lat,
    required double lng,
  }) async {
    final uid = myUserId;

    if (uid == null) return;

    await _client.from("trip_group_messages").insert({
      "group_id": squadId,
      "user_id": uid,
      "kind": "location",
      "body": "Shared their location",
      "meta": {"lat": lat, "lng": lng},
    });
  }

  /// Sends a photo to the chat, with an optional caption. The image
  /// goes to the private 'chat-photos' bucket under
  /// `sender/chat/`, which only this chat's members can read.
  /// Returns null on success, or what went wrong.
  static Future<String?> sendPhoto(
    String squadId,
    Uint8List bytes, {
    String caption = "",
  }) async {
    final uid = myUserId;

    if (uid == null) return "Sign in first.";

    final path = "$uid/$squadId/${DateTime.now().millisecondsSinceEpoch}.jpg";

    try {
      await _client.storage
          .from("chat-photos")
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: "image/jpeg"),
          );

      final text = caption.trim();

      await _client.from("trip_group_messages").insert({
        "group_id": squadId,
        "user_id": uid,
        "kind": "photo",
        "body": text.isEmpty
            ? SquadMessage.photoPlaceholder
            : (text.length > 2000 ? text.substring(0, 2000) : text),
        "meta": {"path": path},
      });

      return null;
    } on StorageException catch (e) {
      return e.statusCode == "413"
          ? "That photo is too big. Try a smaller one."
          : "Could not upload the photo. Check your connection.";
    } catch (_) {
      return "Could not send the photo. Check your connection.";
    }
  }

  /// Short-lived links for chat photos, keyed by path. Photos the
  /// caller isn't allowed to see simply come back without a link.
  static Future<Map<String, String>> photoLinks(List<String> paths) async {
    if (paths.isEmpty) return const {};

    try {
      final signed = await _client.storage
          .from("chat-photos")
          .createSignedUrlsResult(paths, 60 * 60);

      return {
        for (final s in signed)
          if (s is SignedUrlSuccess) s.path: s.signedUrl,
      };
    } catch (_) {
      return const {};
    }
  }

  // ============================================================
  // EXPENSES
  // ============================================================

  static Future<List<SquadExpense>> expenses(String squadId) async {
    try {
      final rows = await _client
          .from("trip_group_expenses")
          .select()
          .eq("group_id", squadId)
          .order("created_at", ascending: false);

      return (rows as List)
          .map((r) => SquadExpense.fromJson((r as Map).cast<String, dynamic>()))
          .toList();
    } catch (e) {
      debugPrint("SquadService.expenses: $e");
      return const [];
    }
  }

  static Future<void> addExpense({
    required String squadId,
    required String paidBy,
    required double amount,
    required String description,
  }) async {
    final uid = myUserId;

    if (uid == null) {
      throw StateError("Sign in to add an expense.");
    }

    await _client.from("trip_group_expenses").insert({
      "group_id": squadId,
      "paid_by": paidBy,
      "amount": double.parse(amount.toStringAsFixed(2)),
      "description": description.trim(),
      "created_by": uid,
    });
  }

  static Future<void> deleteExpense(String expenseId) async {
    await _client.from("trip_group_expenses").delete().eq("id", expenseId);
  }

  /// Who owes whom, splitting the trip's total equally across the squad.
  ///
  /// Worked in paise, not rupees as doubles: Rs 100 split three ways is
  /// 33.34 + 33.33 + 33.33, and floating point would otherwise leave a
  /// stray paisa that nobody can settle.
  ///
  /// The split is rounded once, on the total - not per expense. Rounding
  /// each expense and handing its leftover paisa to the same first
  /// people meant those people quietly overpaid a little on every
  /// expense, and a squad where everyone had paid exactly their share
  /// was still told to send each other a few paise. Rounding the total
  /// leaves nobody more than a single paisa off, however many expenses
  /// there are.
  ///
  /// Payments are paired greedily - biggest debtor to biggest creditor
  /// - which keeps the number of UPI transfers close to the minimum.
  /// Someone who paid and has since left the squad is still owed; they
  /// just no longer share in the cost.
  static List<Settlement> settlements({
    required List<SquadMember> members,
    required List<SquadExpense> expenses,
  }) {
    if (members.isEmpty || expenses.isEmpty) return const [];

    final sharers = members.map((m) => m.userId).toList();
    final paid = <String, int>{};
    var total = 0;

    for (final e in expenses) {
      final paise = (e.amount * 100).round();

      paid[e.paidBy] = (paid[e.paidBy] ?? 0) + paise;
      total += paise;
    }

    final base = total ~/ sharers.length;
    var remainder = total - base * sharers.length;

    final balance = <String, int>{};

    for (final id in sharers) {
      var share = base;

      if (remainder > 0) {
        share += 1;
        remainder -= 1;
      }

      balance[id] = (paid[id] ?? 0) - share;
    }

    // A payer who has left the squad is owed everything they paid.
    for (final entry in paid.entries) {
      balance.putIfAbsent(entry.key, () => entry.value);
    }

    final creditors = balance.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final debtors = balance.entries.where((e) => e.value < 0).toList()
      ..sort((a, b) => a.value.compareTo(b.value));

    final owed = {for (final c in creditors) c.key: c.value};
    final owes = {for (final d in debtors) d.key: -d.value};

    final result = <Settlement>[];
    var ci = 0;
    var di = 0;

    while (ci < creditors.length && di < debtors.length) {
      final to = creditors[ci].key;
      final from = debtors[di].key;
      final amount = owed[to]! < owes[from]! ? owed[to]! : owes[from]!;

      if (amount > 0) {
        result.add(
          Settlement(fromUserId: from, toUserId: to, amount: amount / 100),
        );
      }

      owed[to] = owed[to]! - amount;
      owes[from] = owes[from]! - amount;

      if (owed[to] == 0) ci++;
      if (owes[from] == 0) di++;
    }

    return result;
  }

  /// Opens the phone's UPI app - GPay, PhonePe, Paytm, whichever is
  /// installed - with the payee and amount already filled in.
  ///
  /// The money moves person to person over UPI. Batasari never holds
  /// it, which is why this needs no payment gateway, charges no fee,
  /// and is not the payment-aggregator activity that RBI licenses.
  static Future<bool> payByUpi({
    required String upiId,
    required String payeeName,
    required double amount,
    required String note,
  }) async {
    final uri = Uri(
      scheme: "upi",
      host: "pay",
      queryParameters: {
        "pa": upiId,
        "pn": payeeName,
        "am": amount.toStringAsFixed(2),
        "cu": "INR",
        "tn": note.length > 50 ? note.substring(0, 50) : note,
      },
    );

    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint("SquadService.payByUpi: $e");
      return false;
    }
  }

  // ============================================================
  // MY UPI ID
  // ============================================================

  static Future<String?> myUpiId() async {
    final uid = myUserId;

    if (uid == null) return null;

    try {
      final row = await _client
          .from("profiles")
          .select("upi_id")
          .eq("id", uid)
          .maybeSingle();

      return row?["upi_id"] as String?;
    } catch (_) {
      return null;
    }
  }

  static final RegExp upiPattern = RegExp(
    r"^[A-Za-z0-9._-]{2,64}@[A-Za-z]{2,64}$",
  );

  static Future<void> setMyUpiId(String? upiId) async {
    final uid = myUserId;

    if (uid == null) return;

    final value = _blankToNull(upiId);

    await _client.from("profiles").update({"upi_id": value}).eq("id", uid);
  }

  static String? _blankToNull(String? value) {
    final v = value?.trim();

    return (v == null || v.isEmpty) ? null : v;
  }
}
