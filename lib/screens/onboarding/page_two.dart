import 'package:flutter/material.dart';
import '../../theme/glass_theme.dart';

class PageTwo extends StatelessWidget {
  const PageTwo({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.travel_explore, size: 120, color: context.glass.brand),
            SizedBox(height: 30),
            Text(
              "Plan Amazing Trips",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 15),
            Text(
              "Create or join trips with like-minded travelers and make unforgettable memories.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, color: context.glass.ink3),
            ),
          ],
        ),
      ),
    );
  }
}
