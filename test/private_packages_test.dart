import 'package:batasari/screens/packages/my_package_bookings_screen.dart';
import 'package:batasari/screens/packages/package_detail_screen.dart';
import 'package:batasari/services/package_service.dart';
import 'package:batasari/widgets/package_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Private packages (Lokesh, 1 Nov 2026): tour operators sell whole
/// trips, travellers book and pay in the app, and the operator's phone
/// and email appear only after payment.

const _row = <String, dynamic>{
  "id": "a0000000-0000-4000-8000-000000000001",
  "title": "Araku Valley, 3 days from Vizag",
  "destination": "Araku Valley",
  "from_city": "Visakhapatnam",
  "summary": "Valley views, Borra Caves and coffee estates",
  "description": "Day 1: pick-up from Vizag at 6 am.",
  "days": 3,
  "nights": 2,
  "price": "6500.00",
  "inclusions": ["AC car", "2 nights' stay", ""],
  "exclusions": ["Lunch"],
  "cancellation_policy": "Full refund up to 7 days before the trip.",
  "available_from": null,
  "available_to": null,
  "max_travellers": 6,
  "operator_name": "Araku Tours",
  "operator_city": "Visakhapatnam",
  "member_discount_percent": "2",
  "members_first_until": null,
};

Map<String, dynamic> _booking({
  String status = "paid",
  String? phone = "+914000000001",
  String? email = "hello@arakutours.example",
}) => {
  "id": "b1",
  "package_id": _row["id"],
  "package_title": "Araku Valley, 3 days from Vizag",
  "destination": "Araku Valley",
  "days": 3,
  "nights": 2,
  "travellers": 2,
  "total_amount": "13000.00",
  "travel_date": "2026-11-20",
  "status": status,
  "booked_at": "2026-11-01T13:00:00Z",
  "operator_name": "Araku Tours",
  "contact_phone": phone,
  "contact_email": email,
};

