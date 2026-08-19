import 'package:flutter/material.dart';

class AiExplanationCard extends StatelessWidget {
  final String transport;
  final String reason;
  final String savings;
  final String tradeOff;
  final int confidence;

  const AiExplanationCard({
    super.key,
    required this.transport,
    required this.reason,
    required this.savings,
    required this.tradeOff,
    required this.confidence,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "🧠 Why did AI recommend this?",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            ListTile(
              leading: const Icon(Icons.directions_transit),
              title: Text(transport),
              subtitle: Text(reason),
            ),

            const Divider(),

            ListTile(
              leading: const Icon(Icons.savings, color: Colors.green),
              title: const Text("Estimated Savings"),
              trailing: Text(
                savings,
                style: const TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            ListTile(
              leading: const Icon(Icons.compare_arrows),
              title: const Text("Trade-off"),
              subtitle: Text(tradeOff),
            ),

            ListTile(
              leading: const Icon(Icons.psychology),
              title: const Text("AI Confidence"),
              trailing: Text("$confidence%"),
            ),
          ],
        ),
      ),
    );
  }
}
