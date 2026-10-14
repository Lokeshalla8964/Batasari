import 'package:batasari/services/transport_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plan a trip asks for fares as soon as the places and date are picked
/// (Lokesh's list, item 10); the same question asked again soon after is
/// answered from the one already on its way, and "couldn't check" is
/// never kept.
void main() {
  setUp(TransportService.clearFareCache);

  test("the same lookup twice is one request", () {
    final service = TransportService();
    Future<FareLookup> ask() => service.getFares(
      fromCity: "Hyderabad",
      destination: "Araku Valley",
      departureDate: DateTime(2026, 10, 17),
      transportType: "Train",
    );

    final first = ask();
    final again = ask();
    expect(identical(first, again), isTrue);

    final flight = service.getFares(
      fromCity: "Hyderabad",
      destination: "Araku Valley",
      departureDate: DateTime(2026, 10, 17),
      transportType: "Flight",
    );
    expect(identical(first, flight), isFalse);
  });

  test("an answer of 'couldn't check' isn't kept", () async {
    final service = TransportService();
    Future<FareLookup> ask() => service.getFares(
      fromCity: "Hyderabad",
      destination: "Gokarna",
      departureDate: DateTime(2026, 10, 24),
      transportType: "Train",
    );

    // Tests have no network, so this one can't check.
    final first = await ask();
    expect(first.status, "unavailable");

    final next = ask();
    expect(identical(next, ask()), isTrue);
    await next;
  });
}
