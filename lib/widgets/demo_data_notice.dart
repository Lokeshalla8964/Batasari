import 'package:flutter/material.dart';

import '../models/transport_model.dart';

/// The "this is demo data" banner, extracted from
/// TransportSelectionScreen so Choose Transport and the compare screen
/// show the identical warning rather than two disclaimers that could
/// drift apart in wording.
///
/// Train/flight results can be live now (when a provider key is
/// configured and the lookup succeeds) while bus/cab always remain
/// demonstration data - the wording softens rather than blanket-
/// labelling everything shown as fake.
class DemoDataNotice extends StatelessWidget {
  final List<TransportModel> options;

  const DemoDataNotice({super.key, required this.options});

  @override
  Widget build(BuildContext context) {
    final bool anyLive = options.any((t) => t.isLive);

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
              anyLive
                  ? "Fares marked “Live” are real, current prices. "
                        "Bus and cab options remain demonstration data "
                        "until a booking partner is connected."
                  : "These are demonstration transport "
                        "options for the current UI. Real-time "
                        "availability, prices and boarding/"
                        "dropping points will be connected "
                        "through approved transport APIs later.",
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
