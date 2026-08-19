import 'package:flutter/material.dart';

import 'home_page.dart';
import '../planner/trip_planner_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  static const List<String> _titles = [
    "TripConnect",
    "Explore",
    "AI Trip Planner",
    "Chat",
    "Profile",
  ];

  // The planner is embedded here, so it leaves its own app bar off and uses
  // the one above instead.
  static const List<Widget> _pages = [
    HomePage(),
    Center(child: Text("🔍 Explore", style: TextStyle(fontSize: 24))),
    TripPlannerScreen(embedded: true),
    Center(child: Text("💬 Chat", style: TextStyle(fontSize: 24))),
    Center(child: Text("👤 Profile", style: TextStyle(fontSize: 24))),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_titles[_selectedIndex])),

      // IndexedStack keeps each tab alive, so a half-filled planner survives a
      // trip to another tab and back.
      body: IndexedStack(index: _selectedIndex, children: _pages),

      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        selectedItemColor: Theme.of(context).colorScheme.primary,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
          BottomNavigationBarItem(icon: Icon(Icons.explore), label: "Explore"),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_circle),
            label: "Create",
          ),
          BottomNavigationBarItem(icon: Icon(Icons.chat), label: "Chat"),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: "Profile"),
        ],
      ),
    );
  }
}
