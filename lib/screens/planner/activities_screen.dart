import 'package:flutter/material.dart';

class ActivitiesScreen extends StatefulWidget {
  final String destination;

  const ActivitiesScreen({super.key, required this.destination});

  @override
  State<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends State<ActivitiesScreen> {
  bool trekking = false;
  bool sunrise = false;
  bool sunset = false;
  bool boating = false;
  bool photography = false;
  bool campfire = false;
  bool localFoodTour = false;

  int totalCost = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.destination), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Nearby Places & Activities",
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),
            CheckboxListTile(
              value: trekking,
              title: const Text("🥾 Trekking"),
              subtitle: const Text(""),
              onChanged: (value) {
                setState(() {
                  trekking = value!;
                });
              },
            ),

            CheckboxListTile(
              value: sunrise,
              title: const Text("🌅 Sunrise Point"),
              subtitle: const Text(""),
              onChanged: (value) {
                setState(() {
                  sunrise = value!;
                });
              },
            ),

            CheckboxListTile(
              value: sunset,
              title: const Text("🌄 Sunset Point"),
              subtitle: const Text(""),
              onChanged: (value) {
                setState(() {
                  sunset = value!;
                });
              },
            ),

            CheckboxListTile(
              value: boating,
              title: const Text("🚣 Boating"),
              subtitle: const Text(""),
              onChanged: (value) {
                setState(() {
                  boating = value!;
                });
              },
            ),

            CheckboxListTile(
              value: photography,
              title: const Text("📸 Photography Spot"),
              subtitle: const Text(""),
              onChanged: (value) {
                setState(() {
                  photography = value!;
                });
              },
            ),

            CheckboxListTile(
              value: campfire,
              title: const Text("🔥 Campfire"),
              subtitle: const Text(""),
              onChanged: (value) {
                setState(() {
                  campfire = value!;
                });
              },
            ),

            CheckboxListTile(
              value: localFoodTour,
              title: const Text("🍽 Local Food Tour"),
              subtitle: const Text(""),
              onChanged: (value) {
                setState(() {
                  localFoodTour = value!;
                });
              },
            ),

            const SizedBox(height: 30),
            Card(
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Activities Summary",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 10),

                    const SizedBox(height: 10),

                    Text(
                      totalCost == 0
                          ? "No activities selected."
                          : "Selected activities will be added to your trip.",
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 25),

            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.arrow_forward),
                label: const Text("Continue", style: TextStyle(fontSize: 18)),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Activities saved successfully!"),
                    ),
                  );

                  // TODO:
                  // Navigate to Budget Summary Screen
                },
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
