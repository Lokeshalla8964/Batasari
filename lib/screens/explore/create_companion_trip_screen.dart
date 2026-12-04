import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../models/companion_trip_model.dart';
import '../../models/trip_estimate.dart';
import '../../services/auth_service.dart';
import '../../services/companion_trip_service.dart';
import '../premium/premium_upsell_dialog.dart';
import 'companion_trip_detail_screen.dart';
import '../../widgets/meet_place_field.dart';
import '../../widgets/place_search_field.dart';
import '../../widgets/sign_in_required.dart';
import '../../widgets/count_picker.dart';
import '../../services/verified_gate.dart';
import '../../widgets/trip_safety.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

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

  /// Filled in from Plan a trip, so posting the plan doesn't mean
  /// typing it all again. Costs are for the whole group; [initialSpots]
  /// is how many others can join.
  final String? initialFromCity;
  final DateTimeRange? initialDates;
  final String? initialNotes;
  final int? initialTransportCost;
  final int? initialHotelCost;
  final int? initialSpots;

  /// From Plan a trip: each person's own costs, a room for the stay and
  /// a car's fuel and tolls, so the trip works each person's figure out
  /// from how many have joined (see [CompanionTrip.costEach]). Given,
  /// they take the place of the two totals.
  final int? initialCostEach;
  final int? initialRoomCost;
  final int? initialCarCost;

  /// A day plan started from a place (Near you > Fun): what you'll do
  /// there, one of [CompanionTrip.activities].
  final String? initialActivity;

  const CreateCompanionTripScreen({
    super.key,
    required this.category,
    this.existing,
    this.initialDestination,
    this.initialFromCity,
    this.initialDates,
    this.initialNotes,
    this.initialTransportCost,
    this.initialHotelCost,
    this.initialSpots,
    this.initialCostEach,
    this.initialRoomCost,
    this.initialCarCost,
    this.initialActivity,
  });

  @override
  State<CreateCompanionTripScreen> createState() =>
      _CreateCompanionTripScreenState();
}

class _CreateCompanionTripScreenState extends State<CreateCompanionTripScreen> {
  final _formKey = GlobalKey<FormState>();

  final cityController = TextEditingController();
  final destinationController = TextEditingController();
  final notesController = TextEditingController();
  final transportCostController = TextEditingController(text: "0");
  final hotelCostController = TextEditingController(text: "0");

  /// A plan's costs (see [CreateCompanionTripScreen.initialCostEach]),
  /// shown instead of the two totals when the trip has them.
  final costEachController = TextEditingController(text: "0");
  final roomCostController = TextEditingController(text: "0");
  final carCostController = TextEditingController(text: "0");
  bool planCosts = false;

  /// The plan shares a car: its box shows.
  bool planCar = false;

  bool get isHiddenGems => widget.category == "Hidden Gems";

  /// A day out in the city - roam, shop, a movie - rather than a trip.
  bool get isCityPlan => widget.category == CompanionTrip.cityPlansCategory;

  /// For a day plan: what they're doing, and when to meet.
  String? activity;
  TimeOfDay? startTime;

  bool get isEditing => widget.existing != null;

  DateTime? tripDate;
  DateTime? returnDate;

  /// Free trips top out at 15 companions - same cap and same pattern
  /// as create_group_screen.dart's Maximum members picker.
  static const int freeSpotCap = 15;

  /// With you, a Premium trip's squad is at most 100 people.
  static const int premiumSpotCap = 99;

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

