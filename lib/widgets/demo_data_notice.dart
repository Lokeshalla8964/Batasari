import 'package:flutter/material.dart';

import '../models/transport_model.dart';
import '../theme/look.dart';

/// The "this is demo data" banner, extracted from
/// TransportSelectionScreen so Choose Transport and the compare screen
/// show the identical warning rather than two disclaimers that could
/// drift apart in wording.
///
/// Train and flight fares are live (or a recent copy of a live answer);
/// buses have no data source, so nothing is listed for them. Says
/// nothing when there is nothing listed - a warning about "these
/// options" under an empty list was describing options that weren't
/// there.
class DemoDataNotice extends StatelessWidget {
  final List<TransportModel> options;

  const DemoDataNotice({super.key, required this.options});

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();

    final bool allLive = options.every((t) => t.isLive);

    return Container(
      padding: const EdgeInsets.all(16),
      // A gold tint: a note, not an alarm - and it reads in dark mode.
      decoration: BoxDecoration(
        color: context.look.gold.withValues(
          alpha: context.look.isDark ? 0.14 : 0.10,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: context.look.gold, size: 20),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              allLive
                  ? "These are real fares from the operator. They can "
                        "change before you book - the booking site shows "
                        "the final price."
                  : "Fares without the “Live” tag are samples, not real "
                        "prices. Check the booking site before you plan "
                        "around them.",
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: context.look.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
