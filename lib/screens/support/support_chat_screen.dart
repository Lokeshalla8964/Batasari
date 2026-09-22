import 'package:flutter/material.dart';

import '../../services/support_service.dart';
import '../../theme/app_theme.dart';

class _ChatMessage {
  final String text;
  final bool isMe;
  final bool isEscalationNotice;

  const _ChatMessage(
    this.text, {
    required this.isMe,
    this.isEscalationNotice = false,
  });
}

/// The AI support assistant - app/trip questions only, everything else
/// escalates to a human ticket. Pushed with `kSupportChatRouteName` so
/// `SupportChatBubble` hides itself while this screen is open.
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key});

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  final TextEditingController _inputController = TextEditingController();

  final List<_ChatMessage> _messages = [
    const _ChatMessage(
      "Hi, I'm Dari. Ask me anything about the app, your trips, or "
      "planning one - and anything I can't answer myself, I'll pass "
      "to the support team as a ticket.",
      isMe: false,
    ),
  ];

  bool _isProcessing = false;

  /// True once a reply has come back saying the model could not be
  /// reached - no key, no credit, rate limited.
  ///
  /// Worth showing, because the alternative is an assistant that
  /// answers every single question with "I'll pass that to the team"
  /// and looks broken rather than unfunded. The banner appears only
  /// after a real failed attempt, so it disappears by itself the day
  /// the provider is funded - there is no flag to remember to turn off.
  bool _assistantDown = false;

  /// Suggested questions, from the backend. Empty until they load, and
  /// empty for good if the call fails - the chat works without them.
  List<String> _faqs = const [];

  /// Chips are a starting point, not furniture. Once the traveller has
  /// asked something of their own, a row of suggestions is just clutter
  /// sitting between them and the conversation.
  bool get _showFaqs => _faqs.isNotEmpty && _messages.length <= 1;

  @override
  void initState() {
    super.initState();
    _loadFaqs();
  }

  Future<void> _loadFaqs() async {
    final found = await SupportService.faqs();

    if (!mounted) return;

    setState(() => _faqs = found);
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  List<Map<String, String>> _historyForRequest() {
    return _messages
        .where((m) => !m.isEscalationNotice)
        .map((m) => {"role": m.isMe ? "user" : "assistant", "content": m.text})
        .toList();
  }

  /// Sends a suggested question as though it had been typed.
  ///
  /// Deliberately not a shortcut that renders a canned answer: it goes
  /// through the assistant like any other message, so the reply is in
  /// its voice, it lands in the history, and a follow-up question makes
  /// sense in context.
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
          content: Text("Could not reach support. Check your connection and try again."),
        ),
      );

      return;
    }

    setState(() {
      _messages.add(_ChatMessage(result["reply"] as String, isMe: false));
      _isProcessing = false;

      if (result["unavailable"] == true) {
        _assistantDown = true;
      }
    });

    if (result["escalate"] == true) {
      await _escalate(
        subject: result["subject"] as String,
        category: result["category"] as String,
        body: text,
      );
    }
  }

  Future<void> _escalate({
    required String subject,
    required String category,
    required String body,
  }) async {
    setState(() {
      _messages.add(
        const _ChatMessage(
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
              ? "A support ticket has been raised - our team will follow up soon."
              : "Sign in to raise a support ticket, or use Email/Call Support "
                    "from the Help & Support screen.",
          isMe: false,
          isEscalationNotice: true,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                "assets/brand/dari_avatar.png",
                width: 30,
                height: 30,
              ),
            ),

            const SizedBox(width: 10),

            // The name, then what it is - someone opening this for the
            // first time should not have to guess who Dari is.
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "Dari",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  "Batasari's travel assistant",
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.muted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_assistantDown)
            Container(
              width: double.infinity,
              color: const Color(0xFFFFF4E5),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 16,
                    color: AppTheme.gold,
                  ),

                  const SizedBox(width: 8),

                  Expanded(
                    child: Text(
                      "Dari can't answer questions at the moment. "
                      "What you send here goes to our team as a "
                      "support ticket, and they'll reply in the app.",
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: Colors.brown.shade800,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(15),
              itemCount: _messages.length,
              itemBuilder: (context, index) => _bubble(_messages[index]),
            ),
          ),

          if (_showFaqs) _faqChips(),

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

  Widget _faqChips() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "People usually ask",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade600,
              ),
            ),

            const SizedBox(height: 8),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _faqs
                  .map(
                    (q) => ActionChip(
                      label: Text(
                        q,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      onPressed: () => _askSuggested(q),
                      backgroundColor: Colors.white,
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble(_ChatMessage message) {
    final Color background = message.isEscalationNotice
        ? Colors.amber.shade50
        : message.isMe
        ? AppTheme.primary
        : Colors.white;

    final Color textColor = message.isMe && !message.isEscalationNotice
        ? Colors.white
        : AppTheme.ink;

    return Align(
      alignment: message.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: background,
          border: message.isEscalationNotice
              ? Border.all(color: Colors.amber.shade200)
              : null,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(message.isMe ? 18 : 4),
            bottomRight: Radius.circular(message.isMe ? 4 : 18),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.10),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          message.text,
          style: TextStyle(color: textColor, fontSize: 14.5, height: 1.4),
        ),
      ),
    );
  }

  Widget _buildInput() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      color: Colors.white,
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
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),

          CircleAvatar(
            radius: 22,
            backgroundColor: AppTheme.primary,
            child: IconButton(
              onPressed: _isProcessing ? null : _send,
              icon: const Icon(Icons.send, color: Colors.white, size: 19),
            ),
          ),
        ],
      ),
    );
  }
}
