# TripConnect

A Flutter app for planning a trip around a budget: you tell it where you are
going, when, and how much you want to spend, and it lays out a day-by-day
itinerary, a budget breakdown, and suggestions for stay, transport, food and
activities.

## Screens

| Flow | Screens |
| --- | --- |
| Onboarding | Splash → 3 onboarding pages → Welcome |
| Auth | Login (mobile number) → OTP → Your Details |
| Main | Home (search + popular destinations), Explore, Create, Chat, Profile |
| Planning | AI Trip Planner → Trip Results |

Tapping a destination on the home screen opens the planner with that
destination pre-filled.

## How the trip is generated

There is no backend yet. `TripPlan` (`lib/models/trip_plan.dart`) holds what the
planner collected and derives the numbers from it — duration, traveller counts,
and a budget split of 30% transport / 50% stay / 15% food with the remainder for
activities, which always adds back up to the total.

`TripGenerator` (`lib/services/trip_generator.dart`) turns that plan into the
itinerary and the recommendations. It is local and deterministic: the same plan
always produces the same trip, and the activities for the middle days come from
the interests picked in the planner.

Auth is a stub too — the OTP screen accepts any 6 digits, "Continue with Google"
is not connected, and booking a trip only confirms the intent; nothing is
charged.

## Project layout

```
lib/
  main.dart            app entry + theme
  models/              TripPlan, ItineraryDay, Recommendation
  services/            TripGenerator
  screens/             splash, onboarding, auth, home, planner, results
  widgets/             cards used by the results screen
  utils/               date and rupee formatting
test/                  unit tests for the model/generator, widget tests for the flows
```

## Running it

```bash
flutter pub get
flutter run
```

## Checks

```bash
flutter analyze
flutter test
```
