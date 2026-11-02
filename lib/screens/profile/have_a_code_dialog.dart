import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/free_premium_service.dart';
import '../../theme/look.dart';

/// Profile > Have a code?: the free-month code @batasariapp sent on
/// Instagram, or a friend's Batasari ID. The database checks it (new
/// accounts only, each gift once) and turns Premium on. While this
/// account can still get the free month, it also says how: follow
/// @batasariapp and DM PREMIUM with the Batasari ID shown here.
class HaveACodeDialog extends StatefulWidget {
  const HaveACodeDialog({super.key, this.redeem, this.invites});

  /// Checks a code - for tests. The server otherwise.
  final Future<CodeResult> Function(String code)? redeem;

  /// Your Batasari ID and whether you can still get the month - for
  /// tests. The server otherwise.
  final Future<Invites?> Function()? invites;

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
  Invites? _mine;

  @override
  void initState() {
    super.initState();
    _loadMine();
  }

  Future<void> _loadMine() async {
    final mine = await (widget.invites ?? FreePremiumService.myInvites)();

    if (mounted) setState(() => _mine = mine);
  }

  /// How to get a free-month code, while this account can still have one.
  bool get _showHow {
    final mine = _mine;
    final until = mine?.newUntil;

    return mine != null &&
        mine.tagOn &&
        !mine.hadTag &&
        mine.code.isNotEmpty &&
        until != null &&
        until.isAfter(DateTime.now());
  }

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
            if (!done && _showHow) ...[
              const SizedBox(height: 12),
              _howToGetOne(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _howToGetOne() {
    final l = context.look;
    final id = _mine!.code;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      decoration: BoxDecoration(color: l.wash, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "No code yet?",
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: l.ink),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              "Follow @batasariapp on Instagram and DM us PREMIUM with your "
              "Batasari ID. We'll send a code for 1 month free.",
              style: TextStyle(fontSize: 13.5, height: 1.4, color: l.soft),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  id,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                    color: l.ink,
                  ),
                ),
              ),
              IconButton(
                tooltip: "Copy",
                icon: const Icon(Icons.copy_rounded, size: 20),
                color: l.navy,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: id));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text("Batasari ID copied")),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