    if (existing == null) {
      if (widget.initialFromCity != null) {
        cityController.text = widget.initialFromCity!;
      }
      if (widget.initialNotes != null) {
        notesController.text = widget.initialNotes!;
      }
      // A day plan started from a place (Near you > Fun): its activity.
      if (widget.initialActivity != null &&
          CompanionTrip.activities.contains(widget.initialActivity)) {
        activity = widget.initialActivity;
      }
      if (widget.initialTransportCost != null) {
        transportCostController.text = "${widget.initialTransportCost}";
      }
      if (widget.initialHotelCost != null) {
        hotelCostController.text = "${widget.initialHotelCost}";
      }
      if (widget.initialSpots != null) {
        spotsTotal = "${widget.initialSpots!.clamp(1, freeSpotCap)}";
      }
      if (widget.initialCostEach != null ||
          widget.initialRoomCost != null ||
          widget.initialCarCost != null) {
        planCosts = true;
        costEachController.text = "${widget.initialCostEach ?? 0}";
        roomCostController.text = "${widget.initialRoomCost ?? 0}";
        carCostController.text = "${widget.initialCarCost ?? 0}";
        planCar = (widget.initialCarCost ?? 0) > 0;
      }
      if (widget.initialDates != null) {
        tripDate = widget.initialDates!.start;
        returnDate = widget.initialDates!.end;
      }
    }

    if (existing != null) {
      cityController.text = existing.city;
      destinationController.text = existing.destination ?? "";
      notesController.text = existing.notes ?? "";
      transportCostController.text = existing.transportCost.toStringAsFixed(0);
      hotelCostController.text = existing.hotelCost.toStringAsFixed(0);
      if (existing.hasPlanCosts) {
        planCosts = true;
        costEachController.text = existing.costEach.toStringAsFixed(0);
        roomCostController.text = existing.roomCost.toStringAsFixed(0);
        carCostController.text = existing.carCost.toStringAsFixed(0);
        planCar = existing.carCost > 0;
      }
      spotsTotal = existing.spotsTotal.toString();
      whoCanJoin = existing.whoCanJoin;
      tripDate = existing.tripDate;
      returnDate = existing.returnDate;
      activity = existing.activity;
      startTime = _parseTime(existing.startTime);
    } else if (isCityPlan) {
      // A day plan is usually today or this weekend; today is the
      // sensible start.
      tripDate = DateTime.now();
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

  /// More than [freeSpotCap] needs Premium: offer it, and if they
  /// don't take it, stop at the free limit.
  Future<void> _setSpots(int n) async {
    if (n > freeSpotCap && !isPremium) {
      setState(() => spotsTotal = "$freeSpotCap");

      await PremiumUpsellDialog.show(context);
      if (!mounted) return;

      final premiumNow = await AuthService.isPremium();
      if (!mounted || !premiumNow) return;

      setState(() => isPremium = true);
    }

    setState(() => spotsTotal = "$n");
  }

  @override
  void dispose() {
    cityController.dispose();
    destinationController.dispose();
    notesController.dispose();
    transportCostController.dispose();
    hotelCostController.dispose();
    costEachController.dispose();
    roomCostController.dispose();
    carCostController.dispose();
    super.dispose();
  }

  /// A rupee box's amount: nothing typed is 0, and never below 0.
  static double _amount(TextEditingController c) =>
      (double.tryParse(c.text.trim()) ?? 0).clamp(0, 10000000).toDouble();

  /// The plan's costs as typed, split the way the trip page will.
  CostSplit get _planSplit => CostSplit(
    each: _amount(costEachController),
    room: _amount(roomCostController),
    car: _amount(carCostController),
  );

  /// A plan's costs: what each person pays for themselves, and the stay
  /// (and car) split between whoever goes - with what that comes to.
  List<Widget> _planCostFields() {
    final split = _planSplit;
    final full = (int.tryParse(spotsTotal) ?? 5) + 1;

    final String comesTo;
    if (split.isEmpty) {
      comesTo = "";
    } else if (split.isEven) {
      comesTo = "Each person pays ${formatRupees(split.each)}, however many "
          "join. ";
    } else {
      // Only what's shared: a plan by car with no stay has no room.
      final shared = [
        if (split.room > 0) "the stay is two to a room",
        if (split.car > 0) "the car four to a car",
      ].join(", ");

      // For the number who can go, as Plan a trip shows it; the trip
      // itself shows each figure as people join (his message, 4 Dec).
      comesTo =
          "${shared[0].toUpperCase()}${shared.substring(1)}: about "
          "${formatRupees(split.perPersonFor(full))} each when all $full "
          "go. Each person's share updates on the trip as people join. ";
    }

    Widget money(TextEditingController c, String label, {String? helper}) {
      return TextFormField(
        controller: c,
        keyboardType: TextInputType.number,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          // One line cut it off on a 393-wide phone.
          helperMaxLines: 3,
        ),
      );
    }

    return [
      money(
        costEachController,
        "Each person's own cost (₹)",
        helper: "Ticket, food, entry - each pays their own",
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(child: money(roomCostController, "Stay, per room (₹)")),
          if (planCar) ...[
            const SizedBox(width: 12),
            Expanded(child: money(carCostController, "Car, fuel and tolls (₹)")),
          ],
        ],
      ),
      const SizedBox(height: 8),
      Text(
        "${comesTo}Nobody pays through the app - everyone books their own "
        "way.",
        style: TextStyle(
          fontSize: 12.5,
          height: 1.4,
          color: context.look.soft,
        ),
      ),
    ];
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

