import 'package:flutter/material.dart';

import '../../services/free_premium_service.dart';
import '../../theme/look.dart';

/// Profile > Have a code?: the free-month code @batasariapp sent on
/// Instagram, or a friend's Batasari ID. The database checks it (new
/// accounts only, each gift once) and turns Premium on.
class HaveACodeDialog extends StatefulWidget {
  const HaveACodeDialog({super.key, this.redeem});

  /// Checks a code - for tests. The server otherwise.
  final Future<CodeResult> Function(String code)? redeem;

  /// True when a code turned Premium on.
  static Future<bool> show(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => const HaveACodeDialog(),
      ) ??
      false;

  @override
  State<HaveACodeDialog> createState() => _HaveACodeDialogState();
}

class _HaveACodeDialogState extends State<HaveACodeDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  CodeResult? _result;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final code = _code.text.trim();

    if (code.isEmpty || _busy) return;

    setState(() {
      _busy = true;
      _result = null;
    });

    final result = await (widget.redeem ?? FreePremiumService.redeem)(code);

    if (!mounted) return;

    setState(() {
      _busy = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final result = _result;
    final done = result?.ok == true;
    final body = TextStyle(fontSize: 14.5, height: 1.45, color: l.soft);

    return Dialog(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: l.gold.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                done ? Icons.celebration_outlined : Icons.redeem_outlined,
                color: l.gold,
                size: 26,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              done ? result!.title : "Have a code?",
              style: LookText.heading(24, color: l.ink),
            ),
            const SizedBox(height: 8),
            if (done)
              Text(result!.message, style: body)
            else ...[
              Text(
                "Type the code @batasariapp sent you on Instagram, or a "
                "friend's Batasari ID. Codes are for new accounts.",
                style: body,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 24,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: "BT-XXXX-XXXX or a Batasari ID",
                  counterText: "",
                ),
                onSubmitted: (_) => _check(),
              ),
              if (result != null) ...[
                const SizedBox(height: 10),
                Text(
                  result.message,
                  style: TextStyle(fontSize: 13.5, height: 1.4, color: l.danger),
                ),
              ],
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: done
                    ? () => Navigator.pop(context, true)
                    : (_busy ? null : _check),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(done ? "Done" : "Use code"),
              ),
            ),
            if (!done) ...[
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text("Cancel"),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
