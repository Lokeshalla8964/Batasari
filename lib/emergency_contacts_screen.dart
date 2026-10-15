import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'add_contact_screen.dart';
import 'services/launch_service.dart';
import 'theme/look.dart';
import 'widgets/look_page.dart';
import 'widgets/look_widgets.dart';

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
      appBar: const LookBar(),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: addContact,
        icon: const Icon(Icons.add),
        label: const Text("Add Contact"),
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
        children: [
          const LookPageTitle(
            "Emergency Contacts",
            hint: "Who to call if something goes wrong on a trip.",
            padding: EdgeInsets.zero,
          ),

          const SizedBox(height: 20),

          if (loading)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (contacts.isEmpty)
            const LookEmpty(
              icon: Icons.contact_phone_outlined,
              title: "No emergency contacts yet",
              hint:
                  "Add the people you'd want called if something goes "
                  "wrong on a trip. They're saved on this phone, so they "
                  "work even without signal.",
            )
          else
            for (var i = 0; i < contacts.length; i++) _card(contacts[i], i),
        ],
      ),
    );
  }

  Widget _card(EmergencyContact contact, int index) {
    final l = context.look;

    return LookCard(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 16, 6, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LookAvatar(name: contact.name, radius: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
                      style: LookText.heading(20, color: l.ink),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      "${contact.relationship} · ${contact.phone}",
                      style: TextStyle(fontSize: 13.5, color: l.soft),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: "Edit",
                icon: Icon(Icons.edit_outlined, color: l.soft),
                onPressed: () => _edit(index),
              ),
              IconButton(
                tooltip: "Remove",
                icon: Icon(Icons.delete_outline, color: l.danger),
                onPressed: () => _delete(index),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _callContact(contact),
                    icon: const Icon(Icons.call, size: 18),
                    label: const Text("Call"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: l.success,
                      foregroundColor: l.isDark ? l.canvas : Colors.white,
                    ),
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _smsContact(contact),
                    icon: const Icon(Icons.sms_outlined, size: 18),
                    label: const Text("SMS"),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
