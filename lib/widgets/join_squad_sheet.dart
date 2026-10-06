import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/squad_service.dart';
import '../theme/app_theme.dart';
import '../services/verified_gate.dart';

/// Enter a friend's invite code and land in their squad.
///
/// The invite code is the only way into a private squad - by design
/// you cannot see it until you are in it - so this is the other half
/// of every "Share invite" a squad organiser sends.
///
/// Pops with the joined squad's id, or null.
class JoinSquadSheet extends StatefulWidget {
  const JoinSquadSheet({super.key});

  static Future<String?> show(BuildContext context) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const JoinSquadSheet(),
    );
  }

  @override
  State<JoinSquadSheet> createState() => _JoinSquadSheetState();
}

class _JoinSquadSheetState extends State<JoinSquadSheet> {
  final _code = TextEditingController();
  bool _joining = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _code.text.trim().toUpperCase();

    if (code.length < 6) {
      setState(() => _error = "Invite codes are 6 or 8 characters");
      return;
    }

    setState(() {
      _joining = true;
      _error = null;
    });

    try {
      final id = await SquadService.joinByCode(code);

      if (mounted) Navigator.pop(context, id);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      if (await VerifiedGate.handleConnectError(context, e)) {
        if (mounted) setState(() => _joining = false);
        return;
      }
      if (!mounted) return;

      // The database's own wording is written for people: "That invite
      // code does not match a group.", "This group is full (10 of 10
      // members)." Showing it beats a generic failure.
      setState(() {
        _joining = false;
        _error = e.message;
      });
    } catch (_) {
      setState(() {
        _joining = false;
        _error = "Could not join. Check your connection and try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            "Join a squad",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            "Enter the invite code a friend shared with you.",
            style: TextStyle(color: AppTheme.muted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            autofocus: true,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            maxLength: 8,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r"[A-Za-z0-9]")),
            ],
            onSubmitted: (_) => _join(),
            style: const TextStyle(
              fontSize: 26,
              letterSpacing: 8,
              fontWeight: FontWeight.w800,
            ),
            decoration: InputDecoration(
              hintText: "ABC234",
              counterText: "",
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _joining ? null : _join,
              child: _joining
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text("Join"),
            ),
          ),
        ],
      ),
    );
  }
}
