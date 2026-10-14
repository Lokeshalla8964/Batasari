import 'package:flutter/material.dart';
import '../../theme/look.dart';

class PageThree extends StatelessWidget {
  const PageThree({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shield, size: 120, color: context.look.navy),
            SizedBox(height: 30),
            Text(
              "Travel Safely",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 15),
            Text(
              "SOS, live location sharing, women safety features, emergency contacts, and AI assistance for every journey.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, color: context.look.soft),
            ),
          ],
        ),
      ),
    );
  }
}
