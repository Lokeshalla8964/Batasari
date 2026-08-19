import 'package:flutter/material.dart';

class AddPassengerScreen extends StatefulWidget {
  final Map<String, dynamic>? passenger;

  const AddPassengerScreen({super.key, this.passenger});

  @override
  State<AddPassengerScreen> createState() => _AddPassengerScreenState();
}

class _AddPassengerScreenState extends State<AddPassengerScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController firstNameController;
  late final TextEditingController lastNameController;
  late final TextEditingController phoneController;
  late final TextEditingController emailController;

  bool savePassenger = true;

  @override
  void initState() {
    super.initState();

    firstNameController = TextEditingController(
      text: widget.passenger?["firstName"]?.toString() ?? "",
    );

    lastNameController = TextEditingController(
      text: widget.passenger?["lastName"]?.toString() ?? "",
    );

    phoneController = TextEditingController(
      text: widget.passenger?["phone"]?.toString() ?? "",
    );

    emailController = TextEditingController(
      text: widget.passenger?["email"]?.toString() ?? "",
    );

    savePassenger = widget.passenger?["savePassenger"] ?? true;
  }

  @override
  void dispose() {
    firstNameController.dispose();
    lastNameController.dispose();
    phoneController.dispose();
    emailController.dispose();

    super.dispose();
  }

  // ============================================================
  // INPUT DECORATION
  // ============================================================

  InputDecoration inputDecoration({
    required String label,
    required IconData icon,
    String? hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.blue, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red, width: 1.5),
      ),
    );
  }

  // ============================================================
  // SAVE PASSENGER
  // ============================================================

  void savePassengerDetails() {
    final form = _formKey.currentState;

    if (form == null || !form.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please correct the highlighted fields."),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    final passenger = <String, dynamic>{
      "firstName": firstNameController.text.trim(),
      "lastName": lastNameController.text.trim(),
      "phone": phoneController.text.trim(),
      "email": emailController.text.trim(),
      "savePassenger": savePassenger,
    };

    Navigator.pop(context, passenger);
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final bool isEditing = widget.passenger != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          isEditing ? "Edit Passenger" : "Add Passenger",
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),

      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 35),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ========================================================
                // HEADER
                // ========================================================
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_outline,
                          size: 38,
                          color: Colors.blue,
                        ),
                      ),

                      const SizedBox(height: 14),

                      Text(
                        isEditing
                            ? "Update passenger details"
                            : "Add passenger details",
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 6),

                      Text(
                        "These details can be reused for supported "
                        "transport and booking services.",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 25),

                // ========================================================
                // PERSONAL DETAILS
                // ========================================================
                const Text(
                  "Personal Details",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),

                const SizedBox(height: 6),

                Text(
                  "Enter the passenger's name exactly as required for booking.",
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                ),

                const SizedBox(height: 15),

                // FIRST NAME
                TextFormField(
                  controller: firstNameController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: inputDecoration(
                    label: "First Name",
                    hint: "Example: Lokesh",
                    icon: Icons.person_outline,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return "First name is required";
                    }

                    if (value.trim().length < 2) {
                      return "Enter a valid first name";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 15),

                // LAST NAME
                TextFormField(
                  controller: lastNameController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: inputDecoration(
                    label: "Last Name",
                    hint: "Example: Alla",
                    icon: Icons.person_outline,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return "Last name is required";
                    }

                    if (value.trim().length < 1) {
                      return "Enter a valid last name";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 25),

                // ========================================================
                // CONTACT DETAILS
                // ========================================================
                const Text(
                  "Contact Details",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),

                const SizedBox(height: 6),

                Text(
                  "Used for booking communication when required.",
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                ),

                const SizedBox(height: 15),

                // PHONE
                TextFormField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: inputDecoration(
                    label: "Phone Number",
                    hint: "Example: 9876543210",
                    icon: Icons.phone_outlined,
                  ),
                  validator: (value) {
                    final phone = value?.trim() ?? "";

                    if (phone.isEmpty) {
                      return "Phone number is required";
                    }

                    if (!RegExp(r'^[0-9]{10}$').hasMatch(phone)) {
                      return "Enter a valid 10-digit phone number";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 15),

                // EMAIL
                TextFormField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  decoration: inputDecoration(
                    label: "Email Address",
                    hint: "Example: name@email.com",
                    icon: Icons.email_outlined,
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? "";

                    if (email.isEmpty) {
                      return "Email address is required";
                    }

                    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

                    if (!emailRegex.hasMatch(email)) {
                      return "Enter a valid email address";
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // ========================================================
                // SAVE FOR FUTURE
                // ========================================================
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: CheckboxListTile(
                    value: savePassenger,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      "Save this passenger for future trips",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      "You can reuse these details when supported.",
                      style: TextStyle(fontSize: 11.5),
                    ),
                    onChanged: (value) {
                      setState(() {
                        savePassenger = value ?? false;
                      });
                    },
                  ),
                ),

                const SizedBox(height: 25),

                // ========================================================
                // INFORMATION
                // ========================================================
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.blue.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: Colors.blue,
                        size: 20,
                      ),

                      const SizedBox(width: 10),

                      Expanded(
                        child: Text(
                          "TripConnect will not ask for the same "
                          "information repeatedly. Additional details "
                          "will only be requested when a selected "
                          "booking provider requires them.",
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                // ========================================================
                // SAVE BUTTON
                // ========================================================
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    onPressed: savePassengerDetails,
                    icon: Icon(
                      isEditing ? Icons.check : Icons.person_add_alt_1,
                    ),
                    label: Text(
                      isEditing ? "Update Passenger" : "Save Passenger",
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // ========================================================
                // CANCEL BUTTON
                // ========================================================
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.close),
                    label: const Text(
                      "Cancel",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
