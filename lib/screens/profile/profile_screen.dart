import 'package:flutter/material.dart';
import 'safe_mode_screen.dart';
import 'edit_profile_screen.dart';
import '../packages/my_package_bookings_screen.dart';
import '../../emergency_contacts_screen.dart';
import 'privacy_security_screen.dart';
import 'my_trip_screen.dart';
import 'settings_screen.dart';
import 'saved_travellers_screen.dart';
import '../splash/splash_screen.dart';
import 'help_support_screen.dart';
import 'feedback_screen.dart';
import 'have_a_code_dialog.dart';
import 'invite_friends_screen.dart';
import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/companion_trip_service.dart';
import '../../services/membership_service.dart';
import '../../services/premium_gate.dart';
import '../../widgets/premium_renew_banner.dart' show premiumDate;
import '../../services/photo_picker_service.dart';
import '../../services/trip_store.dart';
import '../../services/trip_arrivals.dart';
import '../../widgets/user_avatar.dart';
import 'get_verified_screen.dart';
import '../../widgets/sign_in_required.dart';
import '../../widgets/batasari_id.dart';
import '../../services/verified_gate.dart';
import '../../services/premium_link.dart';
import '../premium/premium_upsell_dialog.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Real signed-in identity, loaded in initState. These used to be
  // hardcoded to "Loki"/"lokesh@gmail.com"/"TC100001", which every
  // user saw regardless of who they were - and which contradicted the
  // real name the home screen was already showing.
  String userName = "";
  String email = "";
  String phone = "";
  String city = "";
  String favouriteDestination = "";
  String languages = "";
  String travelInterests = "";

  bool isVerified = false;

  /// The team paused the tick; a new face check gets it back.
  bool isPaused = false;
  bool isLoading = true;

  /// Photo upload in progress - blocks a second tap and shows a spinner
  /// over the avatar.
  bool isUploadingPhoto = false;

  bool safeMode = false;

  /// The member's Premium dates - null when they have never had it.
  /// Shown as a badge under the name, so buying Premium visibly
  /// changes the profile.
  PremiumStatus? premium;

  /// Real trips - the ones posted and asked to join, the same rows My
  /// trips shows. These used to come from a local planner store that
  /// nothing writes to any more, so they were always 0.
  List<CompanionTrip> _trips = const [];

  static bool _isPast(CompanionTrip t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return (t.returnDate ?? t.tripDate).isBefore(today);
  }

  /// Trips Batasari saw the traveller reach (TripArrivals) whose last day
  /// is over. Counting every past trip let someone raise it by posting a
  /// trip every day (Lokesh, 27 Oct 2026); it starts again from zero.
  int tripsCompleted = 0;

  int get upcomingTrips => _trips.where((t) => !_isPast(t)).length;

  /// The Batasari ID - short, stable, and actually this user's, from
  /// the real account number instead of the invented "TC100001".
  /// Friends search it in Connect to find each other.
  String get userId => AuthService.shortUserId;

  /// Earned from real trips rather than hardcoded to "Gold Explorer".
  String get travelLevel {
    final trips = tripsCompleted;

    if (trips >= 15) return "Gold Explorer";
    if (trips >= 5) return "Silver Explorer";

    return "Bronze Explorer";
  }

  Color get levelColor {
    switch (travelLevel) {
      case "Bronze Explorer":
        return const Color(0xFFCD7F32);
      case "Silver Explorer":
        return context.look.soft;
      case "Gold Explorer":
        return Colors.amber;
      default:
        return context.look.navy;
    }
  }

  @override
  void initState() {
    super.initState();

    _load();
  }

  /// Pulls the real profile row. Falls back to the auth session's own
  /// name/email so the screen still shows the right person if the
  /// profiles row hasn't been filled in yet.
  Future<void> _load() async {
    await TripStore.load();

    final results = await Future.wait([
      AuthService.profile(),
      MembershipService.myStatus(),
      CompanionTripService.mine(),
      CompanionTripService.joined(),
      TripArrivals.completedCount(),
    ]);

    final row = results[0] as Map<String, dynamic>?;
    final status = results[1] as PremiumStatus?;
    final trips = [
      ...results[2] as List<CompanionTrip>,
      ...results[3] as List<CompanionTrip>,
    ];

    if (!mounted) {
      return;
    }

    String value(String key) {
      final v = row?[key];
      return (v is String && v.trim().isNotEmpty) ? v.trim() : "";
    }

    setState(() {
      userName = value("full_name").isNotEmpty
          ? value("full_name")
          : AuthService.displayName;
      email = value("email").isNotEmpty
          ? value("email")
          : (AuthService.email ?? "");
      phone = value("phone");
      city = value("home_city");
      favouriteDestination = value("favourite_destination");
      languages = value("languages");
      travelInterests = value("travel_interests");
      isVerified = row?["is_verified"] == true;
      isPaused = !isVerified && row?["verified_paused_at"] != null;
      VerifiedGate.noteProfile(row);
      premium = status;
      _trips = trips;
      tripsCompleted = results[4] as int;
      isLoading = false;
    });

    await AuthService.refreshAvatar();
  }

  /// Pick a photo (camera or gallery), upload it, point the profile at
  /// it. Every avatar in the app updates automatically because they all
  /// listen to AuthService.avatarUrl.
  Future<void> _changePhoto() async {
    if (isUploadingPhoto) {
      return;
    }

    final picked = await PhotoPickerService.pick(context);

    if (picked == null || !mounted) {
      return;
    }

    setState(() => isUploadingPhoto = true);

    final url = await AuthService.uploadAvatar(
      bytes: picked.bytes,
      fileName: picked.fileName,
    );

    if (!mounted) {
      return;
    }

    setState(() => isUploadingPhoto = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          url == null
              ? "Could not update your photo. Please try again."
              : "Profile photo updated.",
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Edit Profile loads and saves everything itself; reload here once
  /// it has saved.
  Future<void> openEditProfile() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );

    if (saved == true && mounted) _load();
  }

  /// Share Batasari with friends - WhatsApp or anything else on the
  /// phone. Replaced "Invite & Earn", which only said it would open
  /// "once real accounts are in".
  /// A free-month code or a friend's code; Premium shows at once.
  Future<void> _haveACode() async {
    final on = await HaveACodeDialog.show(context);

    if (on && mounted) _load();
  }

  /// Not verified yet: how to get the tick. Verified: what it means.
  Future<void> _openVerification() async {
    if (isVerified) {
      showVerifiedDialog();
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GetVerifiedScreen(alreadyVerified: isVerified),
      ),
    );

    if (mounted) _load();
  }

  void showVerifiedDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Verified traveller"),
        content: const Text(
          "Verified travellers have completed profile verification.\n\n"
          "Benefits:\n"
          "• More trusted by other travellers\n"
          "• Higher visibility\n"
          "• Better connection requests",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isSignedIn) {
      return const SignInRequired(
        title: "My Profile",
        reason: "Sign in to see your profile",
      );
    }

    final l = context.look;

    return Scaffold(
      backgroundColor: l.canvas,

      appBar: const LookBar(),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          // -------------------------------------------------
          // WHO YOU ARE
          // -------------------------------------------------
          Row(
            children: [
              // Real photo when the user has set one, initials
              // otherwise, in a ring of their travel level's colour.
              // Tapping (or the camera badge) opens the camera/gallery
              // picker.
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: levelColor, width: 3),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    UserAvatar(
                      radius: 44,
                      onEdit: _changePhoto,
                      backgroundColor: levelColor.withValues(alpha: 0.15),
                      foregroundColor: levelColor,
                    ),

                    if (isUploadingPhoto)
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.45),
                        ),
                        child: const Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(width: 18),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CapsLabel(travelLevel, color: levelColor),
                    const SizedBox(height: 4),
                    Semantics(
                      header: true,
                      child: Text(
                        userName,
                        style: LookText.heading(32, color: l.ink, height: 1.05),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _verificationBadge(),
                  ],
                ),
              ),
            ],
          ),

          if (premium?.isPremium == true && premium?.expiresAt != null) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: _openPremium,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: l.gold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: l.gold.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.workspace_premium, color: l.gold, size: 18),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          premium!.inGrace
                              ? "Premium ended ${premiumDate(premium!.expiresAt!)} - renew"
                              : "Premium member · until ${premiumDate(premium!.expiresAt!)}",
                          style: TextStyle(
                            color: l.isDark ? l.gold : const Color(0xFF8A5A0B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Friends search it in Connect to find each other.
          BatasariIdRow(id: userId),

          const SizedBox(height: 14),

          ElevatedButton.icon(
            onPressed: openEditProfile,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            icon: const Icon(Icons.edit_outlined, size: 19),
            label: const Text("Edit Profile"),
          ),

          // -------------------------------------------------
          // TRIPS, AS FIGURES
          // -------------------------------------------------
          const SizedBox(height: 22),

          LookCard(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: LookStat(
                      value: "$tripsCompleted",
                      label: "Trips completed",
                    ),
                  ),
                  VerticalDivider(width: 32, color: l.rule),
                  Expanded(
                    child: LookStat(
                      value: "$upcomingTrips",
                      label: "Upcoming trips",
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "A trip counts once Batasari sees you at its destination on "
            "the trip's days. Day outs in your own city don't count.",
            style: LookText.hint(color: l.soft, size: 14),
          ),

          // -------------------------------------------------
          // ABOUT YOU
          // -------------------------------------------------
          const LookSection(
            title: "About you",
            padding: EdgeInsets.only(top: 30),
          ),
          const SizedBox(height: 14),
          LookRowGroup(
            children: [
              buildTile(Icons.email_outlined, "Email", email),
              buildTile(Icons.phone_outlined, "Phone", phone),
              buildTile(Icons.location_city_outlined, "Home City", city),
              buildTile(
                Icons.favorite_border,
                "Favourite Destination",
                favouriteDestination,
              ),
              buildTile(Icons.translate, "Languages", languages),
              buildTile(
                Icons.travel_explore,
                "Travel Interests",
                travelInterests,
              ),
            ],
          ),

          // -------------------------------------------------
          // SAFETY AND TRIPS
          // -------------------------------------------------
          const LookSection(
            title: "Safety & trips",
            padding: EdgeInsets.only(top: 30),
          ),
          const SizedBox(height: 14),
          LookRowGroup(
            children: [
              menuTile(
                Icons.shield_outlined,
                "Safe Mode",
                subtitle: "Travel Safety Settings",
                color: l.success,
              ),
              menuTile(Icons.people_outline, "Emergency Contacts"),
              menuTile(Icons.card_travel, "My Trips"),
              menuTile(
                Icons.luggage_outlined,
                "Package Bookings",
                subtitle: "Private packages you've booked",
              ),
            ],
          ),

          // -------------------------------------------------
          // ACCOUNT
          // -------------------------------------------------
          const LookSection(
            title: "Account",
            padding: EdgeInsets.only(top: 30),
          ),
          const SizedBox(height: 14),
          LookRowGroup(
            children: [
              menuTile(
                Icons.workspace_premium_outlined,
                "Batasari Premium",
                color: l.gold,
                subtitle:
                    premium?.isPremium == true && premium?.expiresAt != null
                    ? "Active until ${premiumDate(premium!.expiresAt!)}"
                    : "Unlimited requests, bigger squads and more",
              ),
              menuTile(
                Icons.redeem_outlined,
                "Have a code?",
                color: l.gold,
                subtitle: "Free Premium for new travellers",
              ),
              // "Saved Travellers" is hidden (Lokesh's list, item 7):
              // it's for booking transport, which the app doesn't do
              // yet. Its screen and the "Saved Travellers" case below
              // stay, ready for when it does.
              menuTile(Icons.lock_outline, "Privacy & Security"),
              menuTile(Icons.settings_outlined, "Settings"),
            ],
          ),

          // -------------------------------------------------
          // HELP
          // -------------------------------------------------
          const LookSection(title: "Help", padding: EdgeInsets.only(top: 30)),
          const SizedBox(height: 14),
          LookRowGroup(
            children: [
              menuTile(
                Icons.support_agent,
                "Help & Support",
                subtitle: "Ask Laddu, raise a ticket, safety and payments",
              ),
              menuTile(
                Icons.rate_review_outlined,
                "Send feedback",
                subtitle: "Tell us what to improve or add",
              ),
              menuTile(
                Icons.person_add_alt_1_outlined,
                "Invite friends",
                subtitle: "Share your code with friends",
              ),
            ],
          ),

          const SizedBox(height: 22),

          LookRowGroup(
            children: [menuTile(Icons.logout, "Logout", danger: true)],
          ),
        ],
      ),
    );
  }

  /// Verified: the green tick and what it means. Not yet: an invitation
  /// to get it, in gold.
  Widget _verificationBadge() {
    final l = context.look;

    // Green only means verified. It used to be green for "Not verified
    // yet" too, which read as a success - now it's an invitation
    // instead.
    if (isVerified) {
      return InkWell(
        onTap: _openVerification,
        borderRadius: BorderRadius.circular(8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified, color: l.success, size: 18),
            const SizedBox(width: 5),
            Text(
              "Verified traveller",
              style: TextStyle(
                color: l.success,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    final ink = l.isDark ? l.gold : const Color(0xFF8A5A0B);

    return InkWell(
      onTap: _openVerification,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: l.gold.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: l.gold.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPaused ? Icons.pause_circle_outline : Icons.verified_outlined,
              color: ink,
              size: 18,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                // A paused tick says so: "Get the Verified tick" led to
                // a screen that said "You're verified" (10 Nov 2026).
                isPaused
                    ? "Verified tick paused - see why"
                    : "Get the Verified tick",
                style: TextStyle(color: ink, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right, color: ink, size: 18),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // PROFILE INFORMATION TILE
  // =========================================================

  Widget buildTile(IconData icon, String title, String subtitle) {
    final empty = subtitle.trim().isEmpty;

    return LookRow(
      icon: icon,
      title: title,
      subtitle: empty ? "Not added - tap to add" : subtitle,
      onTap: empty ? openEditProfile : null,
    );
  }

  // =========================================================
  // MENU TILE
  // =========================================================

  Future<void> _openPremium() async {
    if (PremiumLink.canBuyHere) {
      await PremiumLink.open(context);
    } else {
      // The app doesn't sell Premium (see PremiumLink): what it includes.
      await PremiumUpsellDialog.show(context);
    }

    // A purchase on that screen should show here straight away.
    final status = await MembershipService.myStatus();
    await PremiumGate.refresh();

    if (mounted) setState(() => premium = status);
  }

  Widget menuTile(
    IconData icon,
    String title, {
    Color? color,
    String? subtitle,
    bool danger = false,
  }) {
    return LookRow(
      icon: icon,
      iconColor: color,
      title: title,
      subtitle: subtitle,
      danger: danger,
      onTap: () => _openMenu(title),
    );
  }

  void _openMenu(String title) {
    switch (title) {
      case "Batasari Premium":
        _openPremium();

        break;

      case "Saved Travellers":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SavedTravellersScreen()),
        );

        break;

      case "Safe Mode":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SafeModeScreen()),
        );

        break;

      case "Help & Support":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
        );

        break;

      case "Emergency Contacts":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
        );

        break;

      case "Privacy & Security":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PrivacySecurityScreen()),
        );

        break;

      // Referrals live here rather than on Home: a referral code
      // needs a real account, and accounts are Stage 2. On Home it
      // would be a dead button.
      case "Invite friends":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const InviteFriendsScreen()),
        );

        break;

      case "Have a code?":
        _haveACode();

        break;

      case "Send feedback":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const FeedbackScreen()),
        );

        break;

      case "Package Bookings":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MyPackageBookingsScreen()),
        );

        break;

      case "My Trips":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MyTripsScreen()),
        );

        break;

      case "Settings":
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SettingsScreen()),
        );

        break;

      case "Logout":
        showDialog(
          context: context,

          builder: (context) => AlertDialog(
            title: const Text("Logout"),

            content: const Text("Are you sure you want to logout?"),

            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                },

                child: const Text("Cancel"),
              ),

              ElevatedButton(
                onPressed: () async {
                  // Capture the navigator BEFORE popping and
                  // awaiting. `context` here belongs to the
                  // dialog, which is gone by the time signOut
                  // resolves, so it cannot be used to navigate.
                  final navigator = Navigator.of(context, rootNavigator: true);

                  navigator.pop();

                  await AuthService.signOut();

                  navigator.pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const SplashScreen()),

                    (route) => false,
                  );
                },

                child: const Text("Logout"),
              ),
            ],
          ),
        );

        break;
    }
  }
}
