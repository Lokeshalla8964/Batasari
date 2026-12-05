import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/premium_gate.dart';
import '../../services/support_service.dart';
import '../profile/help_support_screen.dart';
import '../../theme/look.dart';
import '../../widgets/buddy/buddy_avatar.dart';
import '../../widgets/buddy/buddy_painter.dart';
import '../../widgets/look_page.dart';

class _ChatMessage {
  final String text;
  final bool isMe;
  final bool isEscalationNotice;

  /// Laddu's opening line - shown, but not sent as history.
  final bool isGreeting;

  /// Shows a button to the normal ticket form under the message - how
  /// a free account reaches the team when Laddu cannot help.
  final bool linkToTicketForm;

  _ChatMessage(
    this.text, {
    required this.isMe,
    this.isEscalationNotice = false,
    this.isGreeting = false,
    this.linkToTicketForm = false,
  });
}

/// The support assistant. When a person is needed, Premium members get
/// a ticket raised for them; everyone else is pointed to the ticket
/// form in Help & Support. Pushed with `kSupportChatRouteName` so
/// `SupportChatBubble` hides itself while this screen is open.
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key});

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  final TextEditingController _inputController = TextEditingController();

  final List<_ChatMessage> _messages = [
    _ChatMessage(
      "Hi${_name()}! I'm $kBuddyName, your Batasari buddy. Ask me anything "
      "about Batasari - finding people to travel with, squads, splitting "
      "costs, Premium, payments or safety. If I can't answer, I'll pass "
      "it to our team.",
      isMe: false,
      isGreeting: true,
    ),
  ];

  /// ", Asha" - from a real name only, never the email fallback.
  static String _name() {
    if (!AuthService.hasRealName) return "";
    final first = AuthService.displayName.trim().split(RegExp(r"\s+")).first;
    final letters = first.replaceAll(RegExp(r"[^\p{L}]", unicode: true), "");
    if (letters.length <= 1 || letters.length > 20) return "";
    return ", ${letters[0].toUpperCase()}${letters.substring(1)}";
  }

  bool _isProcessing = false;

  /// Laddu keeps talking a moment after a reply lands, as if saying it.
  bool _saying = false;
  Timer? _sayingTimer;

  /// Questions to offer next. The popular ones when the chat opens,
  /// then whatever each reply suggests - so there is always somewhere
  /// to go without typing.
  List<String> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    _loadFaqs();

    // Whether Laddu raises tickets itself - a Premium perk.
    PremiumGate.refresh();
  }

  Future<void> _loadFaqs() async {
    final found = await SupportService.faqs();

    if (!mounted) return;

    setState(() => _suggestions = found);
  }

  @override
  void dispose() {
    _sayingTimer?.cancel();
    _inputController.dispose();
    super.dispose();
  }

  List<Map<String, String>> _historyForRequest() {
    return _messages
        .where((m) => !m.isEscalationNotice && !m.isGreeting)
        .map((m) => {"role": m.isMe ? "user" : "assistant", "content": m.text})
        .toList();
  }

  /// Sends a suggested question as though it had been typed, so it
  /// lands in the history like any other message.
  void _askSuggested(String question) {
    if (_isProcessing) return;

    _inputController.text = question;
    _send();
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();

    if (text.isEmpty || _isProcessing) {
      return;
    }

    final history = _historyForRequest();

    setState(() {
      _messages.add(_ChatMessage(text, isMe: true));
      _isProcessing = true;
    });

    _inputController.clear();

    final result = await SupportService.chat(message: text, history: history);

    if (!mounted) {
      return;
    }

    if (result == null) {
      setState(() => _isProcessing = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Could not reach support. Check your connection and try again.",
          ),
        ),
      );

      return;
    }

    final suggestions = (result["suggestions"] as List<String>?) ?? const [];

    setState(() {
      _messages.add(_ChatMessage(result["reply"] as String, isMe: false));
      _isProcessing = false;
      _saying = true;

      if (suggestions.isNotEmpty) _suggestions = suggestions;
    });

    _sayingTimer?.cancel();
    _sayingTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _saying = false);
    });

    final needsTeam =
        result["escalate"] == true || result["offerTicket"] == true;

    if (!needsTeam) return;

    // Premium: Laddu raises the ticket itself. Everyone else raises it
    // the normal way, from Help & Support.
    await PremiumGate.refresh();

    if (!mounted) return;

    if (PremiumGate.isPremium) {
      await _escalate(
        subject: result["subject"] as String,
        category: result["category"] as String,
        body: text,
      );
    } else {
      setState(() {
        _messages.add(
          _ChatMessage(
            "Our team can help with this. Raise a ticket from Help & "
            "Support and they'll reply in My Support Tickets. (Premium "
            "members get the ticket raised for them by $kBuddyName.)",
            isMe: false,
            isEscalationNotice: true,
            linkToTicketForm: true,
          ),
        );
      });
    }
  }

  Future<void> _escalate({
    required String subject,
    required String category,
    required String body,
  }) async {
    setState(() {
      _messages.add(
        _ChatMessage(
          "Passing this to our support team...",
          isMe: false,
          isEscalationNotice: true,
        ),
      );
    });

    final ticketId = await SupportService.raise(
      subject: subject,
      body: body,
      category: category,
      escalatedFromChat: true,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _messages.add(
        _ChatMessage(
          ticketId != null
              ? "I've raised a support ticket for you. Our team will "
                    "reply in My Support Tickets, usually within 4 hours."
              : "Sign in first so our team can reply to you - then send "
                    "it again.",
          isMe: false,
          isEscalationNotice: true,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Scaffold(
      backgroundColor: l.canvas,
      appBar: AppBar(
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        leadingWidth: 68,
        leading: const Padding(
          padding: EdgeInsets.only(left: 16),
          child: Center(child: LookBackButton()),
        ),
        titleSpacing: 4,
        backgroundColor: l.canvas,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Row(
          children: [
            // Talking while it works out an answer, and a moment after.
            BuddyTalker(talking: _isProcessing || _saying, size: 42),

            const SizedBox(width: 10),

            // The name, then what it is - someone opening this for the
            // first time should not have to guess who Laddu is. Flexible:
            // on a 320-wide phone at 130% text the line ran past the bar
            // (every_screen_layout_test, 14 Nov 2026).
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(kBuddyName, style: LookText.heading(19, color: l.ink)),
                  const SizedBox(height: 1),
                  Text(
                    "Your Batasari buddy",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // Its own weight, not the bar title's bold.
                    style: TextStyle(
                      fontFamily: LookText.text,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                      color: l.soft,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              itemCount: _messages.length,
              itemBuilder: (context, index) => _bubble(_messages[index]),
            ),
          ),

          if (_suggestions.isNotEmpty && !_isProcessing) _suggestionChips(),

          if (_isProcessing)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),

          _buildInput(),
        ],
      ),
    );
  }

  Widget _suggestionChips() {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        itemCount: _suggestions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final q = _suggestions[i];

          return ActionChip(
            label: Text(q, style: const TextStyle(fontSize: 12.5)),
            onPressed: () => _askSuggested(q),
            backgroundColor: context.look.surface,
            side: BorderSide(color: context.look.rule),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          );
        },
      ),
    );
  }

  Widget _bubble(_ChatMessage message) {
    final l = context.look;

    final Color background = message.isEscalationNotice
        ? l.gold.withValues(alpha: l.isDark ? 0.16 : 0.12)
        : message.isMe
        ? l.brand
        : (l.isDark ? l.raised : l.surface);

    final Color textColor = message.isMe && !message.isEscalationNotice
        ? Colors.white
        : l.ink;

    final bubble = Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: const BoxConstraints(maxWidth: 300),
      decoration: BoxDecoration(
        color: background,
        border: message.isEscalationNotice
            ? Border.all(color: l.gold.withValues(alpha: 0.35))
            : null,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(message.isMe ? 18 : 4),
          bottomRight: Radius.circular(message.isMe ? 4 : 18),
        ),
        boxShadow: l.isDark || message.isMe
            ? null
            : const [
                BoxShadow(
                  color: Color(0x140E1726),
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
      ),
      child: Text(
        message.text,
        style: TextStyle(color: textColor, fontSize: 14.5, height: 1.4),
      ),
    );

    return Align(
      alignment: message.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: !message.linkToTicketForm
          ? bubble
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bubble,
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const HelpSupportScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.support_agent, size: 18),
                  label: const Text("Raise a support ticket"),
                ),
              ],
            ),
    );
  }

  Widget _buildInput() {
    final l = context.look;

    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        10,
        12,
        10 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: l.surface,
        border: Border(top: BorderSide(color: l.rule)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputController,
              enabled: !_isProcessing,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: "Ask about the app or your trip...",
                isDense: true,
                filled: true,
                fillColor: l.canvas,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // The screen's main button: vermilion.
          CircleAvatar(
            radius: 22,
            backgroundColor: l.accent,
            child: IconButton(
              tooltip: "Send",
              onPressed: _isProcessing ? null : _send,
              icon: Icon(Icons.send_rounded, color: l.onAccent, size: 19),
            ),
          ),
        ],
      ),
    );
  }
}
