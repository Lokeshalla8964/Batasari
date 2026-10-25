import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/place_coordinates.dart';
import '../models/transport_model.dart';
import 'api_config.dart';

/// The station or airport a train or flight search used for one end of
/// the trip, and how far it is from the place by road (null when
/// unknown). A place with none of its own gets the nearest one - Munnar's
/// airport is Kochi.
class TransportHub {
  const TransportHub({required this.code, required this.name, this.km});

  final String code;
  final String name;
  final int? km;

  /// From the X-Fare-From / X-Fare-To header: "code=AWY&name=Aluva&km=45".
  /// Null when it's missing or unreadable.
  static TransportHub? parse(String? header) {
    if (header == null || header.trim().isEmpty) return null;

    try {
      final q = Uri.splitQueryString(header);
      final code = q["code"]?.trim() ?? "";

      if (code.isEmpty) return null;

      final name = q["name"]?.trim() ?? "";

      return TransportHub(
        code: code,
        name: name.isEmpty ? code : name,
        km: int.tryParse(q["km"] ?? ""),
      );
    } catch (_) {
      return null;
    }
  }
}

/// What the server said for one kind of fare: the options, the status
/// ("live", "cached", "none", "unavailable" or null) and the station or
/// airport used at each end.
typedef FareLookup = ({
  List<TransportModel> options,
  String? status,
  TransportHub? fromHub,
  TransportHub? toHub,
});

class TransportService {
  /// Fares asked for in the last [fareCacheLife], and ones on their way.
  /// Plan a trip starts asking as soon as the places and date are picked,
  /// so by the time someone taps the button the answer is often here.
  /// (The server keeps its own copy for 6 hours, so this never costs a
  /// provider call it wouldn't have made anyway.)
  static final Map<String, ({DateTime at, Future<FareLookup> lookup})>
  _fareCache = {};

  static const Duration fareCacheLife = Duration(minutes: 30);

  @visibleForTesting
  static void clearFareCache() {
    _fareCache.clear();
    _daysAsked.clear();
  }

  /// How requests are made - tests put a fake here.
  @visibleForTesting
  static http.Client httpClient = http.Client();

  // ============================================================
  // BACKEND URL
  // ============================================================

  // Resolved per platform. See ApiConfig.
  static String get baseUrl => ApiConfig.baseUrl;

  // ============================================================
  // GET TRANSPORT OPTIONS
  // ============================================================

  Future<List<TransportModel>> getTransportOptions({
    required String fromCity,
    required String destination,
    required DateTime departureDate,
    required String transportType,
  }) async {
    final result = await getFares(
      fromCity: fromCity,
      destination: destination,
      departureDate: departureDate,
      transportType: transportType,
    );

    return result.options;
  }

  /// The options plus what the server said about train and flight
  /// fares: "live", "cached" (a lookup from the last few hours),
  /// "none" (checked - there genuinely are none), "unavailable"
  /// (couldn't check right now), or null (no live data for this type) -
  /// and the station or airport it used at each end, when it says.
  ///
  /// The places' positions go along, so one the server has no station
  /// or airport for can use the nearest.
  ///
  /// [all]: trains not priced yet as well (the compare screen prices
  /// their classes on a tap); without it only priced ones, as before.
  Future<FareLookup> getFares({
    required String fromCity,
    required String destination,
    required DateTime departureDate,
    required String transportType,
    bool all = false,
  }) {
    final day = departureDate.toIso8601String().split('T').first;
    final key =
        "$transportType|${fromCity.trim().toLowerCase()}|"
        "${destination.trim().toLowerCase()}|$day|$all";

    final hit = _fareCache[key];
    if (hit != null && DateTime.now().difference(hit.at) < fareCacheLife) {
      return hit.lookup;
    }

    final lookup = _fetchFares(
      fromCity: fromCity,
      destination: destination,
      departureDate: departureDate,
      transportType: transportType,
      all: all,
    );
    _fareCache[key] = (at: DateTime.now(), lookup: lookup);

    // "Couldn't check right now" isn't kept: the next try asks again.
    lookup.then(
      (r) {
        if (r.status == "unavailable" && _fareCache[key]?.lookup == lookup) {
          _fareCache.remove(key);
        }
      },
      onError: (Object _) {
        _fareCache.remove(key);
      },
    );

    return lookup;
  }

