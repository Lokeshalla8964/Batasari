import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/transport_model.dart';
import 'api_config.dart';

class TransportService {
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
  /// (couldn't check right now), or null (no live data for this type).
  Future<({List<TransportModel> options, String? status})> getFares({
    required String fromCity,
    required String destination,
    required DateTime departureDate,
    required String transportType,
  }) async {
    try {
      // --------------------------------------------------------
      // BUILD API URL
      // --------------------------------------------------------

      final uri = Uri.parse('$baseUrl/api/transport').replace(
        queryParameters: {
          'fromCity': fromCity,
          'destination': destination,
          'departureDate': departureDate.toIso8601String().split('T').first,
          'transportType': transportType,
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
