import 'package:flutter/material.dart';
import '../../routing/app_routes.dart';
import 'home_page.dart';
import '../explore/explore_screen.dart';
import '../planner/trip_planner_screen.dart';
import '../chat/chat_screen.dart';
import '../chat/connect_screen.dart';
import '../premium/premium_upsell_dialog.dart';
import '../profile/profile_screen.dart';
import '../../services/auth_service.dart';
import '../../services/premium_upsell_service.dart';
import '../../widgets/user_avatar.dart';
import '../../theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  /// True only when this screen was just reached via a fresh
  /// sign-in (see otp_screen.dart) - not on a cold-start session
  /// restore via SplashScreen, which always leaves this false. Drives
  /// the one-time premium upsell popup below.
  final bool justLoggedIn;

  /// Which bottom-navigation tab to open on. Non-zero only when the
  /// app was opened at a tab's own URL - see AppRoutes.
  final int initialTab;

  const HomeScreen({
    super.key,
    this.justLoggedIn = false,
    this.initialTab = 0,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _selectedIndex = widget.initialTab;

  @override
  void initState() {
    super.initState();

    // Someone who opened /explore directly is looking at Explore, but
    // the address bar was only right by accident until the first tab
    // tap. Stating it here keeps the two in step from the first frame.
    AppRoutes.syncBrowserUrl(AppRoutes.tabPaths[_selectedIndex]);

    // Loads the user's photo into AuthService.avatarUrl once, here at
    // the app's entry point, so every avatar in the app has it without
    // each screen fetching the profile row itself.
    AuthService.refreshAvatar();

    if (widget.justLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeShowPremiumUpsell(),
      );
    }
  }

  /// How long after landing on Home the upsell waits before appearing.
  ///
  /// Deliberately not immediate: a dialog thrown up the instant a user
  /// finishes signing in blocks them from the app before they have
  /// seen any of it, which reads as a paywall rather than an offer.
  /// Letting them land, look around, and only then offering premium
  /// means the pitch lands on someone who has actually seen what they
  /// would be paying to improve.
  static const Duration _upsellDelay = Duration(seconds: 45);

  Future<void> _maybeShowPremiumUpsell() async {
    if (await PremiumUpsellService.hasShown()) {
      return;
    }

    await Future<void>.delayed(_upsellDelay);

    // They may have signed out, been navigated away, or closed the app
    // during the wait.
    if (!mounted) {
      return;
    }

    // Marked shown regardless of what happens below, so a later
    // failure (or the user already being premium) can't cause a
    // repeat prompt on a future login.
    await PremiumUpsellService.markShown();

    if (await AuthService.isPremium()) {
      return;
    }

    if (!mounted) {
      return;
    }

    PremiumUpsellDialog.show(context);
  }

  late final List<Widget> _pages = [
    HomePage(
      onOpenExplore: () {
        setState(() => _selectedIndex = 1);
        AppRoutes.syncBrowserUrl(AppRoutes.explore);
      },
    ),
    const ExploreScreen(),
    const ConnectScreen(),
    const TripPlannerScreen(),
    const ChatScreen(),
  ];

  // ============================================================
  // BACK BUTTON HANDLING
  // ============================================================

  void _handleBack() {
    // Only reached when canPop is false, i.e. the user is not on the
    // Home tab - so send them to Home.
    //
    // This used to fall through to Navigator.pop() on the Home tab,
    // which popped Home off the stack and revealed the login screen.
    // Home is now the only route, so the system handles back there.
    if (_selectedIndex != 0) {
      setState(() {
        _selectedIndex = 0;
      });

      AppRoutes.syncBrowserUrl(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }

        _handleBack();
      },

      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),

        appBar: _selectedIndex == 0 ? null : AppBar(
          elevation: 0,
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          centerTitle: true,

          title: const Text(
            "Batasari",
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppTheme.primary,
            ),
          ),

          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),

              child: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProfileScreen()),
                  );
                },

                // Was a generic person icon, so the same user looked
                // different here than on the Home tab. Now both show
                // the real photo (or their initials).
                child: const UserAvatar(radius: 18),
              ),
            ),
          ],
        ),

        // ======================================================
        // CURRENT PAGE
        // ======================================================
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: _pages[_selectedIndex],
        ),

        // ======================================================
        // BOTTOM NAVIGATION
        // ======================================================
        bottomNavigationBar: NavigationBar(
          height: 70,
          selectedIndex: _selectedIndex,

          backgroundColor: Colors.white,
          indicatorColor: AppTheme.primaryTint,

          onDestinationSelected: (index) {
            setState(() {
              _selectedIndex = index;
            });

            // Keeps the address bar honest about which tab is open,
            // so a copied URL opens where the person was.
            AppRoutes.syncBrowserUrl(AppRoutes.tabPaths[index]);
          },

          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: "Home",
            ),

            NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore),
              label: "Explore",
            ),

            NavigationDestination(
              icon: Icon(Icons.people_outline),
              selectedIcon: Icon(Icons.people),
              label: "Connect",
            ),

            NavigationDestination(
              icon: Icon(Icons.add_circle_outline),
              selectedIcon: Icon(Icons.add_circle),
              label: "Create",
            ),

            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              selectedIcon: Icon(Icons.chat),
              label: "Chat",
            ),
          ],
        ),
      ),
    );
  }
}
