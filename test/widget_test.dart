import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripconnect/main.dart';
import 'package:tripconnect/models/trip_plan.dart';
import 'package:tripconnect/screens/auth/login_screen.dart';
import 'package:tripconnect/screens/auth/user_details_screen.dart';
import 'package:tripconnect/screens/home/home_screen.dart';
import 'package:tripconnect/screens/onboarding/onboarding_screen.dart';
import 'package:tripconnect/screens/planner/trip_planner_screen.dart';
import 'package:tripconnect/screens/trip_results_screen.dart';

TripPlan buildPlan() {
  return TripPlan(
    fromCity: "Hyderabad",
    destination: "Goa",
    budget: "20000",
    departureDate: DateTime(2026, 9, 10),
    returnDate: DateTime(2026, 9, 14),
    tripType: "Friends",
    adults: 2,
    children: 1,
    infants: 0,
    stayPreference: "Budget Hotel",
    transportPreference: "Train",
    foodPreference: "Veg",
    interests: const ["🏖 Beaches"],
  );
}

void main() {
  testWidgets("splash screen hands over to onboarding", (tester) async {
    await tester.pumpWidget(const TripConnect());

    expect(find.text("TripConnect"), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text("Find Travel Partners"), findsOneWidget);
  });

  testWidgets("results screen shows the plan, itinerary and CTA", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: TripResultsScreen(plan: buildPlan())),
    );

    expect(find.text("Goa"), findsWidgets);
    expect(find.text("5 Days"), findsOneWidget);
    expect(find.text("2 Adults, 1 Child"), findsOneWidget);

    // Budget breakdown: 30 / 50 / 15 percent, with the rest for activities.
    expect(find.text("₹6,000"), findsOneWidget);
    expect(find.text("₹10,000"), findsOneWidget);
    expect(find.text("₹3,000"), findsOneWidget);
    expect(find.text("₹1,000"), findsOneWidget);
    expect(find.text("₹20,000"), findsOneWidget);

    expect(find.text("🗺 Your Itinerary"), findsOneWidget);
    expect(find.text("Arrival in Goa"), findsOneWidget);
    expect(find.text("Departure day"), findsOneWidget);

    expect(find.text("Book This Trip"), findsOneWidget);
    await tester.ensureVisible(find.text("Book This Trip"));
  });

  testWidgets("booking asks for confirmation before saving the trip", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: TripResultsScreen(plan: buildPlan())),
    );

    await tester.ensureVisible(find.text("Book This Trip"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Book This Trip"));
    await tester.pumpAndSettle();

    expect(find.text("Confirm this trip?"), findsOneWidget);

    await tester.tap(find.text("Confirm"));
    await tester.pumpAndSettle();

    expect(find.textContaining("nothing has been charged"), findsOneWidget);
  });

  testWidgets("planner refuses to generate a trip with missing fields", (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: TripPlannerScreen()));

    await tester.ensureVisible(find.text("Generate AI Trip"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Generate AI Trip"));
    await tester.pump();

    expect(
      find.text("Please choose the city you are travelling from."),
      findsOneWidget,
    );
  });

  testWidgets("planner pre-fills a destination opened from the home screen", (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: TripPlannerScreen(initialDestination: "Manali")),
    );

    expect(find.text("Manali"), findsOneWidget);
  });

  testWidgets("planner keeps a custom destination that isn't in the list", (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TripPlannerScreen(initialDestination: "Pondicherry"),
      ),
    );

    expect(find.text("Custom Destination"), findsOneWidget);
    expect(find.widgetWithText(TextField, "Enter Destination"), findsOneWidget);
  });

  testWidgets("home tabs show one app bar, titled for the current tab", (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));

    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text("TripConnect"), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_circle));
    await tester.pumpAndSettle();

    // The planner leaves its own app bar off while embedded, so the home
    // screen's bar is still the only one.
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text("AI Trip Planner"), findsOneWidget);
  });

  testWidgets("a half-filled planner survives a trip to another tab", (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));

    await tester.tap(find.byIcon(Icons.add_circle));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, "Budget"), "12000");
    await tester.pump();

    await tester.tap(find.byIcon(Icons.home));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_circle));
    await tester.pumpAndSettle();

    expect(find.text("12000"), findsOneWidget);
  });

  testWidgets("signing in leaves nothing to go back to", (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    await tester.enterText(find.byType(TextField), "9876543210");
    await tester.tap(find.text("Continue"));
    await tester.pumpAndSettle();

    expect(find.textContaining("+91 9876543210"), findsOneWidget);

    await tester.enterText(find.byType(TextField), "123456");
    await tester.tap(find.widgetWithText(ElevatedButton, "Verify OTP"));
    await tester.pumpAndSettle();

    expect(find.text("Tell us about you"), findsOneWidget);
    expect(find.text("Verified as +91 9876543210"), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, "Full Name"),
      "Asha",
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, "Email"),
      "asha@example.com",
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, "Home City"),
      "Hyderabad",
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Female").last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.widgetWithText(ElevatedButton, "Continue"));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, "Continue"));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);

    final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
    expect(navigator.canPop(), isFalse);
  });

  testWidgets("the details form refuses to continue while it is empty", (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: UserDetailsScreen(phoneNumber: "+91 9876543210")),
    );

    await tester.ensureVisible(find.widgetWithText(ElevatedButton, "Continue"));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, "Continue"));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsNothing);
    expect(find.text("Please enter your name"), findsOneWidget);
    expect(find.text("Please select an option"), findsOneWidget);
  });
}
