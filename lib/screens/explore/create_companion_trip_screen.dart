import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/companion_trip_service.dart';
import '../premium/premium_upsell_dialog.dart';
import '../../theme/app_theme.dart';

/// Posting a "join me" trip, or editing one you already posted.
///
/// One form for both: the fields, validation and the premium spot cap
/// are identical, and keeping a second near-copy in sync by hand is how
/// the two quietly drift apart. Pass [existing] to edit that trip;
/// leave it null to create a new one.
class CreateCompanionTripScreen extends StatefulWidget {
  final String category;

  /// The trip being edited, or null when posting a new one.
  final CompanionTrip? existing;

  /// Pre-fills the destination for a new trip - set when posting from a
  /// destination's own page, so "Post a trip to Tirupati" does not ask
  /// where you're going.
  final String? initialDestination;

  const CreateCompanionTripScreen({
    super.key,
    required this.category,
    this.existing,
    this.initialDestination,
  });

  @override
  State<CreateCompanionTripScreen> createState() =>
      _CreateCompanionTripScreenState();
}

class _CreateCompanionTripScreenState
    extends State<CreateCompanionTripScreen> {
  final _formKey = GlobalKey<FormState>();

  final cityController = TextEditingController();
  final destinationController = TextEditingController();
  final notesController = TextEditingController();
  final transportCostController = TextEditingController(text: "0");
  final hotelCostController = TextEditingController(text: "0");

  bool get isHiddenGems => widget.category == "Hidden Gems";

  bool get isEditing => widget.existing != null;

  DateTime? tripDate;
  DateTime? returnDate;

  /// Free trips top out at 15 companions - same cap and same pattern
  /// as create_group_screen.dart's Maximum Members dropdown.
  static const int freeSpotCap = 15;

  String spotsTotal = "5";

  /// Who this trip is open to: "anyone", "women_only" or "men_only".
  ///
  /// The poster's own boundary for their own trip. Nothing enforces it
  /// automatically - every request still comes to them to accept or
  /// decline - so it is a statement of who the trip is for rather than
  /// a claim about who anybody is.
  String whoCanJoin = "anyone";
  bool isPremium = false;

  bool isSaving = false;
  String? error;

  @override
  void initState() {
    super.initState();

    final existing = widget.existing;

    if (existing == null && widget.initialDestination != null) {
      destinationController.text = widget.initialDestination!;
    }

    if (existing != null) {
      cityController.text = existing.city;
      destinationController.text = existing.destination ?? "";
      notesController.text = existing.notes ?? "";
      transportCostController.text = existing.transportCost
          .toStringAsFixed(0);
      hotelCostController.text = existing.hotelCost.toStringAsFixed(0);
      spotsTotal = existing.spotsTotal.toString();
      whoCanJoin = existing.whoCanJoin;
      tripDate = existing.tripDate;
      returnDate = existing.returnDate;
    } else if (isHiddenGems) {
      // Hidden Gems is always today - there is no date to pick.
      tripDate = DateTime.now();
    }

    _loadPremium();
  }

  Future<void> _loadPremium() async {
    final premium = await AuthService.isPremium();

    if (!mounted) return;

    setState(() => isPremium = premium);
  }

  @override
  void dispose() {
    cityController.dispose();
    destinationController.dispose();
    notesController.dispose();
    transportCostController.dispose();
    hotelCostController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isReturn}) async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: (isReturn ? returnDate : tripDate) ?? DateTime.now(),
    );

    if (picked == null) return;

    setState(() {
      if (isReturn) {
        returnDate = picked;
      } else {
        tripDate = picked;

        // Clear a return date that no longer makes sense after moving
        // the departure date later than it.
        if (returnDate != null && returnDate!.isBefore(picked)) {
          returnDate = null;
        }
      }
    });
  }

  String _formatDate(DateTime? date) {
    if (date == null) return "Select date";

    return "${date.day}/${date.month}/${date.year}";
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (tripDate == null) {
      setState(() => error = "Please select a trip date.");
      return;
    }

    if (!isHiddenGems &&
        returnDate != null &&
        returnDate!.isBefore(tripDate!)) {
      setState(() => error = "Return date cannot be before the trip date.");
      return;
    }

    final wantedSpots = int.tryParse(spotsTotal) ?? 5;

    // Cannot shrink a trip below the people already on it - they were
    // accepted, and silently dropping someone is not something an edit
    // should be able to do.
    final existing = widget.existing;

    if (existing != null && wantedSpots < existing.spotsFilled) {
      setState(
        () => error =
            "${existing.spotsFilled} "
            "${existing.spotsFilled == 1 ? "person has" : "people have"} "
            "already joined. You cannot reduce the trip below that.",
      );
      return;
    }

    setState(() {
      isSaving = true;
      error = null;
    });

    // Hidden Gems has no separate destination - the activity
    // description lives in notes instead, so destination's meaning
    // ("multi-day trip destination") stays consistent for the other
    // three categories.
    final String? destinationValue = isHiddenGems
        ? null
        : destinationController.text.trim();

    final bool ok;

    if (existing != null) {
      ok = await CompanionTripService.update(
        tripId: existing.id,
        city: cityController.text.trim(),
        destination: destinationValue,
        tripDate: tripDate!,
        returnDate: isHiddenGems ? null : returnDate,
        notes: notesController.text.trim(),
        transportCost:
            double.tryParse(transportCostController.text.trim()) ?? 0,
        hotelCost: double.tryParse(hotelCostController.text.trim()) ?? 0,
        spotsTotal: wantedSpots,
        whoCanJoin: whoCanJoin,
      );
    } else {
      final id = await CompanionTripService.create(
        category: widget.category,
        city: cityController.text.trim(),
        destination: destinationValue,
        tripDate: tripDate!,
        returnDate: isHiddenGems ? null : returnDate,
        notes: notesController.text.trim(),
        transportCost:
            double.tryParse(transportCostController.text.trim()) ?? 0,
        hotelCost: double.tryParse(hotelCostController.text.trim()) ?? 0,
        spotsTotal: wantedSpots,
        whoCanJoin: whoCanJoin,
      );

      ok = id != null;
    }

    if (!mounted) return;

    setState(() => isSaving = false);

    if (!ok) {
      setState(
        () => error = isEditing
            ? "Could not save your changes. Please try again."
            : "Could not post your trip. Please try again.",
      );
      return;
    }

    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: Text(
          isEditing
              ? "Edit trip"
              : isHiddenGems
              ? "Plan a Hidden Gems outing"
              : "Find companions",
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.category,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                isHiddenGems
                    ? "Other travellers in your city today can find and "
                          "join this."
                    : "Other travellers looking at ${widget.category} will "
                          "see this and can request to join.",
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
              ),

              const SizedBox(height: 20),

              TextFormField(
                controller: cityController,
                decoration: InputDecoration(
                  labelText: isHiddenGems ? "Which city?" : "Starting city",
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? "Required" : null,
              ),

              const SizedBox(height: 16),

              if (!isHiddenGems) ...[
                TextFormField(
                  controller: destinationController,
                  decoration: const InputDecoration(
                    labelText: "Destination",
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? "Required" : null,
                ),
                const SizedBox(height: 16),
              ],

              TextFormField(
                controller: notesController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: isHiddenGems
                      ? "What are you doing? (e.g. brunch, trek, market)"
                      : "Notes (optional)",
                  border: const OutlineInputBorder(),
                ),
                validator: isHiddenGems
                    ? (v) =>
                          (v == null || v.trim().isEmpty) ? "Required" : null
                    : null,
              ),

              const SizedBox(height: 20),

              if (!isHiddenGems) ...[
                GestureDetector(
                  onTap: () => _pickDate(isReturn: false),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: "Trip date",
                      border: OutlineInputBorder(),
                    ),
                    child: Text(_formatDate(tripDate)),
                  ),
                ),

                const SizedBox(height: 16),

                GestureDetector(
                  onTap: () => _pickDate(isReturn: true),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: "Return date (optional)",
                      border: OutlineInputBorder(),
                    ),
                    child: Text(_formatDate(returnDate)),
                  ),
                ),

                const SizedBox(height: 20),
              ],

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: transportCostController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: "Transport cost (₹)",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: TextFormField(
                      controller: hotelCostController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: "Hotel cost (₹)",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 4),

              Text(
                "Shown to travellers as a per-person estimate once "
                "companions join. Nobody pays through the app for this - "
                "everyone still books and pays their own way.",
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),

              const SizedBox(height: 20),

              // ----------------------------------------------------
              // SPOTS - same premium-cap pattern as group size
              // ----------------------------------------------------
              DropdownButtonFormField<String>(
                initialValue: spotsTotal,
                decoration: InputDecoration(
                  labelText: "How many can join?",
                  border: const OutlineInputBorder(),
                  helperText: isPremium
                      ? null
                      : "Free trips top out at $freeSpotCap companions. "
                            "Premium unlocks more.",
                ),
                items: [
                  for (final n in [3, 5, 10, freeSpotCap])
                    DropdownMenuItem(value: "$n", child: Text("$n")),
                  for (final n in [20, 50])
                    DropdownMenuItem(
                      value: "$n",
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text("$n"),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.workspace_premium,
                            size: 15,
                            color: Colors.amber.shade700,
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (value) async {
                  if (value == null) return;

                  final wantsMore = (int.tryParse(value) ?? 0) > freeSpotCap;

                  if (wantsMore && !isPremium) {
                    await PremiumUpsellDialog.show(context);

                    if (!mounted) return;

                    final premiumNow = await AuthService.isPremium();

                    if (!mounted) return;

                    if (!premiumNow) return;

                    setState(() => isPremium = true);
                  }

                  setState(() => spotsTotal = value);
                },
              ),

              const SizedBox(height: 18),

              // Who the trip is for.
              //
              // Worded as the poster's own choice, and paired with a
              // line saying they still approve each request - because
              // they do, and because a control that looks automatic
              // would imply a check nobody is performing.
              Text(
                "Who can join",
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade700,
                ),
              ),

              const SizedBox(height: 8),

              Wrap(
                spacing: 8,
                children: const [
                  (value: "anyone", label: "Anyone"),
                  (value: "women_only", label: "Women only"),
                  (value: "men_only", label: "Men only"),
                ]
                    .map(
                      (option) => ChoiceChip(
                        label: Text(
                          option.label,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        selected: whoCanJoin == option.value,
                        onSelected: (_) =>
                            setState(() => whoCanJoin = option.value),
                        backgroundColor: Colors.white,
                        showCheckmark: false,
                      ),
                    )
                    .toList(),
              ),

              const SizedBox(height: 6),

              Text(
                "You decide on every request either way - this just "
                "tells people who the trip is for.",
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: Colors.grey.shade600,
                ),
              ),

              const SizedBox(height: 24),

              if (error != null) ...[
                Text(
                  error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
                const SizedBox(height: 12),
              ],

              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: isSaving ? null : _submit,
                  child: isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(isEditing ? "Save changes" : "Post trip"),
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
