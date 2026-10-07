import 'package:flutter/material.dart';

import 'auth_service.dart';
import '../theme/app_theme.dart';
import 'premium_link.dart';

/// One place that decides what a free account may and may not do.
///
/// Every premium-gated feature routes through here rather than each
/// screen calling AuthService.isPremium() and inventing its own
/// upsell - that way the limits below are the single source of truth,
/// and the "you need premium for this" experience is identical
/// wherever a user hits it.
///
/// Safety features are deliberately absent from this file. Emergency
/// contacts, Safe mode and safety alerts stay free for everyone, and
/// nothing here should ever gate them.
class PremiumGate {
  PremiumGate._();

  /// How many people a free account may connect with.
  ///
  /// Premium removes the cap entirely.
  static const int freeConnectionLimit = 5;

  /// Cached so a gate check while building a list doesn't fire a
  /// network call per row. Refreshed by [refresh].
  static bool _isPremium = false;

  static bool get isPremium => _isPremium;

  /// Re-reads the tier from the server. Call after sign-in and after a
  /// successful premium purchase.
  static Future<void> refresh() async {
    _isPremium = await AuthService.isPremium();
  }

  /// Returns true if the user may proceed. When they may not, shows a
  /// sheet explaining what premium unlocks and offering the upgrade,
  /// then returns false.
  ///
  /// [feature] is shown to the user, so phrase it as the thing they
  /// were trying to do ("send private messages"), not a feature flag.
  static Future<bool> require(
    BuildContext context, {
    required String feature,
    required String benefit,
  }) async {
    // Re-check rather than trust the cache: a user may have bought
    // premium in another session since this one started.
    await refresh();

    if (_isPremium) {
      return true;
    }

    if (!context.mounted) {
      return false;
    }

    await _showUpsell(context, feature: feature, benefit: benefit);

    return false;
  }

  static Future<void> _showUpsell(
    BuildContext context, {
    required String feature,
    required String benefit,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 45,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              const SizedBox(height: 22),

              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.workspace_premium,
                  color: Color(0xFFDB8A3A),
                ),
              ),

              const SizedBox(height: 16),

              Text(
                "Premium unlocks $feature",
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                benefit,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: Colors.grey.shade700,
                ),
              ),

              const SizedBox(height: 22),

              // The app doesn't sell Premium (see PremiumLink): it says
              // what Premium unlocks, and that's all.
              if (!PremiumLink.canBuyHere)
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text("OK"),
                  ),
                )
              else ...[
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(sheetContext);

                      PremiumLink.open(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      "See Premium",
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 6),

                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text("Not now"),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
