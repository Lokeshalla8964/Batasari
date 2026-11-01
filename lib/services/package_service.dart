import 'package:supabase_flutter/supabase_flutter.dart';

/// A private package: a finished trip - travel, stay and sightseeing as
/// one price - from a tour operator Batasari has approved (v17).
///
/// What browse_packages returns, and nothing else: no phone, no email,
/// no commission. The operator's contact details unlock only after the
/// traveller pays (see [PackageService.contact]).
class TripPackage {
  final String id;
  final String title;
  final String destination;
  final String? fromCity;
  final String? summary;
  final String? description;
  final int days;
  final int? nights;

  /// Per person, in rupees - the whole price, paid in the app.
  final double price;

  final List<String> inclusions;
  final List<String> exclusions;
  final String? cancellationPolicy;

  /// Null on both ends means the operator runs it any day on request.
  final DateTime? availableFrom;
  final DateTime? availableTo;

  final int? maxTravellers;
  final String operatorName;
  final String? operatorCity;

  /// What Premium members pay less, in percent: 2, or Batasari's whole
  /// commission on this package if that is less. The server applies it.
  final double memberDiscountPercent;

  /// Set while a new package is still members-only (its first day).
  final DateTime? membersFirstUntil;

  const TripPackage({
    required this.id,
    required this.title,
    required this.destination,
    this.fromCity,
    this.summary,
    this.description,
    required this.days,
    this.nights,
    required this.price,
    this.inclusions = const [],
    this.exclusions = const [],
    this.cancellationPolicy,
    this.availableFrom,
    this.availableTo,
    this.maxTravellers,
    required this.operatorName,
    this.operatorCity,
    this.memberDiscountPercent = 0,
    this.membersFirstUntil,
  });

  factory TripPackage.fromJson(Map<String, dynamic> json) {
    List<String> lines(Object? value) => value is List
        ? value.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList()
        : const [];

    return TripPackage(
      id: json["id"] as String,
      title: (json["title"] as String?) ?? "Package",
      destination: (json["destination"] as String?) ?? "",
      fromCity: _text(json["from_city"]),
      summary: _text(json["summary"]),
      description: _text(json["description"]),
      days: (json["days"] as num?)?.toInt() ?? 1,
      nights: (json["nights"] as num?)?.toInt(),
      price: double.tryParse("${json["price"]}") ?? 0,
      inclusions: lines(json["inclusions"]),
      exclusions: lines(json["exclusions"]),
      cancellationPolicy: _text(json["cancellation_policy"]),
      availableFrom: _date(json["available_from"]),
      availableTo: _date(json["available_to"]),
      maxTravellers: (json["max_travellers"] as num?)?.toInt(),
      operatorName: _text(json["operator_name"]) ?? "Tour operator",
      operatorCity: _text(json["operator_city"]),
      memberDiscountPercent:
          double.tryParse("${json["member_discount_percent"]}") ?? 0,
      membersFirstUntil:
          DateTime.tryParse("${json["members_first_until"]}")?.toLocal(),
    );
  }

  /// Whether this is a new package only Premium members can see yet.
  bool isMembersFirst(DateTime now) =>
      membersFirstUntil != null && membersFirstUntil!.isAfter(now);

  /// What a Premium member saves on [travellers] people, in rupees -
  /// the same rounding as the server.
  int memberSaving(int travellers) =>
      (totalFor(travellers) * memberDiscountPercent / 100).round();

  /// "3 days · 2 nights".
  String get lengthLabel {
    final d = "$days ${days == 1 ? "day" : "days"}";
    final n = nights;

    return n == null ? d : "$d · $n ${n == 1 ? "night" : "nights"}";
  }

  bool get runsOnRequest => availableFrom == null && availableTo == null;

  /// The most people one booking can take: the operator's limit, or 20.
  int get maxPerBooking => (maxTravellers ?? 20).clamp(1, 100);

  /// The first day a trip can start: tomorrow (an operator needs at
  /// least a day), or the package's first date when that is later. The
  /// server checks the same rule.
  DateTime firstStart(DateTime now) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final from = availableFrom;

    return from != null && from.isAfter(tomorrow) ? from : tomorrow;
  }

  /// The last day a trip can start: the package's last date, and never
  /// more than a year ahead.
  DateTime lastStart(DateTime now) {
    final yearAhead = DateTime(now.year + 1, now.month, now.day);
    final to = availableTo;

    return to != null && to.isBefore(yearAhead) ? to : yearAhead;
  }

  /// Whether anyone can still start this trip.
  bool bookableOn(DateTime now) => !lastStart(now).isBefore(firstStart(now));

  /// What [travellers] people pay, in rupees.
  double totalFor(int travellers) => price * travellers;
}

