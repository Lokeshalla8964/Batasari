import 'package:flutter/material.dart';

import '../models/transport_model.dart';
import '../theme/glass_theme.dart';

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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Colors.orange, size: 20),

          const SizedBox(width: 9),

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
                fontSize: 11.5,
                height: 1.4,
                color: context.glass.ink2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
