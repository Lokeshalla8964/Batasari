import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AiSavingsCard extends StatelessWidget {
  const AiSavingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              "💰 AI Savings",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 15),

            ListTile(
              leading: Icon(Icons.train, color: Colors.green),
              title: Text("Train instead of Flight"),
              trailing: Text(
                "Save ₹3,800",
                style: TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            ListTile(
              leading: Icon(Icons.home, color: AppTheme.primary),
              title: Text("Homestay instead of Hotel"),
              trailing: Text(
                "Save ₹2,000",
                style: TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            ListTile(
              leading: Icon(Icons.restaurant, color: Colors.orange),
              title: Text("Local Restaurants"),
              trailing: Text(
                "Save ₹700",
                style: TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            Divider(),

            Align(
              alignment: Alignment.centerRight,
              child: Text(
                "🎉 Total Estimated Savings: ₹6,500",
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
