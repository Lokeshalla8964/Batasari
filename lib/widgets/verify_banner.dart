import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/verified_gate.dart';
import 'get_verified_sheet.dart';
import 'glass/glass.dart';

/// The reminder on Home and Connect for people without the Verified
/// tick. It shows every time the screen opens; the ✕ hides it for the
/// rest of the day and it comes back the next. Gone for good once the
/// tick arrives.
class VerifyBanner extends StatefulWidget {
  const VerifyBanner({super.key, this.margin = EdgeInsets.zero});

  final EdgeInsetsGeometry margin;

  static const String _hiddenKey = "batasari.verify_banner.hidden_on";

  /// Today, as the day the ✕ was last tapped is stored.
  @visibleForTesting
  static String today([DateTime? now]) {
    final d = now ?? DateTime.now();
    final mm = d.month.toString().padLeft(2, "0");
    final dd = d.day.toString().padLeft(2, "0");
    return "${d.year}-$mm-$dd";
  }

  @override
  State<VerifyBanner> createState() => _VerifyBannerState();
}

class _VerifyBannerState extends State<VerifyBanner> {
  bool _hiddenToday = false;

  @override
  void initState() {
    super.initState();
    VerifiedGate.current();
    _readHidden();
  }

  Future<void> _readHidden() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hidden =
          prefs.getString(VerifyBanner._hiddenKey) == VerifyBanner.today();
      if (mounted && hidden != _hiddenToday) {
        setState(() => _hiddenToday = hidden);
      }
    } catch (_) {
      // No storage (a private browser window): it just shows.
    }
  }

  Future<void> _hideForToday() async {
    setState(() => _hiddenToday = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(VerifyBanner._hiddenKey, VerifyBanner.today());
    } catch (_) {
      // Hidden for this visit only.
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VerifiedStatus?>(
      valueListenable: VerifiedGate.status,
      builder: (context, status, _) {
        if (status == null || status.isVerified || _hiddenToday) {
          return const SizedBox.shrink();
        }

        final g = context.glass;
        final waiting = status.step == VerifiedStep.waiting;

        return Padding(
          padding: widget.margin,
          child: GlassSurface(
            radius: 20,
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            child: Row(
              children: [
                Icon(
                  waiting ? Icons.hourglass_top : Icons.verified_outlined,
                  size: 22,
                  color: waiting ? g.gold2 : g.sky,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    waiting
                        ? "We're checking your selfie - you'll hear from us "
                              "soon."
                        : "Get the Verified tick to join trips and meet "
                              "travellers",
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: g.ink,
                    ),
                  ),
                ),
                if (!waiting) ...[
                  const SizedBox(width: 8),
                  GlassButton(
                    onPressed: () => GetVerifiedSheet.show(context, status),
                    small: true,
                    child: const Text("Get verified"),
                  ),
                ],
                IconButton(
                  tooltip: "Hide for today",
                  visualDensity: VisualDensity.compact,
                  onPressed: _hideForToday,
                  icon: const Icon(Icons.close, size: 18),
                  color: g.ink3,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