  Future<FareLookup> _fetchFares({
    required String fromCity,
    required String destination,
    required DateTime departureDate,
    required String transportType,
    bool all = false,
  }) async {
    try {
      // --------------------------------------------------------
      // BUILD API URL
      // --------------------------------------------------------

      final from = positionOf(fromCity);
      final to = positionOf(destination);

      final uri = Uri.parse('$baseUrl/api/transport').replace(
        queryParameters: {
          'fromCity': fromCity,
          'destination': destination,
          'departureDate': departureDate.toIso8601String().split('T').first,
          'transportType': transportType,
          if (all) 'all': '1',
          if (from != null) 'fromLat': from.$1.toString(),
          if (from != null) 'fromLng': from.$2.toString(),
          if (to != null) 'toLat': to.$1.toString(),
          if (to != null) 'toLng': to.$2.toString(),
        },
      );

      debugPrint('Transport API request: $uri');

      // --------------------------------------------------------
      // CALL BACKEND
      // --------------------------------------------------------

      // 15s, not 10s: some requests now involve a real outbound call
      // to a live provider (RailRadar/flight API) plus mobile network
      // latency both ways, not just an in-process demo lookup. 20s
      // gives headroom above the backend's own 12s per-provider
      // budget (SkyFare, the flight provider, measured at ~5.2s on
      // its own for a real request - a meta-search aggregator is
      // inherently slower than a direct lookup).
      final response = await httpClient
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));

      debugPrint('Transport API status: ${response.statusCode}');

      // --------------------------------------------------------
      // SUCCESS
      // --------------------------------------------------------

      if (response.statusCode == 200) {
        final dynamic decodedData = jsonDecode(response.body);

        if (decodedData is! List) {
          throw Exception('Invalid transport API response.');
        }

        return (
          options: decodedData
              .map(
                (json) => _transportFromJson(Map<String, dynamic>.from(json)),
              )
              .toList(),
          status: response.headers['x-fare-status'],
          fromHub: TransportHub.parse(response.headers['x-fare-from']),
          toHub: TransportHub.parse(response.headers['x-fare-to']),
        );
      }

      // --------------------------------------------------------
      // SERVER ERROR
      // --------------------------------------------------------

