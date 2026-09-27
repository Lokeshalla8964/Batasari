import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/squad_model.dart';
import '../theme/app_theme.dart';

/// The scam warning.
///
/// Travel groups of strangers are where the common scams live: someone
/// "books" a bus or a homestay for the group and asks for everyone's
/// share up front, a "refund" arrives as a QR code to scan, an OTP is
/// asked for to "confirm your seat". The warning is shown where people
/// meet - once per squad, the first time it is opened on this device
/// (created, joined with a code, or accepted onto a trip), and once on
/// Connect, the first time it is opened.
class ScamAlert {
  const ScamAlert._();

  static const _squadsKey = "scam_alert_squads";
  static const _connectKey = "scam_alert_connect";

  static Future<void> forSquad(BuildContext context, Squad squad) async {
    final prefs = await _prefs();
    final seen = prefs?.getStringList(_squadsKey) ?? const <String>[];

    if (seen.contains(squad.id) || !context.mounted) return;

    await _show(
      context,
      title: squad.isDirect ? "Before you chat" : "New squad - stay safe",
      lead: squad.isDirect
          ? "You're chatting with someone you may not have met yet."
          : "You're about to plan a trip with people you may not have "
                "met yet.",
    );

    await prefs?.setStringList(_squadsKey, [...seen, squad.id]);
  }

  static Future<void> forConnect(BuildContext context) async {
    final prefs = await _prefs();

    if ((prefs?.getBool(_connectKey) ?? false) || !context.mounted) return;

    await _show(
      context,
      title: "Travel with people, not scams",
      lead:
          "Connect is where you meet travellers you don't know yet. "
          "Most are just like you - but scams are common, so:",
    );

    await prefs?.setBool(_connectKey, true);
  }

  /// Null when storage is unavailable - the warning then shows every
  /// time rather than never.
  static Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static Future<void> _show(
    BuildContext context, {
    required String title,
    required String lead,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.shield_outlined,
          color: AppTheme.primary,
          size: 36,
        ),
        title: Text(title, textAlign: TextAlign.center),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lead,
                style: const TextStyle(color: AppTheme.ink, height: 1.4),
              ),
              const SizedBox(height: 14),
              const _Point(
                Icons.money_off,
                "Never pay anyone in advance to \"book\" a bus, a room or "
                "your spot on a trip.",
              ),
              const _Point(
                Icons.password,
                "Never share an OTP, your UPI PIN or bank details. "
                "Batasari will never ask for them.",
              ),
              const _Point(
                Icons.qr_code_2,
                "You never scan a QR code or enter your PIN to receive "
                "money - that only ever sends it.",
              ),
              const _Point(
                Icons.chat_outlined,
                "Be careful if someone rushes you to WhatsApp or "
                "Telegram, or pushes you to decide fast.",
              ),
              const _Point(
                Icons.groups_outlined,
                "Meet first in a public place, and tell someone at home "
                "your plan.",
              ),
              const _Point(
                Icons.receipt_long_outlined,
                "Pay only your share of what you've actually spent "
                "together, through Split costs.",
              ),
              const _Point(
                Icons.flag_outlined,
                "Something feels off? Report it from the chat's info "
                "screen.",
              ),
            ],
          ),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("I understand"),
            ),
          ),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppTheme.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppTheme.ink,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
