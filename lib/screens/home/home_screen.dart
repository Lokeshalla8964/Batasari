import 'dart:async';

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
import '../../theme/look.dart';
import '../../widgets/look_widgets.dart';
import '../../services/update_notifier.dart';
import '../../services/trip_arrivals.dart';
import '../../services/push_service.dart';
import '../../services/rider_help_service.dart';
import '../auth/user_details_screen.dart';
import '../../services/premium_link.dart';
import '../../widgets/app_tour.dart';
import '../../widgets/request_popup.dart';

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

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late int _selectedIndex = widget.initialTab;

  /// Tabs opened so far. Each is built the first time it's opened and
  /// then kept, so going back to it shows it as it was. Before, every
  /// tab switch built the page again from nothing and loaded everything
  /// again - testers took that for the app restarting.
  late final Set<int> _opened = {widget.initialTab};

  /// Looks every minute, while the app is open, for requests to float
  /// up as a card (see RequestPopup).
  Timer? _requestsTimer;

  /// Where the tabs are, for the app tour's spotlight: each tab of the
  /// phone's floating bar, or each tab in the website's header.
  final _barTabs = List.generate(5, (_) => GlobalKey());
  final _headerTabs = List.generate(5, (_) => GlobalKey());

  static Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Each tab's place on screen, in the bar's order.
  List<Rect?> _tabRects() {
    final onBar = [for (final key in _barTabs) _rectOf(key)];
    if (onBar.any((r) => r != null)) {
      // The tab's own slot, trimmed to the pill's height.
      return [
        for (final r in onBar)
          r == null
              ? null
              : Rect.fromCenter(
                  center: r.center,
                  width: r.width - 4,
                  height: 54,
                ),
      ];
    }
    return [for (final key in _headerTabs) _rectOf(key)];
  }

  bool _touring = false;

  /// The app tour, once per account (see AppTour). [replay] runs it
  /// again from Help & Support.
  Future<void> _maybeTour({bool replay = false}) async {
    if (_touring || !mounted || !AuthService.isSignedIn) return;
    if (!replay && !await AppTour.shouldShow()) return;
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;

    _touring = true;
    if (_selectedIndex != 0) _select(0);
    try {
      await AppTour.show(context, tabs: _tabRects);
    } finally {
      _touring = false;
    }

    // Anything that waited for the tour can float up now.
    _checkRequests();
  }

  void _replayTour() => _maybeTour(replay: true);

  /// A waiting request to connect or to join a trip floats up as a card
  /// over Home, Explore, Connect and Chat - never over another page, a
  /// dialog, or Create, where someone is filling a form.
  void _checkRequests() {
    if (!mounted || !AuthService.isSignedIn || _selectedIndex == 3) return;
    RequestPopup.check(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkRequests();
  }

  @override
  void dispose() {
    AppTour.replays.removeListener(_replayTour);
    WidgetsBinding.instance.removeObserver(this);
    _requestsTimer?.cancel();
    super.dispose();
  }

  /// Shows tab [index], and quietly refreshes Home when coming back to
  /// it (a trip posted from Create belongs on This weekend).
  void _show(int index) {
    if (index == 0 && _selectedIndex != 0) HomePage.cameBack.value++;
    _selectedIndex = index;
  }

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
    if (AuthService.isSignedIn) {
      UpdateNotifier.start();
      // On a trip's days: reached its destination? (Trips completed.)
      TripArrivals.start();
      // Rider help: a ride or a request that was on carries on, and
      // pushes reach this phone (when Firebase is set up).
      RiderHelpService.start();
      PushService.start();
      // A tap on a notification that opened the app: open what it's about.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        UpdateNotifier.openLaunchTap();
        PushService.openLaunchTap();
      });
    }

    if (PremiumLink.isPending) {
      // Sent here by the Android app's Premium button: straight to it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => PremiumLink.resume(context),
      );
    } else if (widget.justLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeShowPremiumUpsell();
        Future.delayed(const Duration(milliseconds: 600), _maybeTour);
      });
    } else if (AuthService.isSignedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensureName());
    }

    WidgetsBinding.instance.addObserver(this);
    AppTour.replays.addListener(_replayTour);

    // A moment after opening, once any sign-up step is on screen (the
    // card waits for it), then every minute.
    if (AuthService.isSignedIn) {
      Future.delayed(const Duration(seconds: 3), _checkRequests);
      _requestsTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => _checkRequests(),
      );
    }
  }

  /// Someone who closed the app at the "your name" step was never asked
  /// again, and showed up to everyone as "Traveller" - and accounts
  /// made before the 18+ rule have no date of birth. Ask once more.
  /// (Straight after sign-in, the sign-in flow has already asked.)
  Future<void> _ensureName() async {
    final row = await AuthService.profile();

    if (!mounted || row == null) return;

    if (!AuthService.needsDetails(row)) {
      _maybeTour();
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.loginDetails),
        builder: (_) => const UserDetailsScreen(fromHome: true),
      ),
    );

    // Details first, then the tour.
    _maybeTour();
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
        setState(() => _show(1));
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

  /// The phone's floating tab bar: the same five tabs.
  static const List<PillTab> _pillTabs = [
    PillTab("Home", Icons.home_outlined, Icons.home_rounded),
    PillTab("Explore", Icons.explore_outlined, Icons.explore),
    PillTab("Connect", Icons.people_outline, Icons.people),
    PillTab("Create", Icons.add_circle_outline, Icons.add_circle),
    PillTab("Chat", Icons.chat_bubble_outline, Icons.chat_bubble),
  ];

  void _select(int index) {
    setState(() => _show(index));
    _checkRequests();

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
    final l = context.look;

    return PreferredSize(
      preferredSize: const Size.fromHeight(68),
      child: Container(
        decoration: BoxDecoration(
          color: l.surface,
          border: Border(bottom: BorderSide(color: l.rule)),
        ),
        child: Center(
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
                          const BrandLogo(height: 30),
                          const SizedBox(width: 10),
                          Text(
                            "Batasari",
                            style: LookText.heading(24, color: l.ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  for (var i = 0; i < _tabs.length; i++)
                    KeyedSubtree(
                      key: _headerTabs[i],
                      child: WebNavItem(
                        label: _tabs[i].label,
                        icon: _tabs[i].icon,
                        selected: i == _selectedIndex,
                        onTap: () => _select(i),
                      ),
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
                    ElevatedButton(
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.login),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                      ),
                      child: const Text("Sign in"),
                    ),
                ],
              ),
            ),
          ),
        ),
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
      setState(() => _show(0));

      AppRoutes.syncBrowserUrl(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = WebLayout.isWide(context);
    final l = context.look;
    _opened.add(_selectedIndex);

    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }

        _handleBack();
      },

      child: Scaffold(
        backgroundColor: l.canvas,

        appBar: wide
            ? _webHeader()
            : _selectedIndex == 0
            ? null
            : AppBar(
                elevation: 0,
                backgroundColor: l.canvas,
                foregroundColor: l.ink,
                centerTitle: false,

                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandLogo(height: 26),
                    const SizedBox(width: 9),
                    Text("Batasari", style: LookText.heading(22, color: l.ink)),
                  ],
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
        body: IndexedStack(
          index: _selectedIndex,
          children: [
            for (var i = 0; i < _pages.length; i++)
              // Tabs out of sight don't animate.
              TickerMode(
                enabled: i == _selectedIndex,
                child: !_opened.contains(i)
                    ? const SizedBox.shrink()
                    : wide
                    ? WebWidth(maxWidth: _webWidths[i], child: _pages[i])
                    : _pages[i],
              ),
          ],
        ),

        // ======================================================
        // BOTTOM NAVIGATION
        // ======================================================
        bottomNavigationBar: wide
            ? null
            : PillTabBar(
                tabs: _pillTabs,
                index: _selectedIndex,
                onSelect: _select,
                itemKeys: _barTabs,
              ),
      ),
    );
  }
}
