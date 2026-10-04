import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/share_service.dart';
import '../theme/app_theme.dart';

/// The words sent when someone shares their Batasari ID.
String batasariIdInvite(String id) =>
    "Find me on Batasari - my Batasari ID is $id. Search it in Connect "
    "to see my trips and travel together: https://app.batasariapp.com";

/// "Batasari ID: 0B82B945" with Copy and Share - so friends can find
/// each other by searching it in Connect.
class BatasariIdRow extends StatelessWidget {
  const BatasariIdRow({super.key, required this.id});

  final String id;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: id));

    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("Batasari ID copied")));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: AppTheme.primaryWash,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.badge_outlined, size: 18, color: AppTheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: "Batasari ID: ",
                      style: TextStyle(color: AppTheme.muted),
                    ),
                    TextSpan(
                      text: id,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: AppTheme.ink,
                      ),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
          IconButton(
            tooltip: "Copy",
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.copy_rounded, size: 20),
            color: AppTheme.primary,
            onPressed: () => _copy(context),
          ),
          IconButton(
            tooltip: "Share",
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.share_outlined, size: 20),
            color: AppTheme.primary,
            onPressed: () => ShareService.shareText(batasariIdInvite(id)),
          ),
        ],
      ),
    );
  }
}
