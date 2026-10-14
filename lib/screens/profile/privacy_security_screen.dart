import 'package:flutter/material.dart';

import '../../services/launch_service.dart';
import '../../services/traveller_search_service.dart';
import '../../services/support_service.dart';
import 'community_guidelines_screen.dart';
import 'privacy_policy_screen.dart';
import 'terms_conditions_screen.dart';
import 'blocked_people_screen.dart';
import '../../theme/look.dart';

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

  Widget _fact(IconData icon, String title, String body) {
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: context.look.navy, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: context.look.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: context.look.soft,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(String heading, List<Widget> children) {
    return Builder(
      builder: (context) => Card(
        margin: const EdgeInsets.only(bottom: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                heading,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: context.look.ink,
                ),
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text("Privacy & Security"),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card("How your details are protected", [
            _fact(
              Icons.lock_outline,
              "No password to steal",
              "You sign in with a one-time code sent to your email or "
                  "phone. Batasari never asks for your OTP, UPI PIN or "
                  "bank details.",
            ),
            _fact(
              Icons.phone_locked_outlined,
              "Your number stays private",
              "Other travellers see your phone number only after a "
                  "request to join a trip has been accepted - never "
                  "while just browsing.",
            ),
            _fact(
              Icons.alternate_email,
              "Your email is never shown",
              "Other travellers see your name, photo, verified tick and "
                  "the About me details you choose to add. Never your email, "
                  "and never your date of birth - only your age.",
            ),
            _fact(
              Icons.location_on_outlined,
              "Location only when you share it",
              "Nearby uses your location to find places around you. It "
                  "goes to a squad only when you tap Share location in "
                  "that squad's chat.",
            ),
            const SizedBox(height: 8),
          ]),

          _card("People", [
            const _FindMeByName(),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.block),
              title: const Text("Blocked people"),
              subtitle: const Text("See who you've blocked, or unblock"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BlockedPeopleScreen()),
              ),
            ),
          ]),

          _card("Your data", [
            ListTile(
              leading: Icon(Icons.delete_outline, color: context.look.danger),
              title: const Text("Delete my account"),
              subtitle: const Text("Removes your account and your data"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () => _requestDeletion(context),
            ),
          ]),

          _card("Policies", [
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text("Privacy Policy"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.gavel_outlined),
              title: const Text("Terms & Conditions"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const TermsConditionsScreen(),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.handshake_outlined),
              title: const Text("Community Guidelines"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const CommunityGuidelinesScreen(),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text("Refund & Cancellation"),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => LaunchService.policy("refund"),
            ),
          ]),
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
    return SwitchListTile(
      secondary: const Icon(Icons.person_search_outlined),
      title: const Text("Let others find me"),
      subtitle: const Text(
        "By name, and in Connect. Anyone you give your Batasari ID to "
        "can still find you.",
      ),
      value: _on ?? true,
      onChanged: _on == null || _saving ? null : _set,
    );
  }
}
