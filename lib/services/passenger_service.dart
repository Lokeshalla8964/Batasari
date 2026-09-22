import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/passenger_model.dart';

/// Travellers the user asked Batasari to remember.
///
/// AddPassengerScreen has always had a "Save this passenger for future
/// trips" checkbox, but it only set a flag on the model that nothing
/// ever read - every booking meant typing the same name, phone and
/// email again. This is the other half of that checkbox.
///
/// Static and SharedPreferences-backed, mirroring TripStore, because
/// the app uses no state management anywhere else and a provider here
/// would be the only one in the codebase.
///
/// Device-local: saved travellers do not survive a reinstall and do not
/// follow the user to another phone. That needs Supabase, and nothing
/// in the UI should imply sync until it lands.
class SavedPassengerStore {
  SavedPassengerStore._();

  static const String _key = "batasari.passengers.v1";

  static final List<Passenger> _passengers = <Passenger>[];

  static bool _loaded = false;

  // ============================================================
  // LOAD
  // ============================================================

  /// Safe to call on every screen build - it only touches disk once.
  static Future<void> load() async {
    if (_loaded) {
      return;
    }

    _loaded = true;

    try {
      final prefs = await SharedPreferences.getInstance();

      final raw = prefs.getString(_key);

      if (raw == null || raw.isEmpty) {
        return;
      }

      final decoded = jsonDecode(raw);

      if (decoded is! List) {
        return;
      }

      _passengers
        ..clear()
        ..addAll(
          decoded.whereType<Map<String, dynamic>>().map(Passenger.fromJson),
        );
    } catch (_) {
      // A corrupt entry must not take the booking flow down. An empty
      // list just means the form starts blank, which is recoverable;
      // a crash on Add Passenger is not.
      _passengers.clear();
    }
  }

  // ============================================================
  // IDENTITY
  // ============================================================

  /// What makes two entries the same person.
  ///
  /// Name plus phone, because that is how a traveller filling this
  /// form thinks about it - saving "Lokesh / 6300649166" twice should
  /// update one entry, not leave two identical rows to pick between.
  static String keyOf(Passenger passenger) {
    return "${passenger.fullName.trim().toLowerCase()}"
        "|${passenger.phone.trim()}";
  }

  // ============================================================
  // WRITING
  // ============================================================

  /// Adds [passenger], or updates the existing entry for the same
  /// person. Upsert rather than append - that is what makes editing a
  /// saved traveller work instead of piling up near-duplicates.
  static Future<void> save(Passenger passenger) async {
    await load();

    final entry = _forStorage(passenger);

    final index = _passengers.indexWhere((p) => keyOf(p) == keyOf(entry));

    if (index >= 0) {
      _passengers[index] = entry;
    } else {
      _passengers.add(entry);
    }

    await _flush();
  }

  /// Saves [updated] in place of [previous].
  ///
  /// Needed when an edit changes the name or the phone number - the
  /// key itself - so the old entry is not left sitting beside the new
  /// one under its old name.
  static Future<void> replace(Passenger previous, Passenger updated) async {
    await load();

    _passengers.removeWhere((p) => keyOf(p) == keyOf(previous));

    await save(updated);
  }

  static Future<void> remove(Passenger passenger) async {
    await load();

    final before = _passengers.length;

    _passengers.removeWhere((p) => keyOf(p) == keyOf(passenger));

    if (_passengers.length != before) {
      await _flush();
    }
  }

  static Future<void> clear() async {
    await load();

    _passengers.clear();

    await _flush();
  }

  static Future<void> _flush() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        _key,
        jsonEncode(_passengers.map((p) => p.toJson()).toList()),
      );
    } catch (_) {
      // Keep the in-memory list; it is still correct for this session.
    }
  }

  /// What actually reaches the disk.
  ///
  /// Boarding and dropping points belong to one booking, not to the
  /// person, so they are dropped - otherwise last month's boarding
  /// point quietly reappears on the next trip.
  ///
  /// Government ID numbers and the IRCTC ID are dropped too: they are
  /// re-entered per booking rather than cached on the device. Only
  /// train and flight ever collect them and both are switched off
  /// today, so this costs the bus flow nothing - but whoever turns
  /// those modes back on should decide that deliberately rather than
  /// inherit an Aadhaar number sitting in shared preferences.
  static Passenger _forStorage(Passenger passenger) {
    return Passenger(
      firstName: passenger.firstName,
      lastName: passenger.lastName,
      phone: passenger.phone,
      email: passenger.email,
      mode: passenger.mode,
      savePassenger: true,
      seatPreference: passenger.seatPreference,
      berthPreference: passenger.berthPreference,
      idType: passenger.idType,
      dateOfBirth: passenger.dateOfBirth,
      gender: passenger.gender,
      pickupAddress: passenger.pickupAddress,
      pickupLandmark: passenger.pickupLandmark,
      alternateContact: passenger.alternateContact,
    );
  }

  // ============================================================
  // READING
  // ============================================================

  static List<Passenger> get all => List.unmodifiable(_passengers);

  static bool get isEmpty => _passengers.isEmpty;

  /// True when this person is already remembered - used to pre-tick
  /// the save checkbox when editing someone who is already saved.
  static bool contains(Passenger passenger) {
    final key = keyOf(passenger);

    return _passengers.any((p) => keyOf(p) == key);
  }
}
