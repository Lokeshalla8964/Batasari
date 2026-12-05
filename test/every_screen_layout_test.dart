// flutter test test/every_screen_layout_test.dart
//
// Every screen that opens on its own, on three kinds of phone, with the
// phone's own bars drawn over the app (edge-to-edge, as Android does
// since 1.0.17): nothing may overflow - Flutter's "overflowed by N
// pixels" stripes, cut-off text - and no button, link or text box that
// stays put may sit under the status bar or the navigation buttons.
//
// Lokesh, 14 Nov 2026: testers saw "pixels going out" and lines when
// the app opened. Signed out, with no network, so the lists are empty:
// what is checked is each screen's own frame - titles, buttons, empty
// states, forms - at the sizes and font settings real phones use.

import 'package:batasari/screens/auth/login_screen.dart';
import 'package:batasari/screens/auth/user_details_screen.dart';
import 'package:batasari/screens/bikers/bikers_screen.dart';
import 'package:batasari/screens/chat/connect_screen.dart';
import 'package:batasari/screens/chat/connections_screen.dart';
import 'package:batasari/screens/create/create_hub_screen.dart';
import 'package:batasari/screens/explore/category_screen.dart';
import 'package:batasari/screens/explore/companion_trip_detail_screen.dart';
import 'package:batasari/screens/explore/explore_screen.dart';
import 'package:batasari/screens/explore/open_trips_screen.dart';
import 'package:batasari/screens/explore/place_trips_screen.dart';
import 'package:batasari/screens/home/home_screen.dart';
import 'package:batasari/screens/memes/create_post_screen.dart';
import 'package:batasari/screens/memes/meme_feed_screen.dart';
import 'package:batasari/screens/memes/person_posts_screen.dart';
import 'package:batasari/screens/nearby/share_secret_place_screen.dart';
import 'package:batasari/screens/notifications/notifications_screen.dart';
import 'package:batasari/screens/onboarding/onboarding_screen.dart';
import 'package:batasari/screens/packages/my_package_bookings_screen.dart';
import 'package:batasari/screens/plan/plan_link_screen.dart';
import 'package:batasari/screens/planner/plan_trip_screen.dart';
import 'package:batasari/screens/premium/premium_checkout_screen.dart';
import 'package:batasari/screens/profile/blocked_people_screen.dart';
import 'package:batasari/screens/profile/community_guidelines_screen.dart';
import 'package:batasari/screens/profile/edit_profile_screen.dart';
import 'package:batasari/screens/profile/feedback_screen.dart';
import 'package:batasari/screens/profile/get_verified_screen.dart';
import 'package:batasari/screens/profile/help_support_screen.dart';
import 'package:batasari/screens/profile/invite_friends_screen.dart';
import 'package:batasari/screens/profile/my_trip_screen.dart';
import 'package:batasari/screens/profile/privacy_policy_screen.dart';
import 'package:batasari/screens/profile/privacy_security_screen.dart';
import 'package:batasari/screens/profile/profile_screen.dart';
import 'package:batasari/screens/profile/safe_mode_screen.dart';
import 'package:batasari/screens/profile/saved_travellers_screen.dart';
import 'package:batasari/screens/profile/settings_screen.dart';
import 'package:batasari/screens/profile/terms_conditions_screen.dart';
import 'package:batasari/screens/safety/safe_link_screen.dart';
import 'package:batasari/screens/safety/safety_screen.dart';
import 'package:batasari/screens/support/my_tickets_screen.dart';
import 'package:batasari/screens/support/support_chat_screen.dart';
import 'package:batasari/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A phone to try each screen on: its size in dp, the font size the
/// person chose, and the phone's own bars over the app.
class Phone {
  const Phone(this.name, this.width, this.height, this.textScale, this.top, this.bottom);

  final String name;
  final double width;
  final double height;
  final double textScale;

  /// The status bar.
  final double top;

  /// The navigation buttons (48) or the gesture line (24).
  final double bottom;
}

const phones = [
  Phone("small phone, big text, 3 buttons", 320, 640, 1.3, 24, 48),
  Phone("common phone, normal text, 3 buttons", 360, 780, 1.0, 28, 48),
  Phone("large phone, largest text, gestures", 412, 915, 1.6, 40, 24),
  // Android 14 and newer allow text up to 200%.
  Phone("common phone, 200% text (Android 14+), 3 buttons", 360, 780, 2.0, 28, 48),
];