      throw Exception(
        'Transport API failed with status ${response.statusCode}',
      );
    } catch (e) {
      debugPrint('Transport API error: $e');

      rethrow;
    }
  }

  // ============================================================
  // EACH DAY'S CHEAPEST FLIGHT
  // ============================================================

  /// Each day's cheapest flight in [month]'s month, for the strip of days
  /// on the compare screen. Empty when the server has none to give
  /// (the flight-price service isn't set up, or there are no flights) or
  /// can't be reached - the strip then just isn't shown.
  static final Map<String, Future<Map<DateTime, double>>> _daysAsked = {};

  Future<Map<DateTime, double>> getFlightDays({
    required String fromCity,
    required String destination,
    required DateTime month,
  }) {
    final key =
        "${fromCity.trim().toLowerCase()}|${destination.trim().toLowerCase()}|"
        "${month.year}-${month.month}";

    return _daysAsked[key] ??= _fetchDays(fromCity, destination, month).then(
      (days) {
        if (days.isEmpty) _daysAsked.remove(key);
        return days;
      },
    );
  }

  Future<Map<DateTime, double>> _fetchDays(
    String fromCity,
    String destination,
    DateTime month,
  ) async {
    try {
      final from = positionOf(fromCity);
      final to = positionOf(destination);
      final uri = Uri.parse('$baseUrl/api/transport/days').replace(
        queryParameters: {
          'fromCity': fromCity,
          'destination': destination,
          'month': "${month.year}-${month.month.toString().padLeft(2, "0")}",
          if (from != null) 'fromLat': from.$1.toString(),
          if (from != null) 'fromLng': from.$2.toString(),
          if (to != null) 'toLat': to.$1.toString(),
          if (to != null) 'toLng': to.$2.toString(),
        },
      );

      final response = await httpClient
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) return {};

      final data = jsonDecode(response.body);

      if (data is! List) return {};

      return {
        for (final d in data)
          if (d is Map &&
              DateTime.tryParse(d['date']?.toString() ?? "") != null &&
              d['price'] is num)
            DateTime.parse(d['date'].toString()): (d['price'] as num)
                .toDouble(),
      };
    } catch (e) {
      debugPrint('Flight days error: $e');
      return {};
    }
  }

  // ============================================================
  // ONE TRAIN'S OTHER CLASSES
  // ============================================================

  /// [classes] of one train priced, when someone taps "Tap for fare":
  /// each class it has with its live fare; [missing] the classes it
  /// hasn't got. A class the server couldn't ask about right now is in
  /// neither, so it stays tappable.
  Future<({List<ClassFare> fares, Set<String> missing})> getTrainFares({
    required String trainNumber,
    required String fromCode,
    required String toCode,
    required DateTime date,
    required List<String> classes,
  }) async {
    final uri = Uri.parse('$baseUrl/api/transport/train-fares').replace(
      queryParameters: {
        'train': trainNumber,
        'from': fromCode,
        'to': toCode,
        'date': date.toIso8601String().split('T').first,
        'classes': classes.join(','),
      },
    );

    final response = await httpClient
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('Train fares failed with status ${response.statusCode}');
    }

    final data = jsonDecode(response.body);

    if (data is! List) throw Exception('Invalid train fares response.');

    final fares = <ClassFare>[];
    final missing = <String>{};

    for (final c in data) {
      if (c is! Map) continue;

      final code = _text(c['code']);

      if (code == null) continue;

      if (c['missing'] == true) {
        missing.add(code);
      } else if (c['fare'] is num && (c['fare'] as num) > 0) {
        fares.add(
          ClassFare(code: code, fare: (c['fare'] as num).toDouble(), live: true),
        );
      }
    }

    return (fares: fares, missing: missing);
  }

  // ============================================================
  // JSON → TRANSPORT MODEL
  // ============================================================

  TransportModel _transportFromJson(Map<String, dynamic> json) {
    // ----------------------------------------------------------
    // BOARDING POINTS
    // ----------------------------------------------------------

    final List<dynamic> boardingData = json['boardingPoints'] is List
        ? json['boardingPoints']
        : [];

    final List<BoardingPoint> boardingPoints = boardingData.map((point) {
      final Map<String, dynamic> data = Map<String, dynamic>.from(point);

      return BoardingPoint(
        id: data['id']?.toString() ?? '',
        name: data['name']?.toString() ?? '',
        time: data['time']?.toString() ?? '',
      );
    }).toList();

    // ----------------------------------------------------------
    // DROPPING POINTS
    // ----------------------------------------------------------

    final List<dynamic> droppingData = json['droppingPoints'] is List
        ? json['droppingPoints']
        : [];

    final List<DroppingPoint> droppingPoints = droppingData.map((point) {
      final Map<String, dynamic> data = Map<String, dynamic>.from(point);

      return DroppingPoint(
        id: data['id']?.toString() ?? '',
        name: data['name']?.toString() ?? '',
        time: data['time']?.toString() ?? '',
      );
    }).toList();

    // ----------------------------------------------------------
    // TRANSPORT
    // ----------------------------------------------------------

    return TransportModel(
      id: json['id']?.toString() ?? '',

      provider: json['provider']?.toString() ?? '',

      operatorName: json['operatorName']?.toString() ?? '',

      transportType: json['transportType']?.toString() ?? '',

      vehicleType: json['vehicleType']?.toString() ?? '',

      departure: json['departure']?.toString() ?? '',

      arrival: json['arrival']?.toString() ?? '',

      duration: json['duration']?.toString() ?? '',

      price: (json['price'] as num?)?.toDouble() ?? 0.0,

      providerBookingUrl: json['providerBookingUrl']?.toString(),

      isGovernment: json['isGovernment'] == true,

      isLive: json['isLive'] == true,

      routeNote: json['routeNote']?.toString(),

      boardingPoints: boardingPoints,

      droppingPoints: droppingPoints,

      airline: _text(json['airline']),
      airlineCode: _text(json['airlineCode']),
      flightNumber: _text(json['flightNumber']),
      stops: (json['stops'] as num?)?.toInt(),
      stopCities: _text(json['stopCities']),
      departureMinutes: (json['departureMinutes'] as num?)?.toInt(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
      arrivalNextDay: json['arrivalNextDay'] == true,
      seller: _text(json['seller']),
      sellers: [
        for (final s in json['sellers'] is List ? json['sellers'] as List : [])
          if (s is Map && _text(s['name']) != null && s['price'] is num)
            FareSeller(
              name: _text(s['name'])!,
              price: (s['price'] as num).toDouble(),
              url: _text(s['url']),
            ),
      ],
      foundRecently: json['foundRecently'] == true,
      classes: [
        for (final c in json['classes'] is List ? json['classes'] as List : [])
          if (c is Map && _text(c['code']) != null && c['missing'] != true)
            ClassFare(
              code: _text(c['code'])!,
              fare: c['fare'] is num && (c['fare'] as num) > 0
                  ? (c['fare'] as num).toDouble()
                  : null,
              live: c['live'] == true,
              from: c['from'] == true,
            ),
      ],
      trainNumber: _text(json['trainNumber']),
      fromCode: _text(json['fromCode']),
      toCode: _text(json['toCode']),
      trainType: _text(json['trainType']),
      runDays: [
        for (final d in json['runDays'] is List ? json['runDays'] as List : [])
          if (d is String) d.toLowerCase(),
      ],
    );
  }

  static String? _text(Object? value) {
    final text = value?.toString().trim() ?? "";

    return text.isEmpty ? null : text;
  }
}
