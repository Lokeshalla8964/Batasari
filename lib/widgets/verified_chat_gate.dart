import 'package:flutter/material.dart';

import '../services/verified_gate.dart';
import '../theme/app_theme.dart';
import 'get_verified_sheet.dart';

/// Squad chat's composer, or - for someone without the Verified tick -
/// a bar saying how to get it. The messages above stay readable either
/// way; only sending needs the tick.
class VerifiedChatGate extends StatefulWidget {
  const VerifiedChatGate({super.key, required this.child});

  /// The usual composer.
  final Widget child;

  @override
  State<VerifiedChatGate> createState() => _VerifiedChatGateState();
}

class _VerifiedChatGateState extends State<VerifiedChatGate> {
  @override
  void initState() {
    super.initState();
    VerifiedGate.current();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VerifiedStatus?>(
      valueListenable: VerifiedGate.status,
      builder: (context, status, _) {
        if (status == null || status.isVerified) return widget.child;

        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppTheme.line)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_outlined,
                  size: 20,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    "Get the Verified tick to send messages",
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => GetVerifiedSheet.show(context, status),
                  child: const Text("Get verified"),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
