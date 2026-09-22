import 'package:flutter/material.dart';

import 'add_contact_screen.dart';
import 'services/launch_service.dart';
import 'theme/app_theme.dart';

class EmergencyContact {
  final String name;
  final String phone;
  final String relationship;

  EmergencyContact({
    required this.name,
    required this.phone,
    required this.relationship,
  });
}

class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key});

  @override
  State<EmergencyContactsScreen> createState() =>
      _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  final List<EmergencyContact> contacts = [
    EmergencyContact(
      name: "Father",
      phone: "+91 9876543210",
      relationship: "Father",
    ),
    EmergencyContact(
      name: "Mother",
      phone: "+91 9876543211",
      relationship: "Mother",
    ),
  ];

  // ============================================================
  // CALL / SMS
  // ============================================================
  //
  // These buttons previously only showed a "Calling..." snackbar and
  // never dialled anything. On an emergency screen that is the worst
  // possible failure - the user believes help is being contacted.

  Future<void> _callContact(EmergencyContact contact) async {
    final ok = await LaunchService.call(contact.phone);

    if (!ok && mounted) {
      _showLaunchFailure("start a call to", contact);
    }
  }

  Future<void> _smsContact(EmergencyContact contact) async {
    final ok = await LaunchService.sms(
      contact.phone,
      message: "I need help. Sent from Batasari.",
    );

    if (!ok && mounted) {
      _showLaunchFailure("open a message to", contact);
    }
  }

  void _showLaunchFailure(String action, EmergencyContact contact) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Could not $action ${contact.name}. "
          "Dial ${contact.phone} directly.",
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> addContact() async {
    if (contacts.length >= 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Maximum 5 emergency contacts allowed.")),
      );
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddContactScreen()),
    );

    if (result != null) {
      setState(() {
        contacts.add(
          EmergencyContact(
            name: result["name"],
            phone: result["phone"],
            relationship: result["relationship"],
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),

      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text("Emergency Contacts"),
        centerTitle: true,
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: addContact,
        icon: const Icon(Icons.add),
        label: const Text("Add Contact"),
      ),

      body: contacts.isEmpty
          ? const Center(
              child: Text(
                "No Emergency Contacts Added",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: contacts.length,
              itemBuilder: (context, index) {
                final contact = contacts[index];

                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              radius: 28,
                              child: Icon(Icons.person),
                            ),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    contact.name,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(contact.relationship),
                                  Text(contact.phone),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => _callContact(contact),
                                icon: const Icon(Icons.call),
                                label: const Text("Call"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ),

                            const SizedBox(width: 10),

                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () => _smsContact(contact),
                                icon: const Icon(Icons.sms),
                                label: const Text("SMS"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primary,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.edit,
                                color: Colors.orange,
                              ),
                              onPressed: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text("Edit feature coming soon."),
                                  ),
                                );
                              },
                            ),

                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () {
                                setState(() {
                                  contacts.removeAt(index);
                                });

                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text("Contact deleted."),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
