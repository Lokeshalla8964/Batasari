import 'package:flutter/material.dart';

// ============================================================
// TRANSPORT MODE
// ============================================================

/// How the traveller is getting there.
///
/// IMPORTANT: the [label] strings are load-bearing. They are sent
/// to the backend as the `transportType` query parameter and are
/// matched by the case-sensitive switch in
/// transport_selection_screen.dart (_transportIcon).
///
/// "Car/Cab" in particular must keep that exact spelling - the
/// backend lowercases it to "car/cab" before matching. A typo does
/// not raise an error, it just returns an empty list.
enum TransportMode {
  bus,
  train,
  flight,
  cab,
  none;

  String get label {
    switch (this) {
      case TransportMode.bus:
        return "Bus";
      case TransportMode.train:
        return "Train";
      case TransportMode.flight:
        return "Flight";
      case TransportMode.cab:
        return "Car/Cab";
      case TransportMode.none:
        return "Not Selected";
    }
  }

  IconData get icon {
    switch (this) {
      case TransportMode.bus:
        return Icons.directions_bus;
      case TransportMode.train:
        return Icons.train;
      case TransportMode.flight:
        return Icons.flight;
      case TransportMode.cab:
        return Icons.local_taxi;
      case TransportMode.none:
        return Icons.help_outline;
    }
  }

  /// The modes a user can actually choose.
  ///
  /// Train, flight and cab are pulled out for now - not deleted. The
  /// booking flow for each is a redirect to an external site (train
  /// has no booking link at all yet - see providerBookingUrl in
  /// railradar.js), and bus is the one mode a traveller can actually
  /// see this through end to end. The search code, the icons, the
  /// per-mode passenger fields below all stay; re-enabling a mode
  /// later is adding it back to this one list.
  static List<TransportMode> get selectable {
    return const [TransportMode.bus];
  }

  static TransportMode fromLabel(String? value) {
    if (value == null) return TransportMode.none;

    for (final mode in TransportMode.values) {
      if (mode.label.toLowerCase() == value.trim().toLowerCase()) {
        return mode;
      }
    }

    return TransportMode.none;
  }
}

// ============================================================
// PASSENGER
// ============================================================

/// One traveller on a trip.
///
/// The common fields (name / phone / email) are always collected.
/// The rest are per-transport and stay null when they do not apply,
/// which is why every one of them is optional.
class Passenger {
  // ---------- Always collected ----------
  final String firstName;
  final String lastName;
  final String phone;
  final String email;
  final bool savePassenger;

  /// The transport these details were entered for. Used to detect
  /// when the user switches mode after filling the form in.
  final TransportMode mode;

  // ---------- Bus ----------
  final String? seatPreference;

  // ---------- Train ----------
  final String? berthPreference;

  /// IRCTC user ID, trains only.
  ///
  /// Indian Railways tickets can only be issued against an IRCTC
  /// account, so this is collected now and stored with the passenger.
  /// Batasari cannot use it yet - booking through IRCTC requires being
  /// an authorised B2B partner, which is an agreement and approval, not
  /// an API key. Until that exists the field is captured for later and
  /// nothing is submitted anywhere.
  final String? irctcUserId;

  // ---------- Train + Flight ----------
  final String? idType;
  final String? idNumber;

  // ---------- Flight ----------
  /// ISO yyyy-MM-dd.
  final String? dateOfBirth;
  final String? gender;

  // ---------- Cab ----------
  final String? pickupAddress;
  final String? pickupLandmark;
  final String? alternateContact;

  // ---------- Back-filled after transport is chosen ----------
  // These are never typed by the user. The boarding/dropping point
  // is picked once for the whole booking on TransportSelectionScreen
  // and then copied onto every passenger.
  final String? boardingPointName;
  final String? boardingPointTime;
  final String? droppingPointName;
  final String? droppingPointTime;

  const Passenger({
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.email,
    required this.mode,
    this.savePassenger = true,
    this.seatPreference,
    this.berthPreference,
    this.irctcUserId,
    this.idType,
    this.idNumber,
    this.dateOfBirth,
    this.gender,
    this.pickupAddress,
    this.pickupLandmark,
    this.alternateContact,
    this.boardingPointName,
    this.boardingPointTime,
    this.droppingPointName,
    this.droppingPointTime,
  });

  String get fullName => "$firstName $lastName".trim();

  /// True when these details were entered for a different transport
  /// and therefore no longer have the fields that [mode] requires.
  bool needsUpdateFor(TransportMode target) {
    if (target == TransportMode.none) return false;

    return mode != target;
  }

  /// A short mode-specific line for the passenger card, so the user
  /// can see the form actually branched. Null when nothing to show.
  String? get modeSummary {
    switch (mode) {
      case TransportMode.bus:
        return seatPreference;
      case TransportMode.train:
        return berthPreference;
      case TransportMode.flight:
        return gender;
      case TransportMode.cab:
        return pickupAddress;
      case TransportMode.none:
        return null;
    }
  }

