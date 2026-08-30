import 'package:flutter/material.dart';

class InviteMemberScreen extends StatefulWidget {
  const InviteMemberScreen({super.key});

  @override
  State<InviteMemberScreen> createState() => _InviteMemberScreenState();
}

class _InviteMemberScreenState extends State<InviteMemberScreen> {
  final TextEditingController searchController = TextEditingController();

  // Empty until there is a real traveller directory to invite from.
  // This used to list four invented people (Rahul, Priya, Arjun,
  // Sneha) with made-up routes, shown as if they were real users you
  // could add to your group.
  final List<Map<String, dynamic>> travelers = [];

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Invite Members",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          // ============================================================
          // SEARCH
          // ============================================================
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: searchController,
              decoration: InputDecoration(
                hintText: "Search Traveler",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
            ),
          ),

          // ============================================================
          // TRAVELER LIST
          // ============================================================
          Expanded(
            child: ListView.builder(
              itemCount: travelers.length,
              itemBuilder: (context, index) {
                final traveler = travelers[index];

                final String travelerName = traveler["name"] as String;

                final String travelerRoute = traveler["route"] as String;

                final bool isInvited = traveler["invited"] as bool;

                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
                  ),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(
                      radius: 25,
                      child: Icon(Icons.person),
                    ),

                    title: Text(
                      travelerName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),

                    subtitle: Text(travelerRoute),

                    trailing: ElevatedButton(
                      onPressed: isInvited
                          ? null
                          : () => _inviteTraveler(traveler, travelerName),
                      child: Text(isInvited ? "Invited" : "Invite"),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // INVITE TRAVELER
  // ============================================================

  Future<void> _inviteTraveler(
    Map<String, dynamic> traveler,
    String travelerName,
  ) async {
    debugPrint(
      "InviteMemberScreen: Opening invite confirmation for $travelerName",
    );

    final bool? invite = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Invite Member"),
          content: Text("Invite $travelerName to this group?"),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text("Invite"),
            ),
          ],
        );
      },
    );

    // IMPORTANT:
    // The method is inside a State class, so use State.mounted.
    if (!mounted) {
      debugPrint("InviteMemberScreen: Screen is no longer mounted.");
      return;
    }

    if (invite != true) {
      debugPrint("InviteMemberScreen: Invitation cancelled.");
      return;
    }

    setState(() {
      traveler["invited"] = true;
    });

    debugPrint("InviteMemberScreen: $travelerName invited successfully.");

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("$travelerName invited successfully 🎉")),
    );
  }
}
