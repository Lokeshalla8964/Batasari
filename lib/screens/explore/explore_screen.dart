import 'package:flutter/material.dart';
import 'category_screen.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Explore"), centerTitle: true),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search Bar
            TextField(
              decoration: InputDecoration(
                hintText: "Search destinations...",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Title
            const Text(
              "Explore Categories",
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 15),

            // Category Cards
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _categoryCard(context, "Weekend Trips", Icons.landscape),
                _categoryCard(context, "Long Vacations", Icons.flight),
                _categoryCard(context, "Budget Trips", Icons.savings),
                _categoryCard(context, "Spiritual Trips", Icons.temple_hindu),
                _categoryCard(context, "Adventure Trips", Icons.hiking),
                _categoryCard(context, "Hidden Gems", Icons.explore),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryCard(BuildContext context, String title, IconData icon) {
    return SizedBox(
      width: 170,
      height: 100,
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => CategoryScreen(categoryName: title),
              ),
            );
            // Navigation will be added in Part 2
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 35, color: Colors.blue),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