/// One of the signed-in traveller's package bookings.
class PackageBooking {
  final String id;
  final String packageId;
  final String packageTitle;
  final String? destination;
  final int? days;
  final int? nights;
  final int travellers;
  final double totalAmount;

  /// What Premium saved on this booking (already off [totalAmount]).
  final double discountAmount;

  final DateTime? travelDate;
  final String status;
  final DateTime? bookedAt;
  final String operatorName;

  /// Only on a paid booking - the server leaves these out otherwise.
  final String? contactPhone;
  final String? contactEmail;

  const PackageBooking({
    required this.id,
    required this.packageId,
    required this.packageTitle,
    this.destination,
    this.days,
    this.nights,
    required this.travellers,
    required this.totalAmount,
    this.discountAmount = 0,
    this.travelDate,
    required this.status,
    this.bookedAt,
    required this.operatorName,
    this.contactPhone,
    this.contactEmail,
  });

  factory PackageBooking.fromJson(Map<String, dynamic> json) {
    return PackageBooking(
      id: json["id"] as String,
      packageId: json["package_id"] as String,
      packageTitle: (json["package_title"] as String?) ?? "Package",
      destination: _text(json["destination"]),
      days: (json["days"] as num?)?.toInt(),
      nights: (json["nights"] as num?)?.toInt(),
      travellers: (json["travellers"] as num?)?.toInt() ?? 1,
      totalAmount: double.tryParse("${json["total_amount"]}") ?? 0,
      discountAmount: double.tryParse("${json["discount_amount"]}") ?? 0,
      travelDate: _date(json["travel_date"]),
      status: (json["status"] as String?) ?? "paid",
      bookedAt: DateTime.tryParse("${json["booked_at"]}")?.toLocal(),
      operatorName: _text(json["operator_name"]) ?? "Tour operator",
      contactPhone: _text(json["contact_phone"]),
      contactEmail: _text(json["contact_email"]),
    );
  }

  bool get isPaid => status == "paid" || status == "completed";

  /// How the booking reads to the traveller.
  String get statusLabel => switch (status) {
    "paid" => "Paid",
    "completed" => "Completed",
    "cancelled" => "Cancelled",
    "refunded" => "Refunded",
    _ => "Waiting for payment",
  };
}

/// The operator's contact details, for a traveller who has paid.
class PackageContact {
  final String operatorName;
  final String? phone;
  final String? email;

  const PackageContact({required this.operatorName, this.phone, this.email});
}

/// Reads private packages and the traveller's bookings. Bookings are
/// written only by the server, after Razorpay confirms the payment.
class PackageService {
  PackageService._();

  static SupabaseClient get _client => Supabase.instance.client;

  /// Live packages, cheapest first. Empty on any failure: Explore shows
  /// its "none yet" state either way.
  static Future<List<TripPackage>> browse({String? destination}) async {
    try {
      final rows = await _client.rpc(
        "browse_packages",
        params: {"p_destination": destination, "p_limit": 100},
      );

      final now = DateTime.now();

      return List<Map<String, dynamic>>.from(rows as List)
          .map(TripPackage.fromJson)
          .where((p) => p.bookableOn(now))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// The signed-in traveller's bookings, newest first. Null when they
  /// could not be loaded (as opposed to "none yet").
  static Future<List<PackageBooking>?> myBookings() async {
    try {
      final rows = await _client.rpc("my_package_bookings");

      return List<Map<String, dynamic>>.from(
        rows as List,
      ).map(PackageBooking.fromJson).toList();
    } catch (_) {
      return null;
    }
  }

  /// The operator's phone and email, once this traveller has paid for
  /// [packageId]. Null before payment - the server returns nothing.
  static Future<PackageContact?> contact(String packageId) async {
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _client.rpc(
          "package_booking_contact",
          params: {"p_package_id": packageId},
        ) as List,
      );

      if (rows.isEmpty) return null;

      return PackageContact(
        operatorName: _text(rows.first["operator_name"]) ?? "Tour operator",
        phone: _text(rows.first["contact_phone"]),
        email: _text(rows.first["contact_email"]),
      );
    } catch (_) {
      return null;
    }
  }
}

const _months = [
  "Jan", "Feb", "Mar", "Apr", "May", "Jun",
  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
];
const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

/// "Fri 20 Nov 2026" - how the package pages write a day.
String packageDayLabel(DateTime d) =>
    "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}";

String? _text(Object? value) {
  final s = value?.toString().trim();

  return s == null || s.isEmpty ? null : s;
}

/// A "2026-11-20" date, as a local calendar day.
DateTime? _date(Object? value) {
  final s = value?.toString();

  if (s == null || s.length < 10) return null;

  final parsed = DateTime.tryParse(s.substring(0, 10));

  return parsed == null ? null : DateTime(parsed.year, parsed.month, parsed.day);
}
