import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class ApiServices {
  // ============================================================
  // BACKEND URL
  // ============================================================

  // Resolved per platform. See ApiConfig.
  static String get baseUrl => ApiConfig.baseUrl;

  // ============================================================
  // COMMON HEADERS
  // ============================================================

  static Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  // ============================================================
  // HEALTH CHECK
  // ============================================================

  static Future<bool> checkBackend() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/'), headers: _headers)
          .timeout(const Duration(seconds: 10));

      debugPrint('================================');
      debugPrint('BACKEND STATUS: ${response.statusCode}');
      debugPrint('BACKEND RESPONSE: ${response.body}');
      debugPrint('================================');

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      debugPrint('================================');
      debugPrint('BACKEND CONNECTION ERROR');
      debugPrint(e.toString());
      debugPrint('================================');

      return false;
    }
  }

  // ============================================================
  // CREATE TRIP
  // ============================================================

  static Future<Map<String, dynamic>> createTrip({
    required String fromCity,
    required String destination,
    required DateTime departureDate,
    required DateTime returnDate,
    required int adults,
    required int children,
    required int infants,
    required String tripType,
    required String transportPreference,
    required String stayPreference,
    required List<String> interests,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/trips'),
            headers: _headers,
            body: jsonEncode({
              'fromCity': fromCity,
              'destination': destination,
              'departureDate': departureDate.toIso8601String(),
              'returnDate': returnDate.toIso8601String(),
              'adults': adults,
              'children': children,
              'infants': infants,
              'tripType': tripType,
              'transportPreference': transportPreference,
              'stayPreference': stayPreference,
              'interests': interests,
            }),
          )
          .timeout(const Duration(seconds: 15));

      debugPrint('Create Trip Status: ${response.statusCode}');
      debugPrint('Create Trip Response: ${response.body}');

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map<String, dynamic>) {
          return decoded;
        }

        return {'success': true, 'data': decoded};
      }

      throw Exception(
        'Backend returned ${response.statusCode}: ${response.body}',
      );
    } catch (e) {
      debugPrint('Create trip error: $e');
      rethrow;
    }
  }

  // ============================================================
  // AI TRIP PLAN
  // ============================================================

  /// Real AI-generated itinerary for the destination, or
  /// `{"available": false}` when the destination has no activity data
  /// yet, the AI call failed, or ANTHROPIC_API_KEY isn't configured.
  /// Callers must treat `available: false` as a normal outcome and
  /// fall back to their own default itinerary, not an error.
  static Future<Map<String, dynamic>> getTripPlan({
    required String destination,
    required DateTime departureDate,
    required DateTime returnDate,
    required List<String> interests,
    required double activityBudget,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/trip-plan'),
            headers: _headers,
            body: jsonEncode({
              'destination': destination,
              'departureDate': departureDate.toIso8601String().split('T').first,
              'returnDate': returnDate.toIso8601String().split('T').first,
              'interests': interests,
              'activityBudget': activityBudget,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }

      return {'success': false, 'available': false};
    } catch (e) {
      debugPrint('Trip plan error: $e');

      return {'success': false, 'available': false};
    }
  }

  // ============================================================
  // GET TRIP
  // ============================================================

  static Future<Map<String, dynamic>> getTrip(String tripId) async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/trips/$tripId'), headers: _headers)
          .timeout(const Duration(seconds: 15));

      debugPrint('Get Trip Status: ${response.statusCode}');
      debugPrint('Get Trip Response: ${response.body}');

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map<String, dynamic>) {
          return decoded;
        }

        return {'success': true, 'data': decoded};
      }

      throw Exception(
        'Backend returned ${response.statusCode}: ${response.body}',
      );
    } catch (e) {
      debugPrint('Get trip error: $e');
      rethrow;
    }
  }

  // ============================================================
  // GET TRIPS
  // ============================================================

  static Future<List<dynamic>> getTrips() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/trips'), headers: _headers)
          .timeout(const Duration(seconds: 15));

      debugPrint('Get Trips Status: ${response.statusCode}');
      debugPrint('Get Trips Response: ${response.body}');

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);

        if (decoded is List) {
          return decoded;
        }

        if (decoded is Map && decoded['data'] is List) {
          return decoded['data'];
        }

        return [];
      }

      throw Exception(
        'Backend returned ${response.statusCode}: ${response.body}',
      );
    } catch (e) {
      debugPrint('Get trips error: $e');
      rethrow;
    }
  }

  // ============================================================
  // TRANSPORT API
  // ============================================================

  static Future<List<dynamic>> getTransport({
    required String fromCity,
    required String destination,
    required String transportType,
    DateTime? departureDate,
  }) async {
    try {
      final queryParameters = {
        'fromCity': fromCity,
        'destination': destination,
        'transportType': transportType,
      };

      if (departureDate != null) {
        queryParameters['departureDate'] = departureDate.toIso8601String();
      }

      final uri = Uri.parse(
        '$baseUrl/api/transport',
      ).replace(queryParameters: queryParameters);

      debugPrint('================================');
      debugPrint('TRANSPORT REQUEST');
      debugPrint('URL: $uri');
      debugPrint('================================');

      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));

      debugPrint('Transport Status: ${response.statusCode}');
      debugPrint('Transport Response: ${response.body}');

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);

        if (decoded is List) {
          return decoded;
        }

        if (decoded is Map && decoded['data'] is List) {
          return decoded['data'];
        }

        return [];
      }

      throw Exception(
        'Backend returned ${response.statusCode}: ${response.body}',
      );
    } catch (e) {
      debugPrint('Transport error: $e');
      rethrow;
    }
  }

  // ============================================================
  // SAVE BOOKING
  // ============================================================

  static Future<Map<String, dynamic>> createBooking({
    required String tripId,
    required String fromCity,
    required String destination,
    required String transport,
    required String hotel,
    required double transportCost,
    required double hotelCost,
    required double activitiesCost,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/bookings'),
            headers: _headers,
            body: jsonEncode({
              'tripId': tripId,
              'fromCity': fromCity,
              'destination': destination,
              'transport': transport,
              'hotel': hotel,
              'transportCost': transportCost,
              'hotelCost': hotelCost,
              'activitiesCost': activitiesCost,
              'totalCost': transportCost + hotelCost + activitiesCost,
            }),
          )
          .timeout(const Duration(seconds: 15));

      debugPrint('Booking Status: ${response.statusCode}');
      debugPrint('Booking Response: ${response.body}');

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map<String, dynamic>) {
          return decoded;
        }

        return {'success': true, 'data': decoded};
      }

      throw Exception(
        'Backend returned ${response.statusCode}: ${response.body}',
      );
    } catch (e) {
      debugPrint('Booking error: $e');
      rethrow;
    }
  }
}