/// Every screen that opens without a trip, squad or person picked first.
final screens = <String, Widget Function()>{
  "Login": () => const LoginScreen(),
  "Your details": () => const UserDetailsScreen(),
  "Bikers": () => const BikersScreen(),
  // A tab only: under Home's own top bar, as in the app.
  "Chats": () => const HomeScreen(initialTab: 4),
  "Connect": () => const ConnectScreen(),
  "Connections": () => const ConnectionsScreen(),
  "Create": () => const CreateHubScreen(),
  "Category": () => const CategoryScreen(categoryName: "Beaches"),
  "Trip detail": () => const CompanionTripDetailScreen(tripId: "00000000-0000-4000-8000-000000000000"),
  "Explore": () => const ExploreScreen(),
  "Open trips": () => const OpenTripsScreen(),
  "Trips to a place": () => const PlaceTripsScreen(place: "Goa"),
  "Home": () => const HomeScreen(),
  "New post": () => const CreatePostScreen(),
  "Posts feed": () => const MemeFeedScreen(),
  "Someone's posts": () => const PersonPostsScreen(userId: "00000000-0000-4000-8000-000000000001", name: "Asha"),
  "Share a secret place": () => const ShareSecretPlaceScreen(),
  "Notifications": () => const NotificationsScreen(),
  "Onboarding": () => const OnboardingScreen(),
  "My package bookings": () => const MyPackageBookingsScreen(),
  "Plan link": () => const PlanLinkScreen(code: "ABC123"),
  "Plan a trip": () => const PlanTripScreen(),
  "Premium checkout": () => const PremiumCheckoutScreen(),
  "Blocked people": () => const BlockedPeopleScreen(),
  "Community guidelines": () => const CommunityGuidelinesScreen(),
  "Edit profile": () => const EditProfileScreen(),
  "Feedback": () => const FeedbackScreen(),
  "Get verified": () => const GetVerifiedScreen(alreadyVerified: false),
  "Help & support": () => const HelpSupportScreen(),
  "Invite friends": () => const InviteFriendsScreen(),
  "My trips": () => const MyTripsScreen(),
  "Privacy policy": () => const PrivacyPolicyScreen(),
  "Privacy & security": () => const PrivacySecurityScreen(),
  "Profile": () => const ProfileScreen(),
  "Safe mode": () => const SafeModeScreen(),
  "Saved travellers": () => const SavedTravellersScreen(),
  "Settings": () => const SettingsScreen(),
  "Terms": () => const TermsConditionsScreen(),
  "Family safety link": () => const SafeLinkScreen(token: "test-token"),
  "Safety": () => const SafetyScreen(),
  "My tickets": () => const MyTicketsScreen(),
  "Laddu": () => const SupportChatScreen(),
};

/// Things a person taps or types in.
final _tappable = find.byWidgetPredicate(
  (w) =>
      w is ButtonStyleButton ||
      w is IconButton ||
      w is FloatingActionButton ||
      w is TextField ||
      w is Checkbox ||
      w is Switch,
);

Future<List<String>> _check(WidgetTester tester, String name, Widget Function() build, Phone phone) async {
  final problems = <String>[];

  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = Size(phone.width * 3, phone.height * 3);
  tester.view.padding = FakeViewPadding(top: phone.top * 3, bottom: phone.bottom * 3);
  tester.view.viewPadding = FakeViewPadding(top: phone.top * 3, bottom: phone.bottom * 3);
  tester.platformDispatcher.textScaleFactorTestValue = phone.textScale;

  final errors = <String>[];
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    final text = details.exceptionAsString();
    if (text.contains("overflowed") || text.contains("OVERFLOWING")) {
      // Where in the app's code the widget that overflowed was made.
      final where = RegExp(r"lib/[\w/]+\.dart:\d+").firstMatch(details.toString())?.group(0);
      errors.add("${text.split("\n").first}${where == null ? "" : " ($where)"}");
    }
  };

  try {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: build()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 700));
  } catch (e) {
    problems.add("didn't open: ${e.toString().split("\n").first}");
  }

  // Buttons and boxes that don't scroll away must be clear of the bars.
  for (final element in _tappable.evaluate()) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize || !box.attached) continue;
    if (Scrollable.maybeOf(element) != null) continue;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.width <= 0 || rect.height <= 0) continue;
    if (rect.bottom > phone.height - phone.bottom + 1) {
      problems.add("${element.widget.runtimeType} under the navigation buttons (bottom at ${rect.bottom.round()} of ${phone.height.round()})");
    } else if (rect.top < phone.top - 1 && rect.bottom > 0) {
      problems.add("${element.widget.runtimeType} under the status bar (top at ${rect.top.round()})");
    }
  }

  FlutterError.onError = previous;
  problems.addAll(errors.toSet().map((e) => "overflow: $e"));

  // Close the screen and let its timers finish before the next one.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
  return problems;
}

/// The app's own fonts, so text is as wide as on a phone - the test
/// font draws every letter as a square, wider than any real font.
Future<void> _loadFonts() async {
  const families = {
    "General Sans": [
      "assets/fonts/GeneralSans-Regular.ttf",
      "assets/fonts/GeneralSans-Medium.ttf",
      "assets/fonts/GeneralSans-Semibold.ttf",
      "assets/fonts/GeneralSans-Bold.ttf",
    ],
    "Batasari Display": [
      "assets/fonts/BatasariDisplay-Bold.ttf",
      "assets/fonts/BatasariDisplay-SemiBoldItalic.ttf",
      "assets/fonts/BatasariDisplay-BoldItalic.ttf",
    ],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final asset in entry.value) {
      loader.addFont(rootBundle.load(asset));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: "https://test.invalid", publishableKey: "test-publishable-key");
  });

  for (final phone in phones) {
    for (final entry in screens.entries) {
      testWidgets("${entry.key} on a ${phone.name}", (tester) async {
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final problems = await _check(tester, entry.key, entry.value, phone);
        expect(problems, isEmpty, reason: "${entry.key} on a ${phone.name}:\n  ${problems.join("\n  ")}");
      });
    }
  }
}
