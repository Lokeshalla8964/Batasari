import 'package:flutter/material.dart';

import '../../widgets/traveller_search.dart';

/// Find someone you know by their name or Batasari ID - moved here from
/// the top of Connect, which is now about who's going your way.
class FindTravellerScreen extends StatefulWidget {
  const FindTravellerScreen({super.key});

  @override
  State<FindTravellerScreen> createState() => _FindTravellerScreenState();
}

class _FindTravellerScreenState extends State<FindTravellerScreen> {
  final _text = TextEditingController();
  String _query = "";

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(title: const Text("Find a traveller")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TravellerSearchField(
            controller: _text,
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 16),
          TravellerSearchResults(query: _query),
        ],
      ),
    );
  }
}
