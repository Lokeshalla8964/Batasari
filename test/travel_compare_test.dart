import 'dart:convert';

import 'package:batasari/screens/transport/travel_compare_screen.dart';
import 'package:batasari/services/transport_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Every way to make a journey, side by side (Lokesh, 25 Oct 2026): every
// train with each class's fare, every flight with every site selling it,
// each day's cheapest flight, and the bus sites.

Map<String, Object?> _train(
  String name,
  String number,
  String dep,
  String arr,
  int minutes,
  List<(String, num, bool)> classes, {
  List<String> runDays = const ["mon", "tue", "wed", "thu", "fri", "sat", "sun"],
}) => {
  "id": "t$number",
  "provider": "Indian Railways",
  "operatorName": "$name ($number)",
  "transportType": "Train",
  "vehicleType": classes.first.$1,
  "departure": dep,
  "arrival": arr,
  "duration": "${minutes ~/ 60}h ${minutes % 60}m",
  "durationMinutes": minutes,
  "price": classes.first.$2,
  "isGovernment": true,
  "isLive": true,
  "boardingPoints": [
    {"id": "a", "name": "Secunderabad", "time": dep},
  ],
  "droppingPoints": [
    {"id": "b", "name": "Bengaluru City", "time": arr},
  ],
  "classes": [
    for (final c in classes) {"code": c.$1, "fare": c.$2, "live": c.$3},
  ],
  "runDays": runDays,
  "trainType": "Express",
};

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
}) => {
  "id": "f$number",
  "provider": airline,
  "operatorName": "$airline $number",
  "transportType": "Flight",
  "vehicleType": "Economy",
  "departure": dep,
  "arrival": arr,
  "duration": "${minutes ~/ 60}h ${minutes % 60}m",
  "price": price,
  "isGovernment": false,
  "isLive": true,
  "boardingPoints": [],
  "droppingPoints": [],
  "providerBookingUrl": "https://example.com/$number",
  "airline": airline,
  "airlineCode": code,
  "flightNumber": number,
  "stops": stops,
  "departureMinutes": depMinutes,
  "durationMinutes": minutes,
  "seller": sellers.first.$1,
  "sellers": [
    for (final s in sellers) {"name": s.$1, "price": s.$2, "url": "https://example.com/${s.$1}"},
  ],
};

final _trains = [
  _train("Rajdhani Express", "22692", "5:25 PM", "5:20 AM", 715, [
    ("3A", 1925, true),
    ("2A", 2610, false),
  ]),
  _train("Kacheguda Express", "17603", "9:05 PM", "9:30 AM", 745, [
    ("SL", 380, true),
    ("3A", 1010, false),
  ]),
];

final _flights = [
  _flight("Air India", "AI", "AI 2752", "1:30 PM", 810, "6:10 PM", 280, 4650, [("EaseMyTrip", 4650)], stops: 1),
  _flight("IndiGo", "6E", "6E 6127", "6:00 AM", 360, "7:15 AM", 75, 3120, [("Kiwi.com", 3120), ("Trip.com", 3340)]),
  _flight("Akasa Air", "QP", "QP 1342", "8:40 AM", 520, "9:45 AM", 65, 3890, [("Cleartrip", 3890)]),
];

/// The server, as far as this screen asks it: trains, flights, each
/// day's cheapest flight. [asked] keeps every address.
MockClient _server({
  List<Map<String, Object?>>? trains,
  List<Map<String, Object?>>? flights,
  Map<String, num> days = const {},
  List<Uri>? asked,
}) {
  return MockClient((request) async {
    asked?.add(request.url);
    final q = request.url.queryParameters;

    if (request.url.path.endsWith("/api/transport/train-fares")) {
      return http.Response(
        jsonEncode([
          for (final code in (q["classes"] ?? "").split(","))
            if (code == "2A") {"code": "2A", "fare": 2610, "live": true}
            else if (code == "1A") {"code": "1A", "missing": true},
        ]),
        200,
      );
    }

    if (request.url.path.endsWith("/api/transport/days")) {
      return http.Response(
        jsonEncode([
          for (final e in days.entries) {"date": e.key, "price": e.value},
        ]),
        200,
      );
    }

    if (request.url.path.endsWith("/api/transport")) {
      final list = q["transportType"] == "Train" ? trains : flights;

      return http.Response(
        jsonEncode(list ?? []),
        200,
        headers: {
          "x-fare-status": list == null || list.isEmpty ? "unavailable" : "live",
          "x-fare-from": "code=${q["transportType"] == "Train" ? "SC" : "HYD"}&name=Hyderabad",
          "x-fare-to": "code=${q["transportType"] == "Train" ? "SBC" : "BLR"}&name=Bengaluru",
        },
      );
    }

    return http.Response("not found", 404);
  });
}