  static TimeOfDay? _parseTime(String? value) {
    if (value == null) return null;

    final m = RegExp(
      r"^(\d{1,2}):(\d{2})\s*([AP]M)$",
      caseSensitive: false,
    ).firstMatch(value.trim());

    if (m == null) return null;

    var hour = int.parse(m.group(1)!) % 12;
    if (m.group(3)!.toUpperCase() == "PM") hour += 12;

    return TimeOfDay(hour: hour, minute: int.parse(m.group(2)!));
  }

  /// "4:30 PM" - the same in every language setting, so it reads the
  /// same to everyone who sees the plan.
  static String _formatTime(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final minute = t.minute.toString().padLeft(2, "0");
    return "$hour:$minute ${t.period == DayPeriod.am ? "AM" : "PM"}";
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: startTime ?? const TimeOfDay(hour: 11, minute: 0),
    );

    if (picked != null) setState(() => startTime = picked);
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

    if (isCityPlan && activity == null) {
      setState(() => error = "Pick what you're planning to do.");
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

    // Women: an emergency contact and Safe Mode before a new trip.
    if (existing == null && !await TripSafetyGate.ensureReady(context)) {
      return;
    }
    if (!mounted) return;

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
    String? createdId;

    if (existing != null) {
      ok = await CompanionTripService.update(
        tripId: existing.id,
        city: cityController.text.trim(),
        destination: destinationValue,
        tripDate: tripDate!,
        returnDate: (isHiddenGems || isCityPlan) ? null : returnDate,
        notes: notesController.text.trim(),
        transportCost: planCosts
            ? 0
            : double.tryParse(transportCostController.text.trim()) ?? 0,
        hotelCost: isCityPlan || planCosts
            ? 0
            : double.tryParse(hotelCostController.text.trim()) ?? 0,
        costEach: planCosts ? _amount(costEachController) : null,
        roomCost: planCosts ? _amount(roomCostController) : null,
        carCost: planCosts ? _amount(carCostController) : null,
        spotsTotal: wantedSpots,
        whoCanJoin: whoCanJoin,
        activity: isCityPlan ? activity : null,
        startTime: isCityPlan && startTime != null
            ? _formatTime(startTime!)
            : null,
      );
    } else {
      final id = await CompanionTripService.create(
        category: widget.category,
        city: cityController.text.trim(),
        destination: destinationValue,
        tripDate: tripDate!,
        returnDate: (isHiddenGems || isCityPlan) ? null : returnDate,
        notes: notesController.text.trim(),
        transportCost: isCityPlan || planCosts
            ? 0
            : double.tryParse(transportCostController.text.trim()) ?? 0,
        hotelCost: isCityPlan || planCosts
            ? 0
            : double.tryParse(hotelCostController.text.trim()) ?? 0,
        costEach: planCosts ? _amount(costEachController) : null,
        roomCost: planCosts ? _amount(roomCostController) : null,
        carCost: planCosts ? _amount(carCostController) : null,
        spotsTotal: wantedSpots,
        whoCanJoin: whoCanJoin,
        activity: isCityPlan ? activity : null,
        startTime: isCityPlan && startTime != null
            ? _formatTime(startTime!)
            : null,
      );

      ok = id != null;
      createdId = id;
    }

    if (!mounted) return;

    setState(() => isSaving = false);

    if (!ok) {
      if (!isEditing &&
          await VerifiedGate.handleConnectError(
            context,
            CompanionTripService.lastError,
          )) {
        return;
      }
      if (!mounted) return;

      final failure = CompanionTripService.lastError;
      final duplicate =
          failure is PostgrestException &&
          (failure.hint == "duplicate_trip" || failure.code == "23505");

      setState(
        () => error = duplicate
            ? "You've already posted this trip - it's on Home and in My trips."
            : isEditing
            ? "Could not save your changes. Please try again."
            : "Could not post your trip. Please try again.",
      );
      return;
    }

    // Say so, plainly: with nothing to show it had worked, testers
    // tapped Post again and again and posted one trip six times.
    if (createdId != null) {
      final view = await _showPosted();
      if (!mounted) return;

      if (view) {
        await Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => CompanionTripDetailScreen(tripId: createdId!),
          ),
          result: true,
        );
        return;
      }
    }

    if (mounted) Navigator.pop(context, true);
  }

  /// "Your trip is posted" - true when they want to see it.
  Future<bool> _showPosted() async {
    final place = destinationController.text.trim();
    final what = isCityPlan
        ? "Your day plan"
        : place.isEmpty
        ? "Your post"
        : "Your trip to $place";

    final view = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.check_circle, color: context.look.success, size: 48),
        title: Text(isCityPlan ? "Plan posted" : "Trip posted"),
        content: Text(
          "$what is live now. Travellers going the same way can ask to "
          "join - you'll get a notification. You'll find it in My trips on "
          "Home.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Done"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("View it"),
          ),
        ],
      ),
    );

    return view == true;
  }

  /// A part of the form: its name in the serif under a hairline (none
  /// over the first).
  Widget _part(String title, {bool first = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: LookSection(
        title: title,
        rule: !first,
        size: 22,
        padding: EdgeInsets.only(top: first ? 26 : 22),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Posting needs an account; say so before the form, not after it.
    if (!AuthService.isSignedIn) {
      return SignInRequired(
        title: isCityPlan ? "Plan a day out" : "Post a trip",
        reason: isCityPlan
            ? "Sign in to post your day plan"
            : "Sign in to post your trip",
      );
    }

    return Scaffold(
      backgroundColor: context.look.canvas,

      appBar: const LookBar(),

      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CapsLabel(
                isCityPlan ? "Day plan in your city" : widget.category,
                color: context.look.accent,
              ),

              const SizedBox(height: 6),

              Semantics(
                header: true,
                child: Text(
                  isEditing
                      ? (isCityPlan ? "Edit plan" : "Edit trip")
                      : isCityPlan
                      ? "Plan a day out"
                      : isHiddenGems
                      ? "Plan a Hidden Gems outing"
                      : widget.category == "Bike Rides"
                      ? "Post a ride"
                      : "Post a trip",
                  style: LookText.heading(
                    34,
                    color: context.look.ink,
                    height: 1.05,
                  ),
                ),
              ),

              const SizedBox(height: 6),

              Text(
                isCityPlan
                    ? "Roam the city, shop, catch a movie - people nearby "
                          "can find this and ask to join. Once you accept "
                          "them you're in a squad to chat and split what "
                          "you spend."
                    : isHiddenGems
                    ? "Other travellers in your city today can find and "
                          "join this."
                    : "Other travellers looking at ${widget.category} will "
                          "see this and can request to join.",
                style: LookText.hint(color: context.look.soft),
              ),

              if (isCityPlan) ...[
                _part("What's the plan?", first: true),
                // In groups, so the longer list stays easy to scan.
                for (final (group, items) in CompanionTrip.activityGroups) ...[
                  const SizedBox(height: 12),
                  Text(
                    group,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.look.soft,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in items)
                        ChoiceChip(
                          label: Text(a),
                          selected: activity == a,
                          onSelected: (_) => setState(() => activity = a),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                ChoiceChip(
                  label: const Text("Something else"),
                  selected: activity == "Something else",
                  onSelected: (_) =>
                      setState(() => activity = "Something else"),
                ),
              ],

              _part("Where", first: !isCityPlan),

              PlaceSearchField(
                controller: cityController,
                decoration: InputDecoration(
                  labelText: (isHiddenGems || isCityPlan)
                      ? "Which city?"
                      : "Starting city",
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? "Required" : null,
              ),

              const SizedBox(height: 16),

              if (isCityPlan) ...[
                // Places in the city, not other cities (Lokesh, 24 Oct
                // 2026).
                MeetPlaceField(
                  controller: destinationController,
                  city: cityController,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? "Required" : null,
                ),
                const SizedBox(height: 16),
              ] else if (!isHiddenGems) ...[
                PlaceSearchField(
                  controller: destinationController,
                  decoration: const InputDecoration(labelText: "Destination"),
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
                      : isCityPlan
                      ? "The plan (optional) - e.g. lunch, then the 4 pm show"
                      : "Notes (optional)",
                ),
                validator: isHiddenGems
                    ? (v) => (v == null || v.trim().isEmpty) ? "Required" : null
                    : null,
              ),

              if (!isHiddenGems) ...[
                _part("When"),

                GestureDetector(
                  onTap: () => _pickDate(isReturn: false),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: isCityPlan ? "Date" : "Trip date",
                    ),
                    child: Text(_formatDate(tripDate)),
                  ),
                ),

                const SizedBox(height: 16),

                if (isCityPlan)
                  GestureDetector(
                    onTap: _pickTime,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: "Meeting time (optional)",
                      ),
                      child: Text(
                        startTime == null
                            ? "Select time"
                            : _formatTime(startTime!),
                      ),
                    ),
                  )
                else
                  GestureDetector(
                    onTap: () => _pickDate(isReturn: true),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: "Return date (optional)",
                      ),
                      child: Text(_formatDate(returnDate)),
                    ),
                  ),
              ],

              // A day plan asks no cost (Lokesh, 19 Oct 2026): a new one
              // saves 0, so nothing about cost shows on it, and editing an
              // older one keeps whatever it had.
              if (!isCityPlan) ...[
                _part("Costs"),

                if (planCosts)
                  ..._planCostFields()
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: transportCostController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: "Transport cost (₹)",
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
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  Text(
                    "Shown to travellers as a per-person estimate once "
                    "companions join. Nobody pays through the app for this - "
                    "everyone still books and pays their own way.",
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: context.look.soft,
                    ),
                  ),
                ],
              ],

              _part("Who's coming"),

              // ----------------------------------------------------
              // SPOTS - same premium-cap pattern as group size
              // ----------------------------------------------------
              CountPicker(
                label: "How many can join?",
                value: int.tryParse(spotsTotal) ?? 5,
                min: 1,
                max: premiumSpotCap,
                helperText: isPremium
                    ? "Up to $premiumSpotCap with Premium."
                    : "Up to $freeSpotCap on a free account. "
                          "Premium allows up to $premiumSpotCap.",
                onChanged: _setSpots,
              ),

              const SizedBox(height: 18),

              // Who the trip is for.
              //
              // Worded as the poster's own choice, and paired with a
              // line saying they still approve each request - because
              // they do, and because a control that looks automatic
              // would imply a check nobody is performing.
              const CapsLabel("Who can join"),

              const SizedBox(height: 10),

              Wrap(
                spacing: 8,
                children:
                    const [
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
                            backgroundColor: context.look.surface,
                            showCheckmark: false,
                          ),
                        )
                        .toList(),
              ),

              const SizedBox(height: 6),

              Text(
                "Women only: only verified women see the trip and can ask "
                "to join (Men only: only men). You decide on every request "
                "either way.",
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: context.look.soft,
                ),
              ),

              const SizedBox(height: 28),

              if (error != null) ...[
                Text(
                  error!,
                  style: TextStyle(color: context.look.danger, fontSize: 13),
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
