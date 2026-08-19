import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/transport_model.dart';

class TransportService {
  // ============================================================
  // BACKEND URL
  // ============================================================

  static const String baseUrl = 'http://localhost:3000';

  // ============================================================
  // GET TRANSPORT OPTIONS
  // ============================================================

  Future<List<TransportModel>> getTransportOptions({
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

      print('Transport API request: $uri');

      // --------------------------------------------------------
      // CALL BACKEND
      // --------------------------------------------------------

      final response = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));

      print('Transport API status: ${response.statusCode}');

      // --------------------------------------------------------
      // SUCCESS
      // --------------------------------------------------------

      if (response.statusCode == 200) {
        final dynamic decodedData = jsonDecode(response.body);

        if (decodedData is! List) {
          throw Exception('Invalid transport API response.');
        }

        return decodedData
            .map((json) => _transportFromJson(Map<String, dynamic>.from(json)))
            .toList();
      }

      // --------------------------------------------------------
      // SERVER ERROR
      // --------------------------------------------------------

      throw Exception(
        'Transport API failed with status ${response.statusCode}',
      );
    } catch (e) {
      print('Transport API error: $e');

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

      boardingPoints: boardingPoints,

      droppingPoints: droppingPoints,
    );
  }
}
