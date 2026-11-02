import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../services/free_premium_service.dart';
import '../../services/share_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/sign_in_required.dart';

/// Profile > Invite friends: your Batasari ID works as a friend code. A
/// friend new to Batasari who uses it gets 5 days of Premium; you get 15
/// when one of them has their face check approved - once (v20).
class InviteFriendsScreen extends StatefulWidget {
  const InviteFriendsScreen({super.key, this.load, this.share});

  /// Where the code and counts come from - for tests. The server otherwise.
  final Future<Invites?> Function()? load;

  /// Sends the invite - for tests. The share sheet otherwise.
  final Future<bool> Function(String text)? share;

  @override
  State<InviteFriendsScreen> createState() => _InviteFriendsScreenState();
}

class _InviteFriendsScreenState extends State<InviteFriendsScreen> {
  Invites? invites;
  bool loading = true;

  bool get _signedIn => widget.load != null || AuthService.isSignedIn;

  @override
  void initState() {
    super.initState();
    if (_signedIn) _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);

    final found = await (widget.load ?? FreePremiumService.myInvites)();

    if (!mounted) return;

    setState(() {
      loading = false;
      // Without an answer, the ID on this phone still works as a code.
      invites = found ?? Invites(code: AuthService.shortUserId, friendsOn: false);
    });
  }

  Future<void> _share() async {
    final text = invites?.shareText;

    if (text == null) return;

    await (widget.share ?? ShareService.shareText)(text);
  }

  @override
  Widget build(BuildContext context) {
    if (!_signedIn) {
      return const SignInRequired(
        title: "Invite friends",
        reason: "Sign in to invite your friends",
      );
    }

    final l = context.look;
    final inv = invites;
    final body = TextStyle(fontSize: 14.5, height: 1.45, color: l.soft);

    return Scaffold(
      backgroundColor: l.canvas,
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text("Invite friends", style: LookText.heading(28, color: l.ink)),
          const SizedBox(height: 6),
          Text(
            inv?.friendsOn == true
                ? "Your Batasari ID is a code for your friends."
                : "Share Batasari with friends who'd travel with you.",
            style: body,
          ),
          const SizedBox(height: 18),
          if (loading || inv == null)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            LookCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CapsLabel(inv.friendsOn ? "Your code" : "Your Batasari ID"),
                  const SizedBox(height: 10),
                  _code(inv.code),
                  if (inv.friendsOn) ...[
                    const SizedBox(height: 16),
                    _point(
                      Icons.workspace_premium_outlined,
                      inv.bonusDone
                          ? "You've had your ${inv.bonusEach} days - thank you! "
                                "Friends still get their ${inv.friendDays} days."
                          : "When a friend joins with it and gets verified, you "
                                "get ${inv.bonusEach} days of Premium. Once for each person.",
                    ),
                    const SizedBox(height: 10),
                    _point(
                      Icons.card_giftcard_outlined,
                      "A friend who is new to Batasari types it in Profile → "
                      "Have a code? and gets ${inv.friendDays} days of Premium free.",
                    ),
                  ],
                ],
              ),
            ),
            if (inv.friendsOn) ...[
              const SizedBox(height: 12),
              LookCard(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Icon(Icons.groups_outlined, color: l.navy, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        inv.earnedLine,
                        style: TextStyle(fontSize: 14, height: 1.4, color: l.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _share,
                icon: const Icon(Icons.share_outlined),
                label: const Text("Share with friends"),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The code, big enough to read out, and a copy button.
  Widget _code(String code) {
    final l = context.look;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(color: l.wash, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Expanded(
            child: Text(
              code,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
                color: l.ink,
              ),
            ),
          ),
          IconButton(
            tooltip: "Copy",
            icon: const Icon(Icons.copy_rounded, size: 22),
            color: l.navy,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Code copied")),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _point(IconData icon, String text) {
    final l = context.look;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, color: l.gold, size: 19),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 14, height: 1.45, color: l.ink)),
        ),
      ],
    );
  }
}
