import 'package:flutter/material.dart';

import 'widgets/look_page.dart';
import 'widgets/look_widgets.dart';

class AddContactScreen extends StatefulWidget {
  const AddContactScreen({super.key, this.initial});

  /// When set, the screen edits this contact instead of adding one.
  /// Keys: name, phone, relationship.
  final Map<String, String>? initial;

  @override
  State<AddContactScreen> createState() => _AddContactScreenState();
}

class _AddContactScreenState extends State<AddContactScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController nameController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();

  String relationship = "Father";

  bool get editing => widget.initial != null;

  @override
  void initState() {
    super.initState();

    final initial = widget.initial;

    if (initial != null) {
      nameController.text = initial["name"] ?? "";
      phoneController.text = initial["phone"] ?? "";

      final r = initial["relationship"];

      if (r != null && relationships.contains(r)) {
        relationship = r;
      }
    }
  }

  final List<String> relationships = [
    "Father",
    "Mother",
    "Brother",
    "Sister",
    "Friend",
    "Spouse",
    "Guardian",
    "Other",
  ];

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  InputDecoration inputDecoration(String label, IconData icon) {
    // The look's own fields (the theme).
    return InputDecoration(labelText: label, prefixIcon: Icon(icon));
  }

  void saveContact() {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      debugPrint("AddContactScreen: validation failed");
      return;
    }

    final contact = {
      "name": nameController.text.trim(),
      "phone": phoneController.text.trim(),
      "relationship": relationship,
    };

    debugPrint("AddContactScreen: saving contact");
    debugPrint("Name: ${contact["name"]}");
    debugPrint("Relationship: ${contact["relationship"]}");

    Navigator.pop(context, contact);
  }

  void cancel() {
    FocusScope.of(context).unfocus();

    debugPrint("AddContactScreen: user cancelled");

    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const LookBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LookPageTitle(
                editing ? "Edit Emergency Contact" : "Add Emergency Contact",
                hint: "Someone you trust, to call or message in an emergency.",
                padding: EdgeInsets.zero,
              ),

              const SizedBox(height: 24),

              // ============================================================
              // NAME
              // ============================================================
              TextFormField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: inputDecoration("Full Name", Icons.person),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return "Please enter name";
                  }

                  if (value.trim().length < 2) {
                    return "Please enter a valid name";
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),

              // ============================================================
              // PHONE
              // ============================================================
              TextFormField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: inputDecoration("Phone Number", Icons.phone),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return "Please enter phone number";
                  }

                  final phone = value.trim();

                  if (phone.length < 10) {
                    return "Enter a valid phone number";
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),

              // ============================================================
              // RELATIONSHIP
              // ============================================================
              DropdownButtonFormField<String>(
                initialValue: relationship,
                decoration: inputDecoration("Relationship", Icons.people),
                items: relationships.map((item) {
                  return DropdownMenuItem<String>(
                    value: item,
                    child: Text(item),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value == null) {
                    return;
                  }

                  setState(() {
                    relationship = value;
                  });

                  debugPrint(
                    "AddContactScreen: relationship changed to $value",
                  );
                },
              ),

              const SizedBox(height: 30),

              // ============================================================
              // SAVE BUTTON
              // ============================================================
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text("Save Contact"),
                  onPressed: saveContact,
                ),
              ),

              const SizedBox(height: 12),

              // ============================================================
              // CANCEL BUTTON
              // ============================================================
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: cancel,
                  child: const Text("Cancel"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
