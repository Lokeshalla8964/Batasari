import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  /// Saved on the phone, not in Supabase, on purpose: the moment these
  /// are needed is the moment the network is least likely to be there.
  /// A contact list that needs a server to load is one that fails in a
  /// ghat road with no signal.
  ///
  /// It used to start pre-filled with "Father +91 9876543210" and
  /// "Mother +91 9876543211" - numbers that belong to strangers, or to
  /// nobody - and to forget any contact the user added the moment the
  /// app closed. So after a restart, "Call Father" on the emergency
  /// screen dialled someone else's father. It starts empty now, and
  /// what you add stays.
  static const String _prefsKey = "emergency_contacts_v1";

  final List<EmergencyContact> contacts = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);

      if (raw != null) {
        final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();

        contacts
          ..clear()
          ..addAll(
            list.map(
              (m) => EmergencyContact(
                name: m["name"] as String? ?? "",
                phone: m["phone"] as String? ?? "",
                relationship: m["relationship"] as String? ?? "Other",
              ),
            ),
          );
      }
    } catch (e) {
      debugPrint("EmergencyContacts: could not load - $e");
    }

    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        _prefsKey,
        jsonEncode([
          for (final c in contacts)
            {"name": c.name, "phone": c.phone, "relationship": c.relationship},
        ]),
      );
    } catch (e) {
      debugPrint("EmergencyContacts: could not save - $e");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not save your contacts on this phone."),
          ),
        );
      }
    }
  }

  Future<void> _edit(int index) async {
    final current = contacts[index];

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddContactScreen(
          initial: {
            "name": current.name,
            "phone": current.phone,
            "relationship": current.relationship,
          },
        ),
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      contacts[index] = EmergencyContact(
        name: result["name"],
        phone: result["phone"],
        relationship: result["relationship"],
      );
    });

    await _save();
  }

  Future<void> _delete(int index) async {
    final contact = contacts[index];

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Remove contact?"),
        content: Text(
          "${contact.name} will no longer be on your emergency list.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Remove"),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    setState(() => contacts.removeAt(index));

    await _save();
  }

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

      await _save();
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

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : contacts.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.contact_phone_outlined,
                      size: 48,
                      color: AppTheme.muted,
                    ),
                    SizedBox(height: 12),
                    Text(
                      "No emergency contacts yet",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      "Add the people you'd want called if something goes "
                      "wrong on a trip. They're saved on this phone, so they "
                      "work even without signal.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.muted, height: 1.45),
                    ),
                  ],
                ),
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
                              tooltip: "Edit",
                              icon: const Icon(
                                Icons.edit,
                                color: Colors.orange,
                              ),
                              onPressed: () => _edit(index),
                            ),

                            IconButton(
                              tooltip: "Remove",
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _delete(index),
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