void main() {
  test("a package from the server: price per person, its length, tidy lists", () {
    final p = TripPackage.fromJson(_row);

    expect(p.price, 6500);
    expect(p.lengthLabel, "3 days · 2 nights");
    expect(p.inclusions, ["AC car", "2 nights' stay"]);
    expect(p.totalFor(3), 19500);
    expect(p.maxPerBooking, 6);
    expect(p.runsOnRequest, isTrue);
    expect(TripPackage.fromJson({..._row, "days": 1, "nights": null}).lengthLabel, "1 day");
  });

  test("start dates: from tomorrow, inside the operator's dates, at most a year out", () {
    final now = DateTime(2026, 11, 1, 15);
    final any = TripPackage.fromJson(_row);

    expect(any.firstStart(now), DateTime(2026, 11, 2));
    expect(any.lastStart(now), DateTime(2027, 11, 1));

    final season = TripPackage.fromJson({
      ..._row,
      "available_from": "2026-12-01",
      "available_to": "2027-02-28",
    });

    expect(season.firstStart(now), DateTime(2026, 12, 1));
    expect(season.lastStart(now), DateTime(2027, 2, 28));
    expect(season.bookableOn(now), isTrue);

    // Its last day is today: nobody can start it any more.
    expect(TripPackage.fromJson({..._row, "available_to": "2026-11-01"}).bookableOn(now), isFalse);
  });

  test("a booking: the operator's contact only once it's paid", () {
    final paid = PackageBooking.fromJson(_booking());

    expect(paid.isPaid, isTrue);
    expect(paid.statusLabel, "Paid");
    expect(paid.travelDate, DateTime(2026, 11, 20));
    expect(paid.totalAmount, 13000);

    final waiting = PackageBooking.fromJson(_booking(status: "pending", phone: null, email: null));

    expect(waiting.isPaid, isFalse);
    expect(waiting.statusLabel, "Waiting for payment");
    expect(waiting.contactPhone, isNull);
  });

  test("a day reads the same everywhere", () {
    expect(packageDayLabel(DateTime(2026, 11, 20)), "Fri 20 Nov 2026");
  });

  test("Premium: 2% off, and a new package members see first", () {
    final p = TripPackage.fromJson(_row);

    expect(p.memberDiscountPercent, 2);
    expect(p.memberSaving(2), 260);
    expect(p.isMembersFirst(DateTime(2026, 11, 1)), isFalse);

    final fresh = TripPackage.fromJson({
      ..._row,
      "members_first_until": "2026-11-02T10:00:00Z",
    });

    expect(fresh.isMembersFirst(DateTime.utc(2026, 11, 1, 12)), isTrue);
    expect(fresh.isMembersFirst(DateTime.utc(2026, 11, 2, 11)), isFalse);
    expect(
      PackageBooking.fromJson({..._booking(), "discount_amount": "260.00"}).discountAmount,
      260,
    );
  });

  testWidgets("a member sees the saving and pays less", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: PackageDetailScreen(
          package: TripPackage.fromJson(_row),
          today: DateTime(2026, 11, 1),
          member: true,
        ),
      ),
    );
    await t.pump();

    expect(find.text("Premium: you save ₹130 (2% off)"), findsOneWidget);
    expect(find.text("₹6,370"), findsOneWidget);
  });

  testWidgets("everyone else is told members pay less", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: PackageDetailScreen(
          package: TripPackage.fromJson(_row),
          today: DateTime(2026, 11, 1),
          member: false,
        ),
      ),
    );
    await t.pump();

    expect(find.text("Premium members pay 2% less on this package"), findsOneWidget);
    expect(find.text("₹6,500"), findsOneWidget);
  });

  testWidgets("a booking shows what Premium saved", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: MyPackageBookingsScreen(
          load: () async => [
            PackageBooking.fromJson({..._booking(), "discount_amount": "260.00"}),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text("Premium saved you ₹260"), findsOneWidget);
  });

  testWidgets("a card: the trip, who runs it, the price per person - no phone", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PackageCard(package: TripPackage.fromJson(_row))),
      ),
    );

    expect(find.text("Araku Valley, 3 days from Vizag"), findsOneWidget);
    expect(find.text("by Araku Tours"), findsOneWidget);
    expect(find.text("Araku Valley · 3 days · 2 nights"), findsOneWidget);
    expect(find.textContaining("₹6,500"), findsOneWidget);
    expect(find.textContaining("+91"), findsNothing);
  });

  testWidgets("the package page: the policy, when contact comes, and no phone number", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: PackageDetailScreen(
          package: TripPackage.fromJson(_row),
          today: DateTime(2026, 11, 1),
        ),
      ),
    );
    await t.pump();

    expect(find.text("Araku Valley, 3 days from Vizag"), findsOneWidget);
    expect(find.text("by Araku Tours"), findsOneWidget);
    expect(find.text("₹6,500 per person"), findsOneWidget);
    expect(find.text("Any day you choose"), findsOneWidget);

    await t.scrollUntilVisible(find.text("Book this trip"), 300, scrollable: find.byType(Scrollable).first);

    expect(find.textContaining("Full refund up to 7 days"), findsOneWidget);
    expect(find.text("Contact details after you pay"), findsOneWidget);
    expect(find.textContaining("+91"), findsNothing);
    expect(find.textContaining("@"), findsNothing);

    // No date yet: the button asks for one rather than taking money.
    expect(find.text("Choose a date"), findsOneWidget);
    expect(find.text("₹6,500"), findsOneWidget);
  });

  testWidgets("more travellers, a bigger total; a date, then Pay", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: PackageDetailScreen(
          package: TripPackage.fromJson(_row),
          today: DateTime(2026, 11, 1),
        ),
      ),
    );
    await t.pump();
    await t.ensureVisible(find.byIcon(Icons.add));
    await t.pumpAndSettle();

    await t.tap(find.byIcon(Icons.add));
    await t.pump();

    expect(find.text("₹13,000"), findsOneWidget);
    expect(find.text("for 2 travellers"), findsOneWidget);

    await t.tap(find.text("Choose a date"));
    await t.pumpAndSettle();
    await t.tap(find.text("OK"));
    await t.pumpAndSettle();

    expect(find.text("Pay ₹13,000"), findsOneWidget);
    expect(find.text("Mon 2 Nov 2026"), findsOneWidget);
  });

  testWidgets("your bookings: a paid one has the operator's phone and email; a waiting one doesn't", (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: MyPackageBookingsScreen(
          load: () async => [
            PackageBooking.fromJson(_booking()),
            PackageBooking.fromJson({
              ..._booking(status: "pending", phone: null, email: null),
              "id": "b2",
              "package_title": "Srisailam weekend",
              "travel_date": "2026-12-05",
            }),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text("+914000000001"), findsOneWidget);
    expect(find.text("hello@arakutours.example"), findsOneWidget);
    expect(find.text("Paid"), findsOneWidget);
    expect(find.textContaining("Starts Fri 20 Nov 2026"), findsOneWidget);
    expect(find.text("Srisailam weekend"), findsOneWidget);
    expect(find.text("Contact details appear once the payment is confirmed."), findsOneWidget);
  });

  testWidgets("no bookings yet, and a failed load, each say so", (t) async {
    await t.pumpWidget(MaterialApp(home: MyPackageBookingsScreen(load: () async => [])));
    await t.pumpAndSettle();
    expect(find.text("No package bookings yet"), findsOneWidget);

    await t.pumpWidget(MaterialApp(home: MyPackageBookingsScreen(key: UniqueKey(), load: () async => null)));
    await t.pumpAndSettle();
    expect(find.text("Couldn't load your bookings"), findsOneWidget);
  });
}
