import 'package:flutter/material.dart';
import '../../models/destination_model.dart';
import '../../models/nearby_place_model.dart';
import '../../models/trip_plan_model.dart';
import 'budget_summary_screen.dart';
import '../../data/destination_data.dart';

class NearbyPlacesScreen extends StatefulWidget {
  final TripPlan trip;

  const NearbyPlacesScreen({super.key, required this.trip});

  @override
  State<NearbyPlacesScreen> createState() => _NearbyPlacesScreenState();
}

class _NearbyPlacesScreenState extends State<NearbyPlacesScreen> {
  final List<NearbyPlace> selectedPlaces = [];

  Destination? destination;

  @override
  void initState() {
    super.initState();

    print("Trip Destination = ${widget.trip.destination}");

    destination = destinations.firstWhere(
      (d) => d.name.trim() == widget.trip.destination.trim(),
      orElse: () {
        print("NOT FOUND");
        return Destination(
          name: "",
          category: "",
          image: "",
          description: "",
          duration: "",
          distance: "",
          budget: "",
          rating: 0,
          nearbyPlaces: [],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(destination?.name ?? "Nearby Places"),
        centerTitle: true,
      ),

      body: destination!.nearbyPlaces.isEmpty
          ? const Center(child: Text("No nearby places found."))
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    "Select the places you want to visit during your trip.\n\n"
                    "Some attractions may charge an entry fee or activity fee at the location. "
                    "Those charges are collected directly by the destination operator, not by TripConnect.",
                    style: TextStyle(fontSize: 15),
                  ),
                ),

                Expanded(
                  child: ListView.builder(
                    itemCount: destination!.nearbyPlaces.length,
                    itemBuilder: (context, index) {
                      final place = destination!.nearbyPlaces[index];

                      final isSelected = selectedPlaces.contains(place);

                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        elevation: 3,

                        child: Padding(
                          padding: const EdgeInsets.all(16),

                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,

                            children: [
                              Row(
                                children: [
                                  Icon(place.icon, color: Colors.blue),

                                  const SizedBox(width: 10),

                                  Expanded(
                                    child: Text(
                                      place.name,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),

                                  if (place.isPaid)
                                    const Chip(label: Text("Paid"))
                                  else
                                    const Chip(label: Text("Free")),
                                ],
                              ),

                              const SizedBox(height: 10),

                              Text(place.type),

                              const SizedBox(height: 8),

                              Text(place.description),

                              const SizedBox(height: 8),

                              Text("Distance : ${place.distance}"),

                              const SizedBox(height: 15),
                              Row(
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        if (isSelected) {
                                          selectedPlaces.remove(place);
                                        } else {
                                          selectedPlaces.add(place);
                                        }
                                      });
                                    },
                                    icon: Icon(
                                      isSelected ? Icons.check : Icons.add,
                                    ),
                                    label: Text(
                                      isSelected ? "Added" : "Add to My Trip",
                                    ),
                                  ),

                                  const SizedBox(width: 10),

                                  OutlinedButton.icon(
                                    onPressed: () {
                                      showDialog(
                                        context: context,
                                        builder: (_) => AlertDialog(
                                          title: Text(place.name),
                                          content: Text(place.description),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context),
                                              child: const Text("Close"),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.info_outline),
                                    label: const Text("View Details"),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                BudgetSummaryScreen(trip: widget.trip),
                          ),
                        );
                      },
                      child: const Text(
                        "Continue",
                        style: TextStyle(fontSize: 18),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