  Passenger copyWith({
    String? firstName,
    String? lastName,
    String? phone,
    String? email,
    bool? savePassenger,
    TransportMode? mode,
    String? seatPreference,
    String? berthPreference,
    String? irctcUserId,
    String? idType,
    String? idNumber,
    String? dateOfBirth,
    String? gender,
    String? pickupAddress,
    String? pickupLandmark,
    String? alternateContact,
    String? boardingPointName,
    String? boardingPointTime,
    String? droppingPointName,
    String? droppingPointTime,
  }) {
    return Passenger(
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      savePassenger: savePassenger ?? this.savePassenger,
      mode: mode ?? this.mode,
      seatPreference: seatPreference ?? this.seatPreference,
      berthPreference: berthPreference ?? this.berthPreference,
      irctcUserId: irctcUserId ?? this.irctcUserId,
      idType: idType ?? this.idType,
      idNumber: idNumber ?? this.idNumber,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      gender: gender ?? this.gender,
      pickupAddress: pickupAddress ?? this.pickupAddress,
      pickupLandmark: pickupLandmark ?? this.pickupLandmark,
      alternateContact: alternateContact ?? this.alternateContact,
      boardingPointName: boardingPointName ?? this.boardingPointName,
      boardingPointTime: boardingPointTime ?? this.boardingPointTime,
      droppingPointName: droppingPointName ?? this.droppingPointName,
      droppingPointTime: droppingPointTime ?? this.droppingPointTime,
    );
  }

  // ============================================================
  // JSON
  // ============================================================
  //
  // Nothing calls these yet. They exist so the deferred
  // "saved travellers" feature has a seam to plug into rather
  // than needing this model rewritten.

  Map<String, dynamic> toJson() {
    return {
      "firstName": firstName,
      "lastName": lastName,
      "phone": phone,
      "email": email,
      "savePassenger": savePassenger,
      "mode": mode.label,
      "seatPreference": seatPreference,
      "berthPreference": berthPreference,
      "irctcUserId": irctcUserId,
      "idType": idType,
      "idNumber": idNumber,
      "dateOfBirth": dateOfBirth,
      "gender": gender,
      "pickupAddress": pickupAddress,
      "pickupLandmark": pickupLandmark,
      "alternateContact": alternateContact,
      "boardingPointName": boardingPointName,
      "boardingPointTime": boardingPointTime,
      "droppingPointName": droppingPointName,
      "droppingPointTime": droppingPointTime,
    };
  }

  factory Passenger.fromJson(Map<String, dynamic> json) {
    String? asString(String key) => json[key]?.toString();

    return Passenger(
      firstName: asString("firstName") ?? "",
      lastName: asString("lastName") ?? "",
      phone: asString("phone") ?? "",
      email: asString("email") ?? "",
      savePassenger: json["savePassenger"] == true,
      mode: TransportMode.fromLabel(asString("mode")),
      seatPreference: asString("seatPreference"),
      berthPreference: asString("berthPreference"),
      irctcUserId: asString("irctcUserId"),
      idType: asString("idType"),
      idNumber: asString("idNumber"),
      dateOfBirth: asString("dateOfBirth"),
      gender: asString("gender"),
      pickupAddress: asString("pickupAddress"),
      pickupLandmark: asString("pickupLandmark"),
      alternateContact: asString("alternateContact"),
      boardingPointName: asString("boardingPointName"),
      boardingPointTime: asString("boardingPointTime"),
      droppingPointName: asString("droppingPointName"),
      droppingPointTime: asString("droppingPointTime"),
    );
  }
}

// ============================================================
// OPTIONS
// ============================================================

class PassengerOptions {
  const PassengerOptions._();

  static const String noPreference = "No preference";

  static const List<String> seatPreferences = [
    noPreference,
    "Window",
    "Aisle",
    "Lower deck",
    "Upper deck",
  ];

  /// Loose on purpose: only IRCTC can truly validate one of these, so
  /// this catches obvious mistakes without rejecting a real username.
  static String? validateIrctcId(String? value) {
    final v = (value ?? "").trim();

    if (v.isEmpty) {
      return "Enter the IRCTC user ID used to book train tickets";
    }

    if (v.length < 3 || v.length > 35) {
      return "IRCTC user IDs are between 3 and 35 characters";
    }

    if (v.contains("@")) {
      return "This is the IRCTC user ID, not the email address";
    }

    if (!RegExp(r"^[A-Za-z0-9._-]+$").hasMatch(v)) {
      return "Letters, numbers, dot, underscore and hyphen only";
    }

    return null;
  }

  static const List<String> berthPreferences = [
    noPreference,
    "Lower",
    "Middle",
    "Upper",
    "Side Lower",
    "Side Upper",
  ];

  static const List<String> genders = ["Male", "Female", "Other"];

  /// Trains accept a wider set of IDs than airlines do.
  static const List<String> trainIdTypes = [
    "Aadhaar",
    "Voter ID",
    "Driving Licence",
    "Passport",
  ];

  static const List<String> flightIdTypes = ["Passport", "Aadhaar"];

  /// Returns null when [idNumber] is a valid [idType], otherwise an
  /// error message. Format checks only - no checksum validation.
  static String? validateId(String? idType, String? idNumber) {
    final value = (idNumber ?? "").trim().toUpperCase();

    if (value.isEmpty) return "ID number is required";

    switch (idType) {
      case "Aadhaar":
        if (!RegExp(r'^[0-9]{12}$').hasMatch(value)) {
          return "Aadhaar must be 12 digits";
        }
        break;

      case "Passport":
        if (!RegExp(r'^[A-Z][0-9]{7}$').hasMatch(value)) {
          return "Passport must be 1 letter followed by 7 digits";
        }
        break;

      case "Voter ID":
        if (!RegExp(r'^[A-Z]{3}[0-9]{7}$').hasMatch(value)) {
          return "Voter ID must be 3 letters followed by 7 digits";
        }
        break;

      case "Driving Licence":
        if (!RegExp(r'^[A-Z0-9]{10,20}$').hasMatch(value)) {
          return "Enter a valid driving licence number";
        }
        break;
    }

    return null;
  }
}
