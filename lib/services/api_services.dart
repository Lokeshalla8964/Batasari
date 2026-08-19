import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiServices {
  // ============================================================
  // BACKEND URL
  // ============================================================

  // Flutter Web / Chrome
  static const String baseUrl = 'http://localhost:3000';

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

      print('================================');
      print('BACKEND STATUS: ${response.statusCode}');
      print('BACKEND RESPONSE: ${response.body}');
      print('================================');

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      print('================================');
      print('BACKEND CONNECTION ERROR');
      print(e);
      print('================================');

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

      print('Create Trip Status: ${response.statusCode}');
      print('Create Trip Response: ${response.body}');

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
      print('Create trip error: $e');
      rethrow;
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

      print('Get Trip Status: ${response.statusCode}');
      print('Get Trip Response: ${response.body}');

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
      print('Get trip error: $e');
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

      print('Get Trips Status: ${response.statusCode}');
      print('Get Trips Response: ${response.body}');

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
      print('Get trips error: $e');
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

      print('================================');
      print('TRANSPORT REQUEST');
      print('URL: $uri');
      print('================================');

      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));

      print('Transport Status: ${response.statusCode}');
      print('Transport Response: ${response.body}');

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
      print('Transport error: $e');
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

      print('Booking Status: ${response.statusCode}');
      print('Booking Response: ${response.body}');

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
      print('Booking error: $e');
      rethrow;
    }
  }
}
