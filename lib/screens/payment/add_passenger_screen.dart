import 'package:flutter/material.dart';

import '../../models/passenger_model.dart';
import '../../services/passenger_service.dart';
import '../../theme/app_theme.dart';

class AddPassengerScreen extends StatefulWidget {
  /// The transport this passenger is travelling by. Decides which
  /// extra details the form asks for.
  final TransportMode mode;

  /// Non-null when editing an existing passenger.
  final Passenger? passenger;

  /// 1-based position, shown in the app bar ("Passenger 2 of 3").
  final int? passengerNumber;

  const AddPassengerScreen({
    super.key,
    required this.mode,
    this.passenger,
    this.passengerNumber,
  });

  @override
  State<AddPassengerScreen> createState() => _AddPassengerScreenState();
}

class _AddPassengerScreenState extends State<AddPassengerScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController firstNameController;
  late final TextEditingController lastNameController;
  late final TextEditingController phoneController;
  late final TextEditingController emailController;

  // Transport-specific controllers.
  late final TextEditingController idNumberController;

  late final TextEditingController irctcController;
  late final TextEditingController pickupAddressController;
  late final TextEditingController pickupLandmarkController;
  late final TextEditingController alternateContactController;

  bool savePassenger = true;

  /// Travellers already remembered on this device, offered as a
  /// one-tap fill above the form.
  List<Passenger> savedTravellers = const [];

  /// The saved entry these details came from, when there is one -
  /// either the passenger being edited or the one tapped in the strip.
  ///
  /// Kept so that changing the name or the phone (the storage key)
  /// updates that entry instead of leaving the old one behind under
  /// its old name.
  Passenger? savedSource;

  // Transport-specific selections.
  String? seatPreference;
  String? berthPreference;
  String? idType;
  String? gender;
  DateTime? dateOfBirth;

  @override
  void initState() {
    super.initState();

    final existing = widget.passenger;

    firstNameController = TextEditingController(
      text: existing?.firstName ?? "",
    );

    lastNameController = TextEditingController(text: existing?.lastName ?? "");

    phoneController = TextEditingController(text: existing?.phone ?? "");

    emailController = TextEditingController(text: existing?.email ?? "");

    idNumberController = TextEditingController(text: existing?.idNumber ?? "");

    irctcController = TextEditingController(text: existing?.irctcUserId ?? "");

    pickupAddressController = TextEditingController(
      text: existing?.pickupAddress ?? "",
    );

    pickupLandmarkController = TextEditingController(
      text: existing?.pickupLandmark ?? "",
    );

    alternateContactController = TextEditingController(
      text: existing?.alternateContact ?? "",
    );

    savePassenger = existing?.savePassenger ?? true;

    seatPreference = existing?.seatPreference ?? PassengerOptions.noPreference;

    berthPreference =
        existing?.berthPreference ?? PassengerOptions.noPreference;

    gender = existing?.gender;

    // Only reuse the stored ID type when it is valid for this mode -
    // a Voter ID carried over from a train booking is not accepted
    // on a flight.
    final storedIdType = existing?.idType;

    if (storedIdType != null && _idTypesForMode.contains(storedIdType)) {
      idType = storedIdType;
    }

    final storedDob = existing?.dateOfBirth;

    if (storedDob != null && storedDob.isNotEmpty) {
      dateOfBirth = DateTime.tryParse(storedDob);
    }

    savedSource = existing;

    _loadSavedTravellers();
  }

  Future<void> _loadSavedTravellers() async {
    await SavedPassengerStore.load();

    if (!mounted) return;

    setState(() {
      savedTravellers = SavedPassengerStore.all;

      // Someone already in the address book keeps their tick when
      // reopened, so saving again does not silently forget them.
      final existing = widget.passenger;

      if (existing != null) {
        savePassenger = SavedPassengerStore.contains(existing);
      }
    });
  }

  /// Fills the form from a remembered traveller.
  void _applySaved(Passenger saved) {
    setState(() {
      savedSource = saved;
      savePassenger = true;

      firstNameController.text = saved.firstName;
      lastNameController.text = saved.lastName;
      phoneController.text = saved.phone;
      emailController.text = saved.email;

      pickupAddressController.text = saved.pickupAddress ?? "";
      pickupLandmarkController.text = saved.pickupLandmark ?? "";
      alternateContactController.text = saved.alternateContact ?? "";

      seatPreference = saved.seatPreference ?? PassengerOptions.noPreference;

      berthPreference = saved.berthPreference ?? PassengerOptions.noPreference;

      gender = saved.gender;

      // Same rule initState applies: an ID type only carries over
      // when it is valid for the mode being booked now.
      final storedIdType = saved.idType;

      idType = storedIdType != null && _idTypesForMode.contains(storedIdType)
          ? storedIdType
          : null;

      final storedDob = saved.dateOfBirth;

      dateOfBirth = storedDob == null || storedDob.isEmpty
          ? null
          : DateTime.tryParse(storedDob);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Filled in ${saved.fullName}'s details."),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _forgetSaved(Passenger saved) async {
    await SavedPassengerStore.remove(saved);

    if (!mounted) return;

    setState(() {
      savedTravellers = SavedPassengerStore.all;

      if (savedSource != null &&
          SavedPassengerStore.keyOf(savedSource!) ==
              SavedPassengerStore.keyOf(saved)) {
        savedSource = null;
      }
    });

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Removed ${saved.fullName} from saved travellers."),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  void dispose() {
    firstNameController.dispose();
    lastNameController.dispose();
    phoneController.dispose();
    emailController.dispose();
    idNumberController.dispose();
    irctcController.dispose();
    pickupAddressController.dispose();
    pickupLandmarkController.dispose();
    alternateContactController.dispose();

    super.dispose();
  }

  // ============================================================
  // MODE HELPERS
  // ============================================================

  List<String> get _idTypesForMode {
    if (widget.mode == TransportMode.flight) {
      return PassengerOptions.flightIdTypes;
    }

    return PassengerOptions.trainIdTypes;
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return "$day/$month/${date.year}";
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      initialDate: dateOfBirth ?? DateTime(now.year - 25),
      firstDate: DateTime(1920),
      lastDate: now,
      helpText: "Select date of birth",
    );

    if (picked == null) return;

    setState(() {
      dateOfBirth = picked;
    });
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
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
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

  Future<void> savePassengerDetails() async {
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

    final mode = widget.mode;

    String? forMode(TransportMode m, String? value) {
      return mode == m ? value : null;
    }

    // Keep only what this mode actually collected. Fields belonging
    // to other modes are dropped rather than carried over as stale
    // data - except the back-filled boarding points, which are
    // preserved via copyWith below.
    final passenger = Passenger(
      firstName: firstNameController.text.trim(),
      lastName: lastNameController.text.trim(),
      phone: phoneController.text.trim(),
      email: emailController.text.trim(),
      savePassenger: savePassenger,
      mode: mode,
      seatPreference: forMode(TransportMode.bus, seatPreference),
      berthPreference: forMode(TransportMode.train, berthPreference),
      irctcUserId: mode == TransportMode.train
          ? irctcController.text.trim()
          : null,
      idType: (mode == TransportMode.train || mode == TransportMode.flight)
          ? idType
          : null,
      idNumber: (mode == TransportMode.train || mode == TransportMode.flight)
          ? idNumberController.text.trim().toUpperCase()
          : null,
      dateOfBirth: mode == TransportMode.flight && dateOfBirth != null
          ? dateOfBirth!.toIso8601String().split('T').first
          : null,
      gender: forMode(TransportMode.flight, gender),
      pickupAddress: forMode(
        TransportMode.cab,
        pickupAddressController.text.trim(),
      ),
      pickupLandmark: forMode(
        TransportMode.cab,
        pickupLandmarkController.text.trim(),
      ),
      alternateContact: forMode(
        TransportMode.cab,
        alternateContactController.text.trim(),
      ),
      // Carry across the booking's boarding/dropping point so an
      // edit does not wipe what createTrip back-filled.
      boardingPointName: widget.passenger?.boardingPointName,
      boardingPointTime: widget.passenger?.boardingPointTime,
      droppingPointName: widget.passenger?.droppingPointName,
      droppingPointTime: widget.passenger?.droppingPointTime,
    );

    // The checkbox finally does what it says. Ticked, the traveller is
    // remembered for the next booking; unticked, anyone previously
    // remembered under these details is forgotten - otherwise there
    // would be no way to take someone back out from here.
    final previous = savedSource;

    if (savePassenger) {
      if (previous != null &&
          SavedPassengerStore.keyOf(previous) !=
              SavedPassengerStore.keyOf(passenger)) {
        await SavedPassengerStore.replace(previous, passenger);
      } else {
        await SavedPassengerStore.save(passenger);
      }
    } else {
      await SavedPassengerStore.remove(passenger);

      if (previous != null) {
        await SavedPassengerStore.remove(previous);
      }
    }

    if (!mounted) return;

    Navigator.pop(context, passenger);
  }

  // ============================================================
  // SAVED TRAVELLERS
  // ============================================================

  /// One-tap fill from the travellers already remembered on this
  /// device. Absent entirely until there is at least one, so a first
  /// booking looks exactly as it does today.
  Widget _savedTravellersSection() {
    if (savedTravellers.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 25),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.bookmark_added_outlined,
                  size: 18,
                  color: AppTheme.primary,
                ),

                const SizedBox(width: 8),

                const Expanded(
                  child: Text(
                    "Saved travellers",
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 4),

            Text(
              "Tap a name to fill this form. The ✕ forgets them.",
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: savedTravellers.map(_savedChip).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _savedChip(Passenger saved) {
    final selected =
        savedSource != null &&
        SavedPassengerStore.keyOf(savedSource!) ==
            SavedPassengerStore.keyOf(saved);

    final initial = saved.fullName.trim().isEmpty
        ? "?"
        : saved.fullName.trim()[0].toUpperCase();

    return InputChip(
      selected: selected,
      showCheckmark: false,
      onPressed: () => _applySaved(saved),
      onDeleted: () => _confirmForget(saved),
      deleteIcon: const Icon(Icons.close, size: 16),
      deleteButtonTooltipMessage: "Forget this traveller",
      backgroundColor: Colors.grey.shade100,
      selectedColor: AppTheme.primary.withValues(alpha: 0.10),
      side: BorderSide(
        color: selected ? AppTheme.primaryTint : Colors.grey.shade300,
      ),
      avatar: CircleAvatar(
        backgroundColor: AppTheme.primary.withValues(alpha: 0.14),
        child: Text(
          initial,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
      ),
      label: Text(
        saved.fullName,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }

  Future<void> _confirmForget(Passenger saved) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Forget this traveller?"),
          content: Text(
            "${saved.fullName} will no longer be offered when adding a "
            "passenger. Trips already booked are not affected.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text("Cancel"),
            ),

            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text("Forget"),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    await _forgetSaved(saved);
  }

  // ============================================================
  // SHARED PIECES
  // ============================================================

  Widget _heading(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),

        const SizedBox(height: 6),

        Text(
          subtitle,
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
        ),

        const SizedBox(height: 15),
      ],
    );
  }

  /// A chip row that participates in Form validation.
  ///
  /// ChoiceChip is not a FormField, so without this wrapper
  /// form.validate() would ignore it and the Save button would
  /// silently do nothing.
  Widget _chipField({
    required String label,
    required List<String> options,
    required String? value,
    required ValueChanged<String> onSelected,
    String? Function(String?)? validator,
  }) {
    return FormField<String>(
      initialValue: value,
      validator: validator,
      builder: (state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),

            const SizedBox(height: 8),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: options.map((option) {
                return ChoiceChip(
                  label: Text(option, style: const TextStyle(fontSize: 12)),
                  selected: value == option,
                  onSelected: (_) {
                    onSelected(option);
                    state.didChange(option);
                  },
                );
              }).toList(),
            ),

            if (state.hasError) ...[
              const SizedBox(height: 6),
              Text(
                state.errorText ?? "",
                style: TextStyle(fontSize: 12, color: Colors.red.shade700),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _infoTile(String message) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 20, color: Colors.grey.shade600),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _idFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: idType,
          isExpanded: true,
          decoration: inputDecoration(
            label: "ID Type",
            icon: Icons.badge_outlined,
          ),
          items: _idTypesForMode.map((type) {
            return DropdownMenuItem<String>(value: type, child: Text(type));
          }).toList(),
          onChanged: (value) {
            setState(() {
              idType = value;
            });
          },
          validator: (value) {
            if (value == null || value.isEmpty) {
              return "Select an ID type";
            }

            return null;
          },
        ),

        const SizedBox(height: 15),

        TextFormField(
          controller: idNumberController,
          textCapitalization: TextCapitalization.characters,
          decoration: inputDecoration(
            label: "ID Number",
            hint: idType == "Aadhaar" ? "12 digits" : "As printed on your ID",
            icon: Icons.confirmation_number_outlined,
          ),
          validator: (value) => PassengerOptions.validateId(idType, value),
        ),
      ],
    );
  }

  // ============================================================
  // TRANSPORT-SPECIFIC SECTION
  // ============================================================

  Widget _modeSection() {
    switch (widget.mode) {
      // --------------------------------------------------------
      // BUS
      // --------------------------------------------------------
      case TransportMode.bus:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(
              "Bus Preferences",
              "We will try to match this when seats are assigned.",
            ),

            _chipField(
              label: "Seat preference",
              options: PassengerOptions.seatPreferences,
              value: seatPreference,
              onSelected: (value) {
                setState(() {
                  seatPreference = value;
                });
              },
            ),

            const SizedBox(height: 15),

            _infoTile(
              "Boarding and dropping points are chosen once for the "
              "whole booking in the next step, so you do not need to "
              "enter them for each passenger.",
            ),
          ],
        );

      // --------------------------------------------------------
      // TRAIN
      // --------------------------------------------------------
      case TransportMode.train:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(
              "Train Details",
              "Indian Railways requires a valid ID for every passenger.",
            ),

            _chipField(
              label: "Berth preference",
              options: PassengerOptions.berthPreferences,
              value: berthPreference,
              onSelected: (value) {
                setState(() {
                  berthPreference = value;
                });
              },
            ),

            const SizedBox(height: 18),

            TextFormField(
              controller: irctcController,
              autocorrect: false,
              textCapitalization: TextCapitalization.none,
              decoration: const InputDecoration(
                labelText: "IRCTC user ID",
                hintText: "The username you log in to IRCTC with",
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: PassengerOptions.validateIrctcId,
            ),

            const SizedBox(height: 8),

            // Said plainly, because the field is collected before it can
            // be used - booking through IRCTC needs an authorised
            // partner agreement, not just the ID.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 15,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    "Train tickets are issued against an IRCTC account. "
                    "Batasari saves this for your booking and never uses "
                    "it to log in for you.",
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.45,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            _idFields(),
          ],
        );

      // --------------------------------------------------------
      // FLIGHT
      // --------------------------------------------------------
      case TransportMode.flight:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(
              "Flight Details",
              "These must match the passenger's government ID exactly.",
            ),

            // DATE OF BIRTH
            FormField<DateTime>(
              initialValue: dateOfBirth,
              validator: (_) {
                if (dateOfBirth == null) {
                  return "Date of birth is required";
                }

                if (!dateOfBirth!.isBefore(DateTime.now())) {
                  return "Date of birth must be in the past";
                }

                return null;
              },
              builder: (state) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () async {
                        await _pickDateOfBirth();
                        state.didChange(dateOfBirth);
                      },
                      child: InputDecorator(
                        decoration: inputDecoration(
                          label: "Date of Birth",
                          icon: Icons.cake_outlined,
                        ),
                        child: Text(
                          dateOfBirth == null
                              ? "Select date"
                              : _formatDate(dateOfBirth!),
                          style: TextStyle(
                            fontSize: 15,
                            color: dateOfBirth == null
                                ? Colors.grey.shade600
                                : Colors.black,
                          ),
                        ),
                      ),
                    ),

                    if (state.hasError) ...[
                      const SizedBox(height: 6),
                      Text(
                        state.errorText ?? "",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),

            const SizedBox(height: 18),

            _chipField(
              label: "Gender",
              options: PassengerOptions.genders,
              value: gender,
              onSelected: (value) {
                setState(() {
                  gender = value;
                });
              },
              validator: (_) => gender == null ? "Select a gender" : null,
            ),

            const SizedBox(height: 18),

            _idFields(),
          ],
        );

      // --------------------------------------------------------
      // CAB
      // --------------------------------------------------------
      case TransportMode.cab:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading(
              "Pickup Details",
              "The driver will use this to reach the passenger.",
            ),

            TextFormField(
              controller: pickupAddressController,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: inputDecoration(
                label: "Pickup Address",
                hint: "House / street / area",
                icon: Icons.location_on_outlined,
              ),
              validator: (value) {
                final address = value?.trim() ?? "";

                if (address.isEmpty) {
                  return "Pickup address is required";
                }

                if (address.length < 10) {
                  return "Enter a more complete address";
                }

                return null;
              },
            ),

            const SizedBox(height: 15),

            TextFormField(
              controller: pickupLandmarkController,
              textCapitalization: TextCapitalization.sentences,
              decoration: inputDecoration(
                label: "Landmark (optional)",
                hint: "Example: Near Metro Station",
                icon: Icons.place_outlined,
              ),
            ),

            const SizedBox(height: 15),

            TextFormField(
              controller: alternateContactController,
              keyboardType: TextInputType.phone,
              decoration: inputDecoration(
                label: "Alternate Contact (optional)",
                hint: "Another number the driver can call",
                icon: Icons.phone_in_talk_outlined,
              ),
              validator: (value) {
                final alternate = value?.trim() ?? "";

                if (alternate.isEmpty) return null;

                if (!RegExp(r'^[0-9]{10}$').hasMatch(alternate)) {
                  return "Enter a valid 10-digit number";
                }

                if (alternate == phoneController.text.trim()) {
                  return "Use a number different from the main contact";
                }

                return null;
              },
            ),
          ],
        );

      // --------------------------------------------------------
      // NO TRANSPORT SELECTED
      // --------------------------------------------------------
      case TransportMode.none:
        return const SizedBox.shrink();
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final bool isEditing = widget.passenger != null;

    final bool hasModeSection = widget.mode != TransportMode.none;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isEditing ? "Edit Passenger" : "Add Passenger",
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),

            if (widget.passengerNumber != null)
              Text(
                "Passenger ${widget.passengerNumber}",
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade600,
                ),
              ),
          ],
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
                          color: AppTheme.primary.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_outline,
                          size: 38,
                          color: AppTheme.primary,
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
                        hasModeSection
                            ? "Collecting the details required for your "
                                  "${widget.mode.label} booking."
                            : "These details can be reused for supported "
                                  "transport and booking services.",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: Colors.grey.shade600,
                        ),
                      ),

                      if (hasModeSection) ...[
                        const SizedBox(height: 12),

                        Chip(
                          avatar: Icon(widget.mode.icon, size: 18),
                          label: Text(
                            widget.mode.label,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                _savedTravellersSection(),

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

                    if (value.trim().isEmpty) {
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

                // ========================================================
                // TRANSPORT-SPECIFIC DETAILS
                // ========================================================
                if (hasModeSection) ...[
                  const SizedBox(height: 25),

                  _modeSection(),
                ],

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
                      "Fill this form with one tap next time. Saved on "
                      "this device only.",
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
                    color: AppTheme.primary.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: AppTheme.primary,
                        size: 20,
                      ),

                      const SizedBox(width: 10),

                      Expanded(
                        child: Text(
                          "Batasari will not ask for the same "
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
                      backgroundColor: AppTheme.primary,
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
