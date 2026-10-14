import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../models/squad_model.dart';
import '../screens/groups/squad_chat_screen.dart';
import '../services/auth_service.dart';
import '../services/connect_service.dart';
import '../services/squad_service.dart';
import '../services/verified_gate.dart';
import 'connect_person_tile.dart';
import '../theme/look.dart';

bool _busy = false;

/// Tests stand in for the database here: signed in, and the chat with
/// someone (null when it couldn't be found).
@visibleForTesting
bool? debugSignedIn;

@visibleForTesting
Future<Squad?> Function(String userId)? debugOpenChat;

Future<Squad?> _openChat(String userId) async {
  final fake = debugOpenChat;
  if (fake != null) return fake(userId);

  final id = await SquadService.openDirect(userId);
  return SquadService.byId(id);
}

/// Message - a trip's organiser or a traveller's profile.
///
/// For the testing period (Lokesh, 9 Oct 2026) private messages are free
/// for everyone, between connected travellers only: a chat can be
/// started once one of you has accepted the other's connect request, so
/// nobody gets a private chat from someone they didn't accept. The
/// database says the same (open_direct_squad, supabase/v9). A chat that
/// already exists always opens.
///
/// Opens the chat with [userId], or - when you aren't connected yet -
/// offers what leads to it: send a connect request, or accept theirs.
/// Returns how you're connected afterwards when that changed here, so a
/// profile's Connect button can follow; null otherwise. [onBusy] is told
/// while the chat is being looked up.
Future<ConnectState?> openDirectMessage(
  BuildContext context, {
  required String userId,
  required String name,
  void Function(bool busy)? onBusy,
}) async {
  if (_busy) return null;

  if (!(debugSignedIn ?? AuthService.user != null)) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Sign in to message travellers.")),
    );
    return null;
  }

  if (!await VerifiedGate.ensureVerified(context) || !context.mounted) {
    return null;
  }

  _busy = true;
  onBusy?.call(true);

  Object? failure;

  try {
    final chat = await _openChat(userId);

    _busy = false;
    onBusy?.call(false);

    if (chat != null && context.mounted) {
      await SquadChatScreen.open(context, chat);
      return null;
    }
  } catch (e) {
    failure = e;
  }

  _busy = false;
  onBusy?.call(false);

  if (!context.mounted) return null;

  if (failure is PostgrestException && _notConnected(failure)) {
    return _connectFirst(context, userId: userId, name: name);
  }

  if (failure != null &&
      await VerifiedGate.handleConnectError(context, failure)) {
    return null;
  }

  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Could not open a conversation.")),
    );
  }

  return null;
}

bool _notConnected(PostgrestException e) =>
    e.hint == "connect_first" ||
    // Before supabase/v9, starting a chat was Premium.
    e.message.contains("Premium");

/// "Connect with Asha first", with the button that gets there: ask, or
/// accept their request - then the chat opens.
Future<ConnectState?> _connectFirst(
  BuildContext context, {
  required String userId,
  required String name,
}) async {
  final first = name.trim().isEmpty
      ? "them"
      : name.trim().split(RegExp(r"\s+")).first;

  var link = ConnectState.none;

  try {
    for (final p in await ConnectService.mine()) {
      if (p.id == userId) link = p.link;
    }
  } catch (_) {}

  if (!context.mounted) return null;

  // Connected, yet refused: the database hasn't been updated yet.
  if (link == ConnectState.connected) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Could not open a conversation. Try again later."),
      ),
    );
    return null;
  }

  final (title, body) = switch (link) {
    ConnectState.received => (
      "$first wants to connect",
      "Accept, and you can message each other - free.",
    ),
    ConnectState.sent => (
      "Waiting for $first",
      "You've asked $first to connect. Once they accept, you can message "
          "each other - free.",
    ),
    _ => (
      "Connect with $first first",
      "Private messages are free between connected travellers. Once "
          "$first accepts your request, you can message each other - nobody "
          "gets a message from someone they didn't accept.",
    ),
  };

  final go = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: context.look.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 45,
                height: 5,
                decoration: BoxDecoration(
                  color: context.look.rule,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: context.look.wash,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                link == ConnectState.sent
                    ? Icons.schedule
                    : Icons.person_add_alt_1_outlined,
                color: context.look.navy,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: TextStyle(
                fontSize: 14,
                height: 1.55,
                color: context.look.soft,
              ),
            ),
            const SizedBox(height: 22),
            if (link == ConnectState.sent)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(sheetContext, false),
                  child: const Text("OK"),
                ),
              )
            else ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pop(sheetContext, true),
                  icon: Icon(
                    link == ConnectState.received
                        ? Icons.check
                        : Icons.person_add_alt_1_outlined,
                    size: 18,
                  ),
                  label: Text(
                    link == ConnectState.received
                        ? "Accept and message"
                        : "Send connect request",
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(sheetContext, false),
                  child: const Text("Not now"),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  if (go != true || !context.mounted) return null;

  final after = await connectTap(
    context,
    ConnectPerson(id: userId, name: name, link: link),
  );

  // Accepted their request (or they had asked too): the chat opens now.
  if (after == ConnectState.connected && context.mounted) {
    await openDirectMessage(context, userId: userId, name: name);
  }

  return after == link ? null : after;
}
