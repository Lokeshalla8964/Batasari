import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class Trip {
  final String destination;
  final String date;
  final String transport;
  final String status;
  final String budget;
  final int companions;

  Trip({
    required this.destination,
    required this.date,
    required this.transport,
    required this.status,
    required this.budget,
    required this.companions,
  });
}

class MyTripsScreen extends StatefulWidget {
  const MyTripsScreen({super.key});

  @override
  State<MyTripsScreen> createState() => _MyTripsScreenState();
}

class _MyTripsScreenState extends State<MyTripsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<Trip> trips = [
    Trip(
      destination: "Goa",
      date: "12 Aug - 16 Aug",
      transport: "Flight",
      status: "Upcoming",
      budget: "₹18,000",
      companions: 3,
    ),
    Trip(
      destination: "Manali",
      date: "20 Jul - 25 Jul",
      transport: "Bus",
      status: "Ongoing",
      budget: "₹12,500",
      companions: 2,
    ),
    Trip(
      destination: "Ooty",
      date: "10 Jun - 14 Jun",
      transport: "Train",
      status: "Completed",
      budget: "₹9,000",
      companions: 4,
    ),
    Trip(
      destination: "Mysore",
      date: "05 May - 08 May",
      transport: "Car",
      status: "Cancelled",
      budget: "₹6,000",
      companions: 1,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  List<Trip> getTrips(String status) {
    return trips.where((trip) => trip.status == status).toList();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text("My Trips"),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: "Upcoming"),
            Tab(text: "Ongoing"),
            Tab(text: "Completed"),
            Tab(text: "Cancelled"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTripList("Upcoming"),
          _buildTripList("Ongoing"),
          _buildTripList("Completed"),
          _buildTripList("Cancelled"),
        ],
      ),
    );
  }

  Widget _buildTripList(String status) {
    final filteredTrips = getTrips(status);

    if (filteredTrips.isEmpty) {
      return Center(
        child: Text(
          "No $status trips",
          style: const TextStyle(fontSize: 18, color: Colors.grey),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: filteredTrips.length,
      itemBuilder: (context, index) {
        final trip = filteredTrips[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          elevation: 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on, color: AppTheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        trip.destination,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Chip(label: Text(trip.status)),
                  ],
                ),

                const SizedBox(height: 16),

                Row(
                  children: [
                    const Icon(Icons.calendar_today, size: 18),
                    const SizedBox(width: 8),
                    Text(trip.date),
                  ],
                ),

                const SizedBox(height: 10),

                Row(
                  children: [
                    const Icon(Icons.directions, size: 18),
                    const SizedBox(width: 8),
                    Text(trip.transport),
                  ],
                ),

                const SizedBox(height: 10),

                Row(
                  children: [
                    const Icon(Icons.currency_rupee, size: 18),
                    const SizedBox(width: 8),
                    Text("Budget: ${trip.budget}"),
                  ],
                ),

                const SizedBox(height: 10),

                Row(
                  children: [
                    const Icon(Icons.group, size: 18),
                    const SizedBox(width: 8),
                    Text("${trip.companions} Companion(s)"),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
