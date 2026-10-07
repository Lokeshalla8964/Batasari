import 'package:flutter/material.dart';
import '../../routing/app_routes.dart';
import 'home_page.dart';
import '../explore/explore_screen.dart';
import '../create/create_hub_screen.dart';
import '../chat/chat_screen.dart';
import '../chat/connect_screen.dart';
import '../premium/premium_upsell_dialog.dart';
import '../profile/profile_screen.dart';
import '../../services/auth_service.dart';
import '../../services/premium_upsell_service.dart';
import '../../widgets/user_avatar.dart';
import '../../widgets/web_layout.dart';
import '../../widgets/glass/glass.dart';
import '../../services/update_notifier.dart';
import '../auth/user_details_screen.dart';
import '../../services/premium_link.dart';

class HomeScreen extends StatefulWidget {
  /// True only when this screen was just reached via a fresh
  /// sign-in (see otp_screen.dart) - not on a cold-start session
  /// restore via SplashScreen, which always leaves this false. Drives
  /// the one-time premium upsell popup below.
  final bool justLoggedIn;

  /// Which bottom-navigation tab to open on. Non-zero only when the
  /// app was opened at a tab's own URL - see AppRoutes.
  final int initialTab;

  const HomeScreen({super.key, this.justLoggedIn = false, this.initialTab = 0});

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

    // Trip notifications - join requests, accepted trips, new squad
    // messages. Android only; see UpdateNotifier.
    if (AuthService.isSignedIn) UpdateNotifier.start();

    if (PremiumLink.isPending) {
      // Sent here by the Android app's Premium button: straight to it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => PremiumLink.resume(context),
      );
    } else if (widget.justLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeShowPremiumUpsell(),
      );
    } else if (AuthService.isSignedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensureName());
    }
  }

  /// Someone who closed the app at the "your name" step was never asked
  /// again, and showed up to everyone as "Traveller" - and accounts
  /// made before the 18+ rule have no date of birth. Ask once more.
  /// (Straight after sign-in, the sign-in flow has already asked.)
  Future<void> _ensureName() async {
    final row = await AuthService.profile();

    if (!mounted || row == null) return;

    if (!AuthService.needsDetails(row)) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.loginDetails),
        builder: (_) => const UserDetailsScreen(fromHome: true),
      ),
    );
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
    // The app doesn't sell Premium (see PremiumLink).
    if (!PremiumLink.canBuyHere) return;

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
    const CreateHubScreen(),
    const ChatScreen(),
  ];

  /// How wide each tab's content runs on a wide browser window: the
  /// browsing tabs wide, the list and form tabs at a reading width.
  static const List<double> _webWidths = [
    WebLayout.wideWidth,
    WebLayout.wideWidth,
    WebLayout.pageWidth,
    820,
    WebLayout.pageWidth,
  ];

  static const List<({String label, IconData icon})> _tabs = [
    (label: "Home", icon: Icons.home_outlined),
    (label: "Explore", icon: Icons.explore_outlined),
    (label: "Connect", icon: Icons.people_outline),
    (label: "Create", icon: Icons.add_circle_outline),
    (label: "Chat", icon: Icons.chat_bubble_outline),
  ];

  void _select(int index) {
    setState(() => _selectedIndex = index);

    // Keeps the address bar honest about which tab is open, so a
    // copied URL opens where the person was.
    AppRoutes.syncBrowserUrl(AppRoutes.tabPaths[index]);
  }

  void _openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  /// The website header on a wide browser window: the brand, the tabs
  /// across the top where a website keeps its navigation, and the
  /// account on the right. Replaces the phone's bottom bar there.
  PreferredSizeWidget _webHeader() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(68),
      child: Stack(
        children: [
          const Positioned.fill(child: GlassBarBackground()),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: WebLayout.wideWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => _select(0),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Row(
                          children: [
                            Image.asset(
                              "assets/brand/logo_trimmed.png",
                              height: 30,
                              filterQuality: FilterQuality.high,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              "Batasari",
                              style: GlassTheme.heading(
                                22,
                                weight: FontWeight.w800,
                                color: context.glass.brand,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    for (var i = 0; i < _tabs.length; i++)
                      WebNavItem(
                        label: _tabs[i].label,
                        icon: _tabs[i].icon,
                        selected: i == _selectedIndex,
                        onTap: () => _select(i),
                      ),
                    const SizedBox(width: 16),
                    if (AuthService.isSignedIn)
                      Tooltip(
                        message: "Your profile",
                        child: InkWell(
                          onTap: _openProfile,
                          customBorder: const CircleBorder(),
                          child: const UserAvatar(radius: 18),
                        ),
                      )
                    else
                      GlassButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, AppRoutes.login),
                        tone: GlassTone.navy,
                        small: true,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: const Text("Sign in"),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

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
    final wide = WebLayout.isWide(context);

    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }

        _handleBack();
      },

      child: Scaffold(
        // The tabs scroll under the floating glass tab bar.
        extendBody: !wide,

        appBar: wide
            ? _webHeader()
            : _selectedIndex == 0
            ? null
            : AppBar(
                elevation: 0,
                backgroundColor: Colors.transparent,
                foregroundColor: context.glass.ink,
                flexibleSpace: const GlassBarBackground(),
                centerTitle: true,

                title: Text(
                  "Batasari",
                  style: GlassTheme.heading(
                    24,
                    weight: FontWeight.w800,
                    color: context.glass.brand,
                  ),
                ),

                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),

                    child: GestureDetector(
                      onTap: _openProfile,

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
          child: RiseScope(
            key: ValueKey(_selectedIndex),
            child: wide
                ? WebWidth(
                    maxWidth: _webWidths[_selectedIndex],
                    child: _pages[_selectedIndex],
                  )
                : _pages[_selectedIndex],
          ),
        ),

        // ======================================================
        // BOTTOM NAVIGATION
        // ======================================================
        bottomNavigationBar: wide
            ? null
            : GlassTabBar(
                selectedIndex: _selectedIndex,
                onDestinationSelected: _select,
                items: const [
                  GlassTabItem(
                    icon: Icons.home_outlined,
                    selectedIcon: Icons.home,
                    label: "Home",
                  ),
                  GlassTabItem(
                    icon: Icons.explore_outlined,
                    selectedIcon: Icons.explore,
                    label: "Explore",
                  ),
                  GlassTabItem(
                    icon: Icons.people_outline,
                    selectedIcon: Icons.people,
                    label: "Connect",
                  ),
                  GlassTabItem(
                    icon: Icons.add_circle_outline,
                    selectedIcon: Icons.add_circle,
                    label: "Create",
                  ),
                  GlassTabItem(
                    icon: Icons.chat_bubble_outline,
                    selectedIcon: Icons.chat,
                    label: "Chat",
                  ),
                ],
              ),
      ),
    );
  }
}
