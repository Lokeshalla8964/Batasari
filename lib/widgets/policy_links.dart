import 'package:flutter/material.dart';

import '../services/launch_service.dart';
import '../theme/app_theme.dart';

/// "Terms · Privacy · Refunds · Contact" - links to the policy pages
/// on batasariapp.com (LaunchService.policy). The web app's old copies
/// of them now forward there (web/vercel.json).
///
/// A payment provider checks that these are reachable from wherever
/// people pay, and people deciding whether to pay should be able to
/// read them - so they sit under sign-in and under the Premium price.
class PolicyLinks extends StatelessWidget {
  const PolicyLinks({
    super.key,
    this.pages = const ["terms", "privacy", "refund", "contact"],
  });

  final List<String> pages;

  static const _labels = {
    "terms": "Terms",
    "privacy": "Privacy",
    "refund": "Refunds",
    "contact": "Contact",
  };

  @override
  Widget build(BuildContext context) {
    final links = <Widget>[];

    for (final page in pages) {
      if (links.isNotEmpty) {
        links.add(Text("·", style: TextStyle(color: Colors.grey.shade500)));
      }

      links.add(
        InkWell(
          onTap: () => LaunchService.policy(page),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(
              _labels[page] ?? page,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: links,
    );
  }
}
