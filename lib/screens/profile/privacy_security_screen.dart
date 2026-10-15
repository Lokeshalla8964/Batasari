import 'package:flutter/material.dart';

import '../../services/launch_service.dart';
import '../../services/traveller_search_service.dart';
import '../../services/support_service.dart';
import 'community_guidelines_screen.dart';
import 'privacy_policy_screen.dart';
import 'terms_conditions_screen.dart';
import 'blocked_people_screen.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Privacy & Security: how a member's details are actually protected,
/// the policies, and a way to have the account deleted.
///
/// This screen used to be controls that did nothing - Change Password
/// (Batasari has no passwords; sign-in is a one-time code), a
/// Two-Factor switch, Profile Visibility, Hide Phone, Hide Email and
/// two location switches, all forgotten the moment the screen closed,
/// and a Blocked Users list of two invented people shown to everyone.
/// A privacy control that silently does nothing is worse than none, so
/// what's left is only what is true.
class PrivacySecurityScreen extends StatelessWidget {
  const PrivacySecurityScreen({super.key});

  Future<void> _requestDeletion(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete your account?"),
        content: const Text(
          "We'll delete your account and your data - your profile, "
          "trips, squads and messages. This can't be undone.\n\n"
          "Our team deletes it within 7 days and lets you know when "
          "it's done. Active Premium time isn't refunded.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.look.danger),
            child: const Text("Request deletion"),
          ),
        ],
      ),
    );

    if (ok != true || !context.mounted) return;

    final ticket = await SupportService.raise(
      subject: "Delete my account",
      body:
          "Please delete my Batasari account and all my data. "
          "(Requested from Privacy & Security.)",
      category: "Account Issue",
    );

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ticket != null
              ? "Request sent. We'll delete your account within 7 days."
              : "Couldn't send the request. Check your connection and try again.",
        ),
      ),
    );
  }

  /// A part of the page: its name in the serif, a hairline above all
  /// but the first.
  Widget _section(String title, {bool first = false}) {
    return LookSection(
      title: title,
      size: 22,
      rule: !first,
      padding: EdgeInsets.only(top: first ? 22 : 26, bottom: 14),
    );
  }

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const LookPageTitle(
            "Privacy & Security",
            hint: "How your details are kept safe, and what you control.",
            padding: EdgeInsets.zero,
          ),

          _section("How your details are protected", first: true),
          const LookRowGroup(
            children: [
              LookRow(
                icon: Icons.lock_outline,
                title: "No password to steal",
                subtitle:
                    "You sign in with a one-time code sent to your email or "
                    "phone. Batasari never asks for your OTP, UPI PIN or "
                    "bank details.",
              ),
              LookRow(
                icon: Icons.phone_locked_outlined,
                title: "Your number stays private",
                subtitle:
                    "Other travellers see your phone number only after a "
                    "request to join a trip has been accepted - never "
                    "while just browsing.",
              ),
              LookRow(
                icon: Icons.alternate_email,
                title: "Your email is never shown",
                subtitle:
                    "Other travellers see your name, photo, verified tick and "
                    "the About me details you choose to add. Never your "
                    "email, and never your date of birth - only your age.",
              ),
              LookRow(
                icon: Icons.location_on_outlined,
                title: "Location only when you share it",
                subtitle:
                    "Nearby uses your location to find places around you. It "
                    "goes to a squad only when you tap Share location in "
                    "that squad's chat.",
              ),
            ],
          ),

          _section("People"),
          LookRowGroup(
            children: [
              const _FindMeByName(),
              LookRow(
                icon: Icons.block,
                title: "Blocked people",
                subtitle: "See who you've blocked, or unblock",
                onTap: () => _open(context, const BlockedPeopleScreen()),
              ),
            ],
          ),

          _section("Your data"),
          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.delete_outline,
                danger: true,
                title: "Delete my account",
                subtitle: "Removes your account and your data",
                onTap: () => _requestDeletion(context),
              ),
            ],
          ),

          _section("Policies"),
          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.description_outlined,
                title: "Privacy Policy",
                onTap: () => _open(context, const PrivacyPolicyScreen()),
              ),
              LookRow(
                icon: Icons.gavel_outlined,
                title: "Terms & Conditions",
                onTap: () => _open(context, const TermsConditionsScreen()),
              ),
              LookRow(
                icon: Icons.handshake_outlined,
                title: "Community Guidelines",
                onTap: () => _open(context, const CommunityGuidelinesScreen()),
              ),
              LookRow(
                icon: Icons.receipt_long_outlined,
                title: "Refund & Cancellation",
                trailing: Icon(
                  Icons.open_in_new,
                  size: 18,
                  color: context.look.faint,
                ),
                onTap: () => LaunchService.policy("refund"),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Let others find me" - whether search finds this traveller by their
/// name, and whether Connect shows them to travellers going their way. A
/// Batasari ID always finds its owner: sharing it is asking to be found.
///
/// Shows the saved setting, and puts the switch back if a change
/// couldn't be saved - a privacy switch must never show a choice that
/// isn't in force.
class _FindMeByName extends StatefulWidget {
  const _FindMeByName();

  @override
  State<_FindMeByName> createState() => _FindMeByNameState();
}

class _FindMeByNameState extends State<_FindMeByName> {
  /// Null until loaded.
  bool? _on;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final on = await TravellerSearchService.findableByName();
    if (mounted) setState(() => _on = on);
  }

  Future<void> _set(bool on) async {
    final before = _on;

    setState(() {
      _on = on;
      _saving = true;
    });

    final saved = await TravellerSearchService.setFindableByName(on);

    if (!mounted) return;

    setState(() {
      _saving = false;
      if (!saved) _on = before;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !saved
              ? "Couldn't save that. Check your connection and try again."
              : on
              ? "Others can find you by name in Connect."
              : "Others can't find you by name now.",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _on != null && !_saving;

    return LookRow(
      icon: Icons.person_search_outlined,
      title: "Let others find me",
      subtitle:
          "By name, and in Connect. Anyone you give your Batasari ID to "
          "can still find you.",
      trailing: Switch(value: _on ?? true, onChanged: ready ? _set : null),
      onTap: ready ? () => _set(!_on!) : null,
    );
  }
}
