// A preview of the compare screen alone, with example fares, for
// screenshots: flutter build web -t tool/compare_preview.dart -o <dir>,
// then open <dir>/index.html?mode=train|flight|bus&dark=1. Not part of
// the app.

import 'dart:convert';

import 'package:batasari/screens/transport/travel_compare_screen.dart';
import 'package:batasari/services/transport_service.dart';
import 'package:batasari/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> _train(
  String name,
  String number,
  String type,
  String from,
  String dep,
  String to,
  String arr,
  int minutes,
  List<(String, num, String)> classes,
  List<String> runs,
) => {
  "id": "t$number",
  "provider": "Indian Railways",
  "operatorName": "$name ($number)",
  "transportType": "Train",
  "vehicleType": classes.first.$1,
  "departure": dep,
  "arrival": arr,
  "duration": "${minutes ~/ 60}h ${(minutes % 60).toString().padLeft(2, "0")}m",
  "durationMinutes": minutes,
  "price": classes.first.$2,
  "isGovernment": true,
  "isLive": true,
  "boardingPoints": [
    {"id": "a", "name": from, "time": dep},
  ],
  "droppingPoints": [
    {"id": "b", "name": to, "time": arr},
  ],
  "classes": [
    for (final c in classes)
      {"code": c.$1, "fare": c.$3 == "tap" ? null : c.$2, "live": c.$3 == "live", "from": c.$3 == "from"},
  ],
  "trainNumber": number,
  "fromCode": "SC",
  "toCode": "SBC",
  "runDays": runs,
  "trainType": type,
};

const _daily = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];

final _trains = [
  _train("Rajdhani Express", "22692", "Rajdhani", "Secunderabad", "5:25 PM", "Bengaluru City", "5:20 AM", 715, [
    ("3A", 1925, "tap"),
    ("2A", 2610, "tap"),
    ("1A", 3240, "tap"),
  ], _daily),
  _train("Kacheguda Yelahanka Express", "17603", "Express", "Kacheguda", "9:05 PM", "Yelahanka", "9:30 AM", 745, [
    ("SL", 380, "tap"),
    ("3A", 1010, "tap"),
    ("2A", 1440, "tap"),
    ("1A", 2415, "tap"),
  ], _daily),
  _train("Garib Rath Express", "12735", "Superfast", "Secunderabad", "7:05 PM", "Yesvantpur", "7:05 AM", 720, [
    ("3A", 845, "tap"),
    ("CC", 610, "tap"),
  ], ["tue", "thu", "sat"]),
  _train("Mysuru Express", "17289", "Express", "Secunderabad", "10:05 PM", "Bengaluru City", "12:20 PM", 855, [
    ("SL", 405, "tap"),
    ("3A", 1080, "tap"),
    ("2A", 1540, "tap"),
    ("1A", 2580, "tap"),
  ], _daily),
];

Map<String, Object?> _flight(
  String airline,
  String code,
  String number,
  String dep,
  int depMinutes,
  String arr,
  int minutes,
  num price,
  List<(String, num)> sellers, {
  int stops = 0,
  String? via,
}) => {
  "id": "f$number",
  "provider": airline,
  "operatorName": "$airline $number",
  "transportType": "Flight",
  "vehicleType": "Economy",
  "departure": dep,
  "arrival": arr,
  "duration": "${minutes ~/ 60}h ${(minutes % 60).toString().padLeft(2, "0")}m",
  "price": price,
  "isGovernment": false,
  "isLive": true,
  "boardingPoints": [],
  "droppingPoints": [],
  "providerBookingUrl": "https://example.com/",
  "airline": airline,
  "airlineCode": code,
  "flightNumber": number,
  "stops": stops,
  "stopCities": via,
  "departureMinutes": depMinutes,
  "durationMinutes": minutes,
  "seller": sellers.first.$1,
  "sellers": [
    for (final s in sellers) {"name": s.$1, "price": s.$2, "url": "https://example.com/"},
  ],
  "foundRecently": true,
};

final _flights = [
  _flight("IndiGo", "6E", "6E 6127", "6:00 AM", 360, "7:15 AM", 75, 3120, [("MakeMyTrip", 3120), ("Goibibo", 3180), ("Cleartrip", 3200)]),
  _flight("Air India Express", "IX", "IX 2971", "7:10 AM", 430, "8:35 AM", 85, 3340, [("Goibibo", 3340), ("Aviasales", 3390)]),
  _flight("Akasa Air", "QP", "QP 1342", "8:40 AM", 520, "9:45 AM", 65, 3890, [("Cleartrip", 3890), ("Trip.com", 3950)]),
  _flight("Air India", "AI", "AI 2752", "1:30 PM", 810, "6:10 PM", 280, 4650, [("EaseMyTrip", 4650)], stops: 1, via: "MAA"),
];

void main() {
  final q = Uri.base.queryParameters;
  final mode = TravelMode.values.firstWhere(
    (m) => m.name == q["mode"],
    orElse: () => TravelMode.train,
  );
  final now = DateTime.now();
  final date = DateTime(now.year, now.month, now.day).add(const Duration(days: 12));
  String day(int add) => date.add(Duration(days: add)).toIso8601String().substring(0, 10);

  // ignore: invalid_use_of_visible_for_testing_member
  TransportService.httpClient = MockClient((request) async {
    final path = request.url.path;

    if (path.endsWith("/api/transport/train-fares")) {
      const sample = {"3A": 1010, "2A": 1440, "1A": 2415, "CC": 610};
      return http.Response(
        jsonEncode([
          for (final code in (request.url.queryParameters["classes"] ?? "").split(","))
            if (sample[code] != null) {"code": code, "fare": sample[code], "live": true}
            else {"code": code, "missing": true},
        ]),
        200,
      );
    }

    if (path.endsWith("/api/transport/days")) {
      return http.Response(
        jsonEncode([
          for (final (add, price) in [(-3, 3480), (-2, 3210), (-1, 2990), (0, 3120), (1, 3350), (2, 4210), (3, 4560)])
            {"date": day(add), "price": price},
        ]),
        200,
      );
    }

    final train = request.url.queryParameters["transportType"] == "Train";
    final noTrains = q["trains"] == "0";

    return http.Response(
      jsonEncode(train ? (noTrains ? [] : _trains) : _flights),
      200,
      headers: {
        "content-type": "application/json; charset=utf-8",
        "x-fare-status": train && noTrains ? "unavailable" : "live",
        "x-fare-from": train ? "code=SC&name=Secunderabad" : "code=HYD&name=Hyderabad",
        "x-fare-to": train ? "code=SBC&name=Bengaluru City" : "code=BLR&name=Bengaluru",
      },
    );
  });

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: q["dark"] == "1" ? ThemeMode.dark : ThemeMode.light,
      home: TravelCompareScreen(
        fromCity: "Hyderabad",
        destination: "Bengaluru",
        departureDate: date,
        initialMode: mode,
      ),
    ),
  );
}
