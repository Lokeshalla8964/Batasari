import 'package:flutter/material.dart';
import '../../theme/glass_theme.dart';

class PageOne extends StatelessWidget {
  const PageOne({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.people_alt_rounded,
              size: 120,
              color: context.glass.brand,
            ),
            SizedBox(height: 30),
            Text(
              "Find Travel Partners",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 15),
            Text(
              "Meet verified travelers and explore the world together safely.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, color: context.glass.ink3),
            ),
          ],
        ),
      ),
    );
  }
}
