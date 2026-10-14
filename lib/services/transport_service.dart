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
  static void clearFareCache() => _fareCache.clear();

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
  Future<FareLookup> getFares({
    required String fromCity,
    required String destination,
    required DateTime departureDate,
    required String transportType,
  }) {
    final day = departureDate.toIso8601String().split('T').first;
    final key =
        "$transportType|${fromCity.trim().toLowerCase()}|"
        "${destination.trim().toLowerCase()}|$day";

    final hit = _fareCache[key];
    if (hit != null && DateTime.now().difference(hit.at) < fareCacheLife) {
      return hit.lookup;
    }

    final lookup = _fetchFares(
      fromCity: fromCity,
      destination: destination,
      departureDate: departureDate,
      transportType: transportType,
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
      final response = await http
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
    );
  }
}