Widget _host(Widget child) => MaterialApp(home: child);

DateTime get _inTenDays {
  final now = DateTime.now();

  return DateTime(now.year, now.month, now.day).add(const Duration(days: 10));
}

Future<void> _open(
  WidgetTester tester, {
  TravelMode mode = TravelMode.train,
  String to = "Bengaluru",
  DateTime? date,
  int travellers = 1,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    _host(
      TravelCompareScreen(
        fromCity: "Hyderabad",
        destination: to,
        departureDate: date ?? _inTenDays,
        travellers: travellers,
        initialMode: mode,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(TransportService.clearFareCache);

  testWidgets("trains: every train, each class's fare, the cheapest marked", (tester) async {
    TransportService.httpClient = _server(trains: _trains, flights: _flights);

    await _open(tester);

    expect(find.text("from ₹380"), findsOneWidget, reason: "the Train tab's lowest fare");
    expect(find.text("from ₹3,120"), findsOneWidget, reason: "the Flight tab's");
    expect(find.text("Rajdhani Express  22692"), findsOneWidget);
    expect(find.text("Kacheguda Express  17603"), findsOneWidget);
    expect(find.text("₹1,925"), findsOneWidget);
    expect(find.text("₹2,610"), findsOneWidget);
    expect(find.text("CHEAPEST"), findsOneWidget);
    expect(find.text("FASTEST"), findsOneWidget);
    expect(find.text("Runs daily"), findsNWidgets(2));

    await tester.scrollUntilVisible(
      find.textContaining("official fare chart"),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining("official fare chart"), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text("Fastest"),
      -300,
      scrollable: find.byType(Scrollable).first,
    );

    // Cheapest first: Kacheguda (₹380) above Rajdhani (₹1,925).
    final kacheguda = tester.getTopLeft(find.text("Kacheguda Express  17603")).dy;
    final rajdhani = tester.getTopLeft(find.text("Rajdhani Express  22692")).dy;
    expect(kacheguda, lessThan(rajdhani));

    // Fastest first: Rajdhani (11h 55m) above Kacheguda (12h 25m).
    await tester.tap(find.text("Fastest"));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text("Rajdhani Express  22692")).dy,
      lessThan(tester.getTopLeft(find.text("Kacheguda Express  17603")).dy),
    );
  });

  testWidgets("a class not priced yet: a tap asks, and one the train hasn't got goes", (tester) async {
    final asked = <Uri>[];
    final rajdhani = _train("Rajdhani Express", "22692", "5:25 PM", "5:20 AM", 715, [("3A", 1925, true)])
      ..["classes"] = [
        {"code": "3A", "fare": 1925, "live": true},
        {"code": "2A", "fare": null},
        {"code": "1A", "fare": null},
      ]
      ..["trainNumber"] = "22692"
      ..["fromCode"] = "SC"
      ..["toCode"] = "SBC";

    TransportService.httpClient = _server(trains: [rajdhani], flights: _flights, asked: asked);

    await _open(tester);

    expect(asked.where((u) => u.path.endsWith("/api/transport")).every(
      (u) => u.queryParameters["transportType"] != "Train" || u.queryParameters["all"] == "1",
    ), isTrue, reason: "the compare screen asks for every train");
    expect(find.text("tap for fare"), findsNWidgets(2));

    // One tap, one class: RailRadar's free plan is 100 lookups a month.
    await tester.tap(find.text("tap for fare").first);
    await tester.pumpAndSettle();

    final tap = asked.lastWhere((u) => u.path.endsWith("/api/transport/train-fares"));
    expect(tap.queryParameters["train"], "22692");
    expect(tap.queryParameters["from"], "SC");
    expect(tap.queryParameters["classes"], "2A");
    expect(find.text("₹2,610"), findsOneWidget);
    expect(find.text("tap for fare"), findsOneWidget, reason: "1A not asked yet");

    await tester.tap(find.text("tap for fare"));
    await tester.pumpAndSettle();

    expect(find.text("1A"), findsNothing, reason: "it hasn't got one");
    expect(find.text("Rajdhani Express has no 1A."), findsOneWidget);
  });

  testWidgets("no trains listed: IRCTC instead, never an empty screen", (tester) async {
    TransportService.httpClient = _server(trains: [], flights: _flights);

    await _open(tester);

    expect(find.text("Every train, on these sites"), findsOneWidget);
    expect(find.text("Train sites"), findsOneWidget, reason: "the Train tab's line");
    expect(find.text("ixigo"), findsOneWidget);
    expect(find.text("ConfirmTkt"), findsOneWidget);
    expect(find.text("RailYatri"), findsOneWidget);
    expect(find.text("erail"), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text("IRCTC"),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("IRCTC"), findsOneWidget);
  });

  testWidgets("flights: every flight once, its sites, best value and fastest", (tester) async {
    TransportService.httpClient = _server(trains: _trains, flights: _flights);

    await _open(tester, mode: TravelMode.flight, travellers: 2);

    expect(find.text("IndiGo"), findsOneWidget);
    expect(find.text("Akasa Air"), findsOneWidget);
    expect(find.text("Air India"), findsOneWidget);
    expect(find.text("via Kiwi.com"), findsOneWidget);
    expect(find.text(" · 1 more"), findsOneWidget);
    expect(find.text("BEST VALUE"), findsOneWidget);
    expect(find.text("FASTEST"), findsOneWidget);
    expect(find.text("1 stop"), findsOneWidget);
    expect(find.text("₹6,240 for 2"), findsOneWidget, reason: "two travellers");

    // The other sites selling it.
    await tester.tap(find.text(" · 1 more"));
    await tester.pumpAndSettle();
    expect(find.text("Sites selling 6E 6127"), findsOneWidget);
    expect(find.text("Trip.com"), findsOneWidget);
    Navigator.of(tester.element(find.text("Trip.com"))).pop();
    await tester.pumpAndSettle();

    // Below the list: every airline, on Google Flights, ixigo and
    // Skyscanner.
    await tester.scrollUntilVisible(
      find.text("Skyscanner"),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("Skyscanner"), findsOneWidget);
    expect(find.text("ixigo"), findsOneWidget);
    expect(find.text("Google Flights"), findsOneWidget);
  });

  test("Skyscanner's link: lower-case airports, the date as yymmdd", () {
    expect(
      skyscannerSearchUrl("HYD", "BLR", DateTime(2026, 11, 5)),
      "https://www.skyscanner.co.in/transport/flights/hyd/blr/261105/"
      "?adultsv2=1&cabinclass=economy&rtn=0",
    );
  });

  testWidgets("each day's cheapest flight: a strip of days; a tap asks for that day", (tester) async {
    final date = _inTenDays;
    String day(int add) => date.add(Duration(days: add)).toIso8601String().substring(0, 10);
    final asked = <Uri>[];

    TransportService.httpClient = _server(
      trains: _trains,
      flights: _flights,
      days: {day(-1): 2990, day(0): 3120, day(1): 3480},
      asked: asked,
    );

    await _open(tester, mode: TravelMode.flight, date: date);

    expect(find.text("₹2,990"), findsOneWidget);
    expect(find.text("LOWEST"), findsOneWidget);

    asked.clear();
    await tester.tap(find.text("₹2,990"));
    await tester.pumpAndSettle();

    expect(
      asked.where((u) => u.path.endsWith("/api/transport")).map((u) => u.queryParameters["departureDate"]).toSet(),
      {day(-1)},
    );
  });

  testWidgets("buses: the booking sites with the route filled in, no made-up fares", (tester) async {
    TransportService.httpClient = _server(trains: _trains, flights: _flights);

    await _open(tester, mode: TravelMode.bus, to: "Tirupati");

    expect(find.text("Every bus, on their sites"), findsOneWidget);
    expect(find.text("AbhiBus"), findsOneWidget);
    expect(find.text("ALL BUSES"), findsOneWidget);
    expect(find.textContaining("No made-up prices"), findsOneWidget);
  });
}
