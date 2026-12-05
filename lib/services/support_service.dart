import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_config.dart';
import 'auth_service.dart';

/// Support tickets.
///
/// Before this, the Help & Support form told the user outright that it
/// had not submitted anything and to send an email instead. Tickets now
/// go to the database, where staff read and answer them through the
/// admin site.
///
/// Who sees what is decided by Row Level Security on the server, not
/// here: a traveller can only ever read their own tickets, whatever
/// this code asks for.
class SupportService {
  SupportService._();

  static SupabaseClient get _client => Supabase.instance.client;

  /// Raise a ticket. Returns its id, or null if it could not be saved.
  static Future<String?> raise({
    required String subject,
    required String body,
    String category = "general",
    bool escalatedFromChat = false,
  }) async {
    final id = AuthService.user?.id;

    if (id == null) {
      return null;
    }

    try {
      final row = await _client
          .from("support_tickets")
          .insert({
            "user_id": id,
            "subject": subject.trim(),
            "body": body.trim(),
            "category": category,
            "escalated_from_chat": escalatedFromChat,
          })
          .select("id")
          .single();

      return row["id"]?.toString();
    } catch (_) {
      return null;
    }
  }

  /// This user's tickets, newest activity first.
  static Future<List<Map<String, dynamic>>> myTickets() async {
    final id = AuthService.user?.id;

    if (id == null) {
      return const [];
    }

    try {
      final rows = await _client
          .from("support_tickets")
          .select()
          .eq("user_id", id)
          .order("updated_at", ascending: false);

      return List<Map<String, dynamic>>.from(rows as List);
    } catch (_) {
      return const [];
    }
  }

  /// The conversation on one ticket, oldest first.
  static Future<List<Map<String, dynamic>>> messages(String ticketId) async {
    try {
      final rows = await _client
          .from("ticket_messages")
          .select()
          .eq("ticket_id", ticketId)
          .order("created_at", ascending: true);

      return List<Map<String, dynamic>>.from(rows as List);
    } catch (_) {
      return const [];
    }
  }

  /// Write back on your own ticket.
  ///
  /// `from_staff` is deliberately false and not a parameter: the
  /// database policy rejects a traveller trying to post as support, so
  /// there is no reason to offer it here.
  static Future<bool> reply({
    required String ticketId,
    required String body,
  }) async {
    final id = AuthService.user?.id;

    if (id == null) {
      return false;
    }

    try {
      await _client.from("ticket_messages").insert({
        "ticket_id": ticketId,
        "author_id": id,
        "body": body.trim(),
        "from_staff": false,
      });

      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sends one message (plus optional prior turns) to the AI support
  /// assistant. Returns null on any failure - network, timeout, or a
  /// non-200 - so the caller can fall back to a generic retry message
  /// rather than surfacing anything about why it failed.
  ///
  /// `history` entries are `{"role": "user"|"assistant", "content": ...}`,
  /// oldest first - the exact shape `backend/support-bot.js` expects.
  /// The suggested questions shown as chips in the assistant.
  ///
  /// Comes from the backend rather than a list in the app, and that is
  /// the point: the same file builds the assistant's prompt, so a
  /// question offered here is one it can answer. A hardcoded list here
  /// would drift from what the assistant knows, and the way that fails
  /// is a traveller tapping the app's own suggestion and being handed a
  /// support ticket.
  ///
  /// An empty list on any failure - the chat works without chips, and a
  /// broken help suggestion is not worth an error message.
  static Future<List<String>> faqs() async {
    try {
      final response = await http
          .get(Uri.parse("${ApiConfig.baseUrl}/api/support/faqs"))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return const [];
      }

      final data = jsonDecode(response.body);

      if (data["success"] != true) {
        return const [];
      }

      return List<Map<String, dynamic>>.from(data["faqs"] as List)
          .map((f) => (f["question"] as String?) ?? "")
          .where((q) => q.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// The signed-in traveller's session, sent with each chat message so
  /// Laddu can use their first name, and count abusive messages against
  /// the right account (backend/dari-guard.js checks it with Supabase).
  /// Null when signed out - or before Supabase starts, in tests.
  static String? _accessToken() {
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> chat({
    required String message,
    List<Map<String, String>>? history,
  }) async {
    try {
      final messages = [
        ...?history,
        {"role": "user", "content": message},
      ];
      final token = _accessToken();

      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/api/support/chat"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"messages": messages, "accessToken": ?token}),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) {
        return null;
      }

      return {
        "reply": data["reply"]?.toString() ?? "",
        "escalate": data["escalate"] == true,

        // The answer's advice is "send this to the team" - the chat
        // shows a button for it rather than raising a ticket unasked.
        "offerTicket": data["offerTicket"] == true,

        // What to offer next, as tappable questions.
        "suggestions": (data["suggestions"] as List? ?? const [])
            .whereType<String>()
            .toList(),
        "category": data["category"]?.toString() ?? "Other",
        "subject": data["subject"]?.toString() ?? "Support request",
      };
    } catch (_) {
      return null;
    }
  }

  /// Label and colour for a status value, so the app and the admin site
  /// describe a ticket the same way.
  static String statusLabel(String? status) {
    switch (status) {
      case "open":
        return "Open";
      case "in_progress":
        return "Being looked at";
      case "resolved":
        return "Resolved";
      case "closed":
        return "Closed";
      default:
        return "Open";
    }
  }
}
