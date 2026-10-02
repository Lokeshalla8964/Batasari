import 'package:flutter/material.dart';

import '../../services/feedback_service.dart';
import '../../theme/app_theme.dart';
import 'help_support_screen.dart';

/// Profile -> Send feedback: a rating and a few words about the app.
///
/// Not a support channel - nobody is promised a reply here, so anything
/// broken is pointed at Help & Support, where a ticket gets one.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _message = TextEditingController();

  int? _rating;
  bool _sending = false;

  static const _ratingWords = [
    "Not good",
    "Could be better",
    "It's okay",
    "Good",
    "Love it",
  ];

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _message.text.trim();

    if (text.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Tell us a little more first.")),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _sending = true);

    final ok = await FeedbackService.send(rating: _rating, message: text);

    if (!mounted) return;

    setState(() => _sending = false);

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't send it. Check your connection and try again.",
          ),
        ),
      );
      return;
    }

    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Thank you! We read every message.")),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text("Send feedback")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        children: [
          const Text(
            "How's Batasari for you?",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),

          const SizedBox(height: 6),

          const Text(
            "Ideas, things you like, things that annoy you - it all helps "
            "us decide what to build next.",
            style: TextStyle(
              fontSize: 13.5,
              color: AppTheme.muted,
              height: 1.45,
            ),
          ),

          const SizedBox(height: 22),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: _ratingWords[i - 1],
                  onPressed: () =>
                      setState(() => _rating = _rating == i ? null : i),
                  iconSize: 40,
                  icon: Icon(
                    (_rating ?? 0) >= i
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: (_rating ?? 0) >= i
                        ? const Color(0xFFF5A524)
                        : Colors.grey.shade400,
                  ),
                ),
            ],
          ),

          SizedBox(
            height: 22,
            child: Center(
              child: Text(
                _rating == null
                    ? "Tap a star (optional)"
                    : _ratingWords[_rating! - 1],
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _rating == null ? AppTheme.muted : AppTheme.ink,
                ),
              ),
            ),
          ),

          const SizedBox(height: 22),

          TextField(
            controller: _message,
            minLines: 5,
            maxLines: 10,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: "Your feedback",
              hintText: "What should we improve, add or keep?",
              alignLabelWithHint: true,
            ),
          ),

          const SizedBox(height: 16),

          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: const Text("Send feedback"),
            ),
          ),

          const SizedBox(height: 24),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.primaryWash,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.support_agent,
                  color: AppTheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Something broken, or need an answer? Raise a ticket "
                        "in Help & Support - the team replies there.",
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.ink,
                          height: 1.45,
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const HelpSupportScreen(),
                          ),
                        ),
                        child: const Text("Open Help & Support"),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
